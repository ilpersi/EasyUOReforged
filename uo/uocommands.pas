unit uocommands;

{
  Ported from the original Delphi 7 uo\uocommands.pas (read in full, 1012 lines).
  TUOCmd implements the higher-level client actions (Click, Move, Key, FindItem's
  scan/filter engine, journal scanning, tile lookups via tiles.pas, shop/container
  inspection, OpenClient/CloseClient) on top of TUOVar's raw variable access.

  Three required fixes, all the same class of issue already found elsewhere
  (or, for the third, found live via this migration's own testing):
  - IgnoreIDs/IgnoreLists (IgnoreItem/IgnoreItemReset) are manually-kept-sorted
    TStringLists searched via .Find and inserted via .Insert/.InsertObject at the
    found position -- the same Sorted-vs-Find/Insert conflict fixed for
    uovariables.pas's ContList this same phase, and for parser\'s Names/Values/
    Info in Phase 2. Fixed with the same common\EuoSortedList.FindSortedPos.
  - The local TDelayFunc duplicate declaration is removed in favor of the one
    shared common\uotypes.pas declaration (unified in Phase 2 for
    EuoStdCommands.pas; uocommands.pas's copy was the other original duplicate
    the migration plan called out).
  - ScanItems's ItemList.Sort(@ListCompare) originally passed a NESTED
    function's address to TList.Sort. That compiles cleanly under FPC but
    crashes with an access violation the instant Sort actually calls it --
    a nested function's address implicitly carries its enclosing stack
    frame, which TList's plain TListSortCompare calling convention doesn't
    expect. Found live: FindItem (and anything else reaching ScanItems)
    reliably crashed/hung after correctly collecting every item (confirmed
    by instrumenting the collection loop itself, which completed normally
    every time) right at this call. Fixed by hoisting the comparator out to
    a top-level ItemListCompare function -- logic byte-for-byte unchanged,
    only its scope moved, since it never referenced any of ScanItems's own
    locals in the first place.

  TItemRes/PItemRes are unchanged (but for ItemLayer, a later port addition: see the end of this
  comment) -- they already match tests\stubs\uocommands.pas's
  shape exactly (that stub was deliberately written to mirror this file's real
  public surface), so nothing calling into TUOCmd needs to change when this
  replaces the stub.

  Kept verbatim: the raw byte-buffer field-extraction idiom throughout
  ScanItems/GetShopInfo/GetCont (Cardinal/Word/SmallInt((@Buf[N])^) -- proven
  to compile cleanly under FPC's Delphi mode in uovariables.pas this same
  phase, not just assumed here), and every RWV(Read/Write,...) call, which --
  like uovariables.pas's identical RWV helper -- already gates on UOSel.Nr>0
  and safely no-ops with no client selected.

  Port addition (not in the original): the BUFF BAR section (ScanBuffs / GetBuff / ClilocText and
  the client-free helpers ExpandCliloc / ClilocToPlain). It only reads client memory, through the
  same RWV helper, and is unsupported (finds nothing) on a client whose layout is not known.

  Port addition (not in the original): the GUMP LIST section (ScanGumps / GetGump / GumpSelect /
  FindLiveGump). It reads every top-level gump of the list GetCont walks into a snapshot, front to
  back, copying the values at scan time, and writes nothing. The vtable (+0), the $FEEDBEEF marker
  (+4) and the name pointer (+8) are read at the fixed offsets GetCont already uses; every other
  field comes from the tables (B_CONTX, B_CONTSIZEX, B_CONTITEM, B_ITEMID, B_GUMP*), and a field
  whose offset is 0 on this build is reported as absent.

  Port addition (not in the original): the PATH section. TUOCmd owns the pathfinder's planner
  (pathplan.pas, PathPlanner) and its world model (walkmap.pas), which PathMap opens on first use
  from the attached client's folder and reopens when that folder or the dif setting changes.
  It also owns the walker (pathwalk.pas, PathWalker) and its live overlay (walklive.pas, PathLive),
  which PathSource points at the world model and fills with what PathLiveObjects reads from the
  client: ground items and mobiles from the item list FindItem reads, and house pieces from where
  the build keeps the ones it has drawn: the list of the modern builds (C_MULTILIST) or the world
  grid of the fixed-base ones (C_WORLDGRID), both found by signature scan (read only). Nothing else
  in this unit uses them.
  PathFindFrom, PathCanAt, PathPacked and PathSetOption are PATH FIND / CAN / SET for uo.dll
  (uowrap.pas), without the interpreter.

  Port addition (not in the original): the equip layer. ScanItems also keeps an item's layer
  (TItemRes.ItemLayer, #FindLayer) when a mobile wears it, and CharMount finds the item the
  character rides (#MountID, #MountType, the walker's pace). Both read only fields
  the original already used: the client stores the layer next to the status byte #CharStatus
  reads. ScanItems' filtering and every other TItemRes field are unchanged.

  Port addition (MOVEITEM): ItemSnapshot reads every object of the list FindItem reads (ID, type,
  kind, container ID, stack) into the caller's array, on the ObjFirst/ObjNext walk, from the fields
  ScanItems reads. Unlike ScanItems it keeps items in containers that have no gump, skips no
  IgnoreItem entry, and leaves ItemList, FilterList and ItemRes (a script's FINDITEM results) alone.

  Port addition (PROP FILTER): KeepItems narrows the last FilterItems' results (FilterList, ItemCnt) to the
  items whose ID is in a list, in their order, so #FindCnt and #FindIndex then walk only those. Nothing
  else changes: the filter settings, ItemList and ItemRes are the caller's (the interpreter selects the
  first item afterwards, as FINDITEM does).

  Port addition (PROP speed, 2026-12-02): TUOCmd owns PropCache (uoprops.TPropCache: cliloc templates and
  formatted tooltips kept across PROP / SCANPROPS lines), valid while PropCacheKey is the same (the selected
  client and its cliloc table). Fewer reads for the same values: StlFind reads each tree node once (its
  children, key and value together, where it read the key and the child apart) and gives the value too
  (StlFindEx); ReadPropEntry reads the entry's list head and state byte together, and while it walks an
  entry's lines it reads whole heap pages (PropRead), dropped when the walk ends. Every call still reads the
  client's memory as it is then. docs/property-cache-analysis.md section 12.8.

  Port change: GetCont reads #ContHP at B_STATNAME+$26 on the relocated ("modern") builds, where the
  status gump keeps its hits $90 further on than the original's fixed B_CONTNEXT+$92. Both point at
  the status gump's current hits word (the one #Hits reads in the same object): on every fixed-base
  table since 4.0.0c B_CONTNEXT+$92 = B_STATNAME+$26, and the fixed-base builds keep the original
  expression byte for byte (docs/beta-31-variables.md).

  Port addition (gump generic read, 2026-12-09): GumpRead reads the elements of one server gump of the last
  ScanGumps snapshot into GumpData (uogumpelems.pas holds the record layout and the formatting). It only
  reads: FindLiveGump checks before and after the read that the gump is still open, still a server gump of
  the same type, with the same serial, so a window that closed or was replaced meanwhile gives "gone"
  rather than a mix. Nothing else in this unit uses GumpData.

  Port change (GetPix, 2026-12-13): GetPix (SAVEPIX, CMPPIX, uo.dll's GetPix) first asks PixReader
  (uopixels.pas), and reads GetDC + GetPixel as the original did whenever it doesn't answer. It answers
  only for a client window whose GDI surface is not what the window shows: client_beta.exe on an
  NVIDIA GPU keeps a stale picture there, so GetPixel gave the wrong colour everywhere. PixReader finds
  that out by comparing the two, and then reads that window from PrintWindow captures. Where GetPixel
  reads the window (client.exe, the beta on other GPUs), the values and the speed are unchanged.
  docs/pixel-capture-analysis.md.
}

{$mode delphi}{$H+}

interface
uses Windows, SysUtils, Messages, Classes, Registry, access, EuoSortedList,
     uotypes, uovariables, uoselector, uoclidata, tiles, walkrules, walkmap, pathplan, walklive,
     pathwalk, uoprops, uogumpelems, uopixels;

type
  TSkillEntry   = record
    Name        : String;
    Code        : Integer;
  end;

  TItemRes      = record
    ItemID      : Cardinal;
    ItemType    : Cardinal;
    ItemKind    : Integer;
    ContID      : Cardinal;
    ItemX       : Integer;
    ItemY       : Integer;
    ItemZ       : Integer;
    ItemStack   : Cardinal;
    ItemRep     : Cardinal;
    ItemCol     : Cardinal;
    ItemLayer   : Integer;   // port addition (#FindLayer): the equip layer, -1 = not equipped
  end;
  PItemRes      = ^TItemRes;

  // Port addition (MOVEITEM): one object as ItemSnapshot reads it.
  TItemSnap     = record
    ID          : Cardinal;
    Typ         : Cardinal;
    Kind        : Integer;       // the kind byte ScanItems reads: 0 = in a container, 1 = on the ground
    Cont        : Cardinal;      // the container's (or wearer's) ID when Kind = 0, else 0
    Stack       : Cardinal;
  end;
  TItemSnaps    = array of TItemSnap;

  // One buff of the buff bar as ScanBuffs reports it (a port addition, see the BUFF BAR section).
  TBuffInfo     = record
    ID          : Cardinal;      // icon (art gump) id: $7542 Bless, $7548 Curse, $7565 Hiding, ...
    Cliloc      : Cardinal;      // cliloc number of the title
    Name        : String;        // title text, markup stripped
    Desc        : String;        // description text, arguments substituted, markup stripped
    Time        : Integer;       // whole seconds left as the tooltip shows them, -1 = no timer
    TimerID     : Integer;       // the client's timer id behind Time, -1 = none (Time stays -1)
  end;

  // One top-level gump as ScanGumps reports it (a port addition, see the GUMP LIST section). The
  // values are copied at scan time; Addr is only used to find the same gump again (FindLiveGump).
  TGumpInfo     = record
    Addr        : Cardinal;      // the gump object when it was scanned
    VTable      : Cardinal;      // its class (vtable address); Kind is the low word
    Name        : String;        // the client's internal name: 'container gump', 'generic gump', ...
    Kind        : Cardinal;      // as #ContKind
    X, Y        : Integer;       // as #ContPosX/Y
    W, H        : Cardinal;      // as #ContSizeX/Y
    ObjID       : Cardinal;      // linked object (container item, mobile) ...
    ObjValid    : Boolean;       // ... when there is one
    Art         : Cardinal;      // gump graphic ...
    ArtValid    : Boolean;       // ... when it has one (the client stores -1 for none)
    Minimized   : Boolean;
    MinValid    : Boolean;       // B_GUMPMIN known on this build
    IsGeneric   : Boolean;       // a server gump ('generic gump')
    Serial      : Cardinal;      // server gumps only: changes every time the server opens it
    TypeID      : Cardinal;      // server gumps only: the same every time
    ServerValid : Boolean;       // IsGeneric and B_GUMPSERIAL / B_GUMPTYPE known on this build
  end;
  TGumpIDs      = array of Cardinal;

  // Cliloc number -> the client's own text ('' when it has none). A method so that TUOCmd can
  // pass its memory reader; unit tests pass a stub.
  TClilocLookup = function(ID : Cardinal) : String of object;

  // Port addition: a walk over the client's object list (ObjFirst / ObjNext), with the item
  // offsets read once for the whole walk.
  TObjBuf       = array[0..$3FF] of Byte;
  TObjCursor    = record
    Next        : Cardinal;      // the object the next step reads, 0 = the end
    Count       : Integer;       // objects read so far
    IdOfs       : Cardinal;      // BITEMID: the serial; +4 the container, +$C the next object
    PosOfs      : Cardinal;      // BPOS: X, Y and Z; the kind byte is at BPOS-4
    TypeOfs     : Cardinal;      // BITEMTYPE: the graphic
    LayerOfs    : Cardinal;      // BITEMID+BCHARSTATUS+1: the layer an object is worn in
    Buf         : TObjBuf;       // the object read last
  end;

  TUOCmd        = class(TObject)
  private
    UOSel       : TUOSel;
    Cst         : TCstDB;
    UOVar       : TUOVar;
    TileObj     : TTTBasic;
    WalkMap     : TWalkMap;      // port addition (PATH), opened by PathMap
    JournalList : TStringList;
    Delay       : TDelayFunc;
    IgnoreIDs   : TStringList;
    IgnoreLists : TStringList;
    IgnoreCnt   : Cardinal;
    ItemList    : TList;
    FilterList  : TList;
    FilterID    : TList;
    FilterType  : TList;
    FilterCont  : TList;
    FilterGnd   : Cardinal;
    FilterAllC  : Boolean;
    FilterAllG  : Boolean;
    PropPaging  : Boolean;           // port addition (PROP speed): PropRead keeps the pages it reads
    PropPageCnt : Integer;
    PropPageAt  : array[0..15] of Cardinal;
    PropPages   : array of Byte;     // Length(PropPageAt) pages of 4 KB
    function    GetVK(KeyStr : String) : Cardinal;
    procedure   ClearFilter;
    procedure   RefreshFilter;
    function    ReadU32(Addr : Cardinal) : Cardinal;
    function    ReadText(Addr : Cardinal; MaxLen : Integer) : String;
    function    ReadWideText(Addr : Cardinal; MaxChars : Integer) : UnicodeString;
    function    FindGumpByName(const GumpName : String) : Cardinal;
    function    StlFind(Head : Cardinal; Key : Integer; KeyOff : Cardinal) : Cardinal;
    function    StlFindEx(Head : Cardinal; Key : Integer; KeyOff : Cardinal; out Value : Cardinal) : Cardinal;
    procedure   PropRead(Addr : Cardinal; Buf : Pointer; Len : Cardinal);
    function    BuffTimerLeft(TimerID : Integer) : Integer;
    function    BuffSupported : Boolean;
    function    ReadBarHeader(out VecB : Cardinal; out Count : Integer) : Boolean;
    function    ReadBuffBar(Filter : Int64) : Boolean;
    function    BuffBarChanged : Boolean;
    function    GumpNodes(out Nodes : TGumpIDs) : Integer;
    procedure   ReadGump(Node : Cardinal; out G : TGumpInfo);
    function    ObjFirst(out C : TObjCursor) : Cardinal;
    function    ObjNext(var C : TObjCursor; Len : Cardinal; Max : Integer) : Boolean;
    function    MountReadLen : Cardinal;
    function    ObjIsMount(const C : TObjCursor; Me : Cardinal) : Boolean;
  protected
    // Port change: RWV (and the "is a client attached" test) are virtual so that a unit test can
    // point the buff-bar reader at a fake client process; behaviour is otherwise unchanged.
    procedure   RWV(RW : Cardinal; MemPos : Cardinal; Buf : PChar; Length : Cardinal); virtual;
    function    ClientAttached : Boolean; virtual;
  public
    ItemRes     : TItemRes;
    ItemCnt     : Cardinal;
    SkillReal   : Cardinal;
    SkillNorm   : Cardinal;
    SkillCap    : Cardinal;
    SkillLock   : Cardinal;
    JournalRef  : Cardinal;
    JournalCnt  : Cardinal;
    JournalStr  : String;
    JournalCol  : Cardinal;
    TileType    : Cardinal;
    TileZ       : Integer;
    TileName    : String;
    TileFlags   : Cardinal;
    ContKind    : Cardinal;
    ContName    : String;
    ContX       : Integer;
    ContY       : Integer;
    ContSX      : Cardinal;
    ContSY      : Cardinal;
    ContHP      : Cardinal;
    ContID      : Cardinal;
    ContType    : Cardinal;
    ShopPos     : Cardinal;
    ShopCnt     : Cardinal;
    ShopID      : Cardinal;
    ShopType    : Cardinal;
    ShopMax     : Cardinal;
    ShopPrice   : Cardinal;
    ShopName    : String;
    BuffList    : array of TBuffInfo;   // the last ScanBuffs snapshot
    BuffCnt     : Cardinal;
    BuffRes     : TBuffInfo;            // the entry GetBuff selected
    BuffValid   : Boolean;              // BuffRes holds a real entry
    BuffFilter  : Int64;                // the icon id the last ScanBuffs was limited to, -1 = none
    BuffScanned : Boolean;              // ScanBuffs ran at least once
    BuffPos     : Cardinal;             // the selected position, 1-based (what #BuffIndex shows)
    BuffGone    : Boolean;              // the selected buff has left the bar since it was selected
    GumpList    : array of TGumpInfo;   // the last ScanGumps snapshot (port addition)
    GumpCnt     : Cardinal;
    GumpRes     : TGumpInfo;            // the entry GetGump selected
    GumpValid   : Boolean;              // GumpRes holds a real entry
    GumpPos     : Cardinal;             // the selected position, 1-based (what #GumpIndex shows)
    GumpData    : TGumpData;            // what the last GumpRead found (port addition, gump generic read)
    PathPlanner : TPathPlanner;         // port addition (PATH): options, rules and the last path
    PathDifs    : Boolean;              // read the dif files (path set difs)
    PathLive    : TLiveOverlay;         // the world model plus what the client holds (PathSource)
    PathWalker  : TPathWalker;
    PropCache   : TPropCache;           // port addition (PROP speed): uoprops' templates and tooltips
    PixReader   : TPixReader;           // port change (GetPix): reads a window GetPixel can't
    constructor Create(UOSelector : TUOSel; UOVariables : TUOVar; DFunc : TDelayFunc);
    procedure   Free;
    procedure   Key(KeyStr : String; Ctrl,Alt,Shift : Boolean);
    procedure   Click(X,Y : Cardinal; Cnt : Cardinal = 1; Left : Boolean = True; Down : Boolean = True;
                Up : Boolean = True; Fast : Boolean = False; MC : Boolean = False);
    function    Move(X,Y,Acc,Timeout : Cardinal) : Boolean;
    procedure   Msg(Str : String);
    procedure   GetSkill(SkillStr : String);
    function    GetPix(X,Y : Cardinal) : Cardinal;
    procedure   ScanItems(VisibleOnly : Boolean = True);
    function    CharMount(out ID, Typ : Cardinal) : Boolean;
    function    ItemSnapshot(var Items : TItemSnaps) : Boolean;
    function    MountID : Cardinal;
    function    MountType : Cardinal;
    procedure   FilterItems(Filter : Cardinal; Value : Cardinal = $FFFFFFFF);
    procedure   GetItem(Index : Cardinal);
    function    HideItem(ID : Cardinal) : Boolean;
    function    IgnoreItem(IDType : Cardinal; List : String = '') : Boolean;
    function    IgnoreItemReset(List : String = '') : Boolean;
    function    ScanJournal(OldRef : Cardinal) : Boolean;
    procedure   GetJournal(Index : Cardinal);
    function    JournalLine(Index : Cardinal) : String;
    function    JournalEntry(Index : Cardinal; out Txt : String; out Col : Cardinal) : Boolean;
    function    TileInit(NoOverrides : Boolean = False) : Boolean;
    function    TileCnt(X,Y : Cardinal; Facet : Integer = -1) : Cardinal;
    function    TileGet(X,Y,Layer : Cardinal; Facet : Integer = -1) : Boolean;
    function    PathMap(Facet : Integer) : TWalkMap;
    function    PathSource(Facet : Integer) : TLiveOverlay;
    procedure   PathRefreshLive(Facet : Integer);
    procedure   PathLiveObjects(X, Y, Range : Integer; var Objs : TLiveObjs; Mounted : PBoolean = nil);
    function    PathFindFrom(Facet, SX, SY, SZ, GX, GY, GZ : Integer; HasZ : Boolean;
                out State : String) : Boolean;
    function    PathCanAt(Facet, X, Y : Integer; var Z : Integer; out State : String) : Boolean;
    function    PathPacked : String;
    function    PathSetOption(const Opt, Val : String) : String;
    // Shared by PATH (EuoInterpreter) and uo.dll (the functions above), which check their own
    // arguments and whether a client is attached, each its own way:
    function    PathPlan(Facet, SX, SY, SZ, GX, GY, GZ : Integer; HasZ : Boolean; Stop : PBoolean;
                out State : String) : Boolean;
    function    PathStand(Facet, X, Y : Integer; var Z : Integer; out State : String) : Boolean;
    function    PathSetNumber(const OptU : String; V : Int64) : Boolean;
    function    PathClear(const WhatU : String) : Boolean;
    function    GetCont(Index : Cardinal) : Boolean;
    function    GetShopInfo : Boolean;
    function    SetShopItem(ID,Quantity : Cardinal) : Boolean;
    function    ScanBuffs(Filter : Int64 = -1) : Boolean;
    procedure   GetBuff(Index : Cardinal);
    procedure   BuffSelect(Pos : Cardinal);
    procedure   BuffRefresh;
    function    ClilocText(ID : Cardinal) : String;
    // Port additions (ITEM PROPERTIES, scanprops; docs/property-cache-analysis.md). FilterIDs: the IDs
    // the last FilterItems kept (a finditem's results, ignored items already left out), in order;
    // ItemRes and the filter are untouched. ReadPropEntry: what the client's tooltip cache holds for
    // an item. ClilocRaw: a cliloc's text as the client keeps it (0 none, 1 no text, 2 Text).
    function    FilterIDs : TPropIDs;
    procedure   KeepItems(const IDs : TPropIDs);
    function    PropSupported : Boolean;
    function    ReadPropEntry(ID : Cardinal; out Lines : TPropLines) : TPropEntryState;
    function    ClilocRaw(ID : Integer; out Text : RawByteString) : Integer;
    // Port addition (PROP speed): what PropCache stays valid for; False when the cache can't be read.
    function    PropCacheKey(out Key : TPropCacheKey) : Boolean;
    function    BuffTimeNow : Integer;
    function    BuffAvailable : Boolean;
    function    BuffBarOpen : Boolean;
    // Port additions (GUMP LIST). ScanGumps keeps the gumps whose type ID is one of Types (when
    // ByType) and whose art is one of Arts (when ByArt); FindLiveGump looks a server gump up in
    // the client's list as it is now (see the section).
    function    ScanGumps(const Types, Arts : TGumpIDs; ByType, ByArt : Boolean) : Boolean;
    procedure   GetGump(Index : Cardinal);
    procedure   GumpSelect(Pos : Cardinal);
    function    FindLiveGump(Addr, TypeID : Cardinal; out G : TGumpInfo) : Boolean;
    // Port addition (gump generic read): the elements of entry Index (0-based) of the snapshot into GumpData.
    // -> 'ok', 'noclient', 'none' (no such entry), 'notgeneric', 'unsupported' (the rows are 0 on this
    // build, or its elements do not fit them) or 'gone' (closed or replaced since the scan, or while
    // reading). GumpData is empty unless 'ok'.
    function    GumpRead(Index : Cardinal) : String;
    function    GumpMemRead(Addr : Cardinal; Buf : Pointer; Len : Cardinal) : Boolean;
    function    OpenClient(SwitchTo : Boolean) : Boolean;
    procedure   CloseClient;
  end;

  function SkillFind(A,Z : Integer; Name : String; var Table : array of TSkillEntry) : Integer;
  // Port additions for ScanBuffs, client-free so they can be unit tested:
  // Template with its ~N_NAME~ / ~#id~ placeholders filled from the tab-separated Args.
  function ExpandCliloc(const Template, Args : String; Lookup : TClilocLookup;
             Depth : Integer = 0) : String;
  // Cliloc markup -> plain text: <br> becomes a space, any other <tag> is dropped, runs of
  // white space collapse to one space, the ends are trimmed.
  function ClilocToPlain(const S : String) : String;
  // Port additions for ScanGumps, client-free so they can be unit tested (and shared by the
  // interpreter and uo.dll): an EUO literal ("YE", "JHEIIPI") to its number, exactly as
  // EuoConversion.Sys26ToCard reads it (the parser package is above this one); and ScanGumps'
  // filter words, FindItem-style: T_ followed by type IDs, A_ by art IDs, several joined by _
  // (T_JHEIIPI_ABCDEF). Words is the parameters separated by spaces. Any other word is ignored;
  // a value that is not an EUO literal is skipped, and a T_ / A_ word with none still filters
  // (nothing matches).
  function GumpLiteral(const S : String; out V : Cardinal) : Boolean;
  procedure ParseGumpFilter(const Words : String; out Types, Arts : TGumpIDs; out ByType, ByArt : Boolean);

var
  SkillList : array[0..57] of TSkillEntry = (
    (Name: 'ALCH'; Code: 000), (Name: 'ANAT'; Code: 001),
    (Name: 'ANIL'; Code: 002), (Name: 'ANIM'; Code: 035),
    (Name: 'ARCH'; Code: 031), (Name: 'ARMS'; Code: 004),
    (Name: 'BEGG'; Code: 006), (Name: 'BLAC'; Code: 007),
    (Name: 'BOWC'; Code: 008), (Name: 'BUSH'; Code: 052),
    (Name: 'CAMP'; Code: 010), (Name: 'CARP'; Code: 011),
    (Name: 'CART'; Code: 012), (Name: 'CHIV'; Code: 051),
    (Name: 'COOK'; Code: 013), (Name: 'DETE'; Code: 014),
    (Name: 'DISC'; Code: 015), (Name: 'EVAL'; Code: 016),
    (Name: 'FENC'; Code: 042), (Name: 'FISH'; Code: 018),
    (Name: 'FOCU'; Code: 050), (Name: 'FORE'; Code: 019),
    (Name: 'HEAL'; Code: 017), (Name: 'HERD'; Code: 020),
    (Name: 'HIDI'; Code: 021), (Name: 'IMBU'; Code: 056),
    (Name: 'INSC'; Code: 023), (Name: 'ITEM'; Code: 003),
    (Name: 'LOCK'; Code: 024), (Name: 'LUMB'; Code: 044),
    (Name: 'MACE'; Code: 041), (Name: 'MAGE'; Code: 025),
    (Name: 'MEDI'; Code: 046), (Name: 'MINI'; Code: 045),
    (Name: 'MUSI'; Code: 029), (Name: 'MYST'; Code: 055),
    (Name: 'NECR'; Code: 049), (Name: 'NINJ'; Code: 053),
    (Name: 'PARR'; Code: 005), (Name: 'PEAC'; Code: 009),
    (Name: 'POIS'; Code: 030), (Name: 'PROV'; Code: 022),
    (Name: 'REMO'; Code: 048), (Name: 'RESI'; Code: 026),
    (Name: 'SNOO'; Code: 028), (Name: 'SPEL'; Code: 054),
    (Name: 'SPIR'; Code: 032), (Name: 'STEA'; Code: 033),
    (Name: 'STLT'; Code: 047), (Name: 'SWOR'; Code: 040),
    (Name: 'TACT'; Code: 027), (Name: 'TAIL'; Code: 034),
    (Name: 'TAST'; Code: 036), (Name: 'THRO'; Code: 057),
    (Name: 'TINK'; Code: 037), (Name: 'TRAC'; Code: 038),
    (Name: 'VETE'; Code: 039), (Name: 'WRES'; Code: 043));

// Port addition (PROP FILTER): drops from List (of PItemRes) every item whose ID is not in IDs; the others
// keep their order. TUOCmd.KeepItems runs it on FilterList; on its own for the tests.
procedure KeepItemsIn(List : TList; const IDs : TPropIDs);

implementation

////////////////////////////////////////////////////////////////////////////////
constructor TUOCmd.Create(UOSelector : TUOSel; UOVariables : TUOVar; DFunc : TDelayFunc);
begin
  inherited Create;
  UOSel:=UOSelector;
  Cst:=UOSel.CstDB;
  UOVar:=UOVariables;
  TileObj:=nil;
  WalkMap:=nil;
  PathPlanner:=TPathPlanner.Create;
  PathDifs:=False;
  PathLive:=TLiveOverlay.Create;
  PathWalker:=TPathWalker.Create(PathPlanner,PathLive);
  PropCache:=TPropCache.Create;
  PixReader:=TPixReader.Create;
  PropPaging:=False;
  PropPageCnt:=0;
  SetLength(PropPages,Length(PropPageAt)*$1000);
  Delay:=DFunc;
  JournalList:=TStringList.Create;
  IgnoreIDs:=TStringList.Create;
  IgnoreLists:=TStringList.Create;
  ItemList:=TList.Create;
  FilterList:=TList.Create;
  FilterID:=TList.Create;
  FilterType:=TList.Create;
  FilterCont:=TList.Create;
  ////////////////////
  ZeroMemory(@ItemRes,SizeOf(ItemRes));
  ItemCnt:=0;
  FilterGnd:=$FFFFFFFF;
  FilterAllC:=False;
  FilterAllG:=False;
  IgnoreCnt:=0;
  SkillReal:=0;
  SkillNorm:=0;
  SkillCap:=0;
  SkillLock:=0;
  JournalRef:=0;
  JournalCnt:=0;
  JournalStr:='';
  JournalCol:=0;
  TileType:=0;
  TileZ:=0;
  TileName:='';
  TileFlags:=0;
  ContKind:=0;
  ContName:='';
  ContX:=0;
  ContY:=0;
  ContSX:=0;
  ContSY:=0;
  ContHP:=0;
  ContID:=0;
  ContType:=0;
  ShopPos:=0;
  ShopCnt:=0;
  ShopID:=0;
  ShopType:=0;
  ShopMax:=0;
  ShopPrice:=0;
  ShopName:='';
  SetLength(BuffList,0);
  BuffCnt:=0;
  BuffValid:=False;
  BuffFilter:=-1;
  BuffScanned:=False;
  BuffPos:=0;
  BuffGone:=False;
  BuffRes.ID:=0;
  BuffRes.Cliloc:=0;
  BuffRes.Name:='';
  BuffRes.Desc:='';
  BuffRes.Time:=-1;
  BuffRes.TimerID:=-1;
  SetLength(GumpList,0);
  GumpCnt:=0;
  GumpPos:=0;
  GetGump(High(Cardinal));
  ClearGumpData(GumpData);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TUOCmd.Free;
var
  Cnt : Integer;
begin
  JournalList.Free;
  IgnoreIDs.Free;
  IgnoreLists.Free;
  for Cnt:=0 to ItemList.Count-1 do
    Dispose(ItemList[Cnt]);
  ItemList.Free;
  FilterList.Free;
  FilterID.Free;
  FilterType.Free;
  FilterCont.Free;
  PathWalker.Free;
  PathLive.Free;
  WalkMap.Free;
  PathPlanner.Free;
  PropCache.Free;
  PixReader.Free;
  inherited Free;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TUOCmd.RWV(RW : Cardinal; MemPos : Cardinal; Buf : PChar; Length : Cardinal);
begin
  if RW=Read then
  begin
    ZeroMemory(Buf,Length);
    if UOSel.Nr>0 then
      ReadMem(UOSel.HProc,MemPos,Buf,Length);
    Exit;
  end;
  if UOSel.Nr>0 then
    WriteMem(UOSel.HProc,MemPos,Buf,Length);
end;

////////////////////////////////////////////////////////////////////////////////
function TUOCmd.ClientAttached : Boolean;
begin
  Result:=UOSel.Nr>0;
end;

////////////////////////////////////////////////////////////////////////////////
function TUOCmd.OpenClient(SwitchTo : Boolean) : Boolean;
type
  TScanStr = record
    Str      : String;
    Offs     : Integer;
    Joker    : Char;
  end;
const
  SplashRemover      : TScanStr =
    (Str: #139#1#36#1#139#1#36#1#137#134#192#0; Offs: 9; Joker: #1);
  MultiClientWarning : TScanStr =
    (Str: #133#192#139#29#1#1#1#1#116#1#106#4#104; Offs: 0; Joker: #1);
var
  Reg   : TRegistry;
  Path  : String;
  sInfo : TStartupInfo;
  pInfo : TProcessInformation;
  PHnd  : Cardinal;
  PID   : Cardinal;
  c     : Cardinal;
  i,j   : Integer;
begin
  Result:=False;

  Reg:=TRegistry.Create;
  Reg.OpenKey('\Software\EasyUO',True);
  Path:=UOSel.ExePath;
  try
    if Path='' then Path:=Reg.ReadString('ExePath')
    else Reg.WriteString('ExePath',Path);
  except
    Path:='';
  end;
  Reg.Free;
  if not FileExists(Path) then Exit;

  ZeroMemory(@sInfo,sizeof(sInfo));
  ZeroMemory(@pInfo,sizeof(pInfo));
  sInfo.cb:=sizeof(sInfo);
  sInfo.dwFlags:=STARTF_USESHOWWINDOW;
  sInfo.wShowWindow:=SW_SHOW;

  if not CreateProcess(
    {executable } PChar(Path),
    {cmdline    } nil,
    {secuattrib } nil,
    {threadattr } nil,
    {inherhandle} False,
    {creatflags } CREATE_SUSPENDED,
    {environment} nil,
    {currentdir } PChar(ExtractFilePath(Path)),
    {startupinfo} sInfo,
    {processinfo} pInfo) then Exit;

  PHnd:=pInfo.hProcess;

  with SplashRemover do c:=SearchMem(PHnd,Str,Joker)+Offs;
  if c>$FF then WriteMem(PHnd,c,#158,1);
  with MultiClientWarning do c:=SearchMem(PHnd,Str,Joker)+Offs;
  if c>$FF then WriteMem(PHnd,c,#49,1);

  PID:=pInfo.dwProcessId;
  ResumeThread(pInfo.hThread);

  if SwitchTo then
  for i:=1 to 40 do
  begin
    if not Delay(250) then Exit;
    for j:=1 to UOSel.Cnt do
    if UOSel.GetPID(j)=PID then
    begin
      UOSel.SelectClient(j);
      Result:=True;
      Exit;
    end;
  end;
  Result:=not SwitchTo;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TUOCmd.CloseClient;
begin
  SendMessage(UOSel.HWnd,WM_CLOSE,0,0);
end;

////////////////////////////////////////////////////////////////////////////////
function TUOCmd.SetShopItem(ID,Quantity : Cardinal) : Boolean;
var
  Buf  : Cardinal;
  Buf2 : Cardinal;
  sBuf : String;
begin
  Result:=False;

  SetLength(sBuf,9);
  Buf:=Cst.CONTPOS-Cst.BCONTNEXT;
  repeat
    RWV(Read,Buf+Cst.BCONTNEXT,@Buf,4);
    if Buf=0 then Exit;
    RWV(Read,Buf+$08,@Buf2,4);
    RWV(Read,Buf2,@sBuf[1],9);
  until PChar(sBuf)='bill gump';

  RWV(Read,Buf+Cst.BBILLFIRST,@Buf,4);
  if Buf=0 then Exit;

  repeat
    RWV(Read,Buf+$04,@Buf2,4);
    if Buf2=ID then Break;
    RWV(Read,Buf+$0C,@Buf,4);
    if Buf=0 then Exit;
  until False;
  RWV(Write,Buf+$0A,@Quantity,2);

  Result:=True;
end;

////////////////////////////////////////////////////////////////////////////////
function TUOCmd.GetShopInfo : Boolean;
var
  sBuf     : String;
  Buf      : Cardinal;
  Buf2     : Cardinal;
begin
  Result:=False;

  ShopPos:=0;
  ShopCnt:=0;
  ShopID:=0;
  ShopType:=0;
  ShopMax:=0;
  ShopPrice:=0;
  ShopName:='';

  SetLength(sBuf,9);
  Buf:=Cst.CONTPOS-Cst.BCONTNEXT;
  repeat
    RWV(Read,Buf+Cst.BCONTNEXT,@Buf,4);
    if Buf=0 then Exit;
    RWV(Read,Buf+$08,@Buf2,4);
    RWV(Read,Buf2,@sBuf[1],9);
  until PChar(sBuf)='shop gump';

  RWV(Read,Buf+Cst.BSHOPCURRENT,@Buf,4);
  if Buf=0 then Exit;

  ShopPos:=0;
  Buf2:=Buf;
  repeat
    RWV(Read,Buf2+Cst.BSHOPNEXT+$4,@Buf2,4); //FindFirst
    Inc(ShopPos);
  until Buf2=0;

  ShopCnt:=ShopPos-1;
  Buf2:=Buf;
  repeat
    RWV(Read,Buf2+Cst.BSHOPNEXT,@Buf2,4);
    Inc(ShopCnt);
  until Buf2=0;

  // Port addition: was 256 bytes. The relocated builds put the id at +$118 and the price at +$148,
  // beyond that; the old builds' fields all sit well inside the larger buffer too.
  SetLength(sBuf,512);
  RWV(Read,Buf,@sBuf[1],512);

  ShopType:=Word((@sBuf[Cst.BITEMTYPE+1])^);
  ShopID:=Cardinal((@sBuf[Cst.BITEMID+1])^);
  ShopMax:=Word((@sBuf[Cst.BITEMSTACK+1])^);
  ShopPrice:=Cardinal((@sBuf[Cst.BITEMID+Cst.BSHOPPRICE+1])^);
  Buf2:=Cardinal((@sBuf[Cst.BITEMID+Cst.BSHOPPRICE-4+1])^);
  RWV(Read,Buf2,@sBuf[1],64);
  ShopName:=PChar(sBuf);

  Result:=True;
end;

////////////////////////////////////////////////////////////////////////////////
/// BUFF BAR (port addition) ///////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////
// ScanBuffs reads the client's own buff bar. The "BuffIcons Gump" in the gump list keeps a
// std::vector of Cst.BBUFFSIZE-byte icon entries (begin/end pointers at Cst.BBUFFVEC). Entry
// layout, identical in every build examined (the 7.0.117.1 beta, 7.0.117.1 and a 2013 client):
//   +$00 icon id        +$04 duration in s (<0: no countdown)     +$08 timer id (-1: none)
//   +$0C title cliloc   +$10 title args (UTF-16, tab separated)
//   +$DC description cliloc   +$E0 description args (UTF-16, tab separated)
// The time left sits in a std::map<int,...> keyed by the timer id (a double at node+$28); the
// texts come from the client's own cliloc table, a std::map<int,char*>. Everything is only READ.
// A client without a verified layout (Cst.BBUFFVEC / C_CLILOC / C_BUFFTIMERS unresolved) is
// unsupported: ScanBuffs then finds nothing and the buff variables read N/A.
const
  BUFF_GUMP_NAME   = 'BuffIcons Gump';
  BUFF_MAXCOUNT    = 64;
  BUFF_E_DURATION  = $04;
  BUFF_E_TIMER     = $08;
  BUFF_E_TITLE     = $0C;
  BUFF_E_TITLEARGS = $10;
  BUFF_E_DESC      = $DC;
  BUFF_E_DESCARGS  = $E0;
  BUFF_E_ARGSEND   = $1A8;      // the description arguments end here
  BUFF_TIMER_KEY   = $10;       // buff-timer map node: int key
  BUFF_TIMER_LEFT  = $28;       //                      double: seconds left

////////////////////////////////////////////////////////////////////////////////
// NUL-terminated UTF-16 text inside a raw entry copy, as UTF-8.
function WideFromRaw(const Raw : String; Off, MaxChars : Integer) : String;
var
  W : UnicodeString;
  I : Integer;
  C : Word;
begin
  W:='';
  for I:=0 to MaxChars-1 do
  begin
    if Off+I*2+2>Length(Raw) then Break;
    C:=Word((@Raw[Off+I*2+1])^);
    if C=0 then Break;
    W:=W+WideChar(C);
  end;
  Result:=UTF8Encode(W);
end;

////////////////////////////////////////////////////////////////////////////////
function ExpandCliloc(const Template, Args : String; Lookup : TClilocLookup;
  Depth : Integer = 0) : String;
var
  ArgList : array of String;
  Start   : Integer;
  I,E,K   : Integer;
  N       : Integer;
  Tok     : String;
  Ref     : String;
  Piece   : String;
  IsRef   : Boolean;

  procedure AddArg(const S : String);
  begin
    SetLength(ArgList,Length(ArgList)+1);
    ArgList[High(ArgList)]:=S;
  end;

  function IsClilocRef(const S : String) : Boolean;
  var
    J : Integer;
  begin
    Result:=(Length(S)>1) and (S[1]='#');
    for J:=2 to Length(S) do
      if not (S[J] in ['0'..'9']) then Result:=False;
  end;

begin
  Result:='';
  SetLength(ArgList,0);
  Start:=1;
  for I:=1 to Length(Args) do
    if Args[I]=#9 then
    begin
      AddArg(Copy(Args,Start,I-Start));
      Start:=I+1;
    end;
  if Args<>'' then AddArg(Copy(Args,Start,MaxInt));

  I:=1;
  while I<=Length(Template) do
  begin
    if Template[I]<>'~' then
    begin
      Result:=Result+Template[I];
      Inc(I);
      Continue;
    end;
    E:=I+1;
    while (E<=Length(Template)) and (Template[E]<>'~') do Inc(E);
    if E>Length(Template) then
    begin
      Result:=Result+Copy(Template,I,MaxInt);   // unterminated: leave it as text
      Break;
    end;
    Tok:=Copy(Template,I+1,E-I-1);
    I:=E+1;

    // ~#1075000~ : another cliloc;  ~2_DEX~ : the 2nd argument (1-based), itself maybe '#number'
    Piece:='';
    Ref:='';
    if IsClilocRef(Tok) then Ref:=Tok
    else
    begin
      N:=0;
      K:=1;
      while (K<=Length(Tok)) and (K<=6) and (Tok[K] in ['0'..'9']) do
      begin
        N:=N*10+Ord(Tok[K])-Ord('0');
        Inc(K);
      end;
      if (K>1) and (N>=1) and (N<=Length(ArgList)) then
      begin
        Piece:=ArgList[N-1];
        if IsClilocRef(Piece) then
        begin
          Ref:=Piece;
          Piece:='';
        end;
      end;
    end;
    IsRef:=Ref<>'';
    if IsRef and (Depth<4) and Assigned(Lookup) then
      Piece:=ExpandCliloc(Lookup(Cardinal(StrToInt64Def(Copy(Ref,2,MaxInt),0))),'',Lookup,Depth+1);
    Result:=Result+Piece;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
function ClilocToPlain(const S : String) : String;
var
  I,E : Integer;
  Tag : String;
  Tmp : String;
begin
  Tmp:='';
  I:=1;
  while I<=Length(S) do
  begin
    if S[I]<>'<' then
    begin
      Tmp:=Tmp+S[I];
      Inc(I);
      Continue;
    end;
    E:=I+1;
    while (E<=Length(S)) and (S[E]<>'>') do Inc(E);
    if E>Length(S) then
    begin
      Tmp:=Tmp+Copy(S,I,MaxInt);                // a lone '<' is just text
      Break;
    end;
    Tag:=LowerCase(Trim(Copy(S,I+1,E-I-1)));
    if (Copy(Tag,1,2)='br') and ((Length(Tag)=2) or (Tag[3] in [' ','/'])) then
      Tmp:=Tmp+' ';
    I:=E+1;
  end;

  Result:='';
  for I:=1 to Length(Tmp) do
    if Tmp[I] in [#9,#10,#13,' '] then
    begin
      if (Result<>'') and (Result[Length(Result)]<>' ') then Result:=Result+' ';
    end
    else Result:=Result+Tmp[I];
  Result:=Trim(Result);
end;

////////////////////////////////////////////////////////////////////////////////
function TUOCmd.ReadU32(Addr : Cardinal) : Cardinal;
begin
  Result:=0;
  if Addr<>0 then RWV(Read,Addr,@Result,4);
end;

////////////////////////////////////////////////////////////////////////////////
// NUL-terminated 8-bit text, read page by page so that it never trips over an unreadable page.
function TUOCmd.ReadText(Addr : Cardinal; MaxLen : Integer) : String;
var
  Buf   : array[0..255] of Char;
  Chunk : Integer;
  I,L   : Integer;
begin
  Result:='';
  if Addr=0 then Exit;
  while Length(Result)<MaxLen do
  begin
    Chunk:=$1000-Integer(Addr and $FFF);
    if Chunk>SizeOf(Buf) then Chunk:=SizeOf(Buf);
    RWV(Read,Addr,@Buf[0],Chunk);
    I:=0;
    while (I<Chunk) and (Buf[I]<>#0) do Inc(I);
    if I>0 then
    begin
      L:=Length(Result);
      SetLength(Result,L+I);
      System.Move(Buf[0],Result[L+1],I);   // (TUOCmd.Move is a click-and-walk command)
    end;
    if I<Chunk then Break;
    Inc(Addr,Chunk);
  end;
  if Length(Result)>MaxLen then SetLength(Result,MaxLen);
end;

////////////////////////////////////////////////////////////////////////////////
// The gump list is walked the way GetShopInfo does (name pointer at +8, next at BCONTNEXT).
function TUOCmd.FindGumpByName(const GumpName : String) : Cardinal;
var
  Node  : Cardinal;
  Guard : Integer;
begin
  Result:=0;
  if Cst.CONTPOS=0 then Exit;
  Node:=ReadU32(Cst.CONTPOS);
  Guard:=0;
  while (Node<>0) and (Guard<1024) do
  begin
    if ReadText(ReadU32(Node+$08),Length(GumpName)+1)=GumpName then
    begin
      Result:=Node;
      Exit;
    end;
    Node:=ReadU32(Node+Cst.BCONTNEXT);
    Inc(Guard);
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Exact lookup in an MSVC std::map<int,...> red-black tree: Head is the sentinel node (its
// +4 is the root; every leaf points back at it), nodes keep left at +0, right at +8 and the int
// key at KeyOff. Returns the node, or 0.
// Port change (PROP speed): StlFindEx reads each node once, from +0 to the value after the key (inside
// the node: every map read here keeps its value there), and checks the last key from that read; the
// key and the child were two reads, and the last key a third. The same node is found.
function TUOCmd.StlFind(Head : Cardinal; Key : Integer; KeyOff : Cardinal) : Cardinal;
var
  Value : Cardinal;
begin
  Result:=StlFindEx(Head,Key,KeyOff,Value);
end;

// StlFind that also gives the node's value (the 4 bytes after the key); Value is 0 when nothing is found.
function TUOCmd.StlFindEx(Head : Cardinal; Key : Integer; KeyOff : Cardinal; out Value : Cardinal) : Cardinal;
var
  Node    : Cardinal;
  Best    : Cardinal;
  BestKey : Integer;
  BestVal : Cardinal;
  Guard   : Integer;
  Buf     : array[0..63] of Byte;
begin
  Result:=0;
  Value:=0;
  if Head=0 then Exit;
  if KeyOff+8>SizeOf(Buf) then
  begin
    Node:=ReadU32(Head+4);                       // the reads as they were
    Best:=Head;
    Guard:=0;
    while (Node<>0) and (Node<>Head) and (Guard<256) do
    begin
      if Integer(ReadU32(Node+KeyOff))<Key then Node:=ReadU32(Node+8)
      else
      begin
        Best:=Node;
        Node:=ReadU32(Node);
      end;
      Inc(Guard);
    end;
    if (Best<>Head) and (Integer(ReadU32(Best+KeyOff))=Key) then
    begin
      Result:=Best;
      Value:=ReadU32(Best+KeyOff+4);
    end;
    Exit;
  end;
  Node:=ReadU32(Head+4);
  Best:=Head;
  BestKey:=0;
  BestVal:=0;
  Guard:=0;
  while (Node<>0) and (Node<>Head) and (Guard<256) do
  begin
    RWV(Read,Node,@Buf[0],KeyOff+8);
    if PInteger(@Buf[KeyOff])^<Key then Node:=PCardinal(@Buf[8])^
    else
    begin
      Best:=Node;
      BestKey:=PInteger(@Buf[KeyOff])^;
      BestVal:=PCardinal(@Buf[KeyOff+4])^;
      Node:=PCardinal(@Buf[0])^;
    end;
    Inc(Guard);
  end;
  if (Best<>Head) and (BestKey=Key) then
  begin
    Result:=Best;
    Value:=BestVal;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
function TUOCmd.BuffSupported : Boolean;
begin
  Result:=ClientAttached and (Cst.CONTPOS<>0) and (Cst.BBUFFVEC<>0) and (Cst.BBUFFSIZE>=BUFF_E_ARGSEND) and
          (Cst.CLILOC<>0) and (Cst.BUFFTIMERS<>0) and (Cst.BCLILOCKEY<>0);
end;

////////////////////////////////////////////////////////////////////////////////
function TUOCmd.ClilocText(ID : Cardinal) : String;
var
  Mgr  : Cardinal;
  Node : Cardinal;
begin
  Result:='';
  if (Cst.CLILOC=0) or (Cst.BCLILOCKEY=0) then Exit;
  Mgr:=ReadU32(Cst.CLILOC);
  if Mgr=0 then Exit;
  Node:=StlFind(ReadU32(Mgr+Cst.BSTLHEAD),Integer(ID),Cst.BCLILOCKEY);
  if Node=0 then Exit;
  Result:=ReadText(ReadU32(Node+Cst.BCLILOCKEY+4),4096);
end;

////////////////////////////////////////////////////////////////////////////////
// ITEM PROPERTIES (port addition, scanprops). The client's tooltip cache is a std::map<serial,entry*>
// laid out like the cliloc map: its head at C_PROPCACHE+B_STLHEAD, a node's key at +B_CLILOCKEY and
// the entry pointer after it. An entry keeps a std::list of lines at +B_PROPLIST (the list's head
// node; a node keeps next at +0 and the line at +8) and a state byte at +B_PROPSTATE (4 = the server
// announced a tooltip the client hasn't fetched); a line is {cliloc, wchar_t* args}. The client changes
// the map while it is read, so every walk is bounded, and a list that doesn't lead back to its head
// counts as no entry (the item then goes the event property way).
const
  PROP_MAX_LINES = 64;           // a tooltip line list longer than this is a read that went wrong
  PROP_ARGS_MAX  = 4096;         // characters of one line's arguments

function TUOCmd.ReadWideText(Addr : Cardinal; MaxChars : Integer) : UnicodeString;
var
  Buf   : array[0..127] of WideChar;
  Chunk : Integer;
  I,L   : Integer;
begin
  Result:='';
  if Addr=0 then Exit;
  while Length(Result)<MaxChars do
  begin
    Chunk:=Integer(($1000-(Addr and $FFF)) div 2);
    if Chunk>Length(Buf) then Chunk:=Length(Buf);
    if Chunk<1 then Chunk:=1;                  // a character across a page end
    PropRead(Addr,@Buf[0],Chunk*2);            // port change (PROP speed): RWV unless ReadPropEntry walks
    I:=0;
    while (I<Chunk) and (Buf[I]<>#0) do Inc(I);
    if I>0 then
    begin
      L:=Length(Result);
      SetLength(Result,L+I);
      System.Move(Buf[0],Result[L+1],I*2);
    end;
    if I<Chunk then Break;
    Inc(Addr,Chunk*2);
  end;
  if Length(Result)>MaxChars then SetLength(Result,MaxChars);
end;

function TUOCmd.FilterIDs : TPropIDs;
var
  I : Integer;
begin
  SetLength(Result,FilterList.Count);
  for I:=0 to FilterList.Count-1 do
    Result[I]:=TItemRes(FilterList[I]^).ItemID;
end;

procedure KeepItemsIn(List : TList; const IDs : TPropIDs);
var
  I, J : Integer;
  Keep : Boolean;
begin
  for I:=List.Count-1 downto 0 do
  begin
    Keep:=False;
    for J:=0 to High(IDs) do
      if IDs[J]=TItemRes(List[I]^).ItemID then
      begin
        Keep:=True;
        Break;
      end;
    if not Keep then List.Delete(I);
  end;
end;

procedure TUOCmd.KeepItems(const IDs : TPropIDs);
begin
  KeepItemsIn(FilterList,IDs);
  ItemCnt:=FilterList.Count;
end;

function TUOCmd.PropSupported : Boolean;
begin
  Result:=ClientAttached and (Cst.PROPCACHE<>0) and (Cst.CLILOC<>0) and (Cst.BCLILOCKEY<>0) and
          (Cst.BPROPSTATE<>0);
end;

// Port change (PROP speed): the node's value comes with the tree walk (StlFindEx); the state byte and the list
// head are one read of the entry's start; the walk's reads go through PropRead's pages. The same bytes are
// read, in fewer ReadProcessMemory calls.
function TUOCmd.ReadPropEntry(ID : Cardinal; out Lines : TPropLines) : TPropEntryState;
var
  Node  : Cardinal;
  Ent   : Cardinal;
  Head  : Cardinal;
  Nd    : Cardinal;
  St    : Byte;
  Link  : array[0..2] of Cardinal;     // next, previous, line
  Line  : array[0..1] of Cardinal;     // cliloc, arguments
  Hdr   : array[0..31] of Byte;        // the entry from +0: list head at B_PROPLIST, state at B_PROPSTATE
  OffSt : Cardinal;
  OffLs : Cardinal;
  HLen  : Cardinal;
  N     : Integer;
begin
  Result:=pesNone;
  SetLength(Lines,0);
  if not PropSupported then Exit;
  Node:=StlFindEx(ReadU32(Cst.PROPCACHE+Cst.BSTLHEAD),Integer(ID),Cst.BCLILOCKEY,Ent);
  if Node=0 then Exit;
  if Ent=0 then Exit;                          // the fixed-base clients' lookups leave empty nodes
  OffSt:=Cst.BPROPSTATE;
  OffLs:=Cst.BPROPLIST;
  St:=0;
  Head:=0;
  N:=0;
  PropPaging:=True;
  PropPageCnt:=0;
  try
    HLen:=OffSt+1;
    if HLen<OffLs+4 then HLen:=OffLs+4;
    if HLen<=SizeOf(Hdr) then
    begin
      PropRead(Ent,@Hdr[0],HLen);
      St:=Hdr[OffSt];
      Head:=PCardinal(@Hdr[OffLs])^;
    end
    else begin
      PropRead(Ent+OffSt,@St,1);
      PropRead(Ent+OffLs,@Head,4);
    end;
    if Head<>0 then
    begin
      Nd:=0;
      PropRead(Head,@Nd,4);
      while Nd<>Head do
      begin
        if (Nd=0) or (N>=PROP_MAX_LINES) then
        begin
          SetLength(Lines,0);
          Exit;
        end;
        PropRead(Nd,@Link[0],SizeOf(Link));
        if Link[2]=0 then
        begin
          SetLength(Lines,0);
          Exit;
        end;
        PropRead(Link[2],@Line[0],SizeOf(Line));
        SetLength(Lines,N+1);
        Lines[N].Cl:=Integer(Line[0]);
        Lines[N].Args:=ReadWideText(Line[1],PROP_ARGS_MAX);
        Inc(N);
        Nd:=Link[0];
      end;
    end;
  finally
    PropPaging:=False;
    PropPageCnt:=0;
  end;
  if St=4 then Result:=pesAnnounced          // the lines (if any) are the previous tooltip's
  else if N>0 then Result:=pesFetched;
end;

// Port addition (PROP speed): a read of ReadPropEntry's walk. A tooltip's list nodes, lines and argument texts
// sit on a few heap pages (at most 10 for 15 lines on the live beta, docs section 12.8), so while PropPaging
// is on the first read on a page fetches the whole page (one ReadProcessMemory of 4 KB costs about twice a
// small one) and the walk's later reads on it are served from that copy. The copies go when the walk ends:
// nothing is kept from one ReadPropEntry to the next. Otherwise, across a page end, or with every page slot
// used, it is RWV as before (a page that can't be read gives zeros, as RWV does).
procedure TUOCmd.PropRead(Addr : Cardinal; Buf : Pointer; Len : Cardinal);
var
  Pg  : Cardinal;
  Off : Cardinal;
  I   : Integer;
begin
  Off:=Addr and $FFF;
  if (not PropPaging) or (Len=0) or (Off+Len>$1000) then
  begin
    RWV(Read,Addr,PChar(Buf),Len);
    Exit;
  end;
  Pg:=Addr-Off;
  for I:=0 to PropPageCnt-1 do
    if PropPageAt[I]=Pg then
    begin
      System.Move(PropPages[I*$1000+Integer(Off)],Buf^,Len);
      Exit;
    end;
  if PropPageCnt>=Length(PropPageAt) then
  begin
    RWV(Read,Addr,PChar(Buf),Len);
    Exit;
  end;
  I:=PropPageCnt;
  Inc(PropPageCnt);
  PropPageAt[I]:=Pg;
  RWV(Read,Pg,PChar(@PropPages[I*$1000]),$1000);
  System.Move(PropPages[I*$1000+Integer(Off)],Buf^,Len);
end;

function TUOCmd.ClilocRaw(ID : Integer; out Text : RawByteString) : Integer;
var
  Mgr  : Cardinal;
  Node : Cardinal;
  P    : Cardinal;
begin
  Result:=0;
  Text:='';
  if (Cst.CLILOC=0) or (Cst.BCLILOCKEY=0) then Exit;
  Mgr:=ReadU32(Cst.CLILOC);
  if Mgr=0 then Exit;
  Node:=StlFindEx(ReadU32(Mgr+Cst.BSTLHEAD),ID,Cst.BCLILOCKEY,P);   // port change (PROP speed): P with it
  if Node=0 then Exit;
  if P=0 then
  begin
    Result:=1;
    Exit;
  end;
  Text:=ReadText(P,$10000);
  Result:=2;
end;

// Port addition (PROP speed): the selected client (its number, window, process handle and ID, the cache and
// cliloc addresses of its build, its coin step) and its cliloc table (the manager, and the map's head node
// and size read together: the size follows the head on both layouts, docs section 2). A client switch,
// restart or detach, or a cliloc table read again, gives another key.
function TUOCmd.PropCacheKey(out Key : TPropCacheKey) : Boolean;
var
  Mgr : Cardinal;
  Map : array[0..1] of Cardinal;       // head node, size
  PID : Cardinal;
begin
  FillChar(Key,SizeOf(Key),0);
  Result:=False;
  if not PropSupported then Exit;
  Mgr:=ReadU32(Cst.CLILOC);
  if Mgr=0 then Exit;
  Map[0]:=0;
  Map[1]:=0;
  RWV(Read,Mgr+Cst.BSTLHEAD,@Map[0],SizeOf(Map));
  if Map[0]=0 then Exit;
  PID:=0;
  if UOSel.HWnd<>0 then GetWindowThreadProcessId(UOSel.HWnd,@PID);
  Key[0]:=UOSel.Nr;
  Key[1]:=UOSel.HWnd;
  Key[2]:=UOSel.HProc;
  Key[3]:=PID;
  Key[4]:=Cst.CLILOC;
  Key[5]:=Cst.PROPCACHE;
  Key[6]:=Mgr;
  Key[7]:=Map[0];
  Key[8]:=Map[1];
  Key[9]:=Cst.FPROPFAST;
  Result:=True;
end;

////////////////////////////////////////////////////////////////////////////////
// Whole seconds left, truncated the way the tooltip does; 0 for an unknown timer id (also as
// the client does).
function TUOCmd.BuffTimerLeft(TimerID : Integer) : Integer;
var
  Node : Cardinal;
  Left : Double;
begin
  Result:=0;
  Node:=StlFind(ReadU32(Cst.BUFFTIMERS+Cst.BSTLHEAD),TimerID,BUFF_TIMER_KEY);
  if Node=0 then Exit;
  Left:=0;
  RWV(Read,Node+BUFF_TIMER_LEFT,@Left,8);
  if (Left>0) and (Left<1.0E9) then Result:=Trunc(Left);
end;

////////////////////////////////////////////////////////////////////////////////
// Where the icon entries are and how many: False when the bar cannot be read (unsupported client,
// no client, buff window closed, a vector that is not whole entries).
function TUOCmd.ReadBarHeader(out VecB : Cardinal; out Count : Integer) : Boolean;
var
  Gump : Cardinal;
  VecE : Cardinal;
  Size : Cardinal;
begin
  Result:=False;
  VecB:=0;
  Count:=0;
  if not BuffSupported then Exit;
  Gump:=FindGumpByName(BUFF_GUMP_NAME);
  if Gump=0 then Exit;
  VecB:=ReadU32(Gump+Cst.BBUFFVEC);
  VecE:=ReadU32(Gump+Cst.BBUFFVEC+4);
  Size:=Cst.BBUFFSIZE;
  if (VecB=0) or (VecE<VecB) or ((VecE-VecB) mod Size<>0) then Exit;
  Count:=(VecE-VecB) div Size;
  if Count>BUFF_MAXCOUNT then Exit;
  Result:=True;
end;

////////////////////////////////////////////////////////////////////////////////
// Fills BuffList from the bar (selection untouched). Filter >= 0 keeps only icons with that id.
function TUOCmd.ReadBuffBar(Filter : Int64) : Boolean;
var
  VecB    : Cardinal;
  Size    : Cardinal;
  Count   : Integer;
  I       : Integer;
  Raw     : String;
  Info    : TBuffInfo;
  Dur     : Integer;
  TimerID : Integer;
begin
  SetLength(BuffList,0);
  BuffCnt:=0;
  Result:=ReadBarHeader(VecB,Count);
  if not Result then Exit;
  Size:=Cst.BBUFFSIZE;

  SetLength(Raw,Size);
  for I:=0 to Count-1 do
  begin
    RWV(Read,VecB+Cardinal(I)*Size,@Raw[1],Size);
    Info.ID:=Cardinal((@Raw[1])^);
    if (Filter>=0) and (Int64(Info.ID)<>Filter) then Continue;

    Dur:=Integer((@Raw[BUFF_E_DURATION+1])^);
    TimerID:=Integer((@Raw[BUFF_E_TIMER+1])^);
    if (Dur>=0) and (TimerID<>-1) then
    begin
      Info.TimerID:=TimerID;
      Info.Time:=BuffTimerLeft(TimerID);
    end
    else
    begin
      Info.TimerID:=-1;
      Info.Time:=-1;
    end;

    Info.Cliloc:=Cardinal((@Raw[BUFF_E_TITLE+1])^);
    Info.Name:=ClilocToPlain(ExpandCliloc(ClilocText(Info.Cliloc),
      WideFromRaw(Raw,BUFF_E_TITLEARGS,(BUFF_E_DESC-BUFF_E_TITLEARGS) div 2),ClilocText));
    Info.Desc:=ClilocToPlain(ExpandCliloc(ClilocText(Cardinal((@Raw[BUFF_E_DESC+1])^)),
      WideFromRaw(Raw,BUFF_E_DESCARGS,(BUFF_E_ARGSEND-BUFF_E_DESCARGS) div 2),ClilocText));

    SetLength(BuffList,Length(BuffList)+1);
    BuffList[High(BuffList)]:=Info;
  end;
  BuffCnt:=Length(BuffList);
end;

////////////////////////////////////////////////////////////////////////////////
// Does the bar now hold different buffs (or timers) than the snapshot? Reads only each entry's
// id and timer id, so it is cheap enough to ask on every variable read.
function TUOCmd.BuffBarChanged : Boolean;
var
  VecB  : Cardinal;
  Count : Integer;
  I,K   : Integer;
  Head  : array[0..11] of Byte;
  ID    : Cardinal;
  Tm    : Integer;
begin
  Result:=False;
  if not ReadBarHeader(VecB,Count) then Count:=0;
  K:=0;
  for I:=0 to Count-1 do
  begin
    RWV(Read,VecB+Cardinal(I)*Cst.BBUFFSIZE,@Head[0],SizeOf(Head));
    ID:=Cardinal((@Head[0])^);
    if (BuffFilter>=0) and (Int64(ID)<>BuffFilter) then Continue;
    Tm:=-1;
    if Integer((@Head[BUFF_E_DURATION])^)>=0 then Tm:=Integer((@Head[BUFF_E_TIMER])^);
    if (K>=Length(BuffList)) or (BuffList[K].ID<>ID) or (BuffList[K].TimerID<>Tm) then
    begin
      Result:=True;
      Exit;
    end;
    Inc(K);
  end;
  Result:=K<>Length(BuffList);
end;

////////////////////////////////////////////////////////////////////////////////
// Can this client's buff bar be read at all (client attached, layout and both scanned addresses known)?
function TUOCmd.BuffAvailable : Boolean;
begin
  Result:=BuffSupported;
end;

////////////////////////////////////////////////////////////////////////////////
// Is the buff bar window open? The window is the "BuffIcons Gump" in the client's gump list and the
// client removes it when the window is closed, so "the gump is there" is the answer. Needs no ScanBuffs.
function TUOCmd.BuffBarOpen : Boolean;
begin
  Result:=BuffSupported and (FindGumpByName(BUFF_GUMP_NAME)<>0);
end;

////////////////////////////////////////////////////////////////////////////////
// ScanBuffs: a fresh snapshot, the first buff selected.
function TUOCmd.ScanBuffs(Filter : Int64 = -1) : Boolean;
begin
  BuffFilter:=Filter;
  BuffScanned:=True;
  Result:=ReadBuffBar(Filter);
  BuffGone:=False;
  BuffPos:=1;
  GetBuff(0);
end;

////////////////////////////////////////////////////////////////////////////////
// Selects position Pos (1-based) of the snapshot -- what writing #BuffIndex does.
procedure TUOCmd.BuffSelect(Pos : Cardinal);
begin
  BuffPos:=Pos;
  BuffGone:=False;
  GetBuff(Pos-1);
end;

////////////////////////////////////////////////////////////////////////////////
// Keeps the snapshot in step with the client, for variables that are polled (the variable tree):
// when the bar's buffs changed it is read again and the selected buff is found again by its icon id.
// A selected buff that has left the bar (its timer ran out) makes BuffGone True: its variables read
// N/A until a new ScanBuffs or a new #BuffIndex.
procedure TUOCmd.BuffRefresh;
var
  WasValid : Boolean;
  Sel      : Cardinal;
  I        : Integer;
begin
  if not BuffScanned then Exit;
  if not ClientAttached then Exit;
  if BuffBarChanged then
  begin
    WasValid:=BuffValid and not BuffGone;
    Sel:=BuffRes.ID;
    ReadBuffBar(BuffFilter);
    if BuffGone then GetBuff(High(Cardinal))
    else if WasValid then
    begin
      BuffGone:=True;
      GetBuff(High(Cardinal));
      for I:=0 to High(BuffList) do
        if BuffList[I].ID=Sel then
        begin
          BuffGone:=False;
          BuffPos:=I+1;
          GetBuff(I);
          Break;
        end;
    end
    else GetBuff(BuffPos-1);
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Selects entry Index (0-based) of the last snapshot into BuffRes.
procedure TUOCmd.GetBuff(Index : Cardinal);
begin
  BuffValid:=Index<BuffCnt;
  if BuffValid then BuffRes:=BuffList[Index]
  else
  begin
    BuffRes.ID:=0;
    BuffRes.Cliloc:=0;
    BuffRes.Name:='';
    BuffRes.Desc:='';
    BuffRes.Time:=-1;
    BuffRes.TimerID:=-1;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Seconds left of the selected buff read from the client NOW (a variable tree polling #BuffTime
// sees it count down); the snapshot's value for a buff without a timer or when nothing is selected.
function TUOCmd.BuffTimeNow : Integer;
begin
  Result:=BuffRes.Time;
  if BuffValid and (BuffRes.TimerID<>-1) and BuffSupported then
  begin
    Result:=BuffTimerLeft(BuffRes.TimerID);
    BuffRes.Time:=Result;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Base 26, A=0, lowest digit first, then (n-7) xor 69: EuoConversion.Sys26ToCard step for step
// (trim, upper case, every character a letter, at most $FFFFFFFF). EuoGumpsTests checks the two agree.
function GumpLiteral(const S : String; out V : Cardinal) : Boolean;
var
  T   : String;
  Num : Int64;
  I   : Integer;
  Ch  : Byte;
begin
  Result:=False;
  V:=0;
  T:=UpperCase(Trim(S));
  if T='' then Exit;
  Num:=0;
  for I:=Length(T) downto 1 do
  begin
    Ch:=Byte(T[I])-65;
    if not (Ch in [0..25]) then Exit;
    Num:=Num*26+Ch;
  end;
  Num:=(Num-7) xor 69;
  if Num>$FFFFFFFF then Exit;
  V:=Cardinal(Num);
  Result:=True;
end;

////////////////////////////////////////////////////////////////////////////////
procedure ParseGumpFilter(const Words : String; out Types, Arts : TGumpIDs; out ByType, ByArt : Boolean);
var
  Rest, W, Val : String;
  P            : Integer;
  C            : Cardinal;
  IsType       : Boolean;
begin
  Types:=nil;
  Arts:=nil;
  ByType:=False;
  ByArt:=False;
  Rest:=Trim(Words)+' ';
  while Rest<>'' do
  begin
    P:=Pos(' ',Rest);
    W:=UpperCase(Copy(Rest,1,P-1));
    Delete(Rest,1,P);
    if not ((Length(W)>=2) and (W[2]='_') and (W[1] in ['T','A'])) then Continue;
    IsType:=W[1]='T';
    if IsType then ByType:=True else ByArt:=True;
    Delete(W,1,2);
    W:=W+'_';
    while W<>'' do
    begin
      P:=Pos('_',W);
      Val:=Copy(W,1,P-1);
      Delete(W,1,P);
      if not GumpLiteral(Val,C) then Continue;
      if IsType then
      begin
        SetLength(Types,Length(Types)+1);
        Types[High(Types)]:=C;
      end
      else
      begin
        SetLength(Arts,Length(Arts)+1);
        Arts[High(Arts)]:=C;
      end;
    end;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
/// GUMP LIST (port addition) /////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////
// Every top-level gump of the list C_CONTPOS heads, linked by B_CONTNEXT, front to back: the client
// puts a window it brings to the front, or opens, at the head (docs\gump-analysis.md section 2).
// Children (buttons, texts) hang under their window and are not in it. Every gump object carries
// $FEEDBEEF at +4 on every build checked (4.0.0c to the beta), so a walk that meets anything else
// has left the list -- a table value that does not fit the build -- and stops there.

const
  GUMP_MARKER   = $FEEDBEEF;
  GUMP_MAXNODES = 1024;
  GENERIC_GUMP  = 'generic gump';

// The live top-level gump objects, front to back.
function TUOCmd.GumpNodes(out Nodes : TGumpIDs) : Integer;
var
  Node : Cardinal;
begin
  Result:=0;
  SetLength(Nodes,0);
  if not ClientAttached then Exit;
  if Cst.CONTPOS=0 then Exit;
  Node:=ReadU32(Cst.CONTPOS);
  while (Node<>0) and (Result<GUMP_MAXNODES) do
  begin
    if ReadU32(Node+4)<>GUMP_MARKER then Break;
    if Result>=Length(Nodes) then SetLength(Nodes,Result*2+16);
    Nodes[Result]:=Node;
    Inc(Result);
    Node:=ReadU32(Node+Cst.BCONTNEXT);
  end;
  SetLength(Nodes,Result);
end;

////////////////////////////////////////////////////////////////////////////////
// Copies one gump's fields. A field whose table offset is 0 on this build is left invalid.
procedure TUOCmd.ReadGump(Node : Cardinal; out G : TGumpInfo);
var
  Item : Cardinal;
  V    : Cardinal;
begin
  G.Addr:=Node;
  G.VTable:=ReadU32(Node);
  G.Kind:=G.VTable and $FFFF;
  G.Name:=ReadText(ReadU32(Node+$08),64);
  G.X:=Integer(ReadU32(Node+Cst.BCONTX));
  G.Y:=Integer(ReadU32(Node+Cst.BCONTX+4));
  G.W:=ReadU32(Node+Cst.BCONTSIZEX);
  G.H:=ReadU32(Node+Cst.BCONTSIZEX+4);
  Item:=ReadU32(Node+Cst.BCONTITEM);
  G.ObjValid:=Item<>0;
  if G.ObjValid then G.ObjID:=ReadU32(Item+Cst.BITEMID) else G.ObjID:=0;
  G.ArtValid:=False;
  G.Art:=0;
  if Cst.BGUMPART<>0 then
  begin
    V:=ReadU32(Node+Cst.BGUMPART);
    G.ArtValid:=V<>$FFFFFFFF;
    if G.ArtValid then G.Art:=V;
  end;
  G.MinValid:=Cst.BGUMPMIN<>0;
  G.Minimized:=G.MinValid and (ReadU32(Node+Cst.BGUMPMIN)<>0);
  G.IsGeneric:=G.Name=GENERIC_GUMP;
  G.ServerValid:=G.IsGeneric and (Cst.BGUMPSERIAL<>0) and (Cst.BGUMPTYPE<>0);
  G.Serial:=0;
  G.TypeID:=0;
  if G.ServerValid then
  begin
    G.Serial:=ReadU32(Node+Cst.BGUMPSERIAL);
    G.TypeID:=ReadU32(Node+Cst.BGUMPTYPE);
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// ScanGumps: a fresh snapshot, the first gump selected. A type filter keeps only server gumps.
function TUOCmd.ScanGumps(const Types, Arts : TGumpIDs; ByType, ByArt : Boolean) : Boolean;

  function Listed(V : Cardinal; const L : TGumpIDs) : Boolean;
  var
    I : Integer;
  begin
    Result:=True;
    for I:=0 to High(L) do
      if L[I]=V then Exit;
    Result:=False;
  end;

var
  Nodes : TGumpIDs;
  G     : TGumpInfo;
  I     : Integer;
begin
  GumpCnt:=0;
  SetLength(GumpList,0);
  for I:=0 to GumpNodes(Nodes)-1 do
  begin
    ReadGump(Nodes[I],G);
    if ByType and not (G.ServerValid and Listed(G.TypeID,Types)) then Continue;
    if ByArt and not (G.ArtValid and Listed(G.Art,Arts)) then Continue;
    SetLength(GumpList,GumpCnt+1);
    GumpList[GumpCnt]:=G;
    Inc(GumpCnt);
  end;
  GumpPos:=1;
  GetGump(0);
  Result:=GumpCnt>0;
end;

////////////////////////////////////////////////////////////////////////////////
// Selects entry Index (0-based) of the last snapshot into GumpRes.
procedure TUOCmd.GetGump(Index : Cardinal);
begin
  GumpValid:=Index<GumpCnt;
  if GumpValid then GumpRes:=GumpList[Index]
  else
  begin
    GumpRes.Addr:=0;
    GumpRes.VTable:=0;
    GumpRes.Name:='';
    GumpRes.Kind:=0;
    GumpRes.X:=0;
    GumpRes.Y:=0;
    GumpRes.W:=0;
    GumpRes.H:=0;
    GumpRes.ObjID:=0;
    GumpRes.ObjValid:=False;
    GumpRes.Art:=0;
    GumpRes.ArtValid:=False;
    GumpRes.Minimized:=False;
    GumpRes.MinValid:=False;
    GumpRes.IsGeneric:=False;
    GumpRes.Serial:=0;
    GumpRes.TypeID:=0;
    GumpRes.ServerValid:=False;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Selects position Pos (1-based) of the snapshot -- what writing #GumpIndex does.
procedure TUOCmd.GumpSelect(Pos : Cardinal);
begin
  GumpPos:=Pos;
  GetGump(Pos-1);
end;

////////////////////////////////////////////////////////////////////////////////
// A server gump that is open NOW, with its fields read now: the one at Addr (still in the list,
// still a server gump, still of type TypeID) when Addr<>0, else the frontmost one of type TypeID.
// For answering it (exevent GumpReply): the serial has to be the current one, and a gump that
// closed since the snapshot must not be touched.
function TUOCmd.FindLiveGump(Addr, TypeID : Cardinal; out G : TGumpInfo) : Boolean;
var
  Nodes : TGumpIDs;
  I     : Integer;
begin
  Result:=False;
  G.Addr:=0;
  for I:=0 to GumpNodes(Nodes)-1 do
  begin
    if (Addr<>0) and (Nodes[I]<>Addr) then Continue;
    ReadGump(Nodes[I],G);
    if G.ServerValid and (G.TypeID=TypeID) then
    begin
      Result:=True;
      Exit;
    end;
    if Addr<>0 then Break;
  end;
  G.Addr:=0;
end;

////////////////////////////////////////////////////////////////////////////////
// TGumpMemRead for ReadGumpElems: RWV, which leaves the buffer as it was when it cannot read.
function TUOCmd.GumpMemRead(Addr : Cardinal; Buf : Pointer; Len : Cardinal) : Boolean;
begin
  Result:=(Addr<>0) and (Len>0);
  if not Result then Exit;
  FillChar(Buf^,Len,0);
  RWV(Read,Addr,PChar(Buf),Len);
end;

////////////////////////////////////////////////////////////////////////////////
// gump generic read: entry Index of the snapshot, checked against the client's list before and after.
function TUOCmd.GumpRead(Index : Cardinal) : String;
var
  G, Live : TGumpInfo;
  L      : TGumpLayout;
begin
  ClearGumpData(GumpData);
  if not ClientAttached then
  begin
    Result:='noclient';
    Exit;
  end;
  if Index>=GumpCnt then
  begin
    Result:='none';
    Exit;
  end;
  G:=GumpList[Index];
  if not G.IsGeneric then
  begin
    Result:='notgeneric';
    Exit;
  end;
  if (not G.ServerValid) or (Cst.BGUMPITEMS=0) then
  begin
    Result:='unsupported';
    Exit;
  end;
  if not (FindLiveGump(G.Addr,G.TypeID,Live) and (Live.Serial=G.Serial)) then
  begin
    Result:='gone';
    Exit;
  end;
  L.Items:=Cst.BGUMPITEMS;
  L.Page:=Cst.BGUMPPAGE;
  L.Flags:=Cst.BGUMPFLAGS;
  L.Html:=Cst.BGUMPHTML;
  L.HtmlFlags:=Cst.BGUMPHTMLFLAGS;
  L.HtmlText:=Cst.BGUMPHTMLTEXT;
  case ReadGumpElems(GumpMemRead,G.Addr,L,GumpData) of
    grsBadLayout  : Result:='unsupported';
    grsUnreadable : Result:='gone';
  else
    Result:='ok';
  end;
  if (Result='ok') and not (FindLiveGump(G.Addr,G.TypeID,Live) and (Live.Serial=G.Serial)) then
    Result:='gone';
  if Result<>'ok' then
  begin
    ClearGumpData(GumpData);
    Exit;
  end;
  GumpData.Serial:=G.Serial;
  GumpData.TypeID:=G.TypeID;
  GumpData.X:=Live.X;
  GumpData.Y:=Live.Y;
end;

////////////////////////////////////////////////////////////////////////////////
function TUOCmd.GetCont(Index : Cardinal) : Boolean;
var
  Buf  : Cardinal;
  Buf2 : Cardinal;
begin
  ContKind:=0;
  ContName:='';
  ContX:=0;
  ContY:=0;
  ContSX:=0;
  ContSY:=0;
  ContID:=0;
  ContType:=0;
  ContHP:=0;

  Result:=False;
  if not UOVar.GetContAddr(Buf,Index) then Exit;
  Result:=True;

  RWV(Read,Buf,@ContKind,2);
  RWV(Read,Buf+Cst.BCONTX,@ContX,4);
  RWV(Read,Buf+Cst.BCONTX+4,@ContY,4);
  RWV(Read,Buf+Cst.BCONTSIZEX,@ContSX,4);
  RWV(Read,Buf+Cst.BCONTSIZEX+4,@ContSY,4);

  RWV(Read,Buf+$08,@Buf2,4);
  SetLength(ContName,64);
  RWV(Read,Buf2,@ContName[1],64);
  ContName:=PChar(@ContName[1]);

  if ContName='status gump' then
  begin
    // Port change: the modern builds' status gump keeps the hits at B_STATNAME+$26 (+$17A on the
    // beta stamped $6AD6CEB3), the word #Hits reads; the original's offset is kept for the others.
    if Cst.ISMODERN then RWV(Read,Buf+Cst.BSTATNAME+$26,@ContHP,4)
    else
    RWV(Read,Buf+Cst.BCONTNEXT+$92,@ContHP,4);
    if ContHP shr 16 > 0 then
      ContHP:=Word(ContHP)*100 div (ContHP shr 16);
  end;

  RWV(Read,Buf+Cst.BCONTITEM,@Buf2,4);
  if Buf2=0 then Exit;
  RWV(Read,Buf2+Cst.BITEMID,@ContID,4);
  RWV(Read,Buf2+Cst.BITEMTYPE,@ContType,2);
end;

////////////////////////////////////////////////////////////////////////////////
function TUOCmd.TileInit(NoOverrides : Boolean = False) : Boolean;
var
  Path : String;
begin
  Result:=False;
  Path:=ExtractFilePath(UOSel.ExePath);
  if not DirectoryExists(Path) then Exit;
  if TileObj<>nil then TileObj.Free;
  TileObj:=TTTBasic.init(Path,not NoOverrides,Cst);
  Result:=True;
end;

////////////////////////////////////////////////////////////////////////////////
function TUOCmd.TileCnt(X,Y : Cardinal; Facet : Integer = -1) : Cardinal;
var
  Cnt : Byte;
begin
  Result:=0;
  if TileObj=nil then Exit;
  if Facet<0 then Facet:=UOVar.CursKind;
  if not TileObj.GetLayerCount(X,Y,Facet,Cnt) then Exit;
  Result:=Cnt+1;
end;

////////////////////////////////////////////////////////////////////////////////
function TUOCmd.TileGet(X,Y,Layer : Cardinal; Facet : Integer = -1) : Boolean;
var
  w : Word;
  i : ShortInt;
begin
  repeat
    if TileObj=nil then Break;
    if Facet<0 then Facet:=UOVar.CursKind;
    if not TileObj.GetTileData(X,Y,Facet,Layer-1,w,i,TileName,TileFlags) then Break;
    TileType:=w;
    TileZ:=i;
    Result:=True;
    Exit;
  until True;
  TileType:=0;
  TileZ:=0;
  TileName:='';
  TileFlags:=0;
  Result:=False;
end;

////////////////////////////////////////////////////////////////////////////////
/// PATH (port addition) ///////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////

// The world model of the attached client's folder with Facet selected, or nil when there is no
// client, or its folder lacks tiledata or the facet's files. Opened on first use, reopened when
// the folder, the tiledata format or PathDifs changes.
function TUOCmd.PathMap(Facet : Integer) : TWalkMap;
var
  Folder : String;
  NewTD  : Boolean;
begin
  Result:=nil;
  if UOSel.Nr=0 then Exit;
  Folder:=ExtractFilePath(UOSel.ExePath);
  if (Folder='') or not DirectoryExists(Folder) then Exit;
  Folder:=IncludeTrailingPathDelimiter(Folder);
  NewTD:=(Cst.FFLAGS and 1)=1;
  if (WalkMap<>nil) and (not SameText(WalkMap.Folder,Folder) or
    (WalkMap.NewTileData<>NewTD) or (WalkMap.UseDifs<>PathDifs)) then
    FreeAndNil(WalkMap);
  if WalkMap=nil then WalkMap:=TWalkMap.Create(Folder,NewTD,PathDifs);
  if WalkMap.SelectFacet(Facet) then Result:=WalkMap;
end;

// The live overlay on Facet's world model (nil without one, as PathMap). Its objects stay as they
// are: PathRefreshLive or the walker fill them.
function TUOCmd.PathSource(Facet : Integer) : TLiveOverlay;
var
  Map : TWalkMap;
begin
  Result:=nil;
  Map:=PathMap(Facet);
  if Map=nil then Exit;
  PathLive.Base:=Map;
  PathLive.TileInfo:=Map.StaticInfo;
  PathLive.Facet:=Facet;
  PathLive.SelfID:=UOVar.CharID;
  Result:=PathLive;
end;

// Fills the live overlay with what the client holds around the character when Facet is the
// character's; else empties it. The learned blocks stay either way.
procedure TUOCmd.PathRefreshLive(Facet : Integer);
var
  Objs : TLiveObjs;
begin
  if (UOSel.Nr>0) and (Integer(UOVar.CursKind)=Facet) then
  begin
    PathLiveObjects(UOVar.CharPosX,UOVar.CharPosY,LIVE_RANGE,Objs);
    PathLive.SetObjects(Objs);
  end
  else PathLive.ClearObjects;
end;

const
  PATH_LIVE_MAX = 100000;   // objects read per list at most: a broken list never loops forever
  PATH_CELL_MAX = 64;       // objects read per grid cell at most
  MOUNT_LAYER   = $19;      // the layer a mount is worn in
  MOUNT_MAX     = 20000;    // objects CharMount reads at most

////////////////////////////////////////////////////////////////////////////////
// Port addition: a walk over the object list FindItem reads (C_CHARPTR: the character first, the
// next object at BITEMID+$C). ObjFirst starts it and answers the first object (the character);
// each ObjNext reads the next object's first Len bytes (at most SizeOf(C.Buf)) into C.Buf, at most
// Max objects in all, so a broken list never loops for ever. PathLiveObjects and CharMount walk it;
// ScanItems, HideItem and uoevents' FindID keep the original's own loops.
function TUOCmd.ObjFirst(out C : TObjCursor) : Cardinal;
begin
  C.Count:=0;
  C.IdOfs:=Cst.BITEMID;
  C.PosOfs:=Cst.BPOS;
  C.TypeOfs:=Cst.BITEMTYPE;
  C.LayerOfs:=C.IdOfs+Cst.BCHARSTATUS+1;
  RWV(Read,Cst.CHARPTR,@C.Next,4);
  Result:=C.Next;
end;

function TUOCmd.ObjNext(var C : TObjCursor; Len : Cardinal; Max : Integer) : Boolean;
begin
  Result:=(C.Next<>0) and (C.Count<Max);
  if not Result then Exit;
  Inc(C.Count);
  RWV(Read,C.Next,@C.Buf,Len);
  C.Next:=Cardinal((@C.Buf[C.IdOfs+$0C])^);
end;

// The bytes of an object ObjIsMount (and CharMount's ID and type) need, 0 when the layout does not
// fit the cursor's buffer.
function TUOCmd.MountReadLen : Cardinal;
begin
  Result:=Cst.BITEMID+Cst.BCHARSTATUS+2;
  if Result<Cst.BITEMID+$10 then Result:=Cst.BITEMID+$10;
  if Result<Cst.BITEMTYPE+2 then Result:=Cst.BITEMTYPE+2;
  if Result<Cst.BPOS then Result:=Cst.BPOS;
  if Result>SizeOf(TObjBuf) then Result:=0;
end;

// Is the object C read the mount of the character Me: in a container (kind 0), worn by Me
// (BITEMID+4) in layer $19? See CharMount.
function TUOCmd.ObjIsMount(const C : TObjCursor; Me : Cardinal) : Boolean;
begin
  Result:=(C.Buf[C.PosOfs-4]=0) and (Cardinal((@C.Buf[C.IdOfs+4])^)=Me) and
    (C.Buf[C.LayerOfs]=MOUNT_LAYER);
end;

// What the client holds within Range tiles of X,Y, for the walker's live overlay. Ground items
// and mobiles come from the item list FindItem reads (C_CHARPTR): an item's serial has bit
// $40000000, a mobile's has not (the protocol's split), and a kind other than 1 is in a container.
// With Mounted, the same walk also says whether the character rides (as CharMount), so the
// walker reads the list once per refresh.
// House pieces come from where the build keeps the ones it has drawn (see uoclidata.pas,
// C_MULTILIST): the list of the modern builds, or the world grid of the fixed-base ones. From the
// grid only the static objects (C_STATICVT) with a house as their owner count: the rest are the
// map's own statics, which the world model has already, and taking them for house pieces would
// make the doors on them house doors. The grid wraps, so an object counts only in the cell its own
// X,Y select. A build without these fields gives no house piece. Read only.
procedure TUOCmd.PathLiveObjects(X, Y, Range : Integer; var Objs : TLiveObjs; Mounted : PBoolean);
var
  Buf       : array[0..$3FF] of Byte;
  Cur       : TObjCursor;
  Me, Len   : Cardinal;
  Mount     : Boolean;
  Grid      : array of Cardinal;
  Nxt, ID   : Cardinal;
  Size, VT  : Cardinal;
  NextOfs   : Cardinal;
  OwnOfs    : Cardinal;
  PosOfs    : Cardinal;
  TypeOfs   : Cardinal;
  Need      : Cardinal;
  n, k      : Integer;
  c         : Integer;
  O         : TLiveObj;

  procedure Add;
  begin
    if (Abs(O.X-X)>Range) or (Abs(O.Y-Y)>Range) then Exit;
    if Length(Objs)<=n then SetLength(Objs,n*2+64);
    Objs[n]:=O;
    Inc(n);
  end;

  procedure Fit(Ofs : Cardinal);
  begin
    if Ofs>Need then Need:=Ofs;
  end;

begin
  n:=0;
  SetLength(Objs,0);
  if Mounted<>nil then Mounted^:=False;
  if not ClientAttached then Exit;

  Me:=ObjFirst(Cur);
  Len:=Cur.IdOfs+$10;
  Mount:=False;
  if Mounted<>nil then
  begin
    Need:=MountReadLen;
    Mount:=Need>0;
    if Need>Len then Len:=Need;
  end;
  while ObjNext(Cur,Len,PATH_LIVE_MAX) do
  begin
    if Mount and ObjIsMount(Cur,Me) then
    begin
      Mounted^:=True;
      Mount:=False;
    end;
    if Cur.Buf[Cur.PosOfs-4]<>1 then Continue;
    ID:=Cardinal((@Cur.Buf[Cur.IdOfs])^);
    O.ID:=ID;
    O.X:=SmallInt((@Cur.Buf[Cur.PosOfs])^);
    O.Y:=SmallInt((@Cur.Buf[Cur.PosOfs+2])^);
    O.Z:=SmallInt((@Cur.Buf[Cur.PosOfs+4])^);
    O.Graphic:=Word((@Cur.Buf[Cur.TypeOfs])^);
    if (ID and $40000000)<>0 then O.Kind:=lkItem
    else O.Kind:=lkMobile;
    Add;
  end;

  PosOfs:=Cst.BPOS;
  TypeOfs:=Cst.BITEMTYPE;
  O.ID:=0;
  O.Kind:=lkMulti;

  // The list of drawn house pieces (modern builds).
  NextOfs:=Cst.BMULTINEXT;
  Need:=0;
  Fit(NextOfs+4);
  Fit(PosOfs+6);
  Fit(TypeOfs+2);
  if (Cst.MULTILIST<>0) and (NextOfs<>0) and (Need<=SizeOf(Buf)) then
  begin
    Nxt:=0;
    RWV(Read,Cst.MULTILIST,@Nxt,4);
    k:=0;
    while (Nxt>0) and (k<PATH_LIVE_MAX) do
    begin
      RWV(Read,Nxt,@Buf,Need);
      Nxt:=Cardinal((@Buf[NextOfs])^);
      Inc(k);
      O.X:=SmallInt((@Buf[PosOfs])^);
      O.Y:=SmallInt((@Buf[PosOfs+2])^);
      O.Z:=SmallInt((@Buf[PosOfs+4])^);
      O.Graphic:=Word((@Buf[TypeOfs])^);
      Add;
    end;
  end;

  // The world grid (fixed-base builds): the static objects that belong to a house.
  Size:=Cst.BGRIDSIZE;
  NextOfs:=Cst.BGRIDNEXT;
  OwnOfs:=Cst.BMULTIOWNER;
  VT:=Cst.STATICVT;
  Need:=4;
  Fit(NextOfs+4);
  Fit(OwnOfs+4);
  Fit(PosOfs+6);
  Fit(TypeOfs+2);
  if (Cst.WORLDGRID<>0) and (VT<>0) and (NextOfs<>0) and (OwnOfs<>0) and (Size>=8) and (Size<=1024) and
    (Need<=SizeOf(Buf)) then
  begin
    SetLength(Grid,Size*Size);
    FillDWord(Grid[0],Length(Grid),0);
    RWV(Read,Cst.WORLDGRID,@Grid[0],Size*Size*4);
    for c:=0 to High(Grid) do
    begin
      Nxt:=Grid[c];
      k:=0;
      while (Nxt>0) and (k<PATH_CELL_MAX) do
      begin
        RWV(Read,Nxt,@Buf,Need);
        Nxt:=Cardinal((@Buf[NextOfs])^);
        Inc(k);
        if (Cardinal((@Buf[0])^)<>VT) or (Cardinal((@Buf[OwnOfs])^)=0) then Continue;
        O.X:=SmallInt((@Buf[PosOfs])^);
        O.Y:=SmallInt((@Buf[PosOfs+2])^);
        if (O.X<0) or (O.Y<0) or ((Cardinal(O.Y) mod Size)*Size+Cardinal(O.X) mod Size<>Cardinal(c)) then
          Continue;
        O.Z:=SmallInt((@Buf[PosOfs+4])^);
        O.Graphic:=Word((@Buf[TypeOfs])^);
        Add;
      end;
    end;
  end;
  SetLength(Objs,n);
end;

// PATH FIND's search (EuoInterpreter) and uo.dll's GetPath: plans from SX,SY,SZ on Facet to GX,GY
// (and GZ when HasZ), on the world model, what the client holds around the character and the
// learned blocks. Stop, when not nil, interrupts it. State: a search result (PathResultName: ok,
// nopath, budget, timeout, stopped), nomap, or 'error: ...'. The route is the planner's.
function TUOCmd.PathPlan(Facet, SX, SY, SZ, GX, GY, GZ : Integer; HasZ : Boolean; Stop : PBoolean;
  out State : String) : Boolean;
var
  Src : TLiveOverlay;
  R   : TPathResult;
begin
  Result:=False;
  try
    Src:=PathSource(Facet);
    if Src=nil then
    begin
      State:='nomap';
      Exit;
    end;
    PathRefreshLive(Facet);
    // No facing (-1): with it, a first step in the facing direction saves a turn, and a
    // character facing south-east planned a V of 11 + 11 diagonal steps instead of 22 east.
    R:=PathPlanner.Find(Src,Facet,SX,SY,SZ,-1,GX,GY,GZ,HasZ,Stop);
  except
    on E: Exception do
    begin
      State:='error: '+E.Message;
      Exit;
    end;
  end;
  State:=PathResultName(R);
  Result:=R=prOk;
end;

// PATH CAN and uo.dll's PathCan: can a character stand on X,Y on Facet, and at what height (the
// floor nearest Z; Z becomes it)? The world model, what the client holds, and PATH BLOCK's blocks.
// State: ok, blocked, nomap or 'error: ...'.
function TUOCmd.PathStand(Facet, X, Y : Integer; var Z : Integer; out State : String) : Boolean;
var
  Src : TLiveOverlay;
begin
  Result:=False;
  try
    Src:=PathSource(Facet);
    if Src=nil then
    begin
      State:='nomap';
      Exit;
    end;
    PathRefreshLive(Facet);
    Result:=StandZ(Src,X,Y,Z);
  except
    on E: Exception do
    begin
      State:='error: '+E.Message;
      Exit;
    end;
  end;
  if PathPlanner.BlockedAt(Facet,X,Y) then Result:=False;
  if Result then State:='ok'
  else State:='blocked';
end;

const
  // PATH SET's number options that the script and uo.dll share, in PathSetNumber's order.
  PATH_NUMBER_OPTS : array[0..6] of String =
    ('ACCURACY','ACCURACYZ','MAXNODES','MARGIN','TURNCOST','HEURISTIC','DOORCOST');

// The index of an upper-case option name in PATH_NUMBER_OPTS, -1 when it is not there.
function PathNumberOpt(const OptU : String) : Integer;
begin
  Result:=High(PATH_NUMBER_OPTS);
  while (Result>=0) and (PATH_NUMBER_OPTS[Result]<>OptU) do Dec(Result);
end;

// One of PATH SET's number options, by its upper-case name: the planner's (the timeout aside, which
// the script takes in ticks and uo.dll in milliseconds) and the live overlay's door cost. False for
// another name. V is 0 or more; it is held to MaxInt.
function TUOCmd.PathSetNumber(const OptU : String; V : Int64) : Boolean;
var
  i : Integer;
begin
  i:=PathNumberOpt(OptU);
  Result:=i>=0;
  if V>MaxInt then V:=MaxInt;
  case i of
    0: PathPlanner.AccuracyXY:=V;
    1: PathPlanner.AccuracyZ:=V;
    2: PathPlanner.MaxNodes:=V;
    3: PathPlanner.Margin:=V;
    4: PathPlanner.TurnCost:=V;
    5: PathPlanner.Heuristic:=V;
    6: PathLive.DoorCost:=V;
  end;
end;

// PATH CLEAR and uo.dll's PathClear, by the upper-case word: '' or ALL (the rules and the learned
// blocks), BLOCKS, AVOIDS (AVOID), LINKS (LINK) or LEARNED; the singular names work too. False,
// clearing nothing, for another word.
function TUOCmd.PathClear(const WhatU : String) : Boolean;
begin
  Result:=True;
  if (WhatU='') or (WhatU='ALL') then
  begin
    PathPlanner.ClearRules(True,True,True);
    PathLive.ClearLearned;
  end
  else if (WhatU='BLOCKS') or (WhatU='BLOCK') then PathPlanner.ClearRules(True,False,False)
  else if (WhatU='AVOIDS') or (WhatU='AVOID') then PathPlanner.ClearRules(False,True,False)
  else if (WhatU='LINKS') or (WhatU='LINK') then PathPlanner.ClearRules(False,False,True)
  else if WhatU='LEARNED' then PathLive.ClearLearned
  else Result:=False;
end;

// For uo.dll (uowrap.pas, GetPath): PathPlan from SX,SY,SZ, with State noclient when no client is
// attached. There is no Stop button to listen to; the planner's TimeoutMs bounds the search.
function TUOCmd.PathFindFrom(Facet, SX, SY, SZ, GX, GY, GZ : Integer; HasZ : Boolean;
  out State : String) : Boolean;
begin
  Result:=False;
  PathPlanner.StepCount:=0;
  if UOSel.Nr=0 then
  begin
    State:='noclient';
    Exit;
  end;
  Result:=PathPlan(Facet,SX,SY,SZ,GX,GY,GZ,HasZ,nil,State);
  if not Result then PathPlanner.StepCount:=0;
end;

// For uo.dll (PathCan): PathStand, with State noclient when no client is attached.
function TUOCmd.PathCanAt(Facet, X, Y : Integer; var Z : Integer; out State : String) : Boolean;
begin
  Result:=False;
  if UOSel.Nr=0 then
  begin
    State:='noclient';
    Exit;
  end;
  Result:=PathStand(Facet,X,Y,Z,State);
end;

// For uo.dll (GetPath): the last plan's steps, 6 bytes each: X and Y (2 bytes each, low byte
// first), Z (1 byte, signed) and the direction (1 byte: 0 north .. 7 north-west, PATH_DIR_LINK for a
// link).
function TUOCmd.PathPacked : String;
var
  i : Integer;
begin
  SetLength(Result,6*PathPlanner.StepCount);
  for i:=0 to PathPlanner.StepCount-1 do
  begin
    Result[6*i+1]:=Char(PathPlanner.Steps[i].X and $FF);
    Result[6*i+2]:=Char((PathPlanner.Steps[i].X shr 8) and $FF);
    Result[6*i+3]:=Char(PathPlanner.Steps[i].Y and $FF);
    Result[6*i+4]:=Char((PathPlanner.Steps[i].Y shr 8) and $FF);
    Result[6*i+5]:=Char(PathPlanner.Steps[i].Z and $FF);
    Result[6*i+6]:=Char(PathPlanner.Steps[i].Dir and $FF);
  end;
end;

// For uo.dll (PathSet): one of PATH SET's planning options, by name (any case), its value as text.
// The timeout is in milliseconds here, as Move's in uo.dll. The walker's options are refused: uo.dll
// doesn't walk. Returns 'ok' or 'error: ...'.
function TUOCmd.PathSetOption(const Opt, Val : String) : String;
var
  O, V : String;
  N    : Int64;
begin
  Result:='ok';
  O:=UpperCase(Trim(Opt));
  V:=UpperCase(Trim(Val));
  if O='DIFS' then
  begin
    if (V='ON') or (V='1') then PathDifs:=True
    else if (V='OFF') or (V='0') then PathDifs:=False
    else Result:='error: difs on|off';
  end
  else if O='MOBILES' then
  begin
    if V='BLOCK' then PathLive.IgnoreMobiles:=False
    else if V='IGNORE' then PathLive.IgnoreMobiles:=True
    else Result:='error: mobiles block|ignore';
  end
  else if O='DOORS' then
  begin
    if (V='ON') or (V='1') then
    begin
      PathLive.OpenDoors:=True;
      PathLive.OpenHouseDoors:=False;
    end
    else if V='ALL' then
    begin
      PathLive.OpenDoors:=True;
      PathLive.OpenHouseDoors:=True;
    end
    else if (V='OFF') or (V='0') then
    begin
      PathLive.OpenDoors:=False;
      PathLive.OpenHouseDoors:=False;
    end
    else Result:='error: doors on|off|all';
  end
  else if (O='MODE') or (O='LEAD') or (O='BLOCKTIME') or (O='LOG') or (O='CHECK') then
    Result:='error: '+LowerCase(O)+' is a walking option, and uo.dll doesn''t walk'
  else if (O<>'TIMEOUT') and (PathNumberOpt(O)<0) then
    Result:='error: unknown path option: '+Opt
  else if not TryStrToInt64(V,N) or (N<0) then
    Result:='error: '+LowerCase(O)+' needs a number of 0 or more'
  else
  begin
    if N>MaxInt then N:=MaxInt;
    if O='TIMEOUT' then PathPlanner.TimeoutMs:=N
    else PathSetNumber(O,N);
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TUOCmd.GetJournal(Index : Cardinal);
begin
  JournalStr:='';
  JournalCol:=0;
  if Index>=JournalList.Count then Exit;
  JournalStr:=JournalList[Index];
  JournalCol:=Cardinal(JournalList.Objects[Index]);
end;

// Port addition (PATH): line Index of what the last ScanJournal read (0 = the newest), without
// touching JournalStr/JournalCol, which the script reads.
function TUOCmd.JournalLine(Index : Cardinal) : String;
begin
  Result:='';
  if Index<Cardinal(JournalList.Count) then Result:=JournalList[Index];
end;

// Port addition (FINDJOURNAL): line Index of what the last ScanJournal read, with its colour, again
// without touching JournalStr/JournalCol. False past the last line.
function TUOCmd.JournalEntry(Index : Cardinal; out Txt : String; out Col : Cardinal) : Boolean;
begin
  Txt:='';
  Col:=0;
  Result:=Index<Cardinal(JournalList.Count);
  if not Result then Exit;
  Txt:=JournalList[Index];
  Col:=Cardinal(JournalList.Objects[Index]);
end;

////////////////////////////////////////////////////////////////////////////////
function TUOCmd.ScanJournal(OldRef : Cardinal) : Boolean;
type
  TItem  = packed record
    Pos  : Cardinal;
    Col  : Cardinal;
    Kind : Byte;
    Fill : array[9..27] of Byte;
    Next : Cardinal;
  end;
var
  i,j   : Integer;
  Item  : TItem;
  sBuf  : array[0..$FF] of Byte;
  Node  : Cardinal;
  NCol  : Cardinal;
  NKind : Cardinal;
begin
  Result:=False;
  OldRef:=OldRef xor $D1EBEEF;

  if Cst.FJOURNALDIRECT=1 then
  begin
    // New journal-node layout, added during this migration (client 7.0.108.0+
    // -- see uoclidata.pas's SysVar701080 comment for the full derivation,
    // confirmed via live disassembly). Text is embedded inline at the node's
    // own start (up to SizeOf(sBuf) bytes read here, same cap as the original
    // layout below), Col/Kind are full Cardinals at B_JCOL/B_JKIND (Kind is
    // still compared against exactly $12 to mean "unicode, de-interleave" --
    // same convention as the original Item.Kind=$12 check), and the chain
    // toward older entries runs through B_JNEXTPTR instead of a fixed
    // record's Next field.
    RWV(Read,Cst.JOURNALPTR,@Node,4);
    JournalRef:=Node xor $D1EBEEF;

    i:=0;
    JournalList.Clear;
    while Node<>0 do
    begin
      if Node=OldRef then
      begin
        JournalCnt:=i;
        Result:=True;
      end;
      RWV(Read,Node+Cst.BJCOL,@NCol,4);
      RWV(Read,Node+Cst.BJKIND,@NKind,4);
      RWV(Read,Node,@sBuf,SizeOf(sBuf));
      sBuf[$FE]:=0;
      if NKind=$12 then
        for j:=0 to $7F do sBuf[j]:=sBuf[j*2];
      JournalList.AddObject(PChar(@sBuf),Pointer(NCol));
      RWV(Read,Node+Cst.BJNEXTPTR,@Node,4);
      Inc(i);
    end;

    if not Result then JournalCnt:=JournalList.Count;
    Exit;
  end;

  // Original (pre-7.0.108.0) fixed-record layout, unchanged.
  RWV(Read,Cst.JOURNALPTR,@Item.Next,4);
  JournalRef:=Item.Next xor $D1EBEEF;

  i:=0;
  JournalList.Clear;
  while Item.Next<>0 do
  begin
    if Item.Next=OldRef then
    begin
      JournalCnt:=i;
      Result:=True;
    end;
    RWV(Read,Item.Next,@Item,SizeOf(Item));
    RWV(Read,Item.Pos,@sBuf,SizeOf(sBuf));
    sBuf[$FE]:=0;
    if Item.Kind=$12 then
      for j:=0 to $7F do sBuf[j]:=sBuf[j*2];
    JournalList.AddObject(PChar(@sBuf),Pointer(Item.Col));
    Inc(i);
  end;

  if not Result then JournalCnt:=JournalList.Count;
end;

////////////////////////////////////////////////////////////////////////////////
function TUOCmd.IgnoreItemReset(List : String = '') : Boolean;
var
  i : Integer;
  j : Integer;
begin
  if List='' then
  begin
    IgnoreIDs.Clear;
    IgnoreLists.Clear;
    Result:=True;
    Exit;
  end;
  List:=UpperCase(List);
  Result:=FindSortedPos(IgnoreLists,List,i);
  if not Result then Exit;
  for j:=IgnoreIDs.Count-1 downto 0 do
    if IgnoreIDs.Objects[j]=IgnoreLists.Objects[i] then
      IgnoreIDs.Delete(j);
  IgnoreLists.Delete(i);
end;

////////////////////////////////////////////////////////////////////////////////
function TUOCmd.IgnoreItem(IDType : Cardinal; List : String = '') : Boolean;
var
  s : String;
  i : Integer;
  j : Integer;
begin
  s:=IntToStr(IDType);
  List:=UpperCase(List);
  Result:=not FindSortedPos(IgnoreIDs,s,i);
  if Result then
  begin
    if not FindSortedPos(IgnoreLists,List,j) then
    begin
      Inc(IgnoreCnt);
      IgnoreLists.InsertObject(j,List,Pointer(IgnoreCnt));
    end;
    IgnoreIDs.InsertObject(i,s,IgnoreLists.Objects[j]);
  end
  else IgnoreIDs.Delete(i);
end;

////////////////////////////////////////////////////////////////////////////////
function TUOCmd.HideItem(ID : Cardinal) : Boolean;
var
  Buf : Array[0..4] of Cardinal;
begin
  Result:=False;
  Buf[3]:=Cst.CHARPTR-Cst.BITEMID-$C;
  repeat
    Buf[4]:=Buf[3];
    RWV(Read,Buf[3]+Cst.BITEMID,@Buf,16);
    if Buf[0]=ID then Break;
    if Buf[3]=0 then Exit;
  until False;
  RWV(Write,Buf[4]+Cst.BPOS,#0#0#0#0,4);
  Result:=True;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TUOCmd.GetItem(Index : Cardinal);
begin
  if Index>=FilterList.Count then
  begin
    ZeroMemory(@ItemRes,SizeOf(ItemRes));
    ItemRes.ItemKind:=-1;
  end
  else ItemRes:=TItemRes(FilterList[Index]^);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TUOCmd.ClearFilter;
begin
  FilterID.Clear;
  FilterType.Clear;
  FilterCont.Clear;
  FilterGnd:=$FFFFFFFF;
  FilterAllC:=False;
  FilterAllG:=False;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TUOCmd.RefreshFilter;
var
  i    : Integer;
  b1   : Boolean;
  b2   : Boolean;
  p    : PItemRes;
  a,b  : Cardinal;
  x,y  : Cardinal;
begin
  x:=UOVar.CharPosX;
  y:=UOVar.CharPosY;
  FilterList.Clear;
  for i:=0 to ItemList.Count-1 do
  begin
    p:=ItemList[i];

    b1:=True;
    if (FilterID.Count>0) or (FilterType.Count>0) then
    begin
      b1:=False;
      if FilterID.IndexOf(Pointer(p.ItemID))>=0 then b1:=True;
      if FilterType.IndexOf(Pointer(p.ItemType))>=0 then b1:=True;
    end;

    b2:=True;
    if (FilterCont.Count>0) or (FilterGnd<$FFFFFFFF) or FilterAllC or FilterAllG then
    begin
      b2:=False;

      if p.ItemKind=0 then
      begin
        if FilterAllC then b2:=True
        else if FilterCont.IndexOf(Pointer(p.ContID))>=0 then b2:=True;
      end;

      if p.ItemKind=1 then
      begin
        if FilterGnd<$FFFFFFFF then
        begin
          a:=Abs(p.ItemX-x);
          b:=Abs(p.ItemY-y);
          if b>a then a:=b;
          if a<=FilterGnd then b2:=True;
        end;
        if FilterAllG then b2:=True;
      end;

    end;

    if b1 and b2 then FilterList.Add(p);
  end;

  ZeroMemory(@ItemRes,SizeOf(ItemRes));
  ItemCnt:=FilterList.Count;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TUOCmd.FilterItems(Filter : Cardinal; Value : Cardinal = $FFFFFFFF);
const
  CLEAR     = 0;
  ITEMID    = 1;
  ITEMTYPE  = 2;
  CONTAINER = 3;
  GROUND    = 4;
begin
  case Filter of
    CLEAR     : ClearFilter;
    ITEMID    : if Value<$FFFFFFFF then FilterID.Add(Pointer(Value));
    ITEMTYPE  : if Value<$FFFFFFFF then FilterType.Add(Pointer(Value));
    CONTAINER : if Value<$FFFFFFFF then FilterCont.Add(Pointer(Value))
                else FilterAllC:=True;
    GROUND    : if Value<$FFFFFFFF then FilterGnd:=Value
                else FilterAllG:=True;
  end;
  RefreshFilter;
end;

////////////////////////////////////////////////////////////////////////////////
// Hoisted out of ScanItems (was a nested function there, ListCompare) to fix a
// real crash: TList.Sort expects a TListSortCompare (plain function(Item1,
// Item2: Pointer): Integer, no implicit parent-frame context), but a Pascal
// NESTED function's address carries an implicit reference to its enclosing
// stack frame -- incompatible with that plain function-pointer calling
// convention. Passing @ListCompare (nested) to ItemList.Sort compiled fine
// but crashed with an access violation the moment Sort actually invoked it
// (confirmed live: the item-collection loop above completed correctly --
// 876 real items collected -- and the crash traced to this exact call).
// This function is otherwise byte-for-byte the original ListCompare; only
// its scope changed, not its logic.
function ItemListCompare(Item1, Item2 : PItemRes) : Integer;
begin
  Result:=0;
  if Item1^.ItemID<Item2^.ItemID then Result:=+1;
  if Item1^.ItemID>Item2^.ItemID then Result:=-1;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TUOCmd.ScanItems(VisibleOnly : Boolean = True);
var
  Buf     : Array[0..$3FF] of Byte;                        // port: was $2FF; the relocated builds keep the notoriety byte at id+$20C (offset $325)
  cBuf    : Cardinal;
  Dat     : TItemRes;
  PDat    : PItemRes;
  Nxt     : Cardinal;
  i       : Integer;
  Len     : Cardinal;                                      // port addition (#FindLayer)
  Layer   : Integer;
begin
  for Nxt:=1 to ItemList.Count do
    Dispose(ItemList.Items[Nxt-1]);
  ItemList.Clear;

  // Port addition (#FindLayer): the read also covers the equip layer byte (see CharMount).
  Len:=Cst.BITEMID+Cst.BFINDREP+1;
  if Len<Cst.BITEMID+Cst.BCHARSTATUS+2 then Len:=Cst.BITEMID+Cst.BCHARSTATUS+2;

  RWV(Read,Cst.CHARPTR,@Nxt,4);
  while Nxt>0 do
  begin
    RWV(Read,Nxt,@Buf,Len);
    Nxt:=Cardinal((@Buf[Cst.BITEMID+$0C])^);
    Layer:=Buf[Cst.BITEMID+Cst.BCHARSTATUS+1];
    Dat.ItemLayer:=-1;

    Dat.ItemID:=Cardinal((@Buf[Cst.BITEMID])^);
    Dat.ItemType:=Word((@Buf[Cst.BITEMTYPE])^);
    Dat.ItemKind:=Buf[Cst.BPOS-4];
    Dat.ItemX:=SmallInt((@Buf[Cst.BPOS])^);
    Dat.ItemY:=SmallInt((@Buf[Cst.BPOS+2])^);
    Dat.ItemZ:=SmallInt((@Buf[Cst.BPOS+4])^);
    Dat.ItemStack:=Word((@Buf[Cst.BITEMSTACK])^);
    Dat.ItemRep:=Buf[Cst.BITEMID+Cst.BFINDREP];
    Dat.ItemCol:=Word((@Buf[Cst.BITEMSTACK+2])^);

    if FindSortedPos(IgnoreIDs,IntToStr(Dat.ItemID),i) then Continue;
    if FindSortedPos(IgnoreIDs,IntToStr(Dat.ItemType),i) then Continue;

    Dat.ContID:=0;
    if Dat.ItemKind=0 then
    begin
      Dat.ItemZ:=0;

      cBuf:=Cardinal((@Buf[Cst.BITEMID+$04])^); //PtrToContItemStruct
      if cBuf=0 then Continue;
      RWV(Read,cBuf,@Buf,Cst.BITEMID+Cst.BGUMPPTR+4);

      Dat.ContID:=Cardinal((@Buf[Cst.BITEMID])^);
      cBuf:=Cardinal((@Buf[Cst.BITEMID+Cst.BGUMPPTR])^); //PtrToContGumpStruct

      // Port addition (#FindLayer): worn by a mobile (serials below $40000000; items are above).
      if (Dat.ContID<>0) and (Dat.ContID<$40000000) then Dat.ItemLayer:=Layer;

      if cBuf<>0 then
      begin
        RWV(Read,cBuf+Cst.BCONTX,@Buf,8);
        Dat.ItemX:=Dat.ItemX+Integer((@Buf[0])^);
        Dat.ItemY:=Dat.ItemY+Integer((@Buf[4])^);
      end
      else begin
        if VisibleOnly then Continue;
        Dat.ItemX:=0;
        Dat.ItemY:=0;
      end;
    end;

    New(PDat);
    PDat^:=Dat;
    ItemList.Add(PDat);
  end;

  ItemList.Sort(@ItemListCompare);
  ClearFilter;
  RefreshFilter;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition (#MountID, #MountType and the walker's pace): the character's mount,
// from the item list FindItem reads, with no field of its own. The client keeps a mount as an item
// worn in layer $19. Its equip routine (client.exe 7.0.117.1 $5C4ED0, 7.0.108.0 $5C3300,
// client_beta.exe $5A2EC0) stores the wearer at BITEMID+4, where ScanItems reads an item's
// container, and the layer in the byte after the status byte #CharStatus reads
// (BITEMID+BCHARSTATUS+1). False, with ID and Typ 0, when the character rides nothing.
function TUOCmd.CharMount(out ID, Typ : Cardinal) : Boolean;
var
  C       : TObjCursor;
  Me, Len : Cardinal;
begin
  Result:=False;
  ID:=0;
  Typ:=0;
  if not ClientAttached then Exit;
  Len:=MountReadLen;
  if Len=0 then Exit;

  Me:=ObjFirst(C);
  while ObjNext(C,Len,MOUNT_MAX) do
    if ObjIsMount(C,Me) then
    begin
      ID:=Cardinal((@C.Buf[C.IdOfs])^);
      Typ:=Word((@C.Buf[C.TypeOfs])^);
      Exit(True);
    end;
end;

// Port addition (uo.dll's MountID / MountType): the mount's ID and type, 0 while the character
// rides nothing (CharMount answers 0 then).
function TUOCmd.MountID : Cardinal;
var
  Typ : Cardinal;
begin
  CharMount(Result,Typ);
end;

function TUOCmd.MountType : Cardinal;
var
  ID : Cardinal;
begin
  CharMount(ID,Result);
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition (MOVEITEM): every object of the list FindItem reads, the character first, into Items
// (resized to the count). The fields are ScanItems': the serial at BITEMID, the graphic at BITEMTYPE,
// the kind byte at BPOS-4, the stack at BITEMSTACK, and for kind 0 the container through the pointer
// at BITEMID+4, whose own BITEMID is the container's (or wearer's) ID; ScanItems skips an object
// whose pointer is 0, and so does this. Items in a container with no gump are kept (ScanItems drops
// them when VisibleOnly), the IgnoreItem lists are not applied, and ItemList, FilterList and ItemRes
// are not touched. False, with Items empty, without a client or when the layout doesn't fit the
// cursor's buffer. Read only.
function TUOCmd.ItemSnapshot(var Items : TItemSnaps) : Boolean;
const
  ITEM_SNAP_MAX = 100000;   // objects read at most: a broken list never loops for ever
var
  C        : TObjCursor;
  Len      : Cardinal;
  n, i     : Integer;
  P, CID   : Cardinal;
  Ptrs     : array of Cardinal;   // container pointers seen, and their IDs
  PtrIDs   : array of Cardinal;
  Found    : Boolean;
begin
  Result:=False;
  SetLength(Items,0);
  if not ClientAttached then Exit;
  Len:=Cst.BITEMID+$10;
  if Len<Cst.BITEMTYPE+2 then Len:=Cst.BITEMTYPE+2;
  if Len<Cst.BPOS then Len:=Cst.BPOS;
  if Len<Cst.BITEMSTACK+2 then Len:=Cst.BITEMSTACK+2;
  if Len>SizeOf(TObjBuf) then Exit;

  n:=0;
  SetLength(Ptrs,0);
  SetLength(PtrIDs,0);
  ObjFirst(C);
  while ObjNext(C,Len,ITEM_SNAP_MAX) do
  begin
    if n>=Length(Items) then SetLength(Items,n+256);
    Items[n].ID:=Cardinal((@C.Buf[C.IdOfs])^);
    Items[n].Typ:=Word((@C.Buf[C.TypeOfs])^);
    Items[n].Kind:=C.Buf[C.PosOfs-4];
    Items[n].Stack:=Word((@C.Buf[Cst.BITEMSTACK])^);
    Items[n].Cont:=0;
    if Items[n].Kind=0 then
    begin
      P:=Cardinal((@C.Buf[C.IdOfs+4])^);
      if P=0 then Continue;
      Found:=False;
      CID:=0;
      for i:=0 to High(Ptrs) do
        if Ptrs[i]=P then
        begin
          CID:=PtrIDs[i];
          Found:=True;
          Break;
        end;
      if not Found then
      begin
        RWV(Read,P+Cst.BITEMID,@CID,4);
        SetLength(Ptrs,Length(Ptrs)+1);
        SetLength(PtrIDs,Length(PtrIDs)+1);
        Ptrs[High(Ptrs)]:=P;
        PtrIDs[High(PtrIDs)]:=CID;
      end;
      Items[n].Cont:=CID;
    end;
    Inc(n);
  end;
  SetLength(Items,n);
  Result:=True;
end;

////////////////////////////////////////////////////////////////////////////////
function TUOCmd.GetPix(X,Y : Cardinal) : Cardinal;
var
  DC : HDC;
begin
  // Port change: a window GetPixel can't read is read from a capture (see the header, GetPix).
  if PixReader.Read(HWND(UOSel.HWnd),X,Y,Result) then Exit;
  DC:=GetDC(UOSel.HWnd);
  Result:=GetPixel(DC,X,Y);
  ReleaseDC(UOSel.HWnd,DC);
end;

////////////////////////////////////////////////////////////////////////////////
function SkillFind(A,Z : Integer; Name : String; var Table : array of TSkillEntry) : Integer;
var M,i : Integer;
begin
  Result:=-1;
  if (Z<A) then Exit;
  M:=A+(Z-A)shr 1;
  i:=CompareStr(Table[M].Name,Name);
  if i>0 then Result:=SkillFind(A,M-1,Name,Table)
  else if i<0 then Result:=SkillFind(M+1,Z,Name,Table)
  else Result:=M;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TUOCmd.GetSkill(SkillStr : String);
var
  Cnt : Integer;
begin
  SkillReal:=0;
  SkillNorm:=0;
  SkillCap:=0;
  SkillLock:=0;

  Cnt:=SkillFind(0,High(SkillList),Copy(UpperCase(SkillStr),1,4),SkillList);
  if Cnt<0 then Exit;
  Cnt:=SkillList[Cnt].Code;

  RWV(Read,Cst.SKILLSPOS+Cnt*2,@SkillReal,2);
  RWV(Read,Cst.SKILLSPOS+Cnt*2+Cst.BSKILLDIST,@SkillNorm,2);
  RWV(Read,Cst.SKILLCAPS+Cnt*2,@SkillCap,2);
  RWV(Read,Cst.SKILLLOCK+Cnt,@SkillLock,1);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TUOCmd.Msg(Str : String);
var
  Cnt : Integer;
begin
  for Cnt:=1 to Length(Str) do
    PostMessage(UOSel.HWnd,WM_CHAR,Integer(Str[Cnt]),0);
end;

////////////////////////////////////////////////////////////////////////////////
function TUOCmd.Move(X,Y,Acc,Timeout : Cardinal) : Boolean;
const
  Dir : Array[0..7] of Integer = (VK_PRIOR,VK_RIGHT,VK_NEXT,
  VK_DOWN,VK_END,VK_LEFT,VK_HOME,VK_UP);
var
  dx,dy    : Integer;
  dist     : Cardinal;
  key      : Cardinal;
  spd      : Cardinal;
  olddist  : Cardinal;
  bcnt     : Integer;
  bcnt2    : Cardinal;
  e        : Boolean;
  cnt      : Integer;
  gtc      : Int64;
begin
  Result:=False;
  key:=0;
  e:=False;
  bcnt:=0;
  bcnt2:=0;
  olddist:=99999;

  Dec(TimeOut);
  gtc:=GetTickCount;

  repeat
    if GetTickCount>gtc+TimeOut then Exit;

    dx:=X-UOVar.CharPosX;
    dy:=Y-UOVar.CharPosY;
    dist:=Abs(dy);
    if Abs(dx)>Abs(dy) then dist:=Abs(dx);

    if dist<=Acc then
    begin
      if Acc>1 then Break;
      if e then Break;
      if not Delay(150) then Exit;
      e:=True;
      Continue;
    end;
    e:=False;

    if dist>1 then
    begin
      if Abs(dx)<=1 then dx:=0;
      if Abs(dy)<=1 then dy:=0;
    end;

    spd:=50;
    if dist<4 then spd:=150;
    if dist<2 then spd:=300;

    if (dx=0) and (dy<0) then key:=0;
    if (dx>0) and (dy<0) then key:=1;
    if (dx>0) and (dy=0) then key:=2;
    if (dx>0) and (dy>0) then key:=3;
    if (dx=0) and (dy>0) then key:=4;
    if (dx<0) and (dy>0) then key:=5;
    if (dx<0) and (dy=0) then key:=6;
    if (dx<0) and (dy<0) then key:=7;

    Inc(bcnt);
    if dist<olddist then
    begin
      olddist:=dist;
      bcnt:=0;
      bcnt2:=0;
    end;
    if bcnt>20 then
    begin
      key:=(key+(Random(2))*4-2) mod 8;
      bcnt:=15-(dist-olddist);
      if bcnt<5 then bcnt:=5;
      Inc(bcnt2,2);
      if bcnt2>20 then Exit;
      Spd:=100;
    end;

    for Cnt:=1 to 1+bcnt2 do
    begin
      PostMessage(UOSel.HWnd,WM_KEYDOWN,Dir[key],(1 shl 30)+1);
      if not Delay(spd) then Exit;
    end;
  until False;

  Result:=True;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TUOCmd.Click(X,Y : Cardinal; Cnt : Cardinal = 1; Left : Boolean = True;
  Down : Boolean = True; Up : Boolean = True; Fast : Boolean = False; MC : Boolean = False);
var
  Point1      : Cardinal;
  Point2      : TPoint;
  Cnt2        : Cardinal;
  MsgDown     : Cardinal;
begin
  Point1:=(Y shl 16)+X;
  Point2.X:=X;
  Point2.Y:=Y;
  CLIENTTOSCREEN(UOSel.HWnd,Point2);
  if Left then MsgDown:=WM_LBUTTONDOWN
  else MsgDown:=WM_RBUTTONDOWN;

  if MC then SetCursorPos(Point2.X,Point2.Y);

  for Cnt2:=1 to Cnt do
  begin
    if not Fast then
      if not Delay(150) then Exit;
    if Down then SendMessage(UOSel.HWnd,MsgDown,0,Point1);
    if Up then SendMessage(UOSel.HWnd,MsgDown+1,0,Point1);
  end;
end;

////////////////////////////////////////////////////////////////////////////////
function TUOCmd.GetVK(KeyStr : String) : Cardinal;
const
  HKStr : Array[0..22] of String = (
    'F10','F11','F12','ESC','BACK','TAB','ENTER','PAUSE','CAPSLOCK','SPACE',
    'PGUP','PGDN','END','HOME','LEFT','RIGHT','UP','DOWN','PRNSCR','INSERT',
    'DELETE','NUMLOCK','SCROLLLOCK');
  HKVK : Array[0..22] of Cardinal = (
    VK_F10,VK_F11,VK_F12,VK_ESCAPE,VK_BACK,VK_TAB,VK_RETURN,VK_PAUSE,
    VK_CAPITAL,VK_SPACE,VK_PRIOR,VK_NEXT,VK_END,VK_HOME,VK_LEFT,VK_RIGHT,
    VK_UP,VK_DOWN,VK_SNAPSHOT,VK_INSERT,VK_DELETE,VK_NUMLOCK,VK_SCROLL);
var
  Cnt : Integer;
begin
  Result:=0;
  KeyStr:=UpperCase(KeyStr);
  if Length(KeyStr)=1 then
    if KeyStr[1] in ['A'..'Z','0'..'9'] then
      Result:=Byte(KeyStr[1]);
  if Length(KeyStr)=2 then
    if (KeyStr[1]='F')and(KeyStr[2] in ['1'..'9']) then
      Result:=Byte(VK_F1+Byte(KeyStr[2])-49);
  if Result=0 then
    for Cnt:=0 to High(HKStr) do
      if KeyStr=HKStr[Cnt] then
        Result:=HKVK[Cnt];
end;

////////////////////////////////////////////////////////////////////////////////
procedure TUOCmd.Key(KeyStr : String; Ctrl,Alt,Shift : Boolean);
var
  VK       : Cardinal;
  RC,RA,RS : Boolean;
begin
  VK:=GetVK(KeyStr);
  if VK=0 then Exit;

  if not(Ctrl or Alt or Shift) then
  begin
    PostMessage(UOSel.HWnd,WM_KEYDOWN,VK,0);
    Exit;
  end;

  ShowWindow(UOSel.HWnd,SW_SHOW);
  SetForegroundWindow(UOSel.HWnd);
  RC:=Hi(GetAsyncKeyState(VK_CONTROL))>127;
  RA:=Hi(GetAsyncKeyState(VK_MENU))>127;
  RS:=Hi(GetAsyncKeyState(VK_SHIFT))>127;

  if Ctrl<>RC then keybd_event(VK_CONTROL,0,Byte(RC)*KEYEVENTF_KEYUP,0);
  if Alt<>RA then keybd_event(VK_MENU,0,Byte(RA)*KEYEVENTF_KEYUP,0);
  if Shift<>RS then keybd_event(VK_SHIFT,0,Byte(RS)*KEYEVENTF_KEYUP,0);
  keybd_event(VK,0,0,0);
  keybd_event(VK,0,KEYEVENTF_KEYUP,0);
  if Ctrl<>RC then keybd_event(VK_CONTROL,0,Byte(Ctrl)*KEYEVENTF_KEYUP,0);
  if Alt<>RA then keybd_event(VK_MENU,0,Byte(Alt)*KEYEVENTF_KEYUP,0);
  if Shift<>RS then keybd_event(VK_SHIFT,0,Byte(Shift)*KEYEVENTF_KEYUP,0);
end;

////////////////////////////////////////////////////////////////////////////////
initialization
  Randomize;
end.
