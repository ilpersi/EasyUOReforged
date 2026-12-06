unit insthandler;

{
  Ported from the original Delphi 7 easyuo\insthandler.pas. TInstHandler owns one
  TSynEdit + one TExecutor per open script tab.

  One modernization applied per the migration plan's explicit instruction:
  "Standardize dialogs: Dialogs.MessageDlg for anything needing a Yes/No/Cancel
  result (replacing raw MessageBox calls in insthandler.pas...)". Both raw
  MessageBox calls (in SynReplaceText and Close) are replaced with MessageDlg;
  the exact case-branch behavior (which result does what, including that Close's
  original only special-cased IDYES/IDCANCEL and let IDNO fall through to "close
  without saving") is preserved.

  Everything else -- SynList/ExecList bookkeeping, Reopen's MRU-list registry
  persistence, CreateSyn's exact TSynEdit.Options set -- is ported unchanged.
  `executor` is now `EuoExecutor` (this migration's port, same TExecutor/
  TExeThread class names, per the plan's parser\ naming convention).

  The script file loader added during the migration (LoadScriptFileAsUTF8) lives in
  scriptfile.pas, shared with the MENU designer.

  New additions besides breakpoints: Ctrl+click on a GOSUB/GOTO name jumps to its SUB or
  label, and JumpBack (Edit > Go Back) returns -- see SynMouseUp. JumpTo is that jump, which
  the outline panel (euoutline.pas) makes too, so Go Back returns from it as well.

  The Watches panel (euwatch.pas) keeps one watch list per script file: Reopen loads the file's
  list into the new editor, SaveAs keeps the tab's list under the new name, and SaveWatchesOf
  saves it whenever the panel changes it. An unsaved tab's list lives only in its editor.

  The search folders (eusearchpath.pas): New and Reopen give the tab's interpreter the saved folder
  list (EditorSearchPath) as its SearchPath.

  The script checker (euproblems.pas): CreateSyn gives each editor the checker's hint
  (MainForm.Problems.EditorShowHint); its underline, gutter icons and edit tracking live on the
  editor itself and go with it.
}

{$mode delphi}{$H+}

interface
uses Windows, SysUtils, Classes, Graphics, Controls, Dialogs, Menus, SynEdit,
     SynEditTypes, SynEditMarks, SynGutterBase, SynGutterCodeFolding,
     SynEditMouseCmds, EuoExecutor, EuoJumpTarget, scriptfile;

type
  TInstHandler  = class(TObject)
  private
    SynList     : TStringList;
    ExecList    : TList;
    NewCnt      : Integer;
    function    CreateSyn : TSynEdit;
    function    GetSyn(Ind : Integer) : TSynEdit;
    function    GetExec(Ind : Integer) : TExecutor;
    procedure   SynLineColors(S: TObject; Line: Integer; var Special: Boolean; var FG, BG: TColor);
    procedure   SynReplaceText(Sender: TObject; const ASearch, AReplace: String; Line, Column: Integer; var Action: TSynReplaceAction);
    procedure   SynGutterClick(Sender: TObject; X, Y, Line: Integer; Mark: TSynEditMark);
    procedure   SynMouseLink(Sender: TObject; X, Y: Integer; var AllowMouseLink: Boolean);
    procedure   SynMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
  public
    Cur         : Integer;
    constructor Create;
    procedure   Free;
    function    Count : Integer;
    procedure   SwitchTo(Ind : Integer);
    procedure   New;
    procedure   Open;
    function    Reopen(FN : String) : Boolean;
    procedure   BuildReopenMenu(Parent : TMenuItem);
    procedure   ReopenHandler(Sender : TObject);
    function    Save : Boolean;
    function    SaveAs : Boolean;
    procedure   SaveAll;
    function    Close : Boolean;
    function    CloseAll : Boolean;
    // Port addition: saves Ed's watches for its script, when it has been saved (euwatch.pas).
    procedure   SaveWatchesOf(Ed : TSynEdit);
    property    Syn[Ind : Integer] : TSynEdit read GetSyn;
    property    Exec[Ind : Integer] : TExecutor read GetExec;
  end;

  function CSyn  : TSynEdit;
  function CFN   : String;
  function CExec : TExecutor;
  procedure JumpBack(Ed : TSynEdit);
  procedure JumpTo(Ed : TSynEdit; Line : Integer);

const
  STOP     = 0;
  PLAY     = 1;
  PAUSE    = 2;
  STEPINTO = 3;
  STEPOVER = 4;
  STEPOUT  = 5;

var
  MarkOK     : Boolean = False;
  MarkLine   : Integer = -1;
  ReopenList : TStringList;

implementation
uses main, euwatch, eusearchpath;

const ReopenNr = 8;

////////////////////////////////////////////////////////////////////////////////
constructor TInstHandler.Create;
begin
  SynList:=TStringList.Create;
  ExecList:=TList.Create;
  ReopenList:=TStringList.Create;
  Cur:=-1;
  NewCnt:=0;
  New;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TInstHandler.Free;
var
  Cnt : Integer;
begin
  ReopenList.Free;
  for Cnt:=0 to ExecList.Count-1 do
  begin
    Exec[Cnt].Free;
    Syn[Cnt].Free;
  end;
  ExecList.Free;
  SynList.Free;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TInstHandler.SynLineColors(S: TObject; Line: Integer; var Special: Boolean; var FG, BG: TColor);
var
  Ind : Integer;
begin
  if (MarkLine>=0) and (Line=MarkLine) then
  begin
    // Current execution line (Step*/breakpoint pause) always wins over a
    // breakpoint-line color on the same line -- otherwise a breakpoint you
    // just stopped AT would show its own "has a breakpoint" color instead
    // of the more useful "execution is paused here" one.
    Special:=True;
    FG:=clWindow;
    BG:=clNavy;
    Exit;
  end;

  // New addition (not present in the original app): breakpoints. S is
  // whichever tab's TSynEdit is asking -- find its matching TExecutor via
  // the same SynList/ExecList index pairing GetSyn/GetExec already use.
  Ind:=SynList.IndexOfObject(TObject(S));
  if (Ind>=0) and Exec[Ind].HasBreakpoint(Line) then
  begin
    Special:=True;
    FG:=clWindow;
    BG:=$00A0A0FF; // light red/pink -- distinct from the navy current-line color
    Exit;
  end;

  Special:=False;
end;

////////////////////////////////////////////////////////////////////////////////
// Yes to All (new): replace the rest without asking again.
procedure TInstHandler.SynReplaceText(Sender: TObject; const ASearch, AReplace: String; Line, Column: Integer; var Action: TSynReplaceAction);
begin
  case MessageDlg('Replace this match?', mtConfirmation, [mbYes,mbNo,mbYesToAll,mbCancel], 0) of
    mrYes      : Action:=raReplace;
    mrNo       : Action:=raSkip;
    mrYesToAll : Action:=raReplaceAll;
    else         Action:=raCancel;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// New addition (not present in the original app): click the gutter to
// toggle a plain breakpoint on that line. Conditional breakpoints and Run
// to Cursor are on the editor's right-click menu instead (see main.pas) --
// this is deliberately a single, low-friction action for the common case.
procedure TInstHandler.SynGutterClick(Sender: TObject; X, Y, Line: Integer; Mark: TSynEditMark);
var
  Ed  : TObject;
  Ind : Integer;
begin
  // Line<1 is a real, separate call path (TSynGutterPartBase's own generic
  // click handling, confirmed by reading syngutterbase.pp/syngutter.pp
  // directly) that never carries a real line number -- only TSynGutter's
  // own click path (Sender here) does, so this also happens to sidestep
  // needing to know that other Sender's exact type at all.
  if Line<1 then Exit;
  if not (Sender is TSynGutterBase) then Exit;
  Ed:=TObject(TSynGutterBase(Sender).SynEdit);

  Ind:=SynList.IndexOfObject(Ed);
  if Ind<0 then Exit;
  Exec[Ind].ToggleBreakpoint(Line);
  TSynEdit(Ed).InvalidateLine(Line);
end;

////////////////////////////////////////////////////////////////////////////////
// New addition (not present in the original app): Ctrl+click on the name after
// GOSUB or GOTO jumps to the SUB or label the script would run (the lookup is
// EuoJumpTarget.pas), and Edit > Go Back (Alt+Left) returns. Each editor owns
// its own TJumpHistory, so the history goes away with its tab. It holds plain
// line numbers: lines inserted above an entry shift where Go Back lands, which
// a back-jump can live with.
type
  TJumpPos = record
    Caret   : TPoint;
    TopLine : Integer;
  end;

  TJumpHistory = class(TComponent)
  public
    Stack : array of TJumpPos;
  end;

const
  MaxJumpBack = 50;

function JumpHistoryOf(Ed : TSynEdit) : TJumpHistory;
var
  Cnt : Integer;
begin
  for Cnt:=0 to Ed.ComponentCount-1 do
    if Ed.Components[Cnt] is TJumpHistory then
  begin
    Result:=TJumpHistory(Ed.Components[Cnt]);
    Exit;
  end;
  Result:=TJumpHistory.Create(Ed);
end;

////////////////////////////////////////////////////////////////////////////////
// Puts the caret at the start of Line (1-based) and centres it, after keeping where it was
// for Go Back.
procedure JumpTo(Ed : TSynEdit; Line : Integer);
var
  H : TJumpHistory;
begin
  H:=JumpHistoryOf(Ed);
  if Length(H.Stack)>=MaxJumpBack then
    Delete(H.Stack,0,1);
  SetLength(H.Stack,Length(H.Stack)+1);
  H.Stack[High(H.Stack)].Caret:=Ed.LogicalCaretXY;
  H.Stack[High(H.Stack)].TopLine:=Ed.TopLine;

  Ed.LogicalCaretXY:=Point(1,Line);
  GotoLineAndCenter(Ed,Line);
end;

////////////////////////////////////////////////////////////////////////////////
// Only a name that leads somewhere underlines. X is the logical start column
// of the word under the mouse, Y its line (both 1-based).
procedure TInstHandler.SynMouseLink(Sender: TObject; X, Y: Integer; var AllowMouseLink: Boolean);
begin
  AllowMouseLink:=AllowMouseLink and
    (EuoJumpTargetAt(TSynEdit(Sender).Lines,Y-1,X)>=0);
end;

////////////////////////////////////////////////////////////////////////////////
// The click itself is taken here, on the plain mouse-up, not from SynEdit's own
// link click (OnClickLink): that one only fires when its link state, kept from
// the live keyboard, still agrees at the mouse-up, and in this editor the first
// Ctrl+click on a name often only moved the caret, so it took two or three
// clicks. Here Ctrl comes with the click. A selection means the mouse was
// dragged, or the click was a double click (which selects the word): no jump.
procedure TInstHandler.SynMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  Ed     : TSynEdit;
  P      : TPoint;
  Target : Integer;
begin
  if Button<>mbLeft then Exit;
  if Shift*[ssShift,ssAlt,ssCtrl]<>[ssCtrl] then Exit;
  Ed:=TSynEdit(Sender);
  if Ed.SelAvail then Exit;
  // The character under the mouse: PixelsToLogicalPos rounds to the nearest
  // caret position, which is past the name on the right half of its last letter.
  P:=Ed.PhysicalToLogicalPos(Ed.PixelsToRowColumn(Point(X,Y),[scmLimitToLines,scmForceLeftSidePos]));
  Target:=EuoJumpTargetAt(Ed.Lines,P.Y-1,P.X);
  if Target<0 then Exit;
  JumpTo(Ed,Target+1);
end;

////////////////////////////////////////////////////////////////////////////////
function TInstHandler.CreateSyn : TSynEdit;
begin
  Result:=TSynEdit.Create(nil);
  // TCustomSynEdit.Create only calls SetDefaultKeystrokes when it has a
  // non-nil Owner (see synedit.pp: "if assigned(Owner) and not
  // (csLoading in Owner.ComponentState) then SetDefaultKeystrokes"). This
  // editor is deliberately created with Owner=nil -- its lifetime is managed
  // manually via SynList/TInstHandler.Free, not by an owner's auto-free --
  // so without this explicit call it has NO key bindings at all: no
  // Backspace/Delete, no Home/End, nothing. Confirmed by reading the
  // component source, not guessed.
  Result.SetDefaultKeystrokes;
  Result.Visible:=False;
  Result.Align:=alClient;
  Result.WantTabs:=True;
  Result.TabWidth:=2;
  Result.RightEdge:=-1;

  Result.ParentColor:=False;
  Result.Color:=clWindow;

  // Was False (matching the original, which never showed a gutter at all)
  // until this migration added breakpoints: click-to-toggle needs a real,
  // clickable gutter area, and line numbers are genuinely useful for
  // debugging too (correlating with GOTO targets, error messages, etc.),
  // so this is a deliberate, visible UI change, not an accidental one.
  Result.Gutter.Visible:=True;
  Result.OnGutterClick:=SynGutterClick;

  // New addition: Ctrl+click on a GOSUB/GOTO name (see SynMouseUp). SynEdit's
  // Ctrl mouse links only draw the link: blue, and underlined (its default
  // has no underline, the Lazarus IDE adds it from its own options).
  Result.MouseOptions:=Result.MouseOptions+[emShowCtrlMouseLinks];
  Result.MouseLinkColor.Style:=[fsUnderline];
  Result.OnMouseLink:=SynMouseLink;
  Result.OnMouseUp:=SynMouseUp;

  // Port addition (the script checker, euproblems.pas): the hint over an underlined word or a
  // gutter icon gives the finding. SynEdit keeps no hint of its own, so its OnShowHint is free.
  Result.ShowHint:=True;
  Result.OnShowHint:=MainForm.Problems.EditorShowHint;

  // New addition (code folding, see eufoldsyn.pas): the fold gutter draws the
  // fold around the caret with MarkupInfoCurrentFold, a TSynSelectedColor
  // whose Foreground defaults to clHighLightText -- white, on the light gutter
  // -- because only the Lazarus IDE ever sets it from its editor options. Left
  // alone, the [-] boxes of the block being edited vanish. Black keeps that
  // block's fold lines a step darker than the others (clDkGray).
  Result.Gutter.CodeFoldPart.MarkupInfoCurrentFold.Foreground:=clBlack;

  Result.Options:=[eoAltSetsColumnMode,eoAutoIndent,eoGroupUndo,
    eoScrollByOneLess,eoScrollPastEol,eoShowScrollHint,eoSmartTabDelete,
    eoSmartTabs,eoTabIndent,eoTabsToSpaces,eoTrimTrailingSpaces];

  // No SearchEngine property to assign here: this SynEdit version's
  // SearchReplace is self-contained (no external TSynEditSearch dependency,
  // unlike the original VCL SynEdit) -- confirmed via source, not guessed.
  Result.OnReplaceText:=SynReplaceText;
  Result.Highlighter:=MainForm.SynHilite;
  Result.OnSpecialLineColors:=SynLineColors;
  Result.PopupMenu:=MainForm.SynPopupMenu;

  // Registers this editor with the shared autocomplete component (see
  // main.pas's BuildComponents) -- it tracks which registered editor
  // currently has focus on its own (TLazSynMultiEditPlugin), so this is the
  // only wiring a new tab's editor needs for Ctrl+Space completion to work.
  MainForm.Completion.AddEditor(Result);

  Result.Parent:=MainForm.ScrPanel;
end;

////////////////////////////////////////////////////////////////////////////////
function TInstHandler.GetSyn(Ind : Integer) : TSynEdit;
begin
  Result:=TSynEdit(SynList.Objects[Ind]);
end;

////////////////////////////////////////////////////////////////////////////////
function TInstHandler.GetExec(Ind : Integer) : TExecutor;
begin
  Result:=ExecList[Ind];
end;

////////////////////////////////////////////////////////////////////////////////
procedure TInstHandler.SwitchTo(Ind : Integer);
begin
  Syn[Ind].Visible:=True;
  if (Cur>-1)and(Cur<>Ind) then
    Syn[Cur].Visible:=False;

  MainForm.TabCtrl.TabIndex:=Ind;
  Cur:=Ind;

  if MainForm.Visible then
    MainForm.ActiveControl:=Syn[Ind];
end;

////////////////////////////////////////////////////////////////////////////////
function TInstHandler.Count : Integer;
begin
  Result:=ExecList.Count;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TInstHandler.New;
var
  ExecObj : TExecutor;
begin
  SynList.AddObject('',CreateSyn);

  ExecObj:=TExecutor.Create(MainForm.Handle);
  ExecList.Add(ExecObj);

  Inc(NewCnt);
  MainForm.TabCtrl.Tabs.Add('new'+IntToStr(NewCnt));
  ExecObj.Parser.ScriptName:='new'+IntToStr(NewCnt);   // port addition (LOGFILE's "script" field)
  ExecObj.Parser.SearchPath:=EditorSearchPath;          // port addition (search folders)
  SwitchTo(Count-1);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TInstHandler.Open;
var
  OpenDiag : TOpenDialog;
  FN       : String;
begin
  OpenDiag:=TOpenDialog.Create(MainForm);
  OpenDiag.DefaultExt:='txt';
  OpenDiag.Filter:='Scripts (*.txt; *.euo)|*.txt; *.euo|All Files (*.*)|*.*';
  OpenDiag.Options:=[ofFileMustExist,ofEnableSizing];
  OpenDiag.Title:='Open Script';
  FN:='';
  if OpenDiag.Execute then FN:=OpenDiag.FileName;
  OpenDiag.Free;
  if FN='' then Exit;

  Reopen(FN);
end;

////////////////////////////////////////////////////////////////////////////////
function TInstHandler.Reopen(FN : String) : Boolean;
var
  SynEdit : TSynEdit;
  ExecObj : TExecutor;
  Cnt     : Integer;
begin
  Result:=False;
  if not FileExists(FN) then Exit;
  Result:=True;

  SynEdit:=CreateSyn;
  SynEdit.Lines.Text:=LoadScriptFileAsUTF8(FN);
  SynList.AddObject(FN,SynEdit);
  LoadWatches(SynEdit,FN);   // port addition: the file's watches

  ExecObj:=TExecutor.Create(MainForm.Handle);
  ExecList.Add(ExecObj);

  MainForm.TabCtrl.Tabs.Add(ExtractFileName(FN));
  ExecObj.Parser.ScriptName:=ExtractFileName(FN);   // port addition (LOGFILE's "script" field)
  ExecObj.Parser.SearchPath:=EditorSearchPath;       // port addition (search folders)
  SwitchTo(Count-1);

  if (Count<3)and(SynList[0]='')and not Syn[0].Modified then
  begin
    Cur:=0;
    Close;
  end;

  ReopenList.Text:=Reg.ReadString('Reopen');
  Cnt:=ReopenList.IndexOf(FN);
  if Cnt>=0 then
    ReopenList.Delete(Cnt);
  ReopenList.Insert(0,FN);
  while ReopenList.Count>ReopenNr do
    ReopenList.Delete(ReopenNr);
  Reg.WriteString('Reopen',ReopenList.Text);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TInstHandler.BuildReopenMenu(Parent : TMenuItem);
var
  Cnt : Integer;
  MI  : TMenuItem;
begin
  while Parent.Count>0 do
    Parent.Items[0].Free;
  ReopenList.Text:=Reg.ReadString('Reopen');
  for Cnt:=0 to ReopenList.Count-1 do
  begin
    MI:=TMenuItem.Create(Parent);
    MI.OnClick:=ReopenHandler;
    MI.Caption:='&'+IntToStr(Cnt+1)+' '+ReopenList[Cnt];
    MI.Tag:=73590+Cnt;
    Parent.Add(MI);
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TInstHandler.ReopenHandler(Sender : TObject);
begin
  IH.Reopen(ReopenList[TMenuItem(Sender).Tag-73590]);
end;

////////////////////////////////////////////////////////////////////////////////
function TInstHandler.Save : Boolean;
begin
  if SynList[Cur]='' then
  begin
    Result:=SaveAs;
    Exit;
  end;
  Syn[Cur].Lines.SaveToFile(SynList[Cur]);
  Syn[Cur].Modified:=False;
  Result:=True;
end;

////////////////////////////////////////////////////////////////////////////////
function TInstHandler.SaveAs : Boolean;
var
  SaveDiag : TSaveDialog;
  FN       : String;
begin
  SaveDiag:=TSaveDialog.Create(MainForm);
  SaveDiag.DefaultExt:='txt';
  SaveDiag.Filter:='Scripts (*.txt)|*.txt;*.euo|All Files (*.*)|*.*';
  SaveDiag.Options:=[ofPathMustExist,ofEnableSizing];
  SaveDiag.Title:='Save '+MainForm.TabCtrl.Tabs[Cur]+' As';
  FN:='';
  if SaveDiag.Execute then FN:=SaveDiag.FileName;
  SaveDiag.Free;

  Result:=FN<>'';
  if FN='' then Exit;

  Syn[Cur].Lines.SaveToFile(FN);
  Syn[Cur].Modified:=False;
  SynList[Cur]:=FN;
  SaveWatches(Syn[Cur],FN);   // port addition: the tab's watches go with the new name
  MainForm.TabCtrl.Tabs[Cur]:=ExtractFileName(FN);
  Exec[Cur].Parser.ScriptName:=ExtractFileName(FN);   // port addition (LOGFILE's "script" field)
end;

////////////////////////////////////////////////////////////////////////////////
procedure TInstHandler.SaveAll;
var
  Cnt     : Integer;
begin
  for Cnt:=Count-1 downto 0 do
  begin
    Cur:=Cnt;
    if not CSyn.Modified then Continue;
    if not Save then Break;
  end;
  Cur:=MainForm.TabCtrl.TabIndex;
end;

////////////////////////////////////////////////////////////////////////////////
function TInstHandler.Close : Boolean;
var
  OldCur : Integer;
begin
  Result:=False;
  if Syn[Cur].Modified then
  case MessageDlg('Save changes to '+MainForm.TabCtrl.Tabs[Cur]+'?',
    mtConfirmation, [mbYes,mbNo,mbCancel], 0) of
    mrYes : if not Save then Exit;
    mrCancel : Exit;
  end;
  Result:=True;

  if Cur=MainForm.TabCtrl.TabIndex then
  begin
    OldCur:=Cur;
    if Cur>0 then SwitchTo(Cur-1)
    else if Count<2 then New
    else SwitchTo(1);
    Cur:=OldCur;
  end;

  Exec[Cur].Free;
  ExecList.Delete(Cur);
  Syn[Cur].Free;
  SynList.Delete(Cur);
  MainForm.TabCtrl.Tabs.Delete(Cur);

  Cur:=MainForm.TabCtrl.TabIndex;
end;

////////////////////////////////////////////////////////////////////////////////
function TInstHandler.CloseAll : Boolean;
var
  Cnt     : Integer;
begin
  // Fixed: the original computed Result as "Cnt<0" after the loop, relying on
  // the for-downto loop variable landing on -1 once it runs to completion
  // without a Break. Confirmed via a standalone test: FPC leaves Cnt at 0 (the
  // last in-range value), not -1, after a normal (non-Break) exit from
  // "for Cnt:=N downto 0 do" -- a genuine Delphi/FPC codegen difference, not a
  // logic bug in the original. Under FPC this made CloseAll always return
  // False even when every tab closed successfully, which made
  // FormCloseQuery's CanClose always False -- the window could never close.
  // Rewritten with an explicit flag expressing the same intent ("were all
  // tabs closed without the user cancelling") without depending on loop-
  // variable-after-completion behavior at all.
  Result:=True;
  for Cnt:=Count-1 downto 0 do
  begin
    Cur:=Cnt;
    if not Close then
    begin
      Result:=False;
      Break;
    end;
  end;
  Cur:=MainForm.TabCtrl.TabIndex;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TInstHandler.SaveWatchesOf(Ed : TSynEdit);
var
  Ind : Integer;
begin
  Ind:=SynList.IndexOfObject(Ed);
  if Ind<0 then Exit;
  SaveWatches(Ed,SynList[Ind]);   // does nothing for an unsaved tab ('')
end;

////////////////////////////////////////////////////////////////////////////////
function CSyn : TSynEdit;
begin
  Result:=IH.Syn[IH.Cur];
end;

////////////////////////////////////////////////////////////////////////////////
function CFN : String;
begin
  Result:=IH.SynList[IH.Cur];
end;

////////////////////////////////////////////////////////////////////////////////
// Edit > Go Back: undoes the last jump in Ed (JumpTo: a Ctrl+click, see SynMouseUp, or the outline).
procedure JumpBack(Ed : TSynEdit);
var
  H : TJumpHistory;
  J : TJumpPos;
begin
  H:=JumpHistoryOf(Ed);
  if Length(H.Stack)=0 then Exit;
  J:=H.Stack[High(H.Stack)];
  SetLength(H.Stack,Length(H.Stack)-1);

  if J.Caret.Y>Ed.Lines.Count then J.Caret:=Point(1,Ed.Lines.Count);
  if J.Caret.Y<1 then J.Caret:=Point(1,1);
  Ed.LogicalCaretXY:=J.Caret;
  Ed.TopLine:=J.TopLine;
  if Ed.CanFocus then Ed.SetFocus;
end;

////////////////////////////////////////////////////////////////////////////////
function CExec : TExecutor;
begin
  Result:=IH.Exec[IH.Cur];
end;

////////////////////////////////////////////////////////////////////////////////
end.
