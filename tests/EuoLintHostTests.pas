unit EuoLintHostTests;

{
  Tests for parser\EuoLintHost.pas -- what EUOCli check and the editor's Problems panel share: the
  summary words, a finding's lines as EUOCli prints them, and a checker made with the interpreter's
  own names. EuoCliCheckTests pins the whole output of "EUOCli check"; these pin the pieces the
  editor uses on its own.
}

{$mode delphi}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry, EuoInterpreter, EuoLint, EuoLintHost;

type
  TEuoLintHostTests = class(TTestCase)
  private
    FInterp : TEuoInterpreter;
    FLinter : TEuoLinter;
    FRes    : TEuoLintResult;
    procedure Check(const Src : array of String);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestSummaryWords;
    procedure TestFindingLines;
    procedure TestPlainEndsWithTheSummary;
    procedure TestNewLinterHasTheInterpretersNames;
    procedure TestNewLinterTakesTheFolders;
  end;

implementation

////////////////////////////////////////////////////////////////////////////////
procedure TEuoLintHostTests.SetUp;
begin
  FInterp:=TEuoInterpreter.Create(0);
  FLinter:=EuoNewLinter(FInterp,'','','');
  FRes:=TEuoLintResult.Create;
end;

procedure TEuoLintHostTests.TearDown;
begin
  FRes.Free;
  FLinter.Free;
  FInterp.Free;
end;

procedure TEuoLintHostTests.Check(const Src : array of String);
var
  L : TStringList;
  i : Integer;
begin
  L:=TStringList.Create;
  try
    for i:=Low(Src) to High(Src) do L.Add(Src[i]);
    FRes.Free;
    FRes:=TEuoLintResult.Create;
    FLinter.Check(L,FRes);
  finally
    L.Free;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoLintHostTests.TestSummaryWords;
begin
  AssertEquals('nothing found',EuoLintSummary(0,0));
  AssertEquals('1 warning, 0 notes',EuoLintSummary(1,0));
  AssertEquals('0 warnings, 1 note',EuoLintSummary(0,1));
  AssertEquals('2 warnings, 3 notes',EuoLintSummary(2,3));
  Check(['frobnicate','blarg','finditem POF G_3','halt']);
  AssertEquals('2 warnings, 1 note',EuoLintSummary(FRes));
  Check(['halt']);
  AssertEquals('nothing found',EuoLintSummary(FRes));
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoLintHostTests.TestFindingLines;
var
  L : TStringList;
begin
  L:=TStringList.Create;
  try
    Check(['  frobnicate 1','finditem POF G_3']);
    AssertEquals(3,FRes.Count);
    EuoFindingLines('a.euo',FRes[0],L);
    AssertEquals('with its hint',2,L.Count);
    AssertEquals('a.euo:1:3: warning [unknown-command] '+FRes[0].Message,L[0]);
    AssertEquals('    '+FRes[0].Hint,L[1]);
    // a finding without a column, and a note about the whole script
    L.Clear;
    AssertEquals('restarts-at-end',FRes[1].Rule);
    EuoFindingLines('a.euo',FRes[1],L);
    AssertEquals('a.euo:2: warning [restarts-at-end] '+FRes[1].Message,L[0]);
    L.Clear;
    EuoFindingLines('a.euo',FRes[2],L);
    AssertEquals('a.euo: note [needs-client] '+FRes[2].Message,L[0]);
  finally
    L.Free;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoLintHostTests.TestPlainEndsWithTheSummary;
var
  L : TStringList;
begin
  L:=TStringList.Create;
  try
    Check(['frobnicate','halt']);
    EuoLintPlain('<stdin>',FRes,L);
    AssertEquals(3,L.Count);
    AssertEquals('<stdin>: 1 warning, 0 notes',L[2]);
    L.Clear;
    Check(['halt']);
    EuoLintPlain('x',FRes,L);
    AssertEquals('x: nothing found'+LineEnding,L.Text);
  finally
    L.Free;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoLintHostTests.TestNewLinterHasTheInterpretersNames;
begin
  Check(['msg hi','set %a #charposx','finditem POF G_3','event macro 1 0','halt']);
  AssertEquals('real commands and variables',0,FRes.Warnings);
  AssertEquals('the client commands are known as such',1,FRes.CountOf('needs-client'));
  Check(['frobnicate','set %a #nosuchvar','halt']);
  AssertEquals(1,FRes.CountOf('unknown-command'));
  AssertEquals(1,FRes.CountOf('unknown-variable'));
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoLintHostTests.TestNewLinterTakesTheFolders;
var
  Lin : TEuoLinter;
begin
  Lin:=EuoNewLinter(FInterp,'C:\cur\','C:\a;C:\b','C:\last');
  try
    AssertEquals('C:\cur\',Lin.CurPath);
    AssertEquals('C:\a;C:\b',Lin.SearchPath);
    AssertEquals('C:\last',Lin.SearchPathLast);
  finally
    Lin.Free;
  end;
  AssertEquals('CurPath empty leaves CALL lines unchecked','',FLinter.CurPath);
end;

initialization
  RegisterTest(TEuoLintHostTests);
end.
