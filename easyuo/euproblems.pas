unit euproblems;

{
  Port addition (docs\editor-check-analysis.md): the script checker inside the editor. The checker
  EUOCli's "check" runs (parser\EuoLint.pas, set up by parser\EuoLintHost.pas) runs on the tab's text,
  and its findings show four ways: a waved orange underline with a hover hint, an icon in the gutter on
  each line with a warning, the Problems list in the bottom panel (this unit's list), and the count in
  the status bar (StatusText). MainForm (main.pas) gives the view a parent panel, calls Poll from its
  100 ms timer and puts StatusText in the status bar. Nothing here runs a script, and Start never asks:
  the check only informs.

  - When: the text is checked once its ChangeStamp has stayed the same for CheckQuietPolls polls (half a
    second after typing stops, as the outline and the Watches panel wait), and at once for a tab with no
    current result: a tab switched to, a file just opened, new search folders. CheckWhileTyping off
    (Edit > Check While Typing) checks nothing by itself; CheckNow (Edit > Check Script, Ctrl+F9) always
    checks. The check reads the editor's Text, the text Start gives the interpreter, so its line numbers
    are the editor's and its byte columns SynEdit's logical columns. It runs on the GUI thread: with the
    jump lookups collected once (EuoJumpTarget.EuoCollectJumpNames) a 6,400-line script checks in ~80 ms.
  - One checker for the session, made from the first interpreter polled (EuoNewLinter: the names are the
    same for every tab). CurPath is #CurPath, the folder of EasyUOReforged.exe; SearchPath the editor's
    Tools > Search Folders list, which every tab's interpreter gets too. So missing-call-file says what
    CALL will do in a run.
  - Each editor's result is in a TEuoProblemsState the editor owns (as the Watches panel's state), so it
    goes with the tab. It follows edits at once, in all four displays: a finding on a line deleted, or on a
    line whose text changed, is dropped; the others move with the text. It learns of edits from the
    text buffer's own line notifications (senrLineCount / senrLineChange, registered on the editor's
    viewed buffer as SynEdit registers its own, through TSynEditFriend as it is protected; the line is
    read back from TextBuffer, which Ed.Text reads too), not from the markup's DoTextChanged: SynEdit skips that while an editor
    waits for its first size (every windowless editor, in the tests too) and, in a paint lock, widens it
    to "the rest of the text". The buffer sends them in order, index and count exact
    (synedittextbuffer.pp, SendNotification). TCustomSynEdit.Destroy frees the buffer, the mark list and
    the markup manager before its owned components, so the state touches none of them once the editor is
    destroying.
  - The underline (TEuoProblemMarkup) is a SynEdit markup, as eufind.pas's highlight: warnings only. A
    finding with a column whose text there is its Word (case does not matter) underlines that word;
    any other, the line from its first to its last non-blank character. In logical columns, the way
    SynEdit's own TSynEditMarkupHighlightMatches works. Notes (about the whole script) are never
    underlined and have no icon: they are in the list (grey, last) and in the count only.
  - The gutter icon: one TSynEditMark per line with a warning, from MarkImages (the main form's image
    list, MarkImageIndex = mainicons.ProblemIconIndex), never a bookmark. A click on the gutter still
    toggles a breakpoint (insthandler.pas's handler ignores the mark).
  - The hint: EditorShowHint is every editor's OnShowHint. Over an underline it gives that finding's
    message and its hint line; over the gutter of a line, every warning of the line. SynEdit keeps no
    hint of its own, and LCL asks again after an empty one (application.inc, HideHint clears
    FHintControl), so an empty answer elsewhere is enough. CursorRect is the underline (or the gutter row),
    so moving off it asks again. Each hint stays as long as LCL keeps a control's own hint of that length
    (SetHint): LCL's own timing saw only the editor's empty Hint, and took the text away after 2.5 s.
  - The list: columns Line, Rule, Message, updated in place as the Watches panel's. Its rows are copies of
    the findings, made each time they are built (at each poll): an edit frees the state's TEuoProblem of a
    dropped finding at once, and the list can paint before the next poll (a key waiting in the queue goes
    before the WM_PAINT the last rebuild asked for), so nothing the list reads points into the state. Its
    custom draw is called from the parent's window procedure, outside LCL's exception handler: Windows
    swallows the first exception there and ends the process at the next (0xC000041D), with no message.
    Notes, "Nothing found" and "Not checked" (CheckWhileTyping off and no Check Script yet) are grey. A
    double click or Enter jumps to the line (OnJump: JumpTo, so Edit > Go Back returns). Right-click:
    Check Now, Copy (the row as EUOCli check prints it, with the line the list shows) and Copy All
    (exactly what EUOCli check prints for the editor's text: checked again first when the text changed
    since).
  - The count: EuoLintSummary of the findings still standing ("2 warnings, 1 note", "nothing found"); ''
    for an empty script or one not checked.
}

{$mode delphi}{$H+}

interface

uses
  Classes, SysUtils, Types, Contnrs, Controls, ComCtrls, Menus, Graphics, Forms, LCLType, ImgList,
  SynEdit, SynEditTypes, SynEditMiscClasses, SynEditMarkup, SynEditMarks, LazSynEditText,
  EuoInterpreter, EuoLint;

type
  TEuoRanges = array of TPoint;   // underlines of one line: [X, Y) in byte columns, sorted, apart

  TEuoProblemsJump = procedure(Ed : TSynEdit; Line : Integer) of object;

  TEuoProblemsState = class;

  // The waved underline of one editor's warnings. The editor's markup manager owns it.
  TEuoProblemMarkup = class(TSynEditMarkup)
  private
    FState  : TEuoProblemsState;
    FRow    : Integer;
    FRanges : TEuoRanges;
  public
    constructor Create(ASynEdit : TSynEditBase; AState : TEuoProblemsState);
    procedure PrepareMarkupForRow(aRow : Integer); override;
    function  GetMarkupAttributeAtRowCol(const aRow : Integer; const aStartCol : TLazSynDisplayTokenBound;
                const AnRtlInfo : TLazSynDisplayRtlInfo) : TSynSelectedColor; override;
    procedure GetNextMarkupColAfterRowCol(const aRow : Integer; const aStartCol : TLazSynDisplayTokenBound;
                const AnRtlInfo : TLazSynDisplayRtlInfo; out ANextPhys, ANextLog : Integer); override;
  end;

  // A finding the editor shows.
  TEuoProblem = class(TObject)
  public
    Finding  : TEuoFinding;   // belongs to the state's Res; its Line follows the edits
    Text     : String;        // its line's text when it was checked
    StartCol : Integer;       // its underline, [StartCol, EndCol) in byte columns; 0 when none
    EndCol   : Integer;
  end;

  // One editor's findings. Owned by the editor.
  TEuoProblemsState = class(TSynEditFriend)
  private
    procedure LineCountChanged(Sender : TSynEditStrings; aIndex, aCount : Integer);
    procedure LineTextChanged(Sender : TSynEditStrings; aIndex, aCount : Integer);
    function  Alive : Boolean;
    function  WarningCount : Integer;
    procedure LineSigs(Sigs : TStringList);
    procedure InvalidateChanged(OldSigs : TStringList);
  public
    Res          : TEuoLintResult;   // the last check's result; nil when not checked
    Items        : TObjectList;      // TEuoProblem: Res's findings still standing; warnings by line, then notes
    Stamp        : Int64;            // the ChangeStamp Res was checked on; -1 none
    SeenStamp    : Int64;            // the last ChangeStamp Poll saw
    Quiet        : Integer;          // polls since SeenStamp changed
    Folders      : Integer;          // the search folder generation Res was checked with
    Version      : Cardinal;         // changes whenever Items does
    MarksVersion : Cardinal;         // the Version the gutter marks show
    Markup       : TEuoProblemMarkup;
    Marks        : TList;            // our TSynEditMarks, in the editor's mark list
    constructor Create(AOwner : TComponent); override;
    destructor  Destroy; override;
    function    Item(Index : Integer) : TEuoProblem;
    // Takes ARes; Lines are the lines it was checked on.
    procedure   SetResult(ARes : TEuoLintResult; Lines : TStrings);
    procedure   ClearResult;
    function    Ranges(Line : Integer) : TEuoRanges;
    function    Warnings : Integer;
    function    Notes : Integer;
  end;

  TEuoProblemRowKind = (prkWarning, prkNote, prkGrey);

  TEuoProblemsView = class(TComponent)
  private
    FList           : TListView;
    FMenu           : TPopupMenu;
    FCheckItem, FCopyItem, FCopyAllItem : TMenuItem;
    FEd             : TSynEdit;
    FInterp         : TEuoInterpreter;
    FShown          : String;
    FLinter         : TEuoLinter;
    FCheckWhileTyping : Boolean;
    FSearchPath     : String;
    FFolders        : Integer;
    FCurPath        : String;
    FMarkImages     : TCustomImageList;
    FMarkImageIndex : Integer;
    FOnJump         : TEuoProblemsJump;
    FRows           : TObjectList; // the rows' findings, copied (see the header); nil for the grey row
    FGrey           : String;     // the grey row's text, when there is one
    FRowsSig        : String;     // what the rows were built from
    procedure SetEditor(Ed : TSynEdit);
    procedure SetSearchPath(const Value : String);
    function  State : TEuoProblemsState;
    function  NeedsCheck(St : TEuoProblemsState) : Boolean;
    procedure DoCheck(St : TEuoProblemsState);
    procedure SyncMarks(Ed : TSynEdit; St : TEuoProblemsState);
    procedure ShowRows;
    function  RowsSig : String;
    function  SelectedRow : Integer;
    function  FindingText(F : TEuoFinding) : String;
    procedure ListDrawItem(Sender : TCustomListView; Item : TListItem;
                AState : TCustomDrawState; var DefaultDraw : Boolean);
    procedure ListDrawSubItem(Sender : TCustomListView; Item : TListItem; SubItem : Integer;
                AState : TCustomDrawState; var DefaultDraw : Boolean);
    procedure ListShowHint(Sender : TObject; HintInfo : PHintInfo);
    procedure ListKeyDown(Sender : TObject; var Key : Word; Shift : TShiftState);
    procedure ListDblClick(Sender : TObject);
    procedure ListResize(Sender : TObject);
    procedure MenuPopup(Sender : TObject);
    procedure CheckClick(Sender : TObject);
    procedure CopyClick(Sender : TObject);
    procedure CopyAllClick(Sender : TObject);
  protected
    procedure Notification(AComponent : TComponent; Operation : TOperation); override;
  public
    constructor Create(AOwner : TComponent; AParent : TWinControl); reintroduce;
    destructor  Destroy; override;
    // From the timer: follows Ed's text (see the header). Interp is the tab's interpreter, only asked
    // for its names; Shown is the script's name in Copy and Copy All.
    procedure Poll(Ed : TSynEdit; Interp : TEuoInterpreter; const Shown : String);
    // Checks Ed's text now, whatever CheckWhileTyping says.
    procedure CheckNow(Ed : TSynEdit; Interp : TEuoInterpreter; const Shown : String);
    // Forgets Ed's findings (CheckWhileTyping switched off).
    procedure Clear(Ed : TSynEdit);
    // The status bar's count for Ed (see the header).
    function  StatusText(Ed : TSynEdit) : String;
    // What the hint says at Line (1-based), byte column Col: the warnings underlined there; Col 0 is
    // the gutter, every warning of the line. '' for none.
    function  HintAt(Ed : TSynEdit; Line, Col : Integer) : String;
    // The underlines the markup draws on Line.
    function  UnderlineRanges(Ed : TSynEdit; Line : Integer) : TEuoRanges;
    // The rows (see the header).
    function  RowCount : Integer;
    function  RowKind(Row : Integer) : TEuoProblemRowKind;
    function  RowIsGrey(Row : Integer) : Boolean;
    function  RowLine(Row : Integer) : Integer;     // 0 for a note and the grey row
    function  RowRule(Row : Integer) : String;
    function  RowMessage(Row : Integer) : String;   // the grey row's text for it
    function  RowHint(Row : Integer) : String;
    function  RowCopyText(Row : Integer) : String;
    procedure JumpToRow(Row : Integer);
    // What EUOCli check prints for the editor's text (checked again first if it changed).
    function  AllText : String;
    // Every editor's OnShowHint.
    procedure EditorShowHint(Sender : TObject; HintInfo : PHintInfo);
    property  CheckWhileTyping : Boolean read FCheckWhileTyping write FCheckWhileTyping;
    property  SearchPath : String read FSearchPath write SetSearchPath;
    property  CurPath : String read FCurPath write FCurPath;
    property  MarkImages : TCustomImageList read FMarkImages write FMarkImages;
    property  MarkImageIndex : Integer read FMarkImageIndex write FMarkImageIndex;
    property  OnJump : TEuoProblemsJump read FOnJump write FOnJump;
    property  List : TListView read FList;
    property  Editor : TSynEdit read FEd;
  end;

// Ed's findings; made on first use when Make, else nil when there are none yet.
function ProblemsStateOf(Ed : TSynEdit; Make : Boolean = True) : TEuoProblemsState;

const
  CheckQuietPolls       = 5;          // polls (100 ms each) the text stays the same before a check
  ProblemUnderlineColor = $00007FFF;  // the icon's orange, RGB(255,127,0)
  NothingFoundText      = 'Nothing found';
  NotCheckedText        = 'Not checked: Edit > Check Script (Ctrl+F9)';

implementation

uses
  Math, Clipbrd, EuoLintHost;

////////////////////////////////////////////////////////////////////////////////
function ProblemsStateOf(Ed : TSynEdit; Make : Boolean) : TEuoProblemsState;
var
  Cnt : Integer;
begin
  Result:=nil;
  if Ed=nil then Exit;
  for Cnt:=0 to Ed.ComponentCount-1 do
    if Ed.Components[Cnt] is TEuoProblemsState then
  begin
    Result:=TEuoProblemsState(Ed.Components[Cnt]);
    Exit;
  end;
  if Make then Result:=TEuoProblemsState.Create(Ed);
end;

////////////////////////////////////////////////////////////////////////////////
// A copy of F for the list's rows (see the header).
function CopyFinding(F : TEuoFinding) : TEuoFinding;
begin
  Result:=TEuoFinding.Create;
  Result.Rule:=F.Rule;
  Result.Severity:=F.Severity;
  Result.Line:=F.Line;
  Result.Column:=F.Column;
  Result.Word:=F.Word;
  Result.Message:=F.Message;
  Result.Hint:=F.Hint;
  Result.Seq:=F.Seq;
end;

////////////////////////////////////////////////////////////////////////////////
// The underline of P (see the header): its Word where its column has it, else the line's text
// without the blanks around it.
procedure SetUnderline(P : TEuoProblem);
var
  F    : TEuoFinding;
  i, j : Integer;
begin
  P.StartCol:=0;
  P.EndCol:=0;
  F:=P.Finding;
  if (F.Severity<>lsWarning) or (F.Line<=0) then Exit;
  if (F.Column>0) and (F.Word<>'') and
     (CompareText(Copy(P.Text,F.Column,Length(F.Word)),F.Word)=0) then
  begin
    P.StartCol:=F.Column;
    P.EndCol:=F.Column+Length(F.Word);
    Exit;
  end;
  i:=1;
  while (i<=Length(P.Text)) and (P.Text[i] in [' ',#9]) do Inc(i);
  j:=Length(P.Text);
  while (j>=i) and (P.Text[j] in [' ',#9]) do Dec(j);
  if j<i then Exit;
  P.StartCol:=i;
  P.EndCol:=j+1;
end;

////////////////////////////////////////////////////////////////////////////////
/// TEuoProblemMarkup //////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////

constructor TEuoProblemMarkup.Create(ASynEdit : TSynEditBase; AState : TEuoProblemsState);
begin
  inherited Create(ASynEdit);
  FState:=AState;
  FRow:=-1;
  MarkupInfo.Background:=clNone;
  MarkupInfo.Foreground:=clNone;
  MarkupInfo.FrameColor:=ProblemUnderlineColor;
  MarkupInfo.FrameStyle:=slsWaved;
  MarkupInfo.FrameEdges:=sfeBottom;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemMarkup.PrepareMarkupForRow(aRow : Integer);
begin
  inherited PrepareMarkupForRow(aRow);
  FRow:=aRow;
  FRanges:=FState.Ranges(aRow);
end;

////////////////////////////////////////////////////////////////////////////////
function TEuoProblemMarkup.GetMarkupAttributeAtRowCol(const aRow : Integer;
  const aStartCol : TLazSynDisplayTokenBound; const AnRtlInfo : TLazSynDisplayRtlInfo) : TSynSelectedColor;
var
  i, C : Integer;
begin
  Result:=nil;
  if aRow<>FRow then Exit;
  C:=aStartCol.Logical;
  for i:=0 to High(FRanges) do
    if (C>=FRanges[i].X) and (C<FRanges[i].Y) then
    begin
      MarkupInfo.SetFrameBoundsLog(FRanges[i].X,FRanges[i].Y);
      Result:=MarkupInfo;
      Exit;
    end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemMarkup.GetNextMarkupColAfterRowCol(const aRow : Integer;
  const aStartCol : TLazSynDisplayTokenBound; const AnRtlInfo : TLazSynDisplayRtlInfo;
  out ANextPhys, ANextLog : Integer);
var
  i, C : Integer;
begin
  ANextPhys:=-1;
  ANextLog:=-1;
  if aRow<>FRow then Exit;
  C:=aStartCol.Logical;
  for i:=0 to High(FRanges) do
  begin
    if FRanges[i].X>C then
    begin
      ANextLog:=FRanges[i].X;
      Exit;
    end;
    if FRanges[i].Y>C then
    begin
      ANextLog:=FRanges[i].Y;
      Exit;
    end;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
/// TEuoProblemsState //////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////

constructor TEuoProblemsState.Create(AOwner : TComponent);
begin
  inherited Create(AOwner);
  FriendEdit:=AOwner as TSynEditBase;
  Items:=TObjectList.Create(True);
  Marks:=TList.Create;
  Res:=nil;
  Stamp:=-1;
  SeenStamp:=-1;
  Quiet:=0;
  Folders:=-1;
  Version:=0;
  MarksVersion:=0;
  ViewedTextBuffer.AddChangeHandler(senrLineCount,LineCountChanged);
  ViewedTextBuffer.AddChangeHandler(senrLineChange,LineTextChanged);
  Markup:=TEuoProblemMarkup.Create(FriendEdit,Self);
  TCustomSynEdit(FriendEdit).MarkupManager.AddMarkUp(Markup);
end;

////////////////////////////////////////////////////////////////////////////////
// While the editor is being destroyed its buffer, marks and markup manager are already gone
// (see the header): only what is the state's own is freed then.
destructor TEuoProblemsState.Destroy;
var
  Cnt : Integer;
begin
  if Alive then
  begin
    ViewedTextBuffer.RemoveChangeHandler(senrLineCount,LineCountChanged);
    ViewedTextBuffer.RemoveChangeHandler(senrLineChange,LineTextChanged);
    for Cnt:=Marks.Count-1 downto 0 do
      TSynEditMark(Marks[Cnt]).Free;
    TCustomSynEdit(FriendEdit).MarkupManager.RemoveMarkUp(Markup);
    Markup.Free;
  end;
  Marks.Free;
  Items.Free;
  Res.Free;
  inherited Destroy;
end;

////////////////////////////////////////////////////////////////////////////////
function TEuoProblemsState.Alive : Boolean;
begin
  Result:=(FriendEdit<>nil) and not (csDestroying in FriendEdit.ComponentState);
end;

////////////////////////////////////////////////////////////////////////////////
function TEuoProblemsState.Item(Index : Integer) : TEuoProblem;
begin
  Result:=TEuoProblem(Items[Index]);
end;

////////////////////////////////////////////////////////////////////////////////
// The warnings come first in Items: how many there are.
function TEuoProblemsState.WarningCount : Integer;
begin
  Result:=Items.Count;
  while (Result>0) and (Item(Result-1).Finding.Severity<>lsWarning) do Dec(Result);
end;

////////////////////////////////////////////////////////////////////////////////
function TEuoProblemsState.Warnings : Integer;
begin
  Result:=WarningCount;
end;

////////////////////////////////////////////////////////////////////////////////
function TEuoProblemsState.Notes : Integer;
begin
  Result:=Items.Count-WarningCount;
end;

////////////////////////////////////////////////////////////////////////////////
// The warnings stay sorted by line: the check sorts them, and an edit moves every finding below it
// by the same count.
function TEuoProblemsState.Ranges(Line : Integer) : TEuoRanges;
var
  Lo, Hi, Mid, i, N : Integer;
  P                 : TEuoProblem;
  T                 : TPoint;
begin
  Result:=nil;
  Lo:=0;
  Hi:=WarningCount;
  while Lo<Hi do
  begin
    Mid:=(Lo+Hi) div 2;
    if Item(Mid).Finding.Line<Line then Lo:=Mid+1 else Hi:=Mid;
  end;
  N:=0;
  i:=Lo;
  while (i<Items.Count) and (Item(i).Finding.Severity=lsWarning) and (Item(i).Finding.Line=Line) do
  begin
    P:=Item(i);
    Inc(i);
    if P.StartCol<=0 then Continue;
    SetLength(Result,N+1);
    Result[N]:=Point(P.StartCol,P.EndCol);
    Inc(N);
  end;
  // sorted by start, overlapping ones merged
  for i:=1 to N-1 do
  begin
    T:=Result[i];
    Hi:=i-1;
    while (Hi>=0) and (Result[Hi].X>T.X) do
    begin
      Result[Hi+1]:=Result[Hi];
      Dec(Hi);
    end;
    Result[Hi+1]:=T;
  end;
  if N<2 then Exit;
  Hi:=0;
  for i:=1 to N-1 do
    if Result[i].X<=Result[Hi].Y then
    begin
      if Result[i].Y>Result[Hi].Y then Result[Hi].Y:=Result[i].Y;
    end
    else begin
      Inc(Hi);
      Result[Hi]:=Result[i];
    end;
  SetLength(Result,Hi+1);
end;

////////////////////////////////////////////////////////////////////////////////
// One string per line with an underline: its number and its ranges, so two lists of them tell
// which lines draw differently.
procedure TEuoProblemsState.LineSigs(Sigs : TStringList);
var
  i, Line, k : Integer;
  R          : TEuoRanges;
  S          : String;
begin
  Sigs.Clear;
  Sigs.Sorted:=True;
  Sigs.Duplicates:=dupIgnore;
  Line:=0;
  for i:=0 to WarningCount-1 do
  begin
    if Item(i).Finding.Line=Line then Continue;
    Line:=Item(i).Finding.Line;
    R:=Ranges(Line);
    S:=IntToStr(Line)+':';
    for k:=0 to High(R) do S:=S+IntToStr(R[k].X)+'-'+IntToStr(R[k].Y)+',';
    Sigs.AddObject(S,TObject(PtrInt(Line)));
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Repaints the lines whose underlines differ from OldSigs (LineSigs before the change).
procedure TEuoProblemsState.InvalidateChanged(OldSigs : TStringList);
var
  NewSigs : TStringList;
  i, j    : Integer;
begin
  if not Alive then Exit;
  NewSigs:=TStringList.Create;
  try
    LineSigs(NewSigs);
    for i:=0 to OldSigs.Count-1 do
      if not NewSigs.Find(OldSigs[i],j) then
        TCustomSynEdit(FriendEdit).InvalidateLine(Integer(PtrInt(OldSigs.Objects[i])));
    for i:=0 to NewSigs.Count-1 do
      if not OldSigs.Find(NewSigs[i],j) then
        TCustomSynEdit(FriendEdit).InvalidateLine(Integer(PtrInt(NewSigs.Objects[i])));
  finally
    NewSigs.Free;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsState.SetResult(ARes : TEuoLintResult; Lines : TStrings);
var
  OldSigs : TStringList;
  i, Pass : Integer;
  F       : TEuoFinding;
  P       : TEuoProblem;
begin
  OldSigs:=TStringList.Create;
  try
    LineSigs(OldSigs);
    Items.Clear;
    Res.Free;
    Res:=ARes;
    // warnings first, in the result's order (by line, then column), then the notes
    for Pass:=0 to 1 do
      for i:=0 to Res.Count-1 do
      begin
        F:=Res[i];
        if (F.Severity=lsWarning)<>(Pass=0) then Continue;
        P:=TEuoProblem.Create;
        P.Finding:=F;
        P.Text:='';
        if (Lines<>nil) and (F.Line>0) and (F.Line<=Lines.Count) then P.Text:=Lines[F.Line-1];
        SetUnderline(P);
        Items.Add(P);
      end;
    Inc(Version);
    InvalidateChanged(OldSigs);
  finally
    OldSigs.Free;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsState.ClearResult;
var
  OldSigs : TStringList;
begin
  OldSigs:=TStringList.Create;
  try
    LineSigs(OldSigs);
    Items.Clear;
    FreeAndNil(Res);
    Stamp:=-1;
    SeenStamp:=-1;
    Quiet:=0;
    Inc(Version);
    InvalidateChanged(OldSigs);
  finally
    OldSigs.Free;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Lines inserted (aCount>0) or deleted (aCount<0) at aIndex (0-based): findings below move, findings
// on deleted lines go. SynEdit repaints the lines below itself.
procedure TEuoProblemsState.LineCountChanged(Sender : TSynEditStrings; aIndex, aCount : Integer);
var
  i, Idx  : Integer;
  F       : TEuoFinding;
  Changed : Boolean;
begin
  if not Alive or (aCount=0) then Exit;
  Changed:=False;
  for i:=Items.Count-1 downto 0 do
  begin
    F:=Item(i).Finding;
    if F.Line<=0 then Continue;
    Idx:=F.Line-1;
    if Idx<aIndex then Continue;
    if (aCount<0) and (Idx<aIndex-aCount) then Items.Delete(i)
    else Inc(F.Line,aCount);
    Changed:=True;
  end;
  if Changed then Inc(Version);
end;

////////////////////////////////////////////////////////////////////////////////
// aCount lines from aIndex (0-based) were written: a finding on one whose text is no longer the
// text it was checked on goes.
procedure TEuoProblemsState.LineTextChanged(Sender : TSynEditStrings; aIndex, aCount : Integer);
var
  i, Idx  : Integer;
  P       : TEuoProblem;
  Changed : Boolean;
begin
  if not Alive or (aCount<=0) then Exit;
  Changed:=False;
  for i:=Items.Count-1 downto 0 do
  begin
    P:=Item(i);
    if P.Finding.Line<=0 then Continue;
    Idx:=P.Finding.Line-1;
    if (Idx<aIndex) or (Idx>=aIndex+aCount) then Continue;
    if (Idx<TextBuffer.Count) and (TextBuffer[Idx]=P.Text) then Continue;
    TCustomSynEdit(FriendEdit).InvalidateLine(P.Finding.Line);
    Items.Delete(i);
    Changed:=True;
  end;
  if Changed then Inc(Version);
end;

////////////////////////////////////////////////////////////////////////////////
/// TEuoProblemsView ///////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////

constructor TEuoProblemsView.Create(AOwner : TComponent; AParent : TWinControl);

  function AddItem(const Caption : String; Handler : TNotifyEvent) : TMenuItem;
  begin
    Result:=TMenuItem.Create(Self);
    Result.Caption:=Caption;
    Result.OnClick:=Handler;
    FMenu.Items.Add(Result);
  end;

var
  Col : TListColumn;
begin
  inherited Create(AOwner);
  FRows:=TObjectList.Create(True);
  FCheckWhileTyping:=True;
  FSearchPath:='';
  FFolders:=0;
  FCurPath:=ExtractFilePath(ParamStr(0));
  FMarkImageIndex:=-1;
  FRowsSig:='';

  FMenu:=TPopupMenu.Create(Self);
  FMenu.OnPopup:=MenuPopup;
  FCheckItem:=AddItem('Check &Now',CheckClick);
  AddItem('-',nil);
  FCopyItem:=AddItem('&Copy',CopyClick);
  FCopyAllItem:=AddItem('Copy &All',CopyAllClick);

  FList:=TListView.Create(Self);
  FList.Parent:=AParent;
  FList.Align:=alClient;
  FList.ViewStyle:=vsReport;
  FList.ReadOnly:=True;
  FList.RowSelect:=True;
  FList.HideSelection:=False;
  FList.ToolTips:=False;
  FList.ShowHint:=True;
  FList.PopupMenu:=FMenu;
  Col:=FList.Columns.Add;
  Col.Caption:='Line';
  Col.Width:=50;
  Col:=FList.Columns.Add;
  Col.Caption:='Rule';
  Col.Width:=130;
  Col:=FList.Columns.Add;
  Col.Caption:='Message';
  Col.Width:=300;
  FList.OnCustomDrawItem:=ListDrawItem;
  FList.OnCustomDrawSubItem:=ListDrawSubItem;
  FList.OnShowHint:=ListShowHint;
  FList.OnKeyDown:=ListKeyDown;
  FList.OnDblClick:=ListDblClick;
  FList.OnResize:=ListResize;
end;

////////////////////////////////////////////////////////////////////////////////
destructor TEuoProblemsView.Destroy;
begin
  SetEditor(nil);
  FLinter.Free;
  FRows.Free;
  inherited;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsView.Notification(AComponent : TComponent; Operation : TOperation);
begin
  inherited;
  if (Operation=opRemove) and (AComponent=FEd) then
  begin
    FEd:=nil;
    FRows.Clear;
    FGrey:='';
    FRowsSig:='';
    if not (csDestroying in ComponentState) then
      FList.Items.Clear;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsView.SetEditor(Ed : TSynEdit);
begin
  if Ed=FEd then Exit;
  if FEd<>nil then FEd.RemoveFreeNotification(Self);
  FEd:=Ed;
  if FEd<>nil then FEd.FreeNotification(Self);
  FRowsSig:='';
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsView.SetSearchPath(const Value : String);
begin
  if Value=FSearchPath then Exit;
  FSearchPath:=Value;
  Inc(FFolders);
end;

////////////////////////////////////////////////////////////////////////////////
function TEuoProblemsView.State : TEuoProblemsState;
begin
  Result:=ProblemsStateOf(FEd);
end;

////////////////////////////////////////////////////////////////////////////////
// No current result: never checked, checked with other search folders, or the text changed
// while the tab was not the one polled (Replace in all scripts).
function TEuoProblemsView.NeedsCheck(St : TEuoProblemsState) : Boolean;
begin
  Result:=(St.Res=nil) or (St.Folders<>FFolders) or (St.Stamp<>FEd.ChangeStamp);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsView.DoCheck(St : TEuoProblemsState);
var
  Lines : TStringList;
  Res   : TEuoLintResult;
begin
  if FEd=nil then Exit;
  if FLinter=nil then
  begin
    if FInterp=nil then Exit;
    FLinter:=EuoNewLinter(FInterp,FCurPath,FSearchPath,'');
  end;
  FLinter.CurPath:=FCurPath;
  FLinter.SearchPath:=FSearchPath;
  FLinter.SearchPathLast:='';
  // Set first: should the check raise, the timer does not try again until the next edit.
  St.Stamp:=FEd.ChangeStamp;
  St.SeenStamp:=St.Stamp;
  St.Quiet:=0;
  St.Folders:=FFolders;
  Lines:=TStringList.Create;
  Res:=TEuoLintResult.Create;
  try
    Lines.Text:=FEd.Text;   // the text Start gives the interpreter
    try
      FLinter.Check(Lines,Res);
    except
      St.SetResult(TEuoLintResult.Create,nil);
      raise;
    end;
    St.SetResult(Res,Lines);
    Res:=nil;
  finally
    Res.Free;
    Lines.Free;
  end;
  SyncMarks(FEd,St);
end;

////////////////////////////////////////////////////////////////////////////////
// One mark per line with a warning (see the header): the marks there are moved, new ones made,
// the rest freed.
procedure TEuoProblemsView.SyncMarks(Ed : TSynEdit; St : TEuoProblemsState);
var
  Lines   : array of Integer;
  i, N, L : Integer;
  M       : TSynEditMark;
begin
  Lines:=nil;
  N:=0;
  L:=0;
  for i:=0 to St.WarningCount-1 do
    if St.Item(i).Finding.Line<>L then
    begin
      L:=St.Item(i).Finding.Line;
      SetLength(Lines,N+1);
      Lines[N]:=L;
      Inc(N);
    end;
  for i:=0 to N-1 do
    if i<St.Marks.Count then
    begin
      M:=TSynEditMark(St.Marks[i]);
      if M.Line<>Lines[i] then M.Line:=Lines[i];
    end
    else begin
      M:=TSynEditMark.Create(Ed);
      M.Line:=Lines[i];
      M.Column:=1;
      M.ImageList:=FMarkImages;
      M.ImageIndex:=FMarkImageIndex;
      M.Visible:=True;
      Ed.Marks.Add(M);
      St.Marks.Add(M);
    end;
  while St.Marks.Count>N do
  begin
    TSynEditMark(St.Marks[St.Marks.Count-1]).Free;
    St.Marks.Delete(St.Marks.Count-1);
  end;
  St.MarksVersion:=St.Version;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsView.Poll(Ed : TSynEdit; Interp : TEuoInterpreter; const Shown : String);
var
  St : TEuoProblemsState;
  S  : Int64;
begin
  if Interp<>nil then FInterp:=Interp;
  FShown:=Shown;
  if Ed<>FEd then
  begin
    SetEditor(Ed);
    if FEd<>nil then
    begin
      St:=State;
      if FCheckWhileTyping and NeedsCheck(St) then DoCheck(St);
    end;
  end
  else if FEd<>nil then
  begin
    St:=State;
    if FCheckWhileTyping then
    begin
      S:=FEd.ChangeStamp;
      if (St.Res=nil) or (St.Folders<>FFolders) then DoCheck(St)
      else if S<>St.Stamp then
      begin
        if S<>St.SeenStamp then
        begin
          St.SeenStamp:=S;
          St.Quiet:=0;
        end
        else Inc(St.Quiet);
        if St.Quiet>=CheckQuietPolls then DoCheck(St);
      end;
    end;
  end;
  if FEd<>nil then
  begin
    St:=State;
    if St.MarksVersion<>St.Version then SyncMarks(FEd,St);
  end;
  ShowRows;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsView.CheckNow(Ed : TSynEdit; Interp : TEuoInterpreter; const Shown : String);
begin
  if Interp<>nil then FInterp:=Interp;
  FShown:=Shown;
  SetEditor(Ed);
  if FEd=nil then Exit;
  DoCheck(State);
  ShowRows;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsView.Clear(Ed : TSynEdit);
var
  St : TEuoProblemsState;
begin
  St:=ProblemsStateOf(Ed,False);
  if St=nil then Exit;
  St.ClearResult;
  SyncMarks(Ed,St);
  if Ed=FEd then ShowRows;
end;

////////////////////////////////////////////////////////////////////////////////
function TEuoProblemsView.StatusText(Ed : TSynEdit) : String;
var
  St : TEuoProblemsState;
begin
  Result:='';
  St:=ProblemsStateOf(Ed,False);
  if (St=nil) or (St.Res=nil) then Exit;
  if (Ed.Lines.Count=0) or ((Ed.Lines.Count=1) and (Trim(Ed.Lines[0])='')) then Exit;
  Result:=EuoLintSummary(St.Warnings,St.Notes);
end;

////////////////////////////////////////////////////////////////////////////////
function TEuoProblemsView.FindingText(F : TEuoFinding) : String;
begin
  Result:=F.Message;
  if F.Hint<>'' then Result:=Result+LineEnding+F.Hint;
end;

////////////////////////////////////////////////////////////////////////////////
function TEuoProblemsView.HintAt(Ed : TSynEdit; Line, Col : Integer) : String;
var
  St : TEuoProblemsState;
  i  : Integer;
  P  : TEuoProblem;
begin
  Result:='';
  St:=ProblemsStateOf(Ed,False);
  if St=nil then Exit;
  for i:=0 to St.WarningCount-1 do
  begin
    P:=St.Item(i);
    if P.Finding.Line<>Line then Continue;
    if (Col>0) and ((P.StartCol<=0) or (Col<P.StartCol) or (Col>=P.EndCol)) then Continue;
    if Result<>'' then Result:=Result+LineEnding;
    Result:=Result+FindingText(P.Finding);
  end;
end;

////////////////////////////////////////////////////////////////////////////////
function TEuoProblemsView.UnderlineRanges(Ed : TSynEdit; Line : Integer) : TEuoRanges;
var
  St : TEuoProblemsState;
begin
  Result:=nil;
  St:=ProblemsStateOf(Ed,False);
  if St<>nil then Result:=St.Ranges(Line);
end;

////////////////////////////////////////////////////////////////////////////////
// What the rows are made of: the editor, its result, and whether the grey "Not checked" row applies.
function TEuoProblemsView.RowsSig : String;
var
  St : TEuoProblemsState;
begin
  Result:='';
  if FEd=nil then Exit;
  St:=State;
  Result:=IntToHex(PtrUInt(FEd),16)+'/'+IntToStr(St.Version)+'/'+IntToStr(Ord(St.Res<>nil))+'/'+
    IntToStr(Ord(FCheckWhileTyping));
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsView.ShowRows;
var
  St          : TEuoProblemsState;
  Sig         : String;
  i           : Integer;
  Item        : TListItem;
  Cap, R, M   : String;
  Grow        : Boolean;
begin
  Sig:=RowsSig;
  if Sig=FRowsSig then Exit;
  FRowsSig:=Sig;

  FRows.Clear;
  FGrey:='';
  if FEd<>nil then
  begin
    St:=State;
    if St.Res=nil then
    begin
      if not FCheckWhileTyping then FGrey:=NotCheckedText;
    end
    else if St.Items.Count=0 then FGrey:=NothingFoundText;
    for i:=0 to St.Items.Count-1 do FRows.Add(CopyFinding(St.Item(i).Finding));
    if FGrey<>'' then FRows.Add(nil);
  end;

  Grow:=FList.Items.Count<>FRows.Count;
  if Grow then FList.Items.BeginUpdate;
  try
    while FList.Items.Count<FRows.Count do
    begin
      Item:=FList.Items.Add;
      Item.SubItems.Add('');
      Item.SubItems.Add('');
    end;
    while FList.Items.Count>FRows.Count do
      FList.Items.Delete(FList.Items.Count-1);
    for i:=0 to FRows.Count-1 do
    begin
      Item:=FList.Items[i];
      if RowLine(i)>0 then Cap:=IntToStr(RowLine(i)) else Cap:='';
      R:=RowRule(i);
      M:=RowMessage(i);
      if Item.Caption<>Cap then Item.Caption:=Cap;
      while Item.SubItems.Count<2 do Item.SubItems.Add('');
      if Item.SubItems[0]<>R then Item.SubItems[0]:=R;
      if Item.SubItems[1]<>M then Item.SubItems[1]:=M;
    end;
  finally
    if Grow then FList.Items.EndUpdate;
  end;
  FList.Invalidate;   // the grey rows' colours
end;

////////////////////////////////////////////////////////////////////////////////
function TEuoProblemsView.RowCount : Integer;
begin
  Result:=FRows.Count;
end;

function TEuoProblemsView.RowKind(Row : Integer) : TEuoProblemRowKind;
begin
  if FRows[Row]=nil then Result:=prkGrey
  else if TEuoFinding(FRows[Row]).Severity=lsWarning then Result:=prkWarning
  else Result:=prkNote;
end;

function TEuoProblemsView.RowIsGrey(Row : Integer) : Boolean;
begin
  Result:=RowKind(Row)<>prkWarning;
end;

function TEuoProblemsView.RowLine(Row : Integer) : Integer;
begin
  Result:=0;
  if RowKind(Row)=prkWarning then Result:=TEuoFinding(FRows[Row]).Line;
end;

function TEuoProblemsView.RowRule(Row : Integer) : String;
begin
  Result:='';
  if FRows[Row]<>nil then Result:=TEuoFinding(FRows[Row]).Rule;
end;

function TEuoProblemsView.RowMessage(Row : Integer) : String;
begin
  if FRows[Row]=nil then Result:=FGrey
  else Result:=TEuoFinding(FRows[Row]).Message;
end;

function TEuoProblemsView.RowHint(Row : Integer) : String;
begin
  if (Row<0) or (Row>=FRows.Count) then Result:=''
  else if FRows[Row]=nil then Result:=FGrey
  else Result:=FindingText(TEuoFinding(FRows[Row]));
end;

////////////////////////////////////////////////////////////////////////////////
function TEuoProblemsView.RowCopyText(Row : Integer) : String;
var
  L : TStringList;
begin
  Result:='';
  if (Row<0) or (Row>=FRows.Count) or (FRows[Row]=nil) then Exit;
  L:=TStringList.Create;
  try
    EuoFindingLines(FShown,TEuoFinding(FRows[Row]),L);
    Result:=TrimRight(L.Text);
  finally
    L.Free;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsView.JumpToRow(Row : Integer);
begin
  if (Row<0) or (Row>=FRows.Count) or (RowKind(Row)<>prkWarning) then Exit;
  if (FEd<>nil) and Assigned(FOnJump) then FOnJump(FEd,RowLine(Row));
end;

////////////////////////////////////////////////////////////////////////////////
function TEuoProblemsView.AllText : String;
var
  St : TEuoProblemsState;
  L  : TStringList;
begin
  Result:='';
  if FEd=nil then Exit;
  St:=State;
  if (St.Res=nil) or (St.Stamp<>FEd.ChangeStamp) or (St.Folders<>FFolders) then
  begin
    DoCheck(St);
    ShowRows;
  end;
  if St.Res=nil then Exit;
  L:=TStringList.Create;
  try
    EuoLintPlain(FShown,St.Res,L);
    Result:=L.Text;
  finally
    L.Free;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Over an underline: its findings; over the gutter: the line's (see the header).
// The hint's text, and how long it stays: LCL works that out from the control's own Hint, before it asks
// the control (application.inc, ShowHintWindow), so a hint given here would otherwise get the bare
// HintHidePause (2.5 s) whatever its length. This applies LCL's own rule to the text given: HintHidePause
// plus HintHidePausePerChar (0.2 s) a character. It still goes as soon as the mouse leaves CursorRect.
procedure SetHint(HintInfo : PHintInfo; const S : String);
begin
  HintInfo^.HintStr:=S;
  HintInfo^.HideTimeout:=Application.HintHidePause+Application.HintHidePausePerChar*Length(S);
end;

procedure TEuoProblemsView.EditorShowHint(Sender : TObject; HintInfo : PHintInfo);
var
  Ed       : TSynEdit;
  St       : TEuoProblemsState;
  P, Lg    : TPoint;
  Top, A, B: TPoint;
  Line, i  : Integer;
  R        : TEuoRanges;
begin
  HintInfo^.HintStr:='';
  if not (Sender is TSynEdit) then Exit;
  Ed:=TSynEdit(Sender);
  St:=ProblemsStateOf(Ed,False);
  if (St=nil) or (St.WarningCount=0) then Exit;
  P:=HintInfo^.CursorPos;
  // The character under the mouse, as insthandler.pas's SynMouseUp finds it.
  Lg:=Ed.PhysicalToLogicalPos(Ed.PixelsToRowColumn(Point(Max(P.X,Ed.Gutter.Width),P.Y),
    [scmLimitToLines,scmForceLeftSidePos]));
  Line:=Lg.Y;
  Top:=Ed.ScreenXYToPixels(Ed.TextXYToScreenXY(Point(1,Line)));
  if (P.Y<Top.Y) or (P.Y>=Top.Y+Ed.LineHeight) then Exit;   // below the last line

  if P.X<Ed.Gutter.Width then
  begin
    SetHint(HintInfo,HintAt(Ed,Line,0));
    HintInfo^.CursorRect:=Rect(0,Top.Y,Ed.Gutter.Width,Top.Y+Ed.LineHeight);
    Exit;
  end;

  R:=St.Ranges(Line);
  for i:=0 to High(R) do
    if (Lg.X>=R[i].X) and (Lg.X<R[i].Y) then
    begin
      SetHint(HintInfo,HintAt(Ed,Line,Lg.X));
      A:=Ed.ScreenXYToPixels(Ed.TextXYToScreenXY(Ed.LogicalToPhysicalPos(Point(R[i].X,Line))));
      B:=Ed.ScreenXYToPixels(Ed.TextXYToScreenXY(Ed.LogicalToPhysicalPos(Point(R[i].Y,Line))));
      HintInfo^.CursorRect:=Rect(A.X,Top.Y,B.X,Top.Y+Ed.LineHeight);
      Exit;
    end;
end;

////////////////////////////////////////////////////////////////////////////////
function TEuoProblemsView.SelectedRow : Integer;
begin
  Result:=-1;
  if FList.Selected<>nil then Result:=FList.Selected.Index;
  if Result>=FRows.Count then Result:=-1;
end;

////////////////////////////////////////////////////////////////////////////////
// Notes and the grey rows are grey, in every column (see euwatch.pas for why Canvas.Font.Color).
procedure TEuoProblemsView.ListDrawItem(Sender : TCustomListView; Item : TListItem;
  AState : TCustomDrawState; var DefaultDraw : Boolean);
begin
  DefaultDraw:=True;
  if (Item.Index<FRows.Count) and RowIsGrey(Item.Index) then
    Sender.Canvas.Font.Color:=clGrayText;
end;

procedure TEuoProblemsView.ListDrawSubItem(Sender : TCustomListView; Item : TListItem;
  SubItem : Integer; AState : TCustomDrawState; var DefaultDraw : Boolean);
begin
  DefaultDraw:=True;
  if (Item.Index<FRows.Count) and RowIsGrey(Item.Index) then
    Sender.Canvas.Font.Color:=clGrayText;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsView.ListShowHint(Sender : TObject; HintInfo : PHintInfo);
var
  Item : TListItem;
begin
  HintInfo^.HintStr:='';
  Item:=FList.GetItemAt(HintInfo^.CursorPos.X,HintInfo^.CursorPos.Y);
  if Item=nil then Exit;
  SetHint(HintInfo,RowHint(Item.Index));
  HintInfo^.CursorRect:=Item.DisplayRect(drBounds);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsView.ListKeyDown(Sender : TObject; var Key : Word; Shift : TShiftState);
begin
  if (Shift=[]) and (Key=VK_RETURN) then
  begin
    JumpToRow(SelectedRow);
    Key:=0;
  end;
end;

procedure TEuoProblemsView.ListDblClick(Sender : TObject);
begin
  JumpToRow(SelectedRow);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsView.ListResize(Sender : TObject);
var
  W : Integer;
begin
  if FList.Columns.Count<3 then Exit;
  W:=FList.ClientWidth-FList.Columns[0].Width-FList.Columns[1].Width-4;
  if W<60 then W:=60;
  FList.Columns[2].Width:=W;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsView.MenuPopup(Sender : TObject);
var
  Row : Integer;
begin
  Row:=SelectedRow;
  FCheckItem.Enabled:=FEd<>nil;
  FCopyItem.Enabled:=(Row>=0) and (FRows[Row]<>nil);
  FCopyAllItem.Enabled:=FEd<>nil;
end;

procedure TEuoProblemsView.CheckClick(Sender : TObject);
begin
  if FEd<>nil then CheckNow(FEd,FInterp,FShown);
end;

procedure TEuoProblemsView.CopyClick(Sender : TObject);
var
  S : String;
begin
  S:=RowCopyText(SelectedRow);
  if S<>'' then Clipboard.AsText:=S;
end;

procedure TEuoProblemsView.CopyAllClick(Sender : TObject);
var
  S : String;
begin
  S:=AllText;
  if S<>'' then Clipboard.AsText:=S;
end;

end.
