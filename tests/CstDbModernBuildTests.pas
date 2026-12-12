unit CstDbModernBuildTests;

{ Tests for TCstDB.Update's handling of the relocatable ("modern", DYNAMIC_BASE) client
  builds -- see uoclidata.pas's MODERN section.

  Same fake-client technique as CstDbEventHookTests: a suspended child process with memory
  committed at $400000, here holding just a PE header (MZ/PE signatures, TimeDateStamp,
  DllCharacteristics, one executable section) -- the only things Update reads from a client
  to tell the builds apart. The child is a 64-bit cmd.exe, which has no 32-bit PEB, so
  access.GetImageBase answers its $400000 fallback and the relocation delta is 0 here; the
  non-zero-delta path needs a real WOW64 client (tests\tools / LiveClientTests). }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Windows, fpcunit, testregistry, uoclidata, access, uoselector, uovariables,
  uoevents, uocommands, walkrules, walklive, uogumpreply, uoprops, uogumpelems;

type
  // A TUOCmd that reads the fake client process instead of requiring a selected client window:
  // lets the real buff-bar reader run against memory laid out like the live beta's.
  TFakeClientCmd = class(TUOCmd)
  public
    FakeHandle : Cardinal;
    Reads      : Integer;        // RWV reads so far (prop speed: what one entry read costs)
  protected
    procedure RWV(RW : Cardinal; MemPos : Cardinal; Buf : PChar; Length : Cardinal); override;
    function  ClientAttached : Boolean; override;
  end;

  // The same for TUOVar: lets #EnemyHits read a fake enemy gump.
  TFakeClientVar = class(TUOVar)
  public
    FakeHandle : Cardinal;
  protected
    procedure RWV(RW : Cardinal; MemPos : Cardinal; Buf : PChar; Length : Cardinal); override;
  end;

  // Opens up TUOEvent's protected cave builders so the code they generate can be inspected.
  TCaveEvent = class(TUOEvent)
  public
    procedure CavePrepare(Base : Cardinal);
    function  CaveDrag(Item, Amount : Cardinal) : String;
    function  CaveMacro(Par1, Par2 : Cardinal) : String;
    function  CaveMsg(Obj, Font, Color, Text : Cardinal; Gate : Boolean) : String;
    function  CaveBlock(X,Y,Z,W,H : Integer) : String;
    function  CaveBlockCdecl(X,Y,Z,W,H : Integer) : String;
    function  CaveSteps(N : Integer; Fast : Boolean) : String;
    function  CavePath(X,Y : Cardinal; Z : Integer) : String;
    function  CaveProp(ID : Cardinal; First : Boolean) : String;
    function  CaveReq(const IDs : array of Cardinal; From, Count : Integer) : String;
    function  CaveGumpReply(Gump, VTable, Dtor : Cardinal; const Packet : String) : String;
    function  CaveSendHook(Page, Func : Cardinal; const Orig : String) : String;
    function  CaveSendHookInstall(Func, Page : Cardinal; N : Integer) : String;
  end;

  TCstDbModernBuildTests = class(TTestCase)
  private
    Proc   : TProcessInformation;
    PHnd   : Cardinal;
    Ready  : Boolean;
    Why    : String;
    Cst    : TCstDB;
    Sel    : TUOSel;
    Vr     : TUOVar;
    Ev     : TCaveEvent;
    Cmd    : TFakeClientCmd;
    procedure Eq(const Msg : String; Expected, Actual : Int64);
    procedure OpenCave;
    procedure PutStr(Addr : Cardinal; const S : String);
    procedure PutWide(Addr : Cardinal; const W : UnicodeString);
    procedure PutDouble(Addr : Cardinal; D : Double);
    procedure PutGridSignatures;
    procedure PutNode(Addr, Left, Right, Key, Value : Cardinal);
    procedure PutBuffEntry(Addr, ID : Cardinal; Dur, TimerID : Integer; Title, Desc : Cardinal;
      const DescArgs : UnicodeString);
    procedure OpenBuffWorld(Stamp : Cardinal; GumpName : String = 'BuffIcons Gump');
    procedure WriteHeader(Stamp : Cardinal; DllChars : Word; CodeSize : Cardinal = $2D8548);
    procedure PutBytes(Addr : Cardinal; const Bytes : array of Byte);
    procedure PutDWord(Addr, Value : Cardinal);
    procedure PutObj(Modern : Boolean; At, ID, Graphic, Kind, Cont, Layer, Next : Cardinal);
    procedure OpenMountWorld(Modern : Boolean);
    function  FindScanned(ID : Cardinal) : Boolean;
    procedure CheckLiveObjectsTellTheMount(Modern : Boolean);
    procedure CheckItemSnapshot(Modern : Boolean);
    function  OpenEnemyGump(Modern : Boolean) : TFakeClientVar;
    procedure PutEnemyHits(Modern : Boolean; Max, Cur : Cardinal);
    procedure OpenStatusGump(Modern : Boolean);
    procedure OpenGumpWorld(Modern : Boolean; const Ver : String = '7.0.117.1');
    procedure PutGumpElems;
    procedure CheckGumpRead;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestImageInfoReadsHeader;
    procedure TestKnownModernBuildGetsItsOwnAddresses;
    procedure TestNextBetaOverridesOnlyItsMovedDistances;
    procedure TestBeta118132GetsItsRearrangedCluster;
    procedure TestBeta118132ReadsTheGameAreaHeightBeforeItsWidth;
    procedure TestBeta119GetsItsOwnLayout;
    procedure TestBeta119FindsItsChangedFunctionsByScanning;
    procedure TestBeta119MacroCaveHandsTheExecutorItsRegisters;
    procedure TestUnknownModernBuildNeverInheritsFixedBaseAddresses;
    procedure TestFixedBaseBuildIsUntouched;
    procedure TestUnknownModernBuildFindsItsHookByScanning;
    procedure TestHookIsInTheTickFunctionNotItsTwin;
    procedure TestNextBetaFindsItsChangedFunctionsByScanning;
    procedure TestHookAddressThatIsNotACallIsRefused;
    procedure TestDragCaveReturnsToItsOwnFinalRet;
    procedure TestMacroCaveReturnsToItsRestoreCode;
    procedure TestBeta118132MacroCaveZeroesTheIndexBeforeTheTable;
    procedure TestMessageCaveJumpsAndCallsLandCorrectly;
    procedure TestBlockInfoCaveFitsBeforeItsData;
    procedure TestBlockInfoCdeclCavePassesTheSixthArgument;
    procedure TestStepInfoCaveCallsEachEntry;
    procedure TestPropertyCaveBranchesToTheRequest;
    procedure TestPathfindCaveLayout;
    // item properties (scanprops, port addition)
    procedure TestPropRequestCaveCallsOnlyTheRequestFastcall;
    procedure TestPropRequestCaveCallsOnlyTheRequestCdecl;
    procedure TestPropCacheIsFoundByScanningOnFixedBase;
    procedure TestPropCacheIsFoundByScanningOnModern;
    procedure TestPropCacheEntriesAreReadFromTheClientsMemory;
    // buff bar (port addition)
    procedure TestModernLayoutHasTheBuffBarConstants;
    procedure TestBuffBarIsReadFromTheClientsMemory;
    procedure TestBuffBarRefreshFollowsTheSelectedBuff;
    procedure TestBuffBarFilterKeepsOnlyThatIcon;
    procedure TestBuffBarNeedsTheBuffWindow;
    procedure TestBuffBarUnsupportedOnABuildWithoutVerifiedAddresses;
    procedure TestBuffBarRejectsAVectorThatIsNotWholeEntries;
    procedure TestUnknownModernBuildFindsTheBuffBarAddressesByScanning;
    // buff bar on the fixed-base clients
    procedure TestFixedBaseBuffBarLayoutAndScan;
    procedure TestFixedBaseBuffBarIsReadWithItsOwnContainerLayout;
    procedure TestFixedBaseBuildWithoutTheScannedAddressesHasNoBuffBar;
    // skill arrays
    procedure TestUnknownModernBuildFindsTheSkillArraysByScanning;
    procedure TestSkillArraysFallbackPattern;
    procedure TestSkillValuesComeFromTheirOwnArrays;
    // house pieces (the pathfinder's live overlay)
    procedure TestUnknownModernBuildFindsTheMultiListByScanning;
    procedure TestFixedBaseFindsTheWorldGridByScanning;
    procedure TestOlderFixedBaseGetsTheGridLayoutToo;
    procedure TestPathLiveObjectsReadsTheMultiList;
    procedure TestPathLiveObjectsReadsHousePiecesFromTheWorldGrid;
    // the mount and the equip layer (#MountID, #MountType, #FindLayer)
    procedure TestCharMountFindsTheMountOnAFixedBaseClient;
    procedure TestCharMountFindsTheMountOnAModernClient;
    procedure TestScanItemsKeepsTheLayerOfWornItemsOnly;
    procedure TestItemSnapshotOnAFixedBaseClient;
    procedure TestItemSnapshotOnAModernClient;
    procedure TestLiveObjectsTellTheMountOnAFixedBaseClient;
    procedure TestLiveObjectsTellTheMountOnAModernClient;
    // #EnemyHits: current hits / maximum hits, as the shard sent them
    procedure TestEnemyHitsIsAPercentOnAFixedBaseClient;
    procedure TestEnemyHitsIsAPercentOnAModernClient;
    procedure TestEnemyHitsIsNAWithoutAnEnemyGump;
    procedure TestNextBetaFindsTheAttackBarByScanning;
    // beta 7.0.117.31: the lifted item, the notoriety, the status gump's hits
    procedure TestNextBetaReadsTheLiftedItem;
    procedure TestContHPOnAFixedBaseClient;
    procedure TestContHPOnAModernClient;
    // the gump list (ScanGumps, port addition)
    procedure TestModernLayoutHasTheGumpFields;
    procedure TestScanGumpsReadsEveryTopLevelGump;
    procedure TestScanGumpsOnAModernClient;
    procedure TestScanGumpsFilters;
    procedure TestScanGumpsCopiesTheValuesAtScanTime;
    procedure TestFindLiveGumpReadsTheGumpAsItIsNow;
    procedure TestGumpFieldsReadNAWhereTheTableHasNone;
    procedure TestGumpReadOnAFixedBaseClient;
    procedure TestGumpReadOnAModernClient;
    procedure TestGumpReadIsGoneOnceTheGumpChanges;
    procedure TestGumpReadOtherAnswers;
    // answering a server gump (exevent GumpReply, port addition)
    procedure TestGumpReplyCaveSendsThenDeletesTheWindow;
    procedure TestGumpReplyCaveWithoutTheDeleteIsSendExEvents;
    procedure TestGumpReplyCaveOnAFixedBaseClient;
    procedure TestSendGumpReplyNeedsTheGumpOpenNow;
    procedure TestSendGumpReplyRefusesABuildWithoutTheOffsets;
    // the click hook on E_SENDPACKET (port addition)
    procedure TestSendHookCopiesB1PacketsAndJumpsBack;
    procedure TestSendHookInstallWritesTheJmp;
    procedure TestHookedBetaSendFunctionIsStillFoundByScanning;
  end;

implementation

procedure TFakeClientCmd.RWV(RW : Cardinal; MemPos : Cardinal; Buf : PChar; Length : Cardinal);
begin
  if RW=Read then
  begin
    Inc(Reads);
    ZeroMemory(Buf, Length);
    ReadMem(FakeHandle, MemPos, Buf, Length);
  end
  else WriteMem(FakeHandle, MemPos, Buf, Length);
end;
function TFakeClientCmd.ClientAttached : Boolean; begin Result:=True; end;

procedure TFakeClientVar.RWV(RW : Cardinal; MemPos : Cardinal; Buf : PChar; Length : Cardinal);
begin
  if RW=Read then
  begin
    ZeroMemory(Buf, Length);
    ReadMem(FakeHandle, MemPos, Buf, Length);
  end
  else WriteMem(FakeHandle, MemPos, Buf, Length);
end;

procedure TCaveEvent.CavePrepare(Base : Cardinal);
begin
  BaseAddr:=Base;
end;
function TCaveEvent.CaveDrag(Item, Amount : Cardinal) : String;  begin Result:=DragFastCode(Item,Amount); end;
function TCaveEvent.CaveMacro(Par1, Par2 : Cardinal) : String;   begin Result:=MacroFastCode(Par1,Par2); end;
function TCaveEvent.CaveMsg(Obj, Font, Color, Text : Cardinal; Gate : Boolean) : String;
begin Result:=NewMessageObject(Obj,Font,Color,Text,Gate); end;
function TCaveEvent.CaveBlock(X,Y,Z,W,H : Integer) : String;     begin Result:=BlockInfoFastCode(X,Y,Z,W,H); end;
function TCaveEvent.CaveBlockCdecl(X,Y,Z,W,H : Integer) : String; begin Result:=BlockInfoCode(X,Y,Z,W,H); end;
function TCaveEvent.CaveSteps(N : Integer; Fast : Boolean) : String; begin Result:=StepInfoCode(N,Fast); end;
function TCaveEvent.CavePath(X,Y : Cardinal; Z : Integer) : String; begin Result:=PathfindFastCode(X,Y,Z); end;
function TCaveEvent.CaveProp(ID : Cardinal; First : Boolean) : String; begin Result:=PropFastCode(ID,First); end;
function TCaveEvent.CaveReq(const IDs : array of Cardinal; From, Count : Integer) : String;
begin Result:=PropReqCode(IDs,From,Count); end;
function TCaveEvent.CaveGumpReply(Gump, VTable, Dtor : Cardinal; const Packet : String) : String;
begin Result:=GumpReplyCode(Gump,VTable,Dtor,Packet); end;
function TCaveEvent.CaveSendHook(Page, Func : Cardinal; const Orig : String) : String;
begin Result:=SendHookCode(Page,Func,Orig); end;
function TCaveEvent.CaveSendHookInstall(Func, Page : Cardinal; N : Integer) : String;
begin Result:=SendHookInstallCode(Func,Page,N); end;

const
  ImageBase   = $400000;
  KnownStamp  = $6AC94360;         // the 7.0.117.1 beta in uoclidata.pas's ModernBuilds
  PEOffset    = $80;

////////////////////////////////////////////////////////////////////////////////
procedure TCstDbModernBuildTests.WriteHeader(Stamp : Cardinal; DllChars : Word; CodeSize : Cardinal);
var
  H : array[0..$1FF] of Byte;
  P : Cardinal;
begin
  FillChar(H, SizeOf(H), 0);
  PWord(@H[0])^ := $5A4D;                              // MZ
  PCardinal(@H[$3C])^ := PEOffset;
  PCardinal(@H[PEOffset])^ := $00004550;               // PE\0\0
  PWord(@H[PEOffset + 6])^ := 1;                       // NumberOfSections
  PCardinal(@H[PEOffset + 8])^ := Stamp;
  PWord(@H[PEOffset + 20])^ := $E0;                    // SizeOfOptionalHeader
  PCardinal(@H[PEOffset + 24 + 28])^ := ImageBase;
  PCardinal(@H[PEOffset + 24 + 56])^ := $1AF8000;
  PWord(@H[PEOffset + 24 + 70])^ := DllChars;
  P := PEOffset + 24 + $E0;                            // first (and only) section header
  PCardinal(@H[P + 8])^ := CodeSize;                   // VirtualSize
  PCardinal(@H[P + 12])^ := $1000;                     // VirtualAddress
  PCardinal(@H[P + 36])^ := $60000020;                 // code | execute | read
  AssertTrue('write fake PE header', WriteMem(PHnd, ImageBase, PChar(@H[0]), SizeOf(H)));
end;

////////////////////////////////////////////////////////////////////////////////
procedure TCstDbModernBuildTests.PutBytes(Addr : Cardinal; const Bytes : array of Byte);
begin
  AssertTrue('write fake client memory', WriteMem(PHnd, Addr, PChar(@Bytes[0]), Length(Bytes)));
end;

////////////////////////////////////////////////////////////////////////////////
procedure TCstDbModernBuildTests.PutDWord(Addr, Value : Cardinal);
begin
  AssertTrue('write fake client memory', WriteMem(PHnd, Addr, PChar(@Value), 4));
end;

////////////////////////////////////////////////////////////////////////////////
procedure TCstDbModernBuildTests.SetUp;
var
  SI   : TStartupInfo;
  Path : String;
begin
  Cst := TCstDB.Create;
  Sel := nil;
  Vr := nil;
  Ev := nil;
  Cmd := nil;
  Ready := False;
  PHnd := 0;
  ZeroMemory(@Proc, SizeOf(Proc));
  ZeroMemory(@SI, SizeOf(SI));
  SI.cb := SizeOf(SI);

  Path := SysUtils.GetEnvironmentVariable('SystemRoot') + '\System32\cmd.exe';
  if not CreateProcess(PChar(Path), nil, nil, nil, False, CREATE_SUSPENDED, nil, nil, SI, Proc) then
  begin
    Why := 'Cannot start helper process (Win32 error ' + IntToStr(GetLastError) + ').';
    Exit;
  end;
  PHnd := Proc.hProcess;

  if VirtualAllocEx(PHnd, Pointer(ImageBase), $660000, MEM_RESERVE or MEM_COMMIT,
                    PAGE_READWRITE) = nil then
  begin
    Why := 'Cannot map the fake client image at $400000 (Win32 error ' +
           IntToStr(GetLastError) + ').';
    Exit;
  end;
  Ready := True;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TCstDbModernBuildTests.TearDown;
begin
  if Cmd<>nil then Cmd.Free;               // TUOCmd.Free hides TObject.Free too
  Ev.Free;
  if Vr<>nil then Vr.Free;                 // TUOVar.Free is not nil-safe (it hides TObject.Free)
  if Sel<>nil then Sel.Free;
  if Proc.hProcess <> 0 then
  begin
    TerminateProcess(Proc.hProcess, 0);
    CloseHandle(Proc.hThread);
    CloseHandle(Proc.hProcess);
  end;
  Cst.Free;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TCstDbModernBuildTests.TestImageInfoReadsHeader;
var
  Info : TImageInfo;
begin
  if not Ready then Ignore(Why);
  WriteHeader(KnownStamp, $8140);

  AssertTrue('header recognised', ReadImageInfo(PHnd, Info));
  AssertEquals('base', Cardinal(ImageBase), Info.Base);
  AssertEquals('stamp', KnownStamp, Info.TimeDateStamp);
  AssertEquals('dll characteristics', Word($8140), Info.DllChars);
  AssertEquals('code start', Cardinal(ImageBase + $1000), Info.CodeStart);
  AssertEquals('code end', Cardinal(ImageBase + $1000 + $2D8548), Info.CodeEnd);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TCstDbModernBuildTests.TestKnownModernBuildGetsItsOwnAddresses;
begin
  if not Ready then Ignore(Why);
  WriteHeader(KnownStamp, $8140);
  PutBytes($57C6F9, [$E8]);                           // the `call` the table says is the hook site

  Cst.Update('7.0.117.1', PHnd);

  AssertTrue('modern', Cst.ISMODERN);
  AssertEquals('image base', Cardinal(ImageBase), Cst.IMAGEBASE);
  AssertEquals('C_CHARPTR', Cardinal($00B33F44), Cst.CHARPTR);        // not the fixed-base $00A590C4
  AssertEquals('C_JOURNALPTR', Cardinal($00C8B8BC), Cst.JOURNALPTR);
  AssertEquals('E_REDIR', Cardinal($0057C6F9), Cst.EREDIR);
  AssertEquals('E_OLDDIR', Cardinal($006A1160), Cst.EOLDDIR);
  AssertEquals('B_ITEMID', Cardinal($118), Cst.BITEMID);
  AssertEquals('B_POS', Cardinal($48), Cst.BPOS);
  AssertEquals('F_SENDTHISCALL', Cardinal(1), Cst.FSENDTHISCALL);
  AssertEquals('C_LHANDID', Cardinal($00B01820), Cst.LHANDID);
  AssertEquals('last target id lives at its own offset', Cardinal($24), Cst.BLTARGID);
  AssertEquals('last skill sits BEFORE the cluster base', Cardinal($FFFFFE4C), Cst.BLSKILL);
  AssertEquals('window top is declared before its left', Cardinal($FFFFFFFC), Cst.BCLITOP);
  AssertEquals('E_MACROTAB', Cardinal($00B01848), Cst.EMACROTAB);
  AssertEquals('shop gump: first line pointer', Cardinal($15C), Cst.BSHOPCURRENT);
  AssertEquals('shop line: link', Cardinal($7C), Cst.BSHOPNEXT);
  AssertEquals('shop line: price', Cardinal($30), Cst.BSHOPPRICE);
  AssertEquals('bill gump: first entry', Cardinal($170), Cst.BBILLFIRST);
  AssertEquals('gump list link is inherited', Cardinal($58), Cst.BCONTNEXT);
  AssertEquals('notoriety byte', Cardinal($20C), Cst.BFINDREP);
  AssertEquals('lifted type: layout', Cardinal($FFFFFFDC), Cst.BLLIFTEDTYPE);
  AssertEquals('lifted flag: layout', Cardinal($34), Cst.BLLIFTEDKIND);
  AssertEquals('enemy bar: current hits', Cardinal($154), Cst.BENEMYHPVAL);
  AssertEquals('client language string', Cardinal($200), Cst.BLANG);
  AssertEquals('left hand item for macro 24', Cardinal($18), Cst.BLHAND);
  AssertEquals('right hand item for macro 24', Cardinal($1C), Cst.BRHAND);
  AssertEquals('skills: base values ("Show Real")', Cardinal($007EEB60), Cst.SKILLSPOS);
  AssertEquals('skills: values with bonuses sit BEFORE them', Cardinal($FFFFFF80), Cst.BSKILLDIST);
  AssertEquals('skills: caps', Cardinal($007EEA60), Cst.SKILLCAPS);
end;

////////////////////////////////////////////////////////////////////////////////
// The 7.0.118.132 beta ($6AE4B775): its own distances in the last-action cluster and the lifted item, the
// right hand 4 after the left one (at C_LHANDID itself), the rest from the layout and the scan.
procedure TCstDbModernBuildTests.TestBeta118132GetsItsRearrangedCluster;
begin
  if not Ready then Ignore(Why);
  WriteHeader($6AE4B775, $8140);
  Cst.Update('7.0.118.132', PHnd);
  AssertTrue('modern', Cst.ISMODERN);
  AssertEquals('client language string', Cardinal($20C), Cst.BLANG);
  AssertEquals('last spell', Cardinal($194), Cst.BLSPELL);
  AssertEquals('last skill', Cardinal($FFFFFE30), Cst.BLSKILL);
  AssertEquals('last target X/Y/Z', Cardinal($01588EB0), Cst.BLTARGX);
  AssertEquals('last target id', Cardinal($8), Cst.BLTARGID);
  AssertEquals('last target tile', Cardinal($18), Cst.BLTARGTILE);
  AssertEquals('last target kind', Cardinal($14), Cst.BLTARGKIND);
  AssertEquals('left hand before the base', Cardinal($FFFFFFFC), Cst.BLHAND);
  AssertEquals('right hand at the base itself', Cardinal(0), Cst.BRHAND);
  AssertEquals('next-container X $80 before its Y', Cardinal($FFFFFF80), Cst.BNEXTCX);
  AssertEquals('tithing points', Cardinal($FFFFFFFC), Cst.BTITHE);
  AssertEquals('target callback pointer', Cardinal($3230), Cst.BTARGPROC);
  AssertEquals('lifted type $18 after the id', Cardinal($FFFFFFE8), Cst.BLLIFTEDTYPE);
  AssertEquals('lifted flag', Cardinal($1C), Cst.BLLIFTEDKIND);
  AssertEquals('notoriety at object + $32C', Cardinal($214), Cst.BFINDREP);
  AssertEquals('B_ITEMID: layout', Cardinal($118), Cst.BITEMID);
  AssertEquals('status gump name: layout', Cardinal($154), Cst.BSTATNAME);
  AssertEquals('C_LHANDID is left to the scan', Cardinal(0), Cst.LHANDID);
  AssertEquals('game area height 4 before its width', Cardinal($FFFFFFFC), Cst.BCLIYRES);
  // the other builds keep their right hand where it was
  WriteHeader($6AD6CEB3, $8140);
  Cst.Update('7.0.117.31', PHnd);
  AssertEquals('.31: right hand from the layout', Cardinal($1C), Cst.BRHAND);
  AssertEquals('.31: game area height 4 after its width', Cardinal(4), Cst.BCLIYRES);
  Cst.Update('7.0.117.1');
  AssertEquals('fixed-base: right hand 4 after the left one, as in EasyUO', Cardinal(4), Cst.BRHAND);
  AssertEquals('fixed-base: left hand at the base', Cardinal(0), Cst.BLHAND);
  AssertEquals('fixed-base: game area height 4 after its width, as in EasyUO', Cardinal(4), Cst.BCLIYRES);
end;

////////////////////////////////////////////////////////////////////////////////
// #CliYRes on the 7.0.118.132 beta: the height is the dword BEFORE the width at C_CLIXRES, and the dword
// after the width is a function pointer the client calls (writing the height there crashed the client,
// self-test 3.07). The beta stamped $6AD6CEB3 keeps the height after the width, as EasyUO expects.
procedure TCstDbModernBuildTests.TestBeta118132ReadsTheGameAreaHeightBeforeItsWidth;
const
  Area = $0085BE68;                                    // C_CLIXRES: the width
var
  V   : TFakeClientVar;
  Buf : Cardinal;
begin
  if not Ready then Ignore(Why);
  WriteHeader($6AE4B775, $8140, $2000);
  // mov ecx,[Area] / cmovg ecx,eax / ...: ScannerTable_Modern's second C_CLIXRES line
  PutBytes($401100, [$8B,$0D,$68,$BE,$85,$00,$0F,$4F,$C8,$89,$7C,$24,$10,$C7,$44,$24,$14,$00,$00,$00,$00,
                     $89,$4C,$24,$18,$8D,$4C,$24,$1C]);
  PutDWord(Area - 4, 600);
  PutDWord(Area, 800);
  PutDWord(Area + 4, $00765410);                       // the function pointer after the width
  Sel := TUOSel.Create;
  Sel.CstDB.Update('7.0.118.132', PHnd);
  V := TFakeClientVar.Create(Sel);
  V.FakeHandle := PHnd;
  Vr := V;
  Eq('C_CLIXRES', Area, Sel.CstDB.CLIXRES);
  Eq('#CliXRes', 800, V.CliXRes);
  Eq('#CliYRes', 600, V.CliYRes);
  V.CliYRes := 480;
  Eq('#CliYRes written', 480, V.CliYRes);
  Buf := 0;
  AssertTrue('read the height', ReadMem(PHnd, Area - 4, PChar(@Buf), 4));
  Eq('the height before the width holds the write', 480, Buf);
  AssertTrue('read the pointer', ReadMem(PHnd, Area + 4, PChar(@Buf), 4));
  Eq('the function pointer after the width is untouched', $00765410, Buf);

  // the beta stamped $6AD6CEB3: the height after the width
  WriteHeader($6AD6CEB3, $8140, $2000);
  PutDWord(Area + 4, 768);
  Sel.CstDB.Update('7.0.117.31', PHnd);
  Eq('.31: C_CLIXRES', Area, Sel.CstDB.CLIXRES);
  Eq('.31: #CliYRes after the width', 768, V.CliYRes);
end;

////////////////////////////////////////////////////////////////////////////////
// The 7.0.119.0 beta ($6AFC93F7): the first build whose object layout moved (the serial at object
// + $120), its own last-action cluster, lifted item, window top and walk-to prologue. Another build
// read afterwards gets its own values back: a per-build row must never leak into the next client.
procedure TCstDbModernBuildTests.TestBeta119GetsItsOwnLayout;
begin
  if not Ready then Ignore(Why);
  WriteHeader($6AFC93F7, $8140);
  Cst.Update('7.0.119.0', PHnd);
  AssertTrue('modern', Cst.ISMODERN);
  Eq('serial at object + $120', $120, Cst.BITEMID);
  Eq('notoriety at object + $338', $218, Cst.BFINDREP);
  Eq('client language string', $50, Cst.BLANG);
  Eq('last spell', $FFFFFFC8, Cst.BLSPELL);
  Eq('last skill', $FFFFFFB8, Cst.BLSKILL);
  Eq('last target X/Y/Z', $015895F8, Cst.BLTARGX);
  Eq('last target id', $14, Cst.BLTARGID);
  Eq('last target tile', $38, Cst.BLTARGTILE);
  Eq('last target kind', $40, Cst.BLTARGKIND);
  Eq('left hand', $24, Cst.BLHAND);
  Eq('right hand', $28, Cst.BRHAND);
  Eq('next-container X before its Y', $FFFFFFFC, Cst.BNEXTCX);
  Eq('tithing points', $80, Cst.BTITHE);
  Eq('window top $34 before its left', $FFFFFFCC, Cst.BCLITOP);
  Eq('target callback pointer', $2690, Cst.BTARGPROC);
  Eq('lifted type $24 before the id', $24, Cst.BLLIFTEDTYPE);
  Eq('lifted flag $34 before the id', $FFFFFFCC, Cst.BLLIFTEDKIND);
  Eq('macro step index before the table', $FFFFFFFC, Cst.BMACROIDX);
  Eq('walk-to prologue', $26, Cst.BPATHPROLOGUE);
  Eq('B_POS: layout', $48, Cst.BPOS);
  Eq('B_ITEMTYPE: layout', $70, Cst.BITEMTYPE);
  Eq('status gump name: layout', $154, Cst.BSTATNAME);
  Eq('game area height after its width again', 4, Cst.BCLIYRES);
  Eq('C_LHANDID is left to the scan', 0, Cst.LHANDID);
  Eq('E_MACROADDR is left to the scan', 0, Cst.EMACROADDR);
  // the beta before it, read next, has its own values again
  WriteHeader($6AE4B775, $8140);
  Cst.Update('7.0.118.132', PHnd);
  Eq('.132: serial at object + $118', $118, Cst.BITEMID);
  Eq('.132: notoriety', $214, Cst.BFINDREP);
  Eq('.132: last target kind', $14, Cst.BLTARGKIND);
  Eq('.132: window top from the layout', $FFFFFFFC, Cst.BCLITOP);
  Eq('.132: walk-to prologue from the layout', $28, Cst.BPATHPROLOGUE);
  // and a build this file does not know gets the layout
  WriteHeader($6AFC93F7 + 1, $8140);
  Cst.Update('7.0.119.0', PHnd);
  Eq('unknown: serial from the layout', $118, Cst.BITEMID);
  Eq('unknown: language from the layout', $200, Cst.BLANG);
end;

////////////////////////////////////////////////////////////////////////////////
// The nine fields the older patterns no longer found on the 7.0.119.0 beta, from that build's own bytes
// (copied from the exe, absolute operands as they are there): the six functions whose start changed must
// be found where they are laid, and the three globals read from the operand the pattern points at.
procedure TCstDbModernBuildTests.TestBeta119FindsItsChangedFunctionsByScanning;
begin
  if not Ready then Ignore(Why);
  WriteHeader($6AFC93F7, $8140, $2000);               // code = $401000..$403000
  // E_MACROADDR $6A7510: frame $2090, then `lea eax,[edx+edx*4]; mov edi,1; lea esi,[ecx+eax*4]`
  PutBytes($401100, [$55,$8B,$EC,$6A,$FF,$68,$9C,$10,$89,$00,$64,$A1,$00,$00,$00,$00,$50,$B8,$90,$20,
                     $00,$00,$E8,$55,$C5,$10,$00,$A1,$2C,$3E,$A4,$00,$33,$C5,$89,$45,$F0,$56,$57,$50,
                     $8D,$45,$F4,$64,$A3,$00,$00,$00,$00,$8D,$04,$92,$BF,$01,$00,$00,$00,$8D,$34,$81,
                     $8B,$46,$18]);
  // E_CONTTOP $67E9B0: `call [eax+$1B0]`
  PutBytes($401200, [$55,$8B,$EC,$83,$E4,$F8,$83,$EC,$2C,$53,$56,$8B,$F1,$57,$8B,$06,$FF,$90,$B0,$01,
                     $00,$00,$85,$C0]);
  // E_DRAGADDR $6DFC30: frame $14, `mov ebx,edx; mov esi,ecx; cmp byte [g],0`
  PutBytes($401300, [$55,$8B,$EC,$6A,$FF,$68,$08,$4E,$89,$00,$64,$A1,$00,$00,$00,$00,$50,$83,$EC,$14,
                     $A1,$2C,$3E,$A4,$00,$33,$C5,$89,$45,$F0,$53,$56,$57,$50,$8D,$45,$F4,$64,$A3,$00,
                     $00,$00,$00,$8B,$DA,$8B,$F1,$80,$3D,$D4,$0D,$30,$02,$00]);
  // C_BLOCKINFO $6C2AA0: `and esp,-8`, frame $1844
  PutBytes($401400, [$55,$8B,$EC,$83,$E4,$F8,$B8,$44,$18,$00,$00,$E8,$D0,$0F,$0F,$00,$A1,$2C,$3E,$A4,
                     $00,$33,$C4,$89,$84,$24,$40,$18,$00,$00]);
  // E_PATHFINDADDR $6BC320: `push ecx` in the prologue
  PutBytes($401500, [$55,$8B,$EC,$6A,$FF,$68,$F0,$27,$89,$00,$64,$A1,$00,$00,$00,$00,$50,$51,$53,$56,
                     $57,$A1,$2C,$3E,$A4,$00,$33,$C5,$50,$8D,$45,$F4,$64,$A3,$00,$00,$00,$00,$80,$3D,
                     $65,$96,$A4,$00,$00]);
  // E_PATHFINDMID $6BC389
  PutBytes($401600, [$0F,$BF,$48,$48,$8B,$15,$E0,$91,$D7,$00,$8B,$35,$14,$8A,$D7,$00,$8B,$3D,$98,$8A,
                     $D7,$00,$8B,$1D,$9C,$8A,$D7,$00,$89,$4D,$F0,$0F,$BF,$48,$4A]);
  // C_CURSORKIND, read at $4C706D: movzx eax, byte [$D7996F]
  PutBytes($401700, [$0F,$BF,$40,$4C,$89,$46,$1C,$0F,$B6,$05,$6F,$99,$D7,$00,$89,$46,$20,$8B,$57,$04]);
  // C_LLIFTEDID, at $42774F: cmp ecx,[edx+$120] ... cmp [$DAAF4C],ecx
  PutBytes($401800, [$3B,$8A,$20,$01,$00,$00,$75,$5D,$8B,$C2,$85,$C0,$0F,$85,$AA,$00,$00,$00,$39,$0D,
                     $4C,$AF,$DA,$00,$0F,$84,$9E,$00,$00,$00]);
  // C_CLILOC, at $4414DE: mov esi,[$A64970]; test esi,esi
  PutBytes($401900, [$64,$A3,$00,$00,$00,$00,$80,$3D,$5F,$B9,$A5,$00,$00,$0F,$84,$91,$01,$00,$00,$E8,
                     $6A,$44,$26,$00,$8B,$35,$70,$49,$A6,$00,$85,$F6]);

  Cst.Update('7.0.119.0', PHnd);

  Eq('E_MACROADDR', $401100, Cst.EMACROADDR);
  Eq('E_CONTTOP', $401200, Cst.ECONTTOP);
  Eq('E_DRAGADDR', $401300, Cst.EDRAGADDR);
  Eq('C_BLOCKINFO', $401400, Cst.BLOCKINFO);
  Eq('E_PATHFINDADDR', $401500, Cst.EPATHFINDADDR);
  Eq('E_PATHFINDMID', $401600, Cst.EPATHFINDMID);
  Eq('C_CURSORKIND', $00D7996F, Cst.CURSORKIND);
  Eq('C_LLIFTEDID', $00DAAF4C, Cst.LLIFTEDID);
  Eq('C_CLILOC', $00A64970, Cst.CLILOC);
end;

////////////////////////////////////////////////////////////////////////////////
// The beta stamped $6AD6CEB3 lists only the distances between two globals that moved in it: it
// gets those, the rest of the layout, and no address at all (the scan finds them).
procedure TCstDbModernBuildTests.TestNextBetaOverridesOnlyItsMovedDistances;
begin
  if not Ready then Ignore(Why);
  WriteHeader($6AD6CEB3, $8140);

  Cst.Update('7.0.117.31', PHnd);

  AssertTrue('modern', Cst.ISMODERN);
  AssertEquals('client language string', Cardinal($1E8), Cst.BLANG);
  AssertEquals('last spell now sits AFTER the cluster base', Cardinal($1B0), Cst.BLSPELL);
  AssertEquals('last skill now sits AFTER the cluster base', Cardinal($1A8), Cst.BLSKILL);
  AssertEquals('last target X/Y/Z', Cardinal($01588F20), Cst.BLTARGX);
  AssertEquals('next-container X is declared before its Y', Cardinal($FFFFFFFC), Cst.BNEXTCX);
  AssertEquals('target callback pointer', Cardinal($678), Cst.BTARGPROC);
  AssertEquals('lifted type $30 after the id', Cardinal($FFFFFFD0), Cst.BLLIFTEDTYPE);
  AssertEquals('lifted flag', Cardinal($44), Cst.BLLIFTEDKIND);
  AssertEquals('notoriety at object + $32C', Cardinal($214), Cst.BFINDREP);
  AssertEquals('enemy bar: layout', Cardinal($154), Cst.BENEMYHPVAL);
  AssertEquals('status gump name: layout', Cardinal($154), Cst.BSTATNAME);
  AssertEquals('last target id: layout', Cardinal($24), Cst.BLTARGID);
  AssertEquals('last target tile: layout', Cardinal($20), Cst.BLTARGTILE);
  AssertEquals('last target kind: layout', Cardinal($30), Cst.BLTARGKIND);
  AssertEquals('tithing points: layout', Cardinal($7C), Cst.BTITHE);
  AssertEquals('B_ITEMID: layout', Cardinal($118), Cst.BITEMID);
  AssertEquals('no skill array distance until the scan finds it', Cardinal(0), Cst.BSKILLDIST);
  AssertEquals('C_LHANDID is left to the scan', Cardinal(0), Cst.LHANDID);
  AssertEquals('C_CHARPTR is left to the scan', Cardinal(0), Cst.CHARPTR);
  AssertEquals('E_REDIR is left to the scan', Cardinal(0), Cst.EREDIR);
end;

////////////////////////////////////////////////////////////////////////////////
// A different build of the same version number must not be handed this beta's code
// addresses (nor the older build's): E_* are patched into the client's machine code.
procedure TCstDbModernBuildTests.TestUnknownModernBuildNeverInheritsFixedBaseAddresses;
begin
  if not Ready then Ignore(Why);
  WriteHeader(KnownStamp + 1, $8140);

  Cst.Update('7.0.117.1', PHnd);

  AssertTrue('modern', Cst.ISMODERN);
  AssertEquals('C_CHARPTR', Cardinal(0), Cst.CHARPTR);
  AssertEquals('C_SYSMSG', Cardinal(0), Cst.SYSMSG);
  AssertEquals('E_REDIR', Cardinal(0), Cst.EREDIR);
  AssertEquals('E_SENDPACKET', Cardinal(0), Cst.ESENDPACKET);
  AssertEquals('layout still applies', Cardinal($118), Cst.BITEMID);
  AssertEquals('tithing points offset (#tp)', Cardinal($7C), Cst.BTITHE);
  AssertEquals('no skill array distance until the scan finds it', Cardinal(0), Cst.BSKILLDIST);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TCstDbModernBuildTests.TestFixedBaseBuildIsUntouched;
begin
  if not Ready then Ignore(Why);
  WriteHeader(KnownStamp, $0000);                       // no DYNAMIC_BASE
  PutBytes($5AFC6D, [$E8]);

  Cst.Update('7.0.117.1', PHnd);

  AssertFalse('modern', Cst.ISMODERN);
  AssertEquals('C_CHARPTR', Cardinal($00A590C4), Cst.CHARPTR);
  AssertEquals('E_REDIR', Cardinal($005AFC6D), Cst.EREDIR);
  AssertEquals('B_ITEMID', Cardinal($A8), Cst.BITEMID);
  AssertEquals('B_POS (legacy default)', Cardinal($24), Cst.BPOS);
  AssertEquals('F_SENDTHISCALL', Cardinal(0), Cst.FSENDTHISCALL);
  // The legacy distances inside the last-target cluster are untouched.
  AssertEquals('legacy last target id offset', Cardinal($18), Cst.BLTARGID);
  AssertEquals('legacy last spell offset', Cardinal($10), Cst.BLSPELL);
  AssertEquals('legacy last skill offset', Cardinal($14), Cst.BLSKILL);
  AssertEquals('legacy window top offset', Cardinal(4), Cst.BCLITOP);
  AssertEquals('legacy game area height offset', Cardinal(4), Cst.BCLIYRES);
  AssertEquals('legacy next-container X offset', Cardinal(4), Cst.BNEXTCX);
  AssertEquals('E_MACROTAB', Cardinal(0), Cst.EMACROTAB);
  AssertEquals('buff bar: icon vector of the fixed-base builds', Cardinal($D0), Cst.BBUFFVEC);
  AssertEquals('buff bar: icon entry size', Cardinal($1B0), Cst.BBUFFSIZE);
  AssertEquals('buff bar: tree head sits behind a proxy', Cardinal(4), Cst.BSTLHEAD);
  AssertEquals('buff bar: cliloc node key', Cardinal($0C), Cst.BCLILOCKEY);
  AssertEquals('no cliloc address until the scan finds it', Cardinal(0), Cst.CLILOC);
  AssertEquals('no buff timer address until the scan finds it', Cardinal(0), Cst.BUFFTIMERS);
end;

////////////////////////////////////////////////////////////////////////////////
// The hook's signature from ScannerTable_Modern (the `call __alldiv` in the tick function), laid
// into a fake code section with the wildcard bytes (the rel32) filled in: a build this file has
// no addresses for must still find E_REDIR/E_OLDDIR by scanning, and nothing else.
procedure TCstDbModernBuildTests.TestUnknownModernBuildFindsItsHookByScanning;
const
  CallAt  = $401212;                 // where the E8 lands: pattern start + 12
  Target  = $004F1160;               // the function the call goes to
begin
  if not Ready then Ignore(Why);
  WriteHeader(KnownStamp + 1, $8140, $2000);          // code = $401000..$403000
  PutBytes(CallAt - 12, [$6A,$00,$68,$E8,$03,$00,$00,$FF,$75,$C8,$6A,$00,$E8]);
  PutDWord(CallAt + 1, Target - (CallAt + 5));
  PutBytes(CallAt + 5, [$8B,$F0,$B8,$59,$17,$B7,$D1,$F7,$65,$C4]);

  Cst.Update('7.0.117.1', PHnd);

  AssertEquals('E_REDIR', Cardinal(CallAt), Cst.EREDIR);
  AssertEquals('E_OLDDIR', Cardinal(Target), Cst.EOLDDIR);
  AssertEquals('nothing else is guessed', Cardinal(0), Cst.CHARPTR);
end;

////////////////////////////////////////////////////////////////////////////////
// In the beta stamped $6AD6CEB3 the tick function's single-caller twin has the same bytes around
// its `call __alldiv` ($592779, before the tick function's at $592B8D) and differs only after it.
// Both are laid in that order, byte for byte (the call's rel32 set per site): the hook must land
// in the tick function, and E_OLDDIR must be that call's target.
procedure TCstDbModernBuildTests.TestHookIsInTheTickFunctionNotItsTwin;
const
  TwinCall = $40110C;
  TickCall = $40130C;
  TwinTarget = $004F2000;
  TickTarget = $004F1160;
begin
  if not Ready then Ignore(Why);
  WriteHeader(KnownStamp + 1, $8140, $2000);          // code = $401000..$403000
  PutBytes(TwinCall - 12, [$6A,$00,$68,$E8,$03,$00,$00,$FF,$75,$C8,$6A,$00,$E8,$06,$4B,$12,
                $00,$8B,$F0,$B8,$59,$17,$B7,$D1,$F7,$65,$C4,$6A,$00,$C1,$EA,$0D,
                $03,$F2,$89,$35,$08,$C0,$80,$00,$E8,$B1,$54,$10,$00,$A3,$04,$C0,
                $80,$00,$83,$C4,$04]);
  PutDWord(TwinCall + 1, TwinTarget - (TwinCall + 5));
  PutBytes(TickCall - 12, [$6A,$00,$68,$E8,$03,$00,$00,$FF,$75,$C8,$6A,$00,$E8,$F2,$46,$12,
                $00,$8B,$F0,$B8,$59,$17,$B7,$D1,$F7,$65,$C4,$6A,$00,$C1,$EA,$0D,
                $03,$F2,$89,$35,$08,$C0,$80,$00,$E8,$9D,$50,$10,$00,$8B,$0D,$A0,
                $82,$03,$06,$8B,$FE]);
  PutDWord(TickCall + 1, TickTarget - (TickCall + 5));

  Cst.Update('7.0.117.31', PHnd);

  AssertEquals('E_REDIR: the tick function''s call', Cardinal(TickCall), Cst.EREDIR);
  AssertEquals('E_OLDDIR: that call''s target', Cardinal(TickTarget), Cst.EOLDDIR);
end;

////////////////////////////////////////////////////////////////////////////////
// Three functions whose start changed in the beta stamped $6AD6CEB3, byte for byte from it:
// CNetwork::Send ($434C80), the property request ($424EE0) and the message constructor ($46C2E0).
// That build has no addresses of its own in uoclidata.pas, so they must come from the scan.
procedure TCstDbModernBuildTests.TestNextBetaFindsItsChangedFunctionsByScanning;
const
  SendAt = $401100;
  ReqAt  = $401200;
  MsgAt  = $401300;
begin
  if not Ready then Ignore(Why);
  WriteHeader($6AD6CEB3, $8140, $2000);               // code = $401000..$403000
  PutBytes(SendAt, [$55,$8B,$EC,$53,$56,$57,$8B,$F9,$83,$7F,$04,$FF,$74,$73,$8B,$75,
                $08,$8A,$16,$80,$FA,$FE,$73,$1B,$0F,$B6,$C2,$8D,$04,$40,$0F,$B7,
                $04,$85,$B8,$E8,$7E,$00]);
  PutBytes(ReqAt, [$55,$8B,$EC,$83,$EC,$10,$80,$3D,$40,$DC,$7E,$00,$00,$89,$4D,$FC,
                $74,$05,$E8,$C9,$F8,$FF,$FF,$56,$8D,$45,$FC,$B9,$C0,$17,$F0,$05,
                $50,$8D,$45,$F8,$50,$E8,$C6,$2B,$00,$00]);
  PutBytes(MsgAt, [$55,$8B,$EC,$6A,$FF,$68,$5B,$54,$6C,$00,$64,$A1,$00,$00,$00,$00,
                $50,$81,$EC,$44,$08,$00,$00,$A1,$2C,$BE,$7E,$00,$33,$C5]);

  Cst.Update('7.0.117.31', PHnd);

  AssertEquals('E_SENDPACKET', Cardinal(SendAt), Cst.ESENDPACKET);
  AssertEquals('E_ITEMREQADDR', Cardinal(ReqAt), Cst.EITEMREQADDR);
  AssertEquals('E_SYSMSGADDR', Cardinal(MsgAt), Cst.ESYSMSGADDR);
  AssertEquals('E_EXMSGADDR', Cardinal(MsgAt), Cst.EEXMSGADDR);
end;

////////////////////////////////////////////////////////////////////////////////
// A build whose table says E_REDIR is $57C6F9 but where that address does not hold a `call`
// (a different binary with the same stamp, a patched exe, memory that is not there): InitEvents
// would overwrite five bytes of an unrelated instruction, so the hook is dropped.
procedure TCstDbModernBuildTests.TestHookAddressThatIsNotACallIsRefused;
begin
  if not Ready then Ignore(Why);
  WriteHeader(KnownStamp, $8140, $2000);              // known stamp -> the table's E_REDIR applies
  // ... but the fake client has only zeros at $57C6F9

  Cst.Update('7.0.117.1', PHnd);

  AssertEquals('E_REDIR refused', Cardinal(0), Cst.EREDIR);
  AssertEquals('E_OLDDIR refused', Cardinal(0), Cst.EOLDDIR);
  AssertEquals('the rest of the table still applies', Cardinal($00B33F44), Cst.CHARPTR);
end;

////////////////////////////////////////////////////////////////////////////////
// The cave builders, checked structurally and without a client. Two live crashes came from a fixed
// offset left stale when a variant's code changed length; these assert that every address the code
// pushes, every relative jump/call it makes and every data slot it reads lands where it says.
const
  CaveBase = $00E10600;            // the cave sits at ImageBase+$600; Code starts at CaveBase+$20

function Bt(const S : String; I : Integer) : Byte;       // 0-based byte of a generated string
begin
  Result:=Byte(S[I+1]);
end;

function Dw(const S : String; I : Integer) : Cardinal;   // 0-based little-endian dword
begin
  Result:=Bt(S,I) or (Bt(S,I+1) shl 8) or (Bt(S,I+2) shl 16) or (Bt(S,I+3) shl 24);
end;

function Rel8(const S : String; DispAt : Integer) : Integer;   // 0-based offset a short jump lands on
begin
  Result:=DispAt+1+ShortInt(Bt(S,DispAt));
end;

function CallTarget(const S : String; At : Integer) : Cardinal;  // absolute target of `call rel32` at At
begin
  Result:=Cardinal(CaveBase+$20+At+5+Int64(LongInt(Dw(S,At+1))));
end;

////////////////////////////////////////////////////////////////////////////////
procedure TCstDbModernBuildTests.Eq(const Msg : String; Expected, Actual : Int64);
begin
  AssertEquals(Msg, Expected, Actual);
end;

////////////////////////////////////////////////////////////////////////////////
// A TUOEvent over a UOSel whose CstDB was filled from the fake beta header, cave at CaveBase.
procedure TCstDbModernBuildTests.OpenCave;
begin
  if not Ready then Ignore(Why);
  WriteHeader(KnownStamp, $8140, $2000);
  PutBytes($57C6F9, [$E8]);
  Sel:=TUOSel.Create;
  Sel.CstDB.Update('7.0.117.1', PHnd);
  Vr:=TUOVar.Create(Sel);
  Ev:=TCaveEvent.Create(Sel, Vr, nil);
  Ev.CavePrepare(CaveBase);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TCstDbModernBuildTests.TestDragCaveReturnsToItsOwnFinalRet;
var
  C : String;
begin
  OpenCave;
  C:=Ev.CaveDrag($93878A64, 1000);
  Eq('mov ecx', $B9, Bt(C,0));
  Eq('item', $93878A64, Dw(C,1));
  Eq('mov edx', $BA, Bt(C,5));
  Eq('amount', 1000, Dw(C,6));
  Eq('push below', $68, Bt(C,10));
  Eq('below is the last byte', CaveBase+$20+Length(C)-1, Dw(C,11));
  Eq('...and it is a ret', $C3, Bt(C,Length(C)-1));
  Eq('push func', $68, Bt(C,15));
  Eq('func', Sel.CstDB.EDRAGADDR, Dw(C,16));
  Eq('ret into func', $C3, Bt(C,20));
end;

////////////////////////////////////////////////////////////////////////////////
procedure TCstDbModernBuildTests.TestMacroCaveReturnsToItsRestoreCode;
var
  C   : String;
  Pop : Integer;
begin
  OpenCave;
  C:=Ev.CaveMacro(17, 0);
  Pop:=Length(C)-13;                                    // pop [Tab+4] ; pop [Tab] ; ret
  Eq('first pop opcode', $8F, Bt(C,Pop));
  Eq('saves the table', Sel.CstDB.EMACROTAB, Dw(C,2));
  Eq('saves the index', Sel.CstDB.EMACROTAB+4, Dw(C,8));
  Eq('zeroes the index', Sel.CstDB.EMACROTAB+4, Dw(C,24));
  Eq('restores the index', Sel.CstDB.EMACROTAB+4, Dw(C,Pop+2));
  Eq('mov ecx (the 7.0.119.0 executor''s table argument)', $B9, Bt(C,32));
  Eq('ecx = the one entry', CaveBase+$70, Dw(C,33));
  Eq('xor edx,edx (its index argument)', $31, Bt(C,37));
  Eq('xor edx,edx', $D2, Bt(C,38));
  Eq('push below -> first pop', CaveBase+$20+Pop, Dw(C,40));
  Eq('func', Sel.CstDB.EMACROADDR, Dw(C,45));
  Eq('the table points at the one entry at +$70', CaveBase+$70, Dw(C,18));
  AssertTrue('code stays clear of the table at +$70', Length(C)<=$70-$20);
end;

////////////////////////////////////////////////////////////////////////////////
// The 7.0.118.132 beta keeps the macro step index 4 BEFORE the table pointer (its executor at $5AAE70
// reads [$B980F4] and [$B980F8]): the cave saves, zeroes and restores that dword, and never touches
// the one after the table.
procedure TCstDbModernBuildTests.TestBeta118132MacroCaveZeroesTheIndexBeforeTheTable;
const
  Tab = $00B980F8;
var
  C   : String;
  Pop : Integer;
begin
  if not Ready then Ignore(Why);
  WriteHeader($6AE4B775, $8140, $2000);
  // mov fs:[0],eax / mov eax,[Idx] / mov edi,1 / mov ecx,[Tab] / lea / lea: ScannerTable_Modern's
  // second E_MACROTAB line, as in the executor's prologue
  PutBytes($401100, [$64,$A3,$00,$00,$00,$00,$A1,$F4,$80,$B9,$00,$BF,$01,$00,$00,$00,
                     $8B,$0D,$F8,$80,$B9,$00,$8D,$04,$80,$8D,$34,$81]);
  Sel:=TUOSel.Create;
  Sel.CstDB.Update('7.0.118.132', PHnd);
  Eq('E_MACROTAB', Tab, Sel.CstDB.EMACROTAB);
  Eq('B_MACROIDX', $FFFFFFFC, Sel.CstDB.BMACROIDX);
  Vr:=TUOVar.Create(Sel);
  Ev:=TCaveEvent.Create(Sel, Vr, nil);
  Ev.CavePrepare(CaveBase);
  C:=Ev.CaveMacro(8, 1);
  Pop:=Length(C)-13;
  Eq('first pop opcode', $8F, Bt(C,Pop));
  Eq('saves the table', Tab, Dw(C,2));
  Eq('saves the index before it', Tab-4, Dw(C,8));
  Eq('points the table at the entry', Tab, Dw(C,14));
  Eq('zeroes the index before it', Tab-4, Dw(C,24));
  Eq('restores the index before it', Tab-4, Dw(C,Pop+2));
  Eq('restores the table', Tab, Dw(C,Pop+8));
  AssertEquals('never the dword after the table', 0, Pos(NumStr(Tab+4,4,True), C));
end;

////////////////////////////////////////////////////////////////////////////////
// The 7.0.119.0 beta's macro executor takes the table in ecx and the step index in edx. The cave still
// points the two globals at its entry (and restores them), and loads ecx with the entry and edx with 0
// right before it jumps to the executor.
procedure TCstDbModernBuildTests.TestBeta119MacroCaveHandsTheExecutorItsRegisters;
const
  Tab  = $00D78684;
  ExecAt = $00401200;
var
  C   : String;
  Pop : Integer;
begin
  if not Ready then Ignore(Why);
  WriteHeader($6AFC93F7, $8140, $2000);
  // the client's macro start ($6A7342): mov [Tab],eax; mov [Tab-4],0; mov byte [running],1 -- the first
  // E_MACROTAB line
  PutBytes($401100, [$8B,$80,$E0,$00,$00,$00,$83,$E9,$01,$75,$F5,$A3,$84,$86,$D7,$00,$C7,$05,$80,$86,
                     $D7,$00,$00,$00,$00,$00,$C6,$05,$FF,$85,$D7,$00,$01]);
  // the executor's start ($6A7510), the first E_MACROADDR line
  PutBytes(ExecAt, [$55,$8B,$EC,$6A,$FF,$68,$9C,$10,$89,$00,$64,$A1,$00,$00,$00,$00,$50,$B8,$90,$20,
                  $00,$00,$E8,$55,$C5,$10,$00,$A1,$2C,$3E,$A4,$00,$33,$C5,$89,$45,$F0,$56,$57,$50,
                  $8D,$45,$F4,$64,$A3,$00,$00,$00,$00,$8D,$04,$92,$BF,$01,$00,$00,$00,$8D,$34,$81,
                  $8B,$46,$18]);
  Sel:=TUOSel.Create;
  Sel.CstDB.Update('7.0.119.0', PHnd);
  Eq('E_MACROTAB', Tab, Sel.CstDB.EMACROTAB);
  Eq('E_MACROADDR', ExecAt, Sel.CstDB.EMACROADDR);
  Vr:=TUOVar.Create(Sel);
  Ev:=TCaveEvent.Create(Sel, Vr, nil);
  Ev.CavePrepare(CaveBase);
  C:=Ev.CaveMacro(8, 1);
  Pop:=Length(C)-13;
  Eq('saves the table', Tab, Dw(C,2));
  Eq('saves the index before it', Tab-4, Dw(C,8));
  Eq('points the table at the entry', CaveBase+$70, Dw(C,18));
  Eq('zeroes the index before it', Tab-4, Dw(C,24));
  Eq('mov ecx', $B9, Bt(C,32));
  Eq('ecx = the entry', CaveBase+$70, Dw(C,33));
  Eq('xor edx,edx', $D231, Bt(C,37) or (Bt(C,38) shl 8));
  Eq('push below', $68, Bt(C,39));
  Eq('below -> the first pop', CaveBase+$20+Pop, Dw(C,40));
  Eq('push the executor', ExecAt, Dw(C,45));
  Eq('ret into it', $C3, Bt(C,49));
  Eq('restores the index before the table', Tab-4, Dw(C,Pop+2));
  Eq('restores the table', Tab, Dw(C,Pop+8));
  AssertTrue('code stays clear of the entry at +$70', Length(C)<=$70-$20);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TCstDbModernBuildTests.TestMessageCaveJumpsAndCallsLandCorrectly;
var
  C    : String;
  P    : Integer;
  Gate : Boolean;
begin
  OpenCave;
  for Gate:=False to True do
  begin
    C:=Ev.CaveMsg(0, 3, $44C, CaveBase+$70, Gate);
    Eq('ends in ret', $C3, Bt(C,Length(C)-1));
    AssertTrue('ExMsg text at +$70 must stay clear of the code', Length(C)<=$70-$20);

    P:=Pos(#133#192#116, C);                            // test eax,eax ; je END
    AssertTrue('je after the allocation', P>0);
    Eq('allocation failure -> final ret', Length(C)-1, Rel8(C,P+2));
    Eq('last call is the constructor', Sel.CstDB.ESYSMSGADDR, CallTarget(C,Length(C)-6));
    Eq('mov ecx, eax before it', $8B, Bt(C,Length(C)-8));
    Eq('operator new', Sel.CstDB.ENEWOBJ, CallTarget(C,P-1-3-5));    // call ; add esp,4 ; test

    if Gate then
    begin
      Eq('gate: cmp opcode', $83, Bt(C,0));
      Eq('gate: cmp modrm', $3D, Bt(C,1));
      Eq('gate dword', Sel.CstDB.EMSGGATE, Dw(C,2));
      Eq('gate: je', $74, Bt(C,7));
      Eq('gate closed -> final ret', Length(C)-1, Rel8(C,8));
    end
    else
      Eq('no gate: starts with push 1800h', $68, Bt(C,0));
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TCstDbModernBuildTests.TestBlockInfoCaveFitsBeforeItsData;
var
  C     : String;
  Ende  : Integer;
  Weit  : Integer;
begin
  OpenCave;
  C:=Ev.CaveBlock(2563, 490, 7, 3, 3);                  // raises if the code would overrun its data
  Eq('code is padded up to the data, which holds 5 dwords', $60+20, Length(C));
  Eq('X', 2563, Dw(C,$60));
  Eq('Y', 490, Dw(C,$64));
  Eq('W', 3, Dw(C,$68));
  Eq('mov edx, row pointer', CaveBase+$FE+2*3*3, Dw(C,1));

  Eq('loop2 reads W where the data keeps it', CaveBase+$80+8, Dw(C,15));
  Ende:=Rel8(C,12);                                     // js ende
  Eq('js ende lands on the ret', $C3, Bt(C,Ende));
  Eq('inner js goes back to loop1', 10, Rel8(C,21));
  Eq('closing jmp goes back to loop2', 19, Rel8(C,Ende-1));
  Eq('the jmp opcode', $EB, Bt(C,Ende-2));

  Weit:=Pos(#131#196#16, C)-1;                          // add esp, 10h
  Eq('the call returns to the cleanup', CaveBase+$20+Weit,
     Dw(C,Pos(#104+NumStr(Sel.CstDB.BLOCKINFO,4,True)+#195, C)-1+1-5));
end;

////////////////////////////////////////////////////////////////////////////////
// The fixed-base clients' BlockInfo: six cdecl arguments, the sixth the address of a byte the
// client writes (the original pushed five, and client.exe 7.0.117.1 wrote through the row counter
// pushad had saved).
procedure TCstDbModernBuildTests.TestBlockInfoCdeclCavePassesTheSixthArgument;
var
  C     : String;
  Ende  : Integer;
  Weit  : Integer;
  P     : Integer;
begin
  OpenCave;
  C:=Ev.CaveBlockCdecl(2563, 490, 7, 3, 3);             // raises if the code would overrun its data
  Eq('code is padded up to the data, which holds 5 dwords', $60+20, Length(C));
  Eq('X', 2563, Dw(C,$60));
  Eq('Y', 490, Dw(C,$64));
  Eq('W', 3, Dw(C,$68));
  Eq('mov edx, row pointer', CaveBase+$FE+2*3*3, Dw(C,1));
  Eq('loop2 reads W where the data keeps it', CaveBase+$80+8, Dw(C,15));

  P:=Pos(#96#104, C)-1;                                 // pushad; push @flag
  AssertTrue('pushad, then a push', P>0);
  Eq('the sixth argument: the flag dword', CaveBase+$80+$10, Dw(C,P+2));
  Eq('the fifth: T', CaveBase+$80+$C, Dw(C,P+7));
  Eq('the fourth: direction 0', $006A, Bt(C,P+11) or (Bt(C,P+12) shl 8));
  Eq('the third: Z', 7, Dw(C,P+14));

  Ende:=Rel8(C,12);                                     // js ende
  Eq('js ende lands on the ret', $C3, Bt(C,Ende));
  Eq('inner js goes back to loop1', 10, Rel8(C,21));
  Eq('closing jmp goes back to loop2', 19, Rel8(C,Ende-1));
  Eq('the jmp opcode', $EB, Bt(C,Ende-2));

  Weit:=Pos(#131#196#24, C)-1;                          // add esp, 18h: six arguments
  AssertTrue('the caller pops six arguments', Weit>0);
  AssertEquals('not five', 0, Pos(#131#196#20, C));
  Eq('the call returns to the cleanup', CaveBase+$20+Weit,
     Dw(C,Pos(#104+NumStr(Sel.CstDB.BLOCKINFO,4,True)+#195, C)-1+1-5));
end;

////////////////////////////////////////////////////////////////////////////////
// StepInfo's loop, in both conventions: one call per 16-byte entry at BaseAddr+$100, X/Y/Z/Dir read
// from the entry, the new height written over its Z and the sixth argument's byte into its Dir, then the done
// dword set before the final ret.
procedure TCstDbModernBuildTests.TestStepInfoCaveCallsEachEntry;
var
  C          : String;
  Fast       : Boolean;
  Ende, P, W : Integer;
  Name       : String;
begin
  OpenCave;
  for Fast:=False to True do
  begin
    if Fast then Name:='fast: ' else Name:='cdecl: ';
    C:=Ev.CaveSteps(3, Fast);
    Eq(Name+'mov esi, the entries', $BE, Bt(C,0));
    Eq(Name+'the entries at BaseAddr+$100', CaveBase+$100, Dw(C,1));
    Eq(Name+'mov edi, N', $BF, Bt(C,5));
    Eq(Name+'N', 3, Dw(C,6));
    Eq(Name+'loop: dec edi', $4F, Bt(C,10));

    AssertTrue(Name+'pushad; @byte [esi+0Dh]; @newZ [esi+8]; Dir [esi+0Ch]; Z [esi+8]',
      Pos(#96#141#70#13#80#141#70#8#80#255#118#12#255#118#8, C)=14);
    if Fast then
      AssertTrue(Name+'X in ecx, Y in edx', Pos(#139#14#139#86#4, C)>0)
    else
      AssertTrue(Name+'Y, then X, on the stack', Pos(#255#118#4#255#54, C)>0);

    P:=Pos(#104+NumStr(Sel.CstDB.BLOCKINFO,4,True)+#195, C)-1;   // push func; ret
    AssertTrue(Name+'push func; ret', P>0);
    W:=P+6;                                                       // weiter
    Eq(Name+'the call returns right after the ret', CaveBase+$20+W, Dw(C,P-5+1));
    Eq(Name+'add esp', $83C4, (Bt(C,W) shl 8) or Bt(C,W+1));
    if Fast then Eq(Name+'four stack arguments', $10, Bt(C,W+2))
    else Eq(Name+'six stack arguments', $18, Bt(C,W+2));
    Eq(Name+'popad', $61, Bt(C,W+3));
    Eq(Name+'add esi, 10h', $83C610, (Bt(C,W+4) shl 16) or (Bt(C,W+5) shl 8) or Bt(C,W+6));
    Eq(Name+'jmp back to the loop', 10, Rel8(C,W+8));

    Ende:=Rel8(C,12);                                   // js ende
    Eq(Name+'js ende lands on the done store', $C7, Bt(C,Ende));
    Eq(Name+'mov dword [disp32], imm32', $05, Bt(C,Ende+1));
    Eq(Name+'the done dword at BaseAddr+$F0', CaveBase+$F0, Dw(C,Ende+2));
    Eq(Name+'set to 1', 1, Dw(C,Ende+6));
    Eq(Name+'then ret, the last byte', Ende+10, Length(C)-1);
    Eq(Name+'ret', $C3, Bt(C,Length(C)-1));

    C:=Ev.CaveSteps(STEP_CHECK_MAX, Fast);             // raises if the code would reach the done dword
    AssertTrue(Name+'the code ends before the done dword', Length(C)<=$F0-$20);
    AssertTrue(Name+'128 entries end by BaseAddr+$900', $100+16*STEP_CHECK_MAX<=$900);
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TCstDbModernBuildTests.TestPropertyCaveBranchesToTheRequest;
var
  First, Later : String;
  P, Req       : Integer;
begin
  OpenCave;
  First:=Ev.CaveProp($40000003, True);
  Later:=Ev.CaveProp($40000003, False);

  Eq('HaveProperties', Sel.CstDB.EITEMCHECKADDR, CallTarget(First,5));
  AssertTrue('strings at +$A0 must stay clear of the code', Length(First)<=$A0-$20);

  P:=Pos(#132#192#116, First);                          // test al,al ; jz REQUEST
  AssertTrue('jz present', P>0);
  Req:=Rel8(First,P+2);
  Eq('first pass: REQUEST starts with mov ecx', $B9, Bt(First,Req));
  Eq('first pass: ...then the request call', Sel.CstDB.EITEMREQADDR, CallTarget(First,Req+5));
  Eq('first pass: ...then ret', $C3, Bt(First,Length(First)-1));
  Eq('the code before REQUEST ends in ret', $C3, Bt(First,Req-1));

  P:=Pos(#132#192#116, Later);
  Eq('later passes: REQUEST is just the ret', Length(Later)-1, Rel8(Later,P+2));
  Eq('...which is a ret', $C3, Bt(Later,Length(Later)-1));
end;

////////////////////////////////////////////////////////////////////////////////
// scanprops' request pass on a relocated build: per item `mov ecx,id; call request`, nothing else, then
// the done protocol; a full pass stays below the $F00 limit of the header page.
procedure TCstDbModernBuildTests.TestPropRequestCaveCallsOnlyTheRequestFastcall;
var
  C   : String;
  IDs : array of Cardinal;
  K   : Integer;
begin
  OpenCave;
  SetLength(IDs, PROP_REQ_CHUNK + 5);
  for K:=0 to High(IDs) do IDs[K]:=$40000100+Cardinal(K);
  C:=Ev.CaveReq(IDs, 2, 3);
  Eq('three calls and the end', 3*10+9, Length(C));
  for K:=0 to 2 do
  begin
    Eq('mov ecx', $B9, Bt(C,K*10));
    Eq('the item', IDs[2+K], Dw(C,K*10+1));
    Eq('call opcode', $E8, Bt(C,K*10+5));
    Eq('the request', Sel.CstDB.EITEMREQADDR, CallTarget(C,K*10+5));
  end;
  Eq('xor eax,eax', $31, Bt(C,30));
  Eq('mov [result],ax', $A3, Bt(C,33));
  Eq('...the result word', CaveBase-4, Dw(C,34));
  Eq('ret', $C3, Bt(C,Length(C)-1));
  C:=Ev.CaveReq(IDs, 0, PROP_REQ_CHUNK);
  AssertTrue('a full pass ends below IMAGEBASE+$F00', CaveBase+$20+Cardinal(Length(C))<=CaveBase-$600+$F00);
end;

// The fixed-base clients' request is cdecl: `push id; call request; add esp,4`.
procedure TCstDbModernBuildTests.TestPropRequestCaveCallsOnlyTheRequestCdecl;
var
  C   : String;
  IDs : array of Cardinal;
  K   : Integer;
begin
  if not Ready then Ignore(Why);
  WriteHeader(KnownStamp, $0000);                       // no DYNAMIC_BASE
  PutBytes($5AFC6D, [$E8]);
  Sel:=TUOSel.Create;
  Sel.CstDB.Update('7.0.117.1', PHnd);
  AssertFalse('fixed-base', Sel.CstDB.ISMODERN);
  AssertTrue('the request address is known', Sel.CstDB.EITEMREQADDR<>0);
  Vr:=TUOVar.Create(Sel);
  Ev:=TCaveEvent.Create(Sel, Vr, nil);
  Ev.CavePrepare(CaveBase);
  SetLength(IDs, PROP_REQ_CHUNK);
  for K:=0 to High(IDs) do IDs[K]:=$40000200+Cardinal(K);
  C:=Ev.CaveReq(IDs, 0, 2);
  Eq('two calls and the end', 2*13+9, Length(C));
  for K:=0 to 1 do
  begin
    Eq('push imm32', $68, Bt(C,K*13));
    Eq('the item', IDs[K], Dw(C,K*13+1));
    Eq('the request', Sel.CstDB.EITEMREQADDR, CallTarget(C,K*13+5));
    Eq('add esp,4', $04C483, Bt(C,K*13+10) or (Bt(C,K*13+11) shl 8) or (Bt(C,K*13+12) shl 16));
  end;
  Eq('ret', $C3, Bt(C,Length(C)-1));
  C:=Ev.CaveReq(IDs, 0, PROP_REQ_CHUNK);
  AssertTrue('a full pass ends below IMAGEBASE+$F00', CaveBase+$20+Cardinal(Length(C))<=CaveBase-$600+$F00);
end;

// C_PROPCACHE comes from the name builder's `mov ecx,CACHE` (fixed-base), with the entry layout of
// every fixed-base build: line list at +4, state byte at +$10.
procedure TCstDbModernBuildTests.TestPropCacheIsFoundByScanningOnFixedBase;
begin
  if not Ready then Ignore(Why);
  WriteHeader(KnownStamp, $0000);
  PutBytes($5AFC6D, [$E8]);
  PutBytes($43F2A9, [$8D,$4C,$24,$14,$51,$33,$ED,$B9,$04,$F0,$75,$00,$89,$6C,$24,$44,$89,$44,$24,$18,$E8]);
  Cst.Update('7.0.117.1', PHnd);
  Eq('C_PROPCACHE', $0075F004, Cst.PROPCACHE);
  Eq('B_PROPLIST', 4, Cst.BPROPLIST);
  Eq('B_PROPSTATE', $10, Cst.BPROPSTATE);
end;

// ... and on a relocated build from the code next to the property check, with that layout: list at
// +0, state byte at +$C.
procedure TCstDbModernBuildTests.TestPropCacheIsFoundByScanningOnModern;
begin
  if not Ready then Ignore(Why);
  WriteHeader(KnownStamp, $8140, $2000);
  PutBytes($57C6F9, [$E8]);
  PutBytes($401100, [$8B,$30,$3B,$35,$D8,$8F,$2F,$02,$0F,$84,$C2,$00,$00,$00,$83,$7E,$14,$00,$0F,$84]);
  Cst.Update('7.0.117.1', PHnd);
  Eq('C_PROPCACHE', $022F8FD8, Cst.PROPCACHE);
  Eq('B_PROPLIST', 0, Cst.BPROPLIST);
  Eq('B_PROPSTATE', $C, Cst.BPROPSTATE);
end;

// The cache read the way the beta keeps it: map object -> head; entries with a line list at +0 and the
// state byte at +$C. Fetched, announced, a list that doesn't lead back, an empty node, a missing item.
// Prop speed: how many reads an entry costs, an argument text across a page end, and the cache key.
procedure TCstDbModernBuildTests.TestPropCacheEntriesAreReadFromTheClientsMemory;
const
  Heap  = $02000000;                 // Heap, declared further down
  G     = Heap + $9000;          // the map object (head pointer first)
  PH    = Heap + $9010;          // its head node
  EntA  = Heap + $9200;
  EntB  = Heap + $9300;
  EntC  = Heap + $9400;
  EntE  = Heap + $9500;
var
  L      : TPropLines;
  Raw    : RawByteString;
  Fmt    : TPropFormatter;
  K1, K2 : TPropCacheKey;
begin
  if not Ready then Ignore(Why);
  // the scan finds the map at G (written before OpenBuffWorld's Update)
  PutBytes($401100, [$8B,$30,$3B,$35, Byte(G), Byte(G shr 8), Byte(G shr 16), Byte(G shr 24),
                     $0F,$84,$C2,$00,$00,$00,$83,$7E,$14,$00,$0F,$84]);
  OpenBuffWorld(KnownStamp);
  Eq('C_PROPCACHE', G, Sel.CstDB.PROPCACHE);
  AssertTrue('supported', Cmd.PropSupported);

  PutDWord(G, PH);
  PutDWord(PH + 4, Heap + $9100);                                    // root
  PutNode(Heap + $9100, Heap + $9120, Heap + $9140, $40000002, EntB);
  PutNode(Heap + $9120, PH, PH, $40000001, EntA);
  PutNode(Heap + $9140, PH, Heap + $9160, $40000003, EntC);
  PutNode(Heap + $9160, PH, Heap + $9180, $40000004, 0);             // a node with no entry
  PutNode(Heap + $9180, PH, PH, $40000005, EntE);
  // A: fetched, two lines (Bless; its description with three arguments)
  PutDWord(EntA, EntA + $40);                                            // list head node
  PutDWord(EntA + $40, EntA + $50);                                      // -> first line node
  PutDWord(EntA + $50, EntA + $60);
  PutDWord(EntA + $50 + 8, EntA + $80);
  PutDWord(EntA + $60, EntA + $40);                                      // last -> head
  PutDWord(EntA + $60 + 8, EntA + $90);
  PutDWord(EntA + $80, 1075847);
  PutDWord(EntA + $90, 1075848);
  PutDWord(EntA + $94, EntA + $A0);
  PutWide(EntA + $A0, '11'#9'12'#9'13');
  // B: announced (state 4), no lines yet
  PutDWord(EntB, EntB + $40);
  PutDWord(EntB + $40, EntB + $40);
  PutBytes(EntB + $C, [4]);
  // C: a list that runs into a null link
  PutDWord(EntC, EntC + $40);
  PutDWord(EntC + $40, EntC + $50);
  PutDWord(EntC + $50, 0);
  PutDWord(EntC + $50 + 8, EntA + $80);
  // E: one line whose argument text starts 6 bytes before a page end
  PutDWord(EntE, EntE + $40);
  PutDWord(EntE + $40, EntE + $50);
  PutDWord(EntE + $50, EntE + $40);
  PutDWord(EntE + $50 + 8, EntE + $80);
  PutDWord(EntE + $80, 1075848);
  PutDWord(EntE + $84, Heap + $9FFA);
  PutWide(Heap + $9FFA, 'abcdef');

  AssertTrue('A fetched', Cmd.ReadPropEntry($40000001, L)=pesFetched);
  Eq('A: two lines', 2, Length(L));
  Eq('A: first cliloc', 1075847, L[0].Cl);
  AssertEquals('A: no arguments', '', String(L[0].Args));
  Eq('A: second cliloc', 1075848, L[1].Cl);
  AssertTrue('A: its arguments', L[1].Args='11'#9'12'#9'13');
  AssertTrue('B announced', Cmd.ReadPropEntry($40000002, L)=pesAnnounced);
  Eq('B: no lines', 0, Length(L));
  AssertTrue('C: broken list = no entry', Cmd.ReadPropEntry($40000003, L)=pesNone);
  AssertTrue('D: empty node = no entry', Cmd.ReadPropEntry($40000004, L)=pesNone);
  AssertTrue('a missing item', Cmd.ReadPropEntry($40000099, L)=pesNone);

  Eq('cliloc text found', 2, Cmd.ClilocRaw(1075847, Raw));
  AssertEquals('...its bytes', 'Bless', String(Raw));
  Eq('no such cliloc', 0, Cmd.ClilocRaw(1, Raw));

  AssertTrue('E fetched', Cmd.ReadPropEntry($40000005, L)=pesFetched);
  AssertTrue('E: the text across the page end', L[0].Args='abcdef');
  // A's reads: the map's head, the root, one per node on the way (2), then one page: the entry, its list
  // nodes, lines and argument texts all lie on it here (they were 1 + 6 + 2 + 3 per line).
  Cmd.Reads:=0;
  Cmd.ReadPropEntry($40000001, L);
  Eq('reads for A', 5, Cmd.Reads);
  Eq('A: still two lines', 2, Length(L));
  AssertTrue('A: still its arguments', L[1].Args='11'#9'12'#9'13');
  // the cache key follows the cliloc table: its head node and its size (the manager is at Heap + $6000)
  AssertTrue('a key', Cmd.PropCacheKey(K1));
  AssertTrue('the same key', Cmd.PropCacheKey(K2) and CompareMem(@K1[0], @K2[0], SizeOf(K1)));
  PutDWord(Heap + $6004, 7);
  Cmd.PropCacheKey(K2);
  AssertFalse('another size, another key', CompareMem(@K1[0], @K2[0], SizeOf(K1)));
  PutDWord(Heap + $6004, 0);
  PutDWord(Heap + $6000, Heap + $6180);
  Cmd.PropCacheKey(K2);
  AssertFalse('another head, another key', CompareMem(@K1[0], @K2[0], SizeOf(K1)));
  PutDWord(Heap + $6000, Heap + $6100);
  Cmd.PropCacheKey(K2);
  AssertTrue('back to the same key', CompareMem(@K1[0], @K2[0], SizeOf(K1)));

  Cmd.ReadPropEntry($40000001, L);
  Fmt:=TPropFormatter.Create(@Cmd.ClilocRaw, False);
  try
    // GetFormStr turns only <BR> into a line break: the template's lower-case <br> goes like any tag.
    AssertEquals('A as #Property', 'Bless$+11% Strength.+12% Dexterity.+13% Intelligence.$', Fmt.PropertyText(L));
  finally
    Fmt.Free;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TCstDbModernBuildTests.TestPathfindCaveLayout;
var
  C     : String;
  L     : Integer;
  Below : Cardinal;
begin
  OpenCave;
  L:=Sel.CstDB.BPATHPROLOGUE;
  C:=Ev.CavePath(2569, 510, 7);
  Below:=Dw(C,5);                                       // push below
  Eq('two zero arguments first', $6A, Bt(C,0));
  Eq('below is the final ret', $C3, Bt(C,Below-(CaveBase+$20)));
  Eq('...which is the last code byte, before the tile data', Length(C)-6-1, Below-(CaveBase+$20));
  Eq('mov eax opcode after the prologue', $B8, Bt(C,9+L));
  Eq('fake tile object keeps X at +BPOS', Below+1-Sel.CstDB.BPOS, Dw(C,9+L+1));
  Eq('mid entry', Sel.CstDB.EPATHFINDMID, Dw(C,9+L+6));
  Eq('X', 2569, Bt(C,Length(C)-6) or (Bt(C,Length(C)-5) shl 8));
  Eq('Y', 510, Bt(C,Length(C)-4) or (Bt(C,Length(C)-3) shl 8));
  Eq('Z', 7, Bt(C,Length(C)-2) or (Bt(C,Length(C)-1) shl 8));
end;

////////////////////////////////////////////////////////////////////////////////
/// Buff bar (port addition) ///////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////
// The fake client below holds, at the beta's own addresses, the structures that were read from the
// live beta: the gump list with a "BuffIcons Gump", its vector of $1B0-byte icon entries, the cliloc
// manager (a std::map<int,char*>) and the buff-timer map. TUOCmd.ScanBuffs then runs unchanged.
const
  BuffHeap = $02000000;

procedure TCstDbModernBuildTests.PutStr(Addr : Cardinal; const S : String);
begin
  AssertTrue('write fake client memory', WriteMem(PHnd, Addr, PChar(S), Length(S) + 1));
end;

procedure TCstDbModernBuildTests.PutWide(Addr : Cardinal; const W : UnicodeString);
begin
  AssertTrue('write fake client memory', WriteMem(PHnd, Addr, PChar(PWideChar(W)), (Length(W) + 1) * 2));
end;

procedure TCstDbModernBuildTests.PutDouble(Addr : Cardinal; D : Double);
begin
  AssertTrue('write fake client memory', WriteMem(PHnd, Addr, PChar(@D), 8));
end;

// An MSVC std::map node as the beta lays it out: left +0, right +8, int key +$10, value +$14.
procedure TCstDbModernBuildTests.PutNode(Addr, Left, Right, Key, Value : Cardinal);
begin
  PutDWord(Addr, Left);
  PutDWord(Addr + 8, Right);
  PutDWord(Addr + $10, Key);
  PutDWord(Addr + $14, Value);
end;

procedure TCstDbModernBuildTests.PutBuffEntry(Addr, ID : Cardinal; Dur, TimerID : Integer;
  Title, Desc : Cardinal; const DescArgs : UnicodeString);
var
  B : array[0..$1AF] of Byte;
  I : Integer;
begin
  FillChar(B, SizeOf(B), 0);
  PCardinal(@B[0])^ := ID;
  PInteger(@B[4])^ := Dur;
  PInteger(@B[8])^ := TimerID;
  PCardinal(@B[$0C])^ := Title;
  PCardinal(@B[$DC])^ := Desc;
  for I := 1 to Length(DescArgs) do
    PWord(@B[$E0 + (I - 1) * 2])^ := Word(DescArgs[I]);
  AssertTrue('write fake client memory', WriteMem(PHnd, Addr, PChar(@B[0]), SizeOf(B)));
end;

procedure TCstDbModernBuildTests.OpenBuffWorld(Stamp : Cardinal; GumpName : String);
const
  Head  = BuffHeap + $6100;          // cliloc map head
  THead = BuffHeap + $8000;          // timer map head
begin
  if not Ready then Ignore(Why);
  WriteHeader(Stamp, $8140, $2000);
  PutBytes($57C6F9, [$E8]);
  if VirtualAllocEx(PHnd, Pointer(BuffHeap), $10000, MEM_RESERVE or MEM_COMMIT, PAGE_READWRITE) = nil then
    Ignore('Cannot map the fake buff-bar heap (Win32 error ' + IntToStr(GetLastError) + ').');
  if VirtualAllocEx(PHnd, Pointer($05EAF000), $2000, MEM_RESERVE or MEM_COMMIT, PAGE_READWRITE) = nil then
    Ignore('Cannot map the fake buff-timer global (Win32 error ' + IntToStr(GetLastError) + ').');

  Sel := TUOSel.Create;
  Sel.CstDB.Update('7.0.117.1', PHnd);
  Vr := TUOVar.Create(Sel);
  Cmd := TFakeClientCmd.Create(Sel, Vr, nil);
  Cmd.FakeHandle := PHnd;

  // gump list: menubar -> (GumpName), the way C_CONTPOS / +8 / +$58 describe it
  PutStr(BuffHeap + $100, 'menubar');
  PutStr(BuffHeap + $120, GumpName);
  PutDWord($8E25C0, BuffHeap + $1000);
  PutDWord(BuffHeap + $1000 + 8, BuffHeap + $100);
  PutDWord(BuffHeap + $1000 + $58, BuffHeap + $2000);
  PutDWord(BuffHeap + $2000 + 8, BuffHeap + $120);
  PutDWord(BuffHeap + $2000 + $15C, BuffHeap + $4000);                 // icon vector begin
  PutDWord(BuffHeap + $2000 + $160, BuffHeap + $4000 + 3 * $1B0);      // ... end: three icons

  PutBuffEntry(BuffHeap + $4000 + 0 * $1B0, $7565, 0, -1, 1075655, 1075656, '');          // Hiding
  PutBuffEntry(BuffHeap + $4000 + 1 * $1B0, $7542, 120, 4, 1075847, 1075848, '11'#9'11'#9'11');  // Bless
  PutBuffEntry(BuffHeap + $4000 + 2 * $1B0, $7548, 120, 99, 3999999, 3999998, '');        // no text, no timer

  // cliloc: C_CLILOC -> manager -> head; a small binary tree, leaves point back at the head
  PutDWord($7ED970, BuffHeap + $6000);
  PutDWord(BuffHeap + $6000, Head);
  PutDWord(Head + 4, BuffHeap + $6200);                                  // root
  PutNode(BuffHeap + $6200, BuffHeap + $6300, BuffHeap + $6400, 1075847, BuffHeap + $7100);
  PutNode(BuffHeap + $6300, BuffHeap + $6500, Head, 1075656, BuffHeap + $7080);
  PutNode(BuffHeap + $6500, Head, Head, 1075655, BuffHeap + $7000);
  PutNode(BuffHeap + $6400, Head, Head, 1075848, BuffHeap + $7110);
  PutStr(BuffHeap + $7000, 'Hidden/Stealthing');
  PutStr(BuffHeap + $7080, 'You are hidden.');
  PutStr(BuffHeap + $7100, 'Bless');
  PutStr(BuffHeap + $7110, '+~1_STR~% Strength.<br>+~2_DEX~% Dexterity.<br>+~3_INT~% Intelligence.');

  // buff timers: C_BUFFTIMERS holds the head; key = timer id, the double at +$28 = seconds left
  PutDWord($5EAF71C, THead);
  PutDWord(THead + 4, BuffHeap + $8100);
  PutNode(BuffHeap + $8100, THead, BuffHeap + $8200, 4, 0);
  PutDouble(BuffHeap + $8100 + $28, 104.75);
  PutNode(BuffHeap + $8200, THead, THead, 5, 0);
  PutDouble(BuffHeap + $8200 + $28, 55.5);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TCstDbModernBuildTests.TestModernLayoutHasTheBuffBarConstants;
begin
  if not Ready then Ignore(Why);
  WriteHeader(KnownStamp, $8140);
  PutBytes($57C6F9, [$E8]);
  Cst.Update('7.0.117.1', PHnd);

  Eq('icon vector begin pointer', $15C, Cst.BBUFFVEC);
  Eq('icon entry size', $1B0, Cst.BBUFFSIZE);
  Eq('containers keep their head in their first dword', 0, Cst.BSTLHEAD);
  Eq('cliloc key offset', $10, Cst.BCLILOCKEY);
  Eq('C_CLILOC', $007ED970, Cst.CLILOC);
  Eq('C_BUFFTIMERS', $05EAF71C, Cst.BUFFTIMERS);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TCstDbModernBuildTests.TestBuffBarIsReadFromTheClientsMemory;
begin
  OpenBuffWorld(KnownStamp);

  AssertTrue('the buff bar window is open', Cmd.BuffBarOpen);
  AssertTrue('the bar is readable', Cmd.ScanBuffs);
  Eq('buffs', 3, Cmd.BuffCnt);
  AssertTrue('first one selected', Cmd.BuffValid);
  Eq('Hiding: icon', $7565, Cmd.BuffRes.ID);
  Eq('Hiding: title cliloc', 1075655, Cmd.BuffRes.Cliloc);
  AssertEquals('Hiding: title', 'Hidden/Stealthing', Cmd.BuffRes.Name);
  AssertEquals('Hiding: description', 'You are hidden.', Cmd.BuffRes.Desc);
  Eq('Hiding: no timer', -1, Cmd.BuffRes.Time);

  Cmd.GetBuff(1);
  AssertTrue(Cmd.BuffValid);
  Eq('Bless: icon', $7542, Cmd.BuffRes.ID);
  AssertEquals('Bless: title', 'Bless', Cmd.BuffRes.Name);
  AssertEquals('Bless: description, arguments filled and <br> turned into spaces',
    '+11% Strength. +11% Dexterity. +11% Intelligence.', Cmd.BuffRes.Desc);
  Eq('Bless: whole seconds left (104.75 truncated like the tooltip)', 104, Cmd.BuffRes.Time);
  PutDouble(BuffHeap + $8100 + $28, 99.5);               // the client's countdown moves on
  Eq('...and #BuffTime reads it live, without a new ScanBuffs', 99, Cmd.BuffTimeNow);
  Cmd.GetBuff(0);
  Eq('a buff without a timer stays -1', -1, Cmd.BuffTimeNow);
  Cmd.GetBuff(1);

  Cmd.GetBuff(2);
  AssertTrue(Cmd.BuffValid);
  Eq('third: icon', $7548, Cmd.BuffRes.ID);
  AssertEquals('third: unknown cliloc reads as no text', '', Cmd.BuffRes.Name);
  Eq('third: a timer id the client does not know shows 0, as the tooltip does', 0, Cmd.BuffRes.Time);

  Cmd.GetBuff(3);
  AssertFalse('there is no fourth', Cmd.BuffValid);
end;

////////////////////////////////////////////////////////////////////////////////
// What a polled variable tree sees while buffs run out: the selected buff is followed to its new
// position when others leave, and reads as gone (N/A) once it leaves itself.
procedure TCstDbModernBuildTests.TestBuffBarRefreshFollowsTheSelectedBuff;
begin
  OpenBuffWorld(KnownStamp);
  AssertTrue(Cmd.ScanBuffs);
  Cmd.BuffSelect(2);                                     // Bless, second of three
  Cmd.BuffRefresh;
  Eq('nothing changed: still Bless at 2', 2, Cmd.BuffPos);
  AssertTrue(Cmd.BuffValid);

  // Hiding ends: the client drops the first entry, the others move up
  PutBuffEntry(BuffHeap + $4000, $7542, 120, 4, 1075847, 1075848, '11'#9'11'#9'11');
  PutBuffEntry(BuffHeap + $4000 + $1B0, $7548, 120, 99, 3999999, 3999998, '');
  PutDWord(BuffHeap + $2000 + $160, BuffHeap + $4000 + 2 * $1B0);
  Cmd.BuffRefresh;
  Eq('count follows the client', 2, Cmd.BuffCnt);
  Eq('Bless is now first', 1, Cmd.BuffPos);
  AssertTrue(Cmd.BuffValid);
  AssertFalse(Cmd.BuffGone);
  Eq('...with its icon', $7542, Cmd.BuffRes.ID);
  AssertEquals('...and text', 'Bless', Cmd.BuffRes.Name);

  // Bless runs out
  PutBuffEntry(BuffHeap + $4000, $7548, 120, 99, 3999999, 3999998, '');
  PutDWord(BuffHeap + $2000 + $160, BuffHeap + $4000 + $1B0);
  Cmd.BuffRefresh;
  Eq('count', 1, Cmd.BuffCnt);
  AssertFalse('the selected buff is gone', Cmd.BuffValid);
  AssertTrue(Cmd.BuffGone);
  Cmd.BuffRefresh;
  AssertTrue('and stays gone', Cmd.BuffGone);

  // selecting again clears it; a new ScanBuffs too
  Cmd.BuffSelect(1);
  AssertFalse(Cmd.BuffGone);
  AssertTrue(Cmd.BuffValid);
  Cmd.BuffRefresh;

  // the bar closes: nothing is left
  PutDWord(BuffHeap + $2000 + 8, BuffHeap + $100);       // the gump no longer answers to its name
  Cmd.BuffRefresh;
  Eq('count', 0, Cmd.BuffCnt);
  AssertFalse(Cmd.BuffValid);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TCstDbModernBuildTests.TestBuffBarFilterKeepsOnlyThatIcon;
begin
  OpenBuffWorld(KnownStamp);

  AssertTrue(Cmd.ScanBuffs($7542));       // the icon id is a plain number: $7542 = 30018
  Eq('only Bless', 1, Cmd.BuffCnt);
  Eq('...selected', $7542, Cmd.BuffRes.ID);
  Eq('...with its own timer', 104, Cmd.BuffRes.Time);

  AssertTrue('an icon that is not there is not an error', Cmd.ScanBuffs(1));
  Eq('none', 0, Cmd.BuffCnt);
  AssertFalse(Cmd.BuffValid);

  AssertTrue(Cmd.ScanBuffs(-1));
  Eq('no filter again', 3, Cmd.BuffCnt);
end;

////////////////////////////////////////////////////////////////////////////////
// The buff window not being open is not the same as an empty bar: nothing can be read.
procedure TCstDbModernBuildTests.TestBuffBarNeedsTheBuffWindow;
begin
  OpenBuffWorld(KnownStamp, 'paperdoll gump');

  AssertTrue('the layout is known...', Cmd.BuffAvailable);
  AssertFalse('...and the window is not open', Cmd.BuffBarOpen);
  AssertFalse(Cmd.ScanBuffs);
  Eq('count', 0, Cmd.BuffCnt);
  AssertFalse(Cmd.BuffValid);
end;

////////////////////////////////////////////////////////////////////////////////
// Another build of the same version has none of this beta's addresses: until the scanner finds
// the cliloc and timer globals the bar is unsupported rather than read from stale addresses.
procedure TCstDbModernBuildTests.TestBuffBarUnsupportedOnABuildWithoutVerifiedAddresses;
begin
  OpenBuffWorld(KnownStamp + 1);

  Eq('C_CLILOC', 0, Sel.CstDB.CLILOC);
  Eq('C_BUFFTIMERS', 0, Sel.CstDB.BUFFTIMERS);
  AssertFalse('unsupported', Cmd.BuffAvailable);
  AssertFalse('so it cannot be called open', Cmd.BuffBarOpen);
  AssertFalse(Cmd.ScanBuffs);
  Eq('count', 0, Cmd.BuffCnt);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TCstDbModernBuildTests.TestBuffBarRejectsAVectorThatIsNotWholeEntries;
begin
  OpenBuffWorld(KnownStamp);
  PutDWord(BuffHeap + $2000 + $160, BuffHeap + $4000 + 3 * $1B0 + 1);   // end not on an entry boundary

  AssertFalse(Cmd.ScanBuffs);
  Eq('count', 0, Cmd.BuffCnt);

  PutDWord(BuffHeap + $2000 + $160, BuffHeap + $4000 - 4);              // end before begin
  AssertFalse(Cmd.ScanBuffs);

  PutDWord(BuffHeap + $2000 + $160, BuffHeap + $4000 + 1000 * $1B0);    // absurd count
  AssertFalse(Cmd.ScanBuffs);
end;

////////////////////////////////////////////////////////////////////////////////
// The two signatures added to ScannerTable_Modern, laid into a fake code section with the wildcard
// bytes filled in: a build this file has no addresses for finds C_CLILOC / C_BUFFTIMERS by scanning.
procedure TCstDbModernBuildTests.TestUnknownModernBuildFindsTheBuffBarAddressesByScanning;
const
  ClilocAt = $401100;
  TimerAt  = $401200;
begin
  if not Ready then Ignore(Why);
  WriteHeader(KnownStamp + 1, $8140, $2000);          // code = $401000..$403000
  // push esi; push 0; mov esi,ecx; mov ecx,[manager global]; push edx; push esi; call find; mov eax,esi; pop esi; ret
  PutBytes(ClilocAt, [$56,$6A,$00,$8B,$F1,$8B,$0D]);
  PutDWord(ClilocAt + 7, $00E5D970);
  PutBytes(ClilocAt + 11, [$52,$56,$E8]);
  PutDWord(ClilocAt + 14, $00001234);
  PutBytes(ClilocAt + 18, [$8B,$C6,$5E,$C3]);
  // mov eax,[timer map head]; mov byte [ebp-4],2Eh; mov ecx,[ebp-60h]; cmp ecx,eax; je +0Bh
  PutBytes(TimerAt, [$A1]);
  PutDWord(TimerAt + 1, $0A5BF71C);
  PutBytes(TimerAt + 5, [$C6,$45,$FC,$2E,$8B,$4D,$A0,$3B,$C8,$74,$0B]);

  Cst.Update('7.0.117.1', PHnd);

  Eq('C_CLILOC', $00E5D970, Cst.CLILOC);
  Eq('C_BUFFTIMERS', $0A5BF71C, Cst.BUFFTIMERS);
  Eq('layout still applies', $15C, Cst.BBUFFVEC);
  Eq('nothing else is guessed', 0, Cst.CHARPTR);
end;

////////////////////////////////////////////////////////////////////////////////
/// Skill arrays ///////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////
// The skills gump's three-way switch, byte for byte as in the beta stamped $6AD6CEB3 (at $F18EC2):
// Show Real -> base values ($11262A0), Show Caps -> caps ($1126210), default -> values with bonuses
// ($1126360), then the start of the gump-local branch, which the C_SKILLCAPS pattern also covers.
// There the two value arrays are $C0 apart, not $80 as in the first beta.
procedure TCstDbModernBuildTests.TestUnknownModernBuildFindsTheSkillArraysByScanning;
const
  At = $401100;
begin
  if not Ready then Ignore(Why);
  WriteHeader(KnownStamp + 1, $8140, $2000);          // code = $401000..$403000
  PutBytes(At, [$80,$BE,$E8,$01,$00,$00,$00, $74,$0A, $0F,$B7,$04,$45,$A0,$62,$12,$01, $EB,$4F,
                $33,$D2, $8D,$4A,$0A, $38,$96,$E9,$01,$00,$00, $74,$0A, $0F,$B7,$04,$45,$10,$62,$12,$01,
                $EB,$3F, $0F,$B7,$04,$45,$60,$63,$12,$01, $EB,$35,
                $80,$BE,$E8,$01,$00,$00,$00, $74,$0A, $0F,$B7,$84,$46,$60,$02,$00,$00]);

  Cst.Update('7.0.117.1', PHnd);

  Eq('C_SKILLSPOS: base values', $011262A0, Cst.SKILLSPOS);
  Eq('B_SKILLDIST: on to the values with bonuses', $C0, Cst.BSKILLDIST);
  Eq('C_SKILLCAPS', $01126210, Cst.SKILLCAPS);
  Eq('nothing else is guessed', 0, Cst.SKILLLOCK);
end;

////////////////////////////////////////////////////////////////////////////////
// The same switch in a second function of that beta ($F1951F: this pointer in edi, index in ecx).
// The distance comes out of the bytes, so a "negative" one (the first beta's) works the same way.
procedure TCstDbModernBuildTests.TestSkillArraysFallbackPattern;
const
  At = $401100;
begin
  if not Ready then Ignore(Why);
  WriteHeader(KnownStamp + 1, $8140, $2000);
  PutBytes(At, [$80,$BF,$E8,$01,$00,$00,$00, $74,$0A, $0F,$B7,$04,$4D,$60,$EB,$7E,$00, $EB,$4B,
                $80,$BF,$E9,$01,$00,$00,$00, $74,$0A, $0F,$B7,$04,$4D,$60,$EA,$7E,$00, $EB,$38,
                $0F,$B7,$04,$4D,$E0,$EA,$7E,$00, $EB,$2E]);

  Cst.Update('7.0.117.1', PHnd);

  Eq('C_SKILLSPOS: base values', $007EEB60, Cst.SKILLSPOS);
  Eq('B_SKILLDIST: the values with bonuses sit before them', $FFFFFF80, Cst.BSKILLDIST);
end;

////////////////////////////////////////////////////////////////////////////////
// What chooseskill / #Skill and uo.dll's GetSkill read: the base value from C_SKILLSPOS, the
// value with bonuses B_SKILLDIST away from it. Magery (code 25) at 100.0 base, 105.0 with an item.
procedure TCstDbModernBuildTests.TestSkillValuesComeFromTheirOwnArrays;
begin
  if not Ready then Ignore(Why);
  WriteHeader(KnownStamp, $8140, $2000);
  PutBytes($57C6F9, [$E8]);
  Sel := TUOSel.Create;
  Sel.CstDB.Update('7.0.117.1', PHnd);
  Vr := TUOVar.Create(Sel);
  Cmd := TFakeClientCmd.Create(Sel, Vr, nil);
  Cmd.FakeHandle := PHnd;
  PutBytes($7EEB60 + 25 * 2, [$E8, $03]);              // base: 1000
  PutBytes($7EEAE0 + 25 * 2, [$1A, $04]);              // with bonuses: 1050
  PutBytes($7EEA60 + 25 * 2, [$E8, $03]);              // cap: 1000
  PutBytes($7EEA20 + 25, [2]);                          // locked

  Cmd.GetSkill('mage');

  Eq('base value (chooseskill ... real)', 1000, Cmd.SkillReal);
  Eq('value with bonuses (#Skill)', 1050, Cmd.SkillNorm);
  Eq('cap', 1000, Cmd.SkillCap);
  Eq('lock', 2, Cmd.SkillLock);
end;

////////////////////////////////////////////////////////////////////////////////
/// Buff bar on the fixed-base clients /////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////
// The two signatures added to ScannerTable_Post6062, with the bytes of the real client.exe
// (7.0.117.1) around them: the scanner resolves the same addresses the live client showed.
procedure TCstDbModernBuildTests.TestFixedBaseBuffBarLayoutAndScan;
const
  TimerAt  = $401200;
  ClilocAt = $401300;
begin
  if not Ready then Ignore(Why);
  WriteHeader(KnownStamp, $0000);                       // no DYNAMIC_BASE: a fixed-base build
  // mov edx,[eax+8]; push edx; mov ecx,TIMERMAP; call lookup; call ftol; push edi; mov ecx,esi; mov ebp,eax
  PutBytes(TimerAt, [$8B,$50,$08,$52,$B9]);
  PutDWord(TimerAt + 5, $01ECB63C);
  PutBytes(TimerAt + 9, [$E8]);
  PutDWord(TimerAt + 10, $00170BA5);
  PutBytes(TimerAt + 14, [$E8]);
  PutDWord(TimerAt + 15, $00199840);
  PutBytes(TimerAt + 19, [$57,$8B,$CE,$8B,$E8]);
  // the cliloc wrapper: setne al; push esi; mov esi,[esp+0Ch]; mov dword [esp+4],0; push eax; push ecx; mov ecx,[manager]; ...
  PutBytes(ClilocAt, [$0F,$94,$C0,$56,$8B,$74,$24,$0C,$C7,$44,$24,$04,$00,$00,$00,$00,$50,$51,$8B,$0D]);
  PutDWord(ClilocAt + 20, $00A01B9C);
  PutBytes(ClilocAt + 24, [$56,$E8]);
  PutDWord(ClilocAt + 26, $FFFFFD88);
  PutBytes(ClilocAt + 30, [$8B,$C6,$5E,$59,$C3]);

  Cst.Update('7.0.117.1', PHnd);

  AssertFalse('modern', Cst.ISMODERN);
  Eq('C_BUFFTIMERS', $01ECB63C, Cst.BUFFTIMERS);
  Eq('C_CLILOC', $00A01B9C, Cst.CLILOC);
  Eq('icon vector', $D0, Cst.BBUFFVEC);
  Eq('the rest of the fixed-base table is unchanged', $00A590C4, Cst.CHARPTR);
end;

////////////////////////////////////////////////////////////////////////////////
// Memory laid out the way client.exe has it (read live): the icon vector at gump+$D0, the tree heads
// one dword into the map objects, cliloc nodes with the key at +$0C and the text pointer at +$10.
procedure TCstDbModernBuildTests.TestFixedBaseBuffBarIsReadWithItsOwnContainerLayout;
const
  Heap    = BuffHeap;
  Head    = BuffHeap + $6100;
  THead   = BuffHeap + $8000;
  Manager = $00A01B9C;               // C_CLILOC: global -> manager object
  Timers  = $00A02000;               // C_BUFFTIMERS: the map object itself
var
  Next : Cardinal;
begin
  if not Ready then Ignore(Why);
  WriteHeader(KnownStamp, $0000, $2000);                 // fixed-base, code = $401000..$403000
  if VirtualAllocEx(PHnd, Pointer(BuffHeap), $10000, MEM_RESERVE or MEM_COMMIT, PAGE_READWRITE) = nil then
    Ignore('Cannot map the fake buff-bar heap (Win32 error ' + IntToStr(GetLastError) + ').');
  // the two scanned globals, as a scan would have found them
  PutBytes($401100, [$8B,$50,$08,$52,$B9]);
  PutDWord($401105, Timers);
  PutBytes($401109, [$E8,$00,$00,$00,$00,$E8,$00,$00,$00,$00,$57,$8B,$CE,$8B,$E8]);
  PutBytes($401200, [$0F,$94,$C0,$56,$8B,$74,$24,$0C,$C7,$44,$24,$04,$00,$00,$00,$00,$50,$51,$8B,$0D]);
  PutDWord($401214, Manager);
  PutBytes($401218, [$56,$E8,$00,$00,$00,$00,$8B,$C6,$5E,$59,$C3]);

  Sel := TUOSel.Create;
  Sel.CstDB.Update('7.0.117.1', PHnd);
  Vr := TUOVar.Create(Sel);
  Cmd := TFakeClientCmd.Create(Sel, Vr, nil);
  Cmd.FakeHandle := PHnd;
  Eq('C_CLILOC found by the scan', Manager, Sel.CstDB.CLILOC);
  Eq('C_BUFFTIMERS found by the scan', Timers, Sel.CstDB.BUFFTIMERS);
  Next := Sel.CstDB.BCONTNEXT;

  PutStr(Heap + $100, 'menubar');
  PutStr(Heap + $120, 'BuffIcons Gump');
  PutDWord(Sel.CstDB.CONTPOS, Heap + $1000);
  PutDWord(Heap + $1000 + 8, Heap + $100);
  PutDWord(Heap + $1000 + Next, Heap + $2000);
  PutDWord(Heap + $2000 + 8, Heap + $120);
  PutDWord(Heap + $2000 + $D0, Heap + $4000);
  PutDWord(Heap + $2000 + $D4, Heap + $4000 + 2 * $1B0);
  PutBuffEntry(Heap + $4000, $7565, 0, -1, 1075655, 1075656, '');
  PutBuffEntry(Heap + $4000 + $1B0, $7542, 120, 1, 1075847, 1075848, '11'#9'11'#9'11');

  // cliloc: manager -> object whose second dword is the head; node key +$0C, text pointer +$10
  PutDWord(Manager, Heap + $6000);
  PutDWord(Heap + $6000 + 4, Head);
  PutDWord(Head + 4, Heap + $6200);
  PutDWord(Heap + $6200, Heap + $6300);   PutDWord(Heap + $6200 + 8, Heap + $6400);
  PutDWord(Heap + $6200 + $0C, 1075847);  PutDWord(Heap + $6200 + $10, Heap + $7100);
  PutDWord(Heap + $6300, Heap + $6500);   PutDWord(Heap + $6300 + 8, Head);
  PutDWord(Heap + $6300 + $0C, 1075656);  PutDWord(Heap + $6300 + $10, Heap + $7080);
  PutDWord(Heap + $6500, Head);           PutDWord(Heap + $6500 + 8, Head);
  PutDWord(Heap + $6500 + $0C, 1075655);  PutDWord(Heap + $6500 + $10, Heap + $7000);
  PutDWord(Heap + $6400, Head);           PutDWord(Heap + $6400 + 8, Head);
  PutDWord(Heap + $6400 + $0C, 1075848);  PutDWord(Heap + $6400 + $10, Heap + $7110);
  PutStr(Heap + $7000, 'Hidden/Stealthing');
  PutStr(Heap + $7080, 'You are hidden.');
  PutStr(Heap + $7100, 'Bless');
  PutStr(Heap + $7110, '+~1_STR~% Strength.<br>+~2_DEX~% Dexterity.<br>+~3_INT~% Intelligence.');

  // buff timers: the map object -> (proxy dword) head; node key +$10, double +$28
  PutDWord(Timers + 4, THead);
  PutDWord(THead + 4, Heap + $8100);
  PutDWord(Heap + $8100, THead);  PutDWord(Heap + $8100 + 8, THead);
  PutDWord(Heap + $8100 + $10, 1);
  PutDouble(Heap + $8100 + $28, 70.0);

  AssertTrue('the bar is readable', Cmd.ScanBuffs);
  Eq('buffs', 2, Cmd.BuffCnt);
  AssertEquals('Hiding', 'Hidden/Stealthing', Cmd.BuffRes.Name);
  Eq('Hiding: no timer', -1, Cmd.BuffRes.Time);
  Cmd.GetBuff(1);
  Eq('Bless: icon', $7542, Cmd.BuffRes.ID);
  AssertEquals('Bless', 'Bless', Cmd.BuffRes.Name);
  AssertEquals('Bless: description', '+11% Strength. +11% Dexterity. +11% Intelligence.', Cmd.BuffRes.Desc);
  Eq('Bless: seconds left', 70, Cmd.BuffRes.Time);
end;

////////////////////////////////////////////////////////////////////////////////
// A fixed-base build whose code the scanner does not recognise gets the layout constants but no
// addresses: unsupported, so a buff bar that is open still reads as not available.
procedure TCstDbModernBuildTests.TestFixedBaseBuildWithoutTheScannedAddressesHasNoBuffBar;
begin
  if not Ready then Ignore(Why);
  WriteHeader(KnownStamp, $0000, $2000);
  Sel := TUOSel.Create;
  Sel.CstDB.Update('7.0.117.1', PHnd);
  Vr := TUOVar.Create(Sel);
  Cmd := TFakeClientCmd.Create(Sel, Vr, nil);
  Cmd.FakeHandle := PHnd;

  Eq('layout', $D0, Sel.CstDB.BBUFFVEC);
  Eq('C_CLILOC', 0, Sel.CstDB.CLILOC);
  AssertFalse(Cmd.ScanBuffs);
  Eq('count', 0, Cmd.BuffCnt);
end;

////////////////////////////////////////////////////////////////////////////////
/// House pieces (port addition, the pathfinder) ///////////////////////////////
////////////////////////////////////////////////////////////////////////////////
const
  HouseHeap = $03000000;
  MultiHead = $00A50000;          // C_MULTILIST, inside the fake image
  WorldGrid = $00A40000;          // C_WORLDGRID: 64 x 64 dwords, $A40000..$A44000
  StaticVT  = $006C3D9C;          // C_STATICVT

// The beta's remove routine of its list of drawn house pieces, byte for byte as at $5A1F00 in the
// build stamped $6AD6CEB3 but for the two globals.
procedure TCstDbModernBuildTests.TestUnknownModernBuildFindsTheMultiListByScanning;
const
  At = $401100;
begin
  if not Ready then Ignore(Why);
  WriteHeader(KnownStamp + 1, $8140, $2000);          // code = $401000..$403000
  PutBytes(At, [$39,$0D]);
  PutDWord(At + 2, MultiHead);
  PutBytes(At + 6, [$75,$0B,$8B,$81,$9C,$00,$00,$00,$A3]);
  PutDWord(At + 15, MultiHead);
  PutBytes(At + 19, [$39,$0D]);
  PutDWord(At + 21, MultiHead + $10);
  PutBytes(At + 25, [$75,$0B,$8B,$81,$A0,$00,$00,$00,$A3]);
  PutDWord(At + 34, MultiHead + $10);

  Cst.Update('7.0.117.1', PHnd);

  AssertTrue('modern', Cst.ISMODERN);
  Eq('C_MULTILIST', MultiHead, Cst.MULTILIST);
  Eq('B_MULTINEXT from the layout', $9C, Cst.BMULTINEXT);
  Eq('no grid on a modern build', 0, Cst.WORLDGRID);
end;

// client.exe 7.0.117.1's grid cell lookup ($44DAC0) and static object constructor ($5BB1E8), byte for
// byte but for the two addresses, in a fixed-base fake client.
procedure TCstDbModernBuildTests.PutGridSignatures;
begin
  WriteHeader(KnownStamp, $0000, $2000);              // fixed-base, code = $401000..$403000
  PutBytes($401100, [$8B,$44,$24,$08,$8B,$4C,$24,$04,$83,$E0,$3F,$C1,$E0,$06,$83,$E1,$3F,$03,$C1,
                     $56,$8B,$34,$85]);
  PutDWord($401117, WorldGrid);
  PutBytes($40111B, [$85,$F6,$75,$04,$33,$C0,$5E,$C3,$8B,$46,$18,$85,$C0,$57,$74,$4E]);
  PutBytes($401200, [$E8,$33,$08,$E9,$FF,$33,$C0,$C7,$06]);
  PutDWord($401209, StaticVT);
  PutBytes($40120D, [$89,$86,$88,$00,$00,$00,$89,$86,$8C,$00,$00,$00,$89,$86,$90,$00,$00,$00,
                     $C6,$86,$94,$00,$00,$00,$FF,$89,$86,$98,$00,$00,$00,$89,$86,$9C,$00,$00,$00,
                     $88,$86,$A0,$00,$00,$00,$89,$86,$A4,$00,$00,$00]);
end;

procedure TCstDbModernBuildTests.TestFixedBaseFindsTheWorldGridByScanning;
begin
  if not Ready then Ignore(Why);
  PutGridSignatures;

  Cst.Update('7.0.117.1', PHnd);

  AssertFalse('fixed-base', Cst.ISMODERN);
  Eq('C_WORLDGRID', WorldGrid, Cst.WORLDGRID);
  Eq('C_STATICVT', StaticVT, Cst.STATICVT);
  Eq('B_GRIDNEXT', $18, Cst.BGRIDNEXT);
  Eq('B_GRIDSIZE', 64, Cst.BGRIDSIZE);
  Eq('B_MULTIOWNER', $A4, Cst.BMULTIOWNER);
  Eq('no list on a fixed-base build', 0, Cst.MULTILIST);
end;

// An older build the patterns match (7.0.108.0 is: the scan found its grid and vtable in the running
// client) has the same layout, which no older milestone lists: the getters supply it.
procedure TCstDbModernBuildTests.TestOlderFixedBaseGetsTheGridLayoutToo;
begin
  if not Ready then Ignore(Why);
  PutGridSignatures;

  Cst.Update('7.0.108.0', PHnd);

  Eq('C_WORLDGRID', WorldGrid, Cst.WORLDGRID);
  Eq('C_STATICVT', StaticVT, Cst.STATICVT);
  Eq('B_GRIDNEXT', $18, Cst.BGRIDNEXT);
  Eq('B_GRIDSIZE', 64, Cst.BGRIDSIZE);
  Eq('B_MULTIOWNER', $A4, Cst.BMULTIOWNER);
end;

// Three pieces in the list, as the beta keeps them: X/Y/Z at B_POS, the graphic at B_ITEMTYPE, the next
// at +$9C. The one 50 tiles away is out of range.
procedure TCstDbModernBuildTests.TestPathLiveObjectsReadsTheMultiList;

  procedure Piece(At, X, Y, Z, Graphic, Next : Cardinal);
  begin
    PutBytes(At + $48, [Byte(X), Byte(X shr 8), Byte(Y), Byte(Y shr 8), Byte(Z), Byte(Z shr 8)]);
    PutBytes(At + $70, [Byte(Graphic), Byte(Graphic shr 8)]);
    PutDWord(At + $9C, Next);
  end;

var
  Objs : TLiveObjs;
begin
  TestUnknownModernBuildFindsTheMultiListByScanning;
  if VirtualAllocEx(PHnd, Pointer(HouseHeap), $10000, MEM_RESERVE or MEM_COMMIT, PAGE_READWRITE) = nil then
    Ignore('Cannot map the fake heap (Win32 error ' + IntToStr(GetLastError) + ').');
  Sel := TUOSel.Create;
  Sel.CstDB.Update('7.0.117.1', PHnd);
  Vr := TUOVar.Create(Sel);
  Cmd := TFakeClientCmd.Create(Sel, Vr, nil);
  Cmd.FakeHandle := PHnd;

  PutDWord(MultiHead, HouseHeap + $100);
  Piece(HouseHeap + $100, 2709, 509, 21, $0677, HouseHeap + $300);
  Piece(HouseHeap + $300, 2711, 509, 21, $01D0, HouseHeap + $500);
  Piece(HouseHeap + $500, 2759, 509, 21, $01D0, 0);

  Cmd.PathLiveObjects(2709, 511, 40, Objs);
  Eq('two pieces within range', 2, Length(Objs));
  AssertTrue('a house piece', Objs[0].Kind = lkMulti);
  Eq('x', 2709, Objs[0].X);
  Eq('y', 509, Objs[0].Y);
  Eq('z', 21, Objs[0].Z);
  Eq('graphic', $0677, Objs[0].Graphic);
  Eq('the next one', 2711, Objs[1].X);
end;

// One cell of client.exe's grid, (2709,511), holding: a map static (no owner), a land tile (another class,
// with something at +$A4), an object of the next cell (a stale or wrapped chain), and a house piece. Only
// the house piece is one.
procedure TCstDbModernBuildTests.TestPathLiveObjectsReadsHousePiecesFromTheWorldGrid;

  procedure Obj(At, VT, Owner, X, Y, Z, Graphic, Next : Cardinal);
  begin
    PutDWord(At, VT);
    PutDWord(At + $18, Next);
    PutBytes(At + $24, [Byte(X), Byte(X shr 8), Byte(Y), Byte(Y shr 8), Byte(Z), Byte(Z shr 8)]);
    PutBytes(At + $38, [Byte(Graphic), Byte(Graphic shr 8)]);
    PutDWord(At + $A4, Owner);
  end;

var
  Objs : TLiveObjs;
  Cell : Cardinal;
begin
  TestFixedBaseFindsTheWorldGridByScanning;
  if VirtualAllocEx(PHnd, Pointer(HouseHeap), $10000, MEM_RESERVE or MEM_COMMIT, PAGE_READWRITE) = nil then
    Ignore('Cannot map the fake heap (Win32 error ' + IntToStr(GetLastError) + ').');
  Sel := TUOSel.Create;
  Sel.CstDB.Update('7.0.117.1', PHnd);
  Vr := TUOVar.Create(Sel);
  Cmd := TFakeClientCmd.Create(Sel, Vr, nil);
  Cmd.FakeHandle := PHnd;

  Cell := (511 mod 64) * 64 + 2709 mod 64;
  PutDWord(WorldGrid + Cell * 4, HouseHeap + $100);
  Obj(HouseHeap + $100, StaticVT, 0, 2709, 511, 15, $0ED7, HouseHeap + $200);              // map static
  Obj(HouseHeap + $200, $006C3CCC, HouseHeap, 2709, 511, 15, $00C8, HouseHeap + $300);     // land
  Obj(HouseHeap + $300, StaticVT, HouseHeap, 2710, 511, 21, $0521, HouseHeap + $400);      // next cell's
  Obj(HouseHeap + $400, StaticVT, HouseHeap, 2709, 511, 21, $0521, 0);                     // house piece

  Cmd.PathLiveObjects(2709, 511, 40, Objs);
  Eq('the house piece only', 1, Length(Objs));
  AssertTrue('a house piece', Objs[0].Kind = lkMulti);
  Eq('x', 2709, Objs[0].X);
  Eq('z', 21, Objs[0].Z);
  Eq('graphic', $0521, Objs[0].Graphic);
end;

////////////////////////////////////////////////////////////////////////////////
// The mount and the equip layer. The client keeps a worn item's wearer at B_ITEMID+4 (where ScanItems
// reads an item's container) and its layer in the byte after the status byte (B_ITEMID+B_CHARSTATUS+1),
// as both clients' equip routines write them: client.exe +$AC / +$CD, client_beta.exe +$11C / +$13D.
// The fake world, in FindItem's item list from C_CHARPTR:
//   player (ID 1) -> backpack worn in layer 21 -> an item inside it (a stale 7 in its layer byte) ->
//   an item on the ground -> the mount worn in layer 25 -> another mobile (ID 2) -> its own mount.

const
  MountHeap   = $04000000;
  MPlayer     = MountHeap;
  MBackpack   = MountHeap + $400;
  MInBag      = MountHeap + $800;
  MGround     = MountHeap + $C00;
  MMount      = MountHeap + $1000;
  MOther      = MountHeap + $1400;
  MOtherMount = MountHeap + $1800;
  ModernCharPtr = $00B33F44;      // C_CHARPTR of the first beta, beyond the fake image

// Fixed-base: ID $A8, graphic $38, kind $20 (B_POS $24 - 4), layer $CD. Modern: ID $118, graphic $70,
// kind $44 (B_POS $48 - 4), layer $13D.
procedure TCstDbModernBuildTests.PutObj(Modern : Boolean; At, ID, Graphic, Kind, Cont, Layer, Next : Cardinal);
var
  OID, OTyp, OKind : Cardinal;
begin
  if Modern then
  begin
    OID := $118;
    OTyp := $70;
    OKind := $44;
  end
  else
  begin
    OID := $A8;
    OTyp := $38;
    OKind := $20;
  end;
  PutDWord(At + OID, ID);
  PutBytes(At + OTyp, [Byte(Graphic), Byte(Graphic shr 8)]);
  PutBytes(At + OKind, [Byte(Kind)]);
  PutDWord(At + OID + 4, Cont);
  PutBytes(At + OID + $24 + 1, [Byte(Layer)]);
  PutDWord(At + OID + $0C, Next);
end;

procedure TCstDbModernBuildTests.OpenMountWorld(Modern : Boolean);
var
  CharPtr : Cardinal;
begin
  if not Ready then Ignore(Why);
  if Modern then WriteHeader(KnownStamp, $8140, $2000)
  else WriteHeader(KnownStamp, $0000, $2000);
  if VirtualAllocEx(PHnd, Pointer(MountHeap), $10000, MEM_RESERVE or MEM_COMMIT, PAGE_READWRITE) = nil then
    Ignore('Cannot map the fake heap (Win32 error ' + IntToStr(GetLastError) + ').');
  if Modern and (VirtualAllocEx(PHnd, Pointer(ModernCharPtr and $FFFFF000), $1000,
    MEM_RESERVE or MEM_COMMIT, PAGE_READWRITE) = nil) then
    Ignore('Cannot map the fake C_CHARPTR (Win32 error ' + IntToStr(GetLastError) + ').');
  Sel := TUOSel.Create;
  Sel.CstDB.Update('7.0.117.1', PHnd);
  Vr := TUOVar.Create(Sel);
  Cmd := TFakeClientCmd.Create(Sel, Vr, nil);
  Cmd.FakeHandle := PHnd;
  AssertEquals('layout', Modern, Sel.CstDB.ISMODERN);
  if Modern then CharPtr := ModernCharPtr else CharPtr := $00A590C4;
  Eq('C_CHARPTR', CharPtr, Sel.CstDB.CHARPTR);

  PutDWord(CharPtr, MPlayer);
  PutObj(Modern, MPlayer, 1, $0190, 1, 0, 0, MBackpack);
  PutObj(Modern, MBackpack, $40000003, $0E75, 0, MPlayer, 21, MInBag);
  PutObj(Modern, MInBag, $40000010, $0F7A, 0, MBackpack, 7, MGround);
  PutObj(Modern, MGround, $40000020, $0EED, 1, 0, 0, MMount);
  PutObj(Modern, MMount, $402CD2FA, $3EA0, 0, MPlayer, 25, MOther);
  PutObj(Modern, MOther, 2, $0190, 1, 0, 0, MOtherMount);
  PutObj(Modern, MOtherMount, $40000099, $3E9F, 0, MOther, 25, 0);
end;

// Selects the scanned item with this ID (as FindItem would), False when there is none.
function TCstDbModernBuildTests.FindScanned(ID : Cardinal) : Boolean;
var
  i : Integer;
begin
  for i := 0 to Integer(Cmd.ItemCnt) - 1 do
  begin
    Cmd.GetItem(i);
    if Cmd.ItemRes.ItemID = ID then Exit(True);
  end;
  Result := False;
end;

procedure TCstDbModernBuildTests.TestCharMountFindsTheMountOnAFixedBaseClient;
var
  ID, Typ : Cardinal;
begin
  OpenMountWorld(False);
  AssertTrue('mounted', Cmd.CharMount(ID, Typ));
  Eq('the mount''s ID', $402CD2FA, ID);
  Eq('the mount''s type', $3EA0, Typ);

  // dismounted: only the other mobile's mount is left in the list, and it isn't ours
  PutObj(False, MGround, $40000020, $0EED, 1, 0, 0, MOther);
  AssertFalse('not mounted', Cmd.CharMount(ID, Typ));
  Eq('no ID', 0, ID);
  Eq('no type', 0, Typ);
end;

procedure TCstDbModernBuildTests.TestCharMountFindsTheMountOnAModernClient;
var
  ID, Typ : Cardinal;
begin
  OpenMountWorld(True);
  AssertTrue('mounted', Cmd.CharMount(ID, Typ));
  Eq('the mount''s ID', $402CD2FA, ID);
  Eq('the mount''s type', $3EA0, Typ);

  Cmd.ScanItems(False);
  AssertTrue(FindScanned($40000003));
  Eq('the backpack''s layer', 21, Cmd.ItemRes.ItemLayer);
  AssertTrue(FindScanned($40000010));
  Eq('in the backpack: no layer', -1, Cmd.ItemRes.ItemLayer);

  PutObj(True, MGround, $40000020, $0EED, 1, 0, 0, MOther);
  AssertFalse('not mounted', Cmd.CharMount(ID, Typ));
end;

// Only an item a mobile wears gets a layer; every field FindItem already had stays as it was.
procedure TCstDbModernBuildTests.TestScanItemsKeepsTheLayerOfWornItemsOnly;
begin
  OpenMountWorld(False);
  Cmd.ScanItems(False);

  AssertTrue('the backpack', FindScanned($40000003));
  Eq('layer', 21, Cmd.ItemRes.ItemLayer);
  Eq('type', $0E75, Cmd.ItemRes.ItemType);
  Eq('kind', 0, Cmd.ItemRes.ItemKind);
  Eq('container: the player', 1, Cmd.ItemRes.ContID);

  AssertTrue('the item in the backpack', FindScanned($40000010));
  Eq('no layer, though its byte says 7', -1, Cmd.ItemRes.ItemLayer);
  Eq('container: the backpack', $40000003, Cmd.ItemRes.ContID);

  AssertTrue('the item on the ground', FindScanned($40000020));
  Eq('no layer', -1, Cmd.ItemRes.ItemLayer);
  Eq('kind', 1, Cmd.ItemRes.ItemKind);

  AssertTrue('the mount', FindScanned($402CD2FA));
  Eq('layer', 25, Cmd.ItemRes.ItemLayer);
  AssertTrue('the other mobile''s mount', FindScanned($40000099));
  Eq('layer', 25, Cmd.ItemRes.ItemLayer);
  Eq('container: the other mobile', 2, Cmd.ItemRes.ContID);
end;

// MOVEITEM's view of the list (TUOCmd.ItemSnapshot): every object with its kind, container and stack,
// the character first; an item FindItem would skip (no gump, IgnoreItem) is there; and a script's
// FINDITEM results (ItemCnt, ItemRes) are as they were.
procedure TCstDbModernBuildTests.CheckItemSnapshot(Modern : Boolean);
var
  Items   : TItemSnaps;
  i, k    : Integer;
  Cnt     : Cardinal;
  Res     : TItemRes;

  function At(ID : Cardinal) : Integer;
  var
    j : Integer;
  begin
    for j := 0 to High(Items) do
      if Items[j].ID = ID then Exit(j);
    Result := -1;
  end;

begin
  OpenMountWorld(Modern);
  PutBytes(MInBag + Sel.CstDB.BITEMSTACK, [42, 0]);
  PutBytes(MGround + Sel.CstDB.BITEMSTACK, [7, 1]);
  Cmd.IgnoreItem($40000010);
  Cmd.ScanItems(False);
  AssertFalse('FindItem skips the ignored item', FindScanned($40000010));
  Cmd.GetItem(0);
  Cnt := Cmd.ItemCnt;
  Res := Cmd.ItemRes;

  AssertTrue('read', Cmd.ItemSnapshot(Items));
  Eq('every object', 7, Length(Items));
  Eq('the character first', 1, Items[0].ID);

  k := At($40000010);
  AssertTrue('the ignored item, in a bag with no gump', k >= 0);
  Eq('kind', 0, Items[k].Kind);
  Eq('container: the backpack', $40000003, Items[k].Cont);
  Eq('stack', 42, Items[k].Stack);
  Eq('type', $0F7A, Items[k].Typ);

  k := At($40000020);
  Eq('on the ground', 1, Items[k].Kind);
  Eq('no container', 0, Items[k].Cont);
  Eq('stack', 263, Items[k].Stack);

  Eq('the backpack is the character''s', 1, Items[At($40000003)].Cont);
  Eq('the other mount is the other mobile''s', 2, Items[At($40000099)].Cont);

  Eq('FINDITEM''s count is as it was', Cnt, Cmd.ItemCnt);
  Eq('FINDITEM''s item is as it was', Res.ItemID, Cmd.ItemRes.ItemID);
  for i := 0 to High(Items) do
    AssertTrue('a real ID', Items[i].ID <> 0);
end;

procedure TCstDbModernBuildTests.TestItemSnapshotOnAFixedBaseClient;
begin
  CheckItemSnapshot(False);
end;

procedure TCstDbModernBuildTests.TestItemSnapshotOnAModernClient;
begin
  CheckItemSnapshot(True);
end;

// The walker's refresh reads the object list once: PathLiveObjects says whether the character
// rides as CharMount does, and gives the same objects as without that question.
procedure TCstDbModernBuildTests.CheckLiveObjectsTellTheMount(Modern : Boolean);
var
  Plain   : TLiveObjs;
  Objs    : TLiveObjs;
  Rides   : Boolean;
  ID, Typ : Cardinal;
  i       : Integer;
begin
  OpenMountWorld(Modern);
  Cmd.PathLiveObjects(0, 0, 100000, Plain);
  Rides := False;
  Cmd.PathLiveObjects(0, 0, 100000, Objs, @Rides);
  AssertTrue('rides', Rides);
  AssertTrue('as CharMount says', Cmd.CharMount(ID, Typ));
  Eq('the same objects', Length(Plain), Length(Objs));
  AssertTrue('the list has ground objects', Length(Objs) > 0);
  for i := 0 to High(Objs) do
    Eq('object ' + IntToStr(i), Plain[i].ID, Objs[i].ID);

  PutObj(Modern, MGround, $40000020, $0EED, 1, 0, 0, MOther);   // dismounted
  Rides := True;
  Cmd.PathLiveObjects(0, 0, 100000, Objs, @Rides);
  AssertFalse('on foot', Rides);
  AssertFalse('CharMount agrees', Cmd.CharMount(ID, Typ));
end;

procedure TCstDbModernBuildTests.TestLiveObjectsTellTheMountOnAFixedBaseClient;
begin
  CheckLiveObjectsTellTheMount(False);
end;

procedure TCstDbModernBuildTests.TestLiveObjectsTellTheMountOnAModernClient;
begin
  CheckLiveObjectsTellTheMount(True);
end;

////////////////////////////////////////////////////////////////////////////////
// #EnemyHits. The enemy gump keeps the current and the maximum hits as the shard sent them, and
// the client draws its bar as current / maximum (client.exe 7.0.117.33 $5432CA: current +$C4,
// maximum +$C0, serial +$C8). On beta 7.0.117.31 the bar the client opens for a new enemy (0xAA,
// constructor $610420) keeps current +$154, maximum +$150, serial +$158; its targeting-system bar
// (+$158 / +$154 / +$150) is not the one C_ENEMYHITS points at. ModernUO sends them out of 100,
// RunUO out of 25.
const
  EnemyGump      = $04000000;      // fake heap
  FixedEnemyPtr  = $009A564C;      // C_ENEMYHITS of client.exe 7.0.117.1 (milestone 0)
  ModernEnemyPtr = $00C8B858;      // C_ENEMYHITS of the first beta, beyond the fake image
  EnemySerial    = $00001234;

function TCstDbModernBuildTests.OpenEnemyGump(Modern : Boolean) : TFakeClientVar;
var
  Ptr : Cardinal;
begin
  if not Ready then Ignore(Why);
  if Modern then WriteHeader(KnownStamp, $8140, $2000)
  else WriteHeader(KnownStamp, $0000, $2000);
  if VirtualAllocEx(PHnd, Pointer(EnemyGump), $1000, MEM_RESERVE or MEM_COMMIT, PAGE_READWRITE) = nil then
    Ignore('Cannot map the fake heap (Win32 error ' + IntToStr(GetLastError) + ').');
  if Modern and (VirtualAllocEx(PHnd, Pointer(ModernEnemyPtr and $FFFFF000), $1000,
    MEM_RESERVE or MEM_COMMIT, PAGE_READWRITE) = nil) then
    Ignore('Cannot map the fake C_ENEMYHITS (Win32 error ' + IntToStr(GetLastError) + ').');
  Sel := TUOSel.Create;
  Sel.CstDB.Update('7.0.117.1', PHnd);
  Result := TFakeClientVar.Create(Sel);
  Result.FakeHandle := PHnd;
  Vr := Result;
  AssertEquals('layout', Modern, Sel.CstDB.ISMODERN);
  if Modern then Ptr := ModernEnemyPtr else Ptr := FixedEnemyPtr;
  Eq('C_ENEMYHITS', Ptr, Sel.CstDB.ENEMYHITS);

  PutDWord(Ptr, EnemyGump);
  PutDWord(EnemyGump, $00777777);                      // vtable
  PutDWord(EnemyGump + 4, $FEEDBEEF);
  if Modern then PutDWord(EnemyGump + $158, EnemySerial)
  else PutDWord(EnemyGump + $C8, EnemySerial);
end;

procedure TCstDbModernBuildTests.PutEnemyHits(Modern : Boolean; Max, Cur : Cardinal);
begin
  if Modern then
  begin
    PutDWord(EnemyGump + $150, Max);
    PutDWord(EnemyGump + $154, Cur);
  end
  else
  begin
    PutDWord(EnemyGump + $C0, Max);
    PutDWord(EnemyGump + $C4, Cur);
  end;
end;

procedure TCstDbModernBuildTests.TestEnemyHitsIsAPercentOnAFixedBaseClient;
var
  V : TFakeClientVar;
begin
  V := OpenEnemyGump(False);
  Eq('B_ENEMYHPVAL: the current hits', $C4, Sel.CstDB.BENEMYHPVAL);

  PutEnemyHits(False, 100, 94);                        // ModernUO; times 4 read 376 here
  Eq('ModernUO, out of 100', 94, V.EnemyHits);
  AssertTrue('VarRes', V.VarRes);
  PutEnemyHits(False, 25, 24);                         // RunUO: the same as EasyUO's times 4
  Eq('RunUO, out of 25', 96, V.EnemyHits);
  PutEnemyHits(False, 25, 25);
  Eq('full health', 100, V.EnemyHits);
  PutEnemyHits(False, 120, 113);                       // a shard that sends the real hits
  Eq('real hits', 94, V.EnemyHits);
  PutEnemyHits(False, 0, 5);                           // no maximum: the original formula
  Eq('no maximum', 20, V.EnemyHits);
  AssertTrue('VarRes', V.VarRes);
end;

procedure TCstDbModernBuildTests.TestEnemyHitsIsAPercentOnAModernClient;
var
  V : TFakeClientVar;
begin
  V := OpenEnemyGump(True);
  Eq('B_ENEMYHPVAL: the current hits', $154, Sel.CstDB.BENEMYHPVAL);

  PutEnemyHits(True, 100, 94);
  Eq('ModernUO, out of 100', 94, V.EnemyHits);
  AssertTrue('VarRes', V.VarRes);
  PutEnemyHits(True, 25, 6);
  Eq('RunUO, out of 25', 24, V.EnemyHits);
end;

procedure TCstDbModernBuildTests.TestEnemyHitsIsNAWithoutAnEnemyGump;
var
  V : TFakeClientVar;
begin
  V := OpenEnemyGump(False);
  PutEnemyHits(False, 100, 50);
  Eq('the gump', 50, V.EnemyHits);
  AssertTrue('VarRes', V.VarRes);

  PutDWord(EnemyGump + 4, 0);                          // not a gump any more
  Eq('not a gump', 0, V.EnemyHits);
  AssertFalse('VarRes: not a gump', V.VarRes);

  PutDWord(EnemyGump + 4, $FEEDBEEF);
  PutDWord(FixedEnemyPtr, 0);                          // no enemy
  Eq('no enemy', 0, V.EnemyHits);
  AssertFalse('VarRes: no enemy', V.VarRes);
end;

////////////////////////////////////////////////////////////////////////////////
// C_ENEMYHITS on the beta stamped $6AD6CEB3, byte for byte from it: the creator of the bar the 0xAA
// handler opens for a new enemy ($612AB3, global $CB2FA0), its twin for the last target ($612983,
// $CB2F9C, tagged 1 instead of 2) and the targeting system's bar ($613118, $CB2F90). The attack bar's
// pattern is last in the table, so it decides wherever it sits in memory; the twin matches nothing.
procedure TCstDbModernBuildTests.TestNextBetaFindsTheAttackBarByScanning;
begin
  if not Ready then Ignore(Why);
  WriteHeader($6AD6CEB3, $8140, $2000);               // code = $401000..$403000
  PutBytes($401100, [$A1,$68,$A8,$90,$00,$89,$0D,$A0,$2F,$CB,$00,$C7,$41,$64,$00,$00,
                $00,$00,$C7,$41,$5C,$00,$00,$00,$00,$89,$41,$58,$85,$C0,$74,$03,
                $89,$48,$5C,$A1,$38,$A8,$90,$00,$85,$C0,$89,$0D,$68,$A8,$90,$00,
                $0F,$44,$C1,$C7,$81,$4C,$01,$00,$00,$02,$00,$00,$00]);
  PutBytes($401200, [$A1,$68,$A8,$90,$00,$89,$0D,$9C,$2F,$CB,$00,$C7,$41,$64,$00,$00,
                $00,$00,$C7,$41,$5C,$00,$00,$00,$00,$89,$41,$58,$85,$C0,$74,$03,
                $89,$48,$5C,$A1,$38,$A8,$90,$00,$85,$C0,$C7,$81,$4C,$01,$00,$00,
                $01,$00,$00,$00,$0F,$44,$C1,$89,$0D,$68,$A8,$90,$00]);
  PutBytes($401300, [$C7,$87,$54,$01,$00,$00,$00,$00,$00,$00,$FF,$B7,$6C,$01,$00,$00,
                $C7,$05,$90,$2F,$CB,$00,$00,$00,$00,$00]);

  Cst.Update('7.0.117.31', PHnd);

  AssertEquals('C_ENEMYHITS: the attack bar', Cardinal($00CB2FA0), Cst.ENEMYHITS);
  AssertEquals('B_ENEMYHPVAL: its current hits', Cardinal($154), Cst.BENEMYHPVAL);
end;

////////////////////////////////////////////////////////////////////////////////
// The lifted item on the beta stamped $6AD6CEB3. Its pick-up function ($5AB043, byte for byte) gives
// C_LLIFTEDID; it stores the type $30 after the id, the amount at +$34 and sets the dword at +$44 to 1.
// The first beta's +$34 read the amount word and the option byte after it: 65536 with nothing lifted,
// which also made `event Drag` give up.
procedure TCstDbModernBuildTests.TestNextBetaReadsTheLiftedItem;
const
  Lifted = $00B5B700;
var
  V : TFakeClientVar;
begin
  if not Ready then Ignore(Why);
  WriteHeader($6AD6CEB3, $8140, $2000);
  PutBytes($401100, [$8B,$86,$18,$01,$00,$00,$A3,$00,$B7,$B5,$00,$8B,$C1,$25,$00,$80,
                $00,$00,$66,$89,$3D,$30,$B7,$B5,$00,$81,$E1,$FF,$3F,$00,$00]);
  if VirtualAllocEx(PHnd, Pointer(Lifted and $FFFFF000), $1000, MEM_RESERVE or MEM_COMMIT,
    PAGE_READWRITE) = nil then
    Ignore('Cannot map the fake C_LLIFTEDID (Win32 error ' + IntToStr(GetLastError) + ').');
  Sel := TUOSel.Create;
  Sel.CstDB.Update('7.0.117.31', PHnd);
  V := TFakeClientVar.Create(Sel);
  V.FakeHandle := PHnd;
  Vr := V;
  Eq('C_LLIFTEDID', Lifted, Sel.CstDB.LLIFTEDID);

  PutBytes(Lifted + $34, [$00,$00,$01,$00]);           // no amount, then the option byte that is 1
  Eq('nothing lifted', 0, V.LLiftedKind);

  PutDWord(Lifted, $4000ABCD);
  PutBytes(Lifted + $30, [$52,$0F]);                   // a dagger
  PutBytes(Lifted + $34, [$01,$00]);
  PutDWord(Lifted + $44, 1);
  Eq('#LLiftedID', $4000ABCD, V.LLiftedID);
  Eq('#LLiftedType', $0F52, V.LLiftedType);
  Eq('#LLiftedKind', 1, V.LLiftedKind);
end;

////////////////////////////////////////////////////////////////////////////////
// #ContHP: the status gump keeps the current and the maximum hits in two words, at B_CONTNEXT+$92 on
// the fixed-base builds (as in EasyUO) and at B_STATNAME+$26 on the modern ones (+$17A on the beta
// stamped $6AD6CEB3, where its hits handler writes them; the same word #Hits reads).
const
  StatHeap = $05000000;

procedure TCstDbModernBuildTests.OpenStatusGump(Modern : Boolean);
var
  V : TFakeClientVar;
begin
  if not Ready then Ignore(Why);
  if Modern then WriteHeader(KnownStamp, $8140, $2000)
  else WriteHeader(KnownStamp, $0000, $2000);
  if VirtualAllocEx(PHnd, Pointer(StatHeap), $1000, MEM_RESERVE or MEM_COMMIT, PAGE_READWRITE) = nil then
    Ignore('Cannot map the fake heap (Win32 error ' + IntToStr(GetLastError) + ').');
  Sel := TUOSel.Create;
  Sel.CstDB.Update('7.0.117.1', PHnd);
  AssertEquals('layout', Modern, Sel.CstDB.ISMODERN);
  V := TFakeClientVar.Create(Sel);
  V.FakeHandle := PHnd;
  Vr := V;
  Cmd := TFakeClientCmd.Create(Sel, Vr, nil);
  Cmd.FakeHandle := PHnd;

  PutDWord(Sel.CstDB.CONTPOS, StatHeap + $100);        // the only gump in the list
  PutDWord(StatHeap + $100, $0001);                    // a gump kind
  PutDWord(StatHeap + $100 + 8, StatHeap + $800);
  PutStr(StatHeap + $800, 'status gump');
end;

procedure TCstDbModernBuildTests.TestContHPOnAFixedBaseClient;
begin
  OpenStatusGump(False);
  Eq('B_CONTNEXT', $58, Sel.CstDB.BCONTNEXT);
  PutBytes(StatHeap + $100 + $EA, [75, 0, 150, 0]);    // 75 of 150
  AssertTrue('GetCont', Cmd.GetCont(0));
  AssertEquals('#ContName', 'status gump', Cmd.ContName);
  Eq('#ContHP', 50, Cmd.ContHP);
end;

procedure TCstDbModernBuildTests.TestContHPOnAModernClient;
begin
  OpenStatusGump(True);
  Eq('B_STATNAME', $154, Sel.CstDB.BSTATNAME);
  PutBytes(StatHeap + $100 + $EA, [$4A, $A9, $FF, $FF]);  // what the old offset read there
  PutBytes(StatHeap + $100 + $17A, [75, 0, 150, 0]);
  AssertTrue('GetCont', Cmd.GetCont(0));
  Eq('#ContHP', 50, Cmd.ContHP);
end;

////////////////////////////////////////////////////////////////////////////////
/// The gump list (ScanGumps, port addition) ///////////////////////////////////
////////////////////////////////////////////////////////////////////////////////
// Four top-level gumps, front to back, at the offsets the tables give the build, then a node whose
// marker is not $FEEDBEEF (the walk must stop there):
//   1. a server gump: no art (-1), no linked object, serial $E, type ID $9E26D92D;
//   2. the backpack: art $3C, linked to the item $40000003, at 100,200, 230x204;
//   3. a minimized item-properties gump: art $243A, no linked object;
//   4. the menu bar: no art, no linked object.
const
  GumpHeap = $06000000;
  GumpN1   = GumpHeap + $100;
  GumpN2   = GumpHeap + $400;
  GumpN3   = GumpHeap + $700;
  GumpN4   = GumpHeap + $A00;
  GumpN5   = GumpHeap + $D00;
  GumpItem = GumpHeap + $3000;
  GumpType = $9E26D92D;

procedure TCstDbModernBuildTests.OpenGumpWorld(Modern : Boolean; const Ver : String);
var
  C : TCstDB;

  procedure Gump(Node, Next, VT : Cardinal; NameAt : Cardinal; const Name : String;
    X, Y, W, H : Integer; Item, Art, Min : Cardinal);
  begin
    PutDWord(Node, VT);
    PutDWord(Node + 4, $FEEDBEEF);
    PutDWord(Node + 8, NameAt);
    PutStr(NameAt, Name);
    PutDWord(Node + C.BCONTX, Cardinal(X));
    PutDWord(Node + C.BCONTX + 4, Cardinal(Y));
    PutDWord(Node + C.BCONTSIZEX, Cardinal(W));
    PutDWord(Node + C.BCONTSIZEX + 4, Cardinal(H));
    PutDWord(Node + C.BCONTITEM, Item);
    PutDWord(Node + C.BCONTNEXT, Next);
    // the table values of the build under test, where it has them; the fixed-base offsets otherwise
    // (so a build without them still holds something there that must not be read)
    if C.BGUMPART <> 0 then PutDWord(Node + C.BGUMPART, Art) else PutDWord(Node + $6C, Art);
    if C.BGUMPMIN <> 0 then PutDWord(Node + C.BGUMPMIN, Min) else PutDWord(Node + $7C, Min);
  end;

begin
  if not Ready then Ignore(Why);
  if Modern then WriteHeader(KnownStamp, $8140, $2000)
  else WriteHeader(KnownStamp, $0000, $2000);
  if VirtualAllocEx(PHnd, Pointer(GumpHeap), $4000, MEM_RESERVE or MEM_COMMIT, PAGE_READWRITE) = nil then
    Ignore('Cannot map the fake gump heap (Win32 error ' + IntToStr(GetLastError) + ').');
  Sel := TUOSel.Create;
  Sel.CstDB.Update(Ver, PHnd);
  AssertEquals('layout', Modern, Sel.CstDB.ISMODERN);
  C := Sel.CstDB;
  Vr := TUOVar.Create(Sel);
  Cmd := TFakeClientCmd.Create(Sel, Vr, nil);
  Cmd.FakeHandle := PHnd;

  PutDWord(C.CONTPOS, GumpN1);
  Gump(GumpN1, GumpN2, $0050FD6C, GumpHeap + $2000, 'generic gump', 50, 60, 400, 300, 0, $FFFFFFFF, 0);
  if C.BGUMPSERIAL <> 0 then
  begin
    PutDWord(GumpN1 + C.BGUMPSERIAL, $E);
    PutDWord(GumpN1 + C.BGUMPTYPE, GumpType);
  end
  else
  begin
    PutDWord(GumpN1 + $D8, $E);
    PutDWord(GumpN1 + $DC, GumpType);
  end;
  Gump(GumpN2, GumpN3, $0050E694, GumpHeap + $2040, 'container gump', 100, 200, 230, 204, GumpItem, $3C, 0);
  PutDWord(GumpItem + C.BITEMID, $40000003);
  Gump(GumpN3, GumpN4, $0050218C, GumpHeap + $2080, 'new item Prop gump', 300, 10, 56, 60, 0, $243A, 1);
  Gump(GumpN4, GumpN5, $0050993C, GumpHeap + $20C0, 'menubar', 0, 0, 640, 24, 0, $FFFFFFFF, 0);
  Gump(GumpN5, 0, $0050E694, GumpHeap + $2100, 'container gump', 1, 1, 1, 1, 0, $3C, 0);
  PutDWord(GumpN5 + 4, 0);                             // not a gump: the walk stops before it
end;

procedure TCstDbModernBuildTests.TestModernLayoutHasTheGumpFields;
begin
  if not Ready then Ignore(Why);
  WriteHeader(KnownStamp, $8140);
  PutBytes($57C6F9, [$E8]);
  Cst.Update('7.0.117.1', PHnd);
  Eq('art', $70, Cst.BGUMPART);
  Eq('minimized flag', $80, Cst.BGUMPMIN);
  Eq('server gump serial', $178, Cst.BGUMPSERIAL);
  Eq('server gump type ID', $17C, Cst.BGUMPTYPE);
end;

procedure TCstDbModernBuildTests.TestScanGumpsReadsEveryTopLevelGump;
begin
  OpenGumpWorld(False);
  Eq('B_GUMPART', $6C, Sel.CstDB.BGUMPART);
  AssertTrue('ScanGumps', Cmd.ScanGumps(nil, nil, False, False));
  Eq('four gumps: the walk stopped at the node without the marker', 4, Cmd.GumpCnt);
  Eq('first selected', 1, Cmd.GumpPos);
  AssertTrue(Cmd.GumpValid);
  with Cmd.GumpRes do
  begin
    AssertEquals('front: the server gump', 'generic gump', Name);
    Eq('kind = vtable low word', $FD6C, Kind);
    Eq('x', 50, X);
    Eq('h', 300, H);
    AssertFalse('no art', ArtValid);
    AssertFalse('no linked object', ObjValid);
    AssertTrue('server gump', ServerValid);
    Eq('serial', $E, Serial);
    Eq('type ID', GumpType, TypeID);
    AssertTrue(MinValid);
    AssertFalse(Minimized);
  end;
  Cmd.GumpSelect(2);
  with Cmd.GumpRes do
  begin
    AssertEquals('container gump', Name);
    Eq('x', 100, X);
    Eq('y', 200, Y);
    Eq('w', 230, W);
    Eq('h', 204, H);
    AssertTrue(ObjValid);
    Eq('linked object', $40000003, ObjID);
    AssertTrue(ArtValid);
    Eq('art', $3C, Art);
    AssertFalse('not a server gump', ServerValid);
    AssertFalse(Minimized);
  end;
  Cmd.GumpSelect(3);
  AssertTrue('minimized', Cmd.GumpRes.Minimized);
  Eq('art', $243A, Cmd.GumpRes.Art);
  Cmd.GumpSelect(4);
  AssertEquals('menubar', Cmd.GumpRes.Name);
  AssertFalse('no art', Cmd.GumpRes.ArtValid);
  Cmd.GumpSelect(5);
  AssertFalse('past the end', Cmd.GumpValid);
  Cmd.GumpSelect(0);
  AssertFalse('0 selects nothing', Cmd.GumpValid);
end;

procedure TCstDbModernBuildTests.TestScanGumpsOnAModernClient;
begin
  OpenGumpWorld(True);
  Eq('B_GUMPART', $70, Sel.CstDB.BGUMPART);
  Cmd.ScanGumps(nil, nil, False, False);
  Eq('four gumps', 4, Cmd.GumpCnt);
  Eq('serial at +$178', $E, Cmd.GumpRes.Serial);
  Eq('type ID at +$17C', GumpType, Cmd.GumpRes.TypeID);
  Cmd.GumpSelect(2);
  Eq('art at +$70', $3C, Cmd.GumpRes.Art);
  Eq('linked object through the modern B_ITEMID', $40000003, Cmd.GumpRes.ObjID);
  Cmd.GumpSelect(3);
  AssertTrue('minimized flag at +$80', Cmd.GumpRes.Minimized);
end;

procedure TCstDbModernBuildTests.TestScanGumpsFilters;
var
  T, A   : TGumpIDs;
  BT, BA : Boolean;
begin
  OpenGumpWorld(False);
  ParseGumpFilter('T_JHEIIPI', T, A, BT, BA);
  Cmd.ScanGumps(T, A, BT, BA);
  Eq('type filter: the server gump', 1, Cmd.GumpCnt);
  AssertEquals('generic gump', Cmd.GumpRes.Name);
  ParseGumpFilter('A_YE', T, A, BT, BA);
  Cmd.ScanGumps(T, A, BT, BA);
  Eq('art filter: the backpack', 1, Cmd.GumpCnt);
  AssertEquals('container gump', Cmd.GumpRes.Name);
  ParseGumpFilter('a_ye', T, A, BT, BA);
  SetLength(A, 2);
  A[1] := $243A;
  Cmd.ScanGumps(T, A, BT, BA);
  Eq('two arts', 2, Cmd.GumpCnt);
  ParseGumpFilter('T_JHEIIPI A_YE', T, A, BT, BA);
  AssertFalse('both: a server gump has no art', Cmd.ScanGumps(T, A, BT, BA));
  Eq('no gumps', 0, Cmd.GumpCnt);
  AssertFalse('nothing selected', Cmd.GumpValid);
  ParseGumpFilter('T_', T, A, BT, BA);
  Cmd.ScanGumps(T, A, BT, BA);
  Eq('a type filter without a value matches nothing', 0, Cmd.GumpCnt);
end;

procedure TCstDbModernBuildTests.TestScanGumpsCopiesTheValuesAtScanTime;
begin
  OpenGumpWorld(False);
  Cmd.ScanGumps(nil, nil, False, False);
  PutDWord(GumpN1 + Sel.CstDB.BCONTX, 999);            // the window moves ...
  PutDWord(GumpN1 + Sel.CstDB.BGUMPSERIAL, $77);       // ... and the server reopens it
  PutDWord(Sel.CstDB.CONTPOS, GumpN2);                 // ... then it closes
  Cmd.GumpSelect(1);
  Eq('x as scanned', 50, Cmd.GumpRes.X);
  Eq('serial as scanned', $E, Cmd.GumpRes.Serial);
  Eq('still four', 4, Cmd.GumpCnt);
end;

procedure TCstDbModernBuildTests.TestFindLiveGumpReadsTheGumpAsItIsNow;
var
  G : TGumpInfo;
begin
  OpenGumpWorld(False);
  Cmd.ScanGumps(nil, nil, False, False);
  PutDWord(GumpN1 + Sel.CstDB.BGUMPSERIAL, $10);       // reopened by the server: new serial
  AssertTrue('by type ID', Cmd.FindLiveGump(0, GumpType, G));
  Eq('the serial now', $10, G.Serial);
  Eq('its address', GumpN1, G.Addr);
  AssertTrue('by address', Cmd.FindLiveGump(GumpN1, GumpType, G));
  AssertFalse('wrong type ID', Cmd.FindLiveGump(GumpN1, GumpType + 1, G));
  AssertFalse('not a server gump', Cmd.FindLiveGump(GumpN2, 0, G));
  AssertFalse('no gump of that type', Cmd.FindLiveGump(0, $1234, G));
  PutDWord(Sel.CstDB.CONTPOS, GumpN2);                 // the server gump closes
  AssertFalse('closed: by address', Cmd.FindLiveGump(GumpN1, GumpType, G));
  AssertFalse('closed: by type ID', Cmd.FindLiveGump(0, GumpType, G));
  Eq('nothing found, no address', 0, G.Addr);
end;

// 7.0.40.10 lies between the builds whose serial offset is known: its server gumps have no serial or
// type ID, its art and minimized flag are known (the values per build are in CstDbTests).
procedure TCstDbModernBuildTests.TestGumpFieldsReadNAWhereTheTableHasNone;
begin
  OpenGumpWorld(False, '7.0.40.10');
  Eq('B_GUMPSERIAL', 0, Sel.CstDB.BGUMPSERIAL);
  Cmd.ScanGumps(nil, nil, False, False);
  Eq('four gumps', 4, Cmd.GumpCnt);
  AssertTrue('a server gump ...', Cmd.GumpRes.IsGeneric);
  AssertFalse('... without serial or type ID', Cmd.GumpRes.ServerValid);
  Cmd.GumpSelect(2);
  AssertTrue('art known', Cmd.GumpRes.ArtValid);
end;

////////////////////////////////////////////////////////////////////////////////
/// Reading a server gump's elements (gump generic read, port addition) ////////////////
////////////////////////////////////////////////////////////////////////////////
// The server gump of OpenGumpWorld gets three elements at the offsets the tables give the build: a
// background, an OKAY button (ID 1) and an HTML text without background, the client's default colour for
// it ($7BDE), showing page 1.
const
  GumpE1   = GumpHeap + $2200;
  GumpE2   = GumpHeap + $22C0;
  GumpE3   = GumpHeap + $2380;
  GumpCtl  = GumpHeap + $2500;
  GumpTObj = GumpHeap + $2780;
  GumpWide = GumpHeap + $2800;

procedure TCstDbModernBuildTests.PutGumpElems;
var
  C : TCstDB;

  procedure Elem(At, Kind : Cardinal; X, Y, W, H : Integer; Next : Cardinal);
  begin
    PutDWord(At, $00927DE0);
    PutDWord(At + $3C, Kind);
    PutDWord(At + $14, Cardinal(X));
    PutDWord(At + $18, Cardinal(Y));
    PutDWord(At + $1C, Cardinal(W));
    PutDWord(At + $20, Cardinal(H));
    PutDWord(At + $30, Next);
    PutDWord(At + $78, Cardinal(-123));
  end;

begin
  C := Sel.CstDB;
  AssertTrue('the build has the rows', C.BGUMPITEMS <> 0);
  PutDWord(GumpN1 + C.BGUMPITEMS, GumpE1);
  PutDWord(GumpN1 + C.BGUMPPAGE, 1);
  PutDWord(GumpN1 + C.BGUMPFLAGS, 1);
  PutDWord(GumpN1 + C.BGUMPFLAGS + 4, 1);
  PutDWord(GumpN1 + C.BGUMPFLAGS + 8, 0);
  Elem(GumpE1, 3, 0, 0, 300, 200, GumpE2);
  PutDWord(GumpE1 + $24, 9200);
  Elem(GumpE2, 5, 50, 150, 60, 20, GumpE3);
  PutDWord(GumpE2 + $24, 4005);
  PutDWord(GumpE2 + $28, 4007);
  PutDWord(GumpE2 + $44, 1);
  PutDWord(GumpE2 + $48, 1);
  Elem(GumpE3, 10, 10, 10, 280, 100, 0);
  PutWide(GumpWide, 'Delete <B>this</B>?');
  PutDWord(GumpE3 + $40, GumpWide);
  PutDWord(GumpE3 + C.BGUMPHTML, GumpCtl);
  PutDWord(GumpCtl + C.BGUMPHTMLFLAGS, $80);
  PutDWord(GumpCtl + C.BGUMPHTMLTEXT, GumpTObj);
  PutDWord(GumpTObj + $10, $7BDE);
end;

procedure TCstDbModernBuildTests.CheckGumpRead;
var
  T : String;
begin
  PutGumpElems;
  Cmd.ScanGumps(nil, nil, False, False);
  AssertEquals('ok', Cmd.GumpRead(0));
  with Cmd.GumpData do
  begin
    Eq('three elements', 3, Count);
    AssertTrue(PageValid);
    Eq('page', 1, Page);
    AssertTrue(Movable and Disposable and not Closable);
    Eq('serial', $E, Serial);
    Eq('type ID', GumpType, TypeID);
    Eq('x of the window', 50, X);
    Eq('y of the window', 60, Y);
    AssertTrue(GumpElemFieldText(Elems[0], True, geArgs, T));
    AssertEquals('background', '0 0 9200 300 200', T);
    AssertTrue(GumpElemFieldText(Elems[1], True, geArgs, T));
    AssertEquals('OKAY', '50 150 4005 4007 1 0 1', T);
    AssertTrue(GumpElemFieldText(Elems[2], True, geArgs, T));
    AssertEquals('HTML through the control', '10 10 280 100 0 1 Delete <B>this</B>?', T);
    AssertTrue(GumpElemFieldText(Elems[2], True, gePlain, T));
    AssertEquals('Delete this?', T);
  end;
end;

procedure TCstDbModernBuildTests.TestGumpReadOnAFixedBaseClient;
begin
  OpenGumpWorld(False);
  Eq('B_GUMPITEMS', $E8, Sel.CstDB.BGUMPITEMS);
  CheckGumpRead;
end;

procedure TCstDbModernBuildTests.TestGumpReadOnAModernClient;
begin
  OpenGumpWorld(True);
  Eq('B_GUMPITEMS', $188, Sel.CstDB.BGUMPITEMS);
  Eq('B_GUMPHTML', $A0, Sel.CstDB.BGUMPHTML);
  CheckGumpRead;
end;

procedure TCstDbModernBuildTests.TestGumpReadIsGoneOnceTheGumpChanges;
begin
  OpenGumpWorld(False);
  PutGumpElems;
  Cmd.ScanGumps(nil, nil, False, False);
  PutDWord(GumpN1 + Sel.CstDB.BGUMPSERIAL, $10);       // reopened by the server since the scan
  AssertEquals('gone', Cmd.GumpRead(0));
  Eq('nothing kept', 0, Cmd.GumpData.Count);
  PutDWord(GumpN1 + Sel.CstDB.BGUMPSERIAL, $E);
  AssertEquals('ok', Cmd.GumpRead(0));
  PutDWord(Sel.CstDB.CONTPOS, GumpN2);                 // closed
  AssertEquals('gone', Cmd.GumpRead(0));
  Eq('nothing kept', 0, Cmd.GumpData.Count);
end;

procedure TCstDbModernBuildTests.TestGumpReadOtherAnswers;
begin
  OpenGumpWorld(False);
  PutGumpElems;
  Cmd.ScanGumps(nil, nil, False, False);
  AssertEquals('the backpack', 'notgeneric', Cmd.GumpRead(1));
  AssertEquals('past the list', 'none', Cmd.GumpRead(9));
  PutDWord(GumpE2 + $3C, 40);                          // a kind the client has not got
  AssertEquals('unsupported', Cmd.GumpRead(0));
  Sel.CstDB.Update('7.0.40.10', PHnd);                 // no serial, no element rows
  PutDWord(Sel.CstDB.CONTPOS, GumpN1);                 // that build keeps its list head elsewhere
  Cmd.ScanGumps(nil, nil, False, False);
  AssertTrue('the server gump is found', Cmd.GumpRes.IsGeneric);
  AssertEquals('a build without the rows', 'unsupported', Cmd.GumpRead(0));
end;

////////////////////////////////////////////////////////////////////////////////
/// Answering a server gump (exevent GumpReply, port addition) ////////////////
////////////////////////////////////////////////////////////////////////////////
// The cave sends the $B1 packet the way SendExEvent sends any packet, then, on the way back, deletes
// the gump's window by calling its deleting destructor with 1 -- only while the object still carries
// $FEEDBEEF and the same vtable.
const
  RGump   = $0A123400;
  RVTable = $00EF0000;
  RDtor   = $00E12340;

procedure TCstDbModernBuildTests.TestGumpReplyCaveSendsThenDeletesTheWindow;
var
  C, P : String;
  K, D : Integer;
begin
  OpenCave;
  P := #$B1#$17#0 + StringOfChar(#7, 20);
  C := Ev.CaveGumpReply(RGump, RVTable, RDtor, P);
  K := 0;
  if Sel.CstDB.ESENDLEN > 0 then Inc(K, 10);
  if Sel.CstDB.ESENDECX > 0 then
  begin
    Eq('mov ecx,[E_SENDECX]', $8B, Bt(C, K));
    Inc(K, 6);
  end;
  Eq('push packet', $68, Bt(C, K));
  Eq('push below', $68, Bt(C, K + 5));
  Eq('push sender', $68, Bt(C, K + 10));
  Eq('sender', Sel.CstDB.ESENDPACKET, Dw(C, K + 11));
  Eq('ret into the sender', $C3, Bt(C, K + 15));
  Eq('it comes back right after', CaveBase + $20 + K + 16, Dw(C, K + 6));
  Eq('thiscall: nothing to pop', $90, Bt(C, K + 16));
  D := K + 19;                                               // the delete
  Eq('cmp [gump+4]', $3D81, Bt(C, D) or (Bt(C, D + 1) shl 8));
  Eq('gump+4', RGump + 4, Dw(C, D + 2));
  Eq('the marker', $FEEDBEEF, Dw(C, D + 6));
  Eq('jne', $75, Bt(C, D + 10));
  Eq('jne lands on the last ret', D + 42, D + 12 + Bt(C, D + 11));
  Eq('cmp [gump]', RGump, Dw(C, D + 14));
  Eq('the vtable', RVTable, Dw(C, D + 18));
  Eq('second jne lands there too', D + 42, D + 24 + Bt(C, D + 23));
  Eq('mov ecx, gump', $B9, Bt(C, D + 24));
  Eq('gump', RGump, Dw(C, D + 25));
  Eq('push 1', $016A, Bt(C, D + 29) or (Bt(C, D + 30) shl 8));
  Eq('push Done', CaveBase + $20 + D + 42, Dw(C, D + 32));
  Eq('push the destructor', RDtor, Dw(C, D + 37));
  Eq('ret into it', $C3, Bt(C, D + 41));
  Eq('Done: ret', $C3, Bt(C, D + 42));
  Eq('the packet follows', CaveBase + $20 + D + 43, Dw(C, K + 1));
  AssertEquals('the packet itself', P, Copy(C, D + 44, MaxInt));
end;

procedure TCstDbModernBuildTests.TestGumpReplyCaveWithoutTheDeleteIsSendExEvents;
var
  C, P : String;
  K    : Integer;
begin
  OpenCave;
  P := #$B1#$17#0 + StringOfChar(#7, 20);
  C := Ev.CaveGumpReply(RGump, RVTable, 0, P);
  K := Length(C) - Length(P) - 20;                         // push, push, push, ret, 3 bytes, ret
  Eq('packet right after the last ret', CaveBase + $20 + K + 20, Dw(C, K + 1));
  Eq('last ret', $C3, Bt(C, K + 19));
  AssertEquals(P, Copy(C, K + 21, MaxInt));
end;

procedure TCstDbModernBuildTests.TestGumpReplyCaveOnAFixedBaseClient;
var
  C, P : String;
  K    : Integer;
begin
  if not Ready then Ignore(Why);
  WriteHeader(KnownStamp, $0000, $2000);
  Sel := TUOSel.Create;
  Sel.CstDB.Update('7.0.117.1', PHnd);
  Vr := TUOVar.Create(Sel);
  Ev := TCaveEvent.Create(Sel, Vr, nil);
  Ev.CavePrepare($400600);
  P := #$B1#$17#0 + StringOfChar(#7, 20);
  C := Ev.CaveGumpReply(RGump, RVTable, RDtor, P);
  K := 0;
  if Sel.CstDB.ESENDLEN > 0 then
  begin
    Eq('mov [E_SENDLEN], length', $05C7, Bt(C, 0) or (Bt(C, 1) shl 8));
    Eq('the packet length', Length(P), Dw(C, 6));
    Inc(K, 10);
  end;
  if Sel.CstDB.ESENDECX > 0 then Inc(K, 6);
  Eq('sender', Sel.CstDB.ESENDPACKET, Dw(C, K + 11));
  if Sel.CstDB.FSENDTHISCALL = 1 then Eq('thiscall', $90, Bt(C, K + 16))
  else
  begin
    Eq('cdecl: add esp,4', $83, Bt(C, K + 16));
    Eq('esp', $C4, Bt(C, K + 17));
    Eq('4', 4, Bt(C, K + 18));
  end;
  Eq('the delete follows', $81, Bt(C, K + 19));
  Eq('Done: ret', $C3, Bt(C, K + 61));
  AssertEquals(P, Copy(C, K + 63, MaxInt));
end;

// SendGumpReply looks the gump up as it is now: none of that type open -> nogump, nothing sent.
procedure TCstDbModernBuildTests.TestSendGumpReplyNeedsTheGumpOpenNow;
var
  R : TGumpReply;
begin
  OpenGumpWorld(False);
  Ev := TCaveEvent.Create(Sel, Vr, nil);
  AssertTrue(ParseReplyArgs('0', R));
  AssertEquals('no gump of that type', 'nogump', SendGumpReply(Sel.CstDB, Cmd, Ev, 0, $1234, R));
  AssertEquals('a container is no server gump', 'nogump', SendGumpReply(Sel.CstDB, Cmd, Ev, GumpN2, 0, R));
  PutDWord(Sel.CstDB.CONTPOS, GumpN2);                 // the server gump closed since the snapshot
  AssertEquals('closed', 'nogump', SendGumpReply(Sel.CstDB, Cmd, Ev, GumpN1, GumpType, R));
  AssertEquals('closed, by type', 'nogump', SendGumpReply(Sel.CstDB, Cmd, Ev, 0, GumpType, R));
end;

// A build whose serial / type ID offsets are not known can't answer: error, before looking.
procedure TCstDbModernBuildTests.TestSendGumpReplyRefusesABuildWithoutTheOffsets;
var
  R : TGumpReply;
begin
  OpenGumpWorld(False, '7.0.40.10');
  Ev := TCaveEvent.Create(Sel, Vr, nil);
  AssertTrue(ParseReplyArgs('0', R));
  AssertEquals('error', SendGumpReply(Sel.CstDB, Cmd, Ev, 0, GumpType, R));
end;

////////////////////////////////////////////////////////////////////////////////
/// The click hook on E_SENDPACKET (port addition) ////////////////////////////
////////////////////////////////////////////////////////////////////////////////
const
  HPage = $0B000000;
  HFunc = $00434930;

procedure TCstDbModernBuildTests.TestSendHookCopiesB1PacketsAndJumpsBack;
var
  C, Orig : String;
  K       : Integer;
begin
  OpenCave;
  Orig := #$55#$8B#$EC#$53#$56;                           // the beta's first five bytes
  C := Ev.CaveSendHook(HPage, HFunc, Orig);
  Eq('pushad', $60, Bt(C, 0));
  Eq('pushfd', $9C, Bt(C, 1));
  Eq('mov esi,[esp+$28]: the packet', $2824748B, Dw(C, 2));
  Eq('jz lands on popfd', 57, 10 + Bt(C, 9));
  Eq('cmp byte [esi], $B1', $B1, Bt(C, 12));
  Eq('jne lands on popfd', 57, 15 + Bt(C, 14));
  Eq('jb lands on popfd', 57, 24 + Bt(C, 23));
  Eq('cap', $800, Dw(C, 26));
  Eq('jbe skips the mov ecx', 37, 32 + Bt(C, 31));
  Eq('the length slot', HPage + $24, Dw(C, 39));
  Eq('the buffer', HPage + $28, Dw(C, 44));
  Eq('rep movsb', $A4F3, Bt(C, 49) or (Bt(C, 50) shl 8));
  Eq('the counter', HPage + $20, Dw(C, 53));
  Eq('popfd', $9D, Bt(C, 57));
  Eq('popad', $61, Bt(C, 58));
  AssertEquals('then the instructions replaced', Orig, Copy(C, 60, Length(Orig)));
  K := 59 + Length(Orig);
  Eq('jmp', $E9, Bt(C, K));
  Eq('back to the first byte not replaced', HFunc + 5, Cardinal(HPage + $900 + K + 5 + Dw(C, K + 1)));
  Eq('and that is all', K + 5, Length(C));
end;

procedure TCstDbModernBuildTests.TestSendHookInstallWritesTheJmp;
var
  C : String;
begin
  OpenCave;
  C := Ev.CaveSendHookInstall(HFunc, HPage, 5);
  Eq('mov eax, Func', $B8, Bt(C, 0));
  Eq('Func', HFunc, Dw(C, 1));
  Eq('mov dword [eax+1]', $0140C7, Bt(C, 5) or (Bt(C, 6) shl 8) or (Bt(C, 7) shl 16));
  Eq('the jmp lands on the hook code', HPage + $900, Cardinal(HFunc + 5 + Dw(C, 8)));
  Eq('mov byte [eax], $E9', $E900C6, Bt(C, 12) or (Bt(C, 13) shl 8) or (Bt(C, 14) shl 16));
  Eq('ret', $C3, Bt(C, 15));
  Eq('5 bytes: nothing to nop', 16, Length(C));
  C := Ev.CaveSendHookInstall($462960, HPage, 6);         // client.exe: a 6-byte first instruction
  Eq('mov byte [eax+5], $90', $900540C6, Dw(C, 15));
  Eq('ret', $C3, Bt(C, 19));
end;

// On the beta E_SENDPACKET is found by its own first bytes. With the hook's jmp over them, the patterns
// that joker those five bytes still find it, at the same address.
procedure TCstDbModernBuildTests.TestHookedBetaSendFunctionIsStillFoundByScanning;
const
  SendAt = $401100;
begin
  if not Ready then Ignore(Why);
  WriteHeader($6AD6CEB3, $8140, $2000);
  PutBytes(SendAt, [$E9,$12,$34,$56,$0A,$57,$8B,$F9,$83,$7F,$04,$FF,$74,$73,$8B,$75,
                $08,$8A,$16,$80,$FA,$FE,$73,$1B,$0F,$B6,$C2,$8D,$04,$40,$0F,$B7,
                $04,$85,$B8,$E8,$7E,$00]);
  Cst.Update('7.0.117.31', PHnd);
  AssertEquals('E_SENDPACKET', Cardinal(SendAt), Cst.ESENDPACKET);
end;

initialization
  RegisterTest(TCstDbModernBuildTests);
end.
