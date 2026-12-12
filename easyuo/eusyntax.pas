unit eusyntax;

{
  Builds the EasyUO script syntax highlighter for TSynUniSyn, restoring
  what main.pas's FormCreate had disabled since commit 940e32f ("EUOSyn.hlr
  is incompatible with this SynUniHighlighter version"). That commit's own
  investigation was correct as far as it went: the original EUOSyn.hlr uses
  the Delphi-era UniHighlighter's file schema (Keywords/word/Set/Rule/
  Scheme/CopyRight tags, colors packed into one Attributes="R,G;Style"
  string), while the Lazarus-bundled SynUniHighlighter this migration wired
  in recognizes a different, more minimal tag vocabulary (KW/W instead of
  Keywords/word, colors as separate Fore/Back/Style child tags, no Set/Rule/
  Scheme/CopyRight at all) -- loading the original file raises immediately.

  Rather than convert EUOSyn.hlr to the new (thinly-documented) XML schema,
  this unit drives TSynUniSyn's underlying Pascal object model directly --
  the exact same TSynRange/TSynSymbolGroup/TSynHighlighterAttributes calls
  the file loader itself makes internally (confirmed by reading
  synunihighlighter.pas's real LoadFromStream implementation, not guessed).
  This sidesteps the schema entirely: no XML to get subtly wrong, and it's
  type-checked at compile time. Every keyword, range, and color value below
  is transcribed directly from the original EUOSyn.hlr (its Attributes
  colors are plain Delphi TColor integers -- e.g. clNone itself is
  536870911/$1FFFFFFF, confirmed against LCL's own Graphics.pp -- and LCL's
  TColor is bit-compatible with Delphi's, so they're copied here as literal
  numbers with no reinterpretation needed).

  Two narrow, deliberate gaps versus the original, both confirmed by reading
  TNumberSymbols.GetToken directly rather than assumed:
  - The original's root-level Number "Set" recognizes a leading +/- as part
    of a number token (Symbols="+-0123456789"). This component's number
    detection is hardcoded to '0'..'9' only (TNumberSymbols.GetToken), with
    no configurable character set at all -- a real capability gap in this
    SynUniHighlighter port, not something this unit can route around via
    the object model either (the digit set isn't data, it's compiled
    logic). Consequence: a leading sign character next to a number falls
    back to whatever an unclassified character renders as (the range's
    plain DefaultAttri), rather than being colored as part of the number.
  - Same root cause: the original's Hex range overrides its Number "Set" to
    accept hex digits (Symbols="0123456789ABCDEFabcdef"), so "$FF" would
    highlight "FF" distinctly within the hex-literal color. Not
    reproducible for the same reason; the hex digits still render correctly
    via the Hex range's own DefaultAttri, just without that extra distinct
    sub-highlight.
  Both are purely cosmetic (a slightly less granular color, never a parsing
  or functional difference), and are the only two things this unit could
  not carry over faithfully.

  One inert, pre-existing issue in the installed component worth flagging:
  TSynRange.FindSymbolOwner calls KeywordsList.Find without KeywordsList
  ever having Sorted:=True set (the exact "TStringList.Find needs
  Sorted:=True in FPC" pitfall the migration plan called out for this
  project's OWN TStringList usages elsewhere) -- but FindSymbolOwner is
  never actually called from anywhere in synunihighlighter.pas (confirmed
  by grepping the whole unit), so it's dead code today, not a live bug this
  highlighter definition can trigger. Flagged here in case a future version
  of the component starts calling it.
}

{$mode delphi}{$H+}

interface

uses
  Classes, Graphics, SynUniHighlighter;

// The script's command keywords and built-in #variables, transcribed from
// EUOSyn.hlr (see below) -- exposed here as the single shared source for
// both this unit's own BuildEUOHighlighter and eucomplete.pas's
// autocomplete word list, so the two can never drift apart from each other
// (they were already at risk of drifting from the actual parser/interpreter
// vocabulary -- see this unit's header comment -- no reason to also risk a
// second, independent copy for completion).
const
  CommandKeywords : array[0..68] of String = (
    'BREAK', 'CALL', 'CHOOSESKILL', 'CLICK', 'CMPPIX', 'CONTINUE', 'CONTPOS',
    'DELETEJOURNAL', 'DELETEVAR', 'DISPLAY', 'ELSE', 'EVENT', 'EXECUTE',
    'EXEVENT', 'EXIT', 'FINDITEM', 'FINDJOURNAL', 'FOR', 'GETSHOPINFO', 'GETUOTITLE',
    'GOSUB', 'GOTO', 'GUMP', 'HALT', 'HIDEITEM', 'IF', 'IGNORECONT', 'IGNOREITEM',
    'KEY', 'LIST', 'LOG', 'LOGFILE', 'MENU', 'MOVE', 'MOVEITEM', 'MSG', 'NAMESPACE', 'NEXTCPOS', 'ONHOTKEY',
    'PATH', 'PAUSE', 'PROP', 'REPEAT', 'RETURN', 'SAVEPIX', 'SCANBUFFS', 'SCANGUMPS', 'SCANJOURNAL', 'SCANPROPS', 'SEND', 'SET',
    'SETSHOPITEM', 'SETUOTITLE', 'SHUTDOWN', 'SLEEP', 'SOUND', 'SQL', 'STOP',
    'STR', 'SUB', 'TARGET', 'TERMINATE', 'TILE', 'TIMER', 'UNTIL', 'UOXL', 'WAIT',
    'WAITFOR', 'WHILE'
  );

  SystemKeywords : array[0..204] of String = (
    '#AR', '#BACKPACKID', '#BUFFBAROPEN', '#BUFFCLILOC', '#BUFFCNT', '#BUFFDESC', '#BUFFID',
    '#BUFFINDEX', '#BUFFNAME', '#BUFFTIME', '#CHARDIR', '#CHARGHOST', '#CHARID', '#CHARNAME',
    '#CHARPOSX', '#CHARPOSY', '#CHARPOSZ', '#CHARSTATUS', '#CLICNT',
    '#CLILANG', '#CLILEFT', '#CLILOGGED', '#CLINR', '#CLITOP', '#CLIVER',
    '#CLIXRES', '#CLIYRES', '#CONTHP', '#CONTID', '#CONTKIND', '#CONTNAME',
    '#CONTPOSX', '#CONTPOSY', '#CONTSIZEX', '#CONTSIZEY', '#CONTTYPE',
    '#CR', '#CURPATH', '#CURSKIND', '#CURSORX', '#CURSORY', '#DATE',
    '#DEX', '#DISPRES', '#DOT', '#ENEMYHITS', '#ENEMYID', '#ER', '#EUOVER',
    '#FALSE', '#FINDBAGID', '#FINDCNT', '#FINDCOL', '#FINDDIST', '#FINDID',
    '#FINDINDEX', '#FINDKIND', '#FINDLAYER', '#FINDMOD', '#FINDPROP', '#FINDREP', '#FINDSTACK',
    '#FINDTYPE', '#FINDX', '#FINDY', '#FINDZ', '#FOLLOWERS', '#FR',
    '#GENERICGUMPELEMARGS', '#GENERICGUMPELEMART', '#GENERICGUMPELEMART2', '#GENERICGUMPELEMCNT', '#GENERICGUMPELEMGROUP',
    '#GENERICGUMPELEMHUE', '#GENERICGUMPELEMID', '#GENERICGUMPELEMKIND', '#GENERICGUMPELEMPAGE', '#GENERICGUMPELEMPLAIN',
    '#GENERICGUMPELEMPOSX', '#GENERICGUMPELEMPOSY', '#GENERICGUMPELEMSIZEX', '#GENERICGUMPELEMSIZEY', '#GENERICGUMPELEMSTATE',
    '#GENERICGUMPELEMTEXT', '#GENERICGUMPELEMTOOLTIP', '#GENERICGUMPPAGE', '#GENERICGUMPRES',
    '#GOLD',
    '#GUMPART', '#GUMPCNT', '#GUMPINDEX', '#GUMPKIND', '#GUMPMIN', '#GUMPNAME', '#GUMPOBJID',
    '#GUMPPOSX', '#GUMPPOSY', '#GUMPREPLY', '#GUMPREPLYCNT', '#GUMPREPLYRES', '#GUMPSERIAL', '#GUMPSIZEX',
    '#GUMPSIZEY', '#GUMPTYPEID',
    '#HITS', '#INT', '#JCOLOR', '#JFOUND', '#JINDEX', '#JOURNAL', '#LHANDID',
    '#LISTRES', '#LLIFTEDID', '#LLIFTEDKIND', '#LLIFTEDTYPE', '#LOBJECTID',
    '#LOBJECTTYPE', '#LOGRES', '#LPC', '#LSHARD', '#LSKILL', '#LSPELL', '#LTARGETID',
    '#LTARGETKIND', '#LTARGETTILE', '#LTARGETX', '#LTARGETY', '#LTARGETZ',
    '#LUCK', '#MANA', '#MAXDMG', '#MAXFOL', '#MAXHITS', '#MAXMANA',
    '#MAXSTAM', '#MAXSTATS', '#MENUBUTTON', '#MENURES', '#MINDMG', '#MOUNTID', '#MOUNTTYPE', '#MOVERES',
    '#NEXTCPOSX', '#NEXTCPOSY', '#NSNAME', '#NSTYPE', '#OPTS', '#OSVER',
    '#PATHCNT', '#PATHDIR', '#PATHSTATE', '#PATHX', '#PATHY', '#PATHZ',
    '#PIXCOL', '#PR', '#PROPERTY', '#PROPRES', '#RANDOM', '#REFORGEDVER', '#RESULT',
    '#RHANDID',
    '#SCNT', '#SCNT2', '#SENDCODE', '#SENDHEADER', '#SENDREPLY', '#SENDRES', '#SEX', '#SHARD', '#SHOPCNT',
    '#SHOPCURPOS', '#SHOPITEMID', '#SHOPITEMMAX', '#SHOPITEMNAME',
    '#SHOPITEMPRICE', '#SHOPITEMTYPE', '#SKILL', '#SKILLCAP', '#SKILLLOCK',
    '#SMC', '#SPC', '#SQLCHANGES', '#SQLCNT', '#SQLLASTID', '#SQLRES',
    '#STAMINA', '#STR', '#STRMAX', '#STRRES', '#SYSMSG',
    '#SYSMSGCOL', '#SYSTIME', '#TARGCURS', '#TILECNT', '#TILEFLAGS',
    '#TILENAME', '#TILETYPE', '#TILEZ', '#TIME', '#TIMERRES', '#TP', '#TRUE', '#WAITRES', '#WEIGHT'
  );

// Populates Hilite's MainRules with the EasyUO script language definition.
// Call once, right after TSynUniSyn.Create -- safe to call on a freshly
// created highlighter only (mirrors LoadFromStream's own "Clear; ..." shape,
// but doesn't call Clear itself since a fresh TSynUniSyn is already empty).
procedure BuildEUOHighlighter(Hilite : TSynUniSyn);

implementation

////////////////////////////////////////////////////////////////////////////////
procedure AddKeywords(Range : TSynRange; const AName : String;
  const AWords : array of String; AFore, ABack : TColor; AStyle : TFontStyles);
var
  Grp : TSynSymbolGroup;
  i   : Integer;
begin
  Grp := TSynSymbolGroup.Create('', Range.AddNewAttribs(AName));
  Grp.Name := AName;
  Grp.Attribs.Foreground := AFore;
  Grp.Attribs.Background := ABack;
  Grp.Attribs.Style := AStyle;
  for i := Low(AWords) to High(AWords) do
    Grp.KeywordsList.Add(AWords[i]);
  Range.AddSymbolGroup(Grp);
end;

////////////////////////////////////////////////////////////////////////////////
function AddChildRange(Parent : TSynRange; const AName, AOpenSym, ACloseSym : String;
  ACloseOnTerm, ACloseOnEol : Boolean; AFore, ABack : TColor; AStyle : TFontStyles) : TSynRange;
begin
  Result := TSynRange.Create(AOpenSym, ACloseSym);
  Result.Name := AName;
  Result.CloseOnTerm := ACloseOnTerm;
  Result.CloseOnEol := ACloseOnEol;
  Result.DefaultAttri.Foreground := AFore;
  Result.DefaultAttri.Background := ABack;
  Result.DefaultAttri.Style := AStyle;
  Parent.AddRange(Result);
end;

////////////////////////////////////////////////////////////////////////////////
procedure BuildEUOHighlighter(Hilite : TSynUniSyn);
var
  Root, HexRange : TSynRange;
begin
  Root := Hilite.MainRules;
  Root.Name := 'Root';
  // Delimiters=";" in the original is already covered -- ';' is already
  // part of this component's own DefaultTermSymbols (confirmed directly in
  // synunihighlighter.pas), which every TSynRange gets by default.
  //
  // Every range keeps the component's default CaseSensitive=False, so
  // keywords match in any case, as the language itself does ("halt" as well
  // as "HALT"; the keyword lists above are uppercase, as Prepare expects).
  // The catch: SetLine matches against an upper-cased copy of the line
  // (FLine), and TSynUniSyn.GetTokenEx -- what SynEdit paints from --
  // points into that copy, so a bare TSynUniSyn would show every line in
  // capitals. TSynEUOSyn.GetTokenEx (eufoldsyn.pas) hands SynEdit the
  // original line instead: use this highlighter through that wrapper.
  Root.DefaultAttri.Foreground := clNone;
  Root.DefaultAttri.Background := 16777215; // white
  Root.NumberAttri.Foreground := 54528;     // green
  Root.NumberAttri.Background := clNone;

  ////////////////////////////////////////////////////////////////////////////
  AddKeywords(Root, 'Operators', [
    '! ', 'ABS', '* ', '/', '% ', '+', '-', '=', '<>', '>', '<', '<=', '=<',
    '>=', '=>', 'IN', 'NOTIN', '&&', '||', Chr(166)+Chr(166), #$C2#$A6#$C2#$A6, '.', ','
  ], 255 {red}, 16777215 {white}, []);

  AddKeywords(Root, 'Command', CommandKeywords, 0 {black}, 16777215 {white}, [fsBold]);

  AddKeywords(Root, 'System', SystemKeywords, 12615680 {teal}, 16777215 {white}, []);

  AddKeywords(Root, 'Bracket', [
    '{', '}', '(', ')', '[', ']'
  ], 255 {red}, 16777215 {white}, [fsBold]);

  ////////////////////////////////////////////////////////////////////////////
  AddChildRange(Root, 'Comment', ';', '', False, True,
    8421504 {gray}, 16777215 {white}, [fsItalic]);

  AddChildRange(Root, 'String', '"', '"', False, True,
    54528 {green}, 16777215 {white}, []);

  AddChildRange(Root, 'User', '%', '', True, True,
    12615680 {teal}, 16777215 {white}, []);

  AddChildRange(Root, 'Persistent', '*', '', True, True,
    12615680 {teal}, 16777215 {white}, []);

  AddChildRange(Root, 'Namespace', '!', '', True, True,
    12615680 {teal}, 16777215 {white}, []);

  HexRange := AddChildRange(Root, 'Hex', '$', '', True, True,
    clNone, clNone, []);
  HexRange.NumberAttri.Foreground := 54528; // green -- see header comment:
  HexRange.NumberAttri.Background := clNone; // hex-digit char-set override
                                              // not reproducible here
end;

end.
