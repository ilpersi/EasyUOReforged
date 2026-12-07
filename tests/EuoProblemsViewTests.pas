unit EuoProblemsViewTests;

{
  Tests for easyuo\euproblems.pas -- the script checker in the editor: when a tab is checked
  (at once for a tab with no current result, else after CheckQuietPolls quiet polls), the Problems
  list's rows (warnings by line, then the notes, grey), the underline, the gutter icons, findings
  that follow the edits (moved with their line, dropped when their line changed; the rows still
  readable until the next poll shows the edit), Check While Typing
  off, Check Now, Clear, the search folders, Copy All (what EUOCli check prints for the same text),
  the status bar's count, the jump and the hint. On a form that is never shown and editors without a
  window, as EuoOutlineViewTests does; the interpreter is only asked for its names, never run. No
  timings are asserted.
}

{$mode delphi}{$H+}

interface

uses
  Classes, SysUtils, Types, Forms, Controls, ExtCtrls, fpcunit, testregistry,
  SynEdit, SynEditMarks, EuoInterpreter, euproblems;

type
  TEuoProblemsViewTests = class(TTestCase)
  private
    FForm     : TForm;
    FPanel    : TPanel;
    FView     : TEuoProblemsView;
    FInterp   : TEuoInterpreter;
    FEds      : TList;
    FJumpEd   : TSynEdit;
    FJumpLine : Integer;
    FJumpCnt  : Integer;
    function  NewEd(const Src : array of String) : TSynEdit;
    procedure Poll(Ed : TSynEdit);
    procedure PollUntilChecked(Ed : TSynEdit);
    procedure Jumped(Ed : TSynEdit; Line : Integer);
    // the rows, ' | ' between them: line:rule for a warning, [rule] for a note, (text) for the grey
    // row; the list must show the same
    function  Rows : String;
    // the underlines of a line, as "[a,b)" each
    function  Ranges(Ed : TSynEdit; Line : Integer) : String;
    // the gutter marks' lines, as "1,3"
    function  MarkLines(Ed : TSynEdit) : String;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestCheckedAtOnceThenAfterQuietPolls;
    procedure TestAnotherEditorIsCheckedAtOnce;
    procedure TestRowsAreTheFindingsNotesGreyLast;
    procedure TestUnderlineRanges;
    procedure TestOneMarkPerWarnedLine;
    procedure TestInsertedAndDeletedLinesMoveFindings;
    procedure TestChangedLineDropsItsFinding;
    procedure TestTypingInTheEditorMovesFindings;
    procedure TestRowsReadBetweenAnEditAndThePoll;
    procedure TestCheckWhileTypingOff;
    procedure TestSearchFolderChangeChecksAgain;
    procedure TestAllTextIsWhatEUOCliPrints;
    procedure TestStatusText;
    procedure TestJumpGoesToTheLine;
    procedure TestHintAt;
    procedure TestHintStaysLongEnoughToRead;
    procedure TestFreedEditor;
  end;

implementation

uses
  clicheck;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsViewTests.SetUp;
begin
  Application.Initialize;   // console runner never does; registers the window classes
  FEds:=TList.Create;
  FForm:=TForm.CreateNew(nil);
  FForm.SetBounds(0,0,500,300);
  FPanel:=TPanel.Create(FForm);
  FPanel.Parent:=FForm;
  FPanel.Align:=alClient;
  FView:=TEuoProblemsView.Create(FForm,FPanel);
  FView.MarkImageIndex:=3;
  FView.OnJump:=Jumped;
  FInterp:=TEuoInterpreter.Create(0);
  FJumpEd:=nil;
  FJumpLine:=0;
  FJumpCnt:=0;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsViewTests.TearDown;
var
  i : Integer;
begin
  FForm.Free;   // the view goes first: it lets go of its editor
  for i:=0 to FEds.Count-1 do
    TSynEdit(FEds[i]).Free;
  FEds.Free;
  FInterp.Free;
end;

////////////////////////////////////////////////////////////////////////////////
function TEuoProblemsViewTests.NewEd(const Src : array of String) : TSynEdit;
var
  Cnt : Integer;
begin
  Result:=TSynEdit.Create(nil);
  FEds.Add(Result);
  for Cnt:=Low(Src) to High(Src) do
    Result.Lines.Add(Src[Cnt]);
end;

procedure TEuoProblemsViewTests.Poll(Ed : TSynEdit);
begin
  FView.Poll(Ed,FInterp,'<stdin>');
end;

// One poll sees the change, then CheckQuietPolls quiet ones check.
procedure TEuoProblemsViewTests.PollUntilChecked(Ed : TSynEdit);
var
  i : Integer;
begin
  for i:=0 to CheckQuietPolls do Poll(Ed);
end;

procedure TEuoProblemsViewTests.Jumped(Ed : TSynEdit; Line : Integer);
begin
  FJumpEd:=Ed;
  FJumpLine:=Line;
  Inc(FJumpCnt);
end;

////////////////////////////////////////////////////////////////////////////////
function TEuoProblemsViewTests.Rows : String;
var
  i : Integer;
  S : String;
begin
  Result:='';
  for i:=0 to FView.RowCount-1 do
  begin
    if i>0 then Result:=Result+' | ';
    case FView.RowKind(i) of
      prkWarning : S:=IntToStr(FView.RowLine(i))+':'+FView.RowRule(i);
      prkNote    : S:='['+FView.RowRule(i)+']';
      else         S:='('+FView.RowMessage(i)+')';
    end;
    Result:=Result+S;
    AssertEquals('grey row '+IntToStr(i),FView.RowKind(i)<>prkWarning,FView.RowIsGrey(i));
  end;
  AssertEquals('list items',FView.RowCount,FView.List.Items.Count);
  for i:=0 to FView.RowCount-1 do
  begin
    if FView.RowLine(i)>0 then AssertEquals('line',IntToStr(FView.RowLine(i)),FView.List.Items[i].Caption)
    else AssertEquals('no line','',FView.List.Items[i].Caption);
    AssertEquals('rule',FView.RowRule(i),FView.List.Items[i].SubItems[0]);
    AssertEquals('message',FView.RowMessage(i),FView.List.Items[i].SubItems[1]);
  end;
end;

function TEuoProblemsViewTests.Ranges(Ed : TSynEdit; Line : Integer) : String;
var
  R : TEuoRanges;
  i : Integer;
begin
  Result:='';
  R:=FView.UnderlineRanges(Ed,Line);
  for i:=0 to High(R) do
    Result:=Result+'['+IntToStr(R[i].X)+','+IntToStr(R[i].Y)+')';
end;

function TEuoProblemsViewTests.MarkLines(Ed : TSynEdit) : String;
var
  i : Integer;
  L : TStringList;
begin
  L:=TStringList.Create;
  try
    for i:=0 to Ed.Marks.Count-1 do
    begin
      AssertFalse('not a bookmark',Ed.Marks[i].IsBookmark);
      AssertEquals('the icon',3,Ed.Marks[i].ImageIndex);
      L.Add(IntToStr(Ed.Marks[i].Line));
    end;
    L.Sort;
    L.Delimiter:=',';
    Result:=L.DelimitedText;
  finally
    L.Free;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsViewTests.TestCheckedAtOnceThenAfterQuietPolls;
var
  Ed : TSynEdit;
  i  : Integer;
begin
  Ed:=NewEd(['frobnicate 1','halt']);
  Poll(Ed);
  AssertEquals('a tab with no result is checked at once','1:unknown-command',Rows);
  Ed.Lines.Insert(1,'blarg 2');
  for i:=1 to CheckQuietPolls do Poll(Ed);
  AssertEquals('not yet','1:unknown-command',Rows);
  Poll(Ed);
  AssertEquals('1:unknown-command | 2:unknown-command',Rows);
  // nothing changed: polls do not check again (the rows stay the same objects)
  for i:=1 to 2*CheckQuietPolls do Poll(Ed);
  AssertEquals('1:unknown-command | 2:unknown-command',Rows);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsViewTests.TestAnotherEditorIsCheckedAtOnce;
var
  Ed1, Ed2 : TSynEdit;
begin
  Ed1:=NewEd(['frobnicate 1','halt']);
  Ed2:=NewEd(['blarg','halt']);
  Poll(Ed1);
  AssertEquals('1:unknown-command',Rows);
  Poll(Ed2);
  AssertTrue('the view shows the other editor',FView.Editor=Ed2);
  AssertEquals('1:unknown-command',Rows);
  Poll(Ed1);
  AssertEquals('each editor keeps its result','1:unknown-command',Rows);
  // an edit in a tab not shown is checked at once when it is shown again
  Ed2.Lines[0]:='set %a 1';
  Poll(Ed2);
  AssertEquals('(Nothing found)',Rows);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsViewTests.TestRowsAreTheFindingsNotesGreyLast;
var
  Ed : TSynEdit;
begin
  Ed:=NewEd(['finditem POF G_3','blarg','frobnicate','halt']);
  Poll(Ed);
  AssertEquals('2:unknown-command | 3:unknown-command | [needs-client]',Rows);
  AssertTrue('a note',FView.RowKind(2)=prkNote);
  AssertEquals('a note has no line',0,FView.RowLine(2));
  AssertTrue('a row has the message',FView.RowMessage(0)<>'');

  Ed:=NewEd(['set %a 1','halt']);
  Poll(Ed);
  AssertEquals('a clean script','('+NothingFoundText+')',Rows);
  AssertTrue('grey',FView.RowKind(0)=prkGrey);
  AssertEquals('',FView.RowRule(0));
  AssertEquals('',FView.RowCopyText(0));
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsViewTests.TestUnderlineRanges;
var
  Ed : TSynEdit;
begin
  Ed:=NewEd(['FrobNicate 1','set %a #nosuchvar','  set %b 2  ']);
  Poll(Ed);
  AssertEquals('1:unknown-command | 2:unknown-variable | 3:restarts-at-end',Rows);
  AssertEquals('the word at its column','[1,11)',Ranges(Ed,1));
  AssertEquals('[8,18)',Ranges(Ed,2));
  AssertEquals('no column: the line from its first to its last non-blank character','[3,11)',Ranges(Ed,3));
  AssertEquals('a line without warnings','',Ranges(Ed,4));

  // notes are never underlined
  Ed:=NewEd(['finditem POF G_3','halt']);
  Poll(Ed);
  AssertEquals('[needs-client]',Rows);
  AssertEquals('',Ranges(Ed,1));
  AssertEquals('',Ranges(Ed,2));
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsViewTests.TestOneMarkPerWarnedLine;
var
  Ed : TSynEdit;
begin
  Ed:=NewEd(['frobnicate #nosuch1 #nosuch2','halt','finditem POF G_3','blarg']);
  Poll(Ed);
  AssertTrue('more than one warning on line 1',Pos('1:unknown-command | 1:unknown-variable',Rows)=1);
  AssertEquals('one icon per line with a warning, none for the note','1,4',MarkLines(Ed));

  Ed.Text:='set %a 1'+LineEnding+'halt';
  PollUntilChecked(Ed);
  AssertEquals('('+NothingFoundText+')',Rows);
  AssertEquals('the icons go','',MarkLines(Ed));
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsViewTests.TestInsertedAndDeletedLinesMoveFindings;
var
  Ed : TSynEdit;
begin
  Ed:=NewEd(['frobnicate 1','set %a 1','blarg','halt']);
  Poll(Ed);
  AssertEquals('1:unknown-command | 3:unknown-command',Rows);

  Ed.Lines.Insert(0,'; a comment');
  // the underline and the hint follow at once
  AssertEquals('',Ranges(Ed,1));
  AssertEquals('[1,11)',Ranges(Ed,2));
  AssertTrue(FView.HintAt(Ed,2,0)<>'');
  AssertEquals('',FView.HintAt(Ed,1,0));
  // the rows and the icons at the next poll, before any check
  Poll(Ed);
  AssertEquals('2:unknown-command | 4:unknown-command',Rows);
  AssertEquals('2,4',MarkLines(Ed));

  Ed.Lines.Insert(2,'; between');
  Ed.Lines.Delete(0);
  Poll(Ed);
  AssertEquals('1:unknown-command | 4:unknown-command',Rows);
  AssertEquals('[1,6)',Ranges(Ed,4));

  // a deleted line takes its finding with it
  Ed.Lines.Delete(0);
  Poll(Ed);
  AssertEquals('3:unknown-command',Rows);
  AssertEquals('3',MarkLines(Ed));
  AssertEquals('1 warning, 0 notes',FView.StatusText(Ed));
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsViewTests.TestChangedLineDropsItsFinding;
var
  Ed : TSynEdit;
begin
  Ed:=NewEd(['frobnicate 1','blarg','halt']);
  Poll(Ed);
  AssertEquals('1:unknown-command | 2:unknown-command',Rows);

  // written again the same: kept
  Ed.Lines[0]:='frobnicate 1';
  Poll(Ed);
  AssertEquals('1:unknown-command | 2:unknown-command',Rows);

  Ed.Lines[0]:='frobnicate 2';
  AssertEquals('the underline goes at once','',Ranges(Ed,1));
  AssertEquals('',FView.HintAt(Ed,1,0));
  AssertEquals('1 warning, 0 notes',FView.StatusText(Ed));
  Poll(Ed);
  AssertEquals('the row and the icon at the next poll','2:unknown-command',Rows);
  AssertEquals('2',MarkLines(Ed));
  // the check puts it back, as the line is still wrong
  PollUntilChecked(Ed);
  AssertEquals('1:unknown-command | 2:unknown-command',Rows);
end;

////////////////////////////////////////////////////////////////////////////////
// Typing goes through SynEdit's own edit commands, inside an update: the buffer then sends its
// line notifications merged.
procedure TEuoProblemsViewTests.TestTypingInTheEditorMovesFindings;
var
  Ed : TSynEdit;
begin
  Ed:=NewEd(['; top','frobnicate 1','halt']);
  Poll(Ed);
  AssertEquals('2:unknown-command',Rows);
  Ed.LogicalCaretXY:=Point(6,1);
  Ed.InsertTextAtCaret(LineEnding+'; more'+LineEnding+'; again');
  AssertEquals('lines',5,Ed.Lines.Count);
  AssertEquals('; top',Ed.Lines[0]);
  AssertEquals('; again',Ed.Lines[2]);
  AssertEquals('frobnicate 1',Ed.Lines[3]);
  AssertEquals('[1,11)',Ranges(Ed,4));
  Poll(Ed);
  AssertEquals('4:unknown-command',Rows);

  // the flagged line typed in
  Ed.LogicalCaretXY:=Point(13,4);
  Ed.InsertTextAtCaret('2');
  AssertEquals('frobnicate 12',Ed.Lines[3]);
  AssertEquals('',Ranges(Ed,4));
  Poll(Ed);
  AssertEquals('('+NothingFoundText+')',Rows);
end;

////////////////////////////////////////////////////////////////////////////////
// An edit drops findings at once, but the list can paint before the next poll (a key waiting in
// the queue goes before the WM_PAINT): until then the rows are what the list shows, and every one
// reads, as its custom draw, hint, Copy and jump do. They used to point at the freed findings, and
// the custom draw then faulted where Windows ends the program without a message.
procedure TEuoProblemsViewTests.TestRowsReadBetweenAnEditAndThePoll;
var
  Ed    : TSynEdit;
  i     : Integer;
  Spare : array of String;
begin
  Ed:=NewEd(['gosub extrac','blarg','halt']);
  Poll(Ed);
  AssertEquals('1:missing-sub | 2:unknown-command',Rows);

  Ed.LogicalCaretXY:=Point(13,1);
  Ed.InsertTextAtCaret('D');   // its finding goes
  Ed.Lines.Delete(1);          // and this one with its line
  AssertEquals('dropped at once','',Ranges(Ed,1));
  // short strings take the freed memory, as typing does
  Spare:=nil;
  SetLength(Spare,200);
  for i:=0 to High(Spare) do Spare[i]:=Copy('abcdefgh',1,1+i mod 8)+IntToStr(i);
  AssertEquals('the rows the list shows','1:missing-sub | 2:unknown-command',Rows);
  for i:=0 to FView.RowCount-1 do
  begin
    AssertTrue(FView.RowHint(i)<>'');
    AssertTrue(FView.RowCopyText(i)<>'');
  end;
  AssertTrue(Pos('"sub extrac"',FView.RowMessage(0))>0);
  FView.JumpToRow(1);
  AssertEquals('the line the list shows',2,FJumpLine);

  Poll(Ed);
  AssertEquals('the next poll shows the edit','('+NothingFoundText+')',Rows);
  PollUntilChecked(Ed);
  AssertEquals('1:missing-sub',Rows);
  AssertTrue(Pos('"sub extracD"',FView.RowMessage(0))>0);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsViewTests.TestCheckWhileTypingOff;
var
  Ed : TSynEdit;
begin
  FView.CheckWhileTyping:=False;
  Ed:=NewEd(['frobnicate 1','halt']);
  PollUntilChecked(Ed);
  AssertEquals('nothing is checked','('+NotCheckedText+')',Rows);
  AssertEquals('',FView.StatusText(Ed));
  AssertEquals('',MarkLines(Ed));

  FView.CheckNow(Ed,FInterp,'<stdin>');
  AssertEquals('Check Now checks all the same','1:unknown-command',Rows);
  AssertEquals('1',MarkLines(Ed));
  AssertEquals('1 warning, 0 notes',FView.StatusText(Ed));

  // an edit is followed, but not checked
  Ed.Lines.Insert(0,'blarg');
  PollUntilChecked(Ed);
  AssertEquals('2:unknown-command',Rows);

  FView.Clear(Ed);
  AssertEquals('Clear forgets the findings','('+NotCheckedText+')',Rows);
  AssertEquals('',MarkLines(Ed));
  AssertEquals('',Ranges(Ed,2));
  AssertEquals('',FView.StatusText(Ed));

  FView.CheckWhileTyping:=True;
  Poll(Ed);
  AssertEquals('switched on: checked at once','1:unknown-command | 2:unknown-command',Rows);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsViewTests.TestSearchFolderChangeChecksAgain;
var
  Dir : String;
  SL  : TStringList;
  Ed  : TSynEdit;
begin
  Dir:=IncludeTrailingPathDelimiter(GetTempDir)+'euoproblems-'+IntToStr(GetProcessID);
  ForceDirectories(Dir);
  SL:=TStringList.Create;
  try
    SL.Add('exit');
    SL.SaveToFile(Dir+PathDelim+'here.euo');
    FView.CurPath:=IncludeTrailingPathDelimiter(GetTempDir);
    Ed:=NewEd(['call here','halt']);
    Poll(Ed);
    AssertEquals('1:missing-call-file',Rows);
    FView.SearchPath:=Dir;
    Poll(Ed);
    AssertEquals('checked again at once with the new folders','('+NothingFoundText+')',Rows);
  finally
    SL.Free;
    DeleteFile(Dir+PathDelim+'here.euo');
    RemoveDir(Dir);
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsViewTests.TestAllTextIsWhatEUOCliPrints;
var
  Ed  : TSynEdit;
  Outp : TStringList;
  Arg  : TStringList;
begin
  Outp:=TStringList.Create;
  Arg:=TStringList.Create;
  try
    Arg.Add('-');
    Arg.Add('--curpath');
    Arg.Add(FView.CurPath);
    Ed:=NewEd(['frobnicate 1','finditem POF G_3','set %a #nosuchvar']);
    Poll(Ed);
    RunCheck(Arg,Ed.Text,'',Outp);
    AssertEquals(Outp.Text,FView.AllText);
    AssertTrue('the copy of a row is its lines of it',Pos(FView.RowCopyText(0)+LineEnding,Outp.Text)=1);
    AssertTrue(Pos('<stdin>:1:1: warning [unknown-command] ',FView.RowCopyText(0))=1);

    // changed since the check: checked again first
    Ed.Lines.Insert(0,'blarg');
    Outp.Clear;
    RunCheck(Arg,Ed.Text,'',Outp);
    AssertEquals(Outp.Text,FView.AllText);
    AssertEquals('the rows follow','1:unknown-command | 2:unknown-command | 4:unknown-variable | '+
      '4:restarts-at-end | [needs-client]',Rows);
  finally
    Arg.Free;
    Outp.Free;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsViewTests.TestStatusText;
var
  Ed : TSynEdit;
begin
  Ed:=NewEd(['frobnicate 1','blarg','finditem POF G_3','halt']);
  AssertEquals('not checked','',FView.StatusText(Ed));
  Poll(Ed);
  AssertEquals('2 warnings, 1 note',FView.StatusText(Ed));
  Ed.Text:='halt';
  PollUntilChecked(Ed);
  AssertEquals('nothing found',FView.StatusText(Ed));
  Ed.Text:='';
  PollUntilChecked(Ed);
  AssertEquals('an empty script','',FView.StatusText(Ed));
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsViewTests.TestJumpGoesToTheLine;
var
  Ed : TSynEdit;
begin
  Ed:=NewEd(['finditem POF G_3','set %a 1','blarg','halt']);
  Poll(Ed);
  AssertEquals('3:unknown-command | [needs-client]',Rows);
  FView.JumpToRow(0);
  AssertEquals(1,FJumpCnt);
  AssertTrue(FJumpEd=Ed);
  AssertEquals(3,FJumpLine);
  FView.JumpToRow(1);
  FView.JumpToRow(5);
  AssertEquals('a note and no row lead nowhere',1,FJumpCnt);
  Ed.Lines.Insert(0,'; moved');
  Poll(Ed);
  FView.JumpToRow(0);
  AssertEquals('the line it has now',4,FJumpLine);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsViewTests.TestHintAt;
var
  Ed     : TSynEdit;
  Expect : String;
begin
  Ed:=NewEd(['frobnicate #nosuchvar','halt']);
  Poll(Ed);
  AssertEquals('1:unknown-command | 1:unknown-variable',Rows);
  // the row's hint says the same: the message, then what to do about it
  Expect:=FView.RowHint(0);
  AssertEquals(FView.RowMessage(0)+LineEnding,Copy(Expect,1,Length(FView.RowMessage(0))+Length(LineEnding)));
  AssertEquals('on the word',Expect,FView.HintAt(Ed,1,1));
  AssertEquals(Expect,FView.HintAt(Ed,1,10));
  AssertEquals('the blank after it','',FView.HintAt(Ed,1,11));
  AssertTrue('the other word',Pos(FView.RowMessage(1),FView.HintAt(Ed,1,12))=1);
  AssertTrue('the gutter: every warning of the line',
    (Pos(FView.RowMessage(0),FView.HintAt(Ed,1,0))=1) and (Pos(FView.RowMessage(1),FView.HintAt(Ed,1,0))>0));
  AssertEquals('a line without warnings','',FView.HintAt(Ed,2,0));
end;

////////////////////////////////////////////////////////////////////////////////
// The editor's own Hint is empty, so LCL alone would take any hint away after HintHidePause (2.5 s);
// the checker's hint stays as long as LCL keeps a hint of its length.
procedure TEuoProblemsViewTests.TestHintStaysLongEnoughToRead;
var
  Ed   : TSynEdit;
  Info : THintInfo;
begin
  Ed:=NewEd(['frobnicate 1','halt']);
  Ed.Parent:=FForm;
  Ed.SetBounds(0,0,400,200);
  Poll(Ed);
  AssertEquals('1:unknown-command',Rows);
  FillChar(Info,SizeOf(Info),0);
  Info.HideTimeout:=Application.HintHidePause;
  Info.CursorPos:=Point(2,Ed.LineHeight div 2);   // the gutter of line 1
  FView.EditorShowHint(Ed,@Info);
  AssertEquals('the gutter hint',FView.HintAt(Ed,1,0),Info.HintStr);
  AssertEquals('its time follows its length',
    Application.HintHidePause+Application.HintHidePausePerChar*Length(Info.HintStr),Info.HideTimeout);
  AssertTrue('longer than LCL alone gives it',Info.HideTimeout>Application.HintHidePause);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoProblemsViewTests.TestFreedEditor;
var
  Ed : TSynEdit;
begin
  Ed:=NewEd(['frobnicate 1','halt']);
  Poll(Ed);
  AssertEquals('1:unknown-command',Rows);
  FEds.Remove(Ed);
  Ed.Free;
  AssertNull('the view lets go of it',FView.Editor);
  AssertEquals('no rows',0,FView.RowCount);
  AssertEquals('the list is empty',0,FView.List.Items.Count);
  FView.Poll(nil,FInterp,'');
  AssertEquals(0,FView.RowCount);
  AssertEquals('',FView.AllText);
end;

initialization
  RegisterTest(TEuoProblemsViewTests);
end.
