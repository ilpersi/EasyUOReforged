unit EuoMenuControlsTests;

{
  The MENU controls Reforged adds to the 1.6 logic only (docs/menu-controls-prompt.md), driven
  through TMenu16 directly, as EuoMenuWindowTests does for the memo.

  "menu group": a group box, a container like a panel. A failed argument check creates nothing; the
  caption is "text" (getprop/setprop, menu get/set) and keeps "$" as written; the properties it has
  are a panel's plus the caption's font, the others leave #MenuRes alone. The controls created after
  it go into it, radio buttons in two boxes are two groups, and deleting the box, "menu clear" and
  the next start destroy it with its children (their windows are gone: the test build has no
  heaptrc to show a leak). A child at 0 0 sits inside the frame, below the caption: LCL's client
  origin of a group box, 2 pixels in and the caption font's height plus 3 down, which a bigger font
  moves. Its colour and font colour show in a window with no themes manifest, as the real programs
  have none (checked on a shown window; ignored where none can be shown).

  "menu tabs" / "menu page": a tab control and its pages. The tab control is never the default
  parent, a page is; the page shown is 1-based in menu get / set and "page", and a number out of
  range changes nothing; a page has a caption, a tab that "visible" hides, and no position; moving a
  control into a tab control, a page into anything but one, or setdef parent to one changes nothing;
  pages and their contents are freed with the tab control; "tabposition" puts the tabs on any side,
  and a page's inside starts beside them. The colour of the tab row and of a page show; the tab
  captions keep the system's colour (there is no "fontcolor").

  "menu progress": a progress bar, 0 to 100 at 0. Its position (menu get / set, "position") stays in
  min..max, a min above max or a max below min changes nothing, and a shrinking range clamps the
  position. "color" shows behind it and "barcolor" in its filled part, kept when "smooth" makes its
  window again.

  "menu status": a status bar with one text, at the bottom of the form that holds the default parent,
  one per form. The form grows by the bar's height, so its "height" (getprop, setprop, menu window
  size) stays the space above the bar, and the window shrinks back when the bar is hidden, deleted or
  moved to another form; a bigger font makes the bar taller. "parent" takes only a form without a
  bar. It has no position, size, font colour or enabled rows. "color" shows behind its text.

  "menu popup" / "menu item": menus. Items of a form's menu bar (the first makes the bar, the last
  takes it away, the form's inside height unchanged), of a popup, and under items; a separator; text
  (menu get / set too), enabled, visible, checked, and a read-only parent; a click writes the item's
  name, an item with sub-items none; deleting an item, a popup, the form, menu clear and the next
  start free them; "popup" attaches a popup to a control or a form, and a deleted popup detaches
  itself. On a shown window a right-click opens it, and a "menu delete" run while it is open (as a
  script's line runs there) takes it out at once, closes the menu, and frees it once it is closed.
}

{$mode delphi}{$H+}

interface

uses
  Windows, Classes, SysUtils, Graphics, Forms, Controls, StdCtrls, ExtCtrls, Menus, fpcunit,
  testregistry, ComCtrls, EuoMenuCommon, EuoMenu16, mdscript;

type
  TEuoMenuGroupTests = class(TTestCase)
  private
    M : TMenu16;
    function  Res(const Line : String) : String;
    procedure Run(const Line : String);
    function  Ctrl(const Name : String) : TControl;
    function  Has(const Name : String) : Boolean;
    function  NameCount(const Name : String) : Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestCreate;
    procedure TestBadLinesCreateNothing;
    procedure TestTakenNameStillTakesTheControlsAfterIt;
    procedure TestCaption;
    procedure TestProperties;
    procedure TestHoldsControls;
    procedure TestRadioGroupsPerBox;
    procedure TestDeleteFreesChildren;
    procedure TestClearAndStartFreeIt;
    procedure TestDeletingItsFormFreesIt;
    procedure TestChildOriginIsInsideTheFrame;
    procedure TestColoursShow;
  end;

  TEuoMenuTabsTests = class(TTestCase)
  private
    M : TMenu16;
    function  Res(const Line : String) : String;
    procedure Run(const Line : String);
    function  Ctrl(const Name : String) : TControl;
    function  Has(const Name : String) : Boolean;
    function  Tabs(const Name : String) : TPageControl;
    function  KindOf(const Name : String) : Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestCreate;
    procedure TestBadLinesCreateNothing;
    procedure TestTakenPageNameStillTakesTheControlsAfterIt;
    procedure TestActivePage;
    procedure TestPageProperties;
    procedure TestTabsProperties;
    procedure TestHidingTheShownTab;
    procedure TestRefusedParents;
    procedure TestMovingAPage;
    procedure TestRadioGroupsPerPage;
    procedure TestDeletePages;
    procedure TestDeleteTabsClearAndStart;
    procedure TestChildOriginBesideTheTabs;
    procedure TestColoursShow;
  end;

  TEuoMenuProgressTests = class(TTestCase)
  private
    M : TMenu16;
    function  Res(const Line : String) : String;
    procedure Run(const Line : String);
    function  Ctrl(const Name : String) : TControl;
    function  Has(const Name : String) : Boolean;
    function  Bar(const Name : String) : TProgressBar;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestCreate;
    procedure TestBadLinesCreateNothing;
    procedure TestPositionIsClamped;
    procedure TestRange;
    procedure TestColourSmoothAndOthers;
    procedure TestInContainers;
    procedure TestFreed;
    procedure TestColoursShow;
  end;

  TEuoMenuStatusTests = class(TTestCase)
  private
    M : TMenu16;
    function  Res(const Line : String) : String;
    procedure Run(const Line : String);
    function  Ctrl(const Name : String) : TControl;
    function  Has(const Name : String) : Boolean;
    function  Bar(const Name : String) : TStatusBar;
    function  Form(const Name : String) : TCustomForm;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestCreate;
    procedure TestBadLinesCreateNothing;
    procedure TestOnTheFormOfTheDefaultParent;
    procedure TestTheFormGrows;
    procedure TestText;
    procedure TestParent;
    procedure TestRows;
    procedure TestFreed;
    procedure TestColourShows;
  end;

  TEuoMenuItemTests = class(TTestCase)
  private
    M : TMenu16;
    function  Res(const Line : String) : String;
    procedure Run(const Line : String);
    function  Ctrl(const Name : String) : TControl;
    function  Has(const Name : String) : Boolean;
    function  KindOf(const Name : String) : Integer;
    function  Form(const Name : String) : TCustomForm;
    function  ItemOf(const Name : String) : TMenuItem;
    function  PopupOf(const Name : String) : TPopupMenu;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestCreate;
    procedure TestBadLinesCreateNothing;
    procedure TestTheInsideHeightStays;
    procedure TestValues;
    procedure TestClicks;
    procedure TestDelete;
    procedure TestFreedWithTheFormClearAndStart;
    procedure TestAttach;
    procedure TestRows;
    procedure TestRightClickOpensThePopup;
    procedure TestTheBarGoesOnAShownWindow;
    procedure TestDeleteWhileItIsOpen;
  end;

implementation

type
  // Acts while Windows' menu loop runs (a timer: that loop goes on dispatching its ticks): runs a
  // menu line there, or closes the menu; a second timer closes it in any case, later.
  TMenuLook = class
  private
    Timer  : TTimer;
    Safety : TTimer;
    M      : TMenu16;
    Line   : String;
    procedure Tick(Sender : TObject);
    procedure SafetyTick(Sender : TObject);
  public
    Opened, Ran, InMenu, SafetyFired : Boolean;
    constructor Create(AMenu : TMenu16; const ALine : String; Delay : Integer);
    destructor  Destroy; override;
    procedure   Popped(Sender : TObject);
  end;

  // Told when the component it watches is freed.
  TFreeWatch = class(TComponent)
  protected
    procedure Notification(AComponent : TComponent; Operation : TOperation); override;
  public
    Gone : Boolean;
  end;

constructor TMenuLook.Create(AMenu : TMenu16; const ALine : String; Delay : Integer);
begin
  inherited Create;
  M:=AMenu;
  Line:=ALine;
  Timer:=TTimer.Create(nil);
  Timer.Interval:=Delay;
  Timer.OnTimer:=Tick;
  Safety:=TTimer.Create(nil);
  Safety.Interval:=4000;
  Safety.OnTimer:=SafetyTick;
end;

destructor TMenuLook.Destroy;
begin
  Timer.Free;
  Safety.Free;
  inherited Destroy;
end;

procedure TMenuLook.Tick(Sender : TObject);
begin
  Timer.Enabled:=False;
  InMenu:=MenuLoopOpen;
  if Line<>'' then
  begin
    RunMenuLine(M,Line);
    Ran:=True;
  end
  else EndMenu;
end;

procedure TMenuLook.SafetyTick(Sender : TObject);
begin
  Safety.Enabled:=False;
  SafetyFired:=True;
  EndMenu;
end;

procedure TMenuLook.Popped(Sender : TObject);
begin
  Opened:=True;
end;

procedure TFreeWatch.Notification(AComponent : TComponent; Operation : TOperation);
begin
  inherited Notification(AComponent,Operation);
  if Operation=opRemove then Gone:=True;
end;

procedure Pump(Ms : Integer);
var
  T : QWord;
begin
  T:=GetTickCount64+QWord(Ms);
  while GetTickCount64<T do
  begin
    Application.ProcessMessages;
    Sleep(5);
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoMenuGroupTests.SetUp;
begin
  Application.Initialize;   // the console runner never does; registers the window classes
  M:=TMenu16.Create;
  M.ScriptStart;
end;

procedure TEuoMenuGroupTests.TearDown;
begin
  M.Free;
end;

function TEuoMenuGroupTests.Res(const Line : String) : String;
begin
  M.MenuRes:='<unchanged>';
  RunMenuLine(M,Line);
  Result:=M.MenuRes;
end;

procedure TEuoMenuGroupTests.Run(const Line : String);
begin
  RunMenuLine(M,Line);
end;

function TEuoMenuGroupTests.Ctrl(const Name : String) : TControl;
var
  Cnt : Integer;
begin
  Result:=nil;
  for Cnt:=0 to M.RegistryCount-1 do
    if M.RegistryName(Cnt)=Name then Exit(M.RegistryCtrl(Cnt));
  Fail(Name+' is not registered');
end;

function TEuoMenuGroupTests.Has(const Name : String) : Boolean;
begin
  Result:=NameCount(Name)>0;
end;

function TEuoMenuGroupTests.NameCount(const Name : String) : Integer;
var
  Cnt : Integer;
begin
  Result:=0;
  for Cnt:=0 to M.RegistryCount-1 do
    if M.RegistryName(Cnt)=Name then Inc(Result);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoMenuGroupTests.TestCreate;
var
  Cnt : Integer;
  G   : TControl;
begin
  Run('menu group Opts 10 20 150 80 My options');
  G:=Ctrl('opts');
  AssertTrue('a group box', G is TGroupBox);
  for Cnt:=0 to M.RegistryCount-1 do
    if M.RegistryName(Cnt)='opts' then AssertEquals('its kind', MT_GROUP, M.RegistryKind(Cnt));
  AssertEquals('10', Res('menu getprop opts left'));
  AssertEquals('20', Res('menu getprop opts top'));
  AssertEquals('150', Res('menu getprop opts width'));
  AssertEquals('80', Res('menu getprop opts height'));
  AssertEquals('in form0', 'form0', Res('menu getprop opts parent'));
  AssertEquals('the caption', 'My options', G.Caption);
  AssertEquals('the default font', 'Arial', Res('menu getprop opts fontname'));
  AssertEquals('-1', Res('menu getprop opts visible'));

  Run('menu group plain 0 0 50 40');
  AssertEquals('no text: an empty caption', '', Res('menu getprop plain text'));
  Run('menu group off -5 -6 50 40 Off');
  AssertEquals('a negative position is fine', '-5', Res('menu getprop off left'));
end;

procedure TEuoMenuGroupTests.TestBadLinesCreateNothing;
begin
  Run('menu group a 10 20 150');
  Run('menu group b x 20 150 80 T');
  Run('menu group c 10 y 150 80 T');
  Run('menu group d 10 20 -5 80 T');
  Run('menu group e 10 20 150 -1 T');
  Run('menu group f 10 20 w 80 T');
  AssertFalse('too few words', Has('a'));
  AssertFalse('x not a number', Has('b'));
  AssertFalse('y not a number', Has('c'));
  AssertFalse('negative width', Has('d'));
  AssertFalse('negative height', Has('e'));
  AssertFalse('width not a number', Has('f'));
  AssertEquals('only form0', 1, M.RegistryCount);
  Run('menu text t 0 0 hi');
  AssertEquals('the default parent did not move', 'form0', Res('menu getprop t parent'));
end;

// As with a panel, a second box of a taken name is not registered, but the controls after it go
// into it.
procedure TEuoMenuGroupTests.TestTakenNameStillTakesTheControlsAfterIt;
var
  T : TControl;
begin
  Run('menu group g 10 10 100 60 First');
  Run('menu group g 10 80 100 60 Second');
  AssertEquals('one g', 1, NameCount('g'));
  AssertEquals('the first keeps the name', 'First', Res('menu getprop g text'));
  Run('menu text t 5 5 hi');
  T:=Ctrl('t');
  AssertTrue('in a group box', T.Parent is TGroupBox);
  AssertTrue('but not the registered one', T.Parent<>Ctrl('g'));
end;

procedure TEuoMenuGroupTests.TestCaption;
begin
  Run('menu group g 10 10 150 80 Start');
  AssertEquals('getprop text', 'Start', Res('menu getprop g text'));
  AssertEquals('menu get', 'Start', Res('menu get g'));
  Run('menu setprop g text Two words');
  AssertEquals('Two words', Res('menu getprop g text'));
  AssertEquals('Two words', Res('menu get g'));
  Run('menu set g Pay $5 now');
  AssertEquals('menu set keeps the $', 'Pay $5 now', Res('menu get g'));
  AssertEquals('on the box too', 'Pay $5 now', Ctrl('g').Caption);
  AssertEquals('getprop reads it', 'Pay $5 now', Res('menu getprop g text'));
  AssertEquals('getnum: not a number', '7', Res('menu getnum g 7'));
  Run('menu set nothere x');
  AssertEquals('menu get of no name', 'N/A', Res('menu get nothere'));
end;

procedure TEuoMenuGroupTests.TestProperties;
begin
  Run('menu group g 10 10 150 80 Box');
  Run('menu setprop g left 30');
  Run('menu setprop g top 40');
  Run('menu setprop g width 160');
  Run('menu setprop g height 90');
  AssertEquals('30', Res('menu getprop g left'));
  AssertEquals('40', Res('menu getprop g top'));
  AssertEquals('160', Res('menu getprop g width'));
  AssertEquals('90', Res('menu getprop g height'));
  Run('menu setprop g visible #false');
  AssertEquals('0', Res('menu getprop g visible'));
  Run('menu setprop g enabled #false');
  AssertEquals('0', Res('menu getprop g enabled'));
  Run('menu setprop g tooltip Pick one');
  AssertEquals('Pick one', Res('menu getprop g tooltip'));
  Run('menu setprop g color 255');
  AssertEquals('255', Res('menu getprop g color'));
  Run('menu setprop g fontcolor 16711680');
  AssertEquals('16711680', Res('menu getprop g fontcolor'));
  Run('menu setprop g fontname Courier New');
  AssertEquals('Courier New', Res('menu getprop g fontname'));
  Run('menu setprop g fontsize 12');
  AssertEquals('12', Res('menu getprop g fontsize'));
  Run('menu setprop g fontstyle 3');
  AssertEquals('3', Res('menu getprop g fontstyle'));

  AssertEquals('no checked', '<unchanged>', Res('menu getprop g checked'));
  AssertEquals('no alignment', '<unchanged>', Res('menu getprop g alignment'));
  AssertEquals('no scrollbars', '<unchanged>', Res('menu getprop g scrollbars'));
  AssertEquals('no wordwrap', '<unchanged>', Res('menu getprop g wordwrap'));
  Run('menu setprop g alignment 2');
  AssertEquals('setprop of one it lacks changes nothing', 'Box', Res('menu getprop g text'));

  Run('menu panel p 0 0 50 50');
  AssertEquals('a panel still has no text', '<unchanged>', Res('menu getprop p text'));
  AssertEquals('nor a font', '<unchanged>', Res('menu getprop p fontname'));
end;

procedure TEuoMenuGroupTests.TestHoldsControls;
begin
  Run('menu group g 10 10 200 120 Outer');
  AssertEquals('the default parent', 'g', Res('menu getdef parent'));
  Run('menu button b 5 5 60 20 Go');
  AssertEquals('created inside it', 'g', Res('menu getprop b parent'));
  Run('menu group h 5 30 150 60 Inner');
  AssertEquals('a box in a box', 'g', Res('menu getprop h parent'));
  Run('menu check c 5 5 100 20 #true Inside');
  AssertEquals('into the inner one', 'h', Res('menu getprop c parent'));

  Run('menu setdef parent form0');
  Run('menu edit e 10 140 100 hi');
  AssertEquals('form0', Res('menu getprop e parent'));
  Run('menu setprop e parent g');
  AssertEquals('moved into it', 'g', Res('menu getprop e parent'));
  AssertTrue('really', Ctrl('e').Parent=Ctrl('g'));
  Run('menu setdef parent h');
  AssertEquals('setdef parent to it', 'h', Res('menu getdef parent'));

  Run('menu setprop g parent g');
  AssertEquals('not into itself', 'form0', Res('menu getprop g parent'));
  Run('menu setprop g parent h');
  AssertEquals('not into its own child', 'form0', Res('menu getprop g parent'));
  Run('menu setprop b parent h');
  AssertEquals('a child into the other box', 'h', Res('menu getprop b parent'));
end;

procedure TEuoMenuGroupTests.TestRadioGroupsPerBox;
begin
  Run('menu group a 10 10 120 70 Size');
  Run('menu radio small 5 5 100 20 #true Small');
  Run('menu radio large 5 30 100 20 #false Large');
  Run('menu setdef parent form0');
  Run('menu group b 140 10 120 70 Speed');
  Run('menu radio slow 5 5 100 20 #true Slow');
  Run('menu radio fast 5 30 100 20 #false Fast');
  AssertEquals('small checked', '-1', Res('menu get small'));
  AssertEquals('slow checked too: another group', '-1', Res('menu get slow'));
  Run('menu set large 1');
  AssertEquals('large checked', '-1', Res('menu get large'));
  AssertEquals('small unchecked', '0', Res('menu get small'));
  AssertEquals('slow untouched', '-1', Res('menu get slow'));
  Run('menu setprop fast checked #true');
  AssertEquals('fast checked', '-1', Res('menu get fast'));
  AssertEquals('slow unchecked', '0', Res('menu get slow'));
  AssertEquals('large untouched', '-1', Res('menu get large'));
end;

procedure TEuoMenuGroupTests.TestDeleteFreesChildren;
var
  HG, HB, HH : HWND;
begin
  Run('menu group g 10 10 200 120 Outer');
  Run('menu button b 5 5 60 20 Go');
  Run('menu group h 5 30 150 60 Inner');
  Run('menu text t 5 5 hi');
  Run('menu setdef parent form0');
  Run('menu button keep 10 140 60 20 Keep');
  AssertEquals('form0, g, b, h, t, keep', 6, M.RegistryCount);
  HG:=TWinControl(Ctrl('g')).Handle;
  HB:=TWinControl(Ctrl('b')).Handle;
  HH:=TWinControl(Ctrl('h')).Handle;
  AssertTrue(IsWindow(HG) and IsWindow(HB) and IsWindow(HH));

  Run('menu delete g');
  AssertFalse('g gone', Has('g'));
  AssertFalse('its button gone', Has('b'));
  AssertFalse('the inner box gone', Has('h'));
  AssertFalse('its text gone', Has('t'));
  AssertTrue('the rest stays', Has('keep') and Has('form0'));
  AssertFalse('the box''s window is destroyed', IsWindow(HG));
  AssertFalse('the button''s', IsWindow(HB));
  AssertFalse('the inner box''s', IsWindow(HH));
  AssertEquals('getprop of a deleted child', '<unchanged>', Res('menu getprop b left'));
end;

procedure TEuoMenuGroupTests.TestClearAndStartFreeIt;
var
  HG, HB : HWND;
begin
  Run('menu group g 10 10 200 120 Outer');
  Run('menu button b 5 5 60 20 Go');
  HG:=TWinControl(Ctrl('g')).Handle;
  HB:=TWinControl(Ctrl('b')).Handle;
  Run('menu clear');
  AssertEquals('only form0 after menu clear', 1, M.RegistryCount);
  AssertFalse('the box''s window is destroyed', IsWindow(HG));
  AssertFalse('the button''s', IsWindow(HB));
  Run('menu text t 0 0 hi');
  AssertEquals('controls go into form0 again', 'form0', Res('menu getprop t parent'));

  Run('menu group g 10 10 200 120 Again');
  Run('menu button b 5 5 60 20 Go');
  HG:=TWinControl(Ctrl('g')).Handle;
  HB:=TWinControl(Ctrl('b')).Handle;
  M.ScriptStart;
  AssertEquals('only form0 after the next start', 1, M.RegistryCount);
  AssertFalse(IsWindow(HG));
  AssertFalse(IsWindow(HB));
end;

procedure TEuoMenuGroupTests.TestDeletingItsFormFreesIt;
const
  Title = 'EuoMenuGroupTests form';
var
  HG  : HWND;
  Cnt : Integer;
begin
  Run('menu form f 50 50 300 200 '+Title);
  Run('menu group g 10 10 200 120 In a form');
  Run('menu button b 5 5 60 20 Go');
  AssertEquals('in the form', 'f', Res('menu getprop g parent'));
  HG:=TWinControl(Ctrl('g')).Handle;
  Run('menu delete f');
  AssertFalse(Has('g') or Has('b') or Has('f'));
  AssertFalse('the box''s window is destroyed', IsWindow(HG));
  for Cnt:=0 to Screen.CustomFormCount-1 do
    AssertFalse('the form is gone', Screen.CustomForms[Cnt].Caption=Title);
end;

// LCL's client area of a group box: 2 pixels in, the caption font's height plus 3 down.
procedure TEuoMenuGroupTests.TestChildOriginIsInsideTheFrame;
var
  G    : TGroupBox;
  B    : TWinControl;
  O, K : TPoint;

  function TextHeight(F : TFont) : Integer;
  var
    DC  : HDC;
    Old : HGDIOBJ;
    TM  : Windows.TTextMetric;
  begin
    DC:=GetDC(0);
    Old:=SelectObject(DC,F.Reference.Handle);
    GetTextMetrics(DC,TM);
    SelectObject(DC,Old);
    ReleaseDC(0,DC);
    Result:=TM.tmHeight;
  end;

begin
  Run('menu font size 14');
  Run('menu group g 10 10 200 100 Caption');
  Run('menu button b 0 0 50 20 B');
  AssertEquals('reads 0', '0', Res('menu getprop b left'));
  AssertEquals('reads 0', '0', Res('menu getprop b top'));
  G:=TGroupBox(Ctrl('g'));
  B:=TWinControl(Ctrl('b'));
  G.HandleNeeded;
  B.HandleNeeded;
  O:=G.ClientOrigin;
  K:=G.Parent.ClientToScreen(Point(G.Left,G.Top));
  AssertEquals('2 pixels in', 2, O.X-K.X);
  AssertEquals('below the caption', TextHeight(G.Font)+3, O.Y-K.Y);
  AssertTrue('so lower than the caption''s text', O.Y-K.Y>14);
  AssertEquals('the button is there', O.X, B.ClientOrigin.X);
  AssertEquals('the button is there', O.Y, B.ClientOrigin.Y);

  Run('menu setprop g fontsize 24');
  O:=G.ClientOrigin;
  K:=G.Parent.ClientToScreen(Point(G.Left,G.Top));
  AssertEquals('a bigger caption moves it down', TextHeight(G.Font)+3, O.Y-K.Y);
  AssertEquals('the button with it', O.Y, B.ClientOrigin.Y);
  AssertEquals('still reads 0', '0', Res('menu getprop b top'));
end;

// What the window shows: the box's colour inside it, its font colour in the caption.
procedure TEuoMenuGroupTests.TestColoursShow;
const
  Title = 'EuoMenuGroupTests colours';
var
  F     : TCustomForm;
  G     : TGroupBox;
  Bmp   : TBitmap;
  X, Y  : Integer;
  Blues : Integer;
  Cnt   : Integer;
  C     : TColor;
begin
  Run('menu window title '+Title);
  Run('menu window size 260 160');
  Run('menu font size 14');
  Run('menu group g 10 10 220 120 WWWWWWWW');
  Run('menu setprop g color 255');            // $0000FF: red
  Run('menu setprop g fontcolor 16711680');   // $FF0000: blue
  Run('menu show 300 300');
  for Cnt:=1 to 20 do
  begin
    Application.ProcessMessages;
    Sleep(10);
  end;
  G:=TGroupBox(Ctrl('g'));
  F:=GetParentForm(G);
  if (F=nil) or not F.Showing then
  begin
    Ignore('MENU form could not be shown in this session');
    Exit;
  end;
  Bmp:=F.GetFormImage;
  try
    C:=ColorToRGB(Bmp.Canvas.Pixels[G.Left+G.Width div 2,G.Top+G.Height div 2]);
    if C=0 then
    begin
      Ignore('the window could not be captured in this session');
      Exit;
    end;
    AssertEquals('the box''s colour inside it', $0000FF, C);
    Blues:=0;
    for Y:=G.Top to G.Top+20 do
      for X:=G.Left+5 to G.Left+150 do
      begin
        C:=ColorToRGB(Bmp.Canvas.Pixels[X,Y]);
        if (Blue(C)>150) and (Red(C)<100) and (Green(C)<100) then Inc(Blues);
      end;
    AssertTrue('the caption in its font colour', Blues>50);
  finally
    Bmp.Free;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////
// "menu tabs" / "menu page": a tab control (TPageControl) and its pages (TTabSheet).

procedure TEuoMenuTabsTests.SetUp;
begin
  Application.Initialize;
  M:=TMenu16.Create;
  M.ScriptStart;
end;

procedure TEuoMenuTabsTests.TearDown;
begin
  M.Free;
end;

function TEuoMenuTabsTests.Res(const Line : String) : String;
begin
  M.MenuRes:='<unchanged>';
  RunMenuLine(M,Line);
  Result:=M.MenuRes;
end;

procedure TEuoMenuTabsTests.Run(const Line : String);
begin
  RunMenuLine(M,Line);
end;

function TEuoMenuTabsTests.Ctrl(const Name : String) : TControl;
var
  Cnt : Integer;
begin
  Result:=nil;
  for Cnt:=0 to M.RegistryCount-1 do
    if M.RegistryName(Cnt)=Name then Exit(M.RegistryCtrl(Cnt));
  Fail(Name+' is not registered');
end;

function TEuoMenuTabsTests.Has(const Name : String) : Boolean;
var
  Cnt : Integer;
begin
  Result:=False;
  for Cnt:=0 to M.RegistryCount-1 do
    if M.RegistryName(Cnt)=Name then Exit(True);
end;

function TEuoMenuTabsTests.Tabs(const Name : String) : TPageControl;
begin
  AssertTrue(Name+' is a tab control', Ctrl(Name) is TPageControl);
  Result:=TPageControl(Ctrl(Name));
end;

function TEuoMenuTabsTests.KindOf(const Name : String) : Integer;
var
  Cnt : Integer;
begin
  Result:=0;
  for Cnt:=0 to M.RegistryCount-1 do
    if M.RegistryName(Cnt)=Name then Exit(M.RegistryKind(Cnt));
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoMenuTabsTests.TestCreate;
begin
  Run('menu tabs Book 10 20 200 120');
  AssertTrue('a tab control', Ctrl('book') is TPageControl);
  AssertEquals('its kind', MT_TABS, KindOf('book'));
  AssertEquals('10', Res('menu getprop book left'));
  AssertEquals('20', Res('menu getprop book top'));
  AssertEquals('200', Res('menu getprop book width'));
  AssertEquals('120', Res('menu getprop book height'));
  AssertEquals('in form0', 'form0', Res('menu getprop book parent'));
  AssertEquals('no page yet', '0', Res('menu get book'));
  AssertEquals('no page yet', '0', Res('menu getprop book page'));
  AssertEquals('tabs on top as created', '0', Res('menu getprop book tabposition'));
  AssertEquals('it is not the default parent', 'form0', Res('menu getdef parent'));
  Run('menu text a 0 0 hi');
  AssertEquals('so controls still go into form0', 'form0', Res('menu getprop a parent'));

  Run('menu page p1 book First page');
  AssertTrue('a page', Ctrl('p1') is TTabSheet);
  AssertEquals('its kind', MT_PAGE, KindOf('p1'));
  AssertEquals('its caption', 'First page', TTabSheet(Ctrl('p1')).Caption);
  AssertEquals('in the tab control', 'book', Res('menu getprop p1 parent'));
  AssertEquals('one page', 1, Tabs('book').PageCount);
  AssertEquals('the page is the default parent', 'p1', Res('menu getdef parent'));
  AssertEquals('the first page is shown', '1', Res('menu get book'));
  Run('menu button b 5 5 60 20 Go');
  AssertEquals('controls go onto it', 'p1', Res('menu getprop b parent'));
  Run('menu page p2 book');
  AssertEquals('no text: an empty caption', '', Res('menu getprop p2 text'));
  AssertTrue('the second is the second page', Tabs('book').Pages[1]=Ctrl('p2'));
  AssertEquals('adding a page leaves the first shown', '1', Res('menu get book'));
end;

procedure TEuoMenuTabsTests.TestBadLinesCreateNothing;
begin
  Run('menu tabs a 10 20 200');
  Run('menu tabs b x 20 200 100');
  Run('menu tabs c 10 20 -5 100');
  Run('menu tabs d 10 20 200 h');
  AssertFalse('too few words', Has('a'));
  AssertFalse('x not a number', Has('b'));
  AssertFalse('negative width', Has('c'));
  AssertFalse('height not a number', Has('d'));
  Run('menu tabs t 10 10 200 100');
  Run('menu button btn 10 120 60 20 B');
  Run('menu page p1');
  Run('menu page p2 nothere Two');
  Run('menu page p3 form0 Three');
  Run('menu page p4 btn Four');
  AssertFalse('no tab control named', Has('p1'));
  AssertFalse('no such control', Has('p2'));
  AssertFalse('form0 is not a tab control', Has('p3'));
  AssertFalse('a button is not either', Has('p4'));
  AssertEquals('no page was added', 0, Tabs('t').PageCount);
  AssertEquals('the default parent did not move', 'form0', Res('menu getdef parent'));
end;

// As with a panel, a second page of a taken name is not registered; it is still a page of the
// tab control, and the controls after it go onto it.
procedure TEuoMenuTabsTests.TestTakenPageNameStillTakesTheControlsAfterIt;
var
  B : TControl;
begin
  Run('menu tabs t 10 10 200 100');
  Run('menu page p t First');
  Run('menu page p t Second');
  AssertEquals('the first keeps the name', 'First', Res('menu getprop p text'));
  AssertEquals('both are pages', 2, Tabs('t').PageCount);
  Run('menu button b 5 5 60 20 Go');
  B:=Ctrl('b');
  AssertTrue('on a page', B.Parent is TTabSheet);
  AssertTrue('the unregistered one', B.Parent<>Ctrl('p'));
end;

procedure TEuoMenuTabsTests.TestActivePage;
begin
  Run('menu tabs t 10 10 200 100');
  Run('menu page p1 t One');
  Run('menu page p2 t Two');
  Run('menu page p3 t Three');
  Run('menu set t 2');
  AssertEquals('menu set shows page 2', '2', Res('menu get t'));
  AssertEquals('the property reads it', '2', Res('menu getprop t page'));
  AssertTrue('really', Tabs('t').ActivePage=Ctrl('p2'));
  Run('menu setprop t page 3');
  AssertEquals('setprop page', '3', Res('menu get t'));
  Run('menu set t 0');
  AssertEquals('0 changes nothing', '3', Res('menu get t'));
  Run('menu set t 4');
  AssertEquals('past the last changes nothing', '3', Res('menu get t'));
  Run('menu set t two');
  AssertEquals('not a number changes nothing', '3', Res('menu get t'));
  Run('menu setprop t page -1');
  AssertEquals('-1 changes nothing', '3', Res('menu getprop t page'));
  Run('menu setprop t page 1');
  AssertEquals('1', Res('menu get t'));
  AssertEquals('getnum reads it', '1', Res('menu getnum t 9'));
end;

procedure TEuoMenuTabsTests.TestPageProperties;
begin
  Run('menu tabs t 10 10 200 100');
  Run('menu page p1 t One');
  AssertEquals('menu get: the caption', 'One', Res('menu get p1'));
  Run('menu set p1 Pay $5');
  AssertEquals('menu set, $ as written', 'Pay $5', Res('menu get p1'));
  AssertEquals('on the tab', 'Pay $5', TTabSheet(Ctrl('p1')).Caption);
  Run('menu setprop p1 text First');
  AssertEquals('First', Res('menu getprop p1 text'));
  Run('menu setprop p1 tooltip The first page');
  AssertEquals('The first page', Res('menu getprop p1 tooltip'));
  Run('menu setprop p1 enabled #false');
  AssertEquals('0', Res('menu getprop p1 enabled'));
  Run('menu setprop p1 color 65280');
  AssertEquals('65280', Res('menu getprop p1 color'));
  AssertEquals('its tab is shown', '-1', Res('menu getprop p1 visible'));
  Run('menu setprop p1 visible #false');
  AssertEquals('its tab is hidden', '0', Res('menu getprop p1 visible'));
  AssertFalse('TabVisible', TTabSheet(Ctrl('p1')).TabVisible);
  Run('menu setprop p1 visible #true');
  AssertTrue('TabVisible again', TTabSheet(Ctrl('p1')).TabVisible);

  AssertEquals('no position', '<unchanged>', Res('menu getprop p1 left'));
  AssertEquals('no position', '<unchanged>', Res('menu getprop p1 top'));
  AssertEquals('no size', '<unchanged>', Res('menu getprop p1 width'));
  AssertEquals('no size', '<unchanged>', Res('menu getprop p1 height'));
  AssertEquals('no font', '<unchanged>', Res('menu getprop p1 fontname'));
  AssertEquals('no page of its own', '<unchanged>', Res('menu getprop p1 page'));
end;

procedure TEuoMenuTabsTests.TestTabsProperties;
const
  TCS_BOTTOM_   = $0002;
  TCS_VERTICAL_ = $0080;
var
  T     : TPageControl;
  Style : LongInt;
begin
  Run('menu tabs t 10 10 200 100');
  Run('menu page p1 t One');
  T:=Tabs('t');
  Run('menu setprop t fontname Courier New');
  AssertEquals('Courier New', Res('menu getprop t fontname'));
  Run('menu setprop t fontsize 12');
  AssertEquals('12', Res('menu getprop t fontsize'));
  Run('menu setprop t fontstyle 1');
  AssertEquals('1', Res('menu getprop t fontstyle'));
  AssertEquals('no font colour: the tabs keep the system''s', '<unchanged>',
    Res('menu getprop t fontcolor'));
  Run('menu setprop t color 255');
  AssertEquals('255', Res('menu getprop t color'));
  Run('menu setprop t tooltip Pick a page');
  AssertEquals('Pick a page', Res('menu getprop t tooltip'));
  Run('menu setprop t visible #false');
  AssertEquals('0', Res('menu getprop t visible'));
  Run('menu setprop t visible #true');
  AssertEquals('no text', '<unchanged>', Res('menu getprop t text'));
  AssertEquals('no checked', '<unchanged>', Res('menu getprop t checked'));

  T.HandleNeeded;
  Run('menu setprop t tabposition 1');
  AssertEquals('1', Res('menu getprop t tabposition'));
  Style:=GetWindowLong(T.Handle,GWL_STYLE);
  AssertTrue('bottom: TCS_BOTTOM', (Style and TCS_BOTTOM_)<>0);
  AssertTrue('bottom: not vertical', (Style and TCS_VERTICAL_)=0);
  Run('menu setprop t tabposition 2');
  AssertEquals('2', Res('menu getprop t tabposition'));
  Style:=GetWindowLong(T.Handle,GWL_STYLE);
  AssertTrue('left: TCS_VERTICAL', (Style and TCS_VERTICAL_)<>0);
  AssertTrue('left: not TCS_RIGHT', (Style and TCS_BOTTOM_)=0);
  Run('menu setprop t tabposition 3');
  AssertEquals('3', Res('menu getprop t tabposition'));
  Style:=GetWindowLong(T.Handle,GWL_STYLE);
  AssertTrue('right: TCS_VERTICAL and TCS_RIGHT', (Style and (TCS_VERTICAL_ or TCS_BOTTOM_))=
    (TCS_VERTICAL_ or TCS_BOTTOM_));
  Run('menu setprop t tabposition 4');
  AssertEquals('4 is ignored', '3', Res('menu getprop t tabposition'));
  Run('menu setprop t tabposition -1');
  AssertEquals('-1 is ignored', '3', Res('menu getprop t tabposition'));
  Run('menu setprop t tabposition 0');
  Style:=GetWindowLong(T.Handle,GWL_STYLE);
  AssertTrue('top again', (Style and (TCS_VERTICAL_ or TCS_BOTTOM_))=0);
end;

// Hiding the tab of the page shown shows another page (LCL's PageRemoved).
procedure TEuoMenuTabsTests.TestHidingTheShownTab;
begin
  Run('menu tabs t 10 10 200 100');
  Run('menu page p1 t One');
  Run('menu page p2 t Two');
  Tabs('t').HandleNeeded;
  AssertEquals('1', Res('menu get t'));
  Run('menu setprop p1 visible #false');
  AssertEquals('the other page is shown', '2', Res('menu get t'));
  Run('menu setprop p1 visible #true');
  AssertEquals('showing the tab again leaves it', '2', Res('menu get t'));
end;

procedure TEuoMenuTabsTests.TestRefusedParents;
begin
  Run('menu tabs t 10 10 200 100');
  Run('menu page p1 t One');
  Run('menu button b 5 5 60 20 Go');
  Run('menu setdef parent form0');
  Run('menu panel pan 10 120 100 50');
  Run('menu setdef parent form0');
  Run('menu setprop b parent t');
  AssertEquals('a button is not moved into a tab control', 'p1', Res('menu getprop b parent'));
  Run('menu setprop p1 parent form0');
  AssertEquals('a page is not moved into a form', 't', Res('menu getprop p1 parent'));
  Run('menu setprop p1 parent pan');
  AssertEquals('nor into a panel', 't', Res('menu getprop p1 parent'));
  Run('menu setprop p1 parent b');
  AssertEquals('nor into a button', 't', Res('menu getprop p1 parent'));
  AssertEquals('still a page of t', 1, Tabs('t').PageCount);
  Run('menu setdef parent t');
  AssertEquals('setdef parent to a tab control is refused', 'form0', Res('menu getdef parent'));
  Run('menu edit e 10 180 100 hi');
  AssertEquals('and a control made after it goes where it went', 'form0', Res('menu getprop e parent'));
  Run('menu setdef parent p1');
  AssertEquals('setdef parent to a page', 'p1', Res('menu getdef parent'));
  Run('menu setprop pan parent p1');
  AssertEquals('a panel onto a page', 'p1', Res('menu getprop pan parent'));
end;

procedure TEuoMenuTabsTests.TestMovingAPage;
begin
  Run('menu tabs t 10 10 200 100');
  Run('menu page p1 t One');
  Run('menu button b 5 5 60 20 Go');
  Run('menu page p2 t Two');
  Run('menu setdef parent form0');
  Run('menu tabs u 10 120 200 100');
  Run('menu setprop p1 parent u');
  AssertEquals('moved to another tab control', 'u', Res('menu getprop p1 parent'));
  AssertEquals('t keeps one page', 1, Tabs('t').PageCount);
  AssertEquals('u has it', 1, Tabs('u').PageCount);
  AssertEquals('with its contents', 'p1', Res('menu getprop b parent'));
end;

procedure TEuoMenuTabsTests.TestRadioGroupsPerPage;
begin
  Run('menu tabs t 10 10 250 120');
  Run('menu page a t Size');
  Run('menu radio small 5 5 100 20 #true Small');
  Run('menu radio large 5 30 100 20 #false Large');
  Run('menu page b t Speed');
  Run('menu radio slow 5 5 100 20 #true Slow');
  Run('menu radio fast 5 30 100 20 #false Fast');
  AssertEquals('small checked', '-1', Res('menu get small'));
  AssertEquals('slow checked too: another group', '-1', Res('menu get slow'));
  Run('menu set large 1');
  AssertEquals('small unchecked', '0', Res('menu get small'));
  AssertEquals('slow untouched', '-1', Res('menu get slow'));
end;

procedure TEuoMenuTabsTests.TestDeletePages;
var
  HP, HB : HWND;
begin
  Run('menu tabs t 10 10 200 100');
  Run('menu page p1 t One');
  Run('menu page p2 t Two');
  Run('menu button b 5 5 60 20 Go');
  Run('menu page p3 t Three');
  Tabs('t').HandleNeeded;
  HP:=TWinControl(Ctrl('p2')).Handle;
  HB:=TWinControl(Ctrl('b')).Handle;
  Run('menu set t 3');
  Run('menu delete p2');
  AssertFalse('p2 gone', Has('p2'));
  AssertFalse('its button gone', Has('b'));
  AssertFalse('the page''s window is destroyed', IsWindow(HP));
  AssertFalse('the button''s', IsWindow(HB));
  AssertEquals('two pages left', 2, Tabs('t').PageCount);
  AssertEquals('the page shown is still Three, now the second', '2', Res('menu get t'));
  AssertTrue(Tabs('t').ActivePage=Ctrl('p3'));
  Run('menu delete p3');
  AssertEquals('the page shown deleted: another one is shown', '1', Res('menu get t'));
  Run('menu delete p1');
  AssertEquals('no page left', '0', Res('menu get t'));
  AssertTrue('the tab control stays', Has('t'));
end;

procedure TEuoMenuTabsTests.TestDeleteTabsClearAndStart;
var
  HT, HP, HB : HWND;
begin
  Run('menu tabs t 10 10 200 100');
  Run('menu page p1 t One');
  Run('menu button b 5 5 60 20 Go');
  Run('menu page p2 t Two');
  Tabs('t').HandleNeeded;
  HT:=Tabs('t').Handle;
  HP:=TWinControl(Ctrl('p1')).Handle;
  HB:=TWinControl(Ctrl('b')).Handle;
  Run('menu delete t');
  AssertFalse(Has('t') or Has('p1') or Has('p2') or Has('b'));
  AssertFalse('windows destroyed', IsWindow(HT) or IsWindow(HP) or IsWindow(HB));
  AssertEquals('only form0', 1, M.RegistryCount);
  // the default parent was a page of t, gone with it (as 1.6 does for any container)
  Run('menu setdef parent form0');

  Run('menu tabs t 10 10 200 100');
  Run('menu page p1 t One');
  Run('menu page p2 t Two');
  Run('menu set t 2');
  HT:=Tabs('t').Handle;
  Run('menu clear');
  AssertEquals('only form0 after menu clear', 1, M.RegistryCount);
  AssertFalse(IsWindow(HT));
  Run('menu tabs t 10 10 200 100');
  Run('menu page p1 t One');
  Run('menu page p2 t Two');
  AssertEquals('built again: page 1 is shown', '1', Res('menu get t'));
  HT:=Tabs('t').Handle;
  M.ScriptStart;
  AssertEquals('only form0 after the next start', 1, M.RegistryCount);
  AssertFalse(IsWindow(HT));
end;

// A page's inside starts beside the tab row, wherever the tabs are.
procedure TEuoMenuTabsTests.TestChildOriginBesideTheTabs;
var
  T    : TPageControl;
  B    : TWinControl;
  O, K : TPoint;
  Cnt  : Integer;
  Pos  : Integer;
  DX, DY : array[0..3] of Integer;
begin
  Run('menu window title EuoMenuTabsTests origin');
  Run('menu window size 340 230');
  Run('menu font size 12');
  Run('menu tabs t 10 10 300 200');
  Run('menu page p1 t First');
  Run('menu button b 0 0 60 22 B');
  Run('menu show 300 300');
  T:=Tabs('t');
  B:=TWinControl(Ctrl('b'));
  for Cnt:=1 to 10 do Application.ProcessMessages;
  if not GetParentForm(T).Showing then
  begin
    Ignore('MENU form could not be shown in this session');   // the windows are placed when shown
    Exit;
  end;
  for Pos:=0 to 3 do
  begin
    Run('menu setprop t tabposition '+IntToStr(Pos));
    for Cnt:=1 to 5 do Application.ProcessMessages;
    O:=B.ClientOrigin;
    K:=T.Parent.ClientToScreen(Point(T.Left,T.Top));
    DX[Pos]:=O.X-K.X;
    DY[Pos]:=O.Y-K.Y;
    AssertEquals('still reads 0', '0', Res('menu getprop b left'));
    AssertEquals('still reads 0', '0', Res('menu getprop b top'));
  end;
  AssertTrue(Format('top: below the tabs (%d,%d)',[DX[0],DY[0]]), (DY[0]>15) and (DX[0]<10));
  AssertTrue(Format('bottom: at the top (%d,%d)',[DX[1],DY[1]]), (DY[1]<10) and (DX[1]<10));
  AssertTrue(Format('left: right of the tabs (%d,%d)',[DX[2],DY[2]]), (DX[2]>15) and (DY[2]<10));
  AssertTrue(Format('right: at the left (%d,%d)',[DX[3],DY[3]]), (DX[3]<10) and (DY[3]<10));
end;

// What the window shows: the tab control's colour in its tab row, a page's colour inside it.
procedure TEuoMenuTabsTests.TestColoursShow;
const
  Title = 'EuoMenuTabsTests colours';
var
  F    : TCustomForm;
  T    : TPageControl;
  Bmp  : TBitmap;
  Cnt  : Integer;
  C    : TColor;
  O    : TPoint;
begin
  Run('menu window title '+Title);
  Run('menu window size 340 230');
  Run('menu tabs t 10 10 320 200');
  Run('menu page p1 t One');
  Run('menu page p2 t Two');
  Run('menu setprop t color 255');       // red
  Run('menu setprop p1 color 65280');    // green
  Run('menu show 300 300');
  for Cnt:=1 to 20 do
  begin
    Application.ProcessMessages;
    Sleep(10);
  end;
  T:=Tabs('t');
  F:=GetParentForm(T);
  if (F=nil) or not F.Showing then
  begin
    Ignore('MENU form could not be shown in this session');
    Exit;
  end;
  Bmp:=F.GetFormImage;
  try
    O:=F.ScreenToClient(TWinControl(Ctrl('p1')).ClientOrigin);
    C:=ColorToRGB(Bmp.Canvas.Pixels[O.X+100,O.Y+60]);
    if C=0 then
    begin
      Ignore('the window could not be captured in this session');
      Exit;
    end;
    AssertEquals('the page''s colour inside it', $00FF00, C);
    C:=ColorToRGB(Bmp.Canvas.Pixels[T.Left+T.Width-12,T.Top+6]);
    AssertEquals('the tab control''s colour in its tab row, past the tabs', $0000FF, C);
  finally
    Bmp.Free;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////
// "menu progress": a progress bar (TProgressBar).

procedure TEuoMenuProgressTests.SetUp;
begin
  Application.Initialize;
  M:=TMenu16.Create;
  M.ScriptStart;
end;

procedure TEuoMenuProgressTests.TearDown;
begin
  M.Free;
end;

function TEuoMenuProgressTests.Res(const Line : String) : String;
begin
  M.MenuRes:='<unchanged>';
  RunMenuLine(M,Line);
  Result:=M.MenuRes;
end;

procedure TEuoMenuProgressTests.Run(const Line : String);
begin
  RunMenuLine(M,Line);
end;

function TEuoMenuProgressTests.Ctrl(const Name : String) : TControl;
var
  Cnt : Integer;
begin
  Result:=nil;
  for Cnt:=0 to M.RegistryCount-1 do
    if M.RegistryName(Cnt)=Name then Exit(M.RegistryCtrl(Cnt));
  Fail(Name+' is not registered');
end;

function TEuoMenuProgressTests.Has(const Name : String) : Boolean;
var
  Cnt : Integer;
begin
  Result:=False;
  for Cnt:=0 to M.RegistryCount-1 do
    if M.RegistryName(Cnt)=Name then Exit(True);
end;

function TEuoMenuProgressTests.Bar(const Name : String) : TProgressBar;
begin
  AssertTrue(Name+' is a progress bar', Ctrl(Name) is TProgressBar);
  Result:=TProgressBar(Ctrl(Name));
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoMenuProgressTests.TestCreate;
var
  Cnt : Integer;
begin
  Run('menu progress Load 10 20 150 18');
  Bar('load');
  for Cnt:=0 to M.RegistryCount-1 do
    if M.RegistryName(Cnt)='load' then AssertEquals('its kind', MT_PROGRESS, M.RegistryKind(Cnt));
  AssertEquals('10', Res('menu getprop load left'));
  AssertEquals('20', Res('menu getprop load top'));
  AssertEquals('150', Res('menu getprop load width'));
  AssertEquals('18', Res('menu getprop load height'));
  AssertEquals('in form0', 'form0', Res('menu getprop load parent'));
  AssertEquals('min as created', '0', Res('menu getprop load min'));
  AssertEquals('max as created', '100', Res('menu getprop load max'));
  AssertEquals('position as created', '0', Res('menu getprop load position'));
  AssertEquals('menu get', '0', Res('menu get load'));
  AssertEquals('blocks as created', '0', Res('menu getprop load smooth'));
  AssertEquals('the system''s bar colour (clHighlight)', '-16777203', Res('menu getprop load barcolor'));
  AssertEquals('the default colour', '-16777201', Res('menu getprop load color'));
  AssertEquals('not a default parent', 'form0', Res('menu getdef parent'));
end;

procedure TEuoMenuProgressTests.TestBadLinesCreateNothing;
begin
  Run('menu progress a 10 20 150');
  Run('menu progress b x 20 150 18');
  Run('menu progress c 10 20 -5 18');
  Run('menu progress d 10 20 150 h');
  AssertFalse('too few words', Has('a'));
  AssertFalse('x not a number', Has('b'));
  AssertFalse('negative width', Has('c'));
  AssertFalse('height not a number', Has('d'));
  AssertEquals('only form0', 1, M.RegistryCount);
end;

procedure TEuoMenuProgressTests.TestPositionIsClamped;
begin
  Run('menu progress bar 10 10 150 18');
  Run('menu set bar 40');
  AssertEquals('menu set', '40', Res('menu get bar'));
  AssertEquals('getprop reads it', '40', Res('menu getprop bar position'));
  AssertEquals('on the bar', 40, Bar('bar').Position);
  Run('menu set bar 150');
  AssertEquals('above max: max', '100', Res('menu get bar'));
  Run('menu set bar -5');
  AssertEquals('below min: min', '0', Res('menu get bar'));
  Run('menu set bar 30');
  Run('menu set bar half');
  AssertEquals('not a number changes nothing', '30', Res('menu get bar'));
  Run('menu setprop bar position 75');
  AssertEquals('setprop position', '75', Res('menu get bar'));
  Run('menu setprop bar position 500');
  AssertEquals('setprop clamps too', '100', Res('menu getprop bar position'));
  AssertEquals('getnum reads it', '100', Res('menu getnum bar 7'));
end;

procedure TEuoMenuProgressTests.TestRange;
begin
  Run('menu progress bar 10 10 150 18');
  Run('menu set bar 80');
  Run('menu setprop bar max 50');
  AssertEquals('50', Res('menu getprop bar max'));
  AssertEquals('a shrinking range clamps the position', '50', Res('menu get bar'));
  Run('menu setprop bar min 60');
  AssertEquals('a min above max is ignored', '0', Res('menu getprop bar min'));
  Run('menu setprop bar min 20');
  AssertEquals('20', Res('menu getprop bar min'));
  Run('menu set bar 0');
  AssertEquals('below the new min: min', '20', Res('menu get bar'));
  Run('menu setprop bar max 10');
  AssertEquals('a max below min is ignored', '50', Res('menu getprop bar max'));
  Run('menu setprop bar min 50');
  AssertEquals('min equal to max', '50', Res('menu getprop bar min'));
  AssertEquals('so the position is it', '50', Res('menu get bar'));
  Run('menu setprop bar max 300');
  Run('menu setprop bar min -100');
  AssertEquals('-100', Res('menu getprop bar min'));
  AssertEquals('300', Res('menu getprop bar max'));
  Run('menu set bar -40');
  AssertEquals('-40', Res('menu get bar'));
end;

procedure TEuoMenuProgressTests.TestColourSmoothAndOthers;
const
  PBS_SMOOTH_ = $01;
var
  B : TProgressBar;
begin
  Run('menu progress bar 10 10 150 18');
  B:=Bar('bar');
  B.HandleNeeded;
  Run('menu setprop bar barcolor 255');
  AssertEquals('255', Res('menu getprop bar barcolor'));
  Run('menu setprop bar color 65535');
  AssertEquals('65535', Res('menu getprop bar color'));
  Run('menu setprop bar smooth #true');
  AssertEquals('-1', Res('menu getprop bar smooth'));
  AssertTrue('PBS_SMOOTH', (GetWindowLong(B.Handle,GWL_STYLE) and PBS_SMOOTH_)<>0);
  AssertEquals('the bar colour survives the new window', '255', Res('menu getprop bar barcolor'));
  Run('menu setprop bar smooth #false');
  AssertTrue('blocks again', (GetWindowLong(B.Handle,GWL_STYLE) and PBS_SMOOTH_)=0);
  Run('menu setprop bar tooltip Loading');
  AssertEquals('Loading', Res('menu getprop bar tooltip'));
  Run('menu setprop bar visible #false');
  AssertEquals('0', Res('menu getprop bar visible'));
  Run('menu setprop bar enabled #false');
  AssertEquals('0', Res('menu getprop bar enabled'));
  AssertEquals('no text', '<unchanged>', Res('menu getprop bar text'));
  AssertEquals('no font', '<unchanged>', Res('menu getprop bar fontname'));
  AssertEquals('no font colour', '<unchanged>', Res('menu getprop bar fontcolor'));
  AssertEquals('no page', '<unchanged>', Res('menu getprop bar page'));
  Run('menu panel p 0 100 100 50');
  AssertEquals('a panel has no position', '<unchanged>', Res('menu getprop p position'));
end;

procedure TEuoMenuProgressTests.TestInContainers;
begin
  Run('menu tabs t 10 10 200 120');
  Run('menu page p1 t One');
  Run('menu progress a 5 5 150 18');
  AssertEquals('onto a page', 'p1', Res('menu getprop a parent'));
  Run('menu setdef parent form0');
  Run('menu group g 10 140 200 60 Box');
  Run('menu progress b 5 5 150 18');
  AssertEquals('into a group box', 'g', Res('menu getprop b parent'));
  Run('menu progress c 5 30 150 18');
  AssertEquals('a bar is not a default parent', 'g', Res('menu getprop c parent'));
  Run('menu setprop c parent t');
  AssertEquals('not into a tab control', 'g', Res('menu getprop c parent'));
  Run('menu setprop c parent p1');
  AssertEquals('onto the page', 'p1', Res('menu getprop c parent'));
end;

procedure TEuoMenuProgressTests.TestFreed;
var
  H : HWND;
begin
  Run('menu group g 10 10 200 60 Box');
  Run('menu progress b 5 5 150 18');
  H:=TWinControl(Ctrl('b')).Handle;
  Run('menu delete g');
  AssertFalse('deleted with its box', Has('b'));
  AssertFalse('its window is destroyed', IsWindow(H));
  Run('menu setdef parent form0');
  Run('menu progress b 5 5 150 18');
  H:=TWinControl(Ctrl('b')).Handle;
  Run('menu delete b');
  AssertFalse(Has('b') or IsWindow(H));
  Run('menu progress b 5 5 150 18');
  H:=TWinControl(Ctrl('b')).Handle;
  Run('menu clear');
  AssertFalse('menu clear', Has('b') or IsWindow(H));
  Run('menu progress b 5 5 150 18');
  H:=TWinControl(Ctrl('b')).Handle;
  M.ScriptStart;
  AssertFalse('the next start', Has('b') or IsWindow(H));
end;

// What the window shows: the background in "color", the filled part in "barcolor", and still so
// after "smooth" makes the window again.
procedure TEuoMenuProgressTests.TestColoursShow;
var
  F   : TCustomForm;
  B   : TProgressBar;
  Bmp : TBitmap;
  Cnt : Integer;
  C1, C2 : TColor;

  procedure Grab;
  var
    I : Integer;
  begin
    for I:=1 to 10 do
    begin
      Application.ProcessMessages;
      Sleep(10);
    end;
    Bmp:=F.GetFormImage;
    try
      C1:=ColorToRGB(Bmp.Canvas.Pixels[B.Left+B.Width div 4,B.Top+B.Height div 2]);
      C2:=ColorToRGB(Bmp.Canvas.Pixels[B.Left+(B.Width*3) div 4,B.Top+B.Height div 2]);
    finally
      Bmp.Free;
    end;
  end;

begin
  Run('menu window title EuoMenuProgressTests colours');
  Run('menu window size 300 120');
  Run('menu progress bar 10 10 280 24');
  Run('menu setprop bar color 255');          // red background
  Run('menu setprop bar barcolor 16711680');  // blue bar
  Run('menu setprop bar smooth #true');
  Run('menu set bar 50');
  Run('menu show 300 300');
  B:=Bar('bar');
  F:=GetParentForm(B);
  for Cnt:=1 to 20 do
  begin
    Application.ProcessMessages;
    Sleep(10);
  end;
  if (F=nil) or not F.Showing then
  begin
    Ignore('MENU form could not be shown in this session');
    Exit;
  end;
  Grab;
  if (C1=0) and (C2=0) then
  begin
    Ignore('the window could not be captured in this session');
    Exit;
  end;
  AssertEquals('the filled half in barcolor', $FF0000, C1);
  AssertEquals('the rest in color', $0000FF, C2);
  Run('menu setprop bar smooth #false');
  Run('menu setprop bar smooth #true');
  Grab;
  AssertEquals('the bar colour kept through new windows', $FF0000, C1);
  AssertEquals('and the background', $0000FF, C2);
end;

////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////
// "menu status": a status bar (TStatusBar, one text).

procedure TEuoMenuStatusTests.SetUp;
begin
  Application.Initialize;
  M:=TMenu16.Create;
  M.ScriptStart;
end;

procedure TEuoMenuStatusTests.TearDown;
begin
  M.Free;
end;

function TEuoMenuStatusTests.Res(const Line : String) : String;
begin
  M.MenuRes:='<unchanged>';
  RunMenuLine(M,Line);
  Result:=M.MenuRes;
end;

procedure TEuoMenuStatusTests.Run(const Line : String);
begin
  RunMenuLine(M,Line);
end;

function TEuoMenuStatusTests.Ctrl(const Name : String) : TControl;
var
  Cnt : Integer;
begin
  Result:=nil;
  for Cnt:=0 to M.RegistryCount-1 do
    if M.RegistryName(Cnt)=Name then Exit(M.RegistryCtrl(Cnt));
  Fail(Name+' is not registered');
end;

function TEuoMenuStatusTests.Has(const Name : String) : Boolean;
var
  Cnt : Integer;
begin
  Result:=False;
  for Cnt:=0 to M.RegistryCount-1 do
    if M.RegistryName(Cnt)=Name then Exit(True);
end;

function TEuoMenuStatusTests.Bar(const Name : String) : TStatusBar;
begin
  AssertTrue(Name+' is a status bar', Ctrl(Name) is TStatusBar);
  Result:=TStatusBar(Ctrl(Name));
end;

function TEuoMenuStatusTests.Form(const Name : String) : TCustomForm;
begin
  AssertTrue(Name+' is a form', Ctrl(Name) is TCustomForm);
  Result:=TCustomForm(Ctrl(Name));
end;

procedure TEuoMenuStatusTests.TestCreate;
var
  Cnt : Integer;
  S   : TStatusBar;
begin
  Run('menu window size 300 150');
  Run('menu status sb Ready to go');
  S:=Bar('sb');
  for Cnt:=0 to M.RegistryCount-1 do
    if M.RegistryName(Cnt)='sb' then AssertEquals('its kind', MT_STATUS, M.RegistryKind(Cnt));
  AssertEquals('its text', 'Ready to go', Res('menu getprop sb text'));
  AssertEquals('one text', True, S.SimplePanel);
  AssertEquals('shown as the simple text', 'Ready to go', S.SimpleText);
  AssertFalse('no size grip on a window that is not resized', S.SizeGrip);
  AssertEquals('on form0', 'form0', Res('menu getprop sb parent'));
  AssertEquals('at its bottom', Ord(alBottom), Ord(S.Align));
  AssertEquals('the default font', 'Arial', Res('menu getprop sb fontname'));
  AssertEquals('10', Res('menu getprop sb fontsize'));
  AssertEquals('visible', '-1', Res('menu getprop sb visible'));
  AssertTrue('at least as tall as Windows makes one', S.Height>=20);
  AssertEquals('the form grows by it', 150+S.Height, Form('form0').ClientHeight);
  AssertEquals('its height stays the space above', '150', Res('menu getprop form0 height'));

  Run('menu form f2 0 0 200 100 Two');
  Run('menu status plain');
  AssertEquals('no text: an empty one', '', Res('menu getprop plain text'));
  AssertEquals('on the new form', 'f2', Res('menu getprop plain parent'));
end;

procedure TEuoMenuStatusTests.TestBadLinesCreateNothing;
var
  H : Integer;
begin
  Run('menu window size 300 150');
  Run('menu status');
  AssertEquals('no name: nothing', 1, M.RegistryCount);
  Run('menu status sb One');
  H:=Form('form0').ClientHeight;
  Run('menu status sb2 Two');
  AssertFalse('one per form: a second makes nothing', Has('sb2'));
  AssertEquals('and the form stays as it is', H, Form('form0').ClientHeight);
  Run('menu panel p 0 0 100 50');
  Run('menu status sb3 Three');
  AssertFalse('not from a panel of a form that has one either', Has('sb3'));
end;

procedure TEuoMenuStatusTests.TestOnTheFormOfTheDefaultParent;
begin
  Run('menu panel p 10 10 100 50');
  Run('menu status s0 In form0');
  AssertEquals('from a panel: on its form', 'form0', Res('menu getprop s0 parent'));
  Run('menu button b 0 0 40 20 B');
  AssertEquals('not a default parent: the panel still is', 'p', Res('menu getprop b parent'));

  Run('menu form f2 0 0 200 100 Two');
  Run('menu group g 5 5 150 60 G');
  Run('menu status s2 Two');
  AssertEquals('from a group box', 'f2', Res('menu getprop s2 parent'));

  Run('menu form f3 0 0 200 100 Three');
  Run('menu tabs t 5 5 150 60');
  Run('menu page pg t One');
  Run('menu status s3 Three');
  AssertEquals('from a page', 'f3', Res('menu getprop s3 parent'));
  Run('menu button c 0 0 40 20 C');
  AssertEquals('the page is still the default parent', 'pg', Res('menu getprop c parent'));
end;

procedure TEuoMenuStatusTests.TestTheFormGrows;
var
  F   : TCustomForm;
  S   : TStatusBar;
  H   : Integer;
  Btn : TControl;
begin
  Run('menu window size 300 150');
  Run('menu button b 10 120 60 25 Low');
  Run('menu status sb Hello');
  F:=Form('form0');
  S:=Bar('sb');
  H:=S.Height;
  AssertEquals(150+H, F.ClientHeight);
  Btn:=Ctrl('b');
  AssertEquals('a control keeps its place', 120, Btn.Top);

  Run('menu window size 320 180');
  AssertEquals('menu window size: the space above', '180', Res('menu getprop form0 height'));
  AssertEquals(180+H, F.ClientHeight);
  Run('menu setprop form0 height 200');
  AssertEquals('setprop height: the space above', '200', Res('menu getprop form0 height'));
  AssertEquals(200+H, F.ClientHeight);

  Run('menu setprop sb visible #false');
  AssertEquals('hidden: the form shrinks back', 200, F.ClientHeight);
  AssertEquals('200', Res('menu getprop form0 height'));
  Run('menu setprop sb visible #true');
  AssertEquals('shown again: it grows', 200+H, F.ClientHeight);

  Run('menu setprop sb fontsize 20');
  Run('menu setprop sb fontstyle 1');
  AssertTrue('a bigger font: a taller bar', S.Height>H);
  AssertEquals('and the form grows with it', 200+S.Height, F.ClientHeight);
  AssertEquals('200', Res('menu getprop form0 height'));
  Run('menu setprop sb fontsize 10');
  Run('menu setprop sb fontstyle 0');
  AssertEquals('back to the default font: the height it had', H, S.Height);

  Run('menu delete sb');
  AssertEquals('deleted: the form shrinks back', 200, F.ClientHeight);
  AssertEquals('200', Res('menu getprop form0 height'));
end;

procedure TEuoMenuStatusTests.TestText;
begin
  Run('menu status sb First');
  Run('menu set sb A$B');
  AssertEquals('menu set, "$" as written', 'A$B', Res('menu getprop sb text'));
  AssertEquals('menu get', 'A$B', Res('menu get sb'));
  AssertEquals('what it shows', 'A$B', Bar('sb').SimpleText);
  Run('menu setprop sb text Second line');
  AssertEquals('setprop text', 'Second line', Res('menu get sb'));
  AssertEquals('Second line', Bar('sb').SimpleText);
end;

procedure TEuoMenuStatusTests.TestParent;
var
  F0, F2 : TCustomForm;
  H0, H2 : Integer;
  S      : TStatusBar;
begin
  Run('menu window size 300 150');
  Run('menu status sb Moving');
  F0:=Form('form0');
  S:=Bar('sb');
  H0:=150;
  Run('menu form f2 0 0 200 100 Two');
  F2:=Form('f2');
  H2:=F2.ClientHeight;
  Run('menu panel p 0 0 100 50');

  Run('menu setprop sb parent f2');
  AssertEquals('onto another form', 'f2', Res('menu getprop sb parent'));
  AssertEquals('the old form shrinks back', H0, F0.ClientHeight);
  AssertEquals('the new one grows', H2+S.Height, F2.ClientHeight);
  AssertEquals('its height stays the space above', IntToStr(H2), Res('menu getprop f2 height'));

  Run('menu setprop sb parent p');
  AssertEquals('not onto a panel', 'f2', Res('menu getprop sb parent'));
  Run('menu setdef parent form0');
  Run('menu status s0 Zero');
  Run('menu setprop s0 parent f2');
  AssertEquals('not onto a form that has one', 'form0', Res('menu getprop s0 parent'));
  Run('menu setprop sb parent s0');
  AssertEquals('not into another status bar', 'f2', Res('menu getprop sb parent'));
  Run('menu setprop sb parent f2');
  AssertEquals('onto its own form: nothing changes', H2+S.Height, F2.ClientHeight);
end;

procedure TEuoMenuStatusTests.TestRows;
const
  Kept : array[0..7] of String = ('text', 'color', 'fontname', 'fontsize', 'fontstyle', 'tooltip',
    'visible', 'parent');
  Left : array[0..6] of String = ('left', 'top', 'width', 'height', 'fontcolor', 'enabled',
    'alignment');
var
  Cnt : Integer;
begin
  Run('menu status sb Rows');
  for Cnt:=Low(Kept) to High(Kept) do
    AssertTrue(Kept[Cnt]+' is a row', Res('menu getprop sb '+Kept[Cnt])<>'<unchanged>');
  for Cnt:=Low(Left) to High(Left) do
    AssertEquals(Left[Cnt]+' is not a row', '<unchanged>', Res('menu getprop sb '+Left[Cnt]));
  Run('menu setprop sb tooltip Tip');
  AssertEquals('Tip', Res('menu getprop sb tooltip'));
  Run('menu setprop sb color 255');
  AssertEquals('255', Res('menu getprop sb color'));
end;

procedure TEuoMenuStatusTests.TestFreed;
var
  H : HWND;
begin
  Run('menu window size 300 150');
  Run('menu status b Freed');
  H:=TWinControl(Ctrl('b')).Handle;
  Run('menu delete b');
  AssertFalse('deleted', Has('b') or IsWindow(H));
  Run('menu status b Freed');
  H:=TWinControl(Ctrl('b')).Handle;
  Run('menu clear');
  AssertFalse('menu clear', Has('b') or IsWindow(H));
  AssertEquals('form0 keeps its size, without the bar', 150, Form('form0').ClientHeight);
  AssertEquals('150', Res('menu getprop form0 height'));
  Run('menu form f2 0 0 200 100 Two');
  Run('menu status b Freed');
  H:=TWinControl(Ctrl('b')).Handle;
  Run('menu delete f2');
  AssertFalse('deleted with its form', Has('b') or IsWindow(H));
  Run('menu setdef parent form0');
  Run('menu status b Freed');
  H:=TWinControl(Ctrl('b')).Handle;
  M.ScriptStart;
  AssertFalse('the next start', Has('b') or IsWindow(H));
end;

// What the window shows: the bar at the bottom of the form's client area, below the space its
// height gives, in "color" behind its text.
procedure TEuoMenuStatusTests.TestColourShows;
var
  F   : TCustomForm;
  S   : TStatusBar;
  Bmp : TBitmap;
  Cnt : Integer;
  C   : TColor;
begin
  Run('menu window title EuoMenuStatusTests colour');
  Run('menu window size 300 120');
  Run('menu status sb Hi');
  Run('menu setprop sb color 255');   // red
  Run('menu show 300 300');
  S:=Bar('sb');
  F:=GetParentForm(S);
  for Cnt:=1 to 20 do
  begin
    Application.ProcessMessages;
    Sleep(10);
  end;
  if (F=nil) or not F.Showing then
  begin
    Ignore('MENU form could not be shown in this session');
    Exit;
  end;
  AssertEquals('below the space the height gives', 120, S.Top);
  AssertEquals('at the bottom', F.ClientHeight, S.Top+S.Height);
  Bmp:=F.GetFormImage;
  try
    C:=ColorToRGB(Bmp.Canvas.Pixels[S.Left+S.Width-20,S.Top+S.Height div 2]);
  finally
    Bmp.Free;
  end;
  if C=0 then
  begin
    Ignore('the window could not be captured in this session');
    Exit;
  end;
  AssertEquals('its colour behind the text', $0000FF, C);
end;

////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////
// "menu popup" / "menu item": menus.

procedure TEuoMenuItemTests.SetUp;
begin
  Application.Initialize;
  M:=TMenu16.Create;
  M.ScriptStart;
end;

procedure TEuoMenuItemTests.TearDown;
begin
  M.Free;
  Pump(120);   // entries freed while a menu was open go now
end;

function TEuoMenuItemTests.Res(const Line : String) : String;
begin
  M.MenuRes:='<unchanged>';
  RunMenuLine(M,Line);
  Result:=M.MenuRes;
end;

procedure TEuoMenuItemTests.Run(const Line : String);
begin
  RunMenuLine(M,Line);
end;

function TEuoMenuItemTests.Ctrl(const Name : String) : TControl;
var
  Cnt : Integer;
begin
  Result:=nil;
  for Cnt:=0 to M.RegistryCount-1 do
    if M.RegistryName(Cnt)=Name then Exit(M.RegistryCtrl(Cnt));
  Fail(Name+' is not registered');
end;

function TEuoMenuItemTests.Has(const Name : String) : Boolean;
var
  Cnt : Integer;
begin
  Result:=False;
  for Cnt:=0 to M.RegistryCount-1 do
    if M.RegistryName(Cnt)=Name then Exit(True);
end;

function TEuoMenuItemTests.KindOf(const Name : String) : Integer;
var
  Cnt : Integer;
begin
  Result:=0;
  for Cnt:=0 to M.RegistryCount-1 do
    if M.RegistryName(Cnt)=Name then Exit(M.RegistryKind(Cnt));
end;

function TEuoMenuItemTests.Form(const Name : String) : TCustomForm;
begin
  AssertTrue(Name+' is a form', Ctrl(Name) is TCustomForm);
  Result:=TCustomForm(Ctrl(Name));
end;

// The TMenuItem an item's stand-in owns.
function TEuoMenuItemTests.ItemOf(const Name : String) : TMenuItem;
begin
  AssertTrue(Name+' owns its menu item', (Ctrl(Name).ComponentCount=1) and (Ctrl(Name).Components[0] is TMenuItem));
  Result:=TMenuItem(Ctrl(Name).Components[0]);
end;

function TEuoMenuItemTests.PopupOf(const Name : String) : TPopupMenu;
begin
  AssertTrue(Name+' owns its popup', (Ctrl(Name).ComponentCount=1) and (Ctrl(Name).Components[0] is TPopupMenu));
  Result:=TPopupMenu(Ctrl(Name).Components[0]);
end;

procedure TEuoMenuItemTests.TestCreate;
var
  F : TCustomForm;
begin
  Run('menu window size 300 150');
  Run('menu item game form0 &Game');
  F:=Form('form0');
  AssertTrue('the first item makes the bar', F.Menu<>nil);
  AssertEquals(1, F.Menu.Items.Count);
  AssertEquals('&Game', F.Menu.Items[0].Caption);
  AssertEquals('its kind', MT_ITEM, KindOf('game'));
  AssertEquals('the inside stays', '150', Res('menu getprop form0 height'));
  AssertEquals(150, F.ClientHeight);
  Run('menu item new game New');
  Run('menu item line game -');
  Run('menu item quit game Quit');
  AssertEquals('a sub-menu', 3, ItemOf('game').Count);
  AssertTrue('a separator', ItemOf('line').IsLine);
  AssertTrue('the bar has one item still', F.Menu.Items.Count=1);
  Run('menu popup pm');
  AssertEquals(MT_POPUP, KindOf('pm'));
  Run('menu item one pm One');
  AssertEquals('into the popup', 1, PopupOf('pm').Items.Count);
  AssertEquals('One', Res('menu getprop one text'));
  AssertEquals('a bar item''s parent', 'form0', Res('menu getprop game parent'));
  AssertEquals('a sub-item''s', 'game', Res('menu getprop new parent'));
  AssertEquals('a popup item''s', 'pm', Res('menu getprop one parent'));
  AssertEquals('a popup''s: its form', 'form0', Res('menu getprop pm parent'));
  Run('menu item empty form0');
  AssertEquals('no text: an empty one', '', Res('menu getprop empty text'));
end;

procedure TEuoMenuItemTests.TestBadLinesCreateNothing;
var
  N : Integer;
begin
  N:=M.RegistryCount;
  Run('menu item a');
  Run('menu item b nosuch B');
  Run('menu popup');
  AssertEquals('nothing made', N, M.RegistryCount);
  Run('menu button btn 0 0 50 20 Btn');
  Run('menu item c btn C');
  AssertFalse('a button is no owner', Has('c'));
  AssertTrue('and no bar is made', Form('form0').Menu=nil);
end;

procedure TEuoMenuItemTests.TestTheInsideHeightStays;
var
  F : TCustomForm;
  H : Integer;
begin
  Run('menu window size 300 150');
  Run('menu status sb Ready');
  F:=Form('form0');
  H:=F.ClientHeight;
  Run('menu item a form0 A');
  AssertEquals('with a bar', H, F.ClientHeight);
  AssertEquals('150', Res('menu getprop form0 height'));
  AssertTrue('Windows has the bar', GetMenu(F.Handle)<>0);
  Run('menu item b form0 B');
  Run('menu setprop a text A much longer text');
  Run('menu setprop b visible #false');
  AssertEquals('after more changes', H, F.ClientHeight);
  Run('menu window size 320 160');
  AssertEquals('menu window size still sets the inside', '160', Res('menu getprop form0 height'));
  Run('menu delete a');
  Run('menu delete b');
  AssertTrue('the last item takes the bar away', F.Menu=nil);
  AssertTrue('in Windows too', GetMenu(F.Handle)=0);
  AssertEquals('160', Res('menu getprop form0 height'));
end;

procedure TEuoMenuItemTests.TestValues;
begin
  Run('menu item game form0 Game');
  Run('menu item opt game Options');
  Run('menu set game Play');
  AssertEquals('menu set and get: the text', 'Play', Res('menu get game'));
  AssertEquals('Play', ItemOf('game').Caption);
  Run('menu set opt A$B');
  AssertEquals('"$" as written', 'A$B', Res('menu getprop opt text'));
  Run('menu setprop opt text Settings');
  AssertEquals('Settings', Res('menu get opt'));
  AssertEquals('-1', Res('menu getprop opt enabled'));
  Run('menu setprop opt enabled #false');
  AssertFalse(ItemOf('opt').Enabled);
  AssertEquals('0', Res('menu getprop opt enabled'));
  Run('menu setprop opt visible #false');
  AssertFalse(ItemOf('opt').Visible);
  AssertEquals('0', Res('menu getprop opt visible'));
  AssertEquals('0', Res('menu getprop opt checked'));
  Run('menu setprop opt checked #true');
  AssertTrue(ItemOf('opt').Checked);
  AssertEquals('-1', Res('menu getprop opt checked'));
  Run('menu setprop opt parent form0');
  AssertEquals('parent is read only', 'game', Res('menu getprop opt parent'));
end;

procedure TEuoMenuItemTests.TestClicks;
begin
  Run('menu popup pm');
  Run('menu item a pm A');
  Run('menu item more pm More');
  Run('menu item deep more Deeper');
  M.SetMenuButton('N/A');
  ItemOf('a').Click;
  AssertEquals('a click writes its name', 'a', M.GetMenuButton);
  M.SetMenuButton('N/A');
  ItemOf('more').Click;
  AssertEquals('an item with sub-items writes nothing', 'N/A', M.GetMenuButton);
  ItemOf('deep').Click;
  AssertEquals('deep', M.GetMenuButton);
  Run('menu setprop a enabled #false');
  M.SetMenuButton('N/A');
  ItemOf('a').Click;
  AssertEquals('a disabled one writes nothing', 'N/A', M.GetMenuButton);
  Run('menu setprop a enabled #true');
  Run('menu setprop a checked #true');
  ItemOf('a').Click;
  AssertTrue('a click leaves the check mark alone', ItemOf('a').Checked);
  Run('menu item bar form0 Bar');
  ItemOf('bar').Click;
  AssertEquals('a menu-bar item too', 'bar', M.GetMenuButton);
end;

procedure TEuoMenuItemTests.TestDelete;
var
  W : TFreeWatch;
begin
  Run('menu item game form0 Game');
  Run('menu item new game New');
  Run('menu item deep new Deep');
  W:=TFreeWatch.Create(nil);
  try
    ItemOf('deep').FreeNotification(W);
    Run('menu delete game');
    AssertFalse('with its sub-items', Has('game') or Has('new') or Has('deep'));
    AssertTrue('their menu items are freed', W.Gone);
  finally
    W.Free;
  end;
  AssertTrue('the bar went with its last item', Form('form0').Menu=nil);

  Run('menu popup pm');
  Run('menu item one pm One');
  Run('menu button b 10 10 60 20 B');
  Run('menu setprop b popup pm');
  AssertTrue(Ctrl('b').PopupMenu<>nil);
  Run('menu delete pm');
  AssertFalse(Has('pm') or Has('one'));
  AssertTrue('a deleted popup detaches itself', Ctrl('b').PopupMenu=nil);
  AssertEquals('', Res('menu getprop b popup'));
  Run('menu item x form0 X');
  Run('menu item y x Y');
  Run('menu delete y');
  AssertTrue('a sub-item alone', Has('x') and not Has('y'));
  AssertEquals(0, ItemOf('x').Count);
end;

procedure TEuoMenuItemTests.TestFreedWithTheFormClearAndStart;
begin
  Run('menu form f2 0 0 200 100 Two');
  Run('menu popup p2');
  Run('menu item i2 p2 X');
  Run('menu item b2 f2 Bar');
  AssertEquals('a popup belongs to the form of the default parent', 'f2', Res('menu getprop p2 parent'));
  Run('menu delete f2');
  AssertFalse('deleted with the form', Has('p2') or Has('i2') or Has('b2'));
  Run('menu setdef parent form0');
  Run('menu window size 300 150');
  Run('menu item a form0 A');
  Run('menu popup pm');
  Run('menu item one pm One');
  Run('menu clear');
  AssertFalse('menu clear', Has('a') or Has('pm') or Has('one'));
  AssertTrue('form0 loses its bar', Form('form0').Menu=nil);
  AssertEquals('and keeps its size', '150', Res('menu getprop form0 height'));
  Run('menu item a form0 A');
  M.ScriptStart;
  AssertFalse('the next start', Has('a'));
  AssertTrue(Form('form0').Menu=nil);
end;

procedure TEuoMenuItemTests.TestAttach;
begin
  Run('menu popup pm');
  Run('menu item one pm One');
  Run('menu button b 10 10 60 20 B');
  AssertEquals('none as created', '', Res('menu getprop b popup'));
  Run('menu setprop b popup pm');
  AssertEquals('pm', Res('menu getprop b popup'));
  AssertTrue(Ctrl('b').PopupMenu=PopupOf('pm'));
  Run('menu setprop form0 popup pm');
  AssertEquals('on a form', 'pm', Res('menu getprop form0 popup'));
  Run('menu setprop b popup nosuch');
  AssertEquals('a name that is no popup changes nothing', 'pm', Res('menu getprop b popup'));
  Run('menu setprop b popup one');
  AssertEquals('an item is no popup', 'pm', Res('menu getprop b popup'));
  Run('menu setprop b popup');
  AssertEquals('nothing after it detaches', '', Res('menu getprop b popup'));
  AssertTrue(Ctrl('b').PopupMenu=nil);
  Run('menu status sb Ready');
  Run('menu setprop sb popup pm');
  AssertEquals('a Reforged control too', 'pm', Res('menu getprop sb popup'));
end;

procedure TEuoMenuItemTests.TestRows;
const
  NotItem : array[0..9] of String = ('color', 'fontname', 'fontsize', 'fontcolor', 'left', 'top',
    'width', 'height', 'tooltip', 'popup');
  NotPopup : array[0..7] of String = ('text', 'color', 'enabled', 'visible', 'checked', 'left',
    'width', 'popup');
var
  Cnt : Integer;
begin
  Run('menu popup pm');
  Run('menu item one pm One');
  for Cnt:=Low(NotItem) to High(NotItem) do
    AssertEquals('an item has no '+NotItem[Cnt], '<unchanged>', Res('menu getprop one '+NotItem[Cnt]));
  for Cnt:=Low(NotPopup) to High(NotPopup) do
    AssertEquals('a popup has no '+NotPopup[Cnt], '<unchanged>', Res('menu getprop pm '+NotPopup[Cnt]));
  Run('menu setdef parent pm');
  Run('menu button b 0 0 40 20 B');
  AssertEquals('a popup is no default parent', 'form0', Res('menu getprop b parent'));
end;

// On a shown window (the hand test's step 7): Windows enlarges the inside when the bar goes, and
// LCL, which still thinks it is the size it was, must not be trusted to put it back. The window's
// real client area is what counts.
procedure TEuoMenuItemTests.TestTheBarGoesOnAShownWindow;
var
  F    : TCustomForm;
  R    : TRect;
  Look : TMenuLook;
begin
  // the hand test's lines, in its order: the bar made before the window is shown
  Run('menu window title EuoMenuItemTests bar on a shown window');
  Run('menu window size 320 150');
  Run('menu button low 10 120 140 30 Low');
  Run('menu item game form0 &Game');
  Run('menu item new game &New');
  Run('menu item line game -');
  Run('menu item options game &Options');
  Run('menu item fast options Fast');
  Run('menu item quit game &Quit');
  Run('menu item help form0 &Help');
  Run('menu item about help &About');
  Run('menu setprop new checked #true');
  Run('menu setprop quit enabled #false');
  Run('menu popup pm');
  Run('menu item copy pm &Copy');
  Run('menu show 300 300');
  F:=Form('form0');
  Pump(200);
  if not F.Showing then
  begin
    Ignore('MENU form could not be shown in this session');
    Exit;
  end;
  GetClientRect(F.Handle,R);
  AssertEquals('with a bar: the inside as it was', 150, R.Bottom-R.Top);
  AssertEquals('150', Res('menu getprop form0 height'));
  Run('menu setprop new checked #false');
  Run('menu set game &Play');
  Run('menu setprop quit enabled #true');
  Run('menu setprop help visible #false');
  Pump(200);
  GetClientRect(F.Handle,R);
  AssertEquals('after the changes', 150, R.Bottom-R.Top);
  Run('menu setprop form0 popup pm');
  // as the hand test's user did: the menu bar opened (Alt+G) and the popup, each closed again
  Look:=TMenuLook.Create(M,'',400);
  try
    SetForegroundWindow(F.Handle);
    PostMessage(F.Handle,WM_SYSCOMMAND,SC_KEYMENU,Ord('p'));
    Pump(800);
  finally
    Look.Free;
  end;
  Look:=TMenuLook.Create(M,'',300);
  try
    PopupOf('pm').PopUp(400,300);
  finally
    Look.Free;
  end;
  Pump(200);
  Run('menu delete game');
  // between two script lines LCL's idle redraws changed menu bars (RedrawMenus): a bar left with
  // only a hidden item collapses, and the inside grows unless the bar was taken away at once
  DrawMenuBar(F.Handle);
  Pump(100);
  GetClientRect(F.Handle,R);
  AssertEquals('with only a hidden item left, still the inside as it was', 150, R.Bottom-R.Top);
  Run('menu delete help');
  Pump(200);
  AssertTrue('the bar is gone', GetMenu(F.Handle)=0);
  GetClientRect(F.Handle,R);
  AssertEquals('the window is shorter by it: the inside as it was', 150, R.Bottom-R.Top);
  AssertEquals('150', Res('menu getprop form0 height'));
  Run('menu item again form0 Again');
  Pump(200);
  GetClientRect(F.Handle,R);
  AssertEquals('a bar again: still the inside as it was', 150, R.Bottom-R.Top);
end;

// What a user does: a right-click on the control (Windows' WM_CONTEXTMENU), and on a control of a
// form that has the popup. A timer closes the menu.
procedure TEuoMenuItemTests.TestRightClickOpensThePopup;
var
  Look : TMenuLook;
  B    : TWinControl;
  F    : TCustomForm;
  Pt   : TPoint;
begin
  Run('menu window title EuoMenuItemTests right-click');
  Run('menu button b 10 10 80 25 B');
  Run('menu popup pm');
  Run('menu item one pm One');
  Run('menu setprop b popup pm');
  Run('menu show 300 300');
  Pump(200);
  B:=TWinControl(Ctrl('b'));
  F:=GetParentForm(B);
  if (F=nil) or not F.Showing then
  begin
    Ignore('MENU form could not be shown in this session');
    Exit;
  end;
  Pt:=B.ClientToScreen(Point(5,5));
  Look:=TMenuLook.Create(M,'',300);
  try
    PopupOf('pm').OnPopup:=Look.Popped;
    SendMessage(B.Handle,WM_CONTEXTMENU,WPARAM(B.Handle),MAKELPARAM(Pt.X,Pt.Y));
    AssertTrue('a right-click on the control opens its popup', Look.Opened);
    AssertTrue('the menu was open', Look.InMenu);
  finally
    PopupOf('pm').OnPopup:=nil;
    Look.Free;
  end;
  Run('menu setprop b popup');
  Run('menu setprop form0 popup pm');
  Look:=TMenuLook.Create(M,'',300);
  try
    PopupOf('pm').OnPopup:=Look.Popped;
    SendMessage(B.Handle,WM_CONTEXTMENU,WPARAM(B.Handle),MAKELPARAM(Pt.X,Pt.Y));
    AssertTrue('a right-click on a control opens its form''s popup', Look.Opened);
  finally
    PopupOf('pm').OnPopup:=nil;
    Look.Free;
  end;
end;

// A script's line runs inside an open menu (Windows' menu loop dispatches LCL's wake-up message):
// "menu delete" of the open popup takes it out of the registry at once and closes the menu, and the
// popup is freed once the menu has closed.
procedure TEuoMenuItemTests.TestDeleteWhileItIsOpen;
var
  Look : TMenuLook;
  W    : TFreeWatch;
  PM   : TPopupMenu;
begin
  Run('menu popup pm');
  Run('menu item one pm One');
  PM:=PopupOf('pm');
  W:=TFreeWatch.Create(nil);
  Look:=TMenuLook.Create(M,'menu delete pm',300);
  try
    PM.FreeNotification(W);
    PM.PopUp(400,300);   // returns when the menu has closed
    AssertTrue('the line ran inside the open menu', Look.Ran and Look.InMenu);
    AssertFalse('out of the registry at once', Has('pm') or Has('one'));
    AssertFalse('the delete closed the menu', Look.SafetyFired);
    Pump(300);
    AssertTrue('freed once the menu closed', W.Gone);
  finally
    Look.Free;
    W.Free;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
initialization
  RegisterTest(TEuoMenuGroupTests);
  RegisterTest(TEuoMenuTabsTests);
  RegisterTest(TEuoMenuProgressTests);
  RegisterTest(TEuoMenuStatusTests);
  RegisterTest(TEuoMenuItemTests);
end.
