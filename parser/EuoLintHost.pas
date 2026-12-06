unit EuoLintHost;

{
  Port addition (docs\editor-check-analysis.md): what every host of the script checker
  (EuoLint.pas) shares, so EUOCli's "check", the MCP server's euo_check (tools\EUOCli\clicheck.pas)
  and the editor's Problems panel (easyuo\euproblems.pas) set it up and word its findings the same
  way. EuoLint.pas stays free of the interpreter; this unit is where the two meet.

  - EuoNewLinter: a TEuoLinter that knows the interpreter's command and variable names
    (TEuoInterpreter.GetCommandNames / GetVariableNames). The interpreter is only asked for its
    names: nothing is loaded into it or run, and no client is looked for.
  - EuoFindingLines / EuoLintPlain: a finding, and a whole result, as "EUOCli check" prints them.
    They were clicheck.pas's PrintPlain, moved here unchanged, so the editor's Copy All gives
    exactly what EUOCli prints for the same text.
  - EuoLintSummary: the last words of that output ("2 warnings, 1 note", "nothing found"), which
    the editor's status bar shows too.
}

{$mode delphi}{$H+}

interface

uses
  Classes, SysUtils, EuoInterpreter, EuoLint;

// A checker with Interp's names. CurPath, SearchPath and SearchPathLast as TEuoLinter has them
// (CurPath '' leaves CALL lines unchecked). The caller frees it; Interp can go once it returns.
function  EuoNewLinter(Interp : TEuoInterpreter; const CurPath, SearchPath, SearchPathLast : String) : TEuoLinter;

// "2 warnings, 1 note", or "nothing found" when there is neither.
function  EuoLintSummary(Res : TEuoLintResult) : String; overload;
function  EuoLintSummary(Warnings, Notes : Integer) : String; overload;

// One finding as EUOCli check prints it: "file:line:col: warning [rule] message", then its hint
// indented on a line of its own when it has one. A finding about the whole script has no line.
procedure EuoFindingLines(const FileName : String; F : TEuoFinding; Output : TStrings);

// Every finding of Res, then "file: <summary>".
procedure EuoLintPlain(const FileName : String; Res : TEuoLintResult; Output : TStrings);

implementation

////////////////////////////////////////////////////////////////////////////////
function EuoNewLinter(Interp : TEuoInterpreter; const CurPath, SearchPath, SearchPathLast : String) : TEuoLinter;
var
  Cmds, Vars : TStringList;
begin
  Cmds:=TStringList.Create;
  Vars:=TStringList.Create;
  try
    Interp.GetCommandNames(Cmds);
    Interp.GetVariableNames(Vars);
    Result:=TEuoLinter.Create(Cmds,Vars);
    Result.CurPath:=CurPath;
    Result.SearchPath:=SearchPath;
    Result.SearchPathLast:=SearchPathLast;
  finally
    Vars.Free;
    Cmds.Free;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
function Plural(N : Integer; const One : String) : String;
begin
  Result:=IntToStr(N)+' '+One;
  if N<>1 then Result:=Result+'s';
end;

////////////////////////////////////////////////////////////////////////////////
function EuoLintSummary(Warnings, Notes : Integer) : String;
begin
  if Warnings+Notes=0 then Result:='nothing found'
  else Result:=Plural(Warnings,'warning')+', '+Plural(Notes,'note');
end;

////////////////////////////////////////////////////////////////////////////////
function EuoLintSummary(Res : TEuoLintResult) : String;
begin
  Result:=EuoLintSummary(Res.Warnings,Res.Notes);
end;

////////////////////////////////////////////////////////////////////////////////
procedure EuoFindingLines(const FileName : String; F : TEuoFinding; Output : TStrings);
var
  Where : String;
begin
  Where:=FileName;
  if F.Line>0 then
  begin
    Where:=Where+':'+IntToStr(F.Line);
    if F.Column>0 then Where:=Where+':'+IntToStr(F.Column);
  end;
  Output.Add(Where+': '+EuoSeverityName[F.Severity]+' ['+F.Rule+'] '+F.Message);
  if F.Hint<>'' then Output.Add('    '+F.Hint);
end;

////////////////////////////////////////////////////////////////////////////////
procedure EuoLintPlain(const FileName : String; Res : TEuoLintResult; Output : TStrings);
var
  i : Integer;
begin
  for i:=0 to Res.Count-1 do
    EuoFindingLines(FileName,Res[i],Output);
  Output.Add(FileName+': '+EuoLintSummary(Res));
end;

end.
