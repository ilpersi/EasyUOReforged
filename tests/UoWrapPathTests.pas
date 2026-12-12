unit UoWrapPathTests;

{ FPCUnit tests for the pathfinder's uo.dll methods (uowrap.pas, codes 057..066: GetPath, PathCan,
  PathCheck, PathSet, PathBlock, PathUnblock, PathAvoid, PathLink, PathClear), without a client:
  - through TUOWrap.Execute, as the DLL's exports call it: push "Call", the method's name and its
    arguments; Execute removes those and leaves the answers from stack position 1;
  - TUOCmd's PathSetOption and PathPacked directly, which those methods use.
  Also the other uo.dll additions next to them: the MountID / MountType properties (256, 257) and the
  layer GetItem answers after its original ten values; and ScanGumps / GetGump (067, 068). }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry, uowrap, uoselector, uovariables, uocommands, pathplan,
  stack, uogumpelems;

type
  TUoWrapPathTests = class(TTestCase)
  private
    W : TUOWrap;
    function Call(const Name : String; const Args : array of const) : Integer;
    function Answer(Index : Integer) : String;
    function NoWaitDelay(Duration : Cardinal) : Boolean;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestEveryPathMethodIsFound;
    procedure TestWrongArgumentsAreRefused;
    procedure TestPlanningWithoutAClientSaysNoclient;
    procedure TestPathSetAnswers;
    procedure TestRulesAnswerOk;
    procedure TestNamesAroundTheNewRowsAreStillFound;
    procedure TestPathSetOptionChangesThePlanner;
    procedure TestPathPackedLayout;
    procedure TestMountAndLayerAnswerZeroWithoutAClient;
    procedure TestGumpMethodsWithoutAClient;
    procedure TestScanPropsWithoutAClient;
    procedure TestPropLinesWithoutAClient;
    procedure TestGetGumpPushesNilForWhatAScriptReadsNA;
    procedure TestGumpElemsWithoutAClient;
    procedure TestGetGumpElemPushesNilForWhatAScriptReadsNA;
  end;

implementation

const
  RES_OK       = 0;    // uowrap.pas's codes
  ERR_NOTFOUND = -1;
  ERR_WRONGPAR = -2;

procedure TUoWrapPathTests.SetUp;
begin
  W := TUOWrap.Create;
end;

procedure TUoWrapPathTests.TearDown;
begin
  W.Free;
end;

function TUoWrapPathTests.NoWaitDelay(Duration : Cardinal) : Boolean;
begin
  Result := True;
end;

function TUoWrapPathTests.Call(const Name : String; const Args : array of const) : Integer;
var
  i : Integer;
begin
  W.Stack.SetTop(0);
  W.Stack.PushStrVal('Call');
  W.Stack.PushStrVal(PChar(Name));
  for i := 0 to High(Args) do
    case Args[i].VType of
      vtInteger       : W.Stack.PushInteger(Args[i].VInteger);
      vtAnsiString    : W.Stack.PushStrVal(PChar(AnsiString(Args[i].VAnsiString)));
      vtUnicodeString : W.Stack.PushStrVal(PChar(AnsiString(UnicodeString(Args[i].VUnicodeString))));
      vtString        : W.Stack.PushStrVal(PChar(AnsiString(Args[i].VString^)));
      vtPChar         : W.Stack.PushStrVal(Args[i].VPChar);
      vtChar          : W.Stack.PushStrVal(PChar(AnsiString(Args[i].VChar)));
    else
      Fail('unsupported argument type');
    end;
  Result := W.Execute;
end;

function TUoWrapPathTests.Answer(Index : Integer) : String;
begin
  Result := String(W.Stack.GetString(Index));
end;

////////////////////////////////////////////////////////////////////////////////
// Each method in each of its forms (no client: they answer, they don't fail to dispatch).
procedure TUoWrapPathTests.TestEveryPathMethodIsFound;

  procedure Ok(const Name : String; const Args : array of const);
  begin
    AssertEquals(Name + ' with ' + IntToStr(Length(Args)) + ' arguments', RES_OK, Call(Name, Args));
    AssertTrue(Name + ' answers with a state', Answer(1) <> '');
  end;

begin
  Ok('GetPath', [10, 20]);
  Ok('GetPath', [10, 20, 5]);
  Ok('GetPath', [10, 20, 5, 1, 2, 3, 0]);
  Ok('PathCan', [10, 20]);
  Ok('PathCan', [10, 20, 5]);
  Ok('PathCheck', [10, 20]);
  Ok('PathCheck', [10, 20, 5]);
  Ok('PathCheck', [10, 20, 5, 3]);
  Ok('PathSet', ['accuracy', 1]);
  Ok('PathSet', ['mobiles', 'ignore']);
  Ok('PathBlock', [10, 20]);
  Ok('PathBlock', [10, 20, 1]);
  Ok('PathBlock', [10, 20, 12, 22]);
  Ok('PathBlock', [10, 20, 12, 22, 1]);
  Ok('PathUnblock', [10, 20]);
  Ok('PathUnblock', [10, 20, 1]);
  Ok('PathUnblock', [10, 20, 12, 22]);
  Ok('PathUnblock', [10, 20, 12, 22, 1]);
  Ok('PathAvoid', [10, 20, 12, 22, 500]);
  Ok('PathAvoid', [10, 20, 12, 22, 500, 1]);
  Ok('PathLink', [1, 2, 0, 9, 9, 0]);
  Ok('PathLink', [1, 2, 0, 9, 9, 0, 100]);
  Ok('PathLink', [1, 2, 0, 9, 9, 0, 100, 1]);
  Ok('PathClear', []);
  Ok('PathClear', ['links']);
end;

procedure TUoWrapPathTests.TestWrongArgumentsAreRefused;
begin
  AssertEquals('GetPath x', ERR_WRONGPAR, Call('GetPath', [10]));
  AssertEquals('GetPath with 4', ERR_WRONGPAR, Call('GetPath', [10, 20, 5, 1]));
  AssertEquals('PathAvoid with 4', ERR_WRONGPAR, Call('PathAvoid', [10, 20, 12, 22]));
  AssertEquals('PathSet number number', ERR_WRONGPAR, Call('PathSet', [1, 2]));
  AssertEquals('PathLink with 5', ERR_WRONGPAR, Call('PathLink', [1, 2, 0, 9, 9]));
  AssertEquals('names are case-sensitive, as every uo.dll name', ERR_NOTFOUND, Call('getpath', [10, 20]));
end;

procedure TUoWrapPathTests.TestPlanningWithoutAClientSaysNoclient;
var
  Len : Integer;
begin
  AssertEquals(RES_OK, Call('GetPath', [1434, 1699]));
  AssertEquals('noclient', Answer(1));
  AssertEquals('no steps', 0, W.Stack.GetInteger(2));
  W.Stack.GetLString(3, Len);
  AssertEquals('an empty route', 0, Len);
  AssertEquals('state, count, steps', 3, W.Stack.GetTop);

  AssertEquals(RES_OK, Call('PathCan', [1434, 1699, 0]));
  AssertEquals('noclient', Answer(1));
  AssertEquals(0, W.Stack.GetInteger(2));

  AssertEquals(RES_OK, Call('PathCheck', [1434, 1699, 0, 2]));
  AssertEquals('noclient', Answer(1));
  AssertEquals(0, W.Stack.GetInteger(2));
end;

procedure TUoWrapPathTests.TestPathSetAnswers;

  procedure Expect(const Want, Opt : String; const Val : array of const);
  var
    Args : array of TVarRec;
  begin
    SetLength(Args, 2);
    Args[0].VType := vtAnsiString;
    Args[0].VAnsiString := Pointer(Opt);
    Args[1] := Val[0];
    AssertEquals(Opt, RES_OK, Call('PathSet', Args));
    AssertEquals(Opt, Want, Copy(Answer(1), 1, Length(Want)));
  end;

begin
  Expect('ok', 'accuracy', [1]);
  Expect('ok', 'accuracyz', [5]);
  Expect('ok', 'maxnodes', [1000000]);
  Expect('ok', 'timeout', [5000]);
  Expect('ok', 'margin', [100]);
  Expect('ok', 'turncost', [30]);
  Expect('ok', 'heuristic', ['100']);
  Expect('ok', 'doorcost', [50]);
  Expect('ok', 'difs', ['off']);
  Expect('ok', 'mobiles', ['block']);
  Expect('ok', 'doors', ['all']);
  Expect('ok', 'DOORS', ['On']);
  Expect('error: mode is a walking option', 'mode', ['steps']);
  Expect('error: check is a walking option', 'check', [12]);
  Expect('error: unknown path option: bogus', 'bogus', [1]);
  Expect('error: accuracy needs a number of 0 or more', 'accuracy', ['x']);
  Expect('error: accuracy needs a number of 0 or more', 'accuracy', [-1]);
  Expect('error: doors on|off|all', 'doors', ['maybe']);
end;

procedure TUoWrapPathTests.TestRulesAnswerOk;
begin
  Call('PathBlock', [10, 20, 12, 22]);
  AssertEquals('ok', Answer(1));
  Call('PathUnblock', [11, 21]);
  AssertEquals('ok', Answer(1));
  Call('PathAvoid', [10, 20, 12, 22, 500]);
  AssertEquals('ok', Answer(1));
  Call('PathLink', [1, 2, 0, 9, 9, 0]);
  AssertEquals('ok', Answer(1));
  Call('PathClear', ['learned']);
  AssertEquals('ok', Answer(1));
  Call('PathClear', ['all']);
  AssertEquals('ok', Answer(1));
  Call('PathClear', ['nonsense']);
  AssertEquals('error: PathClear [blocks|avoid|links|learned|all]', Answer(1));
end;

// MountID and MountType read 0 without a client (as on foot). GetItem answers the original ten values
// and then the layer, 0 for an item nobody wears or that isn't there. The names next to the new rows
// are still found.
procedure TUoWrapPathTests.TestMountAndLayerAnswerZeroWithoutAClient;

  function Get(const Name : String) : Integer;
  begin
    W.Stack.SetTop(0);
    W.Stack.PushStrVal('Get');
    W.Stack.PushStrVal(PChar(Name));
    Result := W.Execute;
  end;

begin
  AssertEquals('MountID', RES_OK, Get('MountID'));
  AssertEquals('MountID on foot', 0, W.Stack.GetInteger(1));
  AssertEquals('MountType', RES_OK, Get('MountType'));
  AssertEquals('MountType on foot', 0, W.Stack.GetInteger(1));
  AssertEquals('MinDmg', RES_OK, Get('MinDmg'));
  AssertEquals('GetItem', RES_OK, Call('GetItem', [0]));
  AssertEquals('the ten values of EasyUO 1.5, then the layer', 11, W.Stack.GetTop);
  AssertEquals('kind: no such item', -1, W.Stack.GetInteger(3));
  AssertEquals('layer: nobody wears it', 0, W.Stack.GetInteger(11));
  AssertEquals('GetItemLayer is gone: GetItem has the layer', ERR_NOTFOUND, Call('GetItemLayer', [0]));
  AssertEquals('GetJournal', RES_OK, Call('GetJournal', [0]));
end;

////////////////////////////////////////////////////////////////////////////////
// ScanGumps takes the script's filter text or nothing, and answers the count; GetGump answers a single
// nil when there is no such gump. Without a client the list is empty.
procedure TUoWrapPathTests.TestGumpMethodsWithoutAClient;
begin
  AssertEquals('ScanGumps', RES_OK, Call('ScanGumps', []));
  AssertEquals('no gumps', 0, W.Stack.GetInteger(1));
  AssertEquals('ScanGumps with a filter', RES_OK, Call('ScanGumps', ['T_JHEIIPI A_YE']));
  AssertEquals(0, W.Stack.GetInteger(1));
  AssertEquals('a number is not a filter', ERR_WRONGPAR, Call('ScanGumps', [5]));
  AssertEquals('GetGump', RES_OK, Call('GetGump', [0]));
  AssertEquals('one value', 1, W.Stack.GetTop);
  AssertEquals('nil', T_NIL, W.Stack.GetType(1));
  AssertEquals('GetGump needs the index', ERR_WRONGPAR, Call('GetGump', []));
  AssertEquals('GetCont still found', RES_OK, Call('GetCont', [0]));
  AssertEquals('ScanBuffs still found', RES_OK, Call('ScanBuffs', []));
  AssertEquals('ScanItems still found', RES_OK, Call('ScanItems', []));
end;

////////////////////////////////////////////////////////////////////////////////
// ScanProps (071) takes nothing and answers nothing; without a client it stores nothing, so GetItem still
// pushes its eleven values. The rows around it are still found.
procedure TUoWrapPathTests.TestScanPropsWithoutAClient;
begin
  AssertEquals('ScanProps', RES_OK, Call('ScanProps', []));
  AssertEquals('nothing returned', 0, W.Stack.GetTop);
  AssertEquals('ScanProps takes no argument', ERR_WRONGPAR, Call('ScanProps', [1]));
  AssertEquals('GetItem', RES_OK, Call('GetItem', [0]));
  AssertEquals('still eleven values', 11, W.Stack.GetTop);
  AssertEquals('ScanJournal still found', RES_OK, Call('ScanJournal', [0]));
  AssertEquals('ScanItems still found', RES_OK, Call('ScanItems', []));
end;

////////////////////////////////////////////////////////////////////////////////
// ScanPropLines (072) takes an item ID and returns how many lines it read: 0 without a client, after which
// GetPropLine (073) has no line to give (nil). Both take exactly one number.
procedure TUoWrapPathTests.TestPropLinesWithoutAClient;
begin
  AssertEquals('ScanPropLines', RES_OK, Call('ScanPropLines', [$40000001]));
  AssertEquals('one value', 1, W.Stack.GetTop);
  AssertEquals('no lines', 0, W.Stack.GetInteger(1));
  AssertEquals('GetPropLine', RES_OK, Call('GetPropLine', [0]));
  AssertEquals('one value', 1, W.Stack.GetTop);
  AssertEquals('nil', T_NIL, W.Stack.GetType(1));
  AssertEquals('ScanPropLines takes an ID', ERR_WRONGPAR, Call('ScanPropLines', []));
  AssertEquals('GetPropLine takes an index', ERR_WRONGPAR, Call('GetPropLine', []));
  AssertEquals('ScanProps still found', RES_OK, Call('ScanProps', []));
  AssertEquals('GetPix still found', RES_OK, Call('GetPix', [0, 0]));
end;

////////////////////////////////////////////////////////////////////////////////
// Eleven slots whatever the gump: a server gump has no art and no linked object, a container has no
// serial and type ID, and a build without the minimized offset has no minimized flag.
procedure TUoWrapPathTests.TestGetGumpPushesNilForWhatAScriptReadsNA;
var
  G : TGumpInfo;
  S : TStack;
begin
  S := W.Stack;
  G := Default(TGumpInfo);
  G.Name := 'generic gump';
  G.Kind := $FD6C;
  G.X := 10; G.Y := 20; G.W := 300; G.H := 200;
  G.MinValid := True;
  G.IsGeneric := True;
  G.ServerValid := True;
  G.Serial := $E;
  G.TypeID := $1234;
  S.SetTop(0);
  PushGump(S, G);
  AssertEquals('eleven slots', 11, S.GetTop);
  AssertEquals('name', 'generic gump', String(S.GetString(1)));
  AssertEquals('kind', $FD6C, S.GetInteger(2));
  AssertEquals('x', 10, S.GetInteger(3));
  AssertEquals('height', 200, S.GetInteger(6));
  AssertEquals('no linked object', T_NIL, S.GetType(7));
  AssertEquals('no art', T_NIL, S.GetType(8));
  AssertEquals('minimized', T_BOOLEAN, S.GetType(9));
  AssertFalse(S.GetBoolean(9));
  AssertEquals('serial', $E, S.GetInteger(10));
  AssertEquals('type ID', $1234, S.GetInteger(11));

  G.Name := 'container gump';
  G.IsGeneric := False;
  G.ServerValid := False;
  G.ObjValid := True;
  G.ObjID := $40000003;
  G.ArtValid := True;
  G.Art := $3C;
  G.MinValid := False;
  S.SetTop(0);
  PushGump(S, G);
  AssertEquals('still eleven slots', 11, S.GetTop);
  AssertEquals('object', Integer($40000003), S.GetInteger(7));
  AssertEquals('art', $3C, S.GetInteger(8));
  AssertEquals('minimized unknown', T_NIL, S.GetType(9));
  AssertEquals('no serial', T_NIL, S.GetType(10));
  AssertEquals('no type ID', T_NIL, S.GetType(11));
end;

procedure TUoWrapPathTests.TestGumpElemsWithoutAClient;
begin
  AssertEquals('ReadGenericGump', RES_OK, Call('ReadGenericGump', [0]));
  AssertEquals('three values', 3, W.Stack.GetTop);
  AssertEquals('no elements', 0, W.Stack.GetInteger(1));
  AssertEquals('no page', T_NIL, W.Stack.GetType(2));
  AssertEquals('noclient', String(W.Stack.GetString(3)));
  AssertEquals('GetGenericGumpElem', RES_OK, Call('GetGenericGumpElem', [0]));
  AssertEquals('one value', 1, W.Stack.GetTop);
  AssertEquals('nil', T_NIL, W.Stack.GetType(1));
  AssertEquals('ReadGenericGump takes an index', ERR_WRONGPAR, Call('ReadGenericGump', []));
  AssertEquals('GetGenericGumpElem takes an index', ERR_WRONGPAR, Call('GetGenericGumpElem', []));
  AssertEquals('GetGump still found', RES_OK, Call('GetGump', [0]));
  AssertEquals('GetGumpReply still found', RES_OK, Call('GetGumpReply', []));
  AssertEquals('RenamePet still found', ERR_WRONGPAR, Call('RenamePet', []));
end;

procedure TUoWrapPathTests.TestGetGumpElemPushesNilForWhatAScriptReadsNA;
var
  E : TGumpElem;
  S : TStack;
begin
  S := W.Stack;
  E := Default(TGumpElem);
  E.Kind := GK_BUTTON;
  E.X := 50; E.Y := 150; E.W := 60; E.H := 20;
  E.Art := 4005; E.Art2 := 4007; E.ButtonType := 1; E.ID := 1;
  E.Tooltip := TOOLTIP_NONE;
  S.SetTop(0);
  PushGumpElem(S, E);
  AssertEquals('sixteen slots', 16, S.GetTop);
  AssertEquals('kind', 'button', String(S.GetString(1)));
  AssertEquals('x', 50, S.GetInteger(2));
  AssertEquals('height', 20, S.GetInteger(5));
  AssertEquals('page', 0, S.GetInteger(6));
  AssertEquals('ID', 1, S.GetInteger(8));
  AssertEquals('art2', 4007, S.GetInteger(10));
  AssertEquals('no hue', T_NIL, S.GetType(11));
  AssertEquals('no state', T_NIL, S.GetType(12));
  AssertEquals('no text', T_NIL, S.GetType(13));
  AssertEquals('no plain text', T_NIL, S.GetType(14));
  AssertEquals('no tooltip', T_NIL, S.GetType(15));
  AssertEquals('args', '50 150 4005 4007 1 0 1', String(S.GetString(16)));

  E := Default(TGumpElem);
  E.Kind := GK_CHECKBOX;
  E.State := True;
  E.Tooltip := 1061114;
  S.SetTop(0);
  PushGumpElem(S, E);
  AssertEquals('still sixteen slots', 16, S.GetTop);
  AssertEquals('state', T_BOOLEAN, S.GetType(12));
  AssertTrue(S.GetBoolean(12));
  AssertEquals('tooltip', 1061114, S.GetInteger(15));
  AssertEquals('no text', T_NIL, S.GetType(13));
end;

// The new rows sit between GetJournal and GetPix, and between PR and Pathfind: the binary search
// still finds those (no client, so each does nothing).
procedure TUoWrapPathTests.TestNamesAroundTheNewRowsAreStillFound;
begin
  AssertEquals('GetJournal', RES_OK, Call('GetJournal', [0]));
  AssertEquals('Pathfind', RES_OK, Call('Pathfind', [10, 20]));
  AssertEquals('Popup', RES_OK, Call('Popup', [12345]));
  AssertEquals('BlockInfo', RES_OK, Call('BlockInfo', [10, 20, 0, 2, 2]));
end;

procedure TUoWrapPathTests.TestPathSetOptionChangesThePlanner;
var
  Sel : TUOSel;
  Vr  : TUOVar;
  Cmd : TUOCmd;
begin
  Sel := TUOSel.Create;
  Vr := TUOVar.Create(Sel);
  Cmd := TUOCmd.Create(Sel, Vr, @NoWaitDelay);
  try
    AssertEquals('ok', Cmd.PathSetOption('accuracy', '3'));
    AssertEquals(3, Cmd.PathPlanner.AccuracyXY);
    AssertEquals('ok', Cmd.PathSetOption('Timeout', '2500'));
    AssertEquals('milliseconds', 2500, Cmd.PathPlanner.TimeoutMs);
    AssertEquals('ok', Cmd.PathSetOption('heuristic', '120'));
    AssertEquals(120, Cmd.PathPlanner.Heuristic);
    AssertEquals('ok', Cmd.PathSetOption('mobiles', 'ignore'));
    AssertTrue(Cmd.PathLive.IgnoreMobiles);
    AssertEquals('ok', Cmd.PathSetOption('doors', 'all'));
    AssertTrue(Cmd.PathLive.OpenHouseDoors);
    AssertEquals('ok', Cmd.PathSetOption('doors', 'off'));
    AssertFalse(Cmd.PathLive.OpenDoors);
    AssertEquals('ok', Cmd.PathSetOption('difs', 'on'));
    AssertTrue(Cmd.PathDifs);
    AssertEquals('ok', Cmd.PathSetOption('doorcost', '80'));
    AssertEquals(80, Cmd.PathLive.DoorCost);
    AssertTrue('a bad value changes nothing', Cmd.PathSetOption('accuracy', 'x') <> 'ok');
    AssertEquals(3, Cmd.PathPlanner.AccuracyXY);
  finally
    Cmd.Free;
    Vr.Free;
    Sel.Free;
  end;
end;

// 6 bytes a step: X and Y low byte first, Z signed, the direction (8 for a link).
procedure TUoWrapPathTests.TestPathPackedLayout;
var
  Sel : TUOSel;
  Vr  : TUOVar;
  Cmd : TUOCmd;
  S   : String;
begin
  Sel := TUOSel.Create;
  Vr := TUOVar.Create(Sel);
  Cmd := TUOCmd.Create(Sel, Vr, @NoWaitDelay);
  try
    AssertEquals('no plan, no bytes', '', Cmd.PathPacked);
    SetLength(Cmd.PathPlanner.Steps, 2);
    Cmd.PathPlanner.StepCount := 2;
    Cmd.PathPlanner.Steps[0].X := 2709;
    Cmd.PathPlanner.Steps[0].Y := 511;
    Cmd.PathPlanner.Steps[0].Z := 15;
    Cmd.PathPlanner.Steps[0].Dir := 1;
    Cmd.PathPlanner.Steps[1].X := 300;
    Cmd.PathPlanner.Steps[1].Y := 4000;
    Cmd.PathPlanner.Steps[1].Z := -5;
    Cmd.PathPlanner.Steps[1].Dir := PATH_DIR_LINK;
    S := Cmd.PathPacked;
    AssertEquals(12, Length(S));
    AssertEquals(#$95#$0A#$FF#$01#$0F#$01#$2C#$01#$A0#$0F#$FB#$08, S);
  finally
    Cmd.Free;
    Vr.Free;
    Sel.Free;
  end;
end;

initialization
  RegisterTest(TUoWrapPathTests);
end.
