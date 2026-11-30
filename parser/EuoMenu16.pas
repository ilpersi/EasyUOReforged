unit EuoMenu16;

{
  Port addition: the MENU command as EasyUO 1.6 (build 1.6.0.337) implements it -- the "1.6
  logic" a script runs under when EuoMenuSelect chooses it. EasyUO 1.6 is closed source; this is
  a port of its behaviour as read from the binary and recorded from it at runtime, documented in
  docs/menu-1.6-analysis.md (section 3) and pinned by the golden values in tests/fixtures/menu16
  (tests/tools/Record16MenuGolden.py). The 1.5 logic stays in EuoMenu.pas, untouched by this unit;
  the window and button classes, the Symbol-font handling and the image primitives are shared
  with it through EuoMenuCommon.pas.

  Where it comes from in the binary (addresses in easyuo.exe):
  - TMenu16.Run is TOldParser.MenuProc ($4c120c): the same argument checks, in the same order.
    Its sub-commands are independent ifs there; they are distinct words, so an else-if chain
    behaves the same, and a failed check ends the line.
  - The registry (Find/AddCtrl/RemoveCtrl/FreeCtrl) is TObjMgr ($4ae364): names stored
    lower-case; a nil control, an empty name, a control already registered or a name already
    taken is refused, and the refused control stays where it is, unreachable. Removing a
    container first detaches every child and removes the registered ones; an unregistered
    child is only detached.
  - TMenu16Default is TDefault ($4ae7ac): a control whose Font, Color, Parent and Alignment
    are what the next control is created with. It is a child of the current default container,
    so deleting that container leaves the default parent nil, as in 1.6.
  - The property table (Props) is the table at $4cd9d0: first row whose name matches and
    whose type mask contains the control's type; GetProp reads, SetProp reads first (which
    sets the last string result, as GetProp does) and then writes.
  - StrRes is the menu object's last string result ([TMenu2Obj+$14]): every string property
    read writes it, and "getprop x parent" copies it to #MenuRes even when the parent has no
    name, which is where 1.6's stale parent value comes from.
  - ScriptStart is TOldParser.Clear ($4bc914): everything destroyed, a new hidden form0 at
    100,100 with a 295 x 170 client area that the frame change makes 305 x 180 (FrameGrowth).

  Deliberate deviations, each because 1.6 would crash or corrupt memory, or because LCL forces it:
  - "menu image ..." on a name that is not an image does nothing; 1.6 draws through TImage's
    canvas on whatever control has the name. "menu image pos" still moves any control, as in
    1.6, but only an image gets Stretch. A shape whose name is taken draws on the registered
    control of that name only if it is an image.
  - show/hide/window need form0 to be a form: after "menu delete form0" another control can be
    called form0, and 1.6 would then call form methods on it.
  - A control is never moved into itself or into one of its own children: VCL raises for the
    first and nothing stopped the second. "menu activate" focuses only a control that can take
    the focus; VCL raised for the others.
  - "list select" out of range leaves the selection alone (LCL raises where VCL's
    LB_SETCURSEL failed quietly).
  - Controls that 1.6 leaves unreachable (duplicate names, children of a deleted container)
    are kept, hidden or detached, as in 1.6 -- a duplicate form even survives the next start --
    but freed with the interpreter instead of leaking.
  - LCL sizes labels and edits differently from VCL (a label one pixel taller, and not at all
    while its form is hidden; an edit one pixel shorter). TMenu16Label.FitText and FitEdit do
    what VCL's TCustomLabel.AdjustBounds and TCustomEdit.AdjustHeight did, when VCL did it:
    on a text or font change.
  - Shared with the 1.5 logic (EuoMenuCommon.pas, EuoMenu.pas): TEuoMenuButton for
    TBitBtnWithColor, 24 bpp images, TPicture for TOleGraphic, Symbol-font remapping, and
    every control on the form's Surface panel. Check and radio buttons keep the alignment value
    as written in Tag (LCL's TLeftRight cannot hold 2, which 1.6 stores and reads back).
  - Colours are read and written as Delphi 7 numbers (ColorToVcl/ColorFromVcl): system colours
    are $FF0000xx there and $800000xx in LCL.
  - What LCL does differently and is put back here: a form's size is clamped to Windows'
    minimum window size at once (SetFormClientWidth); rectangles on images get square corners
    (DrawRectangle).
  - What is left different: a panel asked for a negative size reads back 0 (VCL kept the
    number while the panel had no window), and "menu image file" draws the whole picture,
    where 1.6's OLE loader lost the last column of a bitmap to its HIMETRIC rounding.

  Reforged addition: "menu memo", with the 1.5 syntax, as a control type of its own (MT_MEMO)
  that has the properties of an edit; its text turns "$" into line breaks and back. It also has
  two properties of its own, the last rows of Props: "scrollbars" (0 none, 1 horizontal,
  2 vertical, 3 both, the order of Delphi's TScrollStyle; 3 as created) and "wordwrap" (off as
  created). With wordwrap on, LCL leaves out the horizontal bar whatever scrollbars says. The
  wrapped display adds no "$": TMemo.Text is the window's text (WM_GETTEXT), not its visual
  lines, and a window rebuilt for either property keeps it.

  Reforged addition: "menu group {name} {x} {y} {w} {h} {text}", a group box (LCL's TGroupBox) as a
  control type of its own (MT_GROUP), with the same checks as "menu memo". It is a container, built
  as "menu panel" builds one: the default parent becomes it, even when its name is taken; "menu
  delete" removes it with its children; and radio buttons in it are a group of their own. Its caption
  is "text", written as it is (no "$" line break), and "menu get" and "menu set" read and write it
  too, in statements of their own after the ported chains. Its properties are a panel's plus the
  caption's font (the MT_GROUP bits in Props); it has no alignment. A child at 0 0 sits inside the
  frame, below the caption: LCL's client area of a group box starts 2 pixels in and the caption
  font's height plus 3 down (GetLCLClientBoundsOffset in LCL's win32proc.pp), so a bigger caption
  font moves the children down with it.

  Reforged addition: "menu tabs {name} {x} {y} {w} {h}", a tab control (LCL's TPageControl, MT_TABS),
  and "menu page {name} {tabs} {text}", one of its pages (a TTabSheet, MT_PAGE), added at the end of
  the tab control named by the second word; nothing is made when that is not a tab control. The tab
  control does not become the default parent: LCL raises for any child of a TPageControl but a page.
  A page does, as a panel does, even when its name is taken. A page fills the tab control's inside, so
  it has no position or size; its "visible" (its own row of Props) shows or hides its tab, and
  "parent" moves it to another tab control only. Moving anything else into a tab control, a page into
  anything but one, or "setdef parent" to a tab control changes nothing: a check of its own at the
  start of Reparent, since LCL lets any control into a TPageControl (where it would cover the pages)
  and raises only for a page put elsewhere. "menu get" / "menu set" and "page" read and change the page shown, 1-based (0: no
  page; a number out of range changes nothing, as LCL's SetPageIndex does); on a page they are its
  caption. "tabposition" is Delphi's TTabPosition order: 0 top, 1 bottom, 2 left, 3 right; on the
  sides Windows writes the captions sideways (a TrueType font, such as the default Arial). A click on
  a tab writes nothing to #MenuButton. With no themes manifest, as the programs have, a tab
  control's "color" shows (the tab row and frame) and a page's (its inside); the tab captions stay
  in the system's text colour, so a tab control has no "fontcolor".

  Reforged addition: "menu progress {name} {x} {y} {w} {h}", a progress bar (LCL's TProgressBar,
  MT_PROGRESS, created from 0 to 100 at 0), with the checks of "menu tabs". "position", and "menu set"
  / "menu get", are its position, kept inside min..max (a number outside is clamped; "menu set" of
  anything but a whole number changes nothing); a "min" above the current max, or a "max" below the
  current min, changes nothing, and a range that shrinks clamps the position. With no themes
  manifest, "color" (LCL) paints its background, and "barcolor" its filled part through Windows'
  PBM_SETBARCOLOR (PBM_SETBKCOLOR does nothing there), which TMenu16Bar sends again whenever the
  window is made again (as "smooth", one solid bar instead of blocks, does). A click on it writes
  nothing to #MenuButton.

  Reforged addition: "menu status {name} {text}", a status bar with one text (LCL's TStatusBar,
  MT_STATUS), docked at the bottom of the form that holds the default parent; it is never a default
  parent itself. A form has at most one: a second "menu status" there makes nothing, and "parent" to
  anything but a form, or to a form that has one, changes nothing (a check of its own at the start of
  Reparent). The form grows by the bar's height, so the controls keep their places, and a form's
  "height" (setprop, getprop, "menu window size") stays the space above the bar: SetFormClientHeight
  adds the bar's room, and a statement of its own after GetProp's case takes it off. TMenu16Status
  keeps that room right by itself: hidden, moved to another form or freed, it gives it back. Its
  height is the one Windows gives a status bar in its font (the text height, the internal leading or
  2, two borders and 2), never less than Windows' own (the same for the system's status font), so a
  large font is not cut off. Its text is its caption ("text", "menu get" / "menu set"), written as it
  is (no "$" line break). With no themes manifest, "color" shows and the font's name, size and style
  do; the text stays in the system's colour and a disabled bar looks the same (measured), so it has
  no "fontcolor" and no "enabled". It has no size grip, and a click on it writes nothing to
  #MenuButton.

  Reforged addition: menus. "menu popup {name}" makes a popup (MT_POPUP), and "menu item {name}
  {owner} {text}" an item (MT_ITEM) of a form's menu bar (the first item of a form makes its bar),
  of a popup, or under another item (a sub-menu); nothing is made when the owner is none of those.
  The text "-" is a separator (LCL's rule). Menus and their items are not controls, so each is
  registered through a hidden TMenu16Entry that owns its TPopupMenu or TMenuItem and sits on the
  Surface of its form (a popup's: the form of the default parent; an item's: its owner's), so that
  deleting the form frees it; owning them means that whichever goes first, nothing is freed twice.
  "menu delete" of an entry (a Reforged statement at the start of FreeCtrl) removes every entry
  under it first, deepest first. A form's bar is attached while it has an item that shows, taken
  away when it has none (hidden or deleted: an attached bar with nothing to show collapses at the
  next layout, LCL's idle RedrawMenus, and the inside would grow by it), and freed with its last
  item. A form keeps its inside size whatever its bar does: the height is read before each change,
  and FitBar / KeepInside redraw the bar at once and size the window in Windows (Windows' SetMenu
  keeps the outer size, and LCL may still hold the old inside and see nothing to change; the hand
  test found it). A click on an item writes
  its name to #MenuButton, unless it has sub-items: Windows "clicks" those whenever their sub-menu
  opens. "text" (and "menu get" / "menu set"), "enabled", "visible" and "checked" of an item are
  its own rows of Props; "parent" of an item or a popup reads its owner or its form and changes
  nothing. Check marks are the script's: a click does not toggle one. "popup" of a control or a
  form names the popup a right-click opens (empty: none); it is the one property an existing type
  gains (the golden probes read 1.6's own names only), and a deleted popup detaches itself.
  Measured: while a popup or a menu bar is open, Windows' menu loop goes on dispatching LCL's
  wake-up message, so the script's menu lines run inside the open menu. An entry freed then is
  taken out of the registry at once, the menu is closed (EndMenu), and the objects are freed once
  no menu is open (FreeLater). LCL keeps a pointer to the last popup shown on its application
  window and never clears it: a freed popup clears it (ForgetShownPopup).

  Not done here: the repaint bursts TMenuObj holds while a script rebuilds a visible window.

  Read-only views for the MENU designer (tools/EUOMenuDesigner, docs/menu-designer.md), which
  builds its canvas and reads scripts back through this unit: the registry (RegistryCount and
  RegistryName/Kind/Ctrl) and the property table (Menu16PropCount, Menu16PropRow). Nothing at
  runtime reads them, and they change nothing.

  For the LIST command's TOMENU / FROMMENU (TEuoInterpreter.ListProc): ComboListClear and
  ComboListAdd are public, and HasEntries, MemoFill and ReadEntries are Reforged additions that Run
  never calls, so the golden values cannot see them. Like ComboListAdd they reach only the registered
  control of the name, and count only list boxes, combo boxes and memos; memo lines go through
  SetMemoValues/MemoValues (EuoMenuCommon.pas), with no "$" decoding.
}

{$mode delphi}{$H+}

interface
uses
  Windows, Classes, SysUtils, Graphics, Controls, Forms, StdCtrls, ExtCtrls,
  LCLType, EuoTokens, EuoConversion, EuoMenuCommon;

const
  // Control types, as in 1.6's table at $4cd958; the property table masks on them.
  MT_FORM    = $001;
  MT_PANEL   = $002;
  MT_TEXT    = $004;
  MT_BUTTON  = $008;
  MT_EDIT    = $010;
  MT_CHECK   = $020;
  MT_RADIO   = $040;
  MT_COMBO   = $080;
  MT_LIST    = $100;
  MT_IMAGE   = $200;
  MT_DEFAULT = $400;
  MT_MEMO    = $800;   // Reforged addition
  MT_GROUP   = $1000;  // Reforged addition
  MT_TABS    = $2000;  // Reforged addition
  MT_PAGE    = $4000;  // Reforged addition
  MT_PROGRESS = $8000; // Reforged addition
  MT_STATUS  = $10000; // Reforged addition
  MT_POPUP   = $20000; // Reforged addition
  MT_ITEM    = $40000; // Reforged addition

  PT_STR  = 1;   // the types 1.6's GetProp returns
  PT_INT  = 2;
  PT_BOOL = 3;

type
  TMenu16Default = class(TControl)
  public
    Alignment   : Integer;
    constructor Create(AOwner : TComponent); override;
  end;

  // A label sized the VCL way (see FitText); LCL's AutoSize is off.
  TMenu16Label = class(TLabel)
  public
    procedure   FitText;
  end;

  TMenu16Item = class(TObject)
  public
    Name        : String;     // lower-case
    Ctrl        : TControl;
    Kind        : Integer;    // MT_*
    RawText     : String;     // the caption as written, when Symbol-font remapping changed it
    HasRaw      : Boolean;
  end;

  TMenu16 = class(TObject)
  private
    Items       : TList;      // TMenu16Item: the registry
    Created     : TList;      // every control made here, registered or not
    Protect     : TControl;   // not freed by FreeCtrl (form0 during "menu clear")
    Def         : TMenu16Default;
    DefStack    : TList;      // pushdef copies, oldest first
    FMenuButton : String;
    StrRes      : String;
    P           : TParList;   // the line Run is running
    function    Rest(Nr : Integer) : String;
    function    Find(const Name : String; out Item : TMenu16Item) : Boolean;
    function    FindCtrl(const Name : String) : TControl;
    function    IndexOfCtrl(C : TControl) : Integer;
    function    NameOf(C : TControl; out Name : String) : Boolean;
    function    AddCtrl(C : TControl; const Name : String; Kind : Integer) : TMenu16Item;
    procedure   RemoveCtrl(C : TControl);
    procedure   FreeCtrl(C : TControl);
    procedure   ClearMenu;
    procedure   FreeOrphans;
    procedure   ResetDefault;
    function    DefBox : TWinControl;
    procedure   SetDefParent(C : TWinControl);
    function    Form0 : TEuoMenuForm;
    procedure   Reparent(C : TControl; const Target : String);
    procedure   SetCaption(Item : TMenu16Item; C : TControl; const Str : String);
    function    CaptionOf(Item : TMenu16Item; C : TControl) : String;
    function    GetProp(Item : TMenu16Item; C : TControl; Kind : Integer; const PName : String;
                  out IVal : Integer; out BVal : Boolean) : Integer;
    procedure   SetProp(Item : TMenu16Item; C : TControl; Kind : Integer; const PName,
                  SVal : String; IVal : Int64);
    procedure   ShowRes(PType : Integer; IVal : Integer; BVal : Boolean);
    procedure   PushDef;
    procedure   PopDef;
    procedure   MenuClear;
    procedure   Activate(const Name : String);
    procedure   Get(const Name : String);
    procedure   _Set(const Name, Str : String);
    procedure   FormCreate(const Name : String; X,Y,W,H : Integer; const Cap : String);
    procedure   PanelCreate(const Name : String; X,Y,W,H : Integer);
    procedure   TextCreate(const Name : String; X,Y : Integer; const Str : String);
    procedure   ButtonCreate(const Name : String; X,Y,W,H : Integer; const Str : String);
    procedure   EditCreate(const Name : String; X,Y,W : Integer; const Str : String);
    procedure   MemoCreate(const Name : String; X,Y,W,H : Integer; const Str : String);
    procedure   GroupCreate(const Name : String; X,Y,W,H : Integer; const Str : String);
    procedure   TabsCreate(const Name : String; X,Y,W,H : Integer);
    procedure   PageCreate(const Name, TabsName, Str : String);
    procedure   ProgressCreate(const Name : String; X,Y,W,H : Integer);
    procedure   StatusCreate(const Name, Str : String);
    procedure   PopupCreate(const Name : String);
    procedure   ItemCreate(const Name, OwnerName, Str : String);
    procedure   FreeEntry(C : TControl);
    function    PopupName(P : TComponent) : String;
    procedure   SetPopup(C : TControl; const Name : String);
    procedure   ItemClick(Sender : TObject);
    procedure   CheckCreate(const Name : String; X,Y,W,H : Integer; C : Boolean;
                  const Str : String; Radio : Boolean);
    procedure   ComboCreate(const Name : String; X,Y,W : Integer);
    procedure   ListCreate(const Name : String; X,Y,W,H : Integer);
    procedure   ComboListSelect(const Name : String; Ind : Integer);
    procedure   ImageCreate(const Name : String; X,Y,W,H : Integer);
    function    FindImage(const Name : String; out Img : TImage) : Boolean;
    procedure   ShapeCreate(const Name : String; X,Y,W,H,ST,LW,LC,FC : Integer;
                  LineOn,FillOn : Boolean);
    procedure   RunWindow;
    procedure   RunFont;
    procedure   RunImage;
    procedure   FormClose(Sender : TObject; var CloseAction : TCloseAction);
    procedure   ButtonClick(Sender : TObject);
    procedure   ComboSelect(Sender : TObject);
  public
    MenuRes     : String;
    constructor Create;
    destructor  Destroy; override;
    procedure   ScriptStart;
    procedure   Run(Pars : TParList);
    function    GetMenuButton : String;
    procedure   SetMenuButton(const Value : String);
    function    RegistryCount : Integer;
    function    RegistryName(Index : Integer) : String;
    function    RegistryKind(Index : Integer) : Integer;
    function    RegistryCtrl(Index : Integer) : TControl;
    // LIST TOMENU / FROMMENU (see the header).
    procedure   ComboListAdd(const Name, Str : String);
    procedure   ComboListClear(const Name : String);
    function    HasEntries(const Name : String) : Boolean;
    procedure   MemoFill(const Name : String; Values : TStrings);
    function    ReadEntries(const Name : String; Values : TStrings) : Boolean;
  end;

function  Menu16PropCount : Integer;
procedure Menu16PropRow(Index : Integer; out Name : String; out PType, Mask : Integer);
// Reforged addition, for the MENU designer: how much taller F is for its status bar (0 with none).
function  Menu16StatusRoom(F : TCustomForm) : Integer;

implementation

uses
  ComCtrls,   // TPageControl, TTabSheet, TProgressBar: Reforged's tab control and progress bar
  Menus,      // TMainMenu, TPopupMenu, TMenuItem: Reforged's menus
  Win32Proc, Win32Int;   // LCL's own record of the last popup shown (ForgetShownPopup)

type
  // Reforged addition: the hidden stand-in that registers a popup or a menu item, which are not
  // controls. It owns its TPopupMenu or TMenuItem (so whichever is freed first, the other knows),
  // and sits, hidden and with no size, on the Surface of the form it belongs to.
  TMenu16Entry = class(TControl)
  private
    FForm       : TEuoMenuForm;   // the form it belongs to, or nil
    procedure   SetForm(F : TEuoMenuForm);
  protected
    procedure   Notification(AComponent : TComponent; Operation : TOperation); override;
  public
    Popup       : TPopupMenu;     // a popup's menu, or nil
    Item        : TMenuItem;      // an item, or nil
    Up          : TMenu16Entry;   // the popup or item it is under; nil for a menu-bar item
    constructor Create(AOwner : TComponent); override;
    destructor  Destroy; override;
    property    Form : TEuoMenuForm read FForm write SetForm;
  end;

  // Reforged addition: a progress bar whose filled part keeps its colour (PBM_SETBARCOLOR) when
  // LCL makes its window again (as Smooth does).
  TMenu16Bar = class(TProgressBar)
  private
    FBarColor   : TColor;
    procedure   SetBarColor(Value : TColor);
    procedure   SendBarColor;
  protected
    procedure   CreateWnd; override;
  public
    constructor Create(AOwner : TComponent); override;
    property    BarColor : TColor read FBarColor write SetBarColor;
  end;

  // Reforged addition: a status bar with one text (its caption), as tall as its font needs, that
  // makes the form whose Surface holds it taller by its height while it is shown (see Refit).
  TMenu16Status = class(TStatusBar)
  private
    FForm       : TEuoMenuForm;   // the form it made taller, or nil
    FRoom       : Integer;        // by how much
    procedure   Refit;
    procedure   FitHeight;
  protected
    procedure   TextChanged; override;
    procedure   FontChanged(Sender : TObject); override;
    procedure   SetParent(NewParent : TWinControl); override;
    procedure   VisibleChanged; override;
    procedure   BoundsChanged; override;
    procedure   Notification(AComponent : TComponent; Operation : TOperation); override;
  public
    constructor Create(AOwner : TComponent); override;
  end;

  TPropRow = record
    Name  : String;
    Id    : Integer;
    PType : Integer;
    Mask  : Integer;
  end;

const
  PI_ALIGNMENT = 0;  PI_CHECKED = 1;  PI_COLOR = 2;  PI_ENABLED = 3;  PI_FONTCOLOR = 4;
  PI_FONTNAME = 5;  PI_FONTSIZE = 6;  PI_FONTSTYLE = 7;  PI_CLIENTHEIGHT = 8;  PI_HEIGHT = 9;
  PI_LEFT = 10;  PI_PARENT = 11;  PI_CAPTION = 12;  PI_TEXT = 13;  PI_TOOLTIP = 14;  PI_TOP = 15;
  PI_VISIBLE = 16;  PI_CLIENTWIDTH = 17;  PI_WIDTH = 18;
  PI_SCROLLBARS = 19;  PI_WORDWRAP = 20;
  PI_PAGE = 21;  PI_TABVISIBLE = 22;  PI_TABPOSITION = 23;
  PI_MIN = 24;  PI_MAX = 25;  PI_POSITION = 26;  PI_BARCOLOR = 27;  PI_SMOOTH = 28;
  PI_POPUP = 29;  PI_ITEMTEXT = 30;  PI_ITEMENABLED = 31;  PI_ITEMVISIBLE = 32;  PI_ITEMCHECKED = 33;
  PI_OWNER = 34;

  PBM_SETBARCOLOR_ = WM_USER+9;   // the filled part's colour (CommCtrl's PBM_SETBARCOLOR)

  // The table at $4cd9d0, plus MT_MEMO wherever edit has the property, plus the memo's own
  // rows (Reforged additions) at the end. MT_GROUP (a Reforged addition) has a panel's
  // properties, its caption ("text") and the caption's font. MT_TABS and MT_PAGE (Reforged
  // additions) have the rows their bits are in, and their own rows at the end, and so does
  // MT_PROGRESS (Reforged addition). MT_STATUS (Reforged addition) has only rows of others:
  // what shows of colour and font, its text, and no position or size. MT_ITEM and MT_POPUP
  // (Reforged additions) have their own rows at the end; "popup" is the one row an existing type
  // gains (see the header).
  Props : array[0..34] of TPropRow = (
    (Name:'alignment'; Id:PI_ALIGNMENT;    PType:PT_INT;  Mask:$464),
    (Name:'checked';   Id:PI_CHECKED;      PType:PT_BOOL; Mask:$060),
    (Name:'color';     Id:PI_COLOR;        PType:PT_INT;  Mask:$5FF or MT_MEMO or MT_GROUP or MT_TABS or MT_PAGE or MT_PROGRESS or MT_STATUS),
    (Name:'enabled';   Id:PI_ENABLED;      PType:PT_BOOL; Mask:$3FF or MT_MEMO or MT_GROUP or MT_TABS or MT_PAGE or MT_PROGRESS),
    (Name:'fontcolor'; Id:PI_FONTCOLOR;    PType:PT_INT;  Mask:$5FC or MT_MEMO or MT_GROUP),
    (Name:'fontname';  Id:PI_FONTNAME;     PType:PT_STR;  Mask:$5FC or MT_MEMO or MT_GROUP or MT_TABS or MT_STATUS),
    (Name:'fontsize';  Id:PI_FONTSIZE;     PType:PT_INT;  Mask:$5FC or MT_MEMO or MT_GROUP or MT_TABS or MT_STATUS),
    (Name:'fontstyle'; Id:PI_FONTSTYLE;    PType:PT_INT;  Mask:$5FC or MT_MEMO or MT_GROUP or MT_TABS or MT_STATUS),
    (Name:'height';    Id:PI_CLIENTHEIGHT; PType:PT_INT;  Mask:MT_FORM),
    (Name:'height';    Id:PI_HEIGHT;       PType:PT_INT;  Mask:$3FE or MT_MEMO or MT_GROUP or MT_TABS or MT_PROGRESS),
    (Name:'left';      Id:PI_LEFT;         PType:PT_INT;  Mask:$3FF or MT_MEMO or MT_GROUP or MT_TABS or MT_PROGRESS),
    (Name:'parent';    Id:PI_PARENT;       PType:PT_STR;  Mask:$7FE or MT_MEMO or MT_GROUP or MT_TABS or MT_PAGE or MT_PROGRESS or MT_STATUS),
    (Name:'text';      Id:PI_CAPTION;      PType:PT_STR;  Mask:$06D or MT_GROUP or MT_PAGE or MT_STATUS),
    (Name:'text';      Id:PI_TEXT;         PType:PT_STR;  Mask:MT_EDIT or MT_MEMO),
    (Name:'tooltip';   Id:PI_TOOLTIP;      PType:PT_STR;  Mask:$3FF or MT_MEMO or MT_GROUP or MT_TABS or MT_PAGE or MT_PROGRESS or MT_STATUS),
    (Name:'top';       Id:PI_TOP;          PType:PT_INT;  Mask:$3FF or MT_MEMO or MT_GROUP or MT_TABS or MT_PROGRESS),
    (Name:'visible';   Id:PI_VISIBLE;      PType:PT_BOOL; Mask:$3FF or MT_MEMO or MT_GROUP or MT_TABS or MT_PROGRESS or MT_STATUS),
    (Name:'width';     Id:PI_CLIENTWIDTH;  PType:PT_INT;  Mask:MT_FORM),
    (Name:'width';     Id:PI_WIDTH;        PType:PT_INT;  Mask:$3FE or MT_MEMO or MT_GROUP or MT_TABS or MT_PROGRESS),
    (Name:'scrollbars'; Id:PI_SCROLLBARS;  PType:PT_INT;  Mask:MT_MEMO),
    (Name:'wordwrap';  Id:PI_WORDWRAP;     PType:PT_BOOL; Mask:MT_MEMO),
    (Name:'page';      Id:PI_PAGE;         PType:PT_INT;  Mask:MT_TABS),
    (Name:'visible';   Id:PI_TABVISIBLE;   PType:PT_BOOL; Mask:MT_PAGE),
    (Name:'tabposition'; Id:PI_TABPOSITION; PType:PT_INT; Mask:MT_TABS),
    (Name:'min';       Id:PI_MIN;          PType:PT_INT;  Mask:MT_PROGRESS),
    (Name:'max';       Id:PI_MAX;          PType:PT_INT;  Mask:MT_PROGRESS),
    (Name:'position';  Id:PI_POSITION;     PType:PT_INT;  Mask:MT_PROGRESS),
    (Name:'barcolor';  Id:PI_BARCOLOR;     PType:PT_INT;  Mask:MT_PROGRESS),
    (Name:'smooth';    Id:PI_SMOOTH;       PType:PT_BOOL; Mask:MT_PROGRESS),
    (Name:'popup';     Id:PI_POPUP;        PType:PT_STR;  Mask:$3FF or MT_MEMO or MT_GROUP or MT_TABS or MT_PAGE or MT_PROGRESS or MT_STATUS),
    (Name:'text';      Id:PI_ITEMTEXT;     PType:PT_STR;  Mask:MT_ITEM),
    (Name:'enabled';   Id:PI_ITEMENABLED;  PType:PT_BOOL; Mask:MT_ITEM),
    (Name:'visible';   Id:PI_ITEMVISIBLE;  PType:PT_BOOL; Mask:MT_ITEM),
    (Name:'checked';   Id:PI_ITEMCHECKED;  PType:PT_BOOL; Mask:MT_ITEM),
    (Name:'parent';    Id:PI_OWNER;        PType:PT_STR;  Mask:MT_ITEM or MT_POPUP));

  // "scrollbars" 0..3 as set; 3 is what MemoCreate gives a memo.
  MemoBars : array[0..3] of TScrollStyle = (ssNone, ssAutoHorizontal, ssAutoVertical, ssAutoBoth);

////////////////////////////////////////////////////////////////////////////////
// Reforged addition: a progress bar's position, kept inside its range.
procedure SetBarPosition(B : TProgressBar; V : Integer);
begin
  if V<B.Min then V:=B.Min;
  if V>B.Max then V:=B.Max;
  B.Position:=V;
end;

constructor TMenu16Bar.Create(AOwner : TComponent);
begin
  inherited Create(AOwner);
  FBarColor:=clHighlight;   // the classic bar's own colour
end;

procedure TMenu16Bar.SendBarColor;
begin
  if HandleAllocated then
    SendMessage(Handle,PBM_SETBARCOLOR_,0,LPARAM(ColorToRGB(FBarColor)));
end;

procedure TMenu16Bar.SetBarColor(Value : TColor);
begin
  FBarColor:=Value;
  SendBarColor;
  Invalidate;
end;

procedure TMenu16Bar.CreateWnd;
begin
  inherited CreateWnd;
  SendBarColor;
end;

////////////////////////////////////////////////////////////////////////////////
// Reforged addition: the status bar.

// The form whose Surface Box is, or nil.
function SurfaceForm(Box : TWinControl) : TEuoMenuForm;
begin
  Result:=nil;
  if (Box<>nil) and (Box.Owner is TEuoMenuForm) and (TEuoMenuForm(Box.Owner).Surface=Box) then
    Result:=TEuoMenuForm(Box.Owner);
end;

// The form that holds Box, however deep: walked up to a Surface (a hosted Surface, as the MENU
// designer's canvas has, is no longer on its form).
function FormOfBox(Box : TWinControl) : TEuoMenuForm;
begin
  Result:=nil;
  while (Box<>nil) and (Result=nil) do
  begin
    if Box is TEuoMenuForm then Result:=TEuoMenuForm(Box)
    else Result:=SurfaceForm(Box);
    Box:=Box.Parent;
  end;
end;

// The status bar on F, or nil.
function StatusOf(F : TEuoMenuForm) : TMenu16Status;
var
  Cnt : Integer;
begin
  Result:=nil;
  if F=nil then Exit;
  for Cnt:=0 to F.Surface.ControlCount-1 do
    if F.Surface.Controls[Cnt] is TMenu16Status then Exit(TMenu16Status(F.Surface.Controls[Cnt]));
end;

function Menu16StatusRoom(F : TCustomForm) : Integer;
var
  S : TMenu16Status;
begin
  Result:=0;
  if not (F is TEuoMenuForm) then Exit;
  S:=StatusOf(TEuoMenuForm(F));
  if (S<>nil) and (S.FForm=F) then Result:=S.FRoom;
end;

// The height Windows' status bar takes for a font (comctl32: the text height, the internal leading
// or 2 if none, two borders and 2).
function StatusHeightFor(Fnt : HFONT) : Integer;
var
  DC  : HDC;
  Old : HGDIOBJ;
  TM  : Windows.TTextMetric;
  Lead : Integer;
begin
  DC:=GetDC(0);
  Old:=SelectObject(DC,Fnt);
  GetTextMetrics(DC,TM);
  SelectObject(DC,Old);
  ReleaseDC(0,DC);
  Lead:=TM.tmInternalLeading;
  if Lead=0 then Lead:=2;
  Result:=TM.tmHeight+Lead+2*GetSystemMetrics(SM_CYBORDER)+2;
end;

var
  WindowsStatusH : Integer = 0;   // Windows' own status bar height, measured once

// Windows' own status bar height: the same for the system's status font.
function WindowsStatusHeight : Integer;
var
  NCM : TNONCLIENTMETRICS;
  Fnt : HFONT;
begin
  if WindowsStatusH=0 then
  begin
    FillChar(NCM,SizeOf(NCM),0);
    NCM.cbSize:=SizeOf(NCM);
    if SystemParametersInfo(SPI_GETNONCLIENTMETRICS,SizeOf(NCM),@NCM,0) then
    begin
      Fnt:=CreateFontIndirect(NCM.lfStatusFont);
      WindowsStatusH:=StatusHeightFor(Fnt);
      DeleteObject(Fnt);
    end
    else WindowsStatusH:=22;   // what it is with the default Windows 10/11 settings
  end;
  Result:=WindowsStatusH;
end;

constructor TMenu16Status.Create(AOwner : TComponent);
begin
  inherited Create(AOwner);
  SimplePanel:=True;
  SizeGrip:=False;   // a MENU window can't be resized
  AutoSize:=False;   // LCL's would keep Windows' own height whatever the font
  FitHeight;
end;

procedure TMenu16Status.FitHeight;
var
  H : Integer;
begin
  H:=StatusHeightFor(Font.Reference.Handle);
  if H<WindowsStatusHeight then H:=WindowsStatusHeight;
  Height:=H;
end;

// Makes the form it is on taller by its height while it is shown, and gives the room back to a
// form it leaves. The state is updated first: changing a form's height moves the bar, and the
// BoundsChanged that follows must find nothing left to do.
procedure TMenu16Status.Refit;
var
  NewForm : TEuoMenuForm;
  NewRoom : Integer;
  OldForm : TEuoMenuForm;
  OldRoom : Integer;
begin
  NewForm:=SurfaceForm(Parent);
  if (NewForm<>nil) and (csDestroying in NewForm.ComponentState) then NewForm:=nil;
  if (NewForm<>nil) and Visible then NewRoom:=Height else NewRoom:=0;
  if (NewForm=FForm) and (NewRoom=FRoom) then Exit;

  OldForm:=FForm;
  OldRoom:=FRoom;
  if OldForm<>NewForm then
  begin
    if OldForm<>nil then OldForm.RemoveFreeNotification(Self);
    if NewForm<>nil then NewForm.FreeNotification(Self);
  end;
  FForm:=NewForm;
  FRoom:=NewRoom;

  if OldForm=NewForm then
    NewForm.ClientHeight:=NewForm.ClientHeight+NewRoom-OldRoom
  else
  begin
    if (OldForm<>nil) and not (csDestroying in OldForm.ComponentState) then
      OldForm.ClientHeight:=OldForm.ClientHeight-OldRoom;
    if NewForm<>nil then NewForm.ClientHeight:=NewForm.ClientHeight+NewRoom;
  end;
end;

procedure TMenu16Status.TextChanged;
begin
  inherited TextChanged;
  SimpleText:=Caption;
end;

procedure TMenu16Status.FontChanged(Sender : TObject);
begin
  inherited FontChanged(Sender);
  FitHeight;
end;

procedure TMenu16Status.SetParent(NewParent : TWinControl);
begin
  inherited SetParent(NewParent);
  Refit;
end;

procedure TMenu16Status.VisibleChanged;
begin
  inherited VisibleChanged;
  Refit;
end;

procedure TMenu16Status.BoundsChanged;
begin
  inherited BoundsChanged;
  Refit;
end;

procedure TMenu16Status.Notification(AComponent : TComponent; Operation : TOperation);
begin
  inherited Notification(AComponent,Operation);
  if (Operation=opRemove) and (AComponent=FForm) then
  begin
    FForm:=nil;
    FRoom:=0;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Reforged addition: menus (see the header).

// A menu bar or a popup of this thread is open: Windows' menu loop runs below us.
function InMenuMode : Boolean;
begin
  Result:=MenuLoopOpen;
end;

// LCL keeps the last popup shown on its application window (for the WM_COMMAND of its click) and
// never clears it: a popup about to be freed must not stay there.
{$push}{$warn 5044 off}   // AppHandle is Windows-only: so is this unit
procedure ForgetShownPopup(P : TPopupMenu);
var
  Info : PWin32WindowInfo;
begin
  if (P=nil) or (Win32WidgetSet=nil) or (Win32WidgetSet.AppHandle=0) then Exit;
  Info:=GetWin32WindowInfo(Win32WidgetSet.AppHandle);
  if (Info<>nil) and (Info^.PopupMenu=P) then Info^.PopupMenu:=nil;
end;
{$pop}

constructor TMenu16Entry.Create(AOwner : TComponent);
begin
  inherited Create(AOwner);
  Visible:=False;
  SetBounds(0,0,0,0);
end;

destructor TMenu16Entry.Destroy;
begin
  if Popup<>nil then ForgetShownPopup(Popup);
  Form:=nil;
  inherited Destroy;   // frees the owned TPopupMenu or TMenuItem, which leaves its menu
end;

procedure TMenu16Entry.SetForm(F : TEuoMenuForm);
begin
  if FForm=F then Exit;
  if FForm<>nil then FForm.RemoveFreeNotification(Self);
  FForm:=F;
  if FForm<>nil then FForm.FreeNotification(Self);
end;

procedure TMenu16Entry.Notification(AComponent : TComponent; Operation : TOperation);
begin
  inherited Notification(AComponent,Operation);
  if Operation<>opRemove then Exit;
  if AComponent=FForm then FForm:=nil;
  if AComponent=Item then Item:=nil;     // freed by its menu (a form's bar freed with its form)
  if AComponent=Popup then Popup:=nil;
end;

// A form's menu bar, attached or not (FitBar), made when Make and there is none (FitBar attaches
// it), or nil. The form owns it.
function BarOf(F : TEuoMenuForm; Make : Boolean) : TMainMenu;
var
  Cnt : Integer;
begin
  Result:=nil;
  if F=nil then Exit;
  if F.Menu<>nil then Exit(F.Menu);
  for Cnt:=0 to F.ComponentCount-1 do
    if F.Components[Cnt] is TMainMenu then Exit(TMainMenu(F.Components[Cnt]));
  if Make then Result:=TMainMenu.Create(F);
end;

// The form's inside back to Keep, the height read before a change to its menu bar. The bar is
// redrawn first, so that Windows lays it out now (a bar that wraps, or one that is taken away,
// changes the inside at once, not at LCL's next idle); then the window is sized in Windows itself,
// since LCL may still hold the inside it had before and see nothing to change.
procedure KeepInside(F : TEuoMenuForm; Keep : Integer);
var
  R  : TRect;
  WR : TRect;
begin
  if (F=nil) or (csDestroying in F.ComponentState) or not F.HandleAllocated then Exit;
  DrawMenuBar(F.Handle);
  GetClientRect(F.Handle,R);
  if R.Bottom-R.Top=Keep then Exit;
  GetWindowRect(F.Handle,WR);
  SetWindowPos(F.Handle,0,0,0,WR.Right-WR.Left,WR.Bottom-WR.Top+Keep-(R.Bottom-R.Top),
    SWP_NOMOVE or SWP_NOZORDER or SWP_NOACTIVATE);
end;

// After a change to a form's menu bar (Keep: its inside before): a bar is attached while it has an
// item that shows, and taken away otherwise (an attached bar with nothing to show collapses at
// Windows' next layout, and the inside would grow with it); with no item left it is freed. The
// inside stays Keep. Not while a menu is open: the bar may be the one open (FreeLater calls this
// again once it is closed).
procedure FitBar(F : TEuoMenuForm; Keep : Integer);
var
  MM    : TMainMenu;
  Cnt   : Integer;
  Shows : Boolean;
begin
  if (F=nil) or (csDestroying in F.ComponentState) or InMenuMode then Exit;
  MM:=BarOf(F,False);
  if MM<>nil then
  begin
    Shows:=False;
    for Cnt:=0 to MM.Items.Count-1 do
      if MM.Items[Cnt].Visible then Shows:=True;
    if Shows and (F.Menu<>MM) then F.Menu:=MM
    else if not Shows and (F.Menu=MM) then
    begin
      F.Menu:=nil;
      if F.HandleAllocated then Windows.SetMenu(F.Handle,0);   // LCL leaves Windows' bar attached
    end;
    if MM.Items.Count=0 then MM.Free;
  end;
  KeepInside(F,Keep);
end;

type
  // Entries freed while a menu was open, freed once none is (a timer: Windows' menu loop goes on
  // dispatching its ticks, and nothing is freed until the loop has ended).
  TMenu16Later = class
  private
    List  : TList;
    Timer : TTimer;
    procedure Tick(Sender : TObject);
  public
    constructor Create;
    destructor  Destroy; override;
    procedure   Add(E : TMenu16Entry);
    procedure   FreeAll;
  end;

var
  Later : TMenu16Later = nil;

constructor TMenu16Later.Create;
begin
  inherited Create;
  List:=TList.Create;
  Timer:=TTimer.Create(nil);
  Timer.Enabled:=False;
  Timer.Interval:=50;
  Timer.OnTimer:=Tick;
end;

destructor TMenu16Later.Destroy;
begin
  FreeAll;
  Timer.Free;
  List.Free;
  inherited Destroy;
end;

procedure TMenu16Later.Add(E : TMenu16Entry);
begin
  List.Add(E);
  Timer.Enabled:=True;
end;

// In the order they came, which is deepest first; then their forms' bars fitted, each form keeping
// the inside it had before (read first: the items still show until they are freed).
procedure TMenu16Later.FreeAll;
var
  Forms : TList;
  Keeps : array of Integer;
  E     : TMenu16Entry;
  Cnt   : Integer;
begin
  Timer.Enabled:=False;
  Forms:=TList.Create;
  try
    for Cnt:=0 to List.Count-1 do
    begin
      E:=TMenu16Entry(List[Cnt]);
      if (E.Form<>nil) and (Forms.IndexOf(E.Form)<0) then
      begin
        Forms.Add(E.Form);
        SetLength(Keeps,Forms.Count);
        Keeps[Forms.Count-1]:=E.Form.ClientHeight;
      end;
    end;
    while List.Count>0 do
    begin
      E:=TMenu16Entry(List[0]);
      List.Delete(0);
      E.Free;
    end;
    for Cnt:=0 to Forms.Count-1 do
      FitBar(TEuoMenuForm(Forms[Cnt]),Keeps[Cnt]);
  finally
    Forms.Free;
  end;
end;

procedure TMenu16Later.Tick(Sender : TObject);
begin
  if not InMenuMode then FreeAll;
end;

// Frees E now, or, while a menu is open, closes it and frees E once it has closed.
procedure FreeLater(E : TMenu16Entry);
var
  F    : TEuoMenuForm;
  Keep : Integer;
begin
  if InMenuMode then
  begin
    if Later=nil then Later:=TMenu16Later.Create;
    Later.Add(E);
    EndMenu;
    Exit;
  end;
  F:=E.Form;
  Keep:=0;
  if F<>nil then Keep:=F.ClientHeight;   // before: the item still shows
  E.Free;
  FitBar(F,Keep);
end;

////////////////////////////////////////////////////////////////////////////////
function FindProp(const PName : String; Kind : Integer) : Integer;
var
  Cnt   : Integer;
  Lower : String;
begin
  Lower:=LowerCase(PName);
  for Cnt:=Low(Props) to High(Props) do
    if (Props[Cnt].Name=Lower) and ((Props[Cnt].Mask and Kind)<>0) then Exit(Cnt);
  Result:=-1;
end;

////////////////////////////////////////////////////////////////////////////////
function Menu16PropCount : Integer;
begin
  Result:=Length(Props);
end;

procedure Menu16PropRow(Index : Integer; out Name : String; out PType, Mask : Integer);
begin
  Name:=Props[Low(Props)+Index].Name;
  PType:=Props[Low(Props)+Index].PType;
  Mask:=Props[Low(Props)+Index].Mask;
end;

////////////////////////////////////////////////////////////////////////////////
// How much bigger a form's client area ends up than asked for. 1.6 sets the client size
// while the form still has its default sizeable frame, then gives it a single frame; VCL
// keeps the outer size, so the client area grows by the difference between the two frames
// (10 px each way on Windows 10/11).
function FrameGrowth : Integer;
var
  Sizeable : TRect;
  Single   : TRect;
begin
  Sizeable:=Rect(0,0,100,100);
  Single:=Sizeable;
  AdjustWindowRectEx(@Sizeable,WS_CAPTION or WS_THICKFRAME or WS_SYSMENU or
    WS_MINIMIZEBOX or WS_MAXIMIZEBOX,False,0);
  AdjustWindowRectEx(@Single,WS_CAPTION or WS_SYSMENU or WS_MINIMIZEBOX,False,0);
  Result:=(Sizeable.Right-Sizeable.Left)-(Single.Right-Single.Left);
end;

////////////////////////////////////////////////////////////////////////////////
// Windows keeps a captioned window at least SM_CXMINTRACK x SM_CYMINTRACK. VCL put a form's
// size on its window at once and read the clamped size back (a form asked for 10 px is 130
// px wide); LCL keeps the size asked for while the window is hidden, so the clamp is done here.
function MinClient(Horizontal : Boolean) : Integer;
var
  Frame : TRect;
begin
  Frame:=Rect(0,0,0,0);
  AdjustWindowRectEx(@Frame,WS_CAPTION or WS_SYSMENU or WS_MINIMIZEBOX,False,0);
  if Horizontal then Result:=GetSystemMetrics(SM_CXMINTRACK)-(Frame.Right-Frame.Left)
  else Result:=GetSystemMetrics(SM_CYMINTRACK)-(Frame.Bottom-Frame.Top);
end;

procedure SetFormClientWidth(F : TCustomForm; W : Integer);
begin
  if W<MinClient(True) then W:=MinClient(True);
  F.ClientWidth:=W;
end;

procedure SetFormClientHeight(F : TCustomForm; H : Integer);
begin
  if H<MinClient(False) then H:=MinClient(False);
  F.ClientHeight:=H+Menu16StatusRoom(F);   // Reforged addition: a status bar's room below
end;

////////////////////////////////////////////////////////////////////////////////
// The Delphi set TFontStyles as 1.6 reads and writes it: bit 1 bold, 2 italic, 4 underline,
// 8 strike-out.
function StyleToInt(S : TFontStyles) : Integer;
begin
  Result:=0;
  if fsBold in S then Result:=Result or 1;
  if fsItalic in S then Result:=Result or 2;
  if fsUnderline in S then Result:=Result or 4;
  if fsStrikeOut in S then Result:=Result or 8;
end;

function IntToStyle(V : Integer) : TFontStyles;
begin
  Result:=[];
  if V and 1<>0 then Include(Result,fsBold);
  if V and 2<>0 then Include(Result,fsItalic);
  if V and 4<>0 then Include(Result,fsUnderline);
  if V and 8<>0 then Include(Result,fsStrikeOut);
end;

////////////////////////////////////////////////////////////////////////////////
procedure SetSymbolCharSet(F : TFont);
begin
  if IsSymbolFontName(F.Name) then F.CharSet:=SYMBOL_CHARSET
  else F.CharSet:=DEFAULT_CHARSET;
end;

////////////////////////////////////////////////////////////////////////////////
// A check box's alignment as 1.6 reads and writes it is mirrored (0 <-> 1); a radio
// button's is not.
function SwapAlign(V : Integer) : Integer;
begin
  case V of
    0: Result:=1;
    1: Result:=0;
  else Result:=V;
  end;
end;

// Tag holds the value as written; on screen 0 is text on the left, anything else on the
// right (VCL indexed past its two-entry table for 2 and got the right).
procedure ApplyCheckAlign(C : TControl);
var
  A : TLeftRight;
begin
  if C.Tag=0 then A:=taLeftJustify else A:=taRightJustify;
  if C is TRadioButton then TRadioButton(C).Alignment:=A
  else TCheckBox(C).Alignment:=A;
end;

////////////////////////////////////////////////////////////////////////////////
// Controls on a form live on its Surface panel; to the script the form is their parent.
function ParentOf(C : TControl) : TWinControl;
begin
  Result:=C.Parent;
  if (Result<>nil) and (Result.Owner is TEuoMenuForm) and
     (TEuoMenuForm(Result.Owner).Surface=Result) then
    Result:=TEuoMenuForm(Result.Owner);
end;

function ContainerOf(C : TWinControl) : TWinControl;
begin
  Result:=C;
  if C is TEuoMenuForm then Result:=TEuoMenuForm(C).Surface;
end;

////////////////////////////////////////////////////////////////////////////////
// VCL's TCustomEdit.AdjustHeight: the font's text height plus 8 border pixels.
procedure FitEdit(E : TEdit);
var
  DC  : HDC;
  Old : HGDIOBJ;
  TM  : Windows.TTextMetric;
begin
  DC:=GetDC(0);
  Old:=SelectObject(DC,E.Font.Reference.Handle);
  GetTextMetrics(DC,TM);
  SelectObject(DC,Old);
  ReleaseDC(0,DC);
  E.Height:=TM.tmHeight+GetSystemMetrics(SM_CYBORDER)*8;
end;

////////////////////////////////////////////////////////////////////////////////
// VCL's TCustomLabel.AdjustBounds: the text measured with DrawText on the screen, the label
// resized to it; a right-aligned label keeps its right edge. An empty text measures as a space.
procedure TMenu16Label.FitText;
var
  DC    : HDC;
  Old   : HGDIOBJ;
  R     : TRect;
  S     : UnicodeString;
  X     : Integer;
  Flags : Cardinal;
begin
  S:=UTF8Decode(Caption);
  if (S='') or (ShowAccelChar and (S='&')) then S:=S+' ';
  Flags:=DT_EXPANDTABS or DT_CALCRECT;
  if WordWrap then Flags:=Flags or DT_WORDBREAK;
  if not ShowAccelChar then Flags:=Flags or DT_NOPREFIX;
  R:=Rect(0,0,Width,Height);
  DC:=GetDC(0);
  Old:=SelectObject(DC,Font.Reference.Handle);
  DrawTextW(DC,PWideChar(S),Length(S),R,Flags);
  SelectObject(DC,Old);
  ReleaseDC(0,DC);
  X:=Left;
  if Alignment=taRightJustify then Inc(X,Width-R.Right);
  SetBounds(X,Top,R.Right,R.Bottom);
end;

////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////

constructor TMenu16Default.Create(AOwner : TComponent);
begin
  inherited Create(AOwner);
  Visible:=False;
  SetBounds(0,0,0,0);
end;

////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////

constructor TMenu16.Create;
begin
  inherited Create;
  Items:=TList.Create;
  Created:=TList.Create;
  DefStack:=TList.Create;
  Def:=TMenu16Default.Create(nil);
  ResetDefault;
end;

////////////////////////////////////////////////////////////////////////////////
destructor TMenu16.Destroy;
begin
  Protect:=nil;
  ClearMenu;
  FreeOrphans;
  Def.Free;
  DefStack.Free;
  Created.Free;
  Items.Free;
  inherited Destroy;
end;

////////////////////////////////////////////////////////////////////////////////
// TOldParser.Clear: a stopped script starting.
procedure TMenu16.ScriptStart;
begin
  Protect:=nil;
  ClearMenu;
  MenuRes:='';
  FormCreate('form0',100,100,295,170,'EUO Menu');
end;

////////////////////////////////////////////////////////////////////////////////
function TMenu16.GetMenuButton : String;
begin
  if FMenuButton='form0' then Result:='CLOSED'
  else Result:=FMenuButton;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TMenu16.SetMenuButton(const Value : String);
begin
  FMenuButton:=Value;
end;

////////////////////////////////////////////////////////////////////////////////
// The registry in registration order, read-only (see the unit header).
function TMenu16.RegistryCount : Integer;
begin
  Result:=Items.Count;
end;

function TMenu16.RegistryName(Index : Integer) : String;
begin
  Result:=TMenu16Item(Items[Index]).Name;
end;

function TMenu16.RegistryKind(Index : Integer) : Integer;
begin
  Result:=TMenu16Item(Items[Index]).Kind;
end;

function TMenu16.RegistryCtrl(Index : Integer) : TControl;
begin
  Result:=TMenu16Item(Items[Index]).Ctrl;
end;

////////////////////////////////////////////////////////////////////////////////
// TOldParser.GetParStr: the words from Nr on, as one string.
function TMenu16.Rest(Nr : Integer) : String;
var
  Cnt : Integer;
begin
  Result:='';
  for Cnt:=Nr to Integer(P.Count)-1 do
    Result:=Result+P[Cnt].Str+' ';
  Result:=Trim(Result);
end;

////////////////////////////////////////////////////////////////////////////////
// The registry.
function TMenu16.Find(const Name : String; out Item : TMenu16Item) : Boolean;
var
  Cnt   : Integer;
  Lower : String;
begin
  Lower:=LowerCase(Name);
  for Cnt:=0 to Items.Count-1 do
  begin
    Item:=TMenu16Item(Items[Cnt]);
    if Item.Name=Lower then Exit(True);
  end;
  Item:=nil;
  Result:=False;
end;

function TMenu16.FindCtrl(const Name : String) : TControl;
var
  Item : TMenu16Item;
begin
  if Find(Name,Item) then Result:=Item.Ctrl
  else Result:=nil;
end;

function TMenu16.IndexOfCtrl(C : TControl) : Integer;
begin
  for Result:=0 to Items.Count-1 do
    if TMenu16Item(Items[Result]).Ctrl=C then Exit;
  Result:=-1;
end;

function TMenu16.NameOf(C : TControl; out Name : String) : Boolean;
var
  Cnt : Integer;
begin
  Cnt:=IndexOfCtrl(C);
  Result:=(C<>nil) and (Cnt>=0);
  if Result then Name:=TMenu16Item(Items[Cnt]).Name;
end;

function TMenu16.AddCtrl(C : TControl; const Name : String; Kind : Integer) : TMenu16Item;
var
  Dup : TMenu16Item;
begin
  Result:=nil;
  if (C=nil) or (Name='') then Exit;
  if IndexOfCtrl(C)>=0 then Exit;
  if Find(Name,Dup) then Exit;
  Result:=TMenu16Item.Create;
  Result.Name:=LowerCase(Name);
  Result.Ctrl:=C;
  Result.Kind:=Kind;
  Items.Add(Result);
end;

////////////////////////////////////////////////////////////////////////////////
// TObjMgr's RemoveByPtr: unregister C, then free it (FreeCtrl).
procedure TMenu16.RemoveCtrl(C : TControl);
var
  Cnt : Integer;
begin
  Cnt:=IndexOfCtrl(C);
  if Cnt<0 then Exit;
  TMenu16Item(Items[Cnt]).Free;
  Items.Delete(Cnt);
  FreeCtrl(C);
end;

////////////////////////////////////////////////////////////////////////////////
// TObjMgr's FreeItem: detach every child, removing the registered ones; then free C
// unless it is protected. An unregistered child is only detached (FreeOrphans frees it
// with the interpreter).
procedure TMenu16.FreeCtrl(C : TControl);
var
  Box   : TWinControl;
  Child : TControl;
begin
  // Reforged addition: a popup or a menu item goes with every entry under it (FreeEntry)
  if C is TMenu16Entry then
  begin
    FreeEntry(C);
    Exit;
  end;
  if C is TWinControl then
  begin
    Box:=ContainerOf(TWinControl(C));
    while Box.ControlCount>0 do
    begin
      Child:=Box.Controls[0];
      Child.Parent:=nil;
      RemoveCtrl(Child);
    end;
  end;
  if C=Protect then Exit;
  Created.Remove(C);
  C.Free;
end;

////////////////////////////////////////////////////////////////////////////////
// Reforged addition: a popup or an item, after every entry under it, registered or not, deepest
// first (a TMenuItem would free sub-items whose entries still point at them); freed now, or once
// no menu is open (FreeLater).
procedure TMenu16.FreeEntry(C : TControl);
var
  E     : TMenu16Entry;
  Found : TControl;
  Cnt   : Integer;
begin
  E:=TMenu16Entry(C);
  repeat
    Found:=nil;
    for Cnt:=Created.Count-1 downto 0 do
      if (TObject(Created[Cnt]) is TMenu16Entry) and (TMenu16Entry(Created[Cnt]).Up=E) then
      begin
        Found:=TControl(Created[Cnt]);
        Break;
      end;
    if Found<>nil then
      if IndexOfCtrl(Found)>=0 then RemoveCtrl(Found)   // unregisters it, then back here
      else FreeEntry(Found);
  until Found=nil;
  Created.Remove(E);
  E.Parent:=nil;
  FreeLater(E);
end;

////////////////////////////////////////////////////////////////////////////////
// TMenu2Obj.Clear ($4af344).
procedure TMenu16.ClearMenu;
var
  Cnt : Integer;
begin
  while Items.Count>0 do
    RemoveCtrl(TMenu16Item(Items[0]).Ctrl);
  for Cnt:=0 to DefStack.Count-1 do
    TObject(DefStack[Cnt]).Free;
  DefStack.Clear;
  ResetDefault;
  FMenuButton:='';
  StrRes:='';
end;

////////////////////////////////////////////////////////////////////////////////
procedure TMenu16.FreeOrphans;
var
  Cnt : Integer;
begin
  for Cnt:=Created.Count-1 downto 0 do
    TControl(Created[Cnt]).Parent:=nil;
  for Cnt:=Created.Count-1 downto 0 do
    TControl(Created[Cnt]).Free;
  Created.Clear;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TMenu16.ResetDefault;
begin
  Def.Alignment:=0;
  Def.Color:=clBtnFace;
  Def.Font.Name:='Arial';
  Def.Font.Size:=10;
  Def.Font.Style:=[];
  Def.Font.Color:=clBlack;
  SetSymbolCharSet(Def.Font);
  Def.Parent:=nil;
end;

////////////////////////////////////////////////////////////////////////////////
function TMenu16.DefBox : TWinControl;
begin
  Result:=Def.Parent;
end;

procedure TMenu16.SetDefParent(C : TWinControl);
begin
  if C=nil then Def.Parent:=nil
  else Def.Parent:=ContainerOf(C);
end;

function TMenu16.Form0 : TEuoMenuForm;
var
  C : TControl;
begin
  C:=FindCtrl('form0');
  if C is TEuoMenuForm then Result:=TEuoMenuForm(C)
  else Result:=nil;
end;

////////////////////////////////////////////////////////////////////////////////
// "setprop c parent p" / "setdef parent p": into a registered windowed control.
procedure TMenu16.Reparent(C : TControl; const Target : String);
var
  T   : TControl;
  Box : TWinControl;
  Up  : TWinControl;
begin
  T:=FindCtrl(Target);
  if not (T is TWinControl) then Exit;
  // Reforged addition: a status bar goes only onto a form, one that has no other
  if C is TMenu16Status then
  begin
    if not (T is TEuoMenuForm) then Exit;
    if (StatusOf(TEuoMenuForm(T))<>nil) and (StatusOf(TEuoMenuForm(T))<>C) then Exit;
  end;
  // Reforged addition: a tab control takes only pages, and a page goes only into a tab control
  // (LCL lets other controls into a TPageControl, where they cover its pages)
  if (T is TPageControl)<>(C is TTabSheet) then Exit;
  Box:=ContainerOf(TWinControl(T));
  Up:=Box;
  while Up<>nil do
  begin
    if Up=C then Exit;   // into itself or one of its own children
    Up:=Up.Parent;
  end;
  try
    C.Parent:=Box;
  except
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TMenu16.SetCaption(Item : TMenu16Item; C : TControl; const Str : String);
var
  Shown : String;
begin
  if C is TEuoMenuForm then Shown:=Str
  else Shown:=RemapForSymbolFont(Str,C.Font.Name);
  C.Caption:=Shown;
  if C is TMenu16Label then TMenu16Label(C).FitText;
  if Item<>nil then
  begin
    Item.RawText:=Str;
    Item.HasRaw:=Shown<>Str;
  end;
end;

function TMenu16.CaptionOf(Item : TMenu16Item; C : TControl) : String;
begin
  if (Item<>nil) and Item.HasRaw then Result:=Item.RawText
  else Result:=C.Caption;
end;

////////////////////////////////////////////////////////////////////////////////
// GetProp ($4aeca0). Returns the property's type, 0 if C has no such property.
function TMenu16.GetProp(Item : TMenu16Item; C : TControl; Kind : Integer;
  const PName : String; out IVal : Integer; out BVal : Boolean) : Integer;
var
  Row  : Integer;
  Name : String;
begin
  IVal:=0;
  BVal:=False;
  Row:=FindProp(PName,Kind);
  if Row<0 then Exit(0);
  Result:=Props[Row].PType;

  case Props[Row].Id of
    PI_ALIGNMENT:
      if C is TMenu16Default then IVal:=TMenu16Default(C).Alignment
      else if Kind=MT_CHECK then IVal:=SwapAlign(C.Tag)
      else if Kind=MT_RADIO then IVal:=C.Tag
      else IVal:=Ord(TLabel(C).Alignment);
    PI_CHECKED:
      if C is TRadioButton then BVal:=TRadioButton(C).Checked
      else BVal:=TCheckBox(C).Checked;
    PI_COLOR:        IVal:=ColorToVcl(C.Color);
    PI_ENABLED:      BVal:=C.Enabled;
    PI_FONTCOLOR:    IVal:=ColorToVcl(C.Font.Color);
    PI_FONTNAME:     StrRes:=C.Font.Name;
    PI_FONTSIZE:     IVal:=C.Font.Size;
    PI_FONTSTYLE:    IVal:=StyleToInt(C.Font.Style);
    PI_CLIENTHEIGHT: IVal:=TCustomForm(C).ClientHeight;
    PI_HEIGHT:       IVal:=C.Height;
    PI_LEFT:         IVal:=C.Left;
    PI_PARENT:       if NameOf(ParentOf(C),Name) then StrRes:=Name;
    PI_CAPTION:      StrRes:=CaptionOf(Item,C);
    PI_TEXT:
      if Kind=MT_MEMO then
        StrRes:=ReplaceStr(ReplaceStr(TMemo(C).Text,#13#10,'$'),#10,'$')
      else StrRes:=TEdit(C).Text;
    PI_TOOLTIP:      StrRes:=C.Hint;
    PI_TOP:          IVal:=C.Top;
    PI_VISIBLE:      BVal:=C.Visible;
    PI_CLIENTWIDTH:  IVal:=TCustomForm(C).ClientWidth;
    PI_WIDTH:        IVal:=C.Width;
    PI_SCROLLBARS:
      case TMemo(C).ScrollBars of
        ssHorizontal, ssAutoHorizontal: IVal:=1;
        ssVertical, ssAutoVertical:     IVal:=2;
        ssBoth, ssAutoBoth:             IVal:=3;
      end;
    PI_WORDWRAP:     BVal:=TMemo(C).WordWrap;
    PI_PAGE:         IVal:=TPageControl(C).ActivePageIndex+1;
    PI_TABVISIBLE:   BVal:=TTabSheet(C).TabVisible;
    PI_TABPOSITION:  IVal:=Ord(TPageControl(C).TabPosition);
    PI_MIN:          IVal:=TProgressBar(C).Min;
    PI_MAX:          IVal:=TProgressBar(C).Max;
    PI_POSITION:     IVal:=TProgressBar(C).Position;
    PI_BARCOLOR:     IVal:=ColorToVcl(TMenu16Bar(C).BarColor);
    PI_SMOOTH:       BVal:=TProgressBar(C).Smooth;
    PI_POPUP:        StrRes:=PopupName(C.PopupMenu);
    PI_ITEMTEXT:     if TMenu16Entry(C).Item<>nil then StrRes:=TMenu16Entry(C).Item.Caption;
    PI_ITEMENABLED:  BVal:=(TMenu16Entry(C).Item<>nil) and TMenu16Entry(C).Item.Enabled;
    PI_ITEMVISIBLE:  BVal:=(TMenu16Entry(C).Item<>nil) and TMenu16Entry(C).Item.Visible;
    PI_ITEMCHECKED:  BVal:=(TMenu16Entry(C).Item<>nil) and TMenu16Entry(C).Item.Checked;
    PI_OWNER:
      if TMenu16Entry(C).Up<>nil then
      begin
        if NameOf(TMenu16Entry(C).Up,Name) then StrRes:=Name;
      end
      else if NameOf(TMenu16Entry(C).Form,Name) then StrRes:=Name;
  end;

  // Reforged addition: a form's height is the space above its status bar.
  if Props[Row].Id=PI_CLIENTHEIGHT then Dec(IVal,Menu16StatusRoom(TCustomForm(C)));
end;

////////////////////////////////////////////////////////////////////////////////
// SETPROP/SETDEF: read the property first (its type, and the last string result as a side
// effect, as in 1.6), then write it. Strings take SVal; integers the low 32 bits of IVal with
// no validity check ("red" is 0); booleans IVal<>0.
procedure TMenu16.SetProp(Item : TMenu16Item; C : TControl; Kind : Integer;
  const PName, SVal : String; IVal : Int64);
var
  Row  : Integer;
  Old  : Integer;
  OldB : Boolean;
  V    : Integer;
  B    : Boolean;
  Keep : Integer;   // Reforged addition: a menu-bar item's form's inside height
begin
  if GetProp(Item,C,Kind,PName,Old,OldB)=0 then Exit;
  Keep:=0;   // Reforged addition, for a menu-bar item
  if (C is TMenu16Entry) and (TMenu16Entry(C).Form<>nil) then Keep:=TMenu16Entry(C).Form.ClientHeight;
  Row:=FindProp(PName,Kind);
  V:=Integer(IVal);
  B:=IVal<>0;

  case Props[Row].Id of
    PI_ALIGNMENT:
      if C is TMenu16Default then TMenu16Default(C).Alignment:=V
      else if (Kind=MT_CHECK) or (Kind=MT_RADIO) then
      begin
        if Kind=MT_CHECK then C.Tag:=SwapAlign(V) else C.Tag:=V;
        ApplyCheckAlign(C);
      end
      else if (V>=0) and (V<=2) then TLabel(C).Alignment:=TAlignment(V);
    PI_CHECKED:
      if C is TRadioButton then TRadioButton(C).Checked:=B
      else TCheckBox(C).Checked:=B;
    PI_COLOR:        C.Color:=ColorFromVcl(V);
    PI_ENABLED:      C.Enabled:=B;
    PI_FONTCOLOR:    C.Font.Color:=ColorFromVcl(V);
    PI_FONTNAME:
      begin
        C.Font.Name:=SVal;
        SetSymbolCharSet(C.Font);
      end;
    PI_FONTSIZE:     C.Font.Size:=V;
    PI_FONTSTYLE:    C.Font.Style:=IntToStyle(V);
    PI_CLIENTHEIGHT: SetFormClientHeight(TCustomForm(C),V);
    PI_HEIGHT:       C.Height:=V;
    PI_LEFT:         C.Left:=V;
    PI_PARENT:       Reparent(C,SVal);
    PI_CAPTION:      SetCaption(Item,C,SVal);
    PI_TEXT:
      if Kind=MT_MEMO then TMemo(C).Text:=ReplaceStr(SVal,'$',#13#10)
      else TEdit(C).Text:=SVal;
    PI_TOOLTIP:      C.Hint:=SVal;
    PI_TOP:          C.Top:=V;
    PI_VISIBLE:      C.Visible:=B;
    PI_CLIENTWIDTH:  SetFormClientWidth(TCustomForm(C),V);
    PI_WIDTH:        C.Width:=V;
    PI_SCROLLBARS:   if (V>=0) and (V<=3) then TMemo(C).ScrollBars:=MemoBars[V];
    PI_WORDWRAP:     TMemo(C).WordWrap:=B;
    PI_PAGE:
      if (V>=1) and (V<=TPageControl(C).PageCount) then TPageControl(C).ActivePageIndex:=V-1;
    PI_TABVISIBLE:   TTabSheet(C).TabVisible:=B;
    PI_TABPOSITION:  if (V>=0) and (V<=3) then TPageControl(C).TabPosition:=TTabPosition(V);
    PI_MIN:
      if V<=TProgressBar(C).Max then
      begin
        TProgressBar(C).Min:=V;
        SetBarPosition(TProgressBar(C),TProgressBar(C).Position);
      end;
    PI_MAX:
      if V>=TProgressBar(C).Min then
      begin
        TProgressBar(C).Max:=V;
        SetBarPosition(TProgressBar(C),TProgressBar(C).Position);
      end;
    PI_POSITION:     SetBarPosition(TProgressBar(C),V);
    PI_BARCOLOR:     TMenu16Bar(C).BarColor:=ColorFromVcl(V);
    PI_SMOOTH:       TProgressBar(C).Smooth:=B;
    PI_POPUP:        SetPopup(C,SVal);
    PI_ITEMTEXT:     if TMenu16Entry(C).Item<>nil then TMenu16Entry(C).Item.Caption:=SVal;
    PI_ITEMENABLED:  if TMenu16Entry(C).Item<>nil then TMenu16Entry(C).Item.Enabled:=B;
    PI_ITEMVISIBLE:  if TMenu16Entry(C).Item<>nil then TMenu16Entry(C).Item.Visible:=B;
    PI_ITEMCHECKED:  if TMenu16Entry(C).Item<>nil then TMenu16Entry(C).Item.Checked:=B;
    PI_OWNER:        ;   // read only
  end;

  // Reforged addition: a menu-bar item that changed: the bar is fitted (hidden, its last visible
  // item takes the bar away) and its form keeps its inside height (a bar that wraps would take it)
  if (C is TMenu16Entry) and (TMenu16Entry(C).Up=nil) and (TMenu16Entry(C).Form<>nil) then
    FitBar(TMenu16Entry(C).Form,Keep);

  // VCL refits a label and an edit whenever their font changes
  if (Props[Row].Id>=PI_FONTCOLOR) and (Props[Row].Id<=PI_FONTSTYLE) then
    if C is TMenu16Label then TMenu16Label(C).FitText
    else if C is TEdit then FitEdit(TEdit(C));
end;

////////////////////////////////////////////////////////////////////////////////
procedure TMenu16.ShowRes(PType : Integer; IVal : Integer; BVal : Boolean);
begin
  case PType of
    PT_STR:  MenuRes:=StrRes;
    PT_INT:  MenuRes:=IntToStr(IVal);
    PT_BOOL: if BVal then MenuRes:='-1' else MenuRes:='0';
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// PushDef ($4af3ec): a copy of the font, colour and parent -- not the alignment -- goes to
// the end of the list. PopDef ($4af438): the current default is dropped and the FIRST copy
// in the list takes its place, so nested pushes come back in the wrong order.
procedure TMenu16.PushDef;
var
  D : TMenu16Default;
begin
  D:=TMenu16Default.Create(nil);
  D.Font.Assign(Def.Font);
  D.Color:=Def.Color;
  D.Parent:=Def.Parent;
  DefStack.Add(D);
end;

procedure TMenu16.PopDef;
begin
  if DefStack.Count=0 then Exit;
  Def.Free;
  Def:=TMenu16Default(DefStack[0]);
  DefStack.Delete(0);
end;

////////////////////////////////////////////////////////////////////////////////
// "menu clear": everything but form0 goes; form0 keeps its position, size, caption and
// colour, and is the default parent again.
procedure TMenu16.MenuClear;
var
  F : TControl;
begin
  F:=FindCtrl('form0');
  Protect:=F;
  ClearMenu;
  Protect:=nil;
  AddCtrl(F,'form0',MT_FORM);
  if F is TWinControl then SetDefParent(TWinControl(F))
  else SetDefParent(nil);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TMenu16.Activate(const Name : String);
var
  C : TControl;
  F : TCustomForm;
begin
  C:=FindCtrl(Name);
  if C=nil then Exit;

  if C is TCustomForm then
  begin
    SetForegroundWindow(TCustomForm(C).Handle);
    Exit;
  end;
  F:=GetParentForm(C);
  if F=nil then Exit;
  SetForegroundWindow(F.Handle);
  if (C is TWinControl) and TWinControl(C).CanFocus then
    F.ActiveControl:=TWinControl(C);
end;

////////////////////////////////////////////////////////////////////////////////
// TOldParser's GET ($4c0e00).
procedure TMenu16.Get(const Name : String);
var
  C : TControl;
  Item : TMenu16Item;   // Reforged addition, for a group box's caption
begin
  MenuRes:='N/A';
  C:=FindCtrl(Name);
  if C=nil then Exit;

  if C is TMemo then
    MenuRes:=ReplaceStr(ReplaceStr(TMemo(C).Text,#13#10,'$'),#10,'$')
  else if C is TCustomEdit then
    MenuRes:=TCustomEdit(C).Text
  else if C is TComboBox then
    MenuRes:=IntToStr(C.Tag+1)
  else if C is TListBox then
    MenuRes:=IntToStr(TListBox(C).ItemIndex+1)
  else if C is TRadioButton then
  begin
    if TRadioButton(C).Checked then MenuRes:='-1' else MenuRes:='0';
  end
  else if C is TCheckBox then
    if TCheckBox(C).Checked then MenuRes:='-1' else MenuRes:='0';

  // Reforged addition: a group box's caption.
  if (C is TGroupBox) and Find(Name,Item) then MenuRes:=CaptionOf(Item,C);

  // Reforged addition: the page a tab control shows, 1-based (0: none); a page's caption.
  if C is TPageControl then MenuRes:=IntToStr(TPageControl(C).ActivePageIndex+1);
  if (C is TTabSheet) and Find(Name,Item) then MenuRes:=CaptionOf(Item,C);

  // Reforged addition: a progress bar's position.
  if C is TProgressBar then MenuRes:=IntToStr(TProgressBar(C).Position);

  // Reforged addition: a status bar's text.
  if (C is TMenu16Status) and Find(Name,Item) then MenuRes:=CaptionOf(Item,C);

  // Reforged addition: a menu item's text.
  if (C is TMenu16Entry) and (TMenu16Entry(C).Item<>nil) then MenuRes:=TMenu16Entry(C).Item.Caption;
end;

////////////////////////////////////////////////////////////////////////////////
// TOldParser's SET ($4c0f90). "$" stays as written, except in a memo.
procedure TMenu16._Set(const Name, Str : String);
var
  C    : TControl;
  Item : TMenu16Item;
  Page : Integer;   // Reforged addition, for a tab control
  Num  : Integer;   // Reforged addition, for a progress bar
  Keep : Integer;   // Reforged addition, for a menu-bar item's form
begin
  if not Find(Name,Item) then Exit;
  C:=Item.Ctrl;

  if C is TMemo then
    TMemo(C).Text:=ReplaceStr(Str,'$',#13#10)
  else if C is TCustomEdit then
    TCustomEdit(C).Text:=Str
  else if (C is TLabel) or (C is TEuoMenuButton) then
    SetCaption(Item,C,Str)
  else if C is TRadioButton then
    TRadioButton(C).Checked:=StrToIntDef(Str,0)<>0
  else if C is TCheckBox then
    TCheckBox(C).Checked:=StrToIntDef(Str,0)<>0;

  // Reforged addition: a group box's caption, "$" as written.
  if C is TGroupBox then SetCaption(Item,C,Str);

  // Reforged addition: the page a tab control shows (out of range: nothing); a page's caption.
  if C is TPageControl then
  begin
    Page:=StrToIntDef(Str,0);
    if (Page>=1) and (Page<=TPageControl(C).PageCount) then TPageControl(C).ActivePageIndex:=Page-1;
  end;
  if C is TTabSheet then SetCaption(Item,C,Str);

  // Reforged addition: a progress bar's position, from a whole number only, kept in its range.
  if (C is TProgressBar) and TryStrToInt(Trim(Str),Num) then SetBarPosition(TProgressBar(C),Num);

  // Reforged addition: a status bar's text, "$" as written.
  if C is TMenu16Status then SetCaption(Item,C,Str);

  // Reforged addition: a menu item's text, as written; a menu-bar item's form keeps its inside height.
  if (C is TMenu16Entry) and (TMenu16Entry(C).Item<>nil) then
  begin
    Keep:=0;
    if TMenu16Entry(C).Form<>nil then Keep:=TMenu16Entry(C).Form.ClientHeight;
    TMenu16Entry(C).Item.Caption:=Str;
    if (TMenu16Entry(C).Up=nil) and (TMenu16Entry(C).Form<>nil) then
      FitBar(TMenu16Entry(C).Form,Keep);
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// FormCreate ($4af564): hidden, single frame, no maximize, stay on top, own taskbar button.
// The default parent becomes the new form even when the name is taken and the form is left
// unregistered. The window is created at once, as VCL did when the client size was set, so
// Windows' minimum window width applies to small and negative sizes as in 1.6 -- except in a
// host that never ran Application.Initialize (a console test runner), where LCL has not
// registered its window classes yet; the window is then created when first shown.
procedure TMenu16.FormCreate(const Name : String; X,Y,W,H : Integer; const Cap : String);
var
  F : TEuoMenuForm;
begin
  F:=TEuoMenuForm.Create(nil);
  F.BorderStyle:=bsSingle;
  F.BorderIcons:=[biSystemMenu,biMinimize];
  F.ShowHint:=True;
  F.OnClose:=FormClose;
  if AppInitialized in Application.Flags then F.HandleNeeded;
  F.Left:=X;
  F.Top:=Y;
  SetFormClientWidth(F,W+FrameGrowth);
  SetFormClientHeight(F,H+FrameGrowth);
  F.Caption:=Cap;
  Created.Add(F);
  AddCtrl(F,Name,MT_FORM);
  SetDefParent(F);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TMenu16.PanelCreate(const Name : String; X,Y,W,H : Integer);
var
  NewPanel : TPanel;
begin
  NewPanel:=TPanel.Create(nil);
  NewPanel.Left:=X;
  NewPanel.Top:=Y;
  NewPanel.Width:=W;
  NewPanel.Height:=H;
  NewPanel.Color:=Def.Color;
  NewPanel.BevelOuter:=bvNone;
  NewPanel.ShowHint:=True;
  NewPanel.Parent:=DefBox;
  Created.Add(NewPanel);
  AddCtrl(NewPanel,Name,MT_PANEL);
  SetDefParent(NewPanel);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TMenu16.TextCreate(const Name : String; X,Y : Integer; const Str : String);
var
  NewLabel : TMenu16Label;
begin
  NewLabel:=TMenu16Label.Create(nil);
  NewLabel.AutoSize:=False;
  NewLabel.Left:=X;
  NewLabel.Top:=Y;
  NewLabel.Font.Assign(Def.Font);
  NewLabel.Color:=Def.Color;
  NewLabel.Transparent:=False;   // VCL's labels are opaque; LCL's are transparent by default
  NewLabel.ShowHint:=True;
  NewLabel.Width:=0;
  if (Def.Alignment>=0) and (Def.Alignment<=2) then
    NewLabel.Alignment:=TAlignment(Def.Alignment);
  NewLabel.Parent:=DefBox;
  Created.Add(NewLabel);
  SetCaption(AddCtrl(NewLabel,Name,MT_TEXT),NewLabel,Str);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TMenu16.ButtonCreate(const Name : String; X,Y,W,H : Integer; const Str : String);
var
  NewButton : TEuoMenuButton;
begin
  NewButton:=TEuoMenuButton.Create(nil);
  NewButton.Left:=X;
  NewButton.Top:=Y;
  NewButton.Width:=W;
  NewButton.Height:=H;
  NewButton.Font.Assign(Def.Font);
  NewButton.Color:=Def.Color;
  NewButton.OnClick:=ButtonClick;
  NewButton.ShowHint:=True;
  NewButton.Parent:=DefBox;
  Created.Add(NewButton);
  SetCaption(AddCtrl(NewButton,Name,MT_BUTTON),NewButton,Str);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TMenu16.EditCreate(const Name : String; X,Y,W : Integer; const Str : String);
var
  NewEdit : TEdit;
begin
  NewEdit:=TEdit.Create(nil);
  NewEdit.Left:=X;
  NewEdit.Top:=Y;
  NewEdit.Width:=W;
  NewEdit.Text:=Str;
  NewEdit.AutoSize:=False;
  NewEdit.Font.Assign(Def.Font);
  FitEdit(NewEdit);
  NewEdit.Color:=Def.Color;
  NewEdit.ShowHint:=True;
  NewEdit.Parent:=DefBox;
  Created.Add(NewEdit);
  AddCtrl(NewEdit,Name,MT_EDIT);
end;

////////////////////////////////////////////////////////////////////////////////
// Reforged addition, as TMenuObj.MemoCreate, with the 1.6 defaults and parents.
procedure TMenu16.MemoCreate(const Name : String; X,Y,W,H : Integer; const Str : String);
var
  NewMemo : TMemo;
begin
  NewMemo:=TMemo.Create(nil);
  NewMemo.Left:=X;
  NewMemo.Top:=Y;
  NewMemo.Width:=W;
  NewMemo.Height:=H;
  NewMemo.Font.Assign(Def.Font);
  NewMemo.Color:=Def.Color;
  NewMemo.ScrollBars:=MemoBars[3];
  NewMemo.WordWrap:=False;
  NewMemo.WantTabs:=False;
  NewMemo.Text:=ReplaceStr(Str,'$',#13#10);
  NewMemo.ShowHint:=True;
  NewMemo.Parent:=DefBox;
  Created.Add(NewMemo);
  AddCtrl(NewMemo,Name,MT_MEMO);
end;

////////////////////////////////////////////////////////////////////////////////
// Reforged addition: a group box, a container as PanelCreate makes one, with a caption in the
// default font. The default parent becomes it even when its name is taken, as with a panel.
procedure TMenu16.GroupCreate(const Name : String; X,Y,W,H : Integer; const Str : String);
var
  NewGroup : TGroupBox;
begin
  NewGroup:=TGroupBox.Create(nil);
  NewGroup.Left:=X;
  NewGroup.Top:=Y;
  NewGroup.Width:=W;
  NewGroup.Height:=H;
  NewGroup.Font.Assign(Def.Font);
  NewGroup.Color:=Def.Color;
  NewGroup.ShowHint:=True;
  NewGroup.Parent:=DefBox;
  Created.Add(NewGroup);
  SetCaption(AddCtrl(NewGroup,Name,MT_GROUP),NewGroup,Str);
  SetDefParent(NewGroup);
end;

////////////////////////////////////////////////////////////////////////////////
// Reforged addition: a tab control. It holds only pages (LCL refuses anything else), so it does
// not become the default parent.
procedure TMenu16.TabsCreate(const Name : String; X,Y,W,H : Integer);
var
  NewTabs : TPageControl;
begin
  NewTabs:=TPageControl.Create(nil);
  NewTabs.Left:=X;
  NewTabs.Top:=Y;
  NewTabs.Width:=W;
  NewTabs.Height:=H;
  NewTabs.Font.Assign(Def.Font);
  NewTabs.Color:=Def.Color;
  NewTabs.ShowHint:=True;
  NewTabs.Parent:=DefBox;
  Created.Add(NewTabs);
  AddCtrl(NewTabs,Name,MT_TABS);
end;

// Reforged addition: a page at the end of the tab control named TabsName, nothing when there is
// none. Its tab uses the tab control's font (ParentFont). It becomes the default parent, even when
// its name is taken, as a panel does.
procedure TMenu16.PageCreate(const Name, TabsName, Str : String);
var
  T       : TControl;
  NewPage : TTabSheet;
begin
  T:=FindCtrl(TabsName);
  if not (T is TPageControl) then Exit;
  NewPage:=TTabSheet.Create(nil);
  NewPage.Color:=Def.Color;
  NewPage.ShowHint:=True;
  NewPage.PageControl:=TPageControl(T);
  Created.Add(NewPage);
  SetCaption(AddCtrl(NewPage,Name,MT_PAGE),NewPage,Str);
  SetDefParent(NewPage);
end;

////////////////////////////////////////////////////////////////////////////////
// Reforged addition: a progress bar, from 0 to 100 at 0, in the default colour.
procedure TMenu16.ProgressCreate(const Name : String; X,Y,W,H : Integer);
var
  NewBar : TMenu16Bar;
begin
  NewBar:=TMenu16Bar.Create(nil);
  NewBar.Left:=X;
  NewBar.Top:=Y;
  NewBar.Width:=W;
  NewBar.Height:=H;
  NewBar.Color:=Def.Color;
  NewBar.ShowHint:=True;
  NewBar.Parent:=DefBox;
  Created.Add(NewBar);
  AddCtrl(NewBar,Name,MT_PROGRESS);
end;

////////////////////////////////////////////////////////////////////////////////
// Reforged addition: a status bar at the bottom of the form that holds the default parent, in the
// default font and colour; nothing when that form has one already. With no default parent it is
// made with no parent, as other controls are. It never becomes the default parent.
procedure TMenu16.StatusCreate(const Name, Str : String);
var
  F      : TEuoMenuForm;
  NewBar : TMenu16Status;
begin
  F:=FormOfBox(DefBox);
  if StatusOf(F)<>nil then Exit;
  NewBar:=TMenu16Status.Create(nil);
  NewBar.Font.Assign(Def.Font);
  NewBar.Color:=Def.Color;
  NewBar.ShowHint:=True;
  if F<>nil then NewBar.Parent:=F.Surface;
  Created.Add(NewBar);
  SetCaption(AddCtrl(NewBar,Name,MT_STATUS),NewBar,Str);
end;

////////////////////////////////////////////////////////////////////////////////
// Reforged addition: a popup, belonging to the form that holds the default parent. It never
// becomes the default parent.
procedure TMenu16.PopupCreate(const Name : String);
var
  E : TMenu16Entry;
begin
  E:=TMenu16Entry.Create(nil);
  E.Popup:=TPopupMenu.Create(E);
  E.Form:=FormOfBox(DefBox);
  if E.Form<>nil then E.Parent:=E.Form.Surface;
  Created.Add(E);
  AddCtrl(E,Name,MT_POPUP);
end;

// Reforged addition: an item at the end of the owner: a form's menu bar (made by the first item,
// the form keeping its inside height), a popup, or an item (a sub-menu). Nothing for any other
// owner.
procedure TMenu16.ItemCreate(const Name, OwnerName, Str : String);
var
  O    : TControl;
  E    : TMenu16Entry;
  UpE  : TMenu16Entry;
  F    : TEuoMenuForm;
  Into : TMenuItem;
  Keep : Integer;
begin
  O:=FindCtrl(OwnerName);
  UpE:=nil;
  Keep:=0;
  if O is TEuoMenuForm then
  begin
    F:=TEuoMenuForm(O);
    Keep:=F.ClientHeight;   // before the bar: FitBar attaches it, the form keeping this inside
    Into:=BarOf(F,True).Items;
  end
  else if O is TMenu16Entry then
  begin
    UpE:=TMenu16Entry(O);
    F:=UpE.Form;
    if UpE.Popup<>nil then Into:=UpE.Popup.Items
    else if UpE.Item<>nil then Into:=UpE.Item
    else Exit;
  end
  else Exit;
  E:=TMenu16Entry.Create(nil);
  E.Up:=UpE;
  E.Form:=F;
  E.Item:=TMenuItem.Create(E);
  E.Item.Caption:=Str;
  E.Item.OnClick:=ItemClick;
  Into.Add(E.Item);
  if F<>nil then E.Parent:=F.Surface;
  Created.Add(E);
  AddCtrl(E,Name,MT_ITEM);
  if UpE=nil then FitBar(F,Keep);   // a menu-bar item: the bar attached, the inside kept
end;

// The registered popup P is, or empty.
function TMenu16.PopupName(P : TComponent) : String;
var
  Cnt : Integer;
begin
  Result:='';
  if P=nil then Exit;
  for Cnt:=0 to Items.Count-1 do
    if (TMenu16Item(Items[Cnt]).Ctrl is TMenu16Entry) and
       (TMenu16Entry(TMenu16Item(Items[Cnt]).Ctrl).Popup=P) then
      Exit(TMenu16Item(Items[Cnt]).Name);
end;

// "popup": the registered popup of the name; empty: none; anything else changes nothing.
procedure TMenu16.SetPopup(C : TControl; const Name : String);
var
  T : TControl;
begin
  if Trim(Name)='' then
  begin
    C.PopupMenu:=nil;
    Exit;
  end;
  T:=FindCtrl(Trim(Name));
  if (T is TMenu16Entry) and (TMenu16Entry(T).Popup<>nil) then C.PopupMenu:=TMenu16Entry(T).Popup;
end;

// A click on an item: its name, if it is registered; an item with sub-items writes nothing, since
// Windows "clicks" it whenever its sub-menu opens.
procedure TMenu16.ItemClick(Sender : TObject);
var
  Cnt : Integer;
begin
  if not (Sender is TMenuItem) or (TMenuItem(Sender).Count>0) then Exit;
  for Cnt:=0 to Items.Count-1 do
    if (TMenu16Item(Items[Cnt]).Ctrl is TMenu16Entry) and
       (TMenu16Entry(TMenu16Item(Items[Cnt]).Ctrl).Item=Sender) then
    begin
      FMenuButton:=TMenu16Item(Items[Cnt]).Name;
      Exit;
    end;
end;

////////////////////////////////////////////////////////////////////////////////
// CheckCreate ($4af9c0) / RadioCreate ($4afacc). Text on the right unless the default
// alignment is right. A radio button is checked after it is placed, so checking it unchecks
// the other radio buttons with the same parent.
procedure TMenu16.CheckCreate(const Name : String; X,Y,W,H : Integer; C : Boolean;
  const Str : String; Radio : Boolean);
var
  NewCheck : TCustomCheckBox;
  Kind     : Integer;
begin
  if Radio then
  begin
    NewCheck:=TRadioButton.Create(nil);
    Kind:=MT_RADIO;
  end
  else
  begin
    NewCheck:=TCheckBox.Create(nil);
    Kind:=MT_CHECK;
  end;
  NewCheck.AutoSize:=False;   // see TMenuObj.CheckCreate
  NewCheck.Left:=X;
  NewCheck.Top:=Y;
  NewCheck.Width:=W;
  NewCheck.Height:=H;
  if not Radio then TCheckBox(NewCheck).Checked:=C;
  NewCheck.Font.Assign(Def.Font);
  NewCheck.Color:=Def.Color;
  NewCheck.ShowHint:=True;
  if Def.Alignment=1 then NewCheck.Tag:=0 else NewCheck.Tag:=1;
  ApplyCheckAlign(NewCheck);
  NewCheck.Parent:=DefBox;
  if Radio then TRadioButton(NewCheck).Checked:=C;
  Created.Add(NewCheck);
  SetCaption(AddCtrl(NewCheck,Name,Kind),NewCheck,Str);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TMenu16.ComboCreate(const Name : String; X,Y,W : Integer);
var
  NewCombo : TComboBox;
begin
  NewCombo:=TComboBox.Create(nil);
  NewCombo.Left:=X;
  NewCombo.Top:=Y;
  NewCombo.Width:=W;
  NewCombo.Font.Assign(Def.Font);
  NewCombo.Color:=Def.Color;
  NewCombo.Style:=csDropDownList;
  NewCombo.Tag:=-1;
  NewCombo.OnSelect:=ComboSelect;
  NewCombo.ShowHint:=True;
  NewCombo.Parent:=DefBox;
  Created.Add(NewCombo);
  AddCtrl(NewCombo,Name,MT_COMBO);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TMenu16.ListCreate(const Name : String; X,Y,W,H : Integer);
var
  NewList : TListBox;
begin
  NewList:=TListBox.Create(nil);
  NewList.Left:=X;
  NewList.Top:=Y;
  NewList.Width:=W;
  NewList.Height:=H;
  NewList.Font.Assign(Def.Font);
  NewList.Color:=Def.Color;
  NewList.ShowHint:=True;
  NewList.Parent:=DefBox;
  Created.Add(NewList);
  AddCtrl(NewList,Name,MT_LIST);
end;

////////////////////////////////////////////////////////////////////////////////
// Only the registered control of the name, unlike 1.5, which changes every control so named.
procedure TMenu16.ComboListAdd(const Name, Str : String);
var
  C : TControl;
begin
  C:=FindCtrl(Name);
  if C is TListBox then TListBox(C).Items.Add(Str)
  else if C is TComboBox then TComboBox(C).Items.Add(Str);
end;

procedure TMenu16.ComboListSelect(const Name : String; Ind : Integer);
var
  C : TControl;
begin
  C:=FindCtrl(Name);
  if C is TListBox then
  begin
    // LB_SETCURSEL (what VCL sent) clears the selection for -1 and leaves it as it is for any
    // other index outside the list; LCL raises instead.
    if (Ind-1>=-1) and (Ind-1<TListBox(C).Items.Count) then
      TListBox(C).ItemIndex:=Ind-1;
  end
  else if C is TComboBox then
  begin
    TComboBox(C).ItemIndex:=Ind-1;
    C.Tag:=Ind-1;
  end;
end;

procedure TMenu16.ComboListClear(const Name : String);
var
  C : TControl;
begin
  C:=FindCtrl(Name);
  if C is TListBox then
  begin
    TListBox(C).Items.Clear;
    TListBox(C).ItemIndex:=-1;   // LCL keeps the old index while the list has no window
  end
  else if C is TComboBox then
  begin
    TComboBox(C).Items.Clear;
    C.Tag:=-1;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Reforged additions for LIST TOMENU / FROMMENU (see the header); Run never calls them. Like
// ComboListAdd, only the registered control of the name.
function TMenu16.HasEntries(const Name : String) : Boolean;
var
  C : TControl;
begin
  C:=FindCtrl(Name);
  Result:=(C is TMemo) or (C is TListBox) or (C is TComboBox);
end;

procedure TMenu16.MemoFill(const Name : String; Values : TStrings);
var
  C : TControl;
begin
  C:=FindCtrl(Name);
  if C is TMemo then SetMemoValues(TMemo(C),Values);
end;

// Its entries, or a memo's lines, added to Values; False, adding nothing, for any other control.
function TMenu16.ReadEntries(const Name : String; Values : TStrings) : Boolean;
var
  C : TControl;
begin
  C:=FindCtrl(Name);
  Result:=True;
  if C is TMemo then MemoValues(TMemo(C),Values)
  else if C is TListBox then Values.AddStrings(TListBox(C).Items)
  else if C is TComboBox then Values.AddStrings(TComboBox(C).Items)
  else Result:=False;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TMenu16.ImageCreate(const Name : String; X,Y,W,H : Integer);
var
  NewImage : TImage;
begin
  NewImage:=NewMenuImage(W,H);
  NewImage.Left:=X;
  NewImage.Top:=Y;
  NewImage.ShowHint:=True;
  NewImage.Parent:=DefBox;
  Created.Add(NewImage);
  AddCtrl(NewImage,Name,MT_IMAGE);
end;

// VCL's wide pens drew rectangles with square corners and ellipses as LCL's round joins do;
// the shared primitives leave the pen's join as it is, so it is set for each drawing.
procedure DrawRectangle(Img : TImage; X1,Y1,X2,Y2,C : Integer; Fill : Boolean; W : Integer);
begin
  Img.Canvas.Pen.JoinStyle:=pjsMiter;
  MenuImageRectangle(Img,X1,Y1,X2,Y2,C,Fill,W);
end;

procedure DrawEllipse(Img : TImage; X1,Y1,X2,Y2,C : Integer; Fill : Boolean; W : Integer);
begin
  Img.Canvas.Pen.JoinStyle:=pjsRound;
  MenuImageEllipse(Img,X1,Y1,X2,Y2,C,Fill,W);
end;

function TMenu16.FindImage(const Name : String; out Img : TImage) : Boolean;
var
  C : TControl;
begin
  C:=FindCtrl(Name);
  Result:=C is TImage;
  if Result then Img:=TImage(C) else Img:=nil;
end;

////////////////////////////////////////////////////////////////////////////////
// TOldParser's shape emulation ($4c10ac). Types 1, 5 and 6 squeeze the box to a square,
// centred; 1 and 2 are ellipses, everything else a rectangle. The fill covers the whole box
// with a 1-pixel pen of the fill colour; the outline is drawn from (d,d) to (w-2d,h-2d),
// d = half the pen width -- off-centre by half a pen, as in 1.6.
procedure TMenu16.ShapeCreate(const Name : String; X,Y,W,H,ST,LW,LC,FC : Integer;
  LineOn,FillOn : Boolean);
var
  D   : Integer;
  Img : TImage;
begin
  D:=LW div 2;
  if (ST=1) or (ST=5) or (ST=6) then
  begin
    if H<W then
    begin
      X:=X+(W-H) div 2;
      W:=H;
    end;
    if W<H then
    begin
      Y:=Y+(H-W) div 2;
      H:=W;
    end;
  end;

  ImageCreate(Name,X,Y,W,H);
  if not FindImage(Name,Img) then Exit;

  if (ST=1) or (ST=2) then
  begin
    if FillOn then DrawEllipse(Img,0,0,W,H,FC,True,0);
    if LineOn then DrawEllipse(Img,D,D,W-2*D,H-2*D,LC,False,LW);
  end
  else
  begin
    if FillOn then DrawRectangle(Img,0,0,W,H,FC,True,0);
    if LineOn then DrawRectangle(Img,D,D,W-2*D,H-2*D,LC,False,LW);
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TMenu16.FormClose(Sender : TObject; var CloseAction : TCloseAction);
var
  Name : String;
begin
  CloseAction:=caHide;
  if NameOf(TControl(Sender),Name) then FMenuButton:=Name;
end;

procedure TMenu16.ButtonClick(Sender : TObject);
var
  Name : String;
begin
  if NameOf(TControl(Sender),Name) then FMenuButton:=Name;
end;

procedure TMenu16.ComboSelect(Sender : TObject);
begin
  TComboBox(Sender).Tag:=TComboBox(Sender).ItemIndex;
end;

////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////

procedure TMenu16.RunWindow;
var
  F       : TEuoMenuForm;
  iBuf    : Integer;
  ConvRes : Boolean;
begin
  F:=Form0;
  if F=nil then Exit;

  if P[2].StrU='SIZE' then
  begin
    if P.Count<5 then Exit;
    if not(P[3].CardValid and P[4].CardValid) then Exit;
    SetFormClientWidth(F,P[3].Int);
    SetFormClientHeight(F,P[4].Int);
  end

  else if P[2].StrU='COLOR' then
  begin
    if P.Count<4 then Exit;
    iBuf:=SToCol(P[3].Str,ConvRes);
    if ConvRes then F.Color:=iBuf;
  end

  else if P[2].StrU='TITLE' then
  begin
    if P.Count<3 then Exit;
    F.Caption:=Rest(3);
  end

  else if P[2].StrU='TRANSPARENT' then
  begin
    if P.Count>3 then
      if P[3].CardValid and (P[3].Int<101) then
        F.SetTransparency(P[3].Int*235 div 100 + 20);
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// MENU FONT writes the default object. TRANSPARENT is gone in 1.6 (labels are opaque).
procedure TMenu16.RunFont;
var
  iBuf    : Integer;
  ConvRes : Boolean;
  Style   : TFontStyles;
begin
  if P.Count<3 then Exit;

  if P[2].StrU='NAME' then
  begin
    if P.Count>3 then
    begin
      Def.Font.Name:=Rest(3);
      SetSymbolCharSet(Def.Font);
    end;
  end

  else if P[2].StrU='ALIGN' then
  begin
    if P.Count<4 then Exit;
    if P[3].StrU='LEFT' then Def.Alignment:=Ord(taLeftJustify);
    if P[3].StrU='RIGHT' then Def.Alignment:=Ord(taRightJustify);
    if P[3].StrU='CENTER' then Def.Alignment:=Ord(taCenter);
  end

  else if P[2].StrU='SIZE' then
  begin
    if P.Count>3 then
      if P[3].CardValid then
        Def.Font.Size:=P[3].Int;
  end

  else if P[2].StrU='COLOR' then
  begin
    if P.Count<4 then Exit;
    iBuf:=SToCol(P[3].Str,ConvRes);
    if ConvRes then Def.Font.Color:=iBuf;
  end

  else if P[2].StrU='BGCOLOR' then
  begin
    if P.Count<4 then Exit;
    iBuf:=SToCol(P[3].Str,ConvRes);
    if ConvRes then Def.Color:=iBuf;
  end

  else if P[2].StrU='STYLE' then
  begin
    Def.Font.Style:=[];
    if P.Count<4 then Exit;
    Style:=[];
    if Pos('B',P[3].StrU)>0 then Include(Style,fsBold);
    if Pos('I',P[3].StrU)>0 then Include(Style,fsItalic);
    if Pos('U',P[3].StrU)>0 then Include(Style,fsUnderline);
    if Pos('S',P[3].StrU)>0 then Include(Style,fsStrikeOut);
    Def.Font.Style:=Style;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// MENU IMAGE, after CREATE: the checks run in this order whatever the sub-command, and the
// first one that fails ends the line.
procedure TMenu16.RunImage;
var
  C       : TControl;
  Img     : TImage;
  iBuf    : Integer;
  W       : Integer;
  ConvRes : Boolean;
begin
  if P.Count<6 then Exit;
  if not(P[4].IntValid and P[5].IntValid) then Exit;
  C:=FindCtrl(P[3].Str);
  if C=nil then Exit;
  if C is TImage then Img:=TImage(C) else Img:=nil;

  if P[2].StrU='POS' then
  begin
    C.Left:=P[4].Int;
    C.Top:=P[5].Int;
  end;

  if P.Count<7 then Exit;

  if P[2].StrU='PIX' then
  begin
    iBuf:=SToCol(P[6].Str,ConvRes);
    if ConvRes and (Img<>nil) then MenuImagePix(Img,P[4].Int,P[5].Int,iBuf);
  end;

  if P[2].StrU='FLOODFILL' then
  begin
    iBuf:=SToCol(P[6].Str,ConvRes);
    if ConvRes and (Img<>nil) then MenuImageFloodFill(Img,P[4].Int,P[5].Int,iBuf);
  end;

  if P[2].StrU='FILE' then
    if Img<>nil then MenuImageFile(Img,P[4].Int,P[5].Int,P[6].Str);

  if P.Count<8 then Exit;
  if not(P[6].CardValid and P[7].CardValid) then Exit;

  if P[2].StrU='POS' then
  begin
    C.Width:=P[6].Int;
    C.Height:=P[7].Int;
    if Img<>nil then Img.Stretch:=True;
  end;

  if P.Count<9 then Exit;
  iBuf:=SToCol(P[8].Str,ConvRes);
  if not ConvRes then Exit;
  W:=1;

  if P[2].StrU='LINE' then
  begin
    if (P.Count>9) and P[9].CardValid then W:=P[9].Int;
    if Img<>nil then MenuImageLine(Img,P[4].Int,P[5].Int,P[6].Int,P[7].Int,iBuf,W);
  end;

  if P.Count<10 then Exit;
  if (P.Count>10) and P[10].CardValid then W:=P[10].Int;

  if P[2].StrU='ELLIPSE' then
    if Img<>nil then
      DrawEllipse(Img,P[4].Int,P[5].Int,P[6].Int,P[7].Int,iBuf,P[9].Int<>0,W);

  if P[2].StrU='RECTANGLE' then
    if Img<>nil then
      DrawRectangle(Img,P[4].Int,P[5].Int,P[6].Int,P[7].Int,iBuf,P[9].Int<>0,W);
end;

////////////////////////////////////////////////////////////////////////////////
// TOldParser.MenuProc ($4c120c). Runs on the main thread (TEuoInterpreter.Menu16ProcSync).
procedure TMenu16.Run(Pars : TParList);
var
  Item    : TMenu16Item;
  F       : TEuoMenuForm;
  Sub     : String;
  IVal    : Integer;
  BVal    : Boolean;
  iBuf    : Integer;
  iBuf2   : Integer;
  ConvRes : Boolean;
begin
  P:=Pars;
  if P.Count<2 then Exit;
  Sub:=P[1].StrU;

  if Sub='GETPROP' then
  begin
    if not Find(P[2].Str,Item) then Exit;
    ShowRes(GetProp(Item,Item.Ctrl,Item.Kind,P[3].Str,IVal,BVal),IVal,BVal);
  end

  else if Sub='SETPROP' then
  begin
    if not Find(P[2].Str,Item) then Exit;
    SetProp(Item,Item.Ctrl,Item.Kind,P[3].Str,Rest(4),P[4].Int);
  end

  else if Sub='PUSHDEF' then PushDef

  else if Sub='POPDEF' then PopDef

  else if Sub='GETDEF' then
    ShowRes(GetProp(nil,Def,MT_DEFAULT,P[2].Str,IVal,BVal),IVal,BVal)

  else if Sub='SETDEF' then
    SetProp(nil,Def,MT_DEFAULT,P[2].Str,Rest(3),P[3].Int)

  else if Sub='SHOW' then
  begin
    F:=Form0;
    if F=nil then Exit;
    if (P.Count>=4) and P[2].IntValid and P[3].IntValid then
    begin
      F.Left:=P[2].Int;
      F.Top:=P[3].Int;
    end;
    F.Visible:=True;
    SetWindowPos(F.Handle,HWND_TOPMOST,0,0,0,0,SWP_NOMOVE or SWP_NOSIZE);
  end

  else if Sub='HIDE' then
  begin
    F:=Form0;
    if F=nil then Exit;
    F.Visible:=False;
  end

  else if Sub='CLEAR' then MenuClear

  else if Sub='DELETE' then
  begin
    if P.Count>2 then RemoveCtrl(FindCtrl(P[2].Str));
  end

  else if Sub='ACTIVATE' then
  begin
    if P.Count>2 then Activate(P[2].Str);
  end

  else if Sub='GET' then
  begin
    if P.Count>2 then Get(P[2].Str);
  end

  else if Sub='GETNUM' then
  begin
    if P.Count<3 then Exit;
    Get(P[2].Str);
    if not IsNumber(MenuRes) then
      if P.Count>3 then MenuRes:=P[3].Str;
  end

  else if Sub='SET' then
  begin
    if P.Count>2 then _Set(P[2].Str,Rest(3));
  end

  else if Sub='WINDOW' then RunWindow

  else if Sub='FONT' then RunFont

  else if Sub='FORM' then
  begin
    if P.Count<7 then Exit;
    if not(P[3].IntValid and P[4].IntValid and P[5].IntValid and P[6].IntValid) then Exit;
    FormCreate(P[2].Str,P[3].Int,P[4].Int,P[5].Int,P[6].Int,Rest(7));
  end

  else if Sub='PANEL' then
  begin
    if P.Count<7 then Exit;
    if not(P[3].IntValid and P[4].IntValid and P[5].IntValid and P[6].IntValid) then Exit;
    PanelCreate(P[2].Str,P[3].Int,P[4].Int,P[5].Int,P[6].Int);
  end

  else if Sub='TEXT' then
  begin
    if P.Count<5 then Exit;
    if not(P[3].IntValid and P[4].IntValid) then Exit;
    TextCreate(P[2].Str,P[3].Int,P[4].Int,ReplaceStr(Rest(5),'$',#13#10));
  end

  else if Sub='BUTTON' then
  begin
    if P.Count<7 then Exit;
    if not(P[3].IntValid and P[4].IntValid) then Exit;
    if not(P[5].CardValid and P[6].CardValid) then Exit;
    ButtonCreate(P[2].Str,P[3].Int,P[4].Int,P[5].Int,P[6].Int,Rest(7));
  end

  else if Sub='EDIT' then
  begin
    if P.Count<6 then Exit;
    if not(P[3].IntValid and P[4].IntValid) then Exit;
    if not P[5].CardValid then Exit;
    EditCreate(P[2].Str,P[3].Int,P[4].Int,P[5].Int,Rest(6));
  end

  else if Sub='MEMO' then
  begin
    if P.Count<7 then Exit;
    if not(P[3].IntValid and P[4].IntValid) then Exit;
    if not(P[5].CardValid and P[6].CardValid) then Exit;
    MemoCreate(P[2].Str,P[3].Int,P[4].Int,P[5].Int,P[6].Int,Rest(7));
  end

  else if (Sub='CHECK') or (Sub='RADIO') then
  begin
    if P.Count<8 then Exit;
    if not(P[3].IntValid and P[4].IntValid) then Exit;
    if not(P[5].CardValid and P[6].CardValid) then Exit;
    if not P[7].IntValid then Exit;
    CheckCreate(P[2].Str,P[3].Int,P[4].Int,P[5].Int,P[6].Int,P[7].Int<>0,Rest(8),Sub='RADIO');
  end

  else if (Sub='LIST') or (Sub='COMBO') then
  begin
    if P[2].StrU='CREATE' then
    begin
      if Sub='LIST' then
      begin
        if P.Count<8 then Exit;
        if not(P[4].IntValid and P[5].IntValid) then Exit;
        if not(P[6].CardValid and P[7].CardValid) then Exit;
        ListCreate(P[3].Str,P[4].Int,P[5].Int,P[6].Int,P[7].Int);
      end
      else
      begin
        if P.Count<7 then Exit;
        if not(P[4].IntValid and P[5].IntValid) then Exit;
        if not P[6].CardValid then Exit;
        ComboCreate(P[3].Str,P[4].Int,P[5].Int,P[6].Int);
      end;
    end;

    if P.Count<4 then Exit;
    if P[2].StrU='ADD' then ComboListAdd(P[3].Str,Rest(4));
    if P[2].StrU='CLEAR' then ComboListClear(P[3].Str);
    if P[2].StrU='SELECT' then
      if (P.Count>4) and P[4].IntValid then ComboListSelect(P[3].Str,P[4].Int);
  end

  else if Sub='SHAPE' then
  begin
    if P.Count<13 then Exit;
    if not(P[3].IntValid and P[4].IntValid) then Exit;
    if not(P[5].CardValid and P[6].CardValid and P[7].CardValid) then Exit;
    if not(P[8].CardValid and P[9].CardValid and P[11].CardValid) then Exit;
    iBuf:=SToCol(P[10].Str,ConvRes);
    if not ConvRes then Exit;
    iBuf2:=SToCol(P[12].Str,ConvRes);
    if not ConvRes then Exit;
    ShapeCreate(P[2].Str,P[3].Int,P[4].Int,P[5].Int,P[6].Int,P[7].Int,P[9].Int,
      iBuf,iBuf2,P[8].Int<>1,P[11].Int=7);
  end

  else if Sub='IMAGE' then
  begin
    if P[2].StrU='CREATE' then
    begin
      if P.Count<8 then Exit;
      if not(P[4].IntValid and P[5].IntValid) then Exit;
      if not(P[6].CardValid and P[7].CardValid) then Exit;
      ImageCreate(P[3].Str,P[4].Int,P[5].Int,P[6].Int,P[7].Int);
    end;
    RunImage;
  end

  // Reforged addition (see the header).
  else if Sub='GROUP' then
  begin
    if P.Count<7 then Exit;
    if not(P[3].IntValid and P[4].IntValid) then Exit;
    if not(P[5].CardValid and P[6].CardValid) then Exit;
    GroupCreate(P[2].Str,P[3].Int,P[4].Int,P[5].Int,P[6].Int,Rest(7));
  end

  else if Sub='TABS' then
  begin
    if P.Count<7 then Exit;
    if not(P[3].IntValid and P[4].IntValid) then Exit;
    if not(P[5].CardValid and P[6].CardValid) then Exit;
    TabsCreate(P[2].Str,P[3].Int,P[4].Int,P[5].Int,P[6].Int);
  end

  else if Sub='PAGE' then
  begin
    if P.Count<4 then Exit;
    PageCreate(P[2].Str,P[3].Str,Rest(4));
  end

  else if Sub='PROGRESS' then
  begin
    if P.Count<7 then Exit;
    if not(P[3].IntValid and P[4].IntValid) then Exit;
    if not(P[5].CardValid and P[6].CardValid) then Exit;
    ProgressCreate(P[2].Str,P[3].Int,P[4].Int,P[5].Int,P[6].Int);
  end

  else if Sub='STATUS' then
  begin
    if P.Count<3 then Exit;
    StatusCreate(P[2].Str,Rest(3));
  end

  else if Sub='POPUP' then
  begin
    if P.Count<3 then Exit;
    PopupCreate(P[2].Str);
  end

  else if Sub='ITEM' then
  begin
    if P.Count<4 then Exit;
    ItemCreate(P[2].Str,P[3].Str,Rest(4));
  end;
end;

finalization
  Later.Free;   // Reforged addition: menu entries still waiting for a menu to close
end.
