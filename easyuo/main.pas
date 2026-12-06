unit main;

{
  Ported from the original Delphi 7 easyuo\main.pas + main.dfm (1314 lines).
  TMainForm hosts the multi-tab TSynEdit editor, macro recorder, find/replace,
  and live variable-inspector tree.

  The entire form is built via CODE here, not from an .lfm -- the original
  main.dfm embeds an Icon and an ImageList as Delphi-format binary property
  streams (TIcon/TBitmap), and Delphi's binary streaming format for those types
  does not reliably translate to LCL's own streaming format (a well-known DFM-
  to-LFM conversion snag; Lazarus's own IDE has a dedicated converter for
  exactly this reason, which isn't available in this non-interactive port).
  Rather than risk a subtly-broken hand-translated .lfm, every control here is
  constructed and wired in code -- this already matches the migration plan's
  explicit instruction for SynHilite specifically ("wire up TSynUniSyn in code
  ... rather than dropping it on the form at design time"), just extended
  consistently to the whole form. The toolbar/menu image list's actual icon
  bitmaps WERE initially skipped for exactly this reason (assumed "not
  reconstructable from the DFM's binary stream" -- a reasonable-sounding
  assumption that turned out to be wrong once actually checked), with
  ToolBar.ShowCaptions turned on as a stopgap so buttons weren't blank. Both
  the ImageList.Bitmap and Icon.Data streams turned out to use fully standard,
  well-documented formats underneath (a BMP color strip + a 1bpp AND-mask, and
  a plain .ico, respectively -- see mainicons.pas's header comment for the
  full extraction story), so the real icons are restored via that unit, and
  ShowCaptions is back to its original default (False -- the original DFM
  never sets it, so the icon-only look this restores IS the authentic one,
  not a new stylistic choice). The toolbar/menu icons themselves have since been
  redrawn in the MENU Designer's style, in the same slots (see mainicons.pas),
  and the toolbar shows captions under them again, as the Designer does.

  Two modernizations applied per the migration plan's explicit instructions:
  - Drag-and-drop uses TCustomForm.AllowDropFiles/OnDropFiles (confirmed present
    in lcl\forms.pp) instead of the original's manual WM_DROPFILES message
    handler + DragQueryFile/DragAcceptFiles calls.
  - ShellExecute/ShowMessage usages are otherwise unchanged (already the
    "standardized" form per the plan -- only insthandler.pas's raw MessageBox
    calls needed converting to MessageDlg, which was done there).

  ShortCut integer literals (e.g. 16474 for Ctrl+Z) are copied verbatim from
  the original DFM rather than re-derived from symbolic key names -- LCL's
  TShortCut uses the identical bit-encoding VCL does (low byte = virtual key
  code, bit14 ($4000) = Ctrl, bit15 ($8000) = Alt), so a direct literal copy
  preserves the exact same key combination without this port re-deriving (and
  risking mis-deriving) the encoding itself.

  Toolbar buttons dispatch via their own Tag+OnClick directly to
  MenuHandlerProc (the same mechanism the menu items use) rather than via
  TToolButton.MenuItem's auto-forwarding (which does exist in LCL) -- avoids
  any risk of a click double-dispatching if MenuItem-forwarding and an
  explicit OnClick were both wired to the same Tag. The one exception is the
  Reopen button: it has no command to dispatch, only Reopen1's list to drop
  down, so it keeps the original's MenuItem = Reopen1 and has no OnClick.
}

{$mode delphi}{$H+}

interface
uses Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, Types,
     LCLType, LMessages, Dialogs, Menus, ComCtrls, ExtCtrls, ToolWin, ImgList, StdCtrls,
     SynEdit, SynEditMiscClasses, SynEditSearch, SynEditTypes, SynCompletion,
     SynMacroRecorder, SynEditHighlighter, SynEditKeyCmds, ShellApi,
     Registry, vartree, access, ReforgedVersion, insthandler, mainicons, eufoldsyn,
     eucomplete, eufinddlg, EuoScriptStack, EuoCallStackFormat, EuoBlocks, euoutput,
     euoutline, euwatch, eulayout, euproblems;

type
  TMainForm = class(TForm)
  private
    // Port addition: the width share of the call stack (0), the Watches panel (1) and the Problems
    // panel (2) in BottomPanel, once the user has dragged the splitter right of it (see LayoutBottomPanel).
    FShares     : array[0..2] of Double;
    FShareSet   : array[0..2] of Boolean;
    procedure LayoutBottomPanel;
    function  LayoutWidth : Integer;
    function  LayoutHeight : Integer;
    procedure RestoreLayout;
    procedure SaveLayout;
    function  PartWidth(Part, Shown : Integer) : Integer;
    procedure BottomPanelResize(Sender: TObject);
    procedure PartSplitterMoved(Sender: TObject);
    procedure WMDropFiles(Sender: TObject; const FileNames: array of string);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure TabCtrlChange(Sender: TObject);
    procedure TabCtrlContextPopup(Sender: TObject; MousePos: TPoint; var Handled: Boolean);
    procedure MenuHandlerProc(Sender: TObject);
    procedure UpdateTimerTimer(Sender: TObject);
    procedure ToolButtonReopen(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    function  FindDialog : TEuoFindDialog;
    procedure CompletionBeforeExecute(ASender: TSynBaseCompletion; var ACurrentString: String;
                var APosition: Integer; var AnX, AnY: Integer;
                var AnResult: TOnBeforeExeucteFlags);
    procedure CompletionCodeCompletion(var Value: String; SourceValue: String;
                var SourceStart, SourceEnd: TPoint; KeyChar: TUTF8Char;
                Shift: TShiftState);
    procedure CallStackListBoxDblClick(Sender: TObject);
    procedure ShowOutputPanel(AVisible : Boolean);
    procedure ShowOutlinePanel(AVisible : Boolean);
    procedure ShowWatchesPanel(AVisible : Boolean);
    procedure ShowProblemsPanel(AVisible : Boolean);
    function  ProblemsShown : String;
    procedure CheckScript;
    procedure StatusBarMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure WatchesChanged(Ed : TSynEdit);
    procedure AddWatchAtCaret;
    procedure OutlineJump(Ed : TSynEdit; Line : Integer);
    procedure AddOutput(TabIdx : Integer; Lines : TStrings);
    procedure TryGumpHooks;
    procedure FormatScript;
    procedure BuildComponents;
    function  AddMenu(Parent : TMenuItem; ATag : Integer; ACaption : String;
                AShortCut : TShortCut = 0) : TMenuItem;
    function  AddSep(Parent : TMenuItem) : TMenuItem;
    function  AddTool(AHint, ACaption : String; ATag : Integer) : TToolButton;
    procedure AddToolSep;
  protected
    function  IsShortcut(var Message: TLMKey): Boolean; override;
  public
    MainMenu          : TMainMenu;
    File1,Edit1,Control1,ools1,Help1  : TMenuItem;
    Exit1,New1,Open1,Reopen1,Save1,SaveAs1,SaveAll1,Close1,CloseAll1 : TMenuItem;
    Cut1,Copy1,Paste1,Delete1,SelectAll1,Find1,Replace1,Undo1,Redo1 : TMenuItem;
    FindNext1,FindPrev1 : TMenuItem;
    FormatScript1,FoldAll1,UnfoldAll1,GoBack1 : TMenuItem;
    CheckScript1,CheckWhileTyping1,CheckScript2,ProblemsPanel1 : TMenuItem;  // port addition: the script checker
    Start1,Pause1,Stop1,StopAll1,StepOver1,StepInto1,StepOut1 : TMenuItem;
    ToggleBreakpoint1,RunToCursor1,BreakpointCondition1,ClearBreakpoints1 : TMenuItem;
    CallStackPanel1 : TMenuItem;
    OutputPanel1,ClearOutput1 : TMenuItem;
    OutlinePanel1 : TMenuItem;
    WatchesPanel1,AddWatch1,AddWatch2 : TMenuItem;  // port addition: the Watches panel
    NewClient1,SwapToNextClient1,VarDump1,UserVars1,DontMoveCursor1 : TMenuItem;
    SearchFolders1 : TMenuItem;  // port addition: the search folders, see eusearchpath.pas
    Help2,GoToWebsite1,Discord1,About1 : TMenuItem;
    Undo2,Redo2,Cut2,Copy2,Paste2,Delete2,SelectAll2,Close2,CloseAll2 : TMenuItem;
    FormatScript2,FoldAll2,UnfoldAll2 : TMenuItem;
    ToolBar           : TToolBar;
    ImageList         : TImageList;
    DisabledImageList : TImageList;
    StatusBar         : TStatusBar;
    SynHilite         : TSynEUOSyn;
    SynRec            : TSynMacroRecorder;
    Completion        : TSynCompletion;
    TabCtrl           : TTabControl;
    UpdateTimer       : TTimer;
    MidPanel          : TPanel;
    VarSplitter       : TSplitter;
    VarPanel          : TPanel;  // port addition: holds the filter box and the tree
    VarFilterEdit     : TEdit;   // port addition: see vartree.pas
    VarTreeView       : TTreeView;
    OutlinePanel      : TPanel;           // port addition: the outline, see euoutline.pas
    OutlineSplitter   : TSplitter;        // between the outline and the script
    Outline           : TEuoOutlineView;
    ClientPathDialog  : TOpenDialog;
    SynPopupMenu      : TPopupMenu;
    TabPopupMenu      : TPopupMenu;
    FindDlg           : TEuoFindDialog;  // created on first use, see FindDialog
    ScrPanel          : TPanel;
    BottomPanel       : TPanel;     // port addition: holds the call stack, the Watches, the Problems and the Output panel
    BottomSplitter    : TSplitter;  // between the outline/script/variables and BottomPanel
    CallStackListBox  : TListBox;
    OutputSplitter    : TSplitter;  // port addition: right of the call stack
    OutputMemo        : TMemo;      // port addition: the Output panel, see euoutput.pas
    WatchPanel        : TPanel;     // port addition: the Watches panel, see euwatch.pas
    WatchSplitter     : TSplitter;  // between the Watches panel and the Output panel
    Watches           : TEuoWatchView;
    ProblemsPanel     : TPanel;     // port addition: the script checker's Problems panel, see euproblems.pas
    ProblemsSplitter  : TSplitter;  // between the Problems panel and the Output panel
    Problems          : TEuoProblemsView;
    ToolButton14, ToolButton15, ToolButton16, ToolButton24 : TToolButton;
    ToolButton4, ToolButton7, ToolButton8, ToolButton9      : TToolButton;
    FormatButton      : TToolButton;
    constructor Create(AOwner : TComponent); override;
    procedure   FormCreate;
    procedure   FormDestroy(Sender: TObject);
    procedure   MenuHandler(Tag : Integer);
    procedure   ShowTab(Ind : Integer);
    // Port addition: adds Name to the current tab's watches and shows the Watches panel; False
    // when Name is not one variable name.
    function    AddWatchName(const Name : String) : Boolean;
  end;

var
  MainForm   : TMainForm;
  IH         : TInstHandler;
  Reg        : TRegistry;
  UpdateCnt  : Cardinal = 0;

procedure GotoLineAndCenter(Editor : TSynEdit; Line : Integer);

implementation
uses text, uoselector, EuoMenuSelect, EuoVarUsage, eusearchpath;

////////////////////////////////////////////////////////////////////////////////
// Port addition: a client running elevated can't be opened by a non-elevated
// EasyUO, which otherwise looks exactly like "unsupported client".
function NoClientMessage(Sel : TUOSel) : String;
begin
  if Sel.DeniedCnt>0 then
    Result:='A UO client was found, but EasyUO Reforged is not allowed to access it.'+#13#10#13#10+
            'The client is running with higher privileges (as administrator). '+
            'Restart EasyUO Reforged with "Run as administrator", or start the '+
            'client without administrator rights.'
  else
    Result:='No supported UO client found!';
end;

var
  DeniedWarned : Boolean = False;  // the access-denied notice is shown once per session
  GumpHookTried: String = '|';     // port addition: '|window:process|' of each client TryGumpHooks tried

////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////

constructor TMainForm.Create(AOwner : TComponent);
var
  TempIcon : TIcon;
begin
  inherited CreateNew(AOwner);

  Left := 200;
  Top := 122;
  Width := 910;  // was 661: the toolbar's captions need the width for one row (860 before Discord)
  Height := 394; // was 381: the same editor height under the taller toolbar
  Caption := 'EasyUO Reforged ' + REFORGED_VERSION;
  Position := poScreenCenter; // until the window was closed once: then RestoreLayout puts it back
  OnCloseQuery := FormCloseQuery;

  TempIcon := LoadAppIcon; // see mainicons.pas
  try
    Icon.Assign(TempIcon);
  finally
    TempIcon.Free;
  end;

  BuildComponents;

  AllowDropFiles := True;
  OnDropFiles := WMDropFiles;

  FormCreate;
end;

////////////////////////////////////////////////////////////////////////////////
function TMainForm.AddMenu(Parent : TMenuItem; ATag : Integer; ACaption : String;
  AShortCut : TShortCut) : TMenuItem;
begin
  Result := TMenuItem.Create(Self);
  Result.Caption := ACaption;
  Result.Tag := ATag;
  Result.ShortCut := AShortCut;
  Result.ImageIndex := TagToImageIndex(ATag);
  Result.OnClick := MenuHandlerProc;
  Parent.Add(Result);
end;

////////////////////////////////////////////////////////////////////////////////
function TMainForm.AddSep(Parent : TMenuItem) : TMenuItem;
begin
  Result := TMenuItem.Create(Self);
  Result.Caption := '-';
  Parent.Add(Result);
end;

////////////////////////////////////////////////////////////////////////////////
function TMainForm.AddTool(AHint, ACaption : String; ATag : Integer) : TToolButton;
begin
  Result := TToolButton.Create(Self);
  Result.Parent := ToolBar;
  Result.Hint := AHint;
  Result.Caption := ACaption;
  Result.ShowHint := True;
  Result.Tag := ATag;
  Result.ImageIndex := TagToImageIndex(ATag);
  Result.OnClick := MenuHandlerProc;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TMainForm.AddToolSep;
var
  Sep : TToolButton;
begin
  Sep := TToolButton.Create(Self);
  Sep.Parent := ToolBar;
  Sep.Style := tbsSeparator;
  Sep.Width := 8;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TMainForm.BuildComponents;
var
  MI        : TMenuItem;
  ReopenBtn : TToolButton;
begin
  ////////////////////////////////////////////////////////////////////////////
  MainMenu := TMainMenu.Create(Self);
  Menu := MainMenu;

  File1 := TMenuItem.Create(Self);
  File1.Caption := '&File';
  File1.Tag := 9;
  File1.OnClick := MenuHandlerProc;
  MainMenu.Items.Add(File1);
  New1     := AddMenu(File1, 1, '&New');
  Open1    := AddMenu(File1, 2, '&Open...');
  Reopen1  := TMenuItem.Create(Self);
  Reopen1.Caption := '&Reopen';
  Reopen1.Hint := 'Reopen';
  Reopen1.ImageIndex := TagToImageIndex(9);
  File1.Add(Reopen1);
  // The original DFM's placeholder child (xxx1): it makes Reopen1 a submenu
  // from the start. File1's OnClick (tag 9) and the toolbar button's
  // OnMouseDown replace it with the real list before it is shown.
  MI := TMenuItem.Create(Self);
  MI.Caption := '...';
  Reopen1.Add(MI);
  AddSep(File1);
  Save1    := AddMenu(File1, 3, '&Save');
  SaveAs1  := AddMenu(File1, 4, 'Save &As...');
  SaveAll1 := AddMenu(File1, 5, 'Sa&ve All', 16467);
  Close1   := AddMenu(File1, 6, '&Close');
  CloseAll1:= AddMenu(File1, 7, 'Close A&ll');
  AddSep(File1);
  Exit1    := AddMenu(File1, 8, '&Exit');

  Edit1 := TMenuItem.Create(Self);
  Edit1.Caption := '&Edit';
  MainMenu.Items.Add(Edit1);
  Undo1      := AddMenu(Edit1, 20, '&Undo', 16474);
  Redo1      := AddMenu(Edit1, 21, 'R&edo');
  AddSep(Edit1);
  Cut1       := AddMenu(Edit1, 22, 'Cu&t', 16472);
  Copy1      := AddMenu(Edit1, 23, '&Copy', 16451);
  Paste1     := AddMenu(Edit1, 24, '&Paste', 16470);
  Delete1    := AddMenu(Edit1, 25, '&Delete');
  SelectAll1 := AddMenu(Edit1, 26, 'Select &All', 16449);
  AddSep(Edit1);
  Find1      := AddMenu(Edit1, 27, '&Find...', 16454);
  // New additions (not present in the original app): Find Next/Previous and
  // Replace's Ctrl+H, for the Find/Replace window (eufinddlg.pas). Tags 223/
  // 224 continue the Format Script/folding run below; built with ShortCut()
  // for the reason given there. SynEdit binds none of these keys itself
  // (checked in syneditkeycmds.pp).
  FindNext1  := AddMenu(Edit1, 223, 'Find &Next', ShortCut(VK_F3, []));
  FindPrev1  := AddMenu(Edit1, 224, 'Find Pre&vious', ShortCut(VK_F3, [ssShift]));
  Replace1   := AddMenu(Edit1, 28, '&Replace...', ShortCut(VK_H, [ssCtrl]));
  AddSep(Edit1);
  // New additions (not present in the original app): Format Script and code
  // folding (see EuoBlocks.pas / eufoldsyn.pas). Tags continue the "new
  // features far outside every original range" convention (200-203, 210).
  // Alt+Shift+1 / Alt+Shift+0 are SynEdit's own default keys for "fold all
  // folds from level 1" / "unfold all" (syneditkeycmds.pp), so the menu shows
  // keys that also work in the editor directly; Ctrl+Shift+F is unbound there.
  // Built with ShortCut() rather than copied as literals like the original's
  // above: there is no DFM value to copy for these, and a hand-computed
  // literal is exactly how Fold All once ended up bound to
  // "Shift+Alt+Mouse_left".
  FormatScript1 := AddMenu(Edit1, 220, 'F&ormat Script', ShortCut(VK_F, [ssCtrl,ssShift]));
  FoldAll1      := AddMenu(Edit1, 221, 'Fo&ld All', ShortCut(VK_1, [ssAlt,ssShift]));
  UnfoldAll1    := AddMenu(Edit1, 222, 'U&nfold All', ShortCut(VK_0, [ssAlt,ssShift]));
  // Port addition: the script checker in the editor (euproblems.pas). Check Script checks the tab now
  // and opens the Problems panel; Ctrl+F9 is Delphi's Compile key (F9 is Start), and SynEdit binds no
  // F-key (syneditkeycmds.pp). Check While Typing is on unless the user switched it off (FormCreate).
  AddSep(Edit1);
  CheckScript1      := AddMenu(Edit1, 226, 'Chec&k Script', ShortCut(VK_F9, [ssCtrl]));
  CheckWhileTyping1 := AddMenu(Edit1, 227, 'Check &While Typing');
  // New addition: back from a Ctrl+click jump to a sub or label (see
  // insthandler.pas's SynMouseUp). SynEdit binds Alt+Shift+Left (column
  // select) but not Alt+Left (checked in syneditkeycmds.pp).
  AddSep(Edit1);
  GoBack1       := AddMenu(Edit1, 225, 'Go &Back', ShortCut(VK_LEFT, [ssAlt]));

  Control1 := TMenuItem.Create(Self);
  Control1.Caption := '&Control';
  MainMenu.Items.Add(Control1);
  Start1    := AddMenu(Control1, 60, '&Start', 120);
  Pause1    := AddMenu(Control1, 61, '&Pause');
  Stop1     := AddMenu(Control1, 62, 'S&top');
  StopAll1  := AddMenu(Control1, 63, 'Stop &All');
  AddSep(Control1);
  StepOver1 := AddMenu(Control1, 64, 'Step &Over', 119);
  StepInto1 := AddMenu(Control1, 65, 'Step &Into', 118);
  StepOut1  := AddMenu(Control1, 66, 'Step O&ut', 117);
  AddSep(Control1);
  // New additions (not present in the original app): F4/F5 match classic
  // Delphi IDE debugging conventions (Toggle Breakpoint/Run to Cursor),
  // consistent with F6/F7/F8/F9 already following that same convention for
  // Step Out/Into/Over/Start above -- not an arbitrary new choice.
  ToggleBreakpoint1     := AddMenu(Control1, 200, 'Toggle &Breakpoint', 116);
  RunToCursor1          := AddMenu(Control1, 201, 'R&un to Cursor', 115);
  BreakpointCondition1  := AddMenu(Control1, 202, 'Breakpoint &Condition...');
  ClearBreakpoints1     := AddMenu(Control1, 203, 'C&lear All Breakpoints');
  AddSep(Control1);
  // Port addition: the outline panel left of the script (euoutline.pas).
  OutlinePanel1 := AddMenu(Control1, 213, 'Show Outli&ne');
  // New addition (not present in the original app): a live call-stack panel.
  // Tag continues the same "new debug features get tags far outside every
  // original range" convention as the breakpoint block above (200-203).
  CallStackPanel1 := AddMenu(Control1, 210, 'Show Call &Stack');
  // Port addition: the Watches panel (euwatch.pas), between the call stack and the Output
  // panel. Ctrl+F5 is Delphi's Add Watch key; SynEdit binds no F5 key (syneditkeycmds.pp).
  WatchesPanel1 := AddMenu(Control1, 214, 'Show &Watches');
  AddWatch1     := AddMenu(Control1, 215, 'A&dd Watch', ShortCut(VK_F5, [ssCtrl]));
  // Port addition: the script checker's Problems panel (euproblems.pas), between the Watches and the
  // Output panel.
  ProblemsPanel1 := AddMenu(Control1, 216, 'Show P&roblems');
  // Port addition (the LOG command): the Output panel, where the lines scripts log appear.
  OutputPanel1 := AddMenu(Control1, 211, 'Show &Output');
  ClearOutput1 := AddMenu(Control1, 212, 'Clear Out&put');

  ools1 := TMenuItem.Create(Self);
  ools1.Caption := '&Tools';
  MainMenu.Items.Add(ools1);
  NewClient1        := AddMenu(ools1, 81, '&New Client', 49230);
  SwapToNextClient1 := AddMenu(ools1, 82, '&Swap To Next Client', 49235);
  VarDump1          := AddMenu(ools1, 83, '&VarDump');
  UserVars1         := AddMenu(ools1, 85, '&Manage VarList');
  // Port addition: the folders CALL and SQL OPEN search after #CurPath (eusearchpath.pas).
  SearchFolders1    := AddMenu(ools1, 231, 'Search &Folders...');
  AddSep(ools1);
  DontMoveCursor1   := AddMenu(ools1, 84, '&Don''t Move Cursor');
  DontMoveCursor1.Checked := True;

  Help1 := TMenuItem.Create(Self);
  Help1.Caption := '&Help';
  MainMenu.Items.Add(Help1);
  Help2        := AddMenu(Help1, 100, '&Help...', 112);
  GoToWebsite1 := AddMenu(Help1, 101, '&Website...');
  Discord1     := AddMenu(Help1, 230, '&Discord...'); // port addition: the project's Discord channel
  AddSep(Help1);
  About1       := AddMenu(Help1, 102, '&About...');

  ////////////////////////////////////////////////////////////////////////////
  ImageList := TImageList.Create(Self);
  LoadToolbarIcons(ImageList); // see mainicons.pas
  DisabledImageList := TImageList.Create(Self);
  LoadDisabledToolbarIcons(DisabledImageList);

  ////////////////////////////////////////////////////////////////////////////
  ToolBar := TToolBar.Create(Self);
  ToolBar.Parent := Self;
  ToolBar.Align := alTop;
  ToolBar.AutoSize := True;
  ToolBar.ButtonHeight := 38; // the icon above the caption, as the MENU Designer
  ToolBar.Flat := True;
  ToolBar.ShowCaptions := True; // the original DFM never set it (icons only)
  ToolBar.Images := ImageList;
  ToolBar.DisabledImages := DisabledImageList;

  AddTool('New', 'New', 1);
  AddTool('Open', 'Open', 2);
  // As in the original DFM (ToolButton3): MenuItem = Reopen1, no OnClick.
  // OnMouseDown rebuilds Reopen1's list, then the toolbar drops it down as a
  // popup (TToolBar.CheckMenuDropdown). Assigning MenuItem copies the item's
  // Caption, so the button's own caption is set again after it.
  ReopenBtn := AddTool('Reopen', 'Reopen', 9);
  ReopenBtn.OnClick := nil;
  ReopenBtn.OnMouseDown := ToolButtonReopen;
  ReopenBtn.MenuItem := Reopen1;
  ReopenBtn.Caption := 'Reopen';
  AddToolSep;
  ToolButton4 := AddTool('Save', 'Save', 3);
  AddTool('Close', 'Close', 6);
  AddToolSep;
  ToolButton7 := AddTool('Cut', 'Cut', 22);
  ToolButton8 := AddTool('Copy', 'Copy', 23);
  ToolButton9 := AddTool('Paste', 'Paste', 24);
  AddToolSep;
  // The original had a Find and a Replace button (tags 27/28). Both now open
  // the same Find/Replace window (eufinddlg.pas), differing only in which box
  // gets the focus, so one button does it; Edit > Replace (Ctrl+H) remains.
  AddTool('Find and Replace', 'Find/Replace', 27);
  FormatButton := AddTool('Format Script', 'Format', 220); // new addition
  AddToolSep;
  ToolButton14 := AddTool('Start', 'Start', 60);
  ToolButton15 := AddTool('Pause', 'Pause', 61);
  ToolButton16 := AddTool('Stop', 'Stop', 62);
  AddTool('Stop All', 'Stop All', 63);
  AddToolSep;
  AddTool('New Client', 'New Client', 81);
  ToolButton24 := AddTool('Swap To Next Client', 'Swap Client', 82);
  AddToolSep;
  AddTool('Help', 'Help', 100);
  AddTool('Go To Website', 'Website', 101);
  AddTool('Discord Channel', 'Discord', 230); // port addition

  ////////////////////////////////////////////////////////////////////////////
  StatusBar := TStatusBar.Create(Self);
  StatusBar.Parent := Self;
  StatusBar.Align := alBottom;
  // LCL's TStatusBar starts as a single simple panel (SimplePanel defaults to True; VCL's to
  // False), which showed none of the panels below: the bar stayed blank.
  StatusBar.SimplePanel := False;
  with StatusBar.Panels do
  begin
    Add.Width := 70; Items[0].Alignment := taCenter;
    Add.Width := 70; Items[1].Alignment := taCenter;
    Add.Width := 40; Items[2].Alignment := taCenter;
    Add.Width := 70; Items[3].Alignment := taCenter;
    Add.Width := 40; Items[4].Alignment := taCenter;
    Add.Width := 110;   // port addition: the MENU logic of the tab's run (UpdateTimerTimer)
    Add.Width := 150;   // port addition: the script checker's count; a click opens the Problems panel
  end;
  StatusBar.OnMouseUp := StatusBarMouseUp;

  ////////////////////////////////////////////////////////////////////////////
  TabPopupMenu := TPopupMenu.Create(Self);
  TabPopupMenu.Images := ImageList;
  Close2    := TMenuItem.Create(Self);
  Close2.Caption := '&Close';
  Close2.Tag := 6;
  Close2.OnClick := MenuHandlerProc;
  TabPopupMenu.Items.Add(Close2);
  CloseAll2 := TMenuItem.Create(Self);
  CloseAll2.Caption := 'Close &All';
  CloseAll2.Tag := 7;
  CloseAll2.OnClick := MenuHandlerProc;
  TabPopupMenu.Items.Add(CloseAll2);

  TabCtrl := TTabControl.Create(Self);
  TabCtrl.Parent := Self;
  TabCtrl.Align := alClient;
  TabCtrl.HotTrack := True;
  TabCtrl.PopupMenu := TabPopupMenu;
  TabCtrl.OnChange := TabCtrlChange;
  TabCtrl.OnContextPopup := TabCtrlContextPopup;

  MidPanel := TPanel.Create(Self);
  MidPanel.Parent := TabCtrl;
  MidPanel.Align := alClient;
  MidPanel.BevelOuter := bvNone;

  // Port change: the tree sits in VarPanel under a filter box (vartree.pas,
  // VarTreeFilter); the panel takes the tree's old place, width and splitter.
  VarPanel := TPanel.Create(Self);
  VarPanel.Parent := MidPanel;
  VarPanel.Align := alRight;
  VarPanel.Width := 217;
  VarPanel.BevelOuter := bvNone;

  VarFilterEdit := TEdit.Create(Self);
  VarFilterEdit.Parent := VarPanel;
  VarFilterEdit.Align := alTop;
  VarFilterEdit.TextHint := 'Filter variables';

  VarTreeView := TTreeView.Create(Self);
  VarTreeView.Parent := VarPanel;
  VarTreeView.Align := alClient;
  VarTreeView.HideSelection := False;
  VarTreeView.Indent := 19;

  VarSplitter := TSplitter.Create(Self);
  VarSplitter.Parent := MidPanel;
  VarSplitter.Align := alRight;

  // Port addition: the outline, an index of the script's subs, labels and MENU windows
  // (euoutline.pas, EuoOutline.pas), left of the script. Shown unless the user hid it
  // (FormCreate); ShowOutlinePanel puts the splitter next to it.
  OutlinePanel := TPanel.Create(Self);
  OutlinePanel.Parent := MidPanel;
  OutlinePanel.Align := alLeft;
  OutlinePanel.Width := 180;
  OutlinePanel.BevelOuter := bvNone;

  OutlineSplitter := TSplitter.Create(Self);
  OutlineSplitter.Parent := MidPanel;
  OutlineSplitter.Align := alLeft;

  Outline := TEuoOutlineView.Create(Self, OutlinePanel);
  Outline.OnJump := OutlineJump;

  ScrPanel := TPanel.Create(Self);
  ScrPanel.Parent := MidPanel;
  ScrPanel.Align := alClient;
  ScrPanel.BevelOuter := bvNone;

  ////////////////////////////////////////////////////////////////////////////
  // New addition (not present in the original app): a live call-stack panel.
  // It sits in BottomPanel, which is parented to MidPanel, so it is shared by
  // every tab the same way ScrPanel is (see insthandler.pas's CreateSyn: every
  // tab's editor gets Parent:=MainForm.ScrPanel with Align:=alClient) and
  // needs no per-tab bookkeeping. Port change (2026-11-21, the owner's layout):
  // it was in ScrPanel, between the outline and the variable panel; in MidPanel
  // it runs the whole width of the window, and the outline, the script and the
  // variable panel end above it -- LCL aligns alBottom controls before alLeft
  // and alRight ones (TWinControl.AlignControls). Hidden by default
  // (Visible:=False here, restored from the registry in FormCreate) so this
  // doesn't change any existing user's screen layout unless they opt in via
  // Control > Show Call Stack.
  //
  // BottomPanel is a port addition: it holds the call stack on the left and
  // the Output panel on the right, with OutputSplitter between them. Either
  // of the two fills it when the other is hidden. LayoutBottomPanel arranges it.
  // The Watches panel (port addition, euwatch.pas) sits between them, with WatchSplitter
  // right of it, and the Problems panel (port addition, euproblems.pas) after it, with
  // ProblemsSplitter right of it; the last of the four that is shown fills the panel.

  BottomPanel := TPanel.Create(Self);
  BottomPanel.Parent := MidPanel;
  BottomPanel.Align := alBottom;
  BottomPanel.Height := 100;
  BottomPanel.BevelOuter := bvNone;
  BottomPanel.Visible := False;
  BottomPanel.OnResize := BottomPanelResize;

  BottomSplitter := TSplitter.Create(Self);
  BottomSplitter.Parent := MidPanel;
  BottomSplitter.Align := alBottom;
  BottomSplitter.Visible := False;

  CallStackListBox := TListBox.Create(Self);
  CallStackListBox.Parent := BottomPanel;
  CallStackListBox.Align := alLeft;
  CallStackListBox.Visible := False;
  CallStackListBox.OnDblClick := CallStackListBoxDblClick;

  OutputSplitter := TSplitter.Create(Self);
  OutputSplitter.Parent := BottomPanel;
  OutputSplitter.Align := alLeft;
  OutputSplitter.Visible := False;
  OutputSplitter.OnMoved := PartSplitterMoved;

  WatchPanel := TPanel.Create(Self);
  WatchPanel.Parent := BottomPanel;
  WatchPanel.Align := alLeft;
  WatchPanel.BevelOuter := bvNone;
  WatchPanel.Visible := False;
  Watches := TEuoWatchView.Create(Self, WatchPanel);
  Watches.OnWatchesChanged := WatchesChanged;

  WatchSplitter := TSplitter.Create(Self);
  WatchSplitter.Parent := BottomPanel;
  WatchSplitter.Align := alLeft;
  WatchSplitter.Visible := False;
  WatchSplitter.OnMoved := PartSplitterMoved;

  // Port addition: the script checker's Problems panel. The view also draws the underline and the
  // gutter icon in every editor (insthandler.pas's CreateSyn gives each one EditorShowHint), so it is
  // made even while the panel is hidden.
  ProblemsPanel := TPanel.Create(Self);
  ProblemsPanel.Parent := BottomPanel;
  ProblemsPanel.Align := alLeft;
  ProblemsPanel.BevelOuter := bvNone;
  ProblemsPanel.Visible := False;
  Problems := TEuoProblemsView.Create(Self, ProblemsPanel);
  Problems.MarkImages := ImageList;
  Problems.MarkImageIndex := ProblemIconIndex;
  Problems.OnJump := OutlineJump;

  ProblemsSplitter := TSplitter.Create(Self);
  ProblemsSplitter.Parent := BottomPanel;
  ProblemsSplitter.Align := alLeft;
  ProblemsSplitter.Visible := False;
  ProblemsSplitter.OnMoved := PartSplitterMoved;

  ////////////////////////////////////////////////////////////////////////////
  // Port addition (the LOG command, docs folder, agent-support.md, phase 3): the Output panel,
  // where the lines scripts log appear. One panel for every tab, to the right of the
  // call stack in BottomPanel. Hidden until a script logs something or the user asks
  // for it with Control > Show Output.
  OutputMemo := TMemo.Create(Self);
  OutputMemo.Parent := BottomPanel;
  OutputMemo.Align := alClient;
  OutputMemo.ReadOnly := True;
  OutputMemo.WordWrap := False;
  OutputMemo.ScrollBars := ssAutoBoth;
  OutputMemo.Visible := False;

  ////////////////////////////////////////////////////////////////////////////
  SynPopupMenu := TPopupMenu.Create(Self);
  SynPopupMenu.Images := ImageList;
  Undo2 := TMenuItem.Create(Self); Undo2.Caption:='&Undo'; Undo2.Tag:=20; Undo2.ShortCut:=16474; Undo2.OnClick:=MenuHandlerProc; SynPopupMenu.Items.Add(Undo2);
  Redo2 := TMenuItem.Create(Self); Redo2.Caption:='R&edo'; Redo2.Tag:=21; Redo2.OnClick:=MenuHandlerProc; SynPopupMenu.Items.Add(Redo2);
  MI := TMenuItem.Create(Self); MI.Caption:='-'; SynPopupMenu.Items.Add(MI);
  Cut2 := TMenuItem.Create(Self); Cut2.Caption:='Cu&t'; Cut2.Tag:=22; Cut2.ShortCut:=16472; Cut2.OnClick:=MenuHandlerProc; SynPopupMenu.Items.Add(Cut2);
  Copy2 := TMenuItem.Create(Self); Copy2.Caption:='&Copy'; Copy2.Tag:=23; Copy2.ShortCut:=16451; Copy2.OnClick:=MenuHandlerProc; SynPopupMenu.Items.Add(Copy2);
  Paste2 := TMenuItem.Create(Self); Paste2.Caption:='&Paste'; Paste2.Tag:=24; Paste2.ShortCut:=16470; Paste2.OnClick:=MenuHandlerProc; SynPopupMenu.Items.Add(Paste2);
  Delete2 := TMenuItem.Create(Self); Delete2.Caption:='&Delete'; Delete2.Tag:=25; Delete2.OnClick:=MenuHandlerProc; SynPopupMenu.Items.Add(Delete2);
  SelectAll2 := TMenuItem.Create(Self); SelectAll2.Caption:='Select &All'; SelectAll2.Tag:=26; SelectAll2.ShortCut:=16449; SelectAll2.OnClick:=MenuHandlerProc; SynPopupMenu.Items.Add(SelectAll2);
  // New additions -- see the Edit menu's FormatScript1/FoldAll1/UnfoldAll1 above
  MI := TMenuItem.Create(Self); MI.Caption:='-'; SynPopupMenu.Items.Add(MI);
  FormatScript2 := AddMenu(SynPopupMenu.Items, 220, 'F&ormat Script', FormatScript1.ShortCut);
  CheckScript2  := AddMenu(SynPopupMenu.Items, 226, 'Chec&k Script', CheckScript1.ShortCut); // port addition
  FoldAll2      := AddMenu(SynPopupMenu.Items, 221, 'Fo&ld All', FoldAll1.ShortCut);
  UnfoldAll2    := AddMenu(SynPopupMenu.Items, 222, 'U&nfold All', UnfoldAll1.ShortCut);
  // Port addition: Add Watch for the variable under the caret (see the Control menu's).
  MI := TMenuItem.Create(Self); MI.Caption:='-'; SynPopupMenu.Items.Add(MI);
  AddWatch2     := AddMenu(SynPopupMenu.Items, 215, 'A&dd Watch', AddWatch1.ShortCut);

  ////////////////////////////////////////////////////////////////////////////
  // TSynEUOSyn (eufoldsyn.pas) wraps the TSynUniSyn coloring that used to be
  // created here and adds code folding on top -- it builds that TSynUniSyn
  // with BuildEUOHighlighter itself, see FormCreate's comment below.
  SynHilite := TSynEUOSyn.Create(Self);
  SynRec := TSynMacroRecorder.Create(Self);
  SynRec.RecordShortCut := 24658;
  SynRec.PlaybackShortCut := 24656;
  // No standalone TSynEditSearch here: this SynEdit version's SearchReplace is
  // self-contained (see insthandler.pas's CreateSyn comment).

  // New addition (not present in the original Delphi 7 app at all): script
  // keyword/#variable/user-variable autocomplete. TSynCompletion is a single
  // shared instance, same pattern as SynHilite/SynRec above -- each tab's
  // SynEdit is registered with it via AddEditor (see insthandler.pas's
  // CreateSyn), and it tracks which one currently has focus on its own
  // (TLazSynMultiEditPlugin, confirmed by reading syneditplugins.pas -- no
  // manual "switch active editor on tab change" wiring needed here). Default
  // trigger is Ctrl+Space, the component's own default, left unchanged since
  // this feature has no original behavior to match.
  Completion := TSynCompletion.Create(Self);
  Completion.OnBeforeExecute := CompletionBeforeExecute;
  Completion.OnCodeCompletion := CompletionCodeCompletion;

  UpdateTimer := TTimer.Create(Self);
  UpdateTimer.Enabled := False;
  UpdateTimer.Interval := 100;
  UpdateTimer.OnTimer := UpdateTimerTimer;

  ClientPathDialog := TOpenDialog.Create(Self);
  ClientPathDialog.DefaultExt := 'exe';
  ClientPathDialog.FileName := 'client.exe';
  ClientPathDialog.Filter := 'Client Executable (*.exe)|*.exe|All Files|*.*';
  ClientPathDialog.Options := [ofFileMustExist,ofEnableSizing];
  ClientPathDialog.Title := 'Please select client.exe in your UO folder';

  // The original's TFindDialog/TReplaceDialog pair is now one Find/Replace
  // window of this port's own (eufinddlg.pas), created on first use: it
  // loads its history from Reg, which FormCreate only opens after this.
end;

////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////

procedure TMainForm.FormCreate;
begin
  Reg:=TRegistry.Create;
  Reg.OpenKey('\Software\EasyUO',True);

  // Port addition: the window's size, place and maximized state and the panels' sizes, as they
  // were left (SaveLayout). First, as the panels' limits below depend on the window's size.
  RestoreLayout;

  // New addition (not present in the original app): restore the call-stack
  // panel's shown/hidden state. TRegistry.ReadBool raises on a missing value
  // (confirmed directly against fcl-registry's source -- it does not
  // silently default), hence the ValueExists guard, matching vartree.pas's
  // own defensive pattern for the same reason.
  CallStackPanel1.Checked := Reg.ValueExists('CallStackVisible') and Reg.ReadBool('CallStackVisible');
  // Port addition: the Watches panel's state, shown unless the user hid it (as the outline).
  WatchesPanel1.Checked := not Reg.ValueExists('WatchesVisible') or Reg.ReadBool('WatchesVisible');
  // Port addition: the Problems panel's state, hidden until the user shows it (or Check Script does).
  ProblemsPanel1.Checked := Reg.ValueExists('ProblemsVisible') and Reg.ReadBool('ProblemsVisible');
  // Port addition: Check While Typing, on unless the user switched it off.
  CheckWhileTyping1.Checked := not Reg.ValueExists('CheckWhileTyping') or Reg.ReadBool('CheckWhileTyping');
  Problems.CheckWhileTyping := CheckWhileTyping1.Checked;
  // Port addition: the Output panel's state, the same way. It lays out the four panels.
  ShowOutputPanel(Reg.ValueExists('OutputVisible') and Reg.ReadBool('OutputVisible'));
  // Port addition: the outline, shown unless the user hid it, with its width and order.
  if Reg.ValueExists('OutlineWidth') and (Reg.GetDataType('OutlineWidth')=rdInteger) then
    OutlinePanel.Width := Reg.ReadInteger('OutlineWidth');
  Outline.Sorted := Reg.ValueExists('OutlineSorted') and Reg.ReadBool('OutlineSorted');

  // EUOSyn.hlr (copied verbatim from the original) can't be loaded directly:
  // it uses the original Delphi-era UniHighlighter's file schema (Keywords/
  // word/Set/Rule/Scheme/CopyRight tags, colors packed into one Attributes=
  // "R,G;Style" string), while this Lazarus-bundled SynUniHighlighter
  // recognizes a different, more minimal tag vocabulary (KW/W instead of
  // Keywords/word, colors as separate Fore/Back/Style child tags, no Set/
  // Rule/Scheme/CopyRight at all) -- loading the original file raises
  // immediately. Rather than convert the file to the new (thinly-documented)
  // schema, eusyntax.pas drives the same TSynRange/TSynSymbolGroup object
  // model the file loader itself uses internally, built directly in code
  // from EUOSyn.hlr's actual keyword/color/range data -- see that unit's own
  // header for the full story, including the two narrow, deliberate,
  // cosmetic-only gaps versus the original. That BuildEUOHighlighter call now
  // happens inside TSynEUOSyn's constructor (BuildComponents above), on the
  // TSynUniSyn it wraps for code folding.

  LoadEditorSearchPath;   // port addition: the search folders, which every tab gets (eusearchpath.pas)
  Problems.SearchPath := EditorSearchPath;   // port addition: the checker looks for CALL files there too
  IH:=TInstHandler.Create;                                // Create instance handler
  VarTreeFormCreate;                                       // Initialize VarTree
  VarTreeLoad('');                                          //
  UpdateTimer.Enabled:=True;                                // Enable Updatetimer
  ShowOutlinePanel(not Reg.ValueExists('OutlineVisible') or Reg.ReadBool('OutlineVisible'));
  UpdateTimerTimer(nil);
  OnDestroy := FormDestroy;

  if ParamStr(1)<>'' then                                  // Check CmdLine
    if IH.Reopen(ParamStr(1)) then                          //
  begin                                                     //
    MainForm.WindowState:=wsMinimized;                      //
    MenuHandler(60);                                        //
  end;                                                      //

  Caption:='EasyUO Reforged '+REFORGED_VERSION;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TMainForm.WMDropFiles(Sender: TObject; const FileNames: array of string);
begin
  if Length(FileNames)>0 then
    IH.Reopen(FileNames[0]);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TMainForm.FormDestroy(Sender: TObject);
begin
  if Assigned(FindDlg) then FindDlg.SaveSettings(Reg);       // new: Find history
  SaveLayout;                                               // port addition: window and panels
  VarTreeFormClose;                                        // Finalize VarTree
  IH.Free;                                                  // Free instance handler
  Reg.Free;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TMainForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  CanClose:=IH.CloseAll;
end;

////////////////////////////////////////////////////////////////////////////////
// Port fix: the menu shortcuts belong to this window. The Find/Replace window
// (eufinddlg.pas, LCL's Find/Replace dialogs before it) is a non-modal form of
// its own, and TApplication.IsShortcut still offers its keys to the main
// form's menu, so Ctrl+V in the Find box ran Edit > Paste into the script
// instead of pasting into the box (same for Ctrl+C/X/Z/A). The original's
// native Windows find dialog never passed its keys to the menu; the window
// handles its own F3/Ctrl+F/Ctrl+H. The completion popup also takes focus,
// but it belongs to the editor, so the menu shortcuts keep working while it
// is open.
function TMainForm.IsShortcut(var Message: TLMKey): Boolean;
var
  F : TCustomForm;
begin
  F:=Screen.ActiveCustomForm;
  if Assigned(F) and (F<>Self) and (F<>Completion.TheForm) then
    Result:=False
  else
    Result:=inherited IsShortcut(Message);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TMainForm.TabCtrlChange(Sender: TObject);
begin
  IH.SwitchTo(TabCtrl.TabIndex);
  // New addition (not present in the original app): refresh the call-stack
  // panel (and everything else UpdateTimerTimer already updates) right away
  // rather than waiting up to 100ms -- CExec/CSyn just changed identity to
  // the newly-switched-to tab's own. Mirrors FormCreate's own immediate
  // UpdateTimerTimer(nil) call right after setup, for the same reason.
  UpdateTimerTimer(nil);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TMainForm.TabCtrlContextPopup(Sender: TObject; MousePos: TPoint; var Handled: Boolean);
begin
  if MousePos.Y>20 then Handled:=True;
end;

////////////////////////////////////////////////////////////////////////////////
// New addition: the Find/Replace window (eufinddlg.pas), replacing the
// original's FindDiag/ReplaceDiag and their OnFind/OnReplace handlers.
// Created on first use, once Reg is open, so it can load its history.
function TMainForm.FindDialog : TEuoFindDialog;
begin
  if not Assigned(FindDlg) then
  begin
    FindDlg:=TEuoFindDialog.Create(Self);
    FindDlg.LoadSettings(Reg);
  end;
  Result:=FindDlg;
end;

////////////////////////////////////////////////////////////////////////////////
// New addition: what a tab click does (TabCtrlChange), for code -- Find Next
// moving on to a match in another script.
procedure TMainForm.ShowTab(Ind : Integer);
begin
  IH.SwitchTo(Ind);
  UpdateTimerTimer(nil);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TMainForm.CompletionBeforeExecute(ASender: TSynBaseCompletion; var ACurrentString: String;
  var APosition: Integer; var AnX, AnY: Integer; var AnResult: TOnBeforeExeucteFlags);
begin
  // See eucomplete.pas's header comment for what goes into this list and why
  // it's rebuilt fresh on every trigger rather than cached. CurrentEditor is
  // only exposed on TheForm, not on TSynCompletion itself (confirmed by
  // reading syncompletion.pas's class declarations, not assumed).
  //
  // Must be OnBeforeExecute, NOT OnExecute: TSynBaseCompletion.Execute sets
  // CurrentString (which runs the prefix search that picks the highlighted
  // item) AFTER OnBeforeExecute but BEFORE OnExecute, and refilling the list
  // later doesn't re-run that search. Built in OnExecute, the search ran
  // against an empty list (first trigger) or the previous trigger's stale
  // one, so the typed prefix was never the preselected item (confirmed by
  // reading syncompletion.pas's Execute). CurrentEditor is already set here
  // -- ProcessSynCommand assigns Editor before calling Execute. APosition is
  // deliberately left at its default -1, so the component computes the
  // position from ACurrentString itself.
  BuildCompletionList(ASender.ItemList, TSynEdit(Completion.TheForm.CurrentEditor));
end;

////////////////////////////////////////////////////////////////////////////////
procedure TMainForm.CompletionCodeCompletion(var Value: String; SourceValue: String;
  var SourceStart, SourceEnd: TPoint; KeyChar: TUTF8Char; Shift: TShiftState);
begin
  // Widens SourceStart left by one when accepting a #/%/*!-prefixed value
  // right after its own sigil -- otherwise the sigil ends up duplicated on
  // insertion. See eucomplete.pas's header comment for the full reasoning.
  AdjustCompletionSpan(TSynEdit(Completion.TheForm.CurrentEditor), Value, SourceStart);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TMainForm.ToolButtonReopen(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  IH.BuildReopenMenu(Reopen1);
end;

////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////

procedure TMainForm.MenuHandlerProc(Sender: TObject);
begin
  MenuHandler(TComponent(Sender).Tag);                     // Forward proc
end;

////////////////////////////////////////////////////////////////////////////////
procedure TMainForm.MenuHandler(Tag : Integer);
var
  Cnt  : Integer;
  sBuf : String;
  Box  : TCustomEdit;
begin
  // Port fix: in the filter boxes (the outline's and the variable inspector's), the Edit
  // commands and their Ctrl+Z/X/C/V/A act on the box. LCL offers a key to the form's menu
  // shortcuts before the box sees it (TWinControl.DoKeyDownBeforeInterface), so Ctrl+V in
  // the variable filter pasted into the script instead.
  Box := nil;
  if (ActiveControl = Outline.FilterEdit) or (ActiveControl = VarFilterEdit) then
    Box := TCustomEdit(ActiveControl);
  if (Tag >= 20) and (Tag <= 26) and (Box <> nil) then
  begin
    case Tag of
      20 : Box.Undo;
      22 : Box.CutToClipboard;
      23 : Box.CopyToClipboard;
      24 : Box.PasteFromClipboard;
      25 : Box.ClearSelection;
      26 : Box.SelectAll;
    end;
    Exit;
  end;

  case Tag of
    01 : IH.New;
    02 : IH.Open;
    03 : IH.Save;
    04 : IH.SaveAs;
    05 : IH.SaveAll;
    06 : IH.Close;
    07 : IH.CloseAll;
    08 : Close;
    09 : IH.BuildReopenMenu(Reopen1);
    20 : CSyn.Undo;
    21 : CSyn.Redo;
    22 : CSyn.CutToClipboard;
    23 : CSyn.CopyToClipboard;
    24 : CSyn.PasteFromClipboard;
    25 : CSyn.ClearSelection;
    26 : CSyn.SelectAll;
    27 : FindDialog.ShowFind;
    28 : FindDialog.ShowReplace;
    60 : begin
           if CExec.Parser.UOSel.Cnt<1 then
           begin
             ShowMessage(NoClientMessage(CExec.Parser.UOSel));
             Exit;
           end;
           MarkOK:=True;
           if CExec.State=STOP then CExec.LoadScript(CSyn.Text);
           CExec.State:=PLAY;
         end;
    61 : CExec.State:=PAUSE;
    62 : CExec.State:=STOP;
    63 : for Cnt:=0 to IH.Count-1 do
           IH.Exec[Cnt].State:=STOP;
    64 : begin
           MarkOK:=True;
           if CExec.State=STOP then CExec.LoadScript(CSyn.Text);
           CExec.State:=STEPOVER;
         end;
    65 : begin
           MarkOK:=True;
           if CExec.State=STOP then CExec.LoadScript(CSyn.Text);
           CExec.State:=STEPINTO;
         end;
    66 : begin
           MarkOK:=True;
           if CExec.State=STOP then CExec.LoadScript(CSyn.Text);
           CExec.State:=STEPOUT;
         end;
    81 : if not CExec.Parser.UOCmd.OpenClient(CExec.State=STOP) then
           if ClientPathDialog.Execute then
             ShellExecute(0,'open',PChar(ClientPathDialog.FileName),'','',SW_SHOW);
    82 : with CExec.Parser.UOSel do
           SelectClient(Nr+1);
    83 : begin
           TextForm.Caption:='VarDump';
           TextForm.TextMemo.Text:=CExec.GetVarDump;
           TextForm.ShowModal;
         end;
    84 : begin
           DontMoveCursor1.Checked:=not DontMoveCursor1.Checked;
           MCDefault:=not DontMoveCursor1.Checked;
         end;
    85 : begin
           TextForm.Caption:='Manage VarList';
           TextForm.TextMemo.Text:=Identifiers;
           if TextForm.ShowModal=mrOK then
           begin
             Identifiers:=TextForm.TextMemo.Text;
             VarTreeLoad(Identifiers);
           end;
         end;
    // Port change: was http://wiki.easyuo.com, which is gone. The documentation site is built from
    // this repo's website\ folder.
   100 : ShellExecute(0,'open','https://ilpersi.github.io/EasyUOReforged/','','',SW_SHOW);
    // Port change: was http://www.easyuo.com, the original project's site.
   101 : ShellExecute(0,'open','https://github.com/ilpersi/EasyUOReforged','','',SW_SHOW);
   102 : ShowMessage('EasyUO Reforged '+REFORGED_VERSION+#13#10#13#10+
           'A community port of EasyUO (originally by Cheffe) to Lazarus/'+
           'Free Pascal.'+#13#10+
           'https://github.com/ilpersi/EasyUOReforged');
    // Port addition: the project's Discord channel (Help menu and toolbar, right of Website).
   230 : ShellExecute(0,'open','https://discord.com/channels/1302456481903284255/1550342103756836904','','',SW_SHOW);
    // Port addition: Tools > Search Folders. Every tab gets the new list; a running script uses it
    // from its next CALL or SQL OPEN.
   231 : if EditSearchFolders(Self) then
         begin
           for Cnt:=0 to IH.Count-1 do
             IH.Exec[Cnt].Parser.SearchPath:=EditorSearchPath;
           Problems.SearchPath:=EditorSearchPath; // the checker re-checks each tab when it is shown
         end;

    // New additions (not present in the original app): breakpoint debugging
    // support. Tags deliberately far outside every range the original ever
    // used (1-9, 20-28, 60-66, 81-85, 100-102), so there is no risk of ever
    // colliding with a real ported feature's Tag.
   200 : begin // Toggle Breakpoint
           CExec.ToggleBreakpoint(CSyn.CaretY);
           CSyn.InvalidateLine(CSyn.CaretY);
         end;
   201 : begin // Run to Cursor
           if CExec.Parser.UOSel.Cnt<1 then
           begin
             ShowMessage(NoClientMessage(CExec.Parser.UOSel));
             Exit;
           end;
           MarkOK:=True;
           if CExec.State=STOP then CExec.LoadScript(CSyn.Text);
           CExec.RunToLine(CSyn.CaretY);
         end;
   202 : begin // Breakpoint Condition...
           sBuf:=InputBox('Breakpoint Condition',
             'Condition for line '+IntToStr(CSyn.CaretY)+' (e.g. %i > 10 -- leave empty for an unconditional breakpoint):',
             CExec.BreakpointCondition(CSyn.CaretY));
           CExec.SetBreakpointCondition(CSyn.CaretY,sBuf);
           CSyn.InvalidateLine(CSyn.CaretY);
         end;
   203 : begin // Clear All Breakpoints
           CExec.ClearAllBreakpoints;
           CSyn.Invalidate;
         end;
   210 : begin // Toggle Call Stack panel
           CallStackPanel1.Checked := not CallStackPanel1.Checked;
           LayoutBottomPanel;
           Reg.WriteBool('CallStackVisible',CallStackPanel1.Checked);
         end;
   211 : begin // Toggle Output panel (port addition)
           ShowOutputPanel(not OutputPanel1.Checked);
           Reg.WriteBool('OutputVisible',OutputPanel1.Checked);
         end;
   212 : OutputMemo.Lines.Clear;
   213 : begin // Toggle the outline (port addition)
           ShowOutlinePanel(not OutlinePanel1.Checked);
           Reg.WriteBool('OutlineVisible',OutlinePanel1.Checked);
         end;
   214 : begin // Toggle the Watches panel (port addition)
           ShowWatchesPanel(not WatchesPanel1.Checked);
           Reg.WriteBool('WatchesVisible',WatchesPanel1.Checked);
         end;
   215 : AddWatchAtCaret; // port addition
   216 : begin // Toggle the Problems panel (port addition)
           ShowProblemsPanel(not ProblemsPanel1.Checked);
           Reg.WriteBool('ProblemsVisible',ProblemsPanel1.Checked);
         end;

    // New additions (not present in the original app): Format Script and
    // code folding -- see BuildComponents' Edit menu.
   220 : FormatScript;
   221 : CSyn.CommandProcessor(EcFoldLevel1,'',nil); // fold all folds
   222 : CSyn.CommandProcessor(EcFoldLevel0,'',nil); // unfold all

    // New additions: Find Next / Find Previous (F3 / Shift+F3)
   223 : FindDialog.FindAgain(False);
   224 : FindDialog.FindAgain(True);

    // New addition: Go Back (Alt+Left), after a Ctrl+click on a GOSUB/GOTO name
   225 : JumpBack(CSyn);

    // Port additions: the script checker (euproblems.pas). Check Script checks the tab now and opens
    // the Problems panel. Check While Typing off checks nothing by itself and clears every tab's
    // findings; on, the shown tab is checked at once.
   226 : CheckScript;
   227 : begin
           CheckWhileTyping1.Checked := not CheckWhileTyping1.Checked;
           Reg.WriteBool('CheckWhileTyping',CheckWhileTyping1.Checked);
           Problems.CheckWhileTyping := CheckWhileTyping1.Checked;
           if not CheckWhileTyping1.Checked then
             for Cnt:=0 to IH.Count-1 do
               Problems.Clear(IH.Syn[Cnt]);
           Problems.Poll(CSyn,CExec.Parser,ProblemsShown);
           StatusBar.Panels[6].Text:=Problems.StatusText(CSyn);
         end;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// LCL's SynEdit has no GotoLineAndCenter (VCL SynEdit had one); composed here
// from CaretY/TopLine/LinesInWindow, all of which do exist, to the same effect.
procedure GotoLineAndCenter(Editor : TSynEdit; Line : Integer);
begin
  Editor.CaretY := Line;
  Editor.TopLine := Line - Editor.LinesInWindow div 2;
end;

////////////////////////////////////////////////////////////////////////////////
// New addition (not present in the original app): navigate to a call-stack
// entry's line on double-click. Deliberately restricted to the INNERMOST
// call level's own entries (that level's GOSUB frames plus its own file
// frame) -- an outer, different-file frame's line number only makes sense
// against THAT frame's own script text (see EuoCallStackFormat.pas's header
// comment), which isn't necessarily open in any tab, so acting on it here
// would risk jumping to the wrong line in the wrong file. Outer entries
// remain visible in the list for context; they're just not click-navigable
// in this first cut.
procedure TMainForm.CallStackListBoxDblClick(Sender: TObject);
var
  Idx, InnermostCount : Integer;
  Line : PtrUInt;
begin
  Idx:=CallStackListBox.ItemIndex;
  if Idx<0 then Exit;

  InnermostCount:=CExec.Parser.ScrList.SubCount(Integer(CExec.Parser.ScrList.CallLevel))+1;
  if Idx>=InnermostCount then Exit; // outer, different-file frame -- see comment above

  Line:=PtrUInt(CallStackListBox.Items.Objects[Idx]);
  if (Line<1) or (Line>Cardinal(CSyn.Lines.Count)) then Exit;

  GotoLineAndCenter(CSyn,Line);
  CSyn.InvalidateLine(Line);
  CSyn.SetFocus;
end;

////////////////////////////////////////////////////////////////////////////////
// New addition (not present in the original app): Edit > Format Script.
// EuoFormatLines (EuoBlocks.pas) computes the re-indented script; only the
// whitespace spans that actually differ are replaced, line by line, so the
// whole format is one undo step, the caret stays on the same text, and the
// line count -- and with it every breakpoint -- is untouched. TabWidth (2) is
// the editor's own indent unit, matching the house style of the bundled
// scripts.
procedure TMainForm.FormatScript;
var
  Res          : TStringList;
  Cnt, Y       : Integer;
  sOld, sNew   : String;
  Lead, NewLen : Integer;
begin
  if CSyn.ReadOnly then Exit; // a script is running

  Res:=TStringList.Create;
  try
    EuoFormatLines(CSyn.Lines,CSyn.TabWidth,Res);
    CSyn.BeginUpdate; // also opens the undo block
    try
      for Cnt:=0 to Res.Count-1 do
      begin
        sOld:=CSyn.Lines[Cnt];
        sNew:=Res[Cnt];
        if sOld=sNew then Continue;
        Y:=Cnt+1;

        // trailing whitespace first, so the leading span's positions stay put
        if Length(TrimRight(sOld))<Length(sOld) then
        begin
          CSyn.TextBetweenPointsEx[Point(Length(TrimRight(sOld))+1,Y),
            Point(Length(sOld)+1,Y),scamAdjust]:='';
          sOld:=CSyn.Lines[Cnt];
        end;

        Lead:=Length(sOld)-Length(TrimLeft(sOld));
        NewLen:=Length(sNew)-Length(TrimLeft(sNew));
        if Copy(sOld,1,Lead)<>Copy(sNew,1,NewLen) then
          CSyn.TextBetweenPointsEx[Point(1,Y),Point(Lead+1,Y),scamAdjust]:=Copy(sNew,1,NewLen);
      end;
    finally
      CSyn.EndUpdate;
    end;
  finally
    Res.Free;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////

// Port addition: arranges BottomPanel from four menu items, Show Call Stack, Show Watches, Show
// Problems and Show Output, left to right in that order. Each one shown but the last takes its share of the
// width on the left (PartWidth) with its splitter right of it, and the last one fills the rest;
// with none shown, the panel is hidden.
// Each splitter is put right next to its panel each time: two controls of the same Align
// made visible together can come up in either order, and a splitter on the wrong side of
// its panel resizes nothing.
procedure TMainForm.LayoutBottomPanel;
var
  Parts  : array[0..3] of TControl;
  Splits : array[0..2] of TSplitter;
  Shown  : array[0..3] of Boolean;
  Cnt, Last, NShown, X : Integer;
begin
  Parts[0]:=CallStackListBox;  Shown[0]:=CallStackPanel1.Checked;
  Parts[1]:=WatchPanel;        Shown[1]:=WatchesPanel1.Checked;
  Parts[2]:=ProblemsPanel;     Shown[2]:=ProblemsPanel1.Checked;
  Parts[3]:=OutputMemo;        Shown[3]:=OutputPanel1.Checked;
  Splits[0]:=OutputSplitter;   // right of the call stack
  Splits[1]:=WatchSplitter;    // right of the Watches panel
  Splits[2]:=ProblemsSplitter; // right of the Problems panel
  Last:=-1;
  NShown:=0;
  for Cnt:=0 to 3 do
    if Shown[Cnt] then
    begin
      Last:=Cnt;
      Inc(NShown);
    end;

  BottomPanel.DisableAlign;
  try
    for Cnt:=0 to 2 do Splits[Cnt].Visible:=False;
    X:=0;
    for Cnt:=0 to 3 do
    begin
      Parts[Cnt].Visible:=Shown[Cnt];
      if not Shown[Cnt] then Continue;
      if Cnt=Last then Parts[Cnt].Align:=alClient
      else begin
        Parts[Cnt].Align:=alLeft;
        Parts[Cnt].Left:=X;
        Parts[Cnt].Width:=PartWidth(Cnt,NShown);
        Inc(X,Parts[Cnt].Width);
        Splits[Cnt].Left:=X;
        Splits[Cnt].Visible:=True;
        Inc(X,Splits[Cnt].Width);
      end;
    end;
  finally
    BottomPanel.EnableAlign;
  end;

  BottomPanel.Visible:=NShown>0;
  BottomSplitter.Visible:=NShown>0;
  if NShown>0 then
    BottomSplitter.Top:=BottomPanel.Top-BottomSplitter.Height;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition: the width of part 0 (call stack), 1 (Watches) or 2 (Problems) when Shown parts
// share the panel: the share the user dragged it to, or an equal share (half for two, a third for
// three, a quarter for four).
function TMainForm.PartWidth(Part, Shown : Integer) : Integer;
var
  Share : Double;
begin
  if FShareSet[Part] then Share:=FShares[Part]
  else if Shown>0 then Share:=1/Shown
  else Share:=0.5;
  Result:=Round(BottomPanel.ClientWidth*Share);
  if Result<20 then Result:=20;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition: the panels keep their shares of the width when the window changes size.
procedure TMainForm.BottomPanelResize(Sender: TObject);
var
  NShown : Integer;
begin
  NShown:=Ord(CallStackPanel1.Checked)+Ord(WatchesPanel1.Checked)+Ord(ProblemsPanel1.Checked)
          +Ord(OutputPanel1.Checked);
  if OutputSplitter.Visible then
    CallStackListBox.Width:=PartWidth(0,NShown);
  if WatchSplitter.Visible then
    WatchPanel.Width:=PartWidth(1,NShown);
  if ProblemsSplitter.Visible then
    ProblemsPanel.Width:=PartWidth(2,NShown);
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition: the user dragged the splitter right of the call stack (OutputSplitter), of the
// Watches panel (WatchSplitter) or of the Problems panel (ProblemsSplitter): that panel's share is
// the one to keep from now on.
procedure TMainForm.PartSplitterMoved(Sender: TObject);
begin
  if BottomPanel.ClientWidth<=0 then Exit;
  if Sender=OutputSplitter then
  begin
    FShares[0]:=CallStackListBox.Width/BottomPanel.ClientWidth;
    FShareSet[0]:=True;
  end
  else if Sender=WatchSplitter then
  begin
    FShares[1]:=WatchPanel.Width/BottomPanel.ClientWidth;
    FShareSet[1]:=True;
  end
  else if Sender=ProblemsSplitter then
  begin
    FShares[2]:=ProblemsPanel.Width/BottomPanel.ClientWidth;
    FShareSet[2]:=True;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition: an integer value of the registry key, when it is there and is one. TRegistry's
// ReadInteger raises on a missing value or one of another type (see FormCreate). WriteBool
// writes an integer, so this reads those too.
function RegInt(const Name : String; out V : Integer) : Boolean;
begin
  Result:=Reg.ValueExists(Name) and (Reg.GetDataType(Name)=rdInteger);
  if Result then V:=Reg.ReadInteger(Name) else V:=0;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition: the client size the panels are laid out in. While a window that opens maximized
// is not shown yet (FormCreate), ClientWidth and ClientHeight are still its restored size; the
// work area of its screen is nearer what it will have.
function TMainForm.LayoutWidth : Integer;
var
  R : TRect;
begin
  Result:=ClientWidth;
  if (WindowState=wsMaximized) and not Showing then
  begin
    R:=Screen.MonitorFromRect(BoundsRect).WorkareaRect;
    if R.Right-R.Left>Result then Result:=R.Right-R.Left;
  end;
end;

function TMainForm.LayoutHeight : Integer;
var
  R : TRect;
begin
  Result:=ClientHeight;
  if (WindowState=wsMaximized) and not Showing then
  begin
    R:=Screen.MonitorFromRect(BoundsRect).WorkareaRect;
    if R.Bottom-R.Top>Result then Result:=R.Bottom-R.Top;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition: the window opens as SaveLayout left it: its size and place, maximized or not,
// the variable panel's width, the bottom panel's height and the shares of it the user dragged
// the call stack, the Watches and the Problems panel to. FormCreate reads the rest (which panels are shown, the
// outline's width and order) as it did before.
//
// The saved window is fitted to the work area of the screen it was on (EuoFitWindow), so it opens
// whole after a change of screens; LCL's Width and Height leave out the frame and the menu, and
// Left and Top are the frame's corner, so the work area is first made smaller by the frame. Saved
// where no screen is now (one was unplugged), it opens centred on the main screen, as before.
// SetRestoredBounds, not SetBounds: LCL learns the restored bounds only later, from an async call
// that skips a window already maximized, and SaveLayout needs them.
procedure TMainForm.RestoreLayout;
var
  L, T, W, H, V : Integer;
  R, Frame      : TRect;
  Work          : TRect;
  Mon           : TMonitor;
begin
  if RegInt('WindowLeft',L) and RegInt('WindowTop',T) and RegInt('WindowWidth',W)
     and RegInt('WindowHeight',H) then
  begin
    R:=Bounds(L,T,W,H);
    Mon:=Screen.MonitorFromRect(R,mdNull);
    if Assigned(Mon) then
    begin
      Work:=Mon.WorkareaRect;
      Position:=poDesigned;
    end
    else Work:=Screen.WorkAreaRect; // poScreenCenter stays
    Frame:=Rect(0,0,0,0);
    AdjustWindowRectEx(Frame,WS_OVERLAPPEDWINDOW,True,0);
    Dec(Work.Right,Frame.Right-Frame.Left);
    Dec(Work.Bottom,Frame.Bottom-Frame.Top);
    R:=EuoFitWindow(R,Work,400,300);
    SetRestoredBounds(R.Left,R.Top,R.Right-R.Left,R.Bottom-R.Top,False);
  end;
  if RegInt('WindowMaximized',V) and (V<>0) then
    WindowState:=wsMaximized;

  if RegInt('VariablesWidth',V) then
    VarPanel.Width:=EuoClampSize(V,80,LayoutWidth-200);
  if RegInt('BottomHeight',V) then
    BottomPanel.Height:=EuoClampSize(V,40,LayoutHeight-150);
  if RegInt('CallStackShare',V) then FShareSet[0]:=EuoShareFromInt(V,FShares[0]);
  if RegInt('WatchesShare',V) then FShareSet[1]:=EuoShareFromInt(V,FShares[1]);
  if RegInt('ProblemsShare',V) then FShareSet[2]:=EuoShareFromInt(V,FShares[2]);
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition: the window and its panels as they are now, for RestoreLayout and FormCreate at
// the next start. Which panels are shown is saved as it is at close too, so an Output panel a
// script's log opened comes back (the menu toggles still save at once). A minimized window keeps
// its restored bounds and leaves WindowMaximized as it was: what it was minimized from is not
// known. A window started minimized (a script given on the command line) and never restored has
// no restored bounds yet: under 100 pixels, they are not saved.
procedure TMainForm.SaveLayout;
const
  ShareNames : array[0..2] of String = ('CallStackShare','WatchesShare','ProblemsShare');
var
  R   : TRect;
  Cnt : Integer;
begin
  if WindowState=wsNormal then R:=BoundsRect
  else R:=Bounds(RestoredLeft,RestoredTop,RestoredWidth,RestoredHeight);
  if (R.Right-R.Left>=100) and (R.Bottom-R.Top>=100) then
  begin
    Reg.WriteInteger('WindowLeft',R.Left);
    Reg.WriteInteger('WindowTop',R.Top);
    Reg.WriteInteger('WindowWidth',R.Right-R.Left);
    Reg.WriteInteger('WindowHeight',R.Bottom-R.Top);
  end;
  if WindowState<>wsMinimized then
    Reg.WriteBool('WindowMaximized',WindowState=wsMaximized);

  Reg.WriteBool('CallStackVisible',CallStackPanel1.Checked);
  Reg.WriteBool('WatchesVisible',WatchesPanel1.Checked);
  Reg.WriteBool('ProblemsVisible',ProblemsPanel1.Checked);
  Reg.WriteBool('OutputVisible',OutputPanel1.Checked);
  Reg.WriteBool('OutlineVisible',OutlinePanel1.Checked);

  Reg.WriteInteger('VariablesWidth',VarPanel.Width);
  Reg.WriteInteger('BottomHeight',BottomPanel.Height);
  Reg.WriteInteger('OutlineWidth',OutlinePanel.Width);
  Reg.WriteBool('OutlineSorted',Outline.Sorted);
  for Cnt:=0 to 2 do
    if FShareSet[Cnt] then Reg.WriteInteger(ShareNames[Cnt],EuoShareToInt(FShares[Cnt]))
    else if Reg.ValueExists(ShareNames[Cnt]) then Reg.DeleteValue(ShareNames[Cnt]);
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition: shows or hides the outline. The splitter is put right of the panel each
// time, as LayoutBottomPanel does: two alLeft controls made visible together can come up in
// either order. The width stays between a sliver and half the window.
procedure TMainForm.ShowOutlinePanel(AVisible : Boolean);
begin
  OutlinePanel1.Checked := AVisible;
  if OutlinePanel.Width < 80 then OutlinePanel.Width := 80;
  if (LayoutWidth > 160) and (OutlinePanel.Width > LayoutWidth div 2) then
    OutlinePanel.Width := LayoutWidth div 2;
  OutlinePanel.Visible := AVisible;
  OutlineSplitter.Visible := AVisible;
  if AVisible then
  begin
    OutlineSplitter.Left := OutlinePanel.Left + OutlinePanel.Width;
    if Assigned(IH) then Outline.Refresh(CSyn);
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition: a click in the outline. JumpTo keeps the place for Go Back.
procedure TMainForm.OutlineJump(Ed : TSynEdit; Line : Integer);
begin
  if (Line < 1) or (Line > Ed.Lines.Count) then Exit;
  JumpTo(Ed, Line);
  if Ed.CanFocus then Ed.SetFocus;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition (the LOG command): shows or hides the Output panel.
procedure TMainForm.ShowOutputPanel(AVisible : Boolean);
begin
  OutputPanel1.Checked := AVisible;
  LayoutBottomPanel;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition: shows or hides the Watches panel (euwatch.pas), filled at once when shown.
procedure TMainForm.ShowWatchesPanel(AVisible : Boolean);
begin
  WatchesPanel1.Checked := AVisible;
  LayoutBottomPanel;
  if AVisible and Assigned(IH) then Watches.Refresh(CSyn, CExec);
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition: shows or hides the Problems panel (euproblems.pas), filled at once when shown.
procedure TMainForm.ShowProblemsPanel(AVisible : Boolean);
begin
  ProblemsPanel1.Checked := AVisible;
  LayoutBottomPanel;
  if AVisible and Assigned(IH) then Problems.Poll(CSyn, CExec.Parser, ProblemsShown);
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition: the name the checker's copied text gives the tab's script, as EUOCli check prints
// the path it is given: the file's path, or the tab's caption for a script not saved yet.
function TMainForm.ProblemsShown : String;
begin
  Result := CFN;
  if Result = '' then Result := TabCtrl.Tabs[IH.Cur];
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition: Edit > Check Script (Ctrl+F9). Checks the tab now, whether Check While Typing is
// on or not, and opens the Problems panel (and keeps it open).
procedure TMainForm.CheckScript;
begin
  Problems.CheckNow(CSyn, CExec.Parser, ProblemsShown);
  StatusBar.Panels[6].Text := Problems.StatusText(CSyn);
  if not ProblemsPanel1.Checked then
  begin
    ShowProblemsPanel(True);
    Reg.WriteBool('ProblemsVisible', True);
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition: a click on the checker's count in the status bar opens the Problems panel.
procedure TMainForm.StatusBarMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
begin
  if (Button = mbLeft) and (StatusBar.GetPanelIndexAt(X, Y) = 6) and not ProblemsPanel1.Checked then
  begin
    ShowProblemsPanel(True);
    Reg.WriteBool('ProblemsVisible', True);
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition: a tab's watches changed; a saved script keeps them (insthandler.pas).
procedure TMainForm.WatchesChanged(Ed : TSynEdit);
begin
  IH.SaveWatchesOf(Ed);
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition: Control > Add Watch (Ctrl+F5). The selected text (one line), or else the
// variable at the caret (EuoVarAt), becomes a watch; without one, or when it is not a variable
// name, the name is asked for. Adding a watch shows the panel, and keeps it shown.
function TMainForm.AddWatchName(const Name : String) : Boolean;
begin
  Result := Watches.AddWatch(CSyn, Name);
  if Result and not WatchesPanel1.Checked then
  begin
    ShowWatchesPanel(True);
    Reg.WriteBool('WatchesVisible', True);
  end;
end;

procedure TMainForm.AddWatchAtCaret;
var
  S : String;
begin
  S := '';
  if CSyn.SelAvail and (Pos(#10, CSyn.SelText) = 0) then S := Trim(CSyn.SelText)
  else S := EuoVarAt(CSyn.LineText, CSyn.LogicalCaretXY.X);
  if (S <> '') and AddWatchName(S) then Exit;
  if Watches.AskAndAddWatch(CSyn, S) and not WatchesPanel1.Checked then
  begin
    ShowWatchesPanel(True);
    Reg.WriteBool('WatchesVisible', True);
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition (the LOG command): Lines are what tab TabIdx's script logged. They go to
// the Output panel with the time, and the tab's name when there is more than one tab; the
// panel opens by itself for the first of them and scrolls to the newest.
procedure TMainForm.AddOutput(TabIdx : Integer; Lines : TStrings);
var
  Shown : TStringList;
  i     : Integer;
  Tab   : String;
begin
  Tab:='';
  if (TabIdx>=0) and (TabIdx<TabCtrl.Tabs.Count) then Tab:=TabCtrl.Tabs[TabIdx];
  Shown:=TStringList.Create;
  try
    for i:=0 to Lines.Count-1 do
      Shown.Add(EuoOutputLine(Now,Tab,Lines[i],IH.Count>1));
    EuoAppendOutput(OutputMemo.Lines,Shown);
  finally
    Shown.Free;
  end;
  if not OutputMemo.Visible then ShowOutputPanel(True);
  SendMessage(OutputMemo.Handle,WM_VSCROLL,SB_BOTTOM,0);
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition (the gump-answer hook): the click hook goes on each client a tab has selected as soon as
// the editor finds it (the owner's choice), so #GumpReply and #GumpReplyCnt show the answers clicked by
// hand with no script asking first; a click made before the hook is in is lost. Only while every tab is
// stopped and its thread idle: the install goes through the client's event cave, which a running script
// uses too. Nothing can start a script meanwhile: the cave's wait sleeps, it pumps no messages. Once per
// client window and process: where the hook can't go in it is not tried again on every tick (a failed try
// can leave a page behind in the client). A script's own read of #GumpReply still puts it on, should this
// try have missed (a script was running when the client was found).
procedure TMainForm.TryGumpHooks;
var
  Cnt : Integer;
  Pid : DWORD;
  Key : String;
  Sel : TUOSel;
begin
  for Cnt:=0 to IH.Count-1 do
    if (IH.Exec[Cnt].State<>STOP) or not IH.Exec[Cnt].Paused then Exit;
  for Cnt:=0 to IH.Count-1 do
  begin
    Sel:=IH.Exec[Cnt].Parser.UOSel;
    if (Sel.Nr=0) or (Sel.HWnd=0) then Continue;
    Pid:=0;
    GetWindowThreadProcessId(Sel.HWnd,@Pid);
    Key:=IntToStr(Sel.HWnd)+':'+IntToStr(Pid)+'|';
    if Pos('|'+Key,GumpHookTried)>0 then Continue;
    GumpHookTried:=GumpHookTried+Key;
    IH.Exec[Cnt].Parser.InstallGumpHook;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TMainForm.UpdateTimerTimer(Sender: TObject);
var
  PL,PAU,
  STO,STEPS,
  SEL        : Boolean;
  i1,i2      : Integer;
  Cnt        : Integer;
  Frames     : TStringList;
  LogLines   : TStringList;
  ErrMsg     : String;
begin
  Inc(UpdateCnt);

  // Port addition: tell the user up front when the only UO client is out of reach
  // because it runs elevated and this process doesn't -- until now that only surfaced
  // on Play, while the variable tree just sat at N/A. Waits for the form to be visible
  // (the first tick comes from FormCreate, before it is shown). DeniedWarned is set
  // BEFORE ShowMessage for the same re-entrancy reason as LastError below.
  if (not DeniedWarned) and Visible and (CExec.Parser.UOSel.Cnt=0)
     and (CExec.Parser.UOSel.DeniedCnt>0) then
  begin
    DeniedWarned:=True;
    ShowMessage(NoClientMessage(CExec.Parser.UOSel));
  end;

  (***Update WndList***)
  for Cnt:=0 to IH.Count-1 do
    with IH.Exec[Cnt] do
  begin
    if Parser.UOSel.Nr=0 then State:=STOP;

    if (Parser.UOSel.Nr=0)and(Parser.UOSel.Cnt>0) then
      Parser.UOSel.SelectClient(1);

    // A command that raised an uncaught exception on this tab's background thread
    // (see EuoExecutor.pas's TExeThread.Execute) already forced State to STOP -- this
    // just surfaces what happened instead of leaving the tab looking like it silently
    // stopped for no reason. LastError MUST be cleared BEFORE ShowMessage, not after --
    // ShowMessage runs its own local modal message loop, which still pumps this same
    // ~100ms timer (Windows delivers WM_TIMER to any active message loop, not just the
    // outermost one), so a naive "show it, then clear it" ordering lets that re-entrant
    // tick see LastError still set and pop ANOTHER ShowMessage on top of the one still
    // open -- a real bug hit directly: an unbounded cascade of stacked dialogs that
    // eventually crashed the app. Clearing first (into a local copy) means a re-entrant
    // tick during the modal call sees an already-empty LastError and does nothing.
    if LastError<>'' then
    begin
      ErrMsg:=LastError;
      LastError:='';
      ShowMessage('Script tab '+IntToStr(Cnt+1)+' stopped: '+ErrMsg);
    end;

    // Port addition (MENU 1.5/1.6): a 1.6-only MENU command ran under the 1.5 logic the
    // detection chose, once per run (docs/menu-1.6-analysis.md, section 6.2). Taken --
    // and so cleared -- before the message box, for the same re-entrancy reason as
    // LastError. The script keeps running meanwhile: the box's message loop still serves
    // the MENU commands it hands to this thread.
    ErrMsg:=Parser.TakeMenuNotice;
    if ErrMsg<>'' then
      ShowMessage('Script tab '+IntToStr(Cnt+1)+': '+ErrMsg);

    // Port addition (the LOG command): what this tab's script logged since the last tick
    // goes to the Output panel.
    LogLines:=TStringList.Create;
    try
      if Parser.TakeLog(LogLines) then AddOutput(Cnt,LogLines);
    finally
      LogLines.Free;
    end;
  end;

  // Port addition: the gump-answer hook on newly found clients (see TryGumpHooks).
  TryGumpHooks;

  {***Update VarList***}
  if UpdateCnt mod 2=0 then VarTreeRefresh;
  if UpdateCnt mod 10=0 then
    for Cnt:=0 to IH.Count-1 do
  begin
    IH.Exec[Cnt].GetVar('#jindex');
  end;

  (***Update Controller Toolbar/Menubar***)
  PL:=False;
  PAU:=False;
  STO:=False;
  STEPS:=False;
  case CExec.State of
    PLAY  : begin
              PL:=False;
              PAU:=True;
              STO:=True;
              STEPS:=True;
            end;
    PAUSE : begin
              PL:=True;
              PAU:=False;
              STO:=True;
              STEPS:=True;
            end;
    STOP  : begin
              PL:=True;
              PAU:=False;
              STO:=False;
              STEPS:=True;
            end;
    STEPOVER,
    STEPINTO,
    STEPOUT:begin
              PL:=False;
              PAU:=True;
              STO:=True;
              STEPS:=False;
            end;
  end;
  SEL:=True;
  if CSyn.Lines.Count<2 then
    if CSyn.Text='' then
  begin
    PL:=False;
    STEPS:=False;
    SEL:=False;
  end;
  Start1.Enabled:=PL;
  ToolButton14.Enabled:=PL;
  Pause1.Enabled:=PAU;
  ToolButton15.Enabled:=PAU;
  Stop1.Enabled:=STO;
  ToolButton16.Enabled:=STO;
  StepOver1.Enabled:=STEPS;
  StepInto1.Enabled:=STEPS;
  StepOut1.Enabled:=STEPS;

  (***Update Edit Toolbar/Menubar***)
  Undo1.Enabled:=CSyn.CanUndo;
  Redo1.Enabled:=CSyn.CanRedo;
  Cut1.Enabled:=Length(CSyn.SelText)>0; // SynEdit has no SelLength; equivalent to the original's intent
  ToolButton7.Enabled:=Cut1.Enabled;
  Copy1.Enabled:=Length(CSyn.SelText)>0;
  ToolButton8.Enabled:=Copy1.Enabled;
  Paste1.Enabled:=CSyn.CanPaste;
  ToolButton9.Enabled:=Paste1.Enabled;
  Delete1.Enabled:=Length(CSyn.SelText)>0;
  SelectAll1.Enabled:=SEL;
  Undo2.Enabled:=Undo1.Enabled;
  Redo2.Enabled:=Redo1.Enabled;
  Cut2.Enabled:=Cut1.Enabled;
  Copy2.Enabled:=Copy1.Enabled;
  Paste2.Enabled:=Paste1.Enabled;
  Delete2.Enabled:=Delete1.Enabled;
  SelectAll2.Enabled:=SelectAll1.Enabled;
  // New addition: Format Script edits the text, so it is off while a script
  // runs (the editor is read-only then -- see "Update Editor Window" below).
  FormatScript1.Enabled:=(CExec.State=STOP) and SEL;
  FormatScript2.Enabled:=FormatScript1.Enabled;
  FormatButton.Enabled:=FormatScript1.Enabled;

  (***Update File Toolbar/Menubar***)
  Save1.Enabled:=CSyn.Modified;
  ToolButton4.Enabled:=Save1.Enabled;
  SaveAs1.Enabled:=CSyn.Modified;

  (***Update Tools Toolbar/Menubar***)
  SwapToNextClient1.Enabled:=CExec.Parser.UOSel.Cnt>1;
  ToolButton24.Enabled:=SwapToNextClient1.Enabled;

  (***Update Macro Recorder***)
  if SynRec.Editor<>CSyn then
  begin
    SynRec.Stop;
    SynRec.Editor:=CSyn;
  end;

  (***Update Editor Window***)
  CSyn.ReadOnly:=CExec.State<>STOP;

  (***Update LineMark in Pause Mode***)
  if (CExec.State=PAUSE) and MarkOK then
    if CExec.Paused then
  begin
    MarkOK:=False;
    CSyn.InvalidateLine(MarkLine);
    // BreakLine (new -- see EuoExecutor.pas) is >=0 specifically when this
    // pause was caused by a breakpoint, in which case CurLine still holds
    // the PREVIOUS line (the breakpointed line hasn't run yet, on purpose --
    // that's the whole point of pausing there); CurLine+1 is the right mark
    // for every other kind of pause (Step*), exactly as before.
    if CExec.BreakLine>=0 then MarkLine:=CExec.BreakLine
    else MarkLine:=CExec.CurLine+1;
    CSyn.InvalidateLine(MarkLine);
    GotoLineAndCenter(CSyn,MarkLine);
  end;
  if (CExec.State<>PAUSE) and (MarkLine>-1) then
  begin
    CSyn.InvalidateLine(MarkLine);
    MarkLine:=-1;
  end;

  (***Update Call Stack panel***)
  // New addition (not present in the original app). Gated on the panel
  // actually being visible, matching this codebase's general care about the
  // 100ms timer's cost (e.g. VarTreeRefresh's own UpdateCnt-based
  // throttling nearby). Refreshed on every tick while genuinely paused
  // (not just once via MarkOK, unlike the line-mark update above) -- the
  // list is small and the app is idle anyway while paused, so the extra
  // work is unmeasurable; simpler and more directly correct than trying to
  // detect "did the stack actually change" itself. Cleared (not left
  // stale) the moment the script leaves PAUSE.
  if CallStackListBox.Visible then
  begin
    if (CExec.State=PAUSE) and CExec.Paused then
    begin
      Frames:=FormatCallStack(CExec.Parser.ScrList,MarkLine);
      try
        CallStackListBox.Items.Assign(Frames);
      finally
        Frames.Free;
      end;
    end
    else if CallStackListBox.Items.Count>0 then
      CallStackListBox.Items.Clear;
  end;

  (***Update Find window***)
  // New addition: keeps its match count and highlight in step with tab
  // switches and edits (eufinddlg.pas's Poll only recounts on a change).
  if Assigned(FindDlg) and FindDlg.Visible then
    FindDlg.Poll;

  (***Update the outline***)
  // Port addition: follows the script's text and caret (euoutline.pas).
  if OutlinePanel.Visible then
    Outline.Poll(CSyn);

  (***Update the Watches panel***)
  // Port addition (euwatch.pas): every other tick, as the variable tree; at once for another tab.
  if WatchPanel.Visible then
    if (UpdateCnt mod 2 = 0) or (Watches.Editor <> CSyn) then
      Watches.Poll(CSyn, CExec);

  (***Check the script***)
  // Port addition (euproblems.pas): every tick, panel shown or not, as the underline, the gutter
  // icons and the count follow it too. It checks after 5 quiet ticks, or at once for a tab with no
  // current result; an idle tick only compares the editor's change stamp.
  Problems.Poll(CSyn, CExec.Parser, ProblemsShown);

  (***Update Statusbar***)
  StatusBar.Panels[0].Text:=IntToStr(CSyn.CaretY)+': '+IntToStr(CSyn.CaretX);

  i1:=StrToIntDef(CExec.GetVar('#charposx'),-1);
  i2:=StrToIntDef(CExec.GetVar('#charposy'),-1);
  StatusBar.Panels[1].Text:=IntToStr(i1)+'/'+IntToStr(i2);
  StatusBar.Panels[2].Text:=IntToStr(i1 mod 8)+','+IntToStr(i2 mod 8);
  StatusBar.Panels[3].Text:=CExec.GetVar('#cursorx')+'/'+CExec.GetVar('#cursory');
  StatusBar.Panels[4].Text:=IntToStr(CExec.Parser.UOSel.Nr)+'|'+IntToStr(CExec.Parser.UOSel.Cnt);

  // Port addition (MENU 1.5/1.6): which MENU logic the tab's script runs, or ran last;
  // blank until a script has been started in the tab.
  with CExec.Parser do
    if not MenuChosen then StatusBar.Panels[5].Text:=''
    else if MenuForced then
      StatusBar.Panels[5].Text:='MENU '+MenuLogicName[MenuLogic]+' (forced)'
    else StatusBar.Panels[5].Text:='MENU '+MenuLogicName[MenuLogic];

  // Port addition: the script checker's count ('2 warnings, 1 note', 'nothing found'); blank for
  // an empty script or one not checked.
  StatusBar.Panels[6].Text:=Problems.StatusText(CSyn);
end;

////////////////////////////////////////////////////////////////////////////////
end.
