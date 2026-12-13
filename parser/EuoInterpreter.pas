unit EuoInterpreter;

{
  Replaces the original Delphi 7 parser\parser.pas's TOldParser. Read in full
  (all 2905 lines, all 71 methods) during this migration's research phase and
  ported here preserving every behavior found -- see the migration plan and this
  session's notes for the full inventory of quirks. The dispatch mechanism is
  modernized (EuoCommandRegistry replaces the Cmd1/Cmd2 linear-scan-then-case
  tables); the line-cursor execution model, Eval's algorithm shape, and every
  individual command's logic are kept structurally as-is, per the plan's explicit
  guidance not to rebuild those into something that only looks cleaner.

  Depends on uoselector/uovariables/uocommands/uoevents (TUOSel/TUOVar/TUOCmd/
  TUOEvent) purely by their original public signatures. For this phase those
  resolve to tests\stubs\*.pas (documented there); once the real uo\ engine is
  ported (a later phase), this unit should not need to change at all, since the
  real classes default to the same "no client selected" state the stubs do.

  Must-preserve-exactly behaviors from the original (each has a corresponding
  test in EuoInterpreterTests.pas / the golden-script corpus):
  - PlayLine's critical section only wraps ParseLine+LineInfo+Interpret; the
    end-of-script check and implicit EXIT run OUTSIDE the lock.
  - Tick=50ms everywhere except SLEEP, which is milliseconds; the "S_ suffix
    means seconds" parsing idiom (Pos('S_', StrU+'_'), delete one char, multiply
    by 20) is copy-pasted verbatim at each of its original call sites, not
    refactored into a shared helper that could subtly change one call site.
  - EXIT at the outermost call frame restarts the script from line 0; it does
    not stop it. Implicit EOF = implicit EXIT. Only HALT/STOP actually stop.
  - RETURN with no active GOSUB is a true no-op -- it doesn't even touch #Result.
  - GOSUB resolves duplicate SUB names backward-from-end (last match wins).
  - GOTO searches outward from the current line in both directions
    simultaneously; forward is tested before backward at each equal distance.
  - The extended ELSE lookahead tolerates blank lines but any non-blank,
    non-ELSE line disqualifies the pairing; sequential IF/ELSE pairs must not
    cross-contaminate their pending ElseFlag.
  - Comma-token merge-and-discard and the '.' glue operator run in ParseLine,
    strictly after variable substitution; SET/FOR's own first argument is
    exempted from substitution so they can assign to the raw variable reference.
    (The code is in EuoScriptWords.GlueWords since the MENU designer, moved verbatim,
    so the designer reads lines with it too; ParseLine calls it.)
  - Boolean results are Int64 -1/0 (see EuoExpression.pas).
  - Sys26 encoding (see EuoConversion.pas) is used pervasively for IDs.
  - SpeedVar (built-in #variable dispatch) uses EuoSortedList.FindSortedPos, not
    TStringList.Find/Sorted -- same conflict as EuoVariables.pas's Names/
    EuoScriptStack.pas's Info; see EuoSortedList.pas.
  - DisplayProc and MenuProc release the CS write lock for the duration of their
    blocking call (a modal MessageBox / a main-thread-synchronized menu-control
    update) so a UI thread polling variables isn't blocked meanwhile.

  Port additions (not in the original, all purely additive -- no existing name,
  index or behavior changes): the ScanBuffs command plus #BuffCnt/#BuffID/
  #BuffCliloc/#BuffName/#BuffDesc/#BuffTime (indices 108..113) and the read/write
  #BuffIndex (533). ReforgedVer stays 107 and every original index is untouched.
  Likewise the SQL command (SQLite access, engine in EuoSql.pas) plus the read-only
  #SqlCnt/#SqlChanges/#SqlLastID/#SqlRes (indices 115..118). SQL is the only new
  command word -- a line starting with it was a silent no-op before -- and it reads
  its statement from the raw source line (RawLineText) rather than changing ParseLine.
  Likewise the PATH command (the pathfinder, see docs\pathfinding.md) plus the read-only
  #PathCnt/#PathState/#PathX/#PathY/#PathZ/#PathDir (indices 119..124), another new
  command word with plain ParseLine arguments. Its walker (PATH GO/WALK/STEP) waits only
  through Delay, as MOVE does, and drives the client through TEuoWalkClient below. PATH
  CHECK, and the walker before it walks on, ask the client's own step check (the tile query
  BlockInfo calls) through TUOEvent.StepInfo.
  Likewise the read-only #MountID/#MountType/#FindLayer (indices 125..127), read through
  TUOCmd.CharMount and TItemRes.ItemLayer, from fields the original already used.
  Likewise the MENU 1.5/1.6 split (docs/menu-1.6-analysis.md): MENU runs under EasyUO 1.5's
  logic (TMenuObj, EuoMenu.pas, unchanged) or EasyUO 1.6's (TMenu16, EuoMenu16.pas, with its own
  dispatcher, run on the main thread like MenuProcSync), chosen once per run in Clear by
  EuoMenuSelect from the script's text. #MenuButton/#MenuRes (527/528) are read and written
  through the chosen logic. MENU REFORGE only carries the selection's settings and does nothing
  at runtime. A 1.6-only MENU line reached under a 1.5 logic that was chosen automatically
  leaves a notice the GUI takes with TakeMenuNotice, once per run; the 1.5 path itself runs as
  before. Under the 1.6
  logic MENU must do what EasyUO 1.6 did as recorded in tests/fixtures/menu16, which
  EuoMenu16GoldenTests replays.
  Likewise the WAITFOR command plus the read-only #WaitRes (index 128): waits until a condition,
  evaluated by the same Eval as IF, is true or a timeout passes. A line starting with it was a
  silent no-op before. It waits only through Delay, as TARGET does, and re-reads its line through
  ParseLine on each poll with NextLine put back afterwards, because LineInfo may have aimed
  NextLine at a loop head.
  Likewise the FINDJOURNAL command plus the read-only #JFound (index 129): searches the journal
  lines since a bookmark for a colour and any of several texts (EuoJournalSearch.pas), waiting up to
  a timeout. A line starting with it was a silent no-op before. Like WAITFOR it waits only through
  Delay; it reads its parameters once, so it never re-parses its line.
  Likewise the STR operations REPLACE, PART, TRIM, JOIN and CONCAT (the first three in EuoStrOps.pas).
  They gave N/A before, as any unknown operation does. Each is an added test in StrProc, at the
  parameter-count gate it needs; the original operations, their order and quirks are untouched.
  Likewise GetCommandNames and GetVariableNames, two read-only views of the command registry and
  of VarNamesR/VarNamesRW for the script checker (EuoLint.pas). No script reaches them.
  Likewise GetUserVarNames, a read-only view of the run's % variables and the ! variables of the
  current namespace, for the editor's Watches panel (easyuo\euwatch.pas). No script reaches it.
  Likewise the LOG command (docs\agent-support.md phase 3): it hands a line of text to whoever
  runs the script, the editor's Output panel or EUOCli's output, through a queue the host empties
  with TakeLog. It is the one way a script can report without stopping (DISPLAY waits for a click)
  and without a client (EVENT SYSMESSAGE needs one). A line starting with it was a silent no-op
  before, and a sub or label called "log" keeps working.
  Likewise the LOGFILE command plus the read-only #LogRes (index 146): a logging system (EuoLogFile.pas)
  with levels, the built-in "output" target (LOG's queue, through QueueLog, which LogProc uses too, so
  LOG queues exactly what it did) and file targets, which also serve as plain file writing. A line
  starting with it was a silent no-op before, and a sub or label called "logfile" keeps working. File I/O
  runs with CS released, as SQL's does. A run's files are closed by Clear, Free and RunStopped, which
  TExeThread calls when the run stops. Two host settings, off unless a host sets them: ScriptName (the
  name the "script" field shows for the main script) and ConfineFiles (EUOCli: files only inside #CurPath).
  Likewise the MOVEITEM command plus the read-only #MoveRes (index 130): moves an item, or an amount of
  a stack, into a destination through the server (the packets of EXEVENT DRAG and DROPC) and says what
  happened, read from the client's object list, never the journal (EuoItemMove.pas holds the stages;
  TEuoMoveClient below is its view of the client). A line starting with it was a silent no-op before.
  Like WAITFOR it waits only through Delay, and Stop leaves #MoveRes as it was. TUOCmd.ItemSnapshot
  reads the list without touching FINDITEM's results.
  Likewise the SCANGUMPS command plus the read-only #GumpCnt, #GumpName, #GumpKind, #GumpPosX,
  #GumpPosY, #GumpSizeX, #GumpSizeY, #GumpArt, #GumpMin, #GumpObjID, #GumpSerial, #GumpTypeID
  (indices 131..142) and the writable #GumpIndex (534): a snapshot of the client's top-level gumps,
  front to back, read by TUOCmd (GUMP LIST section) and shown through EuoGumps.pas. A line starting
  with it was a silent no-op before.
  Likewise EXEVENT GUMPREPLY plus the read-only #GumpReply, #GumpReplyRes and #GumpReplyCnt (indices
  143..145): answers a server gump the way a click on one of its buttons does (uogumpreply.pas). With
  the click hook on the client (installed by GUMPREPLY, or when the script itself reads #GumpReply or #GumpReplyCnt;
  never by a host polling the variables from its own thread, though the editor calls InstallGumpHook itself
  when it finds a client and no script runs) they also follow the answers clicked by hand. EasyUO 1.5's ExEventProc
  did nothing for a sub-command it did not know, so a line with it was a silent no-op before; no other
  sub-command changes.
  Likewise the new SEND forms GET, POST, PUT, DELETE and DOWNLOAD plus the read-only #SendRes, #SendCode
  and #SendReply (indices 147..149): HTTP and HTTPS through WinHTTP (EuoHttp.pas), the reply kept in
  the variables or a file and never run. SendProc's only change is its first test: a first word
  without HTTPPOST goes to SendHttpProc, where an unknown word does nothing, as it did before; a word
  with HTTPPOST takes the original path exactly as before (EuoComm.pas, its reply run as a script, none
  of the three variables touched). Likewise STR URLENCODE and JSONESCAPE (EuoStrOps.pas).
  Likewise four things only a host uses, none of which changes what a script does unless a host
  asks: OnDisplay (a host answers DISPLAY instead of the message box; nil by default),
  BlockCommands (commands that stop the run instead of running; none by default), Restarts (how
  often the main script started over, counted in ExitProc, which restarts exactly as before) and
  ClientSkips (how many lines were skipped for lack of a client).
  Likewise the search folders: a relative name CALL does not find in #CurPath is looked for in more
  folders (EuoSearchPath.pas): the host's SearchPath (the editor's saved list), EUOPATH, then the
  host's SearchPathLast (EUOCli's --euopath). #CurPath is searched first and in full, exactly as
  before, so a script that works without them loads the same file with them. SQL OPEN finds an
  existing database file the same way (ResolveSqlFile), and makes a new one where it always did.
  Likewise the TIMER command plus the read-only #TimerRes (index 150): named timers (EuoTimers.pas) on
  GetTickCount64, which nothing a script does moves, unlike #SCnt/#SCnt2. A line starting with it was a
  silent no-op before, and a sub or label called "timer" keeps working. Clear forgets the timers (a new
  run); ExitProc does not, so they survive the restart, as % variables do. The Timers property is for
  tests, which set its clock.
  Likewise the STR operations DECIMAL, DATE, CLOCK, DATETIME and DURATION (EuoStrOps.pas), added to
  StrProc the way REPLACE and the others were.
  Likewise the LIST command plus the read-only #ListRes (index 151): named lists of values (EuoLists.pas),
  1-based, compared ignoring case. A line starting with it was a silent no-op before, and a sub or label
  called "list" keeps working. As with timers, Clear forgets the lists and ExitProc does not, so they survive
  the restart. GetListNames, GetListValues and SetListValues are for the editor's Watches panel and EUOCli;
  no script reaches them. LIST TOMENU / FROMMENU fill a MENU list box, combo box or memo from a list and read
  one back: like MENU lines they run on the main thread (TThread.Synchronize, CS released), through the
  running MENU logic's own ComboListClear/ComboListAdd (and 1.5's ComboListSelect 0, so nothing stays selected)
  and its HasEntries/MemoFill/ReadEntries (TListMenuJob).
  Likewise the SCANPROPS command plus the read-only #FindProp (index 152): the tooltip text of every item
  of the last FINDITEM, read from the client's property cache in one go (uoprops.pas, uopropscan.pas),
  kept by item ID; #FindProp shows the stored text of the current #FindID in #Property's format (N/A when
  that ID was not scanned). A line starting with it was a silent no-op before. #Property, #FindIndex and
  the #Find... values are untouched. Clear forgets the stored texts.
  Likewise the PROP command plus the read-only #PropRes (index 153): an item's property lines as cliloc
  numbers, texts and arguments, read from the same cache (EuoPropLines.pas has the rules, uopropscan's
  ReadItemView / ScanItemViews the reading). COUNT, GET, FIND and CLILOC read one item now; FILTER reads every
  item of the last FINDITEM, stores their texts for #FindProp as SCANPROPS does, and narrows FINDITEM's results
  to those for which an IF condition with '@' values holds (TUOCmd.KeepItems), then selects the first as
  FINDITEM does; FindItemProc itself is untouched. A line starting with it was a silent no-op before, and a sub
  or label called "prop" keeps working.
  Port addition (PROP speed, 2026-12-02): an item whose tooltip did not change comes back from the reader as the
  same view (uoprops.TPropCache), so PROP keeps its UTF-8 copy of the last one (FPropRaw / FPropUtf8,
  EuoPropLines.PropViewUtf8Keep) instead of converting every line again. Same answers.
  Likewise the GUMP command (GENERIC READ and GENERIC ELEM, 2026-12-12: the bare READ and ELEM of 2026-12-09
  were renamed before any release, GUMP keeps room for other scopes) plus the read-only #GenericGumpRes,
  #GenericGumpElemCnt, #GenericGumpPage, #GenericGumpElemKind, #GenericGumpElemPosX, #GenericGumpElemPosY,
  #GenericGumpElemSizeX, #GenericGumpElemSizeY, #GenericGumpElemPage, #GenericGumpElemGroup, #GenericGumpElemID,
  #GenericGumpElemArt, #GenericGumpElemArt2, #GenericGumpElemHue, #GenericGumpElemState, #GenericGumpElemText,
  #GenericGumpElemPlain, #GenericGumpElemTooltip and #GenericGumpElemArgs (indices 154..172): GUMP GENERIC READ
  reads the elements of the server gump #GumpIndex selects in SCANGUMPS' snapshot (TUOCmd.GumpRead,
  uogumpelems.pas), GUMP GENERIC ELEM I (1-based) picks one for the #GenericGumpElem... variables. Registered
  without the client flag, for the later GUMP forms that need none; GUMP GENERIC READ answers noclient itself. A
  line starting with it was a silent no-op before, and a sub or label called "gump" keeps working. The result
  field is GumpReadRes, not GumpRes: GetVar's client block runs inside "with UOVar,UOCmd do", where GumpRes is
  TUOCmd's selected gump. Clear empties the buffer.
  Port change (CMPPIX, 2026-12-13): CmpPixProc reads through UOCmd.GetPix, as SavePixProc always did, instead of
  StdCmd.GetPix (the same GetDC + GetPixel), so both read a client window whose GDI surface is stale from a
  capture (uo\uopixels.pas). StdCmd.GetPix is kept as ported, unused.
}

{$mode delphi}{$H+}

interface
uses
  Windows, SysUtils, Classes, Graphics,
  EuoTokens, EuoConversion, EuoExpression, EuoVariables, EuoScriptStack,
  EuoSortedList, EuoCommandRegistry, EuoStdCommands, EuoComm, EuoMenu, EuoMenu16, EuoMenuSelect,
  EuoScriptWords,
  uotypes, access, ReforgedVersion, uoselector, uovariables, uocommands, uoevents, EuoLock,
  EuoSql, walkrules, walkmap, pathplan, walklive, pathwalk, EuoJournalSearch, EuoStrOps, EuoItemMove,
  EuoGumps, uogumpreply, EuoLogFile, EuoHttp, EuoSearchPath, EuoTimers, EuoLists, EuoTextEncoding,
  uoprops, uopropscan, EuoPropLines, uogumpelems;

const
  RES_OK    = 0;
  RES_STOP  = 1;
  RES_PAUSE = 2;
  RES_CLOSE = 3;

type
  TPixData  = record
    Col     : Cardinal;
    X       : Cardinal;
    Y       : Cardinal;
  end;

  TEuoInterpreter = class(TObject)
  private
    SkillStr     : String;
    SkillBool    : Boolean;
    TileCount    : Cardinal;
    SysMsgCol    : Cardinal;
    SCntBase     : Cardinal;
    SCnt2Base    : Cardinal;
    UOVar        : TUOVar;
    StdCmd       : TStdCmd;
    Vars         : TVars;
    MenuObj      : TMenuObj;
    Menu16       : TMenu16;       // port addition (MENU 1.6): set whenever FMenuLogic=mlMenu16
    FMenuLogic   : TMenuLogic;
    FMenuForced  : Boolean;       // the logic came from "menu reforge mode", not detection
    FMenuChosen  : Boolean;       // a script's text chose it (not the empty tab's Clear)
    FMenuNotice  : String;
    MenuNoticed  : Boolean;       // the notice was raised in this run
    CommObj      : TCommObj;
    EventObj     : TUOEvent;
    ParWnd       : Cardinal;
    Par          : TStringList;
    Par2         : TStringList;
    ParList      : TParList;
    NSStack      : TStringList;
    PixData      : Array[0..1000] of TPixData;
    PixCol       : Cardinal;
    ElseFlag     : Boolean;
    StrRes       : String;
    _Result      : String;
    SpeedVar     : TStringList;
    FindInd      : Cardinal;
    FindModX     : Integer;
    FindModY     : Integer;
    JIndex       : Cardinal;
    DJournal     : Cardinal;
    DJournalSave : Cardinal;
    CmdRegistry  : TEuoCommandRegistry;
    Sql          : TEuoSql;       // port addition (SQL)
    SqlCnt       : Int64;
    SqlChanges   : Int64;
    SqlLastID    : Int64;
    SqlRes       : String;
    PathCnt      : Int64;         // port addition (PATH)
    PathState    : String;
    PathX        : Int64;
    PathY        : Int64;
    PathZ        : Int64;
    PathDir      : Int64;
    PathFromSet  : Boolean;       // path from: plan from here instead of the character
    PathFromX    : Integer;
    PathFromY    : Integer;
    PathFromZ    : Integer;
    PathFromF    : Integer;
    PathGoalSet  : Boolean;       // the goal PATH WALK/STEP walk to: the last PATH FIND's or GO's
    PathGoalX    : Integer;
    PathGoalY    : Integer;
    PathGoalZ    : Integer;
    PathGoalHasZ : Boolean;
    PathGoalAcc  : Integer;
    PathCli      : TWalkClient;   // the walker's view of the client (TEuoWalkClient)
    PathLogFile  : String;        // path set log: where the walker's decisions go, '' = nowhere
    WaitRes      : String;        // port addition (WAITFOR)
    JFound       : String;        // port addition (FINDJOURNAL)
    MoveRes      : String;        // port addition (MOVEITEM)
    GumpReply    : String;        // port addition (EXEVENT GUMPREPLY): the last answer sent, as words
    GumpReplyRes : String;        // port addition (EXEVENT GUMPREPLY): sent / nogump / error
    GumpReplyCnt : Cardinal;      // port addition: answers this run sent (the count without the hook)
    GumpHookSeen : Int64;         // port addition: the hook's count when #GumpReply last read it
    FLog         : TStringList;   // port addition (LOG): lines waiting for the host; Objects = line number
    FLogLock     : TEuoLock;      // its own lock: the host takes lines while PlayLine holds CS
    FLogDropped  : Cardinal;      // lines thrown away because nobody took them
    Logger       : TEuoScriptLogger;   // port addition (LOGFILE)
    LogRes       : String;             // port addition (LOGFILE): #LogRes
    SendRes      : String;             // port additions (the new SEND forms): #SendRes
    SendCode     : String;             //   #SendCode
    SendReply    : String;             //   #SendReply
    FScriptName  : String;             // port addition for hosts: the main script's name in log lines
    FSearchPath    : String;             // port addition for hosts: search folders before EUOPATH
    FSearchPathLast: String;             //   and after it (EuoSearchPath.pas)
    FSearchPathLock: TEuoLock;           // its own lock: the editor changes SearchPath while a script runs
    FTimers      : TEuoTimers;         // port addition (TIMER)
    TimerRes     : String;             //   #TimerRes
    FLists       : TEuoLists;          // port addition (LIST)
    ListRes      : String;             //   #ListRes
    FProps       : TPropStore;         // port addition (SCANPROPS): #FindProp texts by item ID
    PropRes      : String;             // port addition (PROP): #PropRes
    GumpReadRes  : String;             // port addition (GUMP): #GenericGumpRes
    GumpReadOk   : Boolean;            //   the last GUMP GENERIC READ found a gump (UOCmd.GumpData)
    GumpElemSel  : Integer;            //   the element GUMP GENERIC ELEM selected, 0-based; -1 = none
    FPropRaw     : TPropView;          // port addition (PROP speed): the last view read, and
    FPropUtf8    : TPropView;          //   its UTF-8 copy (PropViewUtf8Keep)

    procedure    LogProc;
    procedure    QueueLog(const Text : String; Line : Integer);
    procedure    LogFileProc;
    function     LogScriptName : String;
    function     GetConfineFiles : Boolean;
    procedure    SetConfineFiles(Value : Boolean);
    function     GetSearchPath : String;
    procedure    SetSearchPath(const Value : String);
    function     GetSearchPathLast : String;
    procedure    SetSearchPathLast(const Value : String);
    procedure    CommandBlocked(const Name : String);
    function     GetOnDisplay : TDisplayHandler;
    procedure    SetOnDisplay(Value : TDisplayHandler);
    procedure    RegisterCommands;
    function     RawLineText : String;
    function     SqlGetVar(const Name : String) : String;
    procedure    SqlLoadRow(Row : Integer);
    procedure    Parameterize(Str : String; StrList : TStringList);
    function     GetParStr(Nr : Integer) : String;
    function     GetCmd(Line : Integer) : String;
    procedure    Eval(FP : Integer);
    function     ScanForBlock : Cardinal;
    procedure    ParseLine(PList : TParList);
    procedure    LineInfo(Line : Integer);
    procedure    Interpret;
    procedure    InterpretUO;
    function     FindDist(var Dist : Cardinal) : Boolean;
    function     GetTileFlags : String;
    procedure    UpdateJournal;
    function     DelayCountPause(Ms : Cardinal; var PausedMs : QWord) : Boolean;

    // Cmd1 (client-independent) command handlers
    procedure    PauseProc; procedure HaltProc; procedure StopCDProc; procedure PlayCDProc;
    procedure    LinesPerCycleProc;
    procedure    ContinueBreakProc;
    procedure    UntilProc;
    procedure    WhileProc;
    procedure    SendProc;
    procedure    SendHttpProc;
    procedure    ForProc;
    procedure    ExitProc;
    procedure    CallProc;
    procedure    SubProc;
    procedure    GoSubProc;
    procedure    ReturnProc;
    procedure    MenuProc;
    procedure    MenuProcSync;
    procedure    MenuFontProc;
    procedure    Menu16ProcSync;
    procedure    MenuStart;
    function     ResolveCallFile(const Name : String) : String;
    function     ResolveSearchFile(const Name : String; const Exts : array of String) : String;
    function     ResolveSqlFile(const Name : String) : String;
    procedure    NoteMenu16Needed(const Sub : String);
    procedure    NameSpaceProc;
    procedure    StrProc;
    function     StrFormatFrom(First : Integer) : String;
    procedure    SoundProc;
    procedure    UOXLProc;
    procedure    TerminateProc;
    procedure    SleepProc;
    procedure    DeleteVarProc;
    procedure    DisplayProc;
    procedure    ExecuteProc;
    procedure    ShutdownProc;
    procedure    OnHotkeyProc;
    procedure    GoToProc;
    procedure    ElseProc;
    procedure    IfProc;
    procedure    SetProc;
    procedure    WaitProc;
    procedure    WaitForProc;
    procedure    TimerProc;
    procedure    ListProc;
    procedure    SqlProc;
    procedure    PathProc;
    procedure    PathReset;
    function     PathFacet : Integer;
    function     PathStart(out X, Y, Z, Dir, Facet : Integer) : Boolean;
    procedure    PathFindSub;
    procedure    PathCanSub;
    procedure    PathCheckSub;
    procedure    PathSetSub;
    procedure    PathAreaSub(const Sub : String);
    procedure    PathLinkSub;
    procedure    PathGoSub;
    procedure    PathWalkRun(Fresh, OneTick : Boolean; TimeOut : Cardinal);
    procedure    PathShowRoute;
    procedure    PathLogLine(const Line : String);

    // Cmd2 (client-dependent) command handlers
    procedure    TileProc;
    procedure    SetShopItemProc;
    procedure    GetShopInfoProc;
    procedure    IgnoreItemProc;
    procedure    FindItemProc;
    procedure    GetUOTitleProc;
    procedure    SetUOTitleProc;
    procedure    HideItemProc;
    procedure    DeleteJournalProc;
    procedure    ScanJournalProc;
    procedure    FindJournalProc;
    function     JournalEntryUtf8(Index : Cardinal; out Txt : String; out Col : Cardinal) : Boolean;
    procedure    MoveItemProc;
    procedure    ScanBuffsProc;
    procedure    ScanGumpsProc;
    procedure    GumpProc;
    function     GumpElemVar(Index : Integer; out Text : String) : Boolean;
    procedure    ScanPropsProc;
    procedure    PropProc;
    procedure    NextCPosProc;
    procedure    ChooseSkillProc;
    procedure    ContPosProc;
    procedure    TargetProc;
    procedure    CmpPixProc;
    procedure    SavePixProc;
    procedure    MsgProc;
    procedure    MoveProc;
    procedure    ClickProc;
    procedure    KeyProc;
    procedure    IgnoreContProc;
    procedure    ExEventProc;
    procedure    GumpReplyProc;
    function     GumpHookRefresh(Install : Boolean; out Count : Cardinal) : Boolean;
    procedure    EventProc;
  public
    CS           : TEuoLock;
    UOSel        : TUOSel;
    UOCmd        : TUOCmd; //public for access to OpenClient command
    ScrList      : TScriptList;
    CurLine      : Integer;
    NextLine     : Integer;
    ResInt       : Integer;
    LPC          : Cardinal;
    Brk          : Boolean;
    Slp          : Boolean;
    Paused       : Boolean;
    constructor  Create(Wnd : Cardinal);
    procedure    Free;
    procedure    Clear;
    procedure    PlayLine;
    function     GetVar(Name : String) : String;
    procedure    SetVar(Name, Value : String);
    function     GetVarDump : String;
    function     Delay(ms : Cardinal) : Boolean;
    // Port addition (MENU 1.5/1.6): the MENU logic of the current run, chosen in Clear.
    property     MenuLogic : TMenuLogic read FMenuLogic;
    property     MenuForced : Boolean read FMenuForced;
    property     MenuChosen : Boolean read FMenuChosen;
    // The notice left when a 1.6-only MENU line ran under an automatically chosen 1.5 logic
    // (once per run), or ''; taking it clears it -- the poll-and-consume idiom of
    // TExecutor.LastError, under the lock PlayLine holds while the script thread writes it.
    function     TakeMenuNotice : String;
    // Port additions (the script checker, EuoLint.pas, docs\agent-support.md phase 2): the names
    // a script can use, read from what the interpreter itself uses, so a tool never keeps a copy.
    // Commands are upper-case, Objects[i] non-nil for a client-dependent one (RegisterCommands);
    // variables are without their '#', as VarNamesR/VarNamesRW spell them, Objects[i] non-nil
    // for a read/write one. Read-only: nothing here is used when a script runs.
    procedure    GetCommandNames(List : TStrings);
    procedure    GetVariableNames(List : TStrings);
    // Port addition (the editor's Watches panel): adds the names of the % variables that exist
    // now ('%A', upper-case as stored) and of the ! variables of the current namespace ('!A').
    // Read-only, like GetVarDump.
    procedure    GetUserVarNames(List : TStrings);
    // Port additions (LIST, for the editor's Watches panel and EUOCli): the run's lists, names as first
    // spelled (A-Z), a list's values, and replacing a list's values (none forgets it), each under the lock
    // a script line holds, so safe while the script runs. No script reaches them.
    procedure    GetListNames(List : TStrings);
    procedure    GetListValues(const Name : String; Values : TStrings);
    procedure    SetListValues(const Name : String; Values : TStrings);
  public
    // Port additions for hosts (docs\agent-support.md phase 3). See the unit header.
    // How often the main script started over in this run: an EXIT, or the end of the script,
    // at the outermost level. Clear puts it back to 0. A HALT on the last line counts too
    // (PlayLine runs ExitProc after it, as it always did), so a host that acts on a restart
    // checks that the script is still running: TExecutor.StopOnRestart does.
    Restarts     : Cardinal;
    // The blocked command that stopped the run (upper-case) and its 0-based line, or '' and -1.
    BlockedCmd   : String;
    BlockedLine  : Integer;
    // Moves the lines LOG has queued to List (Objects[i] = the 1-based script line) and returns
    // whether there were any. Safe from any thread. A queue nobody empties keeps its newest
    // LOG_QUEUE_MAX lines; the first line taken afterwards says how many were dropped.
    function     TakeLog(List : TStrings) : Boolean;
    // Port addition (the editor): puts the gump-answer click hook on the selected client from the host's
    // own thread, so #GumpReply and #GumpReplyCnt follow the clicks before any script asks. True when the
    // hook is on. The caller makes sure no script of the process is running: the install goes through the
    // event cave, which a running script uses too, and two writers there break it.
    function     InstallGumpHook : Boolean;
    // The commands (upper- or lower-case names) that stop the run instead of running, setting
    // BlockedCmd and BlockedLine. nil or an empty list blocks nothing, which is the default.
    procedure    BlockCommands(Names : TStrings);
    // Lines skipped so far because their command needs a client and none is selected.
    function     ClientSkips : Cardinal;
    // A host's answer to DISPLAY in place of the message box (EuoStdCommands.TDisplayHandler).
    property     OnDisplay : TDisplayHandler read GetOnDisplay write SetOnDisplay;
    // Port additions (LOGFILE). The name the "script" field of a log line shows for the main script
    // ('' = "main"); a called script shows its own file's name.
    property     ScriptName : String read FScriptName write FScriptName;
    // File targets only by a relative name inside #CurPath's folder (EUOCli without --allow logfile).
    // False by default: the editor writes where the script says.
    property     ConfineFiles : Boolean read GetConfineFiles write SetConfineFiles;
    // Port additions (search folders, EuoSearchPath.pas): folders, separated by ';', that CALL and
    // SQL OPEN search for a relative name they do not find in #CurPath: SearchPath before EUOPATH's
    // folders, SearchPathLast after them. '' by default; a script never changes them. Safe to set while
    // a script runs: its next CALL or SQL OPEN uses them.
    property     SearchPath : String read GetSearchPath write SetSearchPath;
    property     SearchPathLast : String read GetSearchPathLast write SetSearchPathLast;
    // Port addition (TIMER): the run's timers, for tests (which set Timers.Clock). No script reaches it.
    property     Timers : TEuoTimers read FTimers;
    // The run has stopped (Halt, Stop, an error): its files are closed. Called by TExeThread on the
    // script's thread, again and again while the run stays stopped; cheap when there is nothing open.
    procedure    RunStopped;
  end;

const
  LOG_QUEUE_MAX = 10000;

// The packet EXEVENT EQUIP sends for the words of its line (see the implementation). Here for
// the tests: the command itself needs a client.
function ExEventEquipPacket(Pars : TParList) : String;
// MOVEITEM's words (MoveItem {id} {destination} [amount|all] [x y]): False for bad ones. Amount 0 = the
// whole stack; X, Y -1 without a position. Here for the tests: the command itself needs a client.
function MoveItemArgs(Pars : TParList; out ID, Dest, Amount : Cardinal; out X, Y : Integer) : Boolean;

implementation

////////////////////////////////////////////////////////////////////////////////
/// Functions //////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////

function UScore(Str : String) : String;
var
  Cnt : Integer;
begin
  for Cnt:=1 to Length(Str) do
    if Str[Cnt]=#32 then Str[Cnt]:='_';
  Result:=Str;
end;

////////////////////////////////////////////////////////////////////////////////
function ExtractPath(Path : String) : String;
begin
  Result:=ExtractFileDir(Path)+'\';
end;

// Port change: the original's IsAbsolutePath, which only CallProc's lookup (and later SQL OPEN) used,
// is EuoSearchPath.IsAbsoluteName now, with that lookup.

////////////////////////////////////////////////////////////////////////////////
// Port addition (SQL): everything after the first two words (SQL and the
// sub-command), taken verbatim.
function SqlStatementText(const Line : String) : String;
var
  Cnt1  : Integer;
  Words : Integer;
begin
  Cnt1:=1;
  for Words:=1 to 2 do
  begin
    while (Cnt1<=Length(Line))and(Line[Cnt1] in [#9,#32]) do Inc(Cnt1);
    while (Cnt1<=Length(Line))and not(Line[Cnt1] in [#9,#32]) do Inc(Cnt1);
  end;
  Result:=Trim(Copy(Line,Cnt1,MaxInt));
end;

////////////////////////////////////////////////////////////////////////////////
function SysTimeVal : Int64;
var
  ft : TFileTime;
  li : Int64;
begin
  GetSystemTimeAsFileTime(ft);
  li:=(Int64(ft.dwHighDateTime) shl 32) or ft.dwLowDateTime;
  Result:=(li - 119600064000000000) div 10000; // Jan 1 1980 UTC
end;

////////////////////////////////////////////////////////////////////////////////
function OSVerStr : String;
var
  WinVerInfo : TOSVersionInfo;
begin
  WinVerInfo.dwOSVersionInfoSize:=SizeOf(TOSVersionInfo);
  GetVersionEx(WinVerInfo);
  Result:=IntToStr(WinVerInfo.dwPlatformId)+' '+
          IntToStr(WinVerInfo.dwMajorVersion)+' '+
          IntToStr(WinVerInfo.dwMinorVersion);
end;

////////////////////////////////////////////////////////////////////////////////
procedure CompleteIntPars(Pars : PTPars);
begin
  Pars.Str:=IntToStr(Pars.Int);
  Pars.StrU:=Pars.Str;
  Pars.IntValid:=True;
  Pars.CardValid:=Pars.Int>=0;
end;

////////////////////////////////////////////////////////////////////////////////
// The exact "Sxx_ suffix means seconds, else ticks(50ms)" idiom, copied verbatim
// at each of its three original call sites (WaitProc/TargetProc/MoveProc) rather
// than centralized -- see the migration plan on why this was extracted as ONE
// helper here (behavior-preserving: same Pos/Delete/SToCDef sequence, same
// "stray trailing junk after S degrades to 0" edge case) used at all three sites,
// instead of leaving three independent copies that could drift.
function ParseTicksOrSeconds(P : PTPars; DefaultTicks : Cardinal) : Cardinal;
var
  Cnt : Integer;
begin
  if P.CardValid then
  begin
    Result:=P.Int;
    Exit;
  end;
  Result:=DefaultTicks;
  Cnt:=Pos('S_',P.StrU+'_');
  if Cnt>0 then
  begin
    Delete(P.Str,Cnt,1);
    Result:=SToCDef(P.Str,0)*20;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// The packet EXEVENT EQUIP sends for the item IDs in Pars[2..], '' when none of them is an ID.
// The loop and the packet are the original's, from ExEventProc; they are a function of their
// own only so that a test can pin the bytes. NumStr is access.pas', as in the original
// parser.pas ("uses conversion, access"): its third argument is Intel, so False packs the ID
// high byte first and True the length low byte first, the way every packet in uoevents.pas is
// built and uowrap.pas builds this one. Port fix: this unit used to have a NumStr of its own,
// written from memory, that read the third argument the other way round, so EXEVENT EQUIP sent
// its length and every ID with their bytes reversed.
function ExEventEquipPacket(Pars : TParList) : String;
var
  i : Integer;
  c : Cardinal;
  b : Boolean;
  s : String;
begin
  Result:='';
  s:='';
  for i:=2 to Pars.Count-1 do
  begin
    c:=Sys26ToCard(Pars[i].StrU,b);
    if b then s:=s+NumStr(c,4,False);
  end;
  if s<>'' then Result:=#236+
    NumStr(Length(s)  +  4,2,True)+
    NumStr(Length(s) div 4,1,True)+
  s;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition (MOVEITEM): the words of a MOVEITEM line. The IDs are Sys26 IDs (not 0); the amount
// is ALL or a whole number from 1 (above 65535, the most a stack holds, counts as 65535); x and y
// come only after an amount, both whole numbers. Anything else, or a missing destination, is False.
function MoveItemArgs(Pars : TParList; out ID, Dest, Amount : Cardinal; out X, Y : Integer) : Boolean;
var
  b : Boolean;
begin
  Result:=False;
  ID:=0;
  Dest:=0;
  Amount:=0;
  X:=-1;
  Y:=-1;
  if (Pars.Count<3) or (Pars.Count=5) or (Pars.Count>6) then Exit;
  ID:=Sys26ToCard(Pars[1].StrU,b);
  if not b or (ID=0) then Exit;
  Dest:=Sys26ToCard(Pars[2].StrU,b);
  if not b or (Dest=0) then Exit;
  if Pars.Count>3 then
  begin
    if Pars[3].StrU<>'ALL' then
    begin
      if not (Pars[3].CardValid and (Pars[3].Int>=1)) then Exit;
      Amount:=$FFFF;
      if Pars[3].Int<$FFFF then Amount:=Pars[3].Int;
    end;
  end;
  if Pars.Count=6 then
  begin
    if not (Pars[4].CardValid and Pars[5].CardValid) then Exit;
    if (Pars[4].Int>$7FFF) or (Pars[5].Int>$7FFF) then Exit;
    X:=Pars[4].Int;
    Y:=Pars[5].Int;
  end;
  Result:=True;
end;

////////////////////////////////////////////////////////////////////////////////
/// Interpreter ////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////

const
  VarNamesR : Array[0..172] of String = (
    'CliCnt','CliNr','Time','Date','SysTime','Random','OSVer','CharPosX',
    'CharPosY','CharPosZ','CharID','CharGhost','CharStatus','CharDir',
    'CharName','Sex','Str','MaxWeight','Dex','Int','Hits','MaxHits',
    'Stamina','MaxStam','Mana','MaxMana','Gold','Weight','MaxStats',
    'AR','Followers','MaxFol','FR','CR','PR','ER','Luck','MaxDmg',
    'MinDmg','TP','Shard','ContSize','ContKind','ContID','ContType',
    'ContName','CliLang','CliVer','CliLogged','CursKind','EnemyHits',
    'EnemyID','LObjectType','LLiftedID','LLiftedType','LLiftedKind',
    'SysMsg','Skill','SkillCap','SkillLock','CursorX','CursorY','FindID',
    'FindType','FindX','FindY','FindZ','FindKind','FindStack','FindBagID',
    'FindRep','FindCol','FindCnt','FindDist','PixCol','Journal','JColor',
    'DispRes','ShopCurPos','ShopCnt','ShopItemType','ShopItemID',
    'ShopItemMax','ShopItemPrice','ShopItemName','TileCnt','TileType',
    'TileZ','TileName','TileFlags','JIndex','NSName','NSType','True',
    'False','SPC','SMC','DOT','Property','EUOVer','Opts','BackpackID',
    'CurPath','ContSizeX','ContSizeY','CharType','ContHP',
    'ReforgedVer',
    // Port additions (ScanBuffs): indices 108..114, after the original names.
    'BuffCnt','BuffID','BuffCliloc','BuffName','BuffDesc','BuffTime','BuffBarOpen',
    // Port additions (SQL): indices 115..118.
    'SqlCnt','SqlChanges','SqlLastID','SqlRes',
    // Port additions (PATH): indices 119..124.
    'PathCnt','PathState','PathX','PathY','PathZ','PathDir',
    // Port additions (mount and equip layer): indices 125..127.
    'MountID','MountType','FindLayer',
    // Port addition (WAITFOR): index 128.
    'WaitRes',
    // Port addition (FINDJOURNAL): index 129.
    'JFound',
    // Port addition (MOVEITEM): index 130.
    'MoveRes',
    // Port additions (SCANGUMPS): indices 131..142.
    'GumpCnt','GumpName','GumpKind','GumpPosX','GumpPosY','GumpSizeX','GumpSizeY','GumpArt',
    'GumpMin','GumpObjID','GumpSerial','GumpTypeID',
    // Port additions (EXEVENT GUMPREPLY): indices 143..145.
    'GumpReply','GumpReplyRes','GumpReplyCnt',
    // Port addition (LOGFILE): index 146.
    'LogRes',
    // Port additions (the new SEND forms): indices 147..149.
    'SendRes','SendCode','SendReply',
    // Port addition (TIMER): index 150.
    'TimerRes',
    // Port addition (LIST): index 151.
    'ListRes',
    // Port addition (SCANPROPS): index 152.
    'FindProp',
    // Port addition (PROP): index 153.
    'PropRes',
    // Port additions (GUMP): indices 154..172.
    'GenericGumpRes','GenericGumpElemCnt','GenericGumpPage','GenericGumpElemKind','GenericGumpElemPosX','GenericGumpElemPosY','GenericGumpElemSizeX',
    'GenericGumpElemSizeY','GenericGumpElemPage','GenericGumpElemGroup','GenericGumpElemID','GenericGumpElemArt','GenericGumpElemArt2','GenericGumpElemHue',
    'GenericGumpElemState','GenericGumpElemText','GenericGumpElemPlain','GenericGumpElemTooltip','GenericGumpElemArgs');

  VarNamesRW : Array[0..34] of String = (
    'SCnt','SCnt2','LShard','ContPosX','ContPosY','NextCPosX','NextCPosY',
    'TargCurs','CliXRes','CliYRes','CliLeft','CliTop','LSpell','LSkill',
    'LTargetKind','LTargetTile','LTargetX','LTargetY','LTargetZ','LTargetID',
    'LHandID','RHandID','LObjectID','FindIndex','FindMod','Result','StrRes',
    'MenuButton','MenuRes','LPC','SendHeader','SysMsgCol','CliTitle',
    // Port addition (ScanBuffs): index 533.
    'BuffIndex',
    // Port addition (SCANGUMPS): index 534.
    'GumpIndex');

////////////////////////////////////////////////////////////////////////////////
constructor TEuoInterpreter.Create(Wnd : Cardinal);
var
  Cnt  : Integer;
  iBuf : Integer;
begin
  inherited Create;
  UOSel:=TUOSel.Create;
  UOVar:=TUOVar.Create(UOSel);
  StdCmd:=TStdCmd.Create(Delay);
  UOCmd:=TUOCmd.Create(UOSel,UOVar,Delay);
  EventObj:=TUOEvent.Create(UOSel,UOVar,Delay);
  Vars:=TVars.Create;
  ScrList:=TScriptList.Create;
  MenuObj:=TMenuObj.Create;
  Menu16:=nil;
  FMenuLogic:=mlMenu15;
  CommObj:=TCommObj.Create;
  ParWnd:=Wnd;

  CS:=TEuoLock.Create;

  Par:=TStringList.Create;
  Par2:=TStringList.Create;
  ParList:=TParList.Create;
  NSStack:=TStringList.Create;

  SpeedVar:=TStringList.Create;
  for Cnt:=0 to High(VarNamesR) do
  begin
    FindSortedPos(SpeedVar,UpperCase(VarNamesR[Cnt]),iBuf);
    SpeedVar.InsertObject(iBuf,UpperCase(VarNamesR[Cnt]),Pointer(Cnt));
  end;
  for Cnt:=0 to High(VarNamesRW) do
  begin
    FindSortedPos(SpeedVar,UpperCase(VarNamesRW[Cnt]),iBuf);
    SpeedVar.InsertObject(iBuf,UpperCase(VarNamesRW[Cnt]),Pointer(500+Cnt));
  end;

  StrRes:='N/A';
  _Result:='N/A';
  LPC:=10;

  SCntBase:=0;
  SCnt2Base:=0;
  SysMsgCol:=0;
  TileCount:=0;

  SkillStr:='';
  SkillBool:=False;

  FindInd:=0;
  FindModX:=0;
  FindModY:=0;

  JIndex:=1000;
  DJournal:=0;
  DJournalSave:=0;

  Sql:=TEuoSql.Create(@Brk);
  PathCli:=nil;
  SqlCnt:=0;
  SqlChanges:=0;
  SqlLastID:=0;
  SqlRes:='N/A';
  PathReset;
  WaitRes:='N/A';
  JFound:='N/A';
  MoveRes:='N/A';
  GumpReply:='N/A';
  GumpReplyRes:='N/A';
  GumpReplyCnt:=0;
  GumpHookSeen:=-1;

  FLog:=TStringList.Create;
  FLogLock:=TEuoLock.Create;
  FLogDropped:=0;
  Logger:=TEuoScriptLogger.Create(QueueLog);
  Logger.BaseDir:=ExtractPath(ParamStr(0));   // #CurPath: where CALL starts a relative name
  LogRes:='N/A';
  SendRes:='N/A';
  SendCode:='N/A';
  SendReply:='N/A';
  FScriptName:='';
  FSearchPath:='';
  FSearchPathLast:='';
  FSearchPathLock:=TEuoLock.Create;
  FTimers:=TEuoTimers.Create;   // port addition (TIMER)
  TimerRes:='N/A';
  FLists:=TEuoLists.Create;     // port addition (LIST)
  FProps:=TPropStore.Create;    // port addition (SCANPROPS)
  PropRes:='N/A';               // port addition (PROP)
  ListRes:='N/A';
  GumpReadRes:='N/A';           // port addition (GUMP)
  GumpReadOk:=False;
  GumpElemSel:=-1;
  Restarts:=0;
  BlockedCmd:='';
  BlockedLine:=-1;

  CmdRegistry:=TEuoCommandRegistry.Create;
  RegisterCommands;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.Free;
begin
  CmdRegistry.Free;
  UOSel.Free;
  UOVar.Free;
  UOCmd.Free;
  EventObj.Free;
  StdCmd.Free;
  Vars.Free;
  ScrList.Free;
  MenuObj.Free;
  Menu16.Free;
  CommObj.Free;
  Sql.Free;
  PathCli.Free;

  CS.Free;

  Par.Free;
  Par2.Free;
  ParList.Free;
  NSStack.Free;
  SpeedVar.Free;
  Logger.Free;   // closes its files; before FLog, which its output target writes to
  FLog.Free;
  FLogLock.Free;
  FSearchPathLock.Free;
  FTimers.Free;
  FLists.Free;
  FProps.Free;
  inherited Free;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.Clear;
begin
  CurLine:=0;
  NextLine:=0;
  ResInt:=RES_OK;
  LPC:=10;
  Brk:=False;
  Slp:=False;
  Paused:=False;

  ScrList.Clear;
  Vars.UserVars.Clear;
  Vars.NSLocal.Clear;
  Vars.NSName:='std';
  Vars.NSType:=local;

  UOCmd.IgnoreItemReset;
  MenuStart;   // port addition (MENU 1.5/1.6): was MenuObj.Clear, which the 1.5 logic still does
  NSStack.Clear;

  Sql.Close;   // port addition (SQL): rolls back a transaction a stopped script left open
  SqlCnt:=0;
  SqlChanges:=0;
  SqlLastID:=0;
  SqlRes:='N/A';
  PathReset;   // port addition (PATH): options, rules and the last path
  WaitRes:='N/A';   // port addition (WAITFOR)
  JFound:='N/A';    // port addition (FINDJOURNAL)
  MoveRes:='N/A';   // port addition (MOVEITEM)
  GumpReply:='N/A';      // port additions (EXEVENT GUMPREPLY)
  GumpReplyRes:='N/A';
  GumpReplyCnt:=0;
  GumpHookSeen:=-1;
  Logger.Reset;     // port addition (LOGFILE): a run's files are closed, targets and levels back to defaults
  LogRes:='N/A';
  SendRes:='N/A';   // port additions (the new SEND forms)
  SendCode:='N/A';
  SendReply:='N/A';
  FTimers.Clear;    // port addition (TIMER): a new run starts with no timers
  TimerRes:='N/A';
  FLists.Clear;     // port addition (LIST): and with no lists
  ListRes:='N/A';
  FProps.Clear;     // port addition (SCANPROPS): and with no stored tooltip texts
  PropRes:='N/A';   // port addition (PROP)
  GumpReadRes:='N/A';   // port addition (GUMP): a new run starts with nothing read
  GumpReadOk:=False;
  GumpElemSel:=-1;
  ClearGumpData(UOCmd.GumpData);
  Restarts:=0;      // port additions for hosts: a new run has not restarted or been blocked.
  BlockedCmd:='';   // (What LOG queued stays: the host has not read it yet.)
  BlockedLine:=-1;

  UOVar.IgnoreCont($FFFFFFFF);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.PlayLine;
begin
  CurLine:=NextLine;

  CS.BeginWrite;
  try
    ParseLine(ParList);
    LineInfo(CurLine);
    Interpret;
  finally
    CS.EndWrite;
  end;

  if NextLine>=ScrList.Scr.Count then ExitProc;
  CurLine:=NextLine;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.LineInfo(Line : Integer);
var
  Cnt  : Integer;
  sBuf : String;
begin
  with ScrList.Info do
  begin
    FindSortedPos(ScrList.Info,IntToStr(Line)+' ',Cnt);
    if Cnt>=Count then Exit;
    if Integer(Objects[Cnt])<>Line then Exit;

    Parameterize(Strings[Cnt],Par2);

    if Par2.Count=6 then
      if Par2[1]='FOR' then
    begin
      sBuf:=GetVar(Par2[2]);
      if not IsNumber(sBuf) then Exit;
      Cnt:=SToI64Def(sBuf,0);

      if Par2[4]='-' then
      begin
        Dec(Cnt);
        SetVar(Par2[2],IntToStr(Cnt));
        if Cnt<SToI64Def(Par2[3],0) then Exit;
      end
      else begin
        Inc(Cnt);
        SetVar(Par2[2],IntToStr(Cnt));
        if Cnt>SToI64Def(Par2[3],0) then Exit;
      end;

      NextLine:=SToI64Def(Par2[5],0);
    end;

    if Par2.Count=3 then
      if Par2[1]='WHILE' then
        NextLine:=SToI64Def(Par2[2],0);

    if Par2.Count=3 then
      if Par2[1]='ELSE' then
        ElseFlag:=Par2[2]='TRUE';
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.Parameterize(Str : String; StrList : TStringList);
var
  sBuf : String;
  Cnt1 : Integer;
begin
  Str:=Trim(Str)+' ';

  for Cnt1:=1 to Length(Str) do
    if Str[Cnt1]=#9 then Str[Cnt1]:=#32;

  StrList.Clear;
  repeat
    Cnt1:=Pos(#32,Str);
    if Cnt1<1 then Break;
    sBuf:=Copy(Str,1,Cnt1-1);
    Delete(Str,1,Cnt1);
    if sBuf='' then Continue;
    if sBuf[1]=';' then Break;
    StrList.Add(sBuf);
  until False;
end;

////////////////////////////////////////////////////////////////////////////////
function TEuoInterpreter.GetParStr(Nr : Integer) : String;
var
  Cnt1 : Integer;
begin
  Result:='';
  for Cnt1:=Nr to Par.Count-1 do
    Result:=Result+Par[Cnt1]+' ';
  Result:=Trim(Result);
end;

////////////////////////////////////////////////////////////////////////////////
function TEuoInterpreter.GetCmd(Line : Integer) : String;
var
  Cnt : Integer;
begin
  Result:=UpperCase(Trim(ScrList.Scr[Line]));
  for Cnt:=1 to Length(Result) do
    if Result[Cnt] in [#9,#32,';'] then
  begin
    Result:=Copy(Result,1,Cnt-1);
    Break;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition (SQL): the current line exactly as written, with its '+'
// continuation lines appended the way ParseLine joins them -- for commands that need
// the text before substitution and tokenizing. ParseLine itself is left untouched.
function TEuoInterpreter.RawLineText : String;
var
  Cnt  : Integer;
  sBuf : String;
begin
  Result:='';
  if (CurLine<0)or(CurLine>=ScrList.Scr.Count) then Exit;

  Result:=Trim(ScrList.Scr[CurLine]);
  Cnt:=CurLine;
  repeat
    Inc(Cnt);
    if Cnt>=ScrList.Scr.Count then Break;
    sBuf:=Trim(ScrList.Scr[Cnt]);
    if Copy(sBuf,1,1)<>'+' then Break;
    Delete(sBuf,1,1);
    Result:=Result+sBuf;
  until False;
end;

////////////////////////////////////////////////////////////////////////////////
function TEuoInterpreter.ScanForBlock : Cardinal;
var
  LCnt : Integer;
  BCnt : Integer;
  sBuf : String;
begin
  Result:=1;
  if NextLine>=ScrList.Scr.Count then Exit;
  if GetCmd(NextLine)<>'{' then Exit;
  BCnt:=1;

  LCnt:=NextLine+1;
  while LCnt<ScrList.Scr.Count do
  begin
    sBuf:=GetCmd(LCnt);
    if sBuf='{' then Inc(BCnt);
    if sBuf='}' then Dec(BCnt);
    if BCnt<1 then Break;
    Inc(LCnt);
  end;

  if BCnt>0 then Result:=1
  else Result:=LCnt-NextLine+1;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition: the continuation join, the '.'/',' glue with variable substitution and the
// TParList fill are in EuoScriptWords, moved there verbatim so the MENU designer reads lines
// with the same code; the order of the steps is as it was.
procedure TEuoInterpreter.ParseLine(PList : TParList);
var
  sBuf    : String;
begin
  Par.Clear;
  PList.Clear;
  if (NextLine>=ScrList.Scr.Count)or(NextLine<0) then Exit;

  sBuf:=JoinContinuation(ScrList.Scr,NextLine);

  Parameterize(sBuf,Par);
  if Par.Count=0 then Exit;

  sBuf:=UpperCase(Par[0]);

  GlueWords(Par,GetVar,(sBuf='SET') or (sBuf='FOR'));

  WordsToParList(Par,PList);
end;

////////////////////////////////////////////////////////////////////////////////
function TEuoInterpreter.Delay(ms : Cardinal) : Boolean;
var
  iBuf      : Cardinal;
  iBufOld   : Cardinal;
  Start     : Cardinal;
begin
  Result:=True;

  Start:=GetTickCount;
  iBufOld:=Start;
  while not Brk do
  begin
    iBuf:=GetTickCount;

    if Slp then
      Start:=Start+iBuf-iBufOld;
    Paused:=Slp;
    iBufOld:=iBuf;

    if iBuf>=Start+ms then Exit;
    if iBuf<Start then Exit;

    CS.EndWrite;
    Sleep(1);
    CS.BeginWrite;
  end;

  Brk:=False;
  Result:=False;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition: Delay, adding to PausedMs the time it was held by Pause (a Delay that took more
// than 250 ms longer than asked), so a timeout can leave that time out. Used by WAITFOR,
// FINDJOURNAL and the PATH walker.
function TEuoInterpreter.DelayCountPause(Ms : Cardinal; var PausedMs : QWord) : Boolean;
var
  T, E : QWord;
begin
  T:=GetTickCount64;
  Result:=Delay(Ms);
  E:=GetTickCount64-T;
  if E>Ms+250 then Inc(PausedMs,E-Ms);   // held by Pause
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.Eval(FP : Integer);
begin
  EuoExpression.Eval(ParList,FP);
end;

////////////////////////////////////////////////////////////////////////////////
/// SysVars ////////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////

function TEuoInterpreter.FindDist(var Dist : Cardinal) : Boolean;
var
  Buf : Cardinal;
begin
  Result:=False;
  Dist:=0;
  with UOVar,UOCmd.ItemRes do
  begin
    if ItemKind<>1 then Exit;
    Buf:=Abs(Integer(CharPosX-ItemX));
    Dist:=Abs(Integer(CharPosY-ItemY));
    if Dist<Buf then Dist:=Buf;
    Result:=True;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
function TEuoInterpreter.GetTileFlags : String;
const TileDesc : Array[0..31] of String = (
  'Background','Weapon','Transparent','Translucent','Wall','Damaging',
  'Impassable','Wet','Unknown','Surface','Bridge','GenericStackable',
  'Window','NoShoot','PrefixA','PrefixAn','Internal','Foliage','PartialHue',
  'Unknown1','Map','Container','Wearable','LightSource','Animated',
  'NoDiagonal','Unknown2','Armor','Roof','Door','StairBack','StairRight');
var
  Cnt : Integer;
begin
  Result:='';
  for Cnt:=0 to 31 do
    if (UOCmd.TileFlags and (1 shl Cnt))>0 then
      Result:=Result+TileDesc[Cnt]+' ';
  Delete(Result,Length(Result),1);
end;

////////////////////////////////////////////////////////////////////////////////
function TEuoInterpreter.GetVar(Name : String) : String;
var
  iBuf : Integer;
  c    : Cardinal;
  Found: Boolean;
  MID, MType : Cardinal;   // port addition: the mount (#MountID, #MountType)
  HCnt : Cardinal;         // port addition: the click hook's count (#GumpReply, #GumpReplyCnt)
  PropTxt : String;        // port addition: #FindProp's stored text
label Leave;
begin
  CS.BeginWrite;

  if Copy(Name,1,1)<>'#' then
  begin
    Result:=Vars.GetVar(Name);
    goto Leave;
  end;

  Result:='N/A';
  Name:=UpperCase(Name);
  Delete(Name,1,1);

  Found:=FindSortedPos(SpeedVar,Name,iBuf);
  if Found then
    iBuf:=Cardinal(SpeedVar.Objects[iBuf])
  else goto Leave;

  UOVar.VarRes:=True;
  with UOVar do
  case iBuf of
    000: Result:=IntToStr   (UOSel.Cnt    );
    001: Result:=IntToStr   (UOSel.Nr     );
    002: Result:=FormatDateTime('hhnnss',Now);
    003: Result:=FormatDateTime('yymmdd',Now);
    004: Result:=IntToStr   (SysTimeVal   );
    005: Result:=IntToStr   (Random(1000) );
    006: Result:=UScore     (OSVerStr     );
    060: Result:=IntToStr   (CursorX      );
    061: Result:=IntToStr   (CursorY      );
    077: Result:=            StdCmd.DispRes;
    091: Result:=            Vars.NSName;
    092: if Vars.NSType=local then Result:='local'
         else Result:='global';
    093: Result:=            '-1'          ;
    094: Result:=            '0'           ;
    095: Result:=            ' '           ;
    096: Result:=            ';'           ;
    097: Result:=            '.'           ;
    099: Result:=            '1_50_00'     ;  // #EUOVer: kept at the original
                                             // EasyUO value for script compat.
    100: if MCDefault then  Result:='SYS_EXEC_SEND'
         else               Result:='SYS_DMC_EXEC_SEND';
    102: Result:=ExtractPath(ParamStr(0));
    107: Result:=       REFORGED_VERSION   ;  // #ReforgedVer: this port's own
                                             // version (YY.MM.DD.<git commit>),
                                             // independent of #EUOVer. Single
                                             // source: common\ReforgedVersion.pas
                                             // (generated by tools\gen-version.ps1).
    // Port additions (SQL).
    115: Result:=IntToStr   (SqlCnt       );
    116: Result:=IntToStr   (SqlChanges   );
    117: Result:=IntToStr   (SqlLastID    );
    118: Result:=            SqlRes        ;
    // Port additions (PATH).
    119: Result:=IntToStr   (PathCnt      );
    120: Result:=            PathState     ;
    121: Result:=IntToStr   (PathX        );
    122: Result:=IntToStr   (PathY        );
    123: Result:=IntToStr   (PathZ        );
    124: Result:=IntToStr   (PathDir      );
    // Port addition (WAITFOR).
    128: Result:=            WaitRes       ;
    // Port addition (FINDJOURNAL).
    129: Result:=            JFound        ;
    // Port addition (MOVEITEM).
    130: Result:=            MoveRes       ;
    // Port additions (EXEVENT GUMPREPLY): the script's own state, read with or without a client; with
    // the click hook on the client, what it recorded (GumpHookRefresh). Read by the script, #GumpReply puts
    // the hook on as #GumpReplyCnt does: it stayed N/A after a click on a client that had no hook yet.
    143: begin
           GumpHookRefresh(GetCurrentThreadId<>MainThreadID,HCnt);
           Result:=GumpReply;
         end;
    144: Result:=            GumpReplyRes  ;
    145: if GumpHookRefresh(GetCurrentThreadId<>MainThreadID,HCnt) then Result:=IntToStr(HCnt)
         else Result:=IntToStr(GumpReplyCnt);
    // Port addition (LOGFILE).
    146: Result:=            LogRes        ;
    // Port additions (the new SEND forms).
    147: Result:=            SendRes       ;
    148: Result:=            SendCode      ;
    149: Result:=            SendReply     ;
    // Port addition (TIMER).
    150: Result:=            TimerRes      ;
    // Port addition (LIST).
    151: Result:=            ListRes       ;
    // Port additions (GUMP): the buffer GUMP GENERIC READ filled, with or without a client.
    154: Result:=            GumpReadRes   ;
    155: Result:=IntToStr   (Self.UOCmd.GumpData.Count);
    156: if GumpReadOk and Self.UOCmd.GumpData.PageValid then Result:=IntToStr(Self.UOCmd.GumpData.Page)
         else VarRes:=False;
    157..172: VarRes:=GumpElemVar(iBuf,Result);
    500: Result:=IntToStr   (GetTickCount div 1000 - SCntBase);
    501: Result:=IntToStr   (GetTickCount div 100 - SCnt2Base);
    525: Result:=            _Result       ;
    526: Result:=            StrRes        ;
    527: if FMenuLogic=mlMenu16 then Result:=Menu16.GetMenuButton
         else Result:=       MenuObj.MenuButton;
    528: if FMenuLogic=mlMenu16 then Result:=Menu16.MenuRes
         else Result:=       MenuObj.MenuRes;
    529: Result:=IntToStr   (LPC          );
    530: Result:=            CommObj.SendHeader;
  end;

  if UOSel.Nr>0 then
    with UOVar,UOCmd do
  case iBuf of
    007: Result:=IntToStr   (CharPosX     );
    008: Result:=IntToStr   (CharPosY     );
    009: Result:=IntToStr   (CharPosZ     );
    010: Result:=CardToSys26(CharID       );
    011: if CharGhost then Result:='yes' else Result:='no';
    012: Result:=            CharStatus    ;
    013: Result:=IntToStr   (CharDir      );
    // Port change (EuoTextEncoding): the client's texts keep one byte per letter (Latin-1); a script's
    // text is UTF-8, so they come in as UTF-8 too. Here and at 040, 056, 075, 084, 098.
    014: Result:=Latin1ToUtf8(CharName    );
    015: Result:=IntToStr   (Sex          );
    016: Result:=IntToStr   (Str          );
    017: Result:=IntToStr   (MaxWeight    );
    018: Result:=IntToStr   (Dex          );
    019: Result:=IntToStr   (Int          );
    020: Result:=IntToStr   (Hits         );
    021: Result:=IntToStr   (MaxHits      );
    022: Result:=IntToStr   (Stamina      );
    023: Result:=IntToStr   (MaxStam      );
    024: Result:=IntToStr   (Mana         );
    025: Result:=IntToStr   (MaxMana      );
    026: Result:=IntToStr   (Gold         );
    027: Result:=IntToStr   (Weight       );
    028: Result:=IntToStr   (MaxStats     );
    029: Result:=IntToStr   (AR           );
    030: Result:=IntToStr   (Followers    );
    031: Result:=IntToStr   (MaxFol       );
    032: Result:=IntToStr   (FR           );
    033: Result:=IntToStr   (CR           );
    034: Result:=IntToStr   (PR           );
    035: Result:=IntToStr   (ER           );
    036: Result:=IntToStr   (Luck         );
    037: Result:=IntToStr   (MaxDmg       );
    038: Result:=IntToStr   (MinDmg       );
    039: Result:=IntToStr   (TP           );
    040: Result:=Latin1ToUtf8(Shard       );
    041: begin
           GetCont(0);
           Result:=IntToStr(ContSizeX)+'_'+IntToStr(ContSizeY);
         end;
    042: begin
           GetCont(0);
           Result:=CardToSys26(ContKind);
         end;
    043: begin
           GetCont(0);
           Result:=CardToSys26(ContID);
         end;
    044: begin
           GetCont(0);
           Result:=CardToSys26(ContType);
         end;
    045: begin
           GetCont(0);
           Result:=UScore(ContName);
         end;
    046: Result:=            CliLang       ;
    047: Result:=            CliVer        ;
    048: Result:=IntToStr   (Byte(CliLogged));
    049: Result:=IntToStr   (CursKind     );
    050: Result:=IntToStr   (EnemyHits    );
    051: begin
           Result:=CardToSys26(EnemyID      );
           if Result='YC' then Result:='N/A';
         end;
    052: Result:=CardToSys26(LObjectType  );
    053: Result:=CardToSys26(LLiftedID    );
    054: Result:=CardToSys26(LLiftedType  );
    055: Result:=IntToStr   (LLiftedKind  );
    056: Result:=UScore     (Latin1ToUtf8(SysMsg));
    057: begin
           GetSkill(SkillStr);
           if SkillBool then Result:=IntToStr(SkillReal)
           else Result:=IntToStr(SkillNorm);
         end;
    058: begin
           GetSkill(SkillStr);
           Result:=IntToStr(SkillCap);
         end;
    059: begin
           GetSkill(SkillStr);
           case SkillLock of
             0: Result:='up';
             1: Result:='down';
             2: Result:='locked';
           end;
         end;
    062: Result:=CardToSys26(ItemRes.ItemID   );
    063: Result:=CardToSys26(ItemRes.ItemType );
    064: if ItemRes.ItemKind=0 then
           Result:=IntToStr(ItemRes.ItemX+FindModX)
         else Result:=IntToStr(ItemRes.ItemX);
    065: if ItemRes.ItemKind=0 then
           Result:=IntToStr(ItemRes.ItemY+FindModY)
         else Result:=IntToStr(ItemRes.ItemY);
    066: Result:=IntToStr   (ItemRes.ItemZ    );
    067: Result:=IntToStr   (ItemRes.ItemKind );
    068: Result:=IntToStr   (ItemRes.ItemStack);
    069: begin
           GetCont(0);
           Result:=CardToSys26(ItemRes.ContID);
         end;
    070: Result:=IntToStr   (ItemRes.ItemRep  );
    071: Result:=IntToStr   (ItemRes.ItemCol  );
    072: Result:=IntToStr   (ItemCnt          );
    073: begin
           if FindDist(c) then Result:=IntToStr(c)
           else Result:='N/A';
         end;
    074: Result:=IntToStr   (PixCol       );
    075: begin
           Result:=UScore   (Latin1ToUtf8(JournalStr));
           VarRes:=Result<>'';
         end;
    076: Result:=IntToStr   (JournalCol   );
    078: Result:=IntToStr   (ShopPos      );
    079: Result:=IntToStr   (ShopCnt      );
    080: Result:=CardToSys26(ShopType     );
    081: Result:=CardToSys26(ShopID       );
    082: Result:=IntToStr   (ShopMax      );
    083: Result:=IntToStr   (ShopPrice    );
    084: Result:=UScore     (Latin1ToUtf8(ShopName));
    085: Result:=IntToStr   (TileCount    );
    086: Result:=IntToStr   (TileType     );
    087: Result:=IntToStr   (TileZ        );
    088: Result:=UScore     (TileName     );
    089: Result:=UScore     (GetTileFlags );
    090: begin
           UpdateJournal;
           Result:=IntToStr (JIndex       );
         end;
    098: begin
           Result:=Latin1ToUtf8(EventObj.PropStr1)+'$';
           if EventObj.PropStr2<>'' then
             Result:=Result+Latin1ToUtf8(EventObj.PropStr2)+'$';
           Result:=ReplaceStr(Result,#13#10,'$');
         end;
    101: Result:=CardToSys26(BackpackID   );
    103: begin
           GetCont(0);
           Result:=IntToStr(ContSizeX);
         end;
    104: begin
           GetCont(0);
           Result:=IntToStr(ContSizeY);
         end;
    105: Result:=CardToSys26(CharType     );
    106: begin
           GetCont(0);
           Result:=IntToStr(ContHP);
         end;
    // Port additions (ScanBuffs). Only the count is a plain number; the rest describe the
    // selected buff and read N/A when there is none (or, for the texts, when the client has none).
    108: begin
           BuffRefresh;
           Result:=IntToStr(BuffCnt);
         end;
    109: begin
           BuffRefresh;
           Result:=IntToStr(BuffRes.ID);
           VarRes:=BuffValid;
         end;
    110: begin
           BuffRefresh;
           Result:=IntToStr(BuffRes.Cliloc);
           VarRes:=BuffValid;
         end;
    111: begin
           BuffRefresh;
           Result:=UScore(BuffRes.Name);
           VarRes:=BuffValid and (BuffRes.Name<>'');
         end;
    112: begin
           BuffRefresh;
           Result:=UScore(BuffRes.Desc);
           VarRes:=BuffValid and (BuffRes.Desc<>'');
         end;
    114: begin
           // #true (-1) = the buff bar window is open, #false (0) = closed, so scripts can compare
           // it with #true/#false (N/A: no readable buff bar on this client)
           if BuffBarOpen then Result:='-1' else Result:='0';
           VarRes:=BuffAvailable;
         end;
    113: begin
           BuffRefresh;
           Result:=IntToStr(BuffTimeNow);   // read live, so a variable tree sees it count down
           VarRes:=BuffValid;
         end;
    // Port additions (mount and equip layer). The mount's ID and type are N/A when the character
    // rides nothing; #FindLayer is N/A unless the item FindItem selected is worn (layer 0 is no
    // layer: a zeroed ItemRes, nothing selected).
    125: if CharMount(MID,MType) then Result:=CardToSys26(MID) else VarRes:=False;
    126: if CharMount(MID,MType) then Result:=CardToSys26(MType) else VarRes:=False;
    127: if ItemRes.ItemLayer>0 then Result:=IntToStr(ItemRes.ItemLayer) else VarRes:=False;
    // Port additions (SCANGUMPS). The count is a plain number; the rest describe the selected gump
    // of the snapshot and read N/A when there is none or the value is not there (EuoGumps.pas).
    131: Result:=IntToStr(GumpCnt);
    132: VarRes:=GumpFieldText(GumpRes,GumpValid,gfName  ,Result);
    133: VarRes:=GumpFieldText(GumpRes,GumpValid,gfKind  ,Result);
    134: VarRes:=GumpFieldText(GumpRes,GumpValid,gfPosX  ,Result);
    135: VarRes:=GumpFieldText(GumpRes,GumpValid,gfPosY  ,Result);
    136: VarRes:=GumpFieldText(GumpRes,GumpValid,gfSizeX ,Result);
    137: VarRes:=GumpFieldText(GumpRes,GumpValid,gfSizeY ,Result);
    138: VarRes:=GumpFieldText(GumpRes,GumpValid,gfArt   ,Result);
    139: VarRes:=GumpFieldText(GumpRes,GumpValid,gfMin   ,Result);
    140: VarRes:=GumpFieldText(GumpRes,GumpValid,gfObjID ,Result);
    141: VarRes:=GumpFieldText(GumpRes,GumpValid,gfSerial,Result);
    142: VarRes:=GumpFieldText(GumpRes,GumpValid,gfTypeID,Result);
    // Port addition (SCANPROPS): the current item's text from the last ScanProps, N/A when it wasn't
    // scanned. Stored as #Property is read (one byte per letter), so it comes in as UTF-8 the same way.
    152: if Self.FProps.TryGetValue(ItemRes.ItemID,PropTxt) then Result:=Latin1ToUtf8(PropTxt)
         else VarRes:=False;
    // Port addition (PROP): already UTF-8 (EuoPropLines converts the client's texts).
    153: Result:=            PropRes       ;
    502: Result:=IntToStr   (LShard       );
    503: Result:=IntToStr   (ContPosX     );
    504: Result:=IntToStr   (ContPosY     );
    505: Result:=IntToStr   (NextCPosX    );
    506: Result:=IntToStr   (NextCPosY    );
    507: Result:=IntToStr   (Byte(TargCurs));
    508: Result:=IntToStr   (CliXRes      );
    509: Result:=IntToStr   (CliYRes      );
    510: Result:=IntToStr   (CliLeft      );
    511: Result:=IntToStr   (CliTop       );
    512: Result:=IntToStr   (LSpell       );
    513: Result:=IntToStr   (LSkill       );
    514: Result:=IntToStr   (LTargetKind  );
    515: Result:=IntToStr   (LTargetTile  );
    516: Result:=IntToStr   (LTargetX     );
    517: Result:=IntToStr   (LTargetY     );
    518: Result:=IntToStr   (LTargetZ     );
    519: Result:=CardToSys26(LTargetID    );
    520: Result:=CardToSys26(LHandID      );
    521: Result:=CardToSys26(RHandID      );
    522: Result:=CardToSys26(LObjectID    );
    523: Result:=IntToStr   (FindInd      );
    524: Result:=IntToStr(FindModX)+'_'+IntToStr(FindModY);
    531: Result:=IntToStr   (SysMsgCol    );
    532: Result:=StdCmd.GetCliTitle(UOSel.HWnd);   // port change: the Unicode title, as UTF-8
    533: begin
           BuffRefresh;
           Result:=IntToStr(BuffPos);
           VarRes:=not BuffGone;        // the selected buff left the bar: no selection any more
         end;
    534: Result:=IntToStr(GumpPos);   // port addition (SCANGUMPS)
  end;
  if UOVar.VarRes=False then Result:='N/A';

  Leave:
  CS.EndWrite;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.SetVar(Name, Value : String);
var
  Cnt     : Integer;
  iBuf    : Integer;
  i       : Int64;
  c       : Cardinal;
  ConvRes : Boolean;
label Leave;
begin
  CS.BeginWrite;
  i:=0;
  c:=0;

  if Copy(Name,1,1)<>'#' then
  begin
    Vars.SetVar(Name,Value);
    Goto Leave;
  end;

  Name:=UpperCase(Name);
  Delete(Name,1,1);

  // Port: was a scan of VarNamesRW, upper-casing every entry. SpeedVar (GetVar's index) holds the
  // same names upper-cased, the writable ones at 500 and up; the two lists share no name.
  if not FindSortedPos(SpeedVar,Name,Cnt) then Goto Leave;
  iBuf:=Integer(PtrInt(SpeedVar.Objects[Cnt]));
  if iBuf<500 then Goto Leave;   // a read-only variable

  case iBuf of
    500..518,523,529,531,533,534 :
      begin
        i:=SToI64Def(Value,0,ConvRes);
        if not ConvRes then Goto Leave;
      end;
    519..522 :
      begin
        c:=Sys26ToCard(Value,ConvRes);
        //if not ConvRes then Goto Leave;
      end;
  end;

  with UOVar,UOCmd do
  case iBuf of
    500: SCntBase:=GetTickCount div 1000 - i;
    501: SCnt2Base:=GetTickCount div 100 - i;
    502: LShard     :=i;
    503: ContPosX   :=i;
    504: ContPosY   :=i;
    505: NextCPosX  :=i;
    506: NextCPosY  :=i;
    507: TargCurs   :=Boolean(i);
    508: CliXRes    :=i;
    509: CliYRes    :=i;
    510: CliLeft    :=i;
    511: CliTop     :=i;
    512: LSpell     :=i;
    513: LSkill     :=i;
    514: LTargetKind:=i;
    515: LTargetTile:=i;
    516: LTargetX   :=i;
    517: LTargetY   :=i;
    518: LTargetZ   :=i;
    519: LTargetID  :=c;
    520: LHandID    :=c;
    521: RHandID    :=c;
    522: LObjectID  :=c;
    523: begin
           FindInd:=i;
           GetItem(FindInd-1);
         end;
    524: begin
           c:=Pos('_',Value);
           FindModX:=StrToIntDef(Copy(Value,1,c-1),0);
           FindModY:=StrToIntDef(Copy(Value,c+1,99),0);
         end;
    525: _Result    :=Value;
    526: StrRes     :=Value;
    527: if FMenuLogic=mlMenu16 then Menu16.SetMenuButton(Value)
         else MenuObj.MenuButton:=Value;
    528: if FMenuLogic=mlMenu16 then Menu16.MenuRes:=Value
         else MenuObj.MenuRes:=Value;
    529: if i>0 then
           LPC      :=i;
    530: CommObj.SendHeader:=Value;
    531: SysMsgCol:=i;
    532: StdCmd.SetCliTitle(UOSel.HWnd,Value);   // port change: UTF-8 text, Unicode title
    533: begin
           BuffSelect(i);
         end;
    534: GumpSelect(i);   // port addition (SCANGUMPS)
  end;

  Leave:
  CS.EndWrite;
end;

////////////////////////////////////////////////////////////////////////////////
function TEuoInterpreter.GetVarDump : String;
var
  Cnt  : Integer;
  List : TStringList;
begin
  CS.BeginWrite;

  List:=TStringList.Create;
  Result:='';

  for Cnt:=0 to SpeedVar.Count-1 do
    Result:=Result+'#'+SpeedVar[Cnt]+': '+GetVar('#'+SpeedVar[Cnt])+#13#10;

  List.Text:=Vars.UserVars.ListVars('');
  for Cnt:=0 to List.Count-1 do
    Result:=Result+List[Cnt]+': '+Vars.UserVars.GetVar(List[Cnt])+#13#10;

  List.Text:=Vars.NSLocal.ListVars('!');
  for Cnt:=0 to List.Count-1 do
    Result:=Result+'!L~'+List[Cnt]+': '+Vars.NSLocal.GetVar('!'+List[Cnt])+#13#10;

  List.Text:=Vars.NSGlobal.ListVars('!');
  for Cnt:=0 to List.Count-1 do
    Result:=Result+'!G~'+List[Cnt]+': '+Vars.NSGlobal.GetVar(List[Cnt])+#13#10;

  // Port addition (LIST): each list on a line of its own, its values separated by ' | '.
  List.Clear;
  FLists.Names(List);
  for Cnt:=0 to List.Count-1 do
    Result:=Result+'list '+List[Cnt]+' ('+IntToStr(FLists.Count(List[Cnt]))+'): '+
      FLists.Join(List[Cnt],' | ')+#13#10;

  Delete(Result,Length(Result)-1,2);
  List.Free;

  CS.EndWrite;
end;

////////////////////////////////////////////////////////////////////////////////
/// Interpreter ////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////

procedure TEuoInterpreter.Interpret;
begin
  ResInt:=RES_OK;
  if ParList.Count=0 then Exit;

  CmdRegistry.Dispatch(ParList[0].StrU, UOSel.Nr>0);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.InterpretUO;
begin
  // Kept as a thin, separately-callable pass-through matching the original's
  // public method shape; the merged registry means Interpret's single
  // CmdRegistry.Dispatch call already covers both Cmd1 and Cmd2 -- this method
  // is not itself on the dispatch path any more but is kept so nothing external
  // that might call it directly breaks.
  CmdRegistry.Dispatch(ParList[0].StrU, UOSel.Nr>0);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.RegisterCommands;
begin
  // Cmd1 -- client-independent. StopCD/PlayCD registered with an explicit no-op
  // (see unit header comment); their handlers below do nothing on purpose.
  CmdRegistry.Register('Pause',PauseProc);
  CmdRegistry.Register('Halt',HaltProc);
  CmdRegistry.Register('Stop',HaltProc);        // exact original: Stop is a synonym for Halt
  CmdRegistry.Register('Wait',WaitProc);
  CmdRegistry.Register('StopCD',StopCDProc);
  CmdRegistry.Register('PlayCD',PlayCDProc);
  CmdRegistry.Register('Set',SetProc);
  CmdRegistry.Register('If',IfProc);
  CmdRegistry.Register('Else',ElseProc);
  CmdRegistry.Register('GoTo',GoToProc);
  CmdRegistry.Register('OnHotkey',OnHotkeyProc);
  CmdRegistry.Register('Shutdown',ShutdownProc);
  CmdRegistry.Register('Execute',ExecuteProc);
  CmdRegistry.Register('Display',DisplayProc);
  CmdRegistry.Register('DeleteVar',DeleteVarProc);
  CmdRegistry.Register('Sleep',SleepProc);
  CmdRegistry.Register('Terminate',TerminateProc);
  CmdRegistry.Register('UOXL',UOXLProc);
  CmdRegistry.Register('Sound',SoundProc);
  CmdRegistry.Register('Str',StrProc);
  CmdRegistry.Register('NameSpace',NameSpaceProc);
  CmdRegistry.Register('Menu',MenuProc);
  CmdRegistry.Register('Return',ReturnProc);
  CmdRegistry.Register('GoSub',GoSubProc);
  CmdRegistry.Register('Sub',SubProc);
  CmdRegistry.Register('Call',CallProc);
  CmdRegistry.Register('Exit',ExitProc);
  CmdRegistry.Register('For',ForProc);
  CmdRegistry.Register('Send',SendProc);
  CmdRegistry.Register('While',WhileProc);
  CmdRegistry.Register('Until',UntilProc);
  CmdRegistry.Register('Break',ContinueBreakProc);
  CmdRegistry.Register('Continue',ContinueBreakProc);
  CmdRegistry.Register('LinesPerCycle',LinesPerCycleProc);
  CmdRegistry.Register('Sql',SqlProc);   // port addition
  CmdRegistry.Register('Path',PathProc); // port addition; checks for a client itself
  CmdRegistry.Register('WaitFor',WaitForProc); // port addition
  CmdRegistry.Register('Log',LogProc);         // port addition
  CmdRegistry.Register('LogFile',LogFileProc); // port addition
  CmdRegistry.Register('Timer',TimerProc);     // port addition
  CmdRegistry.Register('List',ListProc);       // port addition
  CmdRegistry.Register('Gump',GumpProc);       // port addition; GUMP GENERIC READ checks for a client itself

  // Cmd2 -- client-dependent (RequiresClient=True).
  CmdRegistry.Register('Key',KeyProc,True);
  CmdRegistry.Register('Click',ClickProc,True);
  CmdRegistry.Register('Move',MoveProc,True);
  CmdRegistry.Register('Msg',MsgProc,True);
  CmdRegistry.Register('SavePix',SavePixProc,True);
  CmdRegistry.Register('CmpPix',CmpPixProc,True);
  CmdRegistry.Register('Target',TargetProc,True);
  CmdRegistry.Register('ContPos',ContPosProc,True);
  CmdRegistry.Register('ChooseSkill',ChooseSkillProc,True);
  CmdRegistry.Register('NextCPos',NextCPosProc,True);
  CmdRegistry.Register('ScanJournal',ScanJournalProc,True);
  CmdRegistry.Register('FindJournal',FindJournalProc,True);   // port addition
  CmdRegistry.Register('MoveItem',MoveItemProc,True);         // port addition
  CmdRegistry.Register('ScanBuffs',ScanBuffsProc,True);   // port addition
  CmdRegistry.Register('ScanGumps',ScanGumpsProc,True);   // port addition
  CmdRegistry.Register('ScanProps',ScanPropsProc,True);   // port addition
  CmdRegistry.Register('Prop',PropProc,True);             // port addition
  CmdRegistry.Register('DeleteJournal',DeleteJournalProc,True);
  CmdRegistry.Register('HideItem',HideItemProc,True);
  CmdRegistry.Register('SetUOTitle',SetUOTitleProc,True);
  CmdRegistry.Register('FindItem',FindItemProc,True);
  CmdRegistry.Register('IgnoreItem',IgnoreItemProc,True);
  CmdRegistry.Register('GetShopInfo',GetShopInfoProc,True);
  CmdRegistry.Register('SetShopItem',SetShopItemProc,True);
  CmdRegistry.Register('Tile',TileProc,True);
  CmdRegistry.Register('Event',EventProc,True);
  CmdRegistry.Register('ExEvent',ExEventProc,True);
  CmdRegistry.Register('GetUOTitle',GetUOTitleProc,True);
  CmdRegistry.Register('IgnoreCont',IgnoreContProc,True);
end;

////////////////////////////////////////////////////////////////////////////////
/// Cmd1 Procs /////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////

procedure TEuoInterpreter.PauseProc; begin ResInt:=RES_PAUSE; end;
procedure TEuoInterpreter.HaltProc; begin ResInt:=RES_STOP; end;
procedure TEuoInterpreter.StopCDProc; begin end;   // recognized, deliberately no-op -- see header comment
procedure TEuoInterpreter.PlayCDProc; begin end;   // recognized, deliberately no-op -- see header comment

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.ExecuteProc;
var
  sBuf : String;
begin
  if ParList.Count<2 then Exit;
  sBuf:=ParList[1].Str;
  StdCmd.Execute(sBuf,GetParStr(2),True);
  StdCmd.Wait(40*50,0);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.ShutdownProc;
var
  Force : Boolean;
begin
  Force:=False;
  if ParList.Count>1 then
    Force:=ParList[1].StrU='FORCE';
  StdCmd.Shutdown(Force);
  StdCmd.Wait(40*50,0);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.WaitProc;
var
  D1,D2 : Cardinal;
begin
  if ParList.Count<2 then Exit;
  D1:=0;
  D2:=0;

  repeat
    D1:=ParseTicksOrSeconds(ParList[1],0);

    if ParList.Count<3 then Break;
    D2:=ParseTicksOrSeconds(ParList[2],0);
  until True;

  StdCmd.Wait(D1*50,D2*50);
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition. Timer {START|ELAPSED|LEFT|DUE|STOP} {name} [duration]: the run's named timers
// (EuoTimers.pas), each answer in #TimerRes. START's duration is a time as WAIT reads it (ticks, or
// seconds with S), 0 when it is missing or can't be read: due at once. A missing name or another word
// gives N/A and changes nothing.
procedure TEuoInterpreter.TimerProc;
var
  Sub  : String;
  Name : String;
  Ms   : QWord;
  Due  : QWord;
begin
  TimerRes:='N/A';
  if ParList.Count<3 then Exit;
  Sub:=ParList[1].StrU;
  Name:=ParList[2].Str;
  if Sub='START' then
  begin
    Due:=0;
    if ParList.Count>3 then Due:=QWord(ParseTicksOrSeconds(ParList[3],0))*50;
    FTimers.Start(Name,Due);
    TimerRes:='-1';
  end
  else if Sub='ELAPSED' then
  begin
    if FTimers.Elapsed(Name,Ms) then TimerRes:=IntToStr(Ms);
  end
  else if Sub='LEFT' then TimerRes:=IntToStr(FTimers.Left(Name))
  else if Sub='DUE' then
  begin
    if FTimers.Due(Name) then TimerRes:='-1' else TimerRes:='0';
  end
  else if Sub='STOP' then
  begin
    if FTimers.Stop(Name) then TimerRes:='-1' else TimerRes:='0';
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition (LIST TOMENU / FROMMENU): the part that touches MENU controls, run on the main thread
// (see MenuProc for why) through the running MENU logic's own methods. A helper object rather than
// interpreter fields, so TEuoInterpreter's layout stays as it is. Done: the name belongs to a list box,
// combo box or memo, and the line did its work; otherwise nothing was touched.
type
  TListMenuJob = class(TObject)
  public
    Menu15 : TMenuObj;
    Menu16 : TMenu16;        // nil under the 1.5 logic
    Ctrl   : String;
    ToMenu : Boolean;
    Values : TStringList;    // TOMENU: the list's values; FROMMENU: the control's entries
    Done   : Boolean;
    constructor Create;
    destructor  Destroy; override;
    procedure   Run;
  end;

constructor TListMenuJob.Create;
begin
  inherited Create;
  Values:=TStringList.Create;
end;

destructor TListMenuJob.Destroy;
begin
  Values.Free;
  inherited;
end;

procedure TListMenuJob.Run;
var
  i : Integer;
begin
  if Menu16<>nil then
  begin
    if not ToMenu then
    begin
      Done:=Menu16.ReadEntries(Ctrl,Values);
      Exit;
    end;
    Done:=Menu16.HasEntries(Ctrl);
    if not Done then Exit;
    Menu16.ComboListClear(Ctrl);
    for i:=0 to Values.Count-1 do Menu16.ComboListAdd(Ctrl,Values[i]);
    Menu16.MemoFill(Ctrl,Values);
  end
  else begin
    if not ToMenu then
    begin
      Done:=Menu15.ReadEntries(Ctrl,Values);
      Exit;
    end;
    Done:=Menu15.HasEntries(Ctrl);
    if not Done then Exit;
    Menu15.BurstBegin;   // as MenuProcSync does for MENU LIST ADD / CLEAR
    Menu15.ComboListClear(Ctrl);
    for i:=0 to Values.Count-1 do Menu15.ComboListAdd(Ctrl,Values[i]);
    // MENU LIST SELECT 0: a list box whose window is not made yet (the menu not shown) keeps its
    // selection through ComboListClear; TMenu16.ComboListClear already clears it.
    Menu15.ComboListSelect(Ctrl,0);
    Menu15.MemoFill(Ctrl,Values);
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition. List {sub} {list} ...: the run's named lists (EuoLists.pas), each answer in #ListRes (the
// reference is the site's commands/list.md). A line that changes a list answers with its count afterwards;
// a missing name, an unknown word, a bad index or a missing value gives N/A and changes nothing. Every word
// after the name is one value (ADD, INSERT). The separator of SPLIT and JOIN is their last word, so a last
// ',' or '.' reaches them unglued (GlueWords leaves a last word alone). TOMENU and FROMMENU hop to the main
// thread as MenuProc does; the values are copied while CS is held, because the editor may change a list
// while it is released. A name that is no list box, combo box or memo gives N/A.
procedure TEuoInterpreter.ListProc;
var
  Sub   : String;
  Name  : String;
  Opt   : String;
  Value : String;
  N, i  : Integer;
  Last  : Integer;
  Mode  : TEuoListSort;
  Down  : Boolean;
  Keep  : Boolean;
  Src   : TStringList;
  Job   : TListMenuJob;

  // Word W as a position: a whole number from 1 up.
  function ListIndex(W : Integer; out I : Integer) : Boolean;
  begin
    Result:=ParList[W].IntValid and (ParList[W].Int>=1) and (ParList[W].Int<=High(Integer));
    if Result then I:=ParList[W].Int else I:=0;
  end;

begin
  ListRes:='N/A';
  if ParList.Count<3 then Exit;
  Sub:=ParList[1].StrU;
  Name:=ParList[2].Str;
  N:=0;
  if Sub='COUNT' then ListRes:=IntToStr(FLists.Count(Name))
  else if Sub='CLEAR' then
  begin
    FLists.Forget(Name);
    ListRes:='0';
  end
  else if Sub='JOIN' then
  begin
    if ParList.Count>3 then ListRes:=FLists.Join(Name,ParList[3].Str)
    else ListRes:=FLists.Join(Name,'');
  end
  else if Sub='SORT' then
  begin
    Mode:=lsAuto;
    Down:=False;
    for i:=3 to ParList.Count-1 do
    begin
      Opt:=ParList[i].StrU;
      if Opt='TEXT' then Mode:=lsText
      else if Opt='NUMBER' then Mode:=lsNumber
      else if Opt='DOWN' then Down:=True
      else Exit;
    end;
    ListRes:=IntToStr(FLists.Sort(Name,Mode,Down));
  end
  else if ParList.Count<4 then Exit
  else if Sub='ADD' then
  begin
    for i:=3 to ParList.Count-1 do N:=FLists.Add(Name,ParList[i].Str);
    ListRes:=IntToStr(N);
  end
  else if Sub='GET' then
  begin
    if ListIndex(3,N) and FLists.Get(Name,N,Value) then ListRes:=Value;
  end
  else if Sub='DELETE' then
  begin
    if ListIndex(3,N) and FLists.Delete(Name,N) then ListRes:=IntToStr(FLists.Count(Name));
  end
  else if (Sub='INDEXOF') or (Sub='FIND') then
  begin
    N:=1;
    if ParList.Count>4 then
      if not ListIndex(4,N) then Exit;
    if Sub='INDEXOF' then ListRes:=IntToStr(FLists.IndexOf(Name,ParList[3].Str,N))
    else ListRes:=IntToStr(FLists.FindText(Name,ParList[3].Str,N));
  end
  else if Sub='CLONE' then ListRes:=IntToStr(FLists.Clone(Name,ParList[3].Str))
  else if (Sub='TOMENU') or (Sub='FROMMENU') then
  begin
    if ParList.Count<>4 then Exit;
    Job:=TListMenuJob.Create;
    try
      Job.Menu15:=MenuObj;
      if FMenuLogic=mlMenu16 then Job.Menu16:=Menu16;
      Job.Ctrl:=ParList[3].Str;
      Job.ToMenu:=Sub='TOMENU';
      if Job.ToMenu then FLists.Values(Name,Job.Values);
      CS.EndWrite;
      try
        TThread.Synchronize(TThread.CurrentThread,Job.Run);
      finally
        CS.BeginWrite;
      end;
      if not Job.Done then Exit;
      if not Job.ToMenu then FLists.SetValues(Name,Job.Values);
      ListRes:=IntToStr(Job.Values.Count);
    finally
      Job.Free;
    end;
  end
  else if (Sub='MERGE') or (Sub='INTERSECT') then
  begin
    Last:=ParList.Count-1;
    Keep:=(Sub='MERGE') and (ParList[Last].StrU='KEEPDUPLICATES');
    if Keep then Dec(Last);
    if Last<3 then Exit;
    Src:=TStringList.Create;
    try
      for i:=3 to Last do Src.Add(ParList[i].Str);
      if Sub='MERGE' then ListRes:=IntToStr(FLists.Merge(Name,Src,Keep))
      else ListRes:=IntToStr(FLists.Intersect(Name,Src));
    finally
      Src.Free;
    end;
  end
  else if ParList.Count<5 then Exit
  else if Sub='INSERT' then
  begin
    if not ListIndex(3,N) or (N>FLists.Count(Name)+1) then Exit;
    for i:=4 to ParList.Count-1 do FLists.Insert(Name,N+i-4,ParList[i].Str);
    ListRes:=IntToStr(FLists.Count(Name));
  end
  else if Sub='SET' then
  begin
    if ListIndex(3,N) and FLists.SetValue(Name,N,ParList[4].Str) then ListRes:=IntToStr(FLists.Count(Name));
  end
  else if ParList.Count<>5 then Exit
  else if Sub='SPLIT' then
  begin
    N:=FLists.Split(Name,ParList[3].Str,ParList[4].Str);
    if N>=0 then ListRes:=IntToStr(N);
  end
  else if Sub='SUBTRACT' then ListRes:=IntToStr(FLists.Subtract(Name,ParList[3].Str,ParList[4].Str));
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition. WaitFor {condition} [timeout]: polls the condition every tick until it is true
// (#WaitRes -1) or the timeout passes (#WaitRes 0). The condition is IF's: Eval(1) collapses it to
// one word, leaving the timeout as word 2, where IF has its line count. Eval is destructive and
// variables are substituted by ParseLine, so each poll parses the line again. Time held by Pause
// does not count (DelayCountPause, as for the walker); the clock is read, not counted in calls to
// Delay, because each call takes up to a GetTickCount step longer than asked. Stop leaves
// #WaitRes as it was.
procedure TEuoInterpreter.WaitForProc;
var
  Ticks    : Cardinal;
  Start    : QWord;
  PausedMs : QWord;
  Line     : Integer;
begin
  if ParList.Count<2 then Exit;
  Eval(1);

  Ticks:=40;
  if ParList.Count>2 then
    Ticks:=ParseTicksOrSeconds(ParList[2],40);

  Start:=GetTickCount64;
  PausedMs:=0;
  repeat
    if ParList[1].Int=-1 then
    begin
      WaitRes:='-1';
      Exit;
    end;
    if GetTickCount64-Start-PausedMs>=QWord(Ticks)*50 then
    begin
      WaitRes:='0';
      Exit;
    end;

    if not DelayCountPause(50,PausedMs) then Exit;

    Line:=NextLine;
    NextLine:=CurLine;
    ParseLine(ParList);
    NextLine:=Line;
    Eval(1);
  until False;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.SoundProc;
begin
  StdCmd.SoundProc(GetParStr(1));
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.TerminateProc;
begin
  if ParList.Count<2 then Exit;
  if ParList[1].StrU='EUO' then
    ResInt:=RES_CLOSE;
  if ParList[1].StrU='UO' then
  begin
    UOCmd.CloseClient;
    StdCmd.Wait(20*50,0);
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.SleepProc;
begin
  if ParList.Count>1 then
    if ParList[1].CardValid then
      StdCmd.Wait(ParList[1].Int,0);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.GetUOTitleProc;
begin
  StrRes:=StdCmd.GetCliTitle(UOSel.HWnd);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.SetUOTitleProc;
begin
  if ParList.Count>1 then
    StdCmd.SetCliTitle(UOSel.HWnd,GetParStr(1));
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.DisplayProc;
var
  Cnt  : Integer;
  sBuf : String;
begin
  if ParList.Count<2 then Exit;

  Cnt:=1;
  sBuf:='OK';
  if ParList.Count>2 then
  begin
    if ParList[1].StrU='OK' then Cnt:=2;
    if ParList[1].StrU='OKCANCEL' then Cnt:=2;
    if ParList[1].StrU='YESNO' then Cnt:=2;
    if ParList[1].StrU='YESNOCANCEL' then Cnt:=2;
  end;
  if Cnt=2 then sBuf:=ParList[1].StrU;

  CS.EndWrite;
  try
    StdCmd.Display(UOSel.HWnd,GetParStr(Cnt),sBuf);
  finally
    CS.BeginWrite;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.LinesPerCycleProc;
begin
  if ParList.Count>1 then SetVar('#LPC',ParList[1].StrU);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.ContinueBreakProc;
var
  Cnt  : Integer;
  Cnt2 : Integer;
  Cnt3 : Integer;
  sBuf : String;
begin
  Cnt2:=1;
  Cnt:=NextLine;
  repeat
    if Cnt>=ScrList.Scr.Count then Exit;
    sBuf:=GetCmd(Cnt);

    if Length(sBuf) in [1,5,6] then
    begin
      if sBuf='}' then Dec(Cnt2)
      else if sBuf='{' then Inc(Cnt2)
      else if sBuf='UNTIL' then Dec(Cnt2)
      else if sBuf='REPEAT' then Inc(Cnt2);
    end;

    if Cnt2<1 then
    begin
      Inc(Cnt2);
      if sBuf='UNTIL' then Break;
      FindSortedPos(ScrList.Info,IntToStr(Cnt)+' ',Cnt3);
      if Cnt3<ScrList.Info.Count then
        if Integer(ScrList.Info.Objects[Cnt3])=Cnt then Break;
    end;

    Inc(Cnt);
  until False;

  if ParList[0].StrU='BREAK' then Inc(Cnt);
  NextLine:=Cnt;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.UntilProc;
var
  Cnt  : Integer;
  Cnt2 : Integer;
  sBuf : String;
begin
  if ParList.Count<2 then Exit;
  Eval(1);
  if ParList[1].Int=-1 then Exit;

  Cnt2:=1;
  Cnt:=NextLine-2;
  while Cnt>=0 do
  begin
    sBuf:=GetCmd(Cnt);
    if sBuf='UNTIL' then Inc(Cnt2);
    if sBuf='REPEAT' then Dec(Cnt2);
    if Cnt2<1 then Break;
    Dec(Cnt);
  end;

  if Cnt>=0 then NextLine:=Cnt+1;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.WhileProc;
var
  Cnt  : Integer;
  Cnt2 : Integer;
begin
  if ParList.Count<2 then Exit;
  Cnt:=NextLine-1+ScanForBlock;

  Eval(1);
  if ParList[1].Int<>-1 then
  begin
    NextLine:=Cnt+1;
    Exit;
  end;

  FindSortedPos(ScrList.Info,IntToStr(Cnt)+' ',Cnt2);
  if Cnt2<ScrList.Info.Count then
    if Integer(ScrList.Info.Objects[Cnt2])=Cnt then
      ScrList.Info.Delete(Cnt2);

  ScrList.Info.InsertObject(Cnt2,IntToStr(Cnt)+' WHILE '+IntToStr(NextLine-1),Pointer(Cnt));
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.SendProc;
var
  Cnt  : Integer;
  Port : Cardinal;
begin
  // Port addition: a first word without HTTPPOST is one of the new forms (SendHttpProc) or, as any
  // such word was before, nothing. From here on the original form is untouched.
  if (ParList.Count>1) and (Pos('HTTPPOST',ParList[1].StrU)<1) then
  begin
    SendHttpProc;
    Exit;
  end;

  if ParList.Count<4 then Exit;
  Cnt:=Pos('HTTPPOST',ParList[1].StrU);
  if Cnt<1 then Exit;
  Port:=SToI64Def(Copy(ParList[1].Str,Cnt+8,9),80);

  CommObj.HTTPPost(ParList[2].Str,ParList[3].Str,GetParStr(4),Port);
  while CommObj.Stat<>Done do
    if not Delay(1) then Exit;

  if Copy(ParList[1].StrU,1,Cnt-1)='DEBUG' then
  begin
    MessageBox(0,PChar(CommObj.SentHeader),'Send - Outgoing Packet',0);
    MessageBox(0,PChar(CommObj.StrRes),'Send - Incoming Packet',0);
  end;

  CommObj.CropHeader;
  if CommObj.StrRes='' then Exit;
  ScrList.AddCall(NextLine,'send');
  ScrList.Scr.Text:=CommObj.StrRes;
  NextLine:=0;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition: the new SEND forms, through WinHTTP (EuoHttp.pas). The reply is never run.
//   GET {url}   POST {url} {data}   PUT {url} {data}   DELETE {url} [data]   DOWNLOAD {url} {file}
// Data is the rest of the line, taken as the original form takes its own (GetParStr). #SendHeader
// applies, with EuoHttp's rules. The file is resolved as LOGFILE's are (ResolveScriptPath: #CurPath,
// ConfineFiles). Every line of one of these forms sets #SendRes, #SendCode and #SendReply; another word
// does nothing, as before. The request runs on a thread of its own and the script waits through Delay,
// with CS released, so Stop and Pause work and the GUI keeps reading variables; Stop cancels the
// request and leaves the three variables as they were, as WAITFOR leaves #WaitRes.
procedure TEuoInterpreter.SendHttpProc;
var
  Sub  : String;
  Req  : TEuoHttpRequest;
  Res  : TEuoHttpResult;
  Err  : String;
  Full : String;
  Job  : IEuoHttpJob;
begin
  Sub:=ParList[1].StrU;
  if (Sub<>'GET') and (Sub<>'POST') and (Sub<>'PUT') and (Sub<>'DELETE') and (Sub<>'DOWNLOAD') then Exit;

  Err:='';
  Req.Method:=Sub;
  Req.Url:='';
  if ParList.Count>2 then Req.Url:=ParList[2].Str;
  Req.Headers:=CommObj.SendHeader;
  Req.Body:='';
  Req.SaveTo:='';
  Req.Timeout:=0;
  if Req.Url='' then Err:='no url given: send '+LowerCase(Sub)+' {url}'
  else if Sub='DOWNLOAD' then
  begin
    Req.Method:='GET';
    if ParList.Count<4 then Err:='no file given: send download {url} {file}'
    else if ParList.Count>4 then Err:='download takes one file name: glue a name that has spaces with ,'
    else
    begin
      Err:=ResolveScriptPath(Logger.BaseDir,ParList[3].Str,Logger.ConfineFiles,Full);
      Req.SaveTo:=Full;
    end;
  end
  else if Sub='GET' then
  begin
    if ParList.Count>3 then Err:='get takes only a url: put the data in its query (?name=value)';
  end
  else Req.Body:=GetParStr(3);

  if Err<>'' then
  begin
    SendRes:=Err;
    SendCode:='0';
    SendReply:='';
    Exit;
  end;

  Job:=StartEuoHttp(Req);
  while not Job.Done do
    if not Delay(1) then
    begin
      Job.Cancel;   // the job's thread ends on its own; nothing waits for it
      Exit;
    end;
  Res:=Job.Outcome;
  SendRes:=Res.Res;
  SendCode:=IntToStr(Res.Code);
  SendReply:=Res.Reply;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.ForProc;
var
  Cnt  : Integer;
  Cnt2 : Integer;
  sBuf : String;
begin
  if ParList.Count<4 then Exit;
  if not IsVar(ParList[1].Str) then Exit;
  if not ParList[2].IntValid then Exit;
  if not ParList[3].IntValid then Exit;

  Cnt:=NextLine-1+ScanForBlock;
  SetVar(ParList[1].Str,ParList[2].Str);

  sBuf:='+';
  if ParList[2].Int>ParList[3].Int then sBuf:='-';

  FindSortedPos(ScrList.Info,IntToStr(Cnt)+' ',Cnt2);
  if Cnt2<ScrList.Info.Count then
    if Integer(ScrList.Info.Objects[Cnt2])=Cnt then
      ScrList.Info.Delete(Cnt2);

  ScrList.Info.InsertObject(Cnt2,IntToStr(Cnt)+' FOR '+ParList[1].Str+' '+
    ParList[3].Str+' '+sBuf+' '+IntToStr(NextLine),Pointer(Cnt));
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.ExitProc;
begin
  if ScrList.CallLevel>0 then
  begin
    NextLine:=ScrList.DelCall;
  end
  else begin
    NextLine:=0;
    Inc(Restarts);   // port addition: counted for the host, the restart is the original's
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.CallProc;
var
  Cnt   : Integer;
  sBuf  : String;
begin
  if ParList.Count<2 then Exit;

  // Port: the original's lookup (a relative name from #CurPath, then .txt and .euo) is
  // ResolveCallFile, which the MENU logic choice uses too; '' when there is no such file.
  sBuf:=ResolveCallFile(ParList[1].Str);
  if sBuf='' then Exit;

  ScrList.AddCall(NextLine,sBuf);
  ScrList.Scr.LoadFromFile(sBuf);
  // Port addition (EuoTextEncoding): a file that is not UTF-8 is read as Windows-1252, as the
  // editor reads it, so its literals match the script's other texts.
  if not IsAsciiText(ScrList.Scr.Text) then
    ScrList.Scr.Text:=ScriptTextToUtf8(ScrList.Scr.Text);
  NextLine:=0;

  SetVar('%0',IntToStr(ParList.Count-2));
  for Cnt:=1 to ParList.Count-2 do
    SetVar('%'+IntToStr(Cnt),ParList[Cnt+1].Str);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.SubProc;
var
  Cnt : Integer;
begin
  Cnt:=ScanForBlock;
  if Cnt>1 then
  begin
    NextLine:=NextLine+Cnt;
    Exit;
  end;

  for Cnt:=NextLine to ScrList.Scr.Count-1 do
    if GetCmd(Cnt)='RETURN' then
  begin
    NextLine:=Cnt+1;
    Break;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.GoSubProc;
var
  Cnt  : Integer;
  Cnt2 : Integer;
begin
  if ParList.Count<2 then Exit;

  for Cnt:=ScrList.Scr.Count-1 downto 0 do
    if GetCmd(Cnt)='SUB' then
  begin
    Parameterize(ScrList.Scr[Cnt],Par2);
    if Par2.Count<2 then Continue;
    if UpperCase(Par2[1])<>ParList[1].StrU then Continue;

    ScrList.AddSub(NextLine,Par2[1]);
    NextLine:=Cnt+1;

    SetVar('%0',IntToStr(ParList.Count-2));
    for Cnt2:=1 to ParList.Count-2 do
      SetVar('%'+IntToStr(Cnt2),ParList[Cnt2+1].Str);

    Exit;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.ReturnProc;
begin
  with ScrList do
  begin
    if SubLevel<1 then Exit;
    NextLine:=DelSub;
  end;

  _Result:='N/A';
  if ParList.Count<2 then Exit;
  Eval(1);
  _Result:=ParList[1].Str;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.MenuProc;
begin
  // MenuProc runs on the script's background execution thread (TExeThread --
  // see EuoExecutor.pas), but every MENU subcommand creates or manipulates
  // real LCL controls (TMenuObj/EuoMenu.pas). LCL/Win32 controls have thread
  // affinity: a control's WM_PAINT (and everything else) only gets dispatched
  // by the message loop running on the THREAD THAT CREATED IT, and nothing
  // pumps messages for this background thread. Native win32 controls
  // (Edit/CheckBox) still showed a bare outline because Windows paints a
  // control's initial default chrome synchronously during creation itself,
  // with no message loop involved -- but nothing Canvas-painted (Shape,
  // Label, and this migration's own TEuoMenuButton) ever got a WM_PAINT
  // dispatched at all, so it silently never rendered. Confirmed by a
  // completely EuoMenu.pas-independent minimal test (a bare TForm/TShape/
  // TLabel/TButton/TEdit built the exact same way but created and shown
  // entirely on the main thread) rendering correctly, isolating the bug to
  // this cross-thread control creation rather than anything LCL-fundamental.
  //
  // Fixed by marshaling the actual work onto the main thread via
  // TThread.Synchronize, which blocks this calling thread until the main
  // thread's message loop (which DOES service the synchronize queue --
  // confirmed via win32object.inc/win32callback.inc) has run it -- preserving
  // the "script sees synchronous effects" behavior every MENU command relies
  // on (e.g. MENU GET followed immediately by reading #MenuRes).
  //
  // MENU FONT * is the exception: it only stores the defaults the next
  // *Create will use in plain TMenuObj fields and touches no control, so it
  // runs right here with no thread hop. This is safe because the script thread
  // is blocked for the whole of every Synchronize call above, so the main
  // thread never reads those fields while this thread writes them.
  //
  // Port addition (MENU 1.5/1.6): MENU REFORGE's settings were read from the script
  // text before the run (EuoMenuSelect), so the line itself does nothing. Under the 1.6
  // logic the whole line, MENU FONT included, runs on the main thread in TMenu16.Run.
  // Under the 1.5 logic a 1.6-only line runs exactly as it always did (it matches
  // nothing), and leaves a notice.
  if (ParList.Count>1) and (ParList[1].StrU='REFORGE') then Exit;
  if FMenuLogic=mlMenu16 then
  begin
    CS.EndWrite;
    try
      TThread.Synchronize(TThread.CurrentThread, Menu16ProcSync);
    finally
      CS.BeginWrite;
    end;
    Exit;
  end;
  if (ParList.Count>1) and IsMenu16Only(ParList[1].StrU) then
    NoteMenu16Needed(ParList[1].StrU);

  if (ParList.Count>1) and (ParList[1].StrU='FONT') then
  begin
    MenuFontProc;
    Exit;
  end;

  CS.EndWrite;
  try
    TThread.Synchronize(TThread.CurrentThread, MenuProcSync);
  finally
    CS.BeginWrite;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition (MENU 1.5/1.6): pick the MENU logic for the run that is starting (see
// EuoMenuSelect) and reset it the way that logic resets at a script's start. Switching
// logic between runs first takes down the other logic's windows: the 1.5 window is
// hidden (Hide, not Close, so #MenuButton is left alone) and emptied, the 1.6 object
// is freed. Called by Clear, so it runs on the main thread like MenuObj.Clear always did.
procedure TEuoInterpreter.Menu16ProcSync;
begin
  Menu16.Run(ParList);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.MenuStart;
var
  NewLogic : TMenuLogic;
begin
  NewLogic:=ChooseMenuLogic(ScrList.Scrs[0],ResolveCallFile,FMenuForced);
  FMenuChosen:=ScrList.Scrs[0].Count>0;
  MenuNoticed:=False;
  FMenuNotice:='';

  if NewLogic<>FMenuLogic then
    if FMenuLogic=mlMenu15 then
    begin
      MenuObj.Form.Hide;
      MenuObj.Clear;
    end
    else FreeAndNil(Menu16);
  FMenuLogic:=NewLogic;

  case FMenuLogic of
    mlMenu15: MenuObj.Clear;
    mlMenu16:
      begin
        if Menu16=nil then Menu16:=TMenu16.Create;
        Menu16.ScriptStart;
      end;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// The file a CALL line naming Name loads, or '' when there is none: a relative name is taken
// from #CurPath, then .txt and .euo are tried. The original's lookup, from CallProc, which calls
// this; the "menu reforge includecall" scan uses it too (port addition, MENU 1.5/1.6).
// Port addition (search folders): the lookup is EuoSearchPath.ResolveSearchName, which does the
// original's first, character for character, and only then searches the folders.
function TEuoInterpreter.ResolveCallFile(const Name : String) : String;
begin
  Result:=ResolveSearchFile(Name,CallExts);
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition (search folders): the file Name stands for, from #CurPath and the search folders,
// with Exts tried after the name as written (EuoSearchPath.ResolveSearchName); '' when none.
function TEuoInterpreter.ResolveSearchFile(const Name : String; const Exts : array of String) : String;
var
  Folders : TStringList;
begin
  Folders:=TStringList.Create;
  try
    SearchFolders(SearchPath,SearchPathLast,Folders);
    Result:=ResolveSearchName(Name,GetVar('#curpath'),Folders,Exts);
  finally
    Folders.Free;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition (search folders): the database file SQL OPEN opens. An existing one is found as
// CALL finds a script, trying .db and .sqlite; when there is none, the name is where SQL OPEN always
// made a new database: as written when absolute, else in #CurPath. '/' is read as '\' first, so
// "C:/data/x.db" stays the absolute path it always was.
function TEuoInterpreter.ResolveSqlFile(const Name : String) : String;
var
  N : String;
begin
  N:=StringReplace(Name,'/','\',[rfReplaceAll]);
  Result:=ResolveSearchFile(N,SqlExts);
  if Result<>'' then Exit;
  if IsAbsoluteName(N) then Result:=N
  else Result:=GetVar('#curpath')+N;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition (MENU 1.5/1.6): for the GUI thread. NoteMenu16Needed writes the notice on
// the script thread inside PlayLine's lock, so it is read and cleared under the same lock.
function TEuoInterpreter.TakeMenuNotice : String;
begin
  CS.BeginWrite;
  try
    Result:=FMenuNotice;
    FMenuNotice:='';
  finally
    CS.EndWrite;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition (LOG): "log {text}". The words after the command, joined by single spaces as
// DISPLAY joins its message, are one line for the host. Nothing in the text is translated: a
// '$' stays a '$', so a script can log #Property or a journal line as it reads it. LOG alone
// queues an empty line. It never waits and needs no client.
procedure TEuoInterpreter.LogProc;
begin
  QueueLog(GetParStr(1),CurLine+1);
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition: one line for the host, Line being its 1-based script line. LOG's queue, which
// LOGFILE's "output" target writes to as well.
procedure TEuoInterpreter.QueueLog(const Text : String; Line : Integer);
begin
  FLogLock.BeginWrite;
  try
    if FLog.Count>=LOG_QUEUE_MAX then
    begin
      FLog.Delete(0);
      Inc(FLogDropped);
    end;
    FLog.AddObject(Text,TObject(PtrUInt(Line)));
  finally
    FLogLock.EndWrite;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition (LOGFILE). The sub-commands, with the logging itself in EuoLogFile.pas:
//   OPEN {name} {file} [append|new]    CLOSE [name]                WRITE {name} {text}
//   DEBUG|INFO|WARNING|ERROR {text}    LEVEL {level|off}
//   SET {name} LEVEL {level|off} | FORMAT raw|{field...} | ROTATE {size} [keep] | DAILY [keep|off]
// Text is built as LOG builds it (GetParStr): nothing translated, words joined by one space. Every
// line sets #LogRes to OK or the reason. The words are read while CS is held; the logger is called
// with CS released, as SqlProc calls SQLite, so a slow disk never holds the GUI's variable reads.
// It never raises and needs no client.
procedure TEuoInterpreter.LogFileProc;
var
  Sub    : String;
  Opt    : String;
  Name   : String;
  Arg1   : String;
  Arg2   : String;
  Text   : String;
  Script : String;
  Line   : Integer;
  Lvl    : TEventType;
  Words  : TStringList;
  Err    : String;
  i      : Integer;

  function Wd(Nr : Integer) : String;
  begin
    if Nr<ParList.Count then Result:=ParList[Nr].Str else Result:='';
  end;

begin
  Sub:=UpperCase(Wd(1));
  Name:=Wd(2);
  Line:=CurLine+1;
  Script:=LogScriptName;
  Words:=TStringList.Create;
  try
    Err:='';
    Opt:='';
    Arg1:='';
    Arg2:='';
    Text:='';
    Lvl:=etInfo;
    if Sub='OPEN' then
    begin
      Arg1:=Wd(3);
      Arg2:=UpperCase(Wd(4));
      if Name='' then Err:='logfile open {name} {file} [append|new]'
      else if Arg1='' then Err:='no file given: logfile open {name} {file} [append|new]'
      else if (Arg2<>'') and (Arg2<>'NEW') and (Arg2<>'APPEND') then Err:='open takes append or new, not '+Wd(4)
      else if ParList.Count>5 then Err:='open takes one file name and append or new: glue a name that has spaces with ,';
    end
    else if Sub='WRITE' then
    begin
      if Name='' then Err:='logfile write {name} {text}';
      Text:=GetParStr(3);
    end
    else if (Sub='DEBUG') or (Sub='INFO') or (Sub='WARNING') or (Sub='ERROR') then
    begin
      if Sub='DEBUG' then Lvl:=etDebug
      else if Sub='WARNING' then Lvl:=etWarning
      else if Sub='ERROR' then Lvl:=etError;
      Text:=GetParStr(2);
    end
    else if Sub='LEVEL' then
    begin
      if Name='' then Err:='logfile level debug|info|warning|error|off';
    end
    else if Sub='SET' then
    begin
      Opt:=UpperCase(Wd(3));
      Arg1:=Wd(4);
      Arg2:=Wd(5);
      if (Name='') or (Opt='') then Err:='logfile set {name} level|format|rotate|daily ...'
      else if Opt='FORMAT' then
      begin
        for i:=4 to ParList.Count-1 do Words.Add(ParList[i].Str);
      end
      else if (Opt='LEVEL') and (Arg1='') then Err:='logfile set {name} level debug|info|warning|error|off'
      else if (Opt='ROTATE') and (Arg1='') then Err:='logfile set {name} rotate {size} [keep]'
      else if (Opt<>'LEVEL') and (Opt<>'ROTATE') and (Opt<>'DAILY') then
        Err:='unknown logfile set option '+Wd(3)+': level, format, rotate or daily';
    end
    else if Sub<>'CLOSE' then
    begin
      if Sub='' then Err:='logfile needs a command: open, close, write, debug, info, warning, error, level or set'
      else Err:='unknown logfile command '+Wd(1);
    end;

    if Err='' then
    begin
      CS.EndWrite;
      try
        try
          if Sub='OPEN' then Err:=Logger.Open(Name,Arg1,Arg2='NEW')
          else if Sub='CLOSE' then Err:=Logger.Close(Name)
          else if Sub='WRITE' then Err:=Logger.Write(Name,Text,Line)
          else if Sub='LEVEL' then Err:=Logger.SetMinLevel(Name)
          else if Sub='SET' then
          begin
            if Opt='LEVEL' then Err:=Logger.SetLevel(Name,Arg1)
            else if Opt='FORMAT' then Err:=Logger.SetFormat(Name,Words)
            else if Opt='ROTATE' then Err:=Logger.SetRotate(Name,Arg1,Arg2)
            else Err:=Logger.SetDaily(Name,Arg1);
          end
          else Err:=Logger.Log(Lvl,Text,Script,Line);
        except
          on E : Exception do Err:=E.Message;
        end;
      finally
        CS.BeginWrite;
      end;
    end;

    if Err='' then LogRes:='OK' else LogRes:=Err;
  finally
    Words.Free;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition (LOGFILE): the "script" field. A called script shows its own file's name; the main
// script the name its host gave, or "main".
function TEuoInterpreter.LogScriptName : String;
begin
  if ScrList.CallLevel>0 then Result:=ExtractFileName(ScrList.ScrName)
  else if FScriptName<>'' then Result:=FScriptName
  else Result:='main';
end;

function TEuoInterpreter.GetConfineFiles : Boolean;
begin
  Result:=Logger.ConfineFiles;
end;

procedure TEuoInterpreter.SetConfineFiles(Value : Boolean);
begin
  Logger.ConfineFiles:=Value;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition (search folders): set by the host's thread, read by the script's.
function TEuoInterpreter.GetSearchPath : String;
begin
  FSearchPathLock.BeginRead;
  try
    Result:=FSearchPath;
  finally
    FSearchPathLock.EndRead;
  end;
end;

procedure TEuoInterpreter.SetSearchPath(const Value : String);
begin
  FSearchPathLock.BeginWrite;
  try
    FSearchPath:=Value;
  finally
    FSearchPathLock.EndWrite;
  end;
end;

function TEuoInterpreter.GetSearchPathLast : String;
begin
  FSearchPathLock.BeginRead;
  try
    Result:=FSearchPathLast;
  finally
    FSearchPathLock.EndRead;
  end;
end;

procedure TEuoInterpreter.SetSearchPathLast(const Value : String);
begin
  FSearchPathLock.BeginWrite;
  try
    FSearchPathLast:=Value;
  finally
    FSearchPathLock.EndWrite;
  end;
end;

procedure TEuoInterpreter.RunStopped;
begin
  if Logger.HasFiles then Logger.CloseFiles;
end;

////////////////////////////////////////////////////////////////////////////////
// Under CS, as a script's read of #GumpReplyCnt is: the cave's wait (Delay) releases and retakes it.
function TEuoInterpreter.InstallGumpHook : Boolean;
var
  HCnt : Cardinal;
begin
  CS.BeginWrite;
  try
    Result:=GumpHookRefresh(True,HCnt);
  finally
    CS.EndWrite;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
function TEuoInterpreter.TakeLog(List : TStrings) : Boolean;
begin
  FLogLock.BeginWrite;
  try
    Result:=(FLog.Count>0) or (FLogDropped>0);
    if FLogDropped>0 then
    begin
      List.AddObject('('+IntToStr(FLogDropped)+' earlier log lines were dropped: nothing was reading them)',nil);
      FLogDropped:=0;
    end;
    List.AddStrings(FLog);
    FLog.Clear;
  finally
    FLogLock.EndWrite;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Port additions for hosts: see the declarations. CommandBlocked is what the registry calls,
// on the script's thread from inside Interpret, when a script reaches a blocked command: the
// run stops there, as if the line had been HALT, and the host reads which command it was.
procedure TEuoInterpreter.CommandBlocked(const Name : String);
begin
  BlockedCmd:=Name;
  BlockedLine:=CurLine;
  ResInt:=RES_STOP;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.BlockCommands(Names : TStrings);
begin
  CmdRegistry.SetBlocked(Names,CommandBlocked);
end;

////////////////////////////////////////////////////////////////////////////////
function TEuoInterpreter.ClientSkips : Cardinal;
begin
  Result:=CmdRegistry.ClientSkips;
end;

////////////////////////////////////////////////////////////////////////////////
function TEuoInterpreter.GetOnDisplay : TDisplayHandler;
begin
  Result:=StdCmd.OnDisplay;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.SetOnDisplay(Value : TDisplayHandler);
begin
  StdCmd.OnDisplay:=Value;
end;

////////////////////////////////////////////////////////////////////////////////
// Port additions (the script checker): see the declarations.
procedure TEuoInterpreter.GetCommandNames(List : TStrings);
begin
  CmdRegistry.GetNames(List);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.GetVariableNames(List : TStrings);
var
  Cnt : Integer;
begin
  for Cnt:=0 to High(VarNamesR) do
    List.AddObject(VarNamesR[Cnt],nil);
  for Cnt:=0 to High(VarNamesRW) do
    List.AddObject(VarNamesRW[Cnt],TObject(PtrUInt(1)));
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition (the editor's Watches panel). The stores keep '!' names as '!NS~NAME'; the
// current namespace's are listed without that prefix and given their '!' back.
procedure TEuoInterpreter.GetUserVarNames(List : TStrings);
var
  Cnt  : Integer;
  Tmp  : TStringList;
  Src  : TVarList;
begin
  CS.BeginWrite;
  Tmp:=TStringList.Create;
  try
    Tmp.Text:=Vars.UserVars.ListVars('');
    for Cnt:=0 to Tmp.Count-1 do
      if Tmp[Cnt]<>'' then List.Add(Tmp[Cnt]);

    if Vars.NSType=global then Src:=Vars.NSGlobal
    else Src:=Vars.NSLocal;
    Tmp.Text:=Src.ListVars('!'+Vars.NSName+'~');
    for Cnt:=0 to Tmp.Count-1 do
      if Tmp[Cnt]<>'' then List.Add('!'+Tmp[Cnt]);
  finally
    Tmp.Free;
    CS.EndWrite;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Port additions (LIST): the views the Watches panel and EUOCli take of the run's lists.
procedure TEuoInterpreter.GetListNames(List : TStrings);
begin
  CS.BeginWrite;
  try
    FLists.Names(List);
  finally
    CS.EndWrite;
  end;
end;

procedure TEuoInterpreter.GetListValues(const Name : String; Values : TStrings);
begin
  CS.BeginWrite;
  try
    FLists.Values(Name,Values);
  finally
    CS.EndWrite;
  end;
end;

procedure TEuoInterpreter.SetListValues(const Name : String; Values : TStrings);
begin
  CS.BeginWrite;
  try
    FLists.SetValues(Name,Values);
  finally
    CS.EndWrite;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition (MENU 1.5/1.6): a 1.6-only MENU line ran under the 1.5 logic. Only when
// the logic was chosen automatically -- a script that says "menu reforge mode 1.5"
// asked for exactly this -- and only once per run.
procedure TEuoInterpreter.NoteMenu16Needed(const Sub : String);
begin
  if FMenuForced or MenuNoticed then Exit;
  MenuNoticed:=True;
  if ScrList.CallLevel>0 then
    FMenuNotice:='MENU '+Sub+' needs the EasyUO 1.6 MENU logic, but this script runs the 1.5 '+
      'one. The line is in the called file '+ScrList.ScrName+': add "menu reforge '+
      'includecall #true" (or "menu reforge mode 1.6") to the main script.'
  else
    FMenuNotice:='MENU '+Sub+' needs the EasyUO 1.6 MENU logic, but this script runs the 1.5 '+
      'one. Add "menu reforge mode 1.6" to the script.';
end;

////////////////////////////////////////////////////////////////////////////////
// MENU FONT <NAME|ALIGN|SIZE|COLOR|BGCOLOR|STYLE|TRANSPARENT> ... -- called
// directly from MenuProc (script thread), never via Synchronize.
procedure TEuoInterpreter.MenuFontProc;
var
  iBuf    : Integer;
  ConvRes : Boolean;
begin
  if ParList.Count<3 then Exit;

  if ParList[2].StrU='NAME' then
  begin
    if ParList.Count>3 then MenuObj.FontName:=GetParStr(3);
  end

  else if ParList[2].StrU='ALIGN' then
  begin
    if ParList.Count<4 then Exit;
    if ParList[3].StrU='LEFT' then MenuObj.FontAlign:=taLeftJustify;
    if ParList[3].StrU='RIGHT' then MenuObj.FontAlign:=taRightJustify;
    if ParList[3].StrU='CENTER' then MenuObj.FontAlign:=taCenter;
  end

  else if ParList[2].StrU='SIZE' then
  begin
    if ParList.Count>3 then
      if ParList[3].CardValid then
        MenuObj.FontSize:=ParList[3].Int;
  end

  else if ParList[2].StrU='COLOR' then
  begin
    if ParList.Count<4 then Exit;
    iBuf:=SToCol(ParList[3].Str,ConvRes);
    if ConvRes then MenuObj.FontColor:=iBuf;
  end

  else if ParList[2].StrU='BGCOLOR' then
  begin
    if ParList.Count<4 then Exit;
    iBuf:=SToCol(ParList[3].Str,ConvRes);
    if ConvRes then MenuObj.FontBG:=iBuf;
  end

  else if ParList[2].StrU='STYLE' then
    with MenuObj do
  begin
    FontStyle:=[];
    if ParList.Count<4 then Exit;
    if Pos('B',ParList[3].StrU)>0 then FontStyle:=FontStyle+[fsBold];
    if Pos('I',ParList[3].StrU)>0 then FontStyle:=FontStyle+[fsItalic];
    if Pos('U',ParList[3].StrU)>0 then FontStyle:=FontStyle+[fsUnderline];
    if Pos('S',ParList[3].StrU)>0 then FontStyle:=FontStyle+[fsStrikeOut];
  end

  else if ParList[2].StrU='TRANSPARENT' then
  begin
    if ParList.Count>3 then
      if ParList[3].IntValid then
        MenuObj.FontTrans:=ParList[3].Int<>0;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.MenuProcSync;
var
  iBuf    : Integer;
  iBuf2   : Integer;
  ConvRes : Boolean;
begin
    if ParList.Count<2 then Exit;

    // Commands that change what the window looks like join the current repaint
    // burst (see TMenuObj.BurstBegin); SHOW/HIDE/HIDEEUO end it so the window
    // is painted in a consistent state; reads (GET/GETNUM/ACTIVATE) leave it be.
    // SET only joins a burst already running (TMenuObj.BurstJoin): it changes
    // one control in place, and it is what a script runs over and over to keep
    // a status line current, so starting a burst on it held painting back after
    // every update.
    if ParList[1].StrU='SET' then
      MenuObj.BurstJoin
    else if (ParList[1].StrU<>'SHOW') and (ParList[1].StrU<>'HIDE') and
       (ParList[1].StrU<>'HIDEEUO') and (ParList[1].StrU<>'GET') and
       (ParList[1].StrU<>'GETNUM') and (ParList[1].StrU<>'ACTIVATE') then
      MenuObj.BurstBegin;

    if ParList[1].StrU='SHOW' then
    begin
      repeat
        if ParList.Count<4 then Break;
        if not ParList[2].IntValid then Break;
        if not ParList[3].IntValid then Break;
        MenuObj.Form.Left:=ParList[2].Int;
        MenuObj.Form.Top:=ParList[3].Int;
      until True;
      MenuObj.Form.Show;
      MenuObj.BurstFlush;
    end

    else if ParList[1].StrU='HIDE' then
    begin
      MenuObj.BurstFlush;
      MenuObj.Form.Close;
    end

    else if ParList[1].StrU='HIDEEUO' then
    begin
      MenuObj.BurstFlush;
      MenuObj.Form.HideEUO;
    end

    else if ParList[1].StrU='CLEAR' then MenuObj.Clear

    else if ParList[1].StrU='DELETE' then
    begin
      if ParList.Count>2 then MenuObj.Del(ParList[2].Str);
    end

    else if ParList[1].StrU='ACTIVATE' then
    begin
      if ParList.Count>2 then MenuObj.Activate(ParList[2].Str);
    end

    else if ParList[1].StrU='GET' then
    begin
      if ParList.Count>2 then MenuObj.Get(ParList[2].Str);
    end

    else if ParList[1].StrU='GETNUM' then
    begin
      if ParList.Count<3 then Exit;
      MenuObj.Get(ParList[2].Str);
      if not IsNumber(MenuObj.MenuRes) then
        if ParList.Count>3 then MenuObj.MenuRes:=ParList[3].Str;
    end

    else if ParList[1].StrU='SET' then
    begin
      if ParList.Count>2 then MenuObj._Set(ParList[2].Str,GetParStr(3));
    end

    else if ParList[1].StrU='WINDOW' then
    begin
      if ParList.Count<3 then Exit;

      if ParList[2].StrU='SIZE' then
      begin
        if ParList.Count<5 then Exit;
        if not(ParList[3].CardValid and ParList[4].CardValid) then Exit;
        MenuObj.Form.ClientWidth:=ParList[3].Int;
        MenuObj.Form.ClientHeight:=ParList[4].Int;
      end

      else if ParList[2].StrU='COLOR' then
      begin
        if ParList.Count<4 then Exit;
        iBuf:=SToCol(ParList[3].Str,ConvRes);
        if ConvRes then MenuObj.Form.Color:=iBuf;
      end

      else if ParList[2].StrU='TITLE' then
      begin
          MenuObj.Form.Caption:=GetParStr(3);
      end

      else if ParList[2].StrU='TRANSPARENT' then
      begin
        if ParList.Count>3 then
          if ParList[3].CardValid and (ParList[3].Int<101) then
              MenuObj.Form.SetTransparency(ParList[3].Int*235 div 100 + 20);
      end;
    end

    else if ParList[1].StrU='FONT' then MenuFontProc

    else if ParList[1].StrU='TEXT' then
    begin
      if ParList.Count<5 then Exit;
      if not(ParList[3].IntValid and ParList[4].IntValid) then Exit;
      MenuObj.TextCreate(ParList[2].Str,ParList[3].Int,ParList[4].Int,GetParStr(5));
    end

    else if ParList[1].StrU='BUTTON' then
    begin
      if ParList.Count<7 then Exit;
      if not(ParList[3].IntValid and ParList[4].IntValid) then Exit;
      if not(ParList[5].CardValid and ParList[6].CardValid) then Exit;
      MenuObj.ButtonCreate(ParList[2].Str,ParList[3].Int,ParList[4].Int,
        ParList[5].Int,ParList[6].Int,GetParStr(7));
    end

    else if ParList[1].StrU='EDIT' then
    begin
      if ParList.Count<6 then Exit;
      if not(ParList[3].IntValid and ParList[4].IntValid) then Exit;
      if not ParList[5].CardValid then Exit;
      MenuObj.EditCreate(ParList[2].Str,ParList[3].Int,ParList[4].Int,
        ParList[5].Int,GetParStr(6));
    end

    else if ParList[1].StrU='MEMO' then
    begin
      // EasyUO Reforged extension: multi-line EDIT. Same arg order plus a
      // height; text honors the '$'->newline convention (like TEXT).
      if ParList.Count<7 then Exit;
      if not(ParList[3].IntValid and ParList[4].IntValid) then Exit;
      if not(ParList[5].CardValid and ParList[6].CardValid) then Exit;
      MenuObj.MemoCreate(ParList[2].Str,ParList[3].Int,ParList[4].Int,
        ParList[5].Int,ParList[6].Int,GetParStr(7));
    end

    else if ParList[1].StrU='CHECK' then
    begin
      if ParList.Count<8 then Exit;
      if not(ParList[3].IntValid and ParList[4].IntValid) then Exit;
      if not(ParList[5].CardValid and ParList[6].CardValid) then Exit;
      if not ParList[7].IntValid then Exit;
      MenuObj.CheckCreate(ParList[2].Str,ParList[3].Int,ParList[4].Int,
        ParList[5].Int,ParList[6].Int,ParList[7].Int<>0,GetParStr(8));
    end

    else if ParList[1].StrU='SHAPE' then
    begin
      if ParList.Count<13 then Exit;
      if not(ParList[3].IntValid and ParList[4].IntValid) then Exit;
      if not(ParList[5].IntValid and ParList[6].IntValid) then Exit;
      if not(ParList[7].CardValid and ParList[8].CardValid) then Exit;
      if not(ParList[9].CardValid and ParList[11].CardValid) then Exit;
      iBuf:=SToCol(ParList[10].Str,ConvRes);
      if not ConvRes then Exit;
      iBuf2:=SToCol(ParList[12].Str,ConvRes);
      if not ConvRes then Exit;
      MenuObj.ShapeCreate(ParList[2].Str,ParList[3].Int,ParList[4].Int,
        ParList[5].Int,ParList[6].Int,ParList[7].Int,ParList[8].Int,
        ParList[9].Int,iBuf,ParList[11].Int,iBuf2);
    end

    else if (ParList[1].StrU='COMBO')or(ParList[1].StrU='LIST') then
    begin
      if ParList.Count<3 then Exit;

      if ParList[2].StrU='ADD' then
      begin
        if ParList.Count<4 then Exit;
        MenuObj.ComboListAdd(ParList[3].Str,GetParStr(4))
      end

      else if ParList[2].StrU='SELECT' then
      begin
        if ParList.Count<5 then Exit;
        if not ParList[4].IntValid then Exit;
        MenuObj.ComboListSelect(ParList[3].Str,ParList[4].Int);
      end

      else if ParList[2].StrU='CLEAR' then
      begin
        if ParList.Count<4 then Exit;
        MenuObj.ComboListClear(ParList[3].Str);
      end

      else if ParList[2].StrU='CREATE' then
      begin
        if ParList.Count<7 then Exit;
        if not(ParList[4].IntValid and ParList[5].IntValid) then Exit;
        if not ParList[6].CardValid then Exit;

        if ParList[1].StrU='COMBO' then
          MenuObj.ComboCreate(ParList[3].Str,ParList[4].Int,ParList[5].Int,ParList[6].Int);

        if ParList.Count<8 then Exit;
        if not ParList[7].CardValid then Exit;

        if ParList[1].StrU='LIST' then
          MenuObj.ListCreate(ParList[3].Str,ParList[4].Int,ParList[5].Int,
            ParList[6].Int,ParList[7].Int);
      end;
    end

    else if ParList[1].StrU='IMAGE' then
    begin
      if ParList.Count<6 then Exit;
      if not(ParList[4].IntValid and ParList[5].IntValid) then Exit;

      if ParList[2].StrU='POS' then
        if ParList.Count>7 then
        begin
          if ParList[6].IntValid and ParList[7].IntValid then
            MenuObj.ImagePos(ParList[3].Str,ParList[4].Int,ParList[5].Int,
              ParList[6].Int,ParList[7].Int);
        end
        else MenuObj.ImagePos(ParList[3].Str,ParList[4].Int,ParList[5].Int);

      if ParList.Count<7 then Exit;

      if ParList[2].StrU='PIX' then
      begin
        iBuf:=SToCol(ParList[6].Str,ConvRes);
        if ConvRes then
          MenuObj.ImagePix(ParList[3].Str,ParList[4].Int,ParList[5].Int,iBuf);
      end;

      if ParList[2].StrU='FLOODFILL' then
      begin
        iBuf:=SToCol(ParList[6].Str,ConvRes);
        if ConvRes then
          MenuObj.ImageFloodFill(ParList[3].Str,ParList[4].Int,ParList[5].Int,iBuf);
      end;

      if ParList[2].StrU='PIXLINE' then
        MenuObj.ImagePixLine(ParList[3].Str,ParList[4].Int,ParList[5].Int,ParList[6].Str);

      if ParList[2].StrU='FILE' then
        MenuObj.ImageFile(ParList[3].Str,ParList[4].Int,ParList[5].Int,ParList[6].Str);

      if ParList.Count<8 then Exit;
      if not(ParList[6].IntValid and ParList[7].IntValid) then Exit;

      if ParList[2].StrU='CREATE' then
        MenuObj.ImageCreate(ParList[3].Str,ParList[4].Int,ParList[5].Int,
          ParList[6].Int,ParList[7].Int);

      if ParList.Count<9 then Exit;
      iBuf:=SToCol(ParList[8].Str,ConvRes);
      if not ConvRes then Exit;

      if ParList[2].StrU='LINE' then
        if ParList.Count>9 then
        begin
          if ParList[9].IntValid then MenuObj.ImageLine(ParList[3].Str,
            ParList[4].Int,ParList[5].Int,ParList[6].Int,ParList[7].Int,
            iBuf,ParList[9].Int);
        end
        else MenuObj.ImageLine(ParList[3].Str,ParList[4].Int,ParList[5].Int,
               ParList[6].Int,ParList[7].Int,iBuf);

      if ParList.Count<10 then Exit;
      iBuf2:=1;
      if ParList.Count>10 then
        if ParList[10].IntValid then
          iBuf2:=ParList[10].Int;

      if ParList[2].StrU='ELLIPSE' then MenuObj.ImageEllipse(ParList[3].Str,
        ParList[4].Int,ParList[5].Int,ParList[6].Int,ParList[7].Int,iBuf,
        ParList[9].Int<>0,iBuf2);

      if ParList[2].StrU='RECTANGLE' then MenuObj.ImageRectangle(ParList[3].Str,
        ParList[4].Int,ParList[5].Int,ParList[6].Int,ParList[7].Int,iBuf,
        ParList[9].Int<>0,iBuf2);
    end

    else if ParList[1].StrU='TEST' then
      MenuObj.Test;
end;

////////////////////////////////////////////////////////////////////////////////
function FilterStr(Filter : String; Str : String) : Boolean;
var
  Cnt   : Integer;
  F1,F2 : String;
  S1,S2 : String;
begin
  Cnt:=Pos('*',Filter);
  F1:=Copy(Filter,1,Cnt-1);
  F2:=Copy(Filter,Cnt+1,999);
  S1:=Copy(Str,1,Length(F1));
  S2:=Copy(Str,1+Length(Str)-Length(F2),999);
  for Cnt:=1 to Length(S1) do
    if Copy(F1,Cnt,1)='?' then S1[Cnt]:='?';
  for Cnt:=1 to Length(S2) do
    if Copy(F2,Cnt,1)='?' then S2[Cnt]:='?';
  Result:=(S1=F1)and(S2=F2);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.NameSpaceProc;
var
  Cnt    : Integer;
  sSrc,
  sTarg  : String;
  lSrc,
  lTarg  : TVarList;
  List   : TStringList;
begin
  if ParList.Count<2 then Exit;

  if ParList[1].StrU='PUSH' then
    NSStack.AddObject(Vars.NSName,TObject(Pointer(Vars.NSType=global)));

  if ParList[1].StrU='POP' then
    if NSStack.Count>0 then
  begin
    Vars.NSName:=NSStack[NSStack.Count-1];
    if Boolean(NSStack.Objects[NSStack.Count-1]) then
      Vars.NSType:=global
    else Vars.NSType:=local;
    NSStack.Delete(NSStack.Count-1);
  end;

  if ParList[1].StrU='CLEAR' then
  begin
    if Vars.NSType=global then lSrc:=Vars.NSGlobal
    else lSrc:=Vars.NSLocal;
    lSrc.DelVars('!'+Vars.NSName+'~',False);
  end;

  if ParList.Count<3 then Exit;

  if ParList[1].StrU='LOCAL' then
    if IsVar('%'+ParList[2].StrU) then
  begin
    Vars.NSName:=ParList[2].StrU;
    Vars.NSType:=local;
  end;

  if ParList[1].StrU='GLOBAL' then
    if IsVar('%'+ParList[2].StrU) then
  begin
    Vars.NSName:=ParList[2].StrU;
    Vars.NSType:=global;
  end;

  if ParList.Count<6 then Exit;

  if ParList[1].StrU='COPY' then
    if IsVar('%'+ParList[5].StrU) then
  begin

    with Vars do
    begin
      lSrc:=NSLocal;
      lTarg:=NSLocal;
      if NSType=global then
      begin
        lSrc:=NSGlobal;
        lTarg:=NSGlobal;
      end;
      sSrc:='!'+NSName+'~';
      sTarg:='!'+NSName+'~';
      if ParList[3].StrU='FROM' then
      begin
        sSrc:='!'+ParList[5].StrU+'~';
        if ParList[4].StrU='LOCAL' then lSrc:=NSLocal
        else if ParList[4].StrU='GLOBAL' then lSrc:=NSGlobal
        else Exit;
      end
      else if ParList[3].StrU='TO' then
      begin
        sTarg:='!'+ParList[5].StrU+'~';
        if ParList[4].StrU='LOCAL' then lTarg:=NSLocal
        else if ParList[4].StrU='GLOBAL' then lTarg:=NSGlobal
        else Exit;
      end
      else Exit;
      if (sSrc=sTarg)and(lSrc=lTarg) then Exit;
    end;

    List:=TStringList.Create;
    List.Text:=lSrc.ListVars(sSrc);
    for Cnt:=0 to List.Count-1 do
      if FilterStr(ParList[2].StrU,List[Cnt]) then
        lTarg.SetVar(sTarg+List[Cnt],lSrc.GetVar(sSrc+List[Cnt]));
    List.Free;

  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition: the words of the line from word First on, joined by one space ('' when there are
// none), the format of STR DATE, CLOCK, DATETIME and DURATION.
function TEuoInterpreter.StrFormatFrom(First : Integer) : String;
var
  Cnt : Integer;
begin
  Result:='';
  for Cnt:=First to ParList.Count-1 do
  begin
    if Cnt>First then Result:=Result+' ';
    Result:=Result+ParList[Cnt].Str;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Port change (EuoTextEncoding, 2026-11-27): LEN, POS, LEFT, RIGHT, COUNT, MID, INS and DEL count
// letters, not bytes: the 1.5 code below, line for line, with LetterCount, LetterPos, LetterCopy,
// LetterInsert and LetterDelete in place of Length, Pos, Copy, Insert and Delete. 1.5 held one byte
// per letter, Reforged's text is UTF-8, so a byte count made "è" two positions and could cut it in
// half. Text without a byte from $80 up gives exactly the old results (the RTL routines themselves).
procedure TEuoInterpreter.StrProc;
var
  Cnt1 : Integer;
  Cnt2 : Integer;
  Cnt3 : Integer;
begin
  StrRes:='N/A';
  if ParList.Count<3 then Exit;

  if ParList[1].StrU='LEN' then
    StrRes:=IntToStr(LetterCount(ParList[2].Str));
  if ParList[1].StrU='LOWER' then
    StrRes:=LowerCase(ParList[2].Str);
  if ParList[1].StrU='UPPER' then
    StrRes:=UpperCase(ParList[2].Str);
  // Port addition: TRIM and CONCAT
  if ParList[1].StrU='TRIM' then
    if ParList.Count>3 then
      StrRes:=StrTrimChars(ParList[2].Str,ParList[3].Str)
    else
      StrRes:=StrTrimChars(ParList[2].Str,STR_TRIM_DEFAULT);
  if ParList[1].StrU='CONCAT' then
  begin
    StrRes:='';
    for Cnt1:=2 to ParList.Count-1 do
      StrRes:=StrRes+ParList[Cnt1].Str;
  end;
  // Port addition: URLENCODE and JSONESCAPE (EuoStrOps.pas), for the data the new SEND forms carry
  if ParList[1].StrU='URLENCODE' then
    StrRes:=StrUrlEncode(ParList[2].Str);
  if ParList[1].StrU='JSONESCAPE' then
    StrRes:=StrJsonEscape(ParList[2].Str);
  // Port addition: DURATION, DATE, CLOCK, DATETIME (EuoStrOps.pas). The format is every word after the
  // value(s), joined by one space; without one, each has its default.
  if ParList[1].StrU='DURATION' then
    if ParList[2].IntValid then
      StrRes:=StrDuration(ParList[2].Int,StrFormatFrom(3))
    else
      StrRes:=STR_NO_FIELD;
  if ParList[1].StrU='DATE' then
    StrRes:=StrDate(ParList[2].Str,StrFormatFrom(3));
  if ParList[1].StrU='CLOCK' then
    StrRes:=StrClock(ParList[2].Str,StrFormatFrom(3));

  if ParList.Count<4 then Exit;

  if ParList[1].StrU='POS' then
    StrRes:=IntToStr(LetterPos(ParList[3].StrU,ParList[2].StrU));
  if ParList[1].StrU='LEFT' then
    if ParList[3].CardValid then
      StrRes:=LetterCopy(ParList[2].Str,1,ParList[3].Int);
  if ParList[1].StrU='RIGHT' then
    if ParList[3].CardValid then
      StrRes:=LetterCopy(ParList[2].Str,LetterCount(ParList[2].Str)-ParList[3].Int+1,$7FFFFFFF);
  Cnt1:=0;
  if ParList[1].StrU='COUNT' then
  repeat
    Cnt2:=LetterPos(ParList[3].StrU,ParList[2].StrU);
    LetterDelete(ParList[2].StrU,1,Cnt2-1+LetterCount(ParList[3].StrU));
    StrRes:=IntToStr(Cnt1);
    Inc(Cnt1);
  until Cnt2<1;
  // Port addition: REPLACE and JOIN
  if ParList[1].StrU='REPLACE' then
    if ParList.Count>4 then
      StrRes:=StrReplaceAll(ParList[2].Str,ParList[3].Str,ParList[4].Str)
    else
      StrRes:=StrReplaceAll(ParList[2].Str,ParList[3].Str,'');
  if ParList[1].StrU='JOIN' then
  begin
    StrRes:=ParList[3].Str;
    for Cnt1:=4 to ParList.Count-1 do
      StrRes:=StrRes+ParList[2].Str+ParList[Cnt1].Str;
  end;
  // Port addition: DECIMAL and DATETIME
  if ParList[1].StrU='DECIMAL' then
    if ParList[2].IntValid and ParList[3].CardValid then
      StrRes:=StrDecimal(ParList[2].Int,ParList[3].Int)
    else
      StrRes:=STR_NO_FIELD;
  if ParList[1].StrU='DATETIME' then
    StrRes:=StrDateTime(ParList[2].Str,ParList[3].Str,StrFormatFrom(4));

  if ParList.Count<5 then Exit;

  // Port addition: PART
  if ParList[1].StrU='PART' then
    if ParList[4].CardValid then
      StrRes:=StrField(ParList[2].Str,ParList[3].Str,ParList[4].Int);
  if ParList[1].StrU='MID' then
    if ParList[3].CardValid and ParList[4].CardValid then
      StrRes:=LetterCopy(ParList[2].Str,ParList[3].Int,ParList[4].Int);
  if ParList[1].StrU='INS' then
    if ParList[4].CardValid then
  begin
    StrRes:=ParList[2].Str;
    LetterInsert(ParList[3].Str,StrRes,ParList[4].Int);
  end;
  if ParList[1].StrU='DEL' then
    if ParList[3].CardValid and ParList[4].CardValid then
  begin
    StrRes:=ParList[2].Str;
    LetterDelete(StrRes,ParList[3].Int,ParList[4].Int);
  end;
  Cnt1:=0;
  if ParList[1].StrU='POS' then
    if (ParList[4].CardValid)and(ParList[4].Int<1000) then
  for Cnt3:=1 to ParList[4].Int do
  begin
    Cnt2:=LetterPos(ParList[3].StrU,ParList[2].StrU)-1;
    if Cnt2<0 then Cnt1:=0;
    LetterDelete(ParList[2].StrU,1,Cnt2+LetterCount(ParList[3].StrU));
    StrRes:=IntToStr(Cnt1+Cnt2+1);
    Cnt1:=Cnt1+Cnt2+LetterCount(ParList[3].StrU);
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.DeleteVarProc;
begin
  if ParList.Count<2 then Exit;
  Vars.UserVars.DelVars('%'+ParList[1].StrU,True);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.OnHotkeyProc;
var
  Cnt   : Integer;
  c,a,s : Boolean;
begin
  if ParList.Count<2 then Exit;

  c:=False;
  a:=False;
  s:=False;
  for Cnt:=2 to ParList.Count-1 do
  begin
    if ParList[Cnt].StrU='CTRL'  then c:=True;
    if ParList[Cnt].StrU='ALT'   then a:=True;
    if ParList[Cnt].StrU='SHIFT' then s:=True;
  end;

  if StdCmd.OnHotkey(ParList[1].StrU,c,a,s) then Exit;

  Cnt:=ScanForBlock;
  if (Cnt<2)and(ParList.Count>2) then
    with ParList[ParList.Count-1]^ do
      if IntValid then Cnt:=Int;
  NextLine:=NextLine+Cnt;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.GoToProc;
var
  i1,i2  : Integer;
  b1,b2  : Boolean;
  sBuf   : String;
begin
  if ParList.Count<2 then Exit;
  sBuf:=ParList[1].StrU;
  if Copy(sBuf,Length(sBuf),1)<>':' then
    sBuf:=sBuf+':';

  i1:=NextLine-1;
  i2:=i1;
  repeat
    Inc(i1);
    Dec(i2);
    b1:=i1<ScrList.Scr.Count;
    b2:=i2>=0;

    if b1 then
      if GetCmd(i1)=sBuf then
    begin
      NextLine:=i1+1;
      Exit;
    end;

    if b2 then
      if GetCmd(i2)=sBuf then
    begin
      NextLine:=i2+1;
      Exit;
    end;
  until not(b1 or b2);

end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.ElseProc;
var
  Cnt : Integer;
begin
  if not ElseFlag then Exit;

  Cnt:=ScanForBlock;
  if (Cnt<2)and(ParList.Count>1) then
    if ParList[1].IntValid then Cnt:=ParList[1].Int;
  NextLine:=NextLine+Cnt;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.IfProc;
var
  Cnt   : Integer;
  Cnt2  : Integer;
  sBuf  : String;
begin
  if ParList.Count<2 then Exit;
  Cnt2:=NextLine;

  Eval(1);
  Cnt:=ScanForBlock;
  if (Cnt<2)and(ParList.Count>2) then
    if ParList[2].IntValid then Cnt:=ParList[2].Int;

  ElseFlag:=True;
  if ParList[1].Int<>-1 then
  begin
    ElseFlag:=False;
    NextLine:=NextLine+Cnt;
  end;

  {Extended ELSE?}
  //if Cnt<2 then Exit;  beware of single line gosubs!!!
  Cnt:=Cnt2+Cnt-1;
  repeat
    Inc(Cnt);
    if Cnt>=ScrList.Scr.Count then Exit;
    sBuf:=GetCmd(Cnt);
    if sBuf='ELSE' then Break;
    if sBuf<>'' then Exit;
  until False;

  FindSortedPos(ScrList.Info,IntToStr(Cnt)+' ',Cnt2);
  if Cnt2<ScrList.Info.Count then
    if Integer(ScrList.Info.Objects[Cnt2])=Cnt then
      ScrList.Info.Delete(Cnt2);

  sBuf:='FALSE';
  if ElseFlag then sBuf:='TRUE';
  ScrList.Info.InsertObject(Cnt2,IntToStr(Cnt)+' ELSE '+sBuf,Pointer(Cnt));
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.SetProc;
var
  sBuf : String;
begin
  if ParList.Count<2 then Exit;
  if not IsVar(ParList[1].StrU) then Exit;

  Eval(2);

  sBuf:='';
  if ParList.Count>2 then
    sBuf:=ParList[2].Str;

  if ParList.Count>3 then
    if ParList[2].IntValid then
  begin
    if ParList[3].StrU='-' then
      sBuf:=IntToStr(ParList[2].Int-1);
    if ParList[3].StrU='+' then
      sBuf:=IntToStr(ParList[2].Int+1);
    if ParList[3].StrU='ABS' then
      sBuf:=IntToStr(Abs(ParList[2].Int));
  end;

  SetVar(ParList[1].StrU,sBuf);
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition. SQL OPEN|CLOSE|EXEC|QUERY|ROW|SAVE|LOAD|DELETE -- engine in
// EuoSql.pas, reference in docs\sql.md. EXEC/QUERY take their statement verbatim from
// the raw source line (no substitution, comma/dot gluing or space collapsing; the
// variables in it are bound by EuoSql), and SAVE/LOAD/DELETE take their variable
// names from its raw words, so SQL SAVE %hp means %hp itself rather than a variable
// named after its value. As in DisplayProc, the lock is released while SQLite works
// so the GUI never waits on a query or a lock wait -- GetVar/SetVar take it
// themselves, and the #Sql* fields are only written once it is held again. Never
// raises: every failure ends up in #SqlRes.
procedure TEuoInterpreter.SqlProc;
var
  Sub    : String;
  Arg    : String;
  Err    : String;
  Names  : TStringList;
  Values : TStringList;
  Ok     : Boolean;
  Cnt    : Integer;
  i      : Integer;
begin
  Sub:='';
  if ParList.Count>1 then Sub:=ParList[1].StrU;

  if Sub='ROW' then
  begin
    if ParList[2].IntValid and (ParList[2].Int>=1) and (ParList[2].Int<=Sql.RowCount) then
    begin
      SqlLoadRow(ParList[2].Int-1);
      SqlRes:='OK';
    end
    else SqlRes:='row '+GetParStr(2)+' out of range (1..'+IntToStr(Sql.RowCount)+')';
    Exit;
  end;

  Arg:='';
  Err:='';
  Ok:=False;
  Cnt:=0;
  Names:=TStringList.Create;
  Values:=TStringList.Create;
  try
    if (Sub='EXEC')or(Sub='QUERY') then
      Arg:=SqlStatementText(RawLineText)
    else if Sub='OPEN' then
    begin
      Arg:=GetParStr(2);
      // Port addition (search folders): an existing file in the search folders is found too.
      if (Arg<>'')and(LowerCase(Arg)<>':memory:') then
        Arg:=ResolveSqlFile(Arg);
    end
    else if (Sub='SAVE')or(Sub='LOAD')or(Sub='DELETE') then
    begin
      Parameterize(RawLineText,Names);
      for i:=1 to 2 do
        if Names.Count>0 then Names.Delete(0);   // SQL and the sub-command
      if Names.Count=0 then Err:='no variables given';
      for i:=0 to Names.Count-1 do
        if not(IsVar(Names[i]) and (Names[i][1] in ['%','!'])) then
        begin
          Err:='not a % or ! variable: '+Names[i];
          Break;
        end;
    end
    else if Sub<>'CLOSE' then
      Err:='unknown SQL command: '+GetParStr(1);

    if Err='' then
    begin
      CS.EndWrite;
      try
        try
          if Sub='OPEN' then Ok:=Sql.Open(Arg)
          else if Sub='CLOSE' then
          begin
            Sql.Close;
            Ok:=True;
          end
          else if Sub='EXEC' then Ok:=Sql.Run(Arg,False,SqlGetVar)
          else if Sub='QUERY' then Ok:=Sql.Run(Arg,True,SqlGetVar)
          else if Sub='SAVE' then Ok:=Sql.KvSave(Names,SqlGetVar,Cnt)
          else if Sub='LOAD' then Ok:=Sql.KvLoad(Names,Values,Cnt)
          else if Sub='DELETE' then Ok:=Sql.KvDelete(Names,Cnt);
          if not Ok then Err:=Sql.LastError;
        except
          on E: Exception do
          begin
            Ok:=False;
            Err:=E.Message;
          end;
        end;
      finally
        CS.BeginWrite;
      end;
    end;

    if Ok then SqlRes:='OK'
    else SqlRes:=Err;

    if (Sub='OPEN')or(Sub='CLOSE')or(Sub='QUERY') then
      SqlCnt:=Sql.RowCount;
    if (Sub='EXEC')or(Sub='QUERY') then
    begin
      SqlChanges:=0;
      if Ok then
      begin
        SqlChanges:=Sql.Changes;
        SqlLastID:=Sql.LastID;
      end;
    end;
    if (Sub='SAVE')or(Sub='LOAD')or(Sub='DELETE') then
      SqlChanges:=Cnt;

    if (Sub='QUERY')and(SqlCnt>0) then
      SqlLoadRow(0);
    if Sub='LOAD' then
      for i:=0 to Values.Count-1 do
        SetVar(Values.Names[i],Values.ValueFromIndex[i]);
  finally
    Names.Free;
    Values.Free;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition (SQL): snapshot row Row (0-based) into one %variable per column.
procedure TEuoInterpreter.SqlLoadRow(Row : Integer);
var
  Col : Integer;
begin
  for Col:=0 to Sql.ColCount-1 do
    SetVar('%'+Sql.ColName(Col),Sql.Cell(Row,Col));
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition (SQL): GetVar in the shape EuoSql's binder wants.
function TEuoInterpreter.SqlGetVar(const Name : String) : String;
begin
  Result:=GetVar(Name);
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition (PATH): the walker's view of the client (pathwalk.TWalkClient), through this
// interpreter: the events (PathFind, the walk and the open-door macros), the journal, Delay (so
// Stop and Pause work) and the lock, which a replan's search releases as PATH FIND's does. Time
// spent paused is left out of Now, so a pause doesn't count as standing still.
type
  TEuoWalkClient = class(TWalkClient)
  private
    Interp   : TEuoInterpreter;
    Mark     : Cardinal;   // JIndex at MarkJournal
    PausedMs : QWord;
    Rides    : Boolean;    // the character rode at the last LiveObjects
  public
    constructor Create(AInterp : TEuoInterpreter);
    function  Position(out X, Y, Z, Dir, Facet : Integer) : Boolean; override;
    procedure PathFind(X, Y, Z : Integer); override;
    procedure Step(Dir : Integer); override;
    procedure OpenDoor; override;
    procedure MarkJournal; override;
    function  CantGetThere : Boolean; override;
    procedure LiveObjects(X, Y : Integer; var Objs : TLiveObjs); override;
    function  CheckSteps(var Q : TStepChecks) : Boolean; override;
    function  Now : QWord; override;
    function  Wait(Ms : Cardinal) : Boolean; override;
    function  CanPathFind : Boolean; override;
    procedure Busy(On : Boolean); override;
    function  StopFlag : PBoolean; override;
    function  Mounted : Boolean; override;
  end;

constructor TEuoWalkClient.Create(AInterp : TEuoInterpreter);
begin
  inherited Create;
  Interp:=AInterp;
end;

function TEuoWalkClient.Position(out X, Y, Z, Dir, Facet : Integer) : Boolean;
begin
  X:=0;
  Y:=0;
  Z:=0;
  Dir:=0;
  Facet:=0;
  Result:=Interp.UOSel.Nr>0;
  if not Result then Exit;
  X:=Interp.UOVar.CharPosX;
  Y:=Interp.UOVar.CharPosY;
  Z:=Interp.UOVar.CharPosZ;
  Dir:=Interp.UOVar.CharDir and 7;
  Facet:=Interp.UOVar.CursKind;
end;

procedure TEuoWalkClient.PathFind(X, Y, Z : Integer);
begin
  Interp.EventObj.Pathfind(X,Y,Z);
end;

// The walk macro numbers directions from north-west (EVENT MACRO 5 0 = NW, 1 = N, ...), #CharDir
// from north.
procedure TEuoWalkClient.Step(Dir : Integer);
begin
  Interp.EventObj.Macro(5,(Dir+1) and 7);
end;

procedure TEuoWalkClient.OpenDoor;
begin
  Interp.EventObj.Macro(12,0);
end;

procedure TEuoWalkClient.MarkJournal;
begin
  Interp.UpdateJournal;
  Mark:=Interp.JIndex;
end;

// The lines that came in since MarkJournal (JIndex counts them, as for SCANJOURNAL), newest first.
function TEuoWalkClient.CantGetThere : Boolean;
var
  n, i : Cardinal;
begin
  Result:=False;
  Interp.UpdateJournal;
  if Interp.JIndex<=Mark then Exit;
  n:=Interp.JIndex-Mark;
  if n>100 then n:=100;
  Mark:=Interp.JIndex;
  for i:=0 to n-1 do
    if Pos('can''t get there',LowerCase(Interp.UOCmd.JournalLine(i)))>0 then Exit(True);
end;

// The same walk of the object list also says whether the character rides: Mounted answers that.
// The walker asks Mounted right after LiveObjects, at each refresh (TPathWalker.Refresh).
procedure TEuoWalkClient.LiveObjects(X, Y : Integer; var Objs : TLiveObjs);
begin
  Interp.UOCmd.PathLiveObjects(X,Y,LIVE_RANGE,Objs,@Rides);
end;

function TEuoWalkClient.CheckSteps(var Q : TStepChecks) : Boolean;
begin
  Result:=Interp.EventObj.StepInfo(Q);
end;

function TEuoWalkClient.Now : QWord;
begin
  Result:=GetTickCount64-PausedMs;
end;

function TEuoWalkClient.Wait(Ms : Cardinal) : Boolean;
begin
  Result:=Interp.DelayCountPause(Ms,PausedMs);   // Now leaves out the time held by Pause
end;

function TEuoWalkClient.CanPathFind : Boolean;
begin
  Result:=Interp.UOSel.CstDB.EPATHFINDADDR<>0;
end;

procedure TEuoWalkClient.Busy(On : Boolean);
begin
  if On then Interp.CS.EndWrite
  else Interp.CS.BeginWrite;
end;

function TEuoWalkClient.StopFlag : PBoolean;
begin
  Result:=@Interp.Brk;
end;

function TEuoWalkClient.Mounted : Boolean;
begin
  Result:=Rides;   // read by the last LiveObjects
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition (PATH): the pathfinder (planner pathplan.pas, step rules walkrules.pas, world
// model walkmap.pas, walker pathwalk.pas and its live overlay walklive.pas, owned by UOCmd; see
// docs\pathfinding.md). Every sub-command sets #PathState: 'ok', a search result (nopath, budget,
// timeout, stopped), 'blocked' for PATH CAN, a walk result (walking, arrived, blocked, failed,
// timeout, stopped, link), 'noclient', 'nomap', or 'error: ...' for bad arguments. Registered
// without RequiresClient so that a script can set options and rules before a client is attached;
// FIND, CAN and the walking ones check for one themselves.
procedure TEuoInterpreter.PathReset;
begin
  PathCnt:=0;
  PathState:='N/A';
  PathX:=0;
  PathY:=0;
  PathZ:=0;
  PathDir:=-1;
  PathFromSet:=False;
  UOCmd.PathPlanner.ResetOptions;
  UOCmd.PathPlanner.ClearRules(True,True,True);
  UOCmd.PathPlanner.StepCount:=0;
  UOCmd.PathDifs:=False;
  PathGoalSet:=False;
  PathLogFile:='';
  UOCmd.PathWalker.Reset;
  UOCmd.PathWalker.ResetOptions;
  UOCmd.PathLive.ResetOptions;
  UOCmd.PathLive.ClearLearned;
  UOCmd.PathLive.ClearObjects;
end;

// The facet rules and plans default to: PATH FROM's, else the character's.
function TEuoInterpreter.PathFacet : Integer;
begin
  if PathFromSet then Result:=PathFromF
  else if UOSel.Nr>0 then Result:=UOVar.CursKind
  else Result:=0;
end;

// Where a plan starts: PATH FROM's position, else the character's. False (and #PathState
// 'noclient') when neither is there.
function TEuoInterpreter.PathStart(out X, Y, Z, Dir, Facet : Integer) : Boolean;
begin
  Result:=True;
  if PathFromSet then
  begin
    X:=PathFromX;
    Y:=PathFromY;
    Z:=PathFromZ;
    Dir:=-1;
    Facet:=PathFromF;
    Exit;
  end;
  Result:=UOSel.Nr>0;
  if not Result then
  begin
    PathState:='noclient';
    Exit;
  end;
  X:=UOVar.CharPosX;
  Y:=UOVar.CharPosY;
  Z:=UOVar.CharPosZ;
  Dir:=UOVar.CharDir and 7;
  Facet:=UOVar.CursKind;
end;

procedure TEuoInterpreter.PathProc;
var
  Sub  : String;
  N    : Integer;
  T    : Cardinal;
  P   : TPathPlanner;
begin
  P:=UOCmd.PathPlanner;
  Sub:='';
  if ParList.Count>1 then Sub:=ParList[1].StrU;

  if Sub='FIND' then PathFindSub
  else if Sub='CAN' then PathCanSub
  else if Sub='CHECK' then PathCheckSub
  else if Sub='SET' then PathSetSub
  else if (Sub='BLOCK')or(Sub='UNBLOCK')or(Sub='AVOID') then PathAreaSub(Sub)
  else if Sub='LINK' then PathLinkSub
  else if Sub='GO' then PathGoSub
  else if Sub='WALK' then
  begin
    T:=0;
    if ParList.Count>2 then T:=ParseTicksOrSeconds(ParList[2],0)*50;
    PathWalkRun(False,False,T);
  end
  else if Sub='STEP' then PathWalkRun(False,True,0)
  else if Sub='STOP' then
  begin
    UOCmd.PathWalker.Stop;   // the client still finishes a PathFind it was given
    PathState:='stopped';
  end
  else if Sub='GET' then
  begin
    N:=0;
    if ParList[2].IntValid then N:=ParList[2].Int;
    if (N>=1) and (N<=PathCnt) and (N<=P.StepCount) then
    begin
      PathX:=P.Steps[N-1].X;
      PathY:=P.Steps[N-1].Y;
      PathZ:=P.Steps[N-1].Z;
      PathDir:=P.Steps[N-1].Dir;
      PathState:='ok';
    end
    else
    begin
      PathX:=0;
      PathY:=0;
      PathZ:=0;
      PathDir:=-1;
      PathState:='error: no step '+ParList[2].Str+' (1..'+IntToStr(PathCnt)+')';
    end;
  end
  else if Sub='FROM' then
  begin
    if ParList.Count=2 then
    begin
      PathFromSet:=False;
      PathState:='ok';
    end
    else if ParList[2].CardValid and ParList[3].CardValid and ParList[4].IntValid then
    begin
      PathFromF:=PathFacet;
      if ParList[5].CardValid then PathFromF:=ParList[5].Int;
      PathFromX:=ParList[2].Int;
      PathFromY:=ParList[3].Int;
      PathFromZ:=ParList[4].Int;
      PathFromSet:=True;
      PathState:='ok';
    end
    else PathState:='error: path from {x} {y} {z} [facet]';
  end
  else if Sub='CLEAR' then
  begin
    if UOCmd.PathClear(ParList[2].StrU) then PathState:='ok'   // the words are uo.dll's PathClear's
    else PathState:='error: path clear [blocks|avoid|links|learned|all]';
  end
  else PathState:='error: unknown path command: '+ParList[1].Str;
end;

// PATH FIND {x} {y} [z]: plans from PathStart, on the world model plus what the client holds
// around the character (the walker's live overlay) and the learned blocks (TUOCmd.PathPlan, the
// search uo.dll's GetPath runs too). As SqlProc does, the
// lock is released while the files are opened and the search runs, so the GUI never waits on it;
// the #Path* fields are only written once it is held again. The search stops on the Stop button
// (Brk). The goal is kept for PATH WALK and PATH STEP, and a walk in progress ends.
procedure TEuoInterpreter.PathFindSub;
var
  SX, SY, SZ, SDir, F : Integer;
  GX, GY, GZ          : Integer;
  HasZ, Ok            : Boolean;
  State               : String;
  P                   : TPathPlanner;
begin
  P:=UOCmd.PathPlanner;
  UOCmd.PathWalker.Reset;
  PathCnt:=0;
  P.StepCount:=0;
  if not(ParList[2].CardValid and ParList[3].CardValid) then
  begin
    PathState:='error: path find {x} {y} [z]';
    Exit;
  end;
  if not PathStart(SX,SY,SZ,SDir,F) then Exit;
  GX:=ParList[2].Int;
  GY:=ParList[3].Int;
  HasZ:=ParList[4].IntValid;
  GZ:=0;
  if HasZ then GZ:=ParList[4].Int;
  PathGoalX:=GX;
  PathGoalY:=GY;
  PathGoalZ:=GZ;
  PathGoalHasZ:=HasZ;
  PathGoalAcc:=P.AccuracyXY;
  PathGoalSet:=True;

  CS.EndWrite;
  try
    Ok:=UOCmd.PathPlan(F,SX,SY,SZ,GX,GY,GZ,HasZ,@Brk,State);
  finally
    CS.BeginWrite;
  end;

  PathState:=State;
  if Ok then
  begin
    PathCnt:=P.StepCount;
    PathX:=SX;
    PathY:=SY;
    PathZ:=SZ;
    PathDir:=-1;
    if PathCnt>0 then
    begin
      PathX:=P.Steps[PathCnt-1].X;
      PathY:=P.Steps[PathCnt-1].Y;
      PathZ:=P.Steps[PathCnt-1].Z;
      PathDir:=P.Steps[PathCnt-1].Dir;
    end;
  end
  else P.StepCount:=0;
end;

// PATH CAN {x} {y} [z]: can a character stand there (nearest height to z, default the start's)?
// Asked of the world model plus what the client holds around the character, as PATH FIND
// (TUOCmd.PathStand, which uo.dll's PathCan asks too).
procedure TEuoInterpreter.PathCanSub;
var
  SX, SY, SZ, SDir, F : Integer;
  X, Y, Z             : Integer;
  State               : String;
  Ok                  : Boolean;
begin
  if not(ParList[2].CardValid and ParList[3].CardValid) then
  begin
    PathState:='error: path can {x} {y} [z]';
    Exit;
  end;
  if not PathStart(SX,SY,SZ,SDir,F) then Exit;
  X:=ParList[2].Int;
  Y:=ParList[3].Int;
  Z:=SZ;
  if ParList[4].IntValid then Z:=ParList[4].Int;

  Ok:=UOCmd.PathStand(F,X,Y,Z,State);
  PathState:=State;
  if not Ok and (State<>'blocked') then Exit;   // nomap or an error: the #Path* fields stay
  PathX:=X;
  PathY:=Y;
  PathZ:=0;
  PathDir:=-1;
  if Ok then PathZ:=Z;
end;

// PATH CHECK {n} | {x} {y} [z] [dir]: the client's own step check (TUOEvent.StepInfo, the tile
// query BlockInfo calls), which sees everything the client holds. {n}: step n of the last plan,
// from the step before it (or the plan's start) in its direction, and for a diagonal its two
// flanks as well, as the walker asks it. Else: the step onto x,y in dir (default 0, north, as
// BlockInfo) from the tile behind it, at height z (default #CharPosZ). #PathX/#PathY: the tile
// asked about, or the flank that refused; #PathZ: the height the client lands it at (0 when it
// refuses); #PathDir: the direction. #PathState: ok, blocked, noclient, or nocheck (no address for
// this client, or no answer). #PathCnt is left alone.
procedure TEuoInterpreter.PathCheckSub;
var
  Q          : TStepChecks;
  P          : TPathPlanner;
  N, i, d, t : Integer;
  X, Y, Z    : Integer;
  Raw        : Boolean;
begin
  P:=UOCmd.PathPlanner;
  PathX:=0;
  PathY:=0;
  PathZ:=0;
  PathDir:=-1;
  Raw:=ParList.Count>3;
  if Raw then
  begin
    if not(ParList[2].CardValid and ParList[3].CardValid) or (ParList.Count>6) or
      ((ParList.Count>4) and not ParList[4].IntValid) or
      ((ParList.Count>5) and not(ParList[5].CardValid and (ParList[5].Int<=7))) then
    begin
      PathState:='error: path check {n} | {x} {y} [z] [dir]';
      Exit;
    end;
  end
  else if not ParList[2].IntValid or (ParList.Count<>3) then
  begin
    PathState:='error: path check {n} | {x} {y} [z] [dir]';
    Exit;
  end
  else if (ParList[2].Int<1) or (ParList[2].Int>P.StepCount) then
  begin
    PathState:='error: no step '+ParList[2].Str+' (1..'+IntToStr(P.StepCount)+')';
    Exit;
  end
  else if P.Steps[ParList[2].Int-1].Dir=PATH_DIR_LINK then
  begin
    PathState:='error: step '+ParList[2].Str+' is a link';
    Exit;
  end;
  if UOSel.Nr=0 then
  begin
    PathState:='noclient';
    Exit;
  end;

  if Raw then
  begin
    SetLength(Q,1);
    Q[0].X:=ParList[2].Int;
    Q[0].Y:=ParList[3].Int;
    Q[0].Z:=UOVar.CharPosZ;
    if ParList.Count>4 then Q[0].Z:=ParList[4].Int;
    Q[0].Dir:=0;
    if ParList.Count>5 then Q[0].Dir:=ParList[5].Int;
  end
  else
  begin
    N:=ParList[2].Int;
    X:=P.StartX;
    Y:=P.StartY;
    Z:=P.StartZ;
    if N>1 then
    begin
      X:=P.Steps[N-2].X;
      Y:=P.Steps[N-2].Y;
      Z:=P.Steps[N-2].Z;
    end;
    d:=P.Steps[N-1].Dir and 7;
    if Odd(d) then SetLength(Q,3)
    else SetLength(Q,1);
    Q[0].X:=P.Steps[N-1].X;
    Q[0].Y:=P.Steps[N-1].Y;
    Q[0].Z:=Z;
    Q[0].Dir:=d;
    for i:=1 to High(Q) do
    begin
      if i=1 then t:=(d+1) and 7
      else t:=(d+7) and 7;
      Q[i].X:=X+DirX[t];
      Q[i].Y:=Y+DirY[t];
      Q[i].Z:=Z;
      Q[i].Dir:=t;
    end;
  end;

  if not EventObj.StepInfo(Q) then
  begin
    PathState:='nocheck';
    Exit;
  end;
  i:=0;
  while (i<Length(Q)) and (Q[i].NewZ<>-128) do Inc(i);
  PathDir:=Q[0].Dir;
  if i<Length(Q) then
  begin
    PathX:=Q[i].X;
    PathY:=Q[i].Y;
    PathState:='blocked';
  end
  else
  begin
    PathX:=Q[0].X;
    PathY:=Q[0].Y;
    PathZ:=Q[0].NewZ;
    PathState:='ok';
  end;
end;

// PATH SET {option} {value}. Costs are in hundredths of a step; timeout and blocktime as WAIT
// (ticks, or seconds with an s).
procedure TEuoInterpreter.PathSetSub;
var
  Opt : String;
  Val : String;
  V   : Int64;
  P   : TPathPlanner;
  W   : TPathWalker;
begin
  P:=UOCmd.PathPlanner;
  W:=UOCmd.PathWalker;
  Opt:=ParList[2].StrU;
  Val:=ParList[3].StrU;
  if Opt='MODE' then
  begin
    if Val='AUTO' then W.Mode:=wmAuto
    else if Val='CLIENT' then W.Mode:=wmClient
    else if Val='STEPS' then W.Mode:=wmSteps
    else
    begin
      PathState:='error: path set mode auto|client|steps';
      Exit;
    end;
    PathState:='ok';
    Exit;
  end;

  if Opt='MOBILES' then
  begin
    if Val='BLOCK' then UOCmd.PathLive.IgnoreMobiles:=False
    else if Val='IGNORE' then UOCmd.PathLive.IgnoreMobiles:=True
    else
    begin
      PathState:='error: path set mobiles block|ignore';
      Exit;
    end;
    PathState:='ok';
    Exit;
  end;

  if Opt='DOORS' then
  begin
    if (Val='ON')or(ParList[3].IntValid and (ParList[3].Int<>0)) then
    begin
      UOCmd.PathLive.OpenDoors:=True;
      UOCmd.PathLive.OpenHouseDoors:=False;
    end
    else if Val='ALL' then
    begin
      UOCmd.PathLive.OpenDoors:=True;
      UOCmd.PathLive.OpenHouseDoors:=True;
    end
    else if (Val='OFF')or(ParList[3].IntValid and (ParList[3].Int=0)) then
    begin
      UOCmd.PathLive.OpenDoors:=False;
      UOCmd.PathLive.OpenHouseDoors:=False;
    end
    else
    begin
      PathState:='error: path set doors on|off|all';
      Exit;
    end;
    PathState:='ok';
    Exit;
  end;

  if Opt='LOG' then
  begin
    if Val='OFF' then PathLogFile:=''
    else if Val='' then
    begin
      PathState:='error: path set log {file}|off';
      Exit;
    end
    else
    begin
      PathLogFile:=ParList[3].Str;
      if ExtractFileDrive(PathLogFile)='' then PathLogFile:=ExtractFilePath(ParamStr(0))+PathLogFile;
    end;
    PathState:='ok';
    Exit;
  end;

  if Opt='BLOCKTIME' then
  begin
    if not(ParList[3].CardValid or (Pos('S',Val)>0)) then
    begin
      PathState:='error: path set blocktime {time}';
      Exit;
    end;
    W.BlockLifeMs:=ParseTicksOrSeconds(ParList[3],0)*50;
    PathState:='ok';
    Exit;
  end;

  if Opt='DIFS' then
  begin
    if (ParList[3].StrU='ON')or(ParList[3].IntValid and (ParList[3].Int<>0)) then UOCmd.PathDifs:=True
    else if (ParList[3].StrU='OFF')or(ParList[3].IntValid and (ParList[3].Int=0)) then UOCmd.PathDifs:=False
    else
    begin
      PathState:='error: path set difs on|off';
      Exit;
    end;
    PathState:='ok';
    Exit;
  end;

  if Opt='TIMEOUT' then
  begin
    if not(ParList[3].CardValid or (Pos('S',ParList[3].StrU)>0)) then
    begin
      PathState:='error: path set timeout {time}';
      Exit;
    end;
    P.TimeoutMs:=ParseTicksOrSeconds(ParList[3],0)*50;
    PathState:='ok';
    Exit;
  end;

  if not ParList[3].IntValid or (ParList[3].Int<0) then
  begin
    PathState:='error: path set '+LowerCase(Opt)+' needs a number of 0 or more';
    Exit;
  end;
  V:=ParList[3].Int;
  if V>MaxInt then V:=MaxInt;
  // The planner's numbers and DOORCOST are set as uo.dll's PathSet sets them; the walker's here.
  if not UOCmd.PathSetNumber(Opt,V) then
  begin
    if Opt='CHECK' then W.CheckDist:=V
    else if Opt='LEAD' then
    begin
      if V<1 then
      begin
        PathState:='error: path set lead needs a number of 1 or more';
        Exit;
      end;
      W.MaxDist:=V;
    end
    else
    begin
      PathState:='error: unknown path option: '+ParList[2].Str;
      Exit;
    end;
  end;
  PathState:='ok';
end;

// PATH BLOCK|UNBLOCK {x} {y} [{x2} {y2}] [facet], PATH AVOID {x} {y} {x2} {y2} {cost} [facet].
procedure TEuoInterpreter.PathAreaSub(const Sub : String);
var
  N, i, F : Integer;
  Nums    : array[0..5] of Integer;
  P       : TPathPlanner;
begin
  P:=UOCmd.PathPlanner;
  N:=ParList.Count-2;
  for i:=0 to 5 do
  begin
    Nums[i]:=0;
    if i<N then
    begin
      if not ParList[i+2].IntValid then N:=-1
      else Nums[i]:=ParList[i+2].Int;
    end;
    if N<0 then Break;
  end;

  F:=PathFacet;
  if Sub='AVOID' then
  begin
    if (N<5) or (N>6) then
    begin
      PathState:='error: path avoid {x} {y} {x2} {y2} {cost} [facet]';
      Exit;
    end;
    if N=6 then F:=Nums[5];
    P.AddAvoid(F,Nums[0],Nums[1],Nums[2],Nums[3],Nums[4]);
    PathState:='ok';
    Exit;
  end;

  if (N<2) or (N>5) then
  begin
    PathState:='error: path '+LowerCase(Sub)+' {x} {y} [{x2} {y2}] [facet]';
    Exit;
  end;
  if N<=3 then
  begin
    if N=3 then F:=Nums[2];
    Nums[2]:=Nums[0];
    Nums[3]:=Nums[1];
  end
  else if N=5 then F:=Nums[4];
  if Sub='BLOCK' then P.AddBlock(F,Nums[0],Nums[1],Nums[2],Nums[3])
  else P.RemoveBlocks(F,Nums[0],Nums[1],Nums[2],Nums[3]);
  PathState:='ok';
end;

// PATH GO {x} {y} [z] [accuracy] [timeout]: plans from the character and walks there, waiting
// until the walk ends, as MOVE does (the timeout as MOVE's: ticks, or seconds with an s; none by
// default). The accuracy defaults to PATH SET ACCURACY's.
procedure TEuoInterpreter.PathGoSub;
var
  TOut : Cardinal;
begin
  if not(ParList[2].CardValid and ParList[3].CardValid) or
    ((ParList.Count>4) and not ParList[4].IntValid) or
    ((ParList.Count>5) and not ParList[5].CardValid) then
  begin
    PathState:='error: path go {x} {y} [z] [accuracy] [timeout]';
    Exit;
  end;
  PathGoalX:=ParList[2].Int;
  PathGoalY:=ParList[3].Int;
  PathGoalHasZ:=ParList.Count>4;
  PathGoalZ:=0;
  if PathGoalHasZ then PathGoalZ:=ParList[4].Int;
  PathGoalAcc:=UOCmd.PathPlanner.AccuracyXY;
  if ParList.Count>5 then PathGoalAcc:=ParList[5].Int;
  PathGoalSet:=True;
  TOut:=0;
  if ParList.Count>6 then TOut:=ParseTicksOrSeconds(ParList[6],0)*50;
  PathWalkRun(True,False,TOut);
end;

// The walk behind GO, WALK and STEP (UOCmd.PathWalker, pathwalk.pas). Fresh: plan anew from the
// character (GO); else walk on: the walk STEP started, or the last plan (PATH FIND's), toward
// the goal it was made for. OneTick: one round, no waiting (STEP); else until the walk ends or
// TimeOut ms (0 = none) run out. Every wait is a Delay, so Stop and Pause work.
procedure TEuoInterpreter.PathWalkRun(Fresh, OneTick : Boolean; TimeOut : Cardinal);
var
  W  : TPathWalker;
  St : TWalkState;
begin
  W:=UOCmd.PathWalker;
  if UOSel.Nr=0 then
  begin
    W.Reset;
    PathState:='noclient';
    Exit;
  end;
  if PathCli=nil then PathCli:=TEuoWalkClient.Create(Self);
  if PathLogFile<>'' then W.OnLog:=PathLogLine
  else W.OnLog:=nil;
  try
    if UOCmd.PathSource(UOVar.CursKind)=nil then
    begin
      W.Reset;
      PathState:='nomap';
      Exit;
    end;
    if Fresh or (W.State<>wsWalking) then
    begin
      if not PathGoalSet then
      begin
        PathState:='error: nothing to walk: path find or path go first';
        Exit;
      end;
      if not W.Start(PathCli,PathGoalX,PathGoalY,PathGoalZ,PathGoalHasZ,PathGoalAcc,not Fresh) then
      begin
        if W.State=wsBlocked then PathState:=PathResultName(W.PlanResult)
        else PathState:=WalkStateName(W.State);
        PathShowRoute;
        Exit;
      end;
    end;
    if OneTick then St:=W.Tick(PathCli)
    else St:=W.Run(PathCli,TimeOut);
  except
    on E: Exception do
    begin
      W.Reset;
      PathState:='error: '+E.Message;
      Exit;
    end;
  end;
  PathState:=WalkStateName(St);
  PathShowRoute;
end;

// PATH SET LOG: one line of the walker's at the end of the file. A file that can't be written ends
// the logging rather than the script.
procedure TEuoInterpreter.PathLogLine(const Line : String);
var
  F : TextFile;
begin
  try
    AssignFile(F,PathLogFile);
    if FileExists(PathLogFile) then Append(F)
    else Rewrite(F);
    WriteLn(F,Line);
    CloseFile(F);
  except
    PathLogFile:='';
  end;
end;

// #PathCnt and #PathX..#PathDir show the route being walked, which changes when the walker
// replans, as PATH FIND shows its plan: the number of steps and the last one.
procedure TEuoInterpreter.PathShowRoute;
var
  P : TPathPlanner;
begin
  P:=UOCmd.PathPlanner;
  PathCnt:=P.StepCount;
  if PathCnt=0 then Exit;
  PathX:=P.Steps[PathCnt-1].X;
  PathY:=P.Steps[PathCnt-1].Y;
  PathZ:=P.Steps[PathCnt-1].Z;
  PathDir:=P.Steps[PathCnt-1].Dir;
end;

// PATH LINK {x} {y} {z} {x2} {y2} {z2} [cost] [facet]: a one-way jump, cost 100 (a step) by default.
procedure TEuoInterpreter.PathLinkSub;
var
  N, i, F, Cost : Integer;
  Nums          : array[0..7] of Integer;
begin
  N:=ParList.Count-2;
  if (N<6) or (N>8) then N:=-1;
  for i:=0 to N-1 do
    if not ParList[i+2].IntValid then
    begin
      N:=-1;
      Break;
    end
    else Nums[i]:=ParList[i+2].Int;
  if N<0 then
  begin
    PathState:='error: path link {x} {y} {z} {x2} {y2} {z2} [cost] [facet]';
    Exit;
  end;
  Cost:=PATH_STEP_COST;
  if N>=7 then Cost:=Nums[6];
  F:=PathFacet;
  if N=8 then F:=Nums[7];
  UOCmd.PathPlanner.AddLink(F,Nums[0],Nums[1],Nums[2],Nums[3],Nums[4],Nums[5],Cost);
  PathState:='ok';
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.CmpPixProc;
var
  TF   : Boolean;
begin
  if ParList.Count<2 then Exit;
  if not((ParList[1].Int>=0) and (ParList[1].Int<1001)) then Exit;

  TF:=True;
  if ParList.Count>2 then
    TF:=ParList[2].StrU<>'F';

  // Port change (2026-12-13): reads through UOCmd.GetPix, as SAVEPIX does, so both see a window GetPixel
  // can't read (uo\uopixels.pas). It was StdCmd.GetPix(UOSel.HWnd,X,Y), the same GetDC + GetPixel.
  with PixData[ParList[1].Int] do
    if (UOCmd.GetPix(X,Y)=Col) xor TF then
  begin
    if ParList.Count>3 then
      if ParList[3].IntValid then
    begin
      NextLine:=NextLine+ParList[3].Int;
      Exit;
    end;
    NextLine:=NextLine+ScanForBlock;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.SavePixProc;
begin
  if ParList.Count<4 then Exit;
  if not((ParList[1].CardValid) and (ParList[2].CardValid)
    and (ParList[3].Int>=0) and (ParList[3].Int<1001)) then Exit;

  with PixData[ParList[3].Int] do
  begin
    X:=ParList[1].Int;
    Y:=ParList[2].Int;

    if ParList.Count>4 then
      if ParList[4].CardValid then
    begin
      Col:=ParList[4].Int;
      Exit;
    end;

    Col:=UOCmd.GetPix(ParList[1].Int,ParList[2].Int);
    PixCol:=Col;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
/// UO Procs ///////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////

procedure TEuoInterpreter.IgnoreContProc;
var
  s : String;
  c : Cardinal;
  b : Boolean;
begin
  if ParList.Count<2 then Exit;
  s:=ParList[1].StrU;
  if s='RESET' then
  begin
    UOVar.IgnoreCont(0);
    Exit;
  end;

  c:=Sys26ToCard(s,b);
  if b and (c<$10000) then
  begin
    if c>0 then UOVar.IgnoreCont(c); // Only accept RESET, not YC!
  end
  else UOVar.IgnoreCont(s);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.ExEventProc;
var
  iBuf  : Integer;
  iBuf2 : Integer;
  s     : String;
begin
  if ParList[1].StrU='DROPPD' then
    EventObj.ExEv_DropPD;

  if ParList[1].StrU='DRAG' then
  begin
    iBuf:=ParList[3].Int;
    if iBuf<1 then iBuf:=1;
    EventObj.ExEv_Drag(Sys26ToCard(ParList[2].Str),iBuf);
  end;

  if ParList[1].StrU='DROPC' then
  begin
    iBuf:=ParList[3].Int;
    iBuf2:=ParList[4].Int;
    if iBuf<0 then iBuf:=-1;
    if iBuf2<0 then iBuf2:=-1;
    EventObj.ExEv_DropC(Sys26ToCard(ParList[2].Str),iBuf,iBuf2);
  end;

  if ParList[1].StrU='POPUP' then
  begin
    EventObj.ExEv_PopUp(Sys26ToCard(ParList[2].Str),0,0);
  end;

  if ParList[1].StrU='DROPG' then
    if ParList[2].CardValid and ParList[3].CardValid then
  begin
    iBuf:=-1000;
    if ParList[4].IntValid then
      iBuf:=ParList[4].Int;
    EventObj.ExEv_DropG(ParList[2].Int,ParList[3].Int,iBuf);
  end;

  if ParList[1].StrU='SKILLLOCK' then
  begin
    iBuf:=-1;
    if ParList[3].StrU='UP'     then iBuf:=0;
    if ParList[3].StrU='DOWN'   then iBuf:=1;
    if ParList[3].StrU='LOCKED' then iBuf:=2;
    if iBuf=-1 then Exit;
    EventObj.ExEv_SkillLock(ParList[2].Str,iBuf);
  end;

  if ParList[1].StrU='STATLOCK' then
  begin
    iBuf:=-1;
    if ParList[3].StrU='UP'     then iBuf:=0;
    if ParList[3].StrU='DOWN'   then iBuf:=1;
    if ParList[3].StrU='LOCKED' then iBuf:=2;
    if iBuf=-1 then Exit;
    EventObj.ExEv_StatLock(ParList[2].Str,iBuf);
  end;

  if ParList[1].StrU='RENAMEPET' then
  begin
    // Port change (EuoTextEncoding): the name field of the packet is Latin-1 (ModernUO reads it so).
    EventObj.ExEv_RenamePet(Sys26ToCard(ParList[2].Str),Utf8ToLatin1(ParList[3].Str));
  end;

  if ParList[1].StrU='EQUIP' then
  begin
    s:=ExEventEquipPacket(ParList);   // port: the original's loop and packet, moved there
    if s<>'' then EventObj.ExEv_Custom(s);
  end;

  if ParList[1].StrU='GUMPREPLY' then GumpReplyProc;   // port addition

end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.EventProc;
var
  Cnt : Integer;
begin
  if ParList.Count<3 then Exit;

  if ParList[1].StrU='PROPERTY' then
    EventObj.EvProperty(Sys26ToCard(ParList[2].Str));

  if ParList[1].StrU='DRAG' then
    EventObj.Drag(Sys26ToCard(ParList[2].Str));

  // Port change (EuoTextEncoding): SYSMESSAGE and EXMSG hand the client 8-bit text, so the
  // script's UTF-8 goes in as one byte per letter (Latin-1), as 1.5's text did.
  if ParList[1].StrU='SYSMESSAGE' then
    EventObj.SysMessage(Utf8ToLatin1(GetParStr(2)),SysMsgCol);

  if ParList[1].StrU='MACRO' then
    if ParList[2].CardValid then
  begin
    Cnt:=0;
    if ParList.Count>3 then
      if ParList[3].CardValid then
        Cnt:=ParList[3].Int;
    EventObj.Macro(ParList[2].Int,Cnt,GetParStr(4));
  end;

  if ParList[1].StrU='CONTTOP' then
    EventObj.ContTop(ParList[2].Int);

  if ParList[1].StrU='STATBAR' then
    EventObj.StatBar(Sys26ToCard(ParList[2].Str));

  if ParList.Count<4 then Exit;

  if ParList[1].StrU='SKILLLOCK' then
  begin
    Cnt:=-1;
    if ParList[3].StrU='UP'     then Cnt:=0;
    if ParList[3].StrU='DOWN'   then Cnt:=1;
    if ParList[3].StrU='LOCKED' then Cnt:=2;
    if Cnt=-1 then Exit;
    EventObj.ExEv_SkillLock(ParList[2].Str,Cnt);
  end;

  if ParList[1].StrU='PATHFIND' then
    if ParList[2].CardValid and ParList[3].CardValid then
  begin
    if ParList.Count>4 then Cnt:=ParList[4].Int
    else Cnt:=UOVar.CharPosZ;
    EventObj.Pathfind(ParList[2].Int,ParList[3].Int,Cnt);
  end;

  if ParList.Count<6 then Exit;

  if ParList[1].StrU='EXMSG' then
    if ParList[3].CardValid and ParList[4].CardValid then
      EventObj.ExMsg(Sys26ToCard(ParList[2].Str),ParList[3].Int,
        ParList[4].Int,Utf8ToLatin1(ReplaceStr(GetParStr(5),'$',#13#10)));
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.TileProc;
var
  Cnt : Integer;
begin
  if ParList.Count<2 then Exit;

  if ParList[1].StrU='INIT' then
    if ParList.Count<3 then UOCmd.TileInit
    else UOCmd.TileInit(ParList[2].StrU='NOOVERRIDES');

  if ParList.Count<4 then Exit;

  if ParList[1].StrU='CNT' then
    if ParList[2].CardValid and ParList[3].CardValid then
  begin
    Cnt:=-1;
    if ParList.Count>4 then
      if ParList[4].CardValid then
        Cnt:=ParList[4].Int;
    TileCount:=UOCmd.TileCnt(ParList[2].Int,ParList[3].Int,Cnt);
  end;

  if ParList.Count<5 then Exit;

  if ParList[1].StrU='GET' then if ParList[2].CardValid
    and ParList[3].CardValid and ParList[4].CardValid then
  begin
    Cnt:=-1;
    if ParList.Count>5 then
      if ParList[5].CardValid then
        Cnt:=ParList[5].Int;
    UOCmd.TileGet(ParList[2].Int,ParList[3].Int,ParList[4].Int,Cnt);
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.SetShopItemProc;
begin
  if ParList.Count<3 then Exit;
  if not ParList[2].CardValid then Exit;
  UOCmd.SetShopItem(Sys26ToCard(ParList[1].StrU),ParList[2].Int);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.GetShopInfoProc;
begin
  UOCmd.GetShopInfo;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.IgnoreItemProc;
var
  sList : String;
  sBuf  : String;
  Cnt   : Integer;
begin
  if ParList.Count<2 then Exit;
  sList:='';
  if ParList.Count>2 then
    sList:=ParList[2].StrU;

  if ParList[1].StrU<>'RESET' then
  repeat
    sBuf:=ParList[1].StrU;
    Cnt:=Pos('_',sBuf);
    if Cnt>0 then sBuf:=Copy(sBuf,1,Cnt-1);
    Delete(ParList[1].StrU,1,Cnt);
    UOCmd.IgnoreItem(Sys26ToCard(sBuf), sList);
  until Cnt<1
  else UOCmd.IgnoreItemReset(sList);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.FindItemProc;
const
  CLEAR     = 0;
  ITEMID    = 1;
  ITEMTYPE  = 2;
  CONTAINER = 3;
  GROUND    = 4;
var
  i        : Integer;
  s1,s2    : String;
  c        : Cardinal;
  b        : Boolean;
begin
  if ParList.Count<2 then Exit;

  c:=0;
  s1:='';
  s2:='';
  FindInd:=1;
  if ParList.Count>2 then
  begin
    if ParList[2].CardValid then
      FindInd:=ParList[2].Int;

    s1:=ParList[ParList.Count-1].StrU;
    i:=Pos('_',s1);
    if i>0 then
      s2:=Copy(s1,i+1,9999);
    Delete(s1,i,9999);

    c:=SToCDef(s2,0,b);
    if not b then
      c:=Sys26ToCard(s2);
  end;

  UOCmd.ScanItems(Pos('A',s1)=0);

  if Pos('C',s1)>0 then
    if s2='' then UOCmd.FilterItems(CONTAINER)
    else UOCmd.FilterItems(CONTAINER,c);
  if Pos('G',s1)>0 then
    if s2='' then UOCmd.FilterItems(GROUND)
    else UOCmd.FilterItems(GROUND,c);

  s1:=ParList[1].StrU;
  if Pos('*',s1)<1 then
  repeat
    i:=Pos('_',s1);
    if i>0 then
    begin
      s2:=Copy(s1,1,i-1);
      Delete(s1,1,i);
    end
    else s2:=s1;
    c:=Sys26ToCard(s2);
    UOCmd.FilterItems(ITEMTYPE,c);
    UOCmd.FilterItems(ITEMID,c);
  until i<1;

  UOCmd.GetItem(FindInd-1);

  if UOCmd.ItemRes.ItemKind=-1 then
  begin
    UOCmd.ItemRes.ItemID:=85;
    UOCmd.ItemRes.ItemType:=85;
  end;
  if UOCmd.ItemRes.ContID=0 then
    UOCmd.ItemRes.ContID:=85;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.UOXLProc;
begin
  if ParList.Count<2 then Exit;
  if ParList[1].StrU='NEW' then
    UOCmd.OpenClient(True);
  if ParList[1].StrU='SWAP' then
    with UOSel do
      SelectClient(Nr mod Cnt+1);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.HideItemProc;
var
  ID      : Cardinal;
  ConvRes : Boolean;
begin
  if ParList.Count<2 then Exit;
  ID:=Sys26ToCard(ParList[1].StrU,ConvRes);
  if ConvRes then UOCmd.HideItem(ID);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.DeleteJournalProc;
begin
  DJournal:=DJournalSave;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.UpdateJournal;
begin
  if UOCmd.ScanJournal(UOCmd.JournalRef) then
    JIndex:=JIndex+UOCmd.JournalCnt
  else JIndex:=1000;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.ScanJournalProc;
var
  c,d : Cardinal;
begin
  UOCmd.JournalStr:='';
  UpdateJournal;

  // read parameter
  c:=1;
  if ParList.Count>1 then
    if ParList[1].Int>0 then
      c:=ParList[1].Int;

  // calculate line number
  if c>500 then c:=JIndex-c
  else Dec(c);
  if c>99 then Exit;

  // line deleted?
  d:=JIndex-c;
  if DJournal>=d then Exit;

  // return result
  DJournalSave:=d;
  UOCmd.GetJournal(c);
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition. FindJournal {since} {color} {timeout} {text} [text...]: the oldest line since the
// bookmark with that colour and any of the texts (EuoJournalSearch), polled every tick up to the
// timeout. The waiting rules are WaitForProc's: Pause isn't counted and Stop leaves the results as
// they were. A match counts as the line last read, so DELETEJOURNAL right after it hides it, as
// after SCANJOURNAL. With no text nothing could match, so it doesn't wait.
procedure TEuoInterpreter.FindJournalProc;
var
  Since, Color : Int64;
  ColorAny     : Boolean;
  Ticks        : Cardinal;
  Texts        : Array of String;
  Cnt          : Integer;
  Found        : Cardinal;
  Start        : QWord;
  PausedMs     : QWord;
begin
  Found:=0;
  if ParList.Count>4 then
  begin
    Since:=0;
    if ParList[1].IntValid then Since:=ParList[1].Int;
    ColorAny:=ParList[2].Str=JOURNAL_ANY;
    Color:=-1;
    if ParList[2].IntValid then Color:=ParList[2].Int;
    Ticks:=ParseTicksOrSeconds(ParList[3],40);
    SetLength(Texts,ParList.Count-4);
    for Cnt:=0 to High(Texts) do
      Texts[Cnt]:=ParList[Cnt+4].Str;

    Start:=GetTickCount64;
    PausedMs:=0;
    repeat
      UpdateJournal;
      Found:=JournalSearch(Since,JIndex,DJournal,JournalEntryUtf8,ColorAny,Color,Texts);
      if Found>0 then Break;
      if GetTickCount64-Start-PausedMs>=QWord(Ticks)*50 then Break;

      if not DelayCountPause(50,PausedMs) then Exit;
    until False;
  end;

  JFound:=IntToStr(Found);
  if Found>0 then
  begin
    DJournalSave:=Found;
    UOCmd.GetJournal(JIndex-Found);
  end
  else UOCmd.GetJournal(High(Cardinal));   // past the end: clears #Journal and #JColor
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition (EuoTextEncoding): a journal line as FINDJOURNAL compares it, in UTF-8 like the
// script's texts and like #Journal reads it.
function TEuoInterpreter.JournalEntryUtf8(Index : Cardinal; out Txt : String; out Col : Cardinal) : Boolean;
begin
  Result:=UOCmd.JournalEntry(Index,Txt,Col);
  Txt:=Latin1ToUtf8(Txt);
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition (MOVEITEM): the mover's view of the client (EuoItemMove.TMoveClient), through this
// interpreter: the object list (TUOCmd.ItemSnapshot, which leaves FINDITEM's results alone), the
// cursor (#LLiftedKind), the drag and drop packets of EXEVENT DRAG and DROPC, and Delay (so Stop and
// Pause work). Time spent paused is left out of Now. Nothing here reads the journal.
type
  TEuoMoveClient = class(TMoveClient)
  private
    Interp   : TEuoInterpreter;
    PausedMs : QWord;
    Snap     : TItemSnaps;
  public
    constructor Create(AInterp : TEuoInterpreter);
    function  Snapshot(var Objs : TMoveObjs) : Boolean; override;
    function  Holding : Boolean; override;
    function  CharID : Cardinal; override;
    function  Lift(ID, Amount : Cardinal) : Boolean; override;
    procedure Drop(ID, Dest : Cardinal; X, Y : Integer); override;
    function  Now : QWord; override;
    function  Wait(Ms : Cardinal) : Boolean; override;
  end;

constructor TEuoMoveClient.Create(AInterp : TEuoInterpreter);
begin
  inherited Create;
  Interp:=AInterp;
  PausedMs:=0;
end;

function TEuoMoveClient.Snapshot(var Objs : TMoveObjs) : Boolean;
var
  i : Integer;
begin
  SetLength(Objs,0);
  Result:=(Interp.UOSel.Nr>0) and Interp.UOCmd.ItemSnapshot(Snap);
  if not Result then Exit;
  SetLength(Objs,Length(Snap));
  for i:=0 to High(Snap) do
  begin
    Objs[i].ID:=Snap[i].ID;
    Objs[i].Typ:=Snap[i].Typ;
    Objs[i].Kind:=Snap[i].Kind;
    Objs[i].Cont:=Snap[i].Cont;
    Objs[i].Stack:=Snap[i].Stack;
  end;
end;

// Anything but 0 counts: a drop would move what hangs on the cursor, so in doubt nothing starts.
function TEuoMoveClient.Holding : Boolean;
begin
  Result:=Interp.UOVar.LLiftedKind<>0;
end;

function TEuoMoveClient.CharID : Cardinal;
begin
  Result:=Interp.UOVar.CharID;
end;

// ExEv_Drag sets the drag ID only once it has found the item in the client's list; cleared first, it
// says whether the drag was sent for this item.
function TEuoMoveClient.Lift(ID, Amount : Cardinal) : Boolean;
begin
  Interp.EventObj.LastDragID:=0;
  Interp.EventObj.ExEv_Drag(ID,Amount);
  Result:=Interp.EventObj.LastDragID=ID;
end;

// The drop packet names the item (the shard drops what it holds whatever the name; see EuoItemMove).
procedure TEuoMoveClient.Drop(ID, Dest : Cardinal; X, Y : Integer);
begin
  Interp.EventObj.LastDragID:=ID;
  Interp.EventObj.ExEv_DropC(Dest,X,Y);
end;

function TEuoMoveClient.Now : QWord;
begin
  Result:=GetTickCount64-PausedMs;
end;

function TEuoMoveClient.Wait(Ms : Cardinal) : Boolean;
begin
  Result:=Interp.DelayCountPause(Ms,PausedMs);
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition. MoveItem {id} {destination} [amount|all] [x y]: moves the item (without an amount, or
// with ALL, the whole stack) into the destination, at x,y inside it when given (after an amount), and
// sets #MoveRes to what happened (EuoItemMove.MoveResText). Bad words set 'error' and send nothing.
// Stop leaves #MoveRes as it was, as for WAITFOR.
procedure TEuoInterpreter.MoveItemProc;
var
  ID, Dest : Cardinal;
  Amount   : Cardinal;
  X, Y     : Integer;
  Cli      : TEuoMoveClient;
  Res      : TMoveRes;
  Was      : String;
begin
  Was:=MoveRes;
  MoveRes:='error';
  if not MoveItemArgs(ParList,ID,Dest,Amount,X,Y) then Exit;

  Cli:=TEuoMoveClient.Create(Self);
  try
    Res:=RunMove(Cli,ID,Dest,Amount,X,Y);
  finally
    Cli.Free;
  end;
  if Res=mrStopped then MoveRes:=Was
  else MoveRes:=MoveResText(Res);
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition. ScanBuffs [iconID]: snapshot of the client's buff bar (optionally only the
// buffs with that icon id), the first one selected; #BuffIndex walks the snapshot like
// #FindIndex walks FindItem's. Reads nothing but client memory; on a client whose layout is not
// known (or with the buff window closed) the snapshot is empty and #BuffCnt is 0.
// Port addition. SCANPROPS: the tooltip text of every item the last FINDITEM found, from the client's
// property cache (uopropscan.pas), for #FindProp. Items the cache can't answer yet are asked for in one
// go and waited for while answers keep coming; see uoprops.PropScan.
procedure TEuoInterpreter.ScanPropsProc;
begin
  ScanItemProps(UOCmd,EventObj,UOSel.CstDB,Delay,FProps);
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition. PROP {verb} ...: an item's property lines (EuoPropLines has the rules, the site's
// commands/prop.md the reference). COUNT / GET / FIND / CLILOC {item} ... read the item now
// (uopropscan.ReadItemView: from the client's tooltip cache, or asked for and waited for as SCANPROPS does)
// and answer in #PropRes. FILTER {condition} reads every item of the last FINDITEM in one go, storing their
// texts for #FindProp as SCANPROPS does, keeps those for which the condition holds and selects the first, as
// FINDITEM ends (the same lines as FindItemProc's end, which stays as it is). The condition's words are the
// rest of the line after variables and glue, cut again at spaces (GetParStr, as EXEVENT GUMPREPLY re-splits).
// A broken line reads nothing and answers N/A; a FILTER without an '@' word changes nothing.
procedure TEuoInterpreter.PropProc;
var
  Verb   : String;
  Params : array of String;
  I      : Integer;
  Words  : TPropWords;
  Views  : TPropViewStore;
  V      : TPropView;
  IDs    : TPropIDs;
  Keep   : TPropIDs;
begin
  PropRes:='N/A';
  if ParList.Count<2 then Exit;
  Verb:=ParList[1].StrU;
  if Verb='FILTER' then
  begin
    Words:=PropFilterWords(GetParStr(2));
    if not PropFilterHasValue(Words) then Exit;
    IDs:=UOCmd.FilterIDs;
    SetLength(Keep,0);
    Views:=TPropViewStore.Create;
    try
      ScanItemViews(UOCmd,EventObj,UOSel.CstDB,Delay,FProps,Views);
      for I:=0 to High(IDs) do
        if Views.TryGetValue(IDs[I],V) and PropFilterHolds(PropViewUtf8(V),Words) then
        begin
          SetLength(Keep,Length(Keep)+1);
          Keep[High(Keep)]:=IDs[I];
        end;
    finally
      Views.Free;
    end;
    UOCmd.KeepItems(Keep);
    FindInd:=1;
    UOCmd.GetItem(0);
    if UOCmd.ItemRes.ItemKind=-1 then
    begin
      UOCmd.ItemRes.ItemID:=85;
      UOCmd.ItemRes.ItemType:=85;
    end;
    if UOCmd.ItemRes.ContID=0 then
      UOCmd.ItemRes.ContID:=85;
    PropRes:=IntToStr(UOCmd.ItemCnt);
    Exit;
  end;
  if not PropVerbValid(Verb,ParList.Count-2) then Exit;
  SetLength(Params,ParList.Count-3);
  for I:=3 to ParList.Count-1 do Params[I-3]:=ParList[I].Str;
  V:=ReadItemView(UOCmd,EventObj,UOSel.CstDB,Delay,Sys26ToCard(ParList[2].Str));
  PropRes:=PropAnswer(PropViewUtf8Keep(V,FPropRaw,FPropUtf8),Verb,Params);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.ScanBuffsProc;
var
  Filter : Int64;
begin
  Filter:=-1;
  if ParList.Count>1 then
    if ParList[1].IntValid and (ParList[1].Int>=0) then
      Filter:=ParList[1].Int;
  UOCmd.ScanBuffs(Filter);
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition. EXEVENT GUMPREPLY {gump} {button} [switches] [id:text ...] answers a server gump that
// is open now (uogumpreply.pas). {gump} is a position in the last ScanGumps list (digits) or a type ID
// (an EUO literal: the frontmost gump of that type). The words are re-split from the whole rest of the
// line, so "exevent GumpReply #GumpReply" works: the variable's value is one word holding spaces.
// #GumpReplyRes says what happened; #GumpReply keeps the last answer sent, type ID first.
procedure TEuoInterpreter.GumpReplyProc;
var
  S, Sel : String;
  P      : Integer;
  R      : TGumpReply;
  Addr   : Cardinal;
  TypeID : Cardinal;
  Idx    : Cardinal;
  Hc     : Cardinal;
begin
  GumpReplyRes:='error';
  S:=Trim(StringReplace(GetParStr(2),#9,' ',[rfReplaceAll]));
  P:=Pos(' ',S);
  if P=0 then Exit;                                        // no button
  Sel:=Copy(S,1,P-1);
  Delete(S,1,P);
  if not ParseReplyArgs(S,R) then Exit;
  Addr:=0;
  if (Sel<>'') and (Sel[1] in ['0'..'9']) then
  begin
    Idx:=Cardinal(StrToInt64Def(Sel,0));
    if (Idx<1) or (Idx>UOCmd.GumpCnt) or not UOCmd.GumpList[Idx-1].ServerValid then
    begin
      GumpReplyRes:='nogump';
      Exit;
    end;
    Addr:=UOCmd.GumpList[Idx-1].Addr;
    TypeID:=UOCmd.GumpList[Idx-1].TypeID;
  end
  else if not GumpLiteral(Sel,TypeID) then Exit;
  GumpHookRefresh(True,Hc);                                // first use: put the click hook on
  GumpReplyRes:=SendGumpReply(UOSel.CstDB,UOCmd,EventObj,Addr,TypeID,R);
  if GumpReplyRes='sent' then
  begin
    Inc(GumpReplyCnt);
    GumpReply:=CardToSys26(R.TypeID)+' '+ReplyArgsText(R);
    GumpHookRefresh(False,Hc);                             // the hook kept the same answer: take it in
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition. True when the click hook is on this client (Install: put it there first); then Count
// is how many answers it has counted, and #GumpReply takes the last one when it is new.
function TEuoInterpreter.GumpHookRefresh(Install : Boolean; out Count : Cardinal) : Boolean;
var
  R     : TGumpReply;
  Fresh : Boolean;
begin
  Count:=0;
  Result:=False;
  if UOSel.Nr<1 then Exit;
  Result:=HookedReply(EventObj,Install,GumpHookSeen,Count,R,Fresh);
  if Fresh then GumpReply:=CardToSys26(R.TypeID)+' '+ReplyArgsText(R);
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition. ScanGumps [T_typeIDs] [A_artIDs]: snapshot of the client's top-level gumps, front to
// back, the first one selected; #GumpIndex walks it like #FindIndex walks FindItem's. The filter words
// work like FindItem's (uocommands.ParseGumpFilter). Reads nothing but client memory.
procedure TEuoInterpreter.ScanGumpsProc;
var
  Types, Arts   : TGumpIDs;
  ByType, ByArt : Boolean;
begin
  ParseGumpFilter(GetParStr(1),Types,Arts,ByType,ByArt);
  UOCmd.ScanGumps(Types,Arts,ByType,ByArt);
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition. Gump GENERIC READ: the elements of the server gump #GumpIndex selects in ScanGumps' snapshot
// (TUOCmd.GumpRead), answer in #GenericGumpRes; no element is selected afterwards. Gump GENERIC ELEM {i}: element i
// (1-based) for the #GenericGumpElem... variables, #GenericGumpRes ok or none. Another word, or none, after GUMP
// or after GENERIC gives N/A and changes nothing else.
procedure TEuoInterpreter.GumpProc;
var
  Sub, Act : String;
  Idx      : Cardinal;
begin
  GumpReadRes:='N/A';
  if ParList.Count<3 then Exit;
  Sub:=ParList[1].StrU;
  if Sub='GENERIC' then
  begin
    Act:=ParList[2].StrU;
    if Act='READ' then
    begin
      GumpElemSel:=-1;
      if UOCmd.GumpValid then Idx:=UOCmd.GumpPos-1 else Idx:=High(Cardinal);
      GumpReadRes:=UOCmd.GumpRead(Idx);
      GumpReadOk:=GumpReadRes='ok';
    end
    else if Act='ELEM' then
    begin
      GumpElemSel:=-1;
      GumpReadRes:='none';
      if ParList.Count<4 then Exit;
      if not ParList[3].IntValid then Exit;
      if (ParList[3].Int<1) or (ParList[3].Int>UOCmd.GumpData.Count) then Exit;
      GumpElemSel:=ParList[3].Int-1;
      GumpReadRes:='ok';
    end;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// Port addition (GUMP): #GenericGumpElemKind .. #GenericGumpElemArgs (indices 157..172) of the element GUMP GENERIC ELEM
// selected; False = N/A.
function TEuoInterpreter.GumpElemVar(Index : Integer; out Text : String) : Boolean;
const
  Fields : array[157..172] of TGumpElemField = (geKind, gePosX, gePosY, geSizeX, geSizeY, gePage, geGroup,
    geID, geArt, geArt2, geHue, geState, geText, gePlain, geTooltip, geArgs);
var
  Valid : Boolean;
begin
  Valid:=(GumpElemSel>=0) and (GumpElemSel<UOCmd.GumpData.Count);
  if Valid then
    Result:=GumpElemFieldText(UOCmd.GumpData.Elems[GumpElemSel],True,Fields[Index],Text)
  else
  begin
    Text:='';
    Result:=False;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.NextCPosProc;
begin
  if ParList.Count<3 then Exit;
  if not ParList[1].IntValid then Exit;
  if not ParList[2].IntValid then Exit;
  UOVar.NextCPosX:=ParList[1].Int;
  UOVar.NextCPosY:=ParList[2].Int;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.ChooseSkillProc;
begin
  if ParList.Count<2 then Exit;

  SkillBool:=False;
  if ParList.Count>2 then
    SkillBool:=Copy(ParList[2].StrU,1,1)='R';
  SkillStr:=ParList[1].StrU;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.ContPosProc;
begin
  if ParList.Count<3 then Exit;
  if not ParList[1].IntValid then Exit;
  if not ParList[2].IntValid then Exit;
  UOVar.ContPosX:=ParList[1].Int;
  UOVar.ContPosY:=ParList[2].Int;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.TargetProc;
var
  TargTime : Cardinal;
  GTC      : Cardinal;
begin
  TargTime:=40;

  if ParList.Count>1 then
    TargTime:=ParseTicksOrSeconds(ParList[1],2);

  GTC:=GetTickCount;
  repeat
    if UOVar.TargCurs then Exit;
    if not Delay(50) then Exit;
  until GetTickCount>=GTC+TargTime*50;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.MsgProc;
begin
  // Port change (EuoTextEncoding): typed from UTF-8 with PostMessageW (was UOCmd.Msg, which posts
  // each byte; uo.dll keeps that one).
  StdCmd.TypeText(UOSel.HWnd,ReplaceStr(GetParStr(1),'$',#13));
  StdCmd.Wait(1*50,0);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.MoveProc;
var
  Acc,
  TOut : Cardinal;
begin
  if ParList.Count<3 then Exit;
  if not ParList[1].CardValid then Exit;
  if not ParList[2].CardValid then Exit;

  Acc:=2;
  TOut:=0;
  if ParList.Count>3 then
  begin
    if ParList[3].CardValid then
      Acc:=ParList[3].Int
    else if ParList[3].StrU='A' then
      Acc:=0;
  end;
  if ParList.Count>4 then
    TOut:=ParseTicksOrSeconds(ParList[4],0);

  UOCmd.Move(ParList[1].Int,ParList[2].Int,Acc,TOut*50);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.ClickProc;
var
  Cnt,X : Integer;
  Left,
  Down,
  Up,
  Fast,
  MC    : Boolean;
begin
  if ParList.Count<3 then Exit;
  if not ParList[1].CardValid then Exit;
  if not ParList[2].CardValid then Exit;

  X:=1;
  Left:=True;
  Down:=True;
  Up:=True;
  Fast:=False;

  MC:=MCDefault;

  for Cnt:=3 to ParList.Count-1 do
  begin
    if ParList[Cnt].StrU='D' then X:=X*2;
    if ParList[Cnt].StrU='X' then
      if Cnt+1<ParList.Count then
        if ParList[Cnt+1].CardValid then
          X:=X*ParList[Cnt+1].Int;
    if ParList[Cnt].StrU='R' then Left:=False;
    if ParList[Cnt].StrU='F' then Fast:=True;
    if ParList[Cnt].StrU='DMC' then MC:=False;
    if ParList[Cnt].StrU='MC' then MC:=True;
    if ParList[Cnt].StrU='G' then Up:=False;
    if ParList[Cnt].StrU='P' then Down:=False;
    if ParList[Cnt].StrU='N' then
    begin
      Up:=False;
      Down:=False;
    end;
  end;

  UOCmd.Click(ParList[1].Int,ParList[2].Int,X,Left,Down,Up,Fast,MC);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoInterpreter.KeyProc;
var
  sBuf  : String;
  c,a,s : Boolean;
begin
  if Par.Count<2 then Exit;
  sBuf:=UpperCase(GetParStr(2));
  c:=Pos('CTRL',sBuf)>0;
  a:=Pos('ALT',sBuf)>0;
  s:=Pos('SHIFT',sBuf)>0;
  UOCmd.Key(Par[1],c,a,s);
  StdCmd.Wait(5*50,0);
end;

////////////////////////////////////////////////////////////////////////////////
initialization
  Randomize;
end.
