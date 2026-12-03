unit EuoPropLinesTests;

{ Tests for parser\EuoPropLines.pas (PROP): choosing a tooltip line by position, cliloc or text, its
  values, the COUNT / GET / FIND / CLILOC answers, and FILTER's '@' values evaluated by IF's own code,
  including conditions built at run time (the words go through EuoScriptWords.GlueWords with a fake
  variable lookup first, as ParseLine does). The lines are real ones, read from a live shard's client
  (beta 7.0.119.0, 2026-12-01; docs\property-cache-analysis.md section 12), formatted by uoprops'
  TPropFormatter over a fake cliloc table. }

{$mode delphi}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry, Generics.Collections, uoprops, uocommands, EuoPropLines,
  EuoScriptWords;

type
  TEuoPropLinesTests = class(TTestCase)
  private
    Texts  : TDictionary<Integer,RawByteString>;
    Fmt    : TPropFormatter;
    Vars   : TStringList;
    function Lookup(ID : Integer; out Text : RawByteString) : Integer;
    function Subst(Str : String) : String;
    function L(C : Integer; const A : UnicodeString = '') : TPropLine;
    function View(const A : array of TPropLine) : TPropView;
    function Mittens : TPropView;
    function Words(const S : String) : TPropWords;
    // A PROP FILTER line as the interpreter gets it: split, glued with the variables in Vars, then the words
    // after "prop filter" put back together and cut again at spaces.
    function LineWords(const Line : String) : TPropWords;
    function Holds(const V : TPropView; const Cond : String) : Boolean;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestPositionsClilocsAndTexts;
    procedure TestFindFrom;
    procedure TestGet;
    procedure TestCountFindCliloc;
    procedure TestBrokenLinesAnswerNA;
    procedure TestArgumentsAsSent;
    procedure TestHashArgumentsAndNoLookupClilocs;
    procedure TestLine1076226IsTheClilocItNames;
    procedure TestTextOnlyLines;
    procedure TestUtf8;
    procedure TestUtf8KeepConvertsOnlyANewView;
    procedure TestFilterWordsAreCutAtSpaces;
    procedure TestValueWords;
    procedure TestFilterIsAnIfExpression;
    procedure TestFilterMissingLinesAndNonIntegers;
    procedure TestFilterTexts;
    procedure TestFilterBuiltAtRunTime;
    procedure TestAtFollowsTheVariableRules;
    procedure TestFilterNeedsAValue;
    procedure TestKeepItemsIn;
    procedure TestFilterExamplesOfThePropPage;
    procedure TestFilterConditionsFromSetLines;
  end;

implementation

////////////////////////////////////////////////////////////////////////////////
procedure TEuoPropLinesTests.SetUp;
begin
  Texts:=TDictionary<Integer,RawByteString>.Create;
  // the client's English cliloc texts of the lines below
  Texts.Add(1072932,'Stitcher''s Mittens');
  Texts.Add(1061682,'<b>Insured</b>');
  Texts.Add(1072789,'Weight: ~1_WEIGHT~ stones');
  Texts.Add(1075086,'Elves Only');
  Texts.Add(1060451,'~1_skillname~ +~2_val~');
  Texts.Add(1044077,'Tailoring');
  Texts.Add(1060409,'dexterity bonus ~1_val~');
  Texts.Add(1060434,'lower reagent cost ~1_val~%');
  Texts.Add(1060448,'physical resist ~1_val~%');
  Texts.Add(1060447,'fire resist ~1_val~%');
  Texts.Add(1060445,'cold resist ~1_val~%');
  Texts.Add(1060449,'poison resist ~1_val~%');
  Texts.Add(1060446,'energy resist ~1_val~%');
  Texts.Add(1061170,'strength requirement ~1_val~');
  Texts.Add(1060639,'durability ~1_val~ / ~2_val~');
  Texts.Add(1060433,'lower mana cost ~1_val~%');
  Texts.Add(1060412,'faster cast recovery ~1_val~');
  Texts.Add(1050043,'crafted by ~1_NAME~');
  Texts.Add(1060636,'exceptional');
  Texts.Add(1041361,'a bank check');
  Texts.Add(1074784,'Value: ~1_val~');
  Texts.Add(1061167,'weapon speed ~1_val~');
  Texts.Add(1050039,'~1_NUMBER~ ~2_ITEMNAME~');
  Texts.Add(1023613,'deer mask');
  Texts.Add(1050045,'~1_PREFIX~~2_NAME~~3_SUFFIX~');
  Texts.Add(1076226,'~1_ACTUAL_TID~ ~2_BOOL_TO_HUE~');
  Texts.Add(1060450,'mage weapon -~2_val~ skill');
  Texts.Add(1020000,'ewer');
  Fmt:=TPropFormatter.Create(Lookup,False);
  Vars:=TStringList.Create;
end;

procedure TEuoPropLinesTests.TearDown;
begin
  Vars.Free;
  Fmt.Free;
  Texts.Free;
end;

function TEuoPropLinesTests.Lookup(ID : Integer; out Text : RawByteString) : Integer;
begin
  Text:='';
  if Texts.TryGetValue(ID,Text) then Result:=2 else Result:=0;
end;

function TEuoPropLinesTests.Subst(Str : String) : String;
begin
  if Vars.IndexOfName(Str)>=0 then Result:=Vars.Values[Str]
  else Result:='N/A';
end;

function TEuoPropLinesTests.L(C : Integer; const A : UnicodeString) : TPropLine;
begin
  Result.Cl:=C;
  Result.Args:=A;
end;

function TEuoPropLinesTests.View(const A : array of TPropLine) : TPropView;
var
  Lines : TPropLines;
  I     : Integer;
begin
  SetLength(Lines,Length(A));
  for I:=0 to High(A) do Lines[I]:=A[I];
  Result:=PropViewUtf8(Fmt.View(Lines));
end;

// A pair of mittens as the live client had it (14 lines).
function TEuoPropLinesTests.Mittens : TPropView;
begin
  Result:=View([L(1072932),L(1061682),L(1072789,'2'),L(1075086),L(1060451,'#1044077'#9'10'),L(1060409,'5'),
    L(1060434,'30'),L(1060448,'20'),L(1060447,'3'),L(1060445,'20'),L(1060449,'4'),L(1060446,'4'),
    L(1061170,'10'),L(1060639,'157'#9'219')]);
end;

function TEuoPropLinesTests.Words(const S : String) : TPropWords;
begin
  Result:=PropFilterWords(S);
end;

function TEuoPropLinesTests.LineWords(const Line : String) : TPropWords;
var
  Par : TStringList;
  S   : String;
  I   : Integer;
begin
  Par:=TStringList.Create;
  try
    Par.Delimiter:=' ';
    Par.StrictDelimiter:=True;
    Par.DelimitedText:=Line;
    GlueWords(Par,Subst,False);
    S:='';
    for I:=2 to Par.Count-1 do S:=S+Par[I]+' ';       // TEuoInterpreter.GetParStr(2)
    Result:=PropFilterWords(Trim(S));
  finally
    Par.Free;
  end;
end;

function TEuoPropLinesTests.Holds(const V : TPropView; const Cond : String) : Boolean;
begin
  Result:=PropFilterHolds(V,Words(Cond));
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoPropLinesTests.TestPositionsClilocsAndTexts;
var
  V : TPropView;
begin
  V:=Mittens;
  AssertEquals(14, Length(V));
  AssertEquals('position 1 is the name', 1, PropFindLine(V,'1',1));
  AssertEquals(14, PropFindLine(V,'14',1));
  AssertEquals('past the last line', 0, PropFindLine(V,'15',1));
  AssertEquals('64 is still a position', 0, PropFindLine(V,'64',1));
  AssertEquals('a cliloc number', 7, PropFindLine(V,'1060434',1));
  AssertEquals('a cliloc it does not have', 0, PropFindLine(V,'1060433',1));
  AssertEquals('a text, ignoring case', 7, PropFindLine(V,'REAGENT',1));
  AssertEquals('_ matches a space', 7, PropFindLine(V,'lower_reagent_cost',1));
  AssertEquals('so does a space', 7, PropFindLine(V,'lower reagent cost',1));
  AssertEquals('the first match', 8, PropFindLine(V,'resist',1));
  AssertEquals('65 to 499999 are texts', 0, PropFindLine(V,'65',1));
  AssertEquals('a number in a line''s text', 14, PropFindLine(V,'219',1));
end;

procedure TEuoPropLinesTests.TestFindFrom;
var
  V : TPropView;
begin
  V:=Mittens;
  AssertEquals(9, PropFindLine(V,'resist',9));
  AssertEquals(12, PropFindLine(V,'resist',12));
  AssertEquals(0, PropFindLine(V,'resist',13));
  AssertEquals('a position before From', 0, PropFindLine(V,'3',4));
  AssertEquals('a cliloc from From on', 0, PropFindLine(V,'1060434',8));
end;

procedure TEuoPropLinesTests.TestGet;
var
  V : TPropView;
begin
  V:=Mittens;
  AssertEquals('Lower Reagent Cost 30%', PropAnswer(V,'GET',['1060434']));
  AssertEquals('0 is the text too', 'Lower Reagent Cost 30%', PropAnswer(V,'GET',['1060434','0']));
  AssertEquals('30', PropAnswer(V,'GET',['1060434','1']));
  AssertEquals('157', PropAnswer(V,'GET',['durability','1']));
  AssertEquals('219', PropAnswer(V,'GET',['1060639','2']));
  AssertEquals('Stitcher''s Mittens', PropAnswer(V,'GET',['1']));
  AssertEquals('Insured', PropAnswer(V,'GET',['2']));
  AssertEquals('Weight: 2 Stones', PropAnswer(V,'GET',['weight']));
  AssertEquals('2', PropAnswer(V,'GET',['weight','1']));
end;

procedure TEuoPropLinesTests.TestCountFindCliloc;
var
  V : TPropView;
begin
  V:=Mittens;
  AssertEquals('14', PropAnswer(V,'COUNT',[]));
  AssertEquals('8', PropAnswer(V,'FIND',['resist']));
  AssertEquals('10', PropAnswer(V,'FIND',['resist','10']));
  AssertEquals('0', PropAnswer(V,'FIND',['exceptional']));
  AssertEquals('1060434', PropAnswer(V,'CLILOC',['reagent']));
  AssertEquals('1061682', PropAnswer(V,'CLILOC',['2']));
  AssertEquals('0', PropAnswer(nil,'COUNT',[]));
end;

procedure TEuoPropLinesTests.TestBrokenLinesAnswerNA;
var
  V : TPropView;
begin
  V:=Mittens;
  AssertEquals('no such line', 'N/A', PropAnswer(V,'GET',['exceptional']));
  AssertEquals('no such argument', 'N/A', PropAnswer(V,'GET',['1060639','3']));
  AssertEquals('n is a whole number', 'N/A', PropAnswer(V,'GET',['1060639','x']));
  AssertEquals('... from 0', 'N/A', PropAnswer(V,'GET',['1060639','-1']));
  AssertEquals('from starts at 1', 'N/A', PropAnswer(V,'FIND',['resist','0']));
  AssertEquals('no such line', 'N/A', PropAnswer(V,'CLILOC',['exceptional']));
  AssertEquals('a verb it does not have', 'N/A', PropAnswer(V,'FROB',['1']));
  AssertEquals('FILTER is not answered here', 'N/A', PropAnswer(V,'FILTER',['1']));
  AssertEquals('too few words', 'N/A', PropAnswer(V,'GET',[]));
  AssertEquals('too many words', 'N/A', PropAnswer(V,'GET',['1','1','1']));
  AssertEquals('count takes the item only', 'N/A', PropAnswer(V,'COUNT',['1']));
  AssertEquals('cliloc takes one line', 'N/A', PropAnswer(V,'CLILOC',['1','1']));
  AssertTrue(PropVerbValid('COUNT',1));
  AssertTrue(PropVerbValid('GET',2) and PropVerbValid('GET',3) and not PropVerbValid('GET',4));
  AssertTrue(PropVerbValid('FIND',2) and PropVerbValid('FIND',3) and not PropVerbValid('FIND',1));
  AssertTrue(PropVerbValid('CLILOC',2) and not PropVerbValid('CLILOC',3));
  AssertFalse(PropVerbValid('FILTER',2));
end;

procedure TEuoPropLinesTests.TestArgumentsAsSent;
var
  V : TPropView;
begin
  V:=Mittens;
  AssertEquals('a line without arguments has one empty one', '', PropAnswer(V,'GET',['2','1']));
  AssertEquals('and no second', 'N/A', PropAnswer(V,'GET',['2','2']));
  V:=View([L(1041361),L(1074784,'1,000,000'),L(1061167,'2.75s'),L(1050043,'Shaka of Virgo')]);
  AssertEquals('1,000,000', PropAnswer(V,'GET',['value','1']));
  AssertEquals('2.75s', PropAnswer(V,'GET',['1061167','1']));
  AssertEquals('as written, not title-cased', 'Shaka of Virgo', PropAnswer(V,'GET',['1050043','1']));
  AssertEquals('the text is', 'Crafted By Shaka Of Virgo', PropAnswer(V,'GET',['1050043']));
end;

procedure TEuoPropLinesTests.TestHashArgumentsAndNoLookupClilocs;
var
  V : TPropView;
begin
  V:=Mittens;
  AssertEquals('a #id argument is that cliloc''s text', 'Tailoring', PropAnswer(V,'GET',['1060451','1']));
  AssertEquals('10', PropAnswer(V,'GET',['tailoring','2']));
  AssertEquals('RawArgs keeps it, for uo.dll', '#1044077'#9'10', V[4].RawArgs);
  V:=View([L(1050039,'2'#9'#1023613')]);
  AssertEquals('2 Deer Mask', PropAnswer(V,'GET',['1']));
  AssertEquals('deer mask', PropAnswer(V,'GET',['1','2']));
  // 1050045 is one of the clilocs whose # arguments the client keeps literal
  V:=View([L(1050045,#9'#1020000'#9#9)]);
  AssertEquals('#1020000', PropAnswer(V,'GET',['1','2']));
end;

procedure TEuoPropLinesTests.TestLine1076226IsTheClilocItNames;
var
  V : TPropView;
begin
  V:=View([L(1020000),L(1076226,'1060450'#9'25')]);
  AssertEquals('Mage Weapon -25 Skill', PropAnswer(V,'GET',['2']));
  AssertEquals('1060450', PropAnswer(V,'CLILOC',['2']));
  AssertEquals('found by the cliloc it names', '2', PropAnswer(V,'FIND',['1060450']));
  AssertEquals('not by 1076226', '0', PropAnswer(V,'FIND',['1076226']));
  AssertEquals('arguments numbered as sent: ~2_val~', '25', PropAnswer(V,'GET',['1060450','2']));
end;

procedure TEuoPropLinesTests.TestTextOnlyLines;
var
  V : TPropView;
begin
  V:=PropViewUtf8(PropViewFromText('Ewer$Exceptional$Weight: 6 Stones$'));
  AssertEquals('3', PropAnswer(V,'COUNT',[]));
  AssertEquals('Weight: 6 Stones', PropAnswer(V,'GET',['weight']));
  AssertEquals('Ewer', PropAnswer(V,'GET',['1']));
  AssertEquals('no arguments', 'N/A', PropAnswer(V,'GET',['weight','1']));
  AssertEquals('no clilocs', '0', PropAnswer(V,'CLILOC',['weight']));
  AssertEquals('0', PropAnswer(V,'FIND',['1060636']));
  AssertEquals('0', PropAnswer(PropViewFromText('$'),'COUNT',[]));
  AssertEquals('0', PropAnswer(PropViewFromText(''),'COUNT',[]));
  AssertEquals('a last $ missing', '2', PropAnswer(PropViewFromText('a$b'),'COUNT',[]));
end;

procedure TEuoPropLinesTests.TestUtf8;
var
  V : TPropView;
begin
  Texts.Add(1000001,#$C3#$A8'pee');                           // the client's UTF-8 text: "èpee"
  V:=View([L(1000001),L(1050043,UnicodeString('J')+WideChar($E9)+UnicodeString('r')+WideChar($F4)+UnicodeString('me'))]);
  AssertEquals(#$C3#$A8'pee', PropAnswer(V,'GET',['1']));
  AssertEquals('J'#$C3#$A9'r'#$C3#$B4'me', PropAnswer(V,'GET',['1050043','1']));
  AssertEquals('a UTF-8 key', '2', PropAnswer(V,'FIND',['j'#$C3#$A9'r']));
end;

// PROP speed: the reader gives an unchanged tooltip back as the same array; only another one is converted.
procedure TEuoPropLinesTests.TestUtf8KeepConvertsOnlyANewView;
var
  V1, V2, Raw, Utf8, U1, U2 : TPropView;
  LL : TPropLines;
begin
  Texts.Add(1000001,#$C3#$A8'pee');
  SetLength(LL,2);
  LL[0]:=L(1000001);
  LL[1]:=L(1050043,UnicodeString('J')+WideChar($E9)+UnicodeString('r'));
  V1:=Fmt.View(LL);
  U1:=PropViewUtf8Keep(V1,Raw,Utf8);
  AssertEquals(#$C3#$A8'pee', U1[0].Text);
  AssertEquals('J'#$C3#$A9'r', U1[1].Args[0]);
  AssertTrue('kept', Pointer(Raw)=Pointer(V1));
  U2:=PropViewUtf8Keep(V1,Raw,Utf8);
  AssertTrue('the same view: its copy again', Pointer(U2)=Pointer(U1));
  LL[1]:=L(1050043,'Bob');
  V2:=Fmt.View(LL);
  U2:=PropViewUtf8Keep(V2,Raw,Utf8);
  AssertTrue('another view: converted', Pointer(U2)<>Pointer(U1));
  AssertEquals('Bob', U2[1].Args[0]);
  U2:=PropViewUtf8Keep(nil,Raw,Utf8);
  AssertEquals('no lines', 0, Length(U2));
  U2:=PropViewUtf8Keep(V1,Raw,Utf8);
  AssertEquals('J'#$C3#$A9'r', U2[1].Args[0]);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoPropLinesTests.TestFilterWordsAreCutAtSpaces;
var
  W : TPropWords;
begin
  W:=Words('@1060433 >= 10 && @1060412 >= 1');
  AssertEquals(7, Length(W));
  AssertEquals('@1060433', W[0]);
  AssertEquals('&&', W[3]);
  W:=Words('  @a'#9'= '#9' 1  ');
  AssertEquals('tabs and runs of spaces', 3, Length(W));
  AssertEquals('1', W[2]);
  AssertEquals(0, Length(Words('')));
end;

procedure TEuoPropLinesTests.TestValueWords;
var
  V : TPropView;
begin
  V:=Mittens;
  AssertEquals('argument 1', '30', PropValueWord(V,'@1060434'));
  AssertEquals('argument n', '219', PropValueWord(V,'@1060639:2'));
  AssertEquals('a text key', '30', PropValueWord(V,'@lower_reagent_cost'));
  AssertEquals(':0 is the text, spaces as _', 'Lower_Reagent_Cost_30%', PropValueWord(V,'@1060434:0'));
  AssertEquals('a position', '2', PropValueWord(V,'@3'));
  AssertEquals('no such line', 'N/A', PropValueWord(V,'@exceptional'));
  AssertEquals('no such argument', 'N/A', PropValueWord(V,'@1060639:3'));
  AssertEquals('a : without digits belongs to the key', '2', PropValueWord(V,'@weight:'));
  AssertEquals('a line without arguments is there, empty', '', PropValueWord(V,'@insured'));
  AssertEquals('@ alone is no key', 'N/A', PropValueWord(V,'@'));
  AssertTrue(PropIsValueWord('@x') and not PropIsValueWord('@') and not PropIsValueWord('x@'));
end;

procedure TEuoPropLinesTests.TestFilterIsAnIfExpression;
var
  V : TPropView;
begin
  V:=Mittens;
  AssertTrue(Holds(V,'@1060434 >= 20'));
  AssertFalse(Holds(V,'@1060434 >= 40'));
  AssertFalse(Holds(V,'@1060434 >= 20 && @1060448 > 25'));
  AssertTrue(Holds(V,'@1060434 >= 40 || @1060448 >= 20'));
  AssertTrue('!', Holds(V,'! ( @1060434 < 20 )'));
  AssertTrue('arithmetic', Holds(V,'( @1060434 + @1060409 ) >= 35'));
  AssertTrue('worn below 80%', Holds(V,'@1060639:1 * 100 / @1060639:2 < 80'));
  AssertTrue('a resist total', Holds(V,'@1060448 + @1060447 + @1060445 + @1060449 + @1060446 = 51'));
  AssertTrue('a skill bonus by name', Holds(V,'@tailoring:2 >= 10'));
  AssertFalse('a value alone is not true', Holds(V,'@1060434'));
  AssertFalse(PropFilterHolds(V,nil));
end;

procedure TEuoPropLinesTests.TestFilterMissingLinesAndNonIntegers;
var
  V : TPropView;
begin
  V:=Mittens;
  AssertFalse('a missing line is N/A: >= is false', Holds(V,'@1060433 >= 0'));
  AssertFalse('< too', Holds(V,'@1060433 < 100'));
  AssertTrue('test it is there', Holds(V,'@insured <> N/A'));
  AssertFalse(Holds(V,'@exceptional <> N/A'));
  AssertTrue(Holds(V,'@exceptional = N/A'));
  V:=View([L(1041361),L(1074784,'1,000,000'),L(1061167,'2.75s')]);
  AssertFalse('1,000,000 is no number', Holds(V,'@value >= 5'));
  AssertFalse('nor is 2.75s', Holds(V,'@1061167 < 3'));
  AssertTrue('compared as text', Holds(V,'@1061167 = 2.75s'));
end;

procedure TEuoPropLinesTests.TestFilterTexts;
var
  V : TPropView;
begin
  V:=View([L(1020000),L(1060636),L(1050043,'Shaka of Virgo')]);
  AssertTrue('spaces as _, case ignored', Holds(V,'@1050043 = shaka_of_virgo'));
  AssertFalse(Holds(V,'@1050043 = shaka'));
  AssertTrue('in', Holds(V,'shaka in @1050043'));
  AssertTrue('of_virgo in @1050043', Holds(V,'of_virgo in @1050043'));
  AssertTrue('the text', Holds(V,'crafted_by in @1050043:0'));
  AssertTrue('exceptional', Holds(V,'@exceptional <> N/A && shaka in @1050043'));
end;

// What ParseLine does before the filter sees the words: variables read, ',' and '.' glued; then the
// words are put together and cut again at spaces, so a whole condition can come from one variable.
procedure TEuoPropLinesTests.TestFilterBuiltAtRunTime;
var
  V : TPropView;
  W : TPropWords;
begin
  V:=Mittens;
  Vars.Values['%cond']:='@1060434 >= 20 && @1060448 >= 20';
  W:=LineWords('prop filter %cond');
  AssertEquals('one variable, seven words', 7, Length(W));
  AssertTrue(PropFilterHolds(V,W));
  Vars.Values['%cond']:='@1060434 >= 20 && @1060448 >= 25';
  AssertFalse(PropFilterHolds(V,LineWords('prop filter %cond')));
  // built with ',' and #spc as a script does
  Vars.Values['#spc']:=' ';
  Vars.Values['%lrc']:='25';
  Vars.Values['%c']:='@1060434';
  W:=LineWords('prop filter %c , #spc , >= , #spc , %lrc');
  AssertEquals(3, Length(W));
  AssertTrue(PropFilterHolds(V,W));
  // a part of it: the operator and the values from variables
  Vars.Values['%op']:='<';
  Vars.Values['%min']:='31';
  AssertTrue(PropFilterHolds(V,LineWords('prop filter @1060434 %op %min')));
  // two conditions in two variables
  Vars.Values['%a']:='@1060434 >= 20';
  Vars.Values['%b']:='@1060639:2 > 200';
  AssertTrue(PropFilterHolds(V,LineWords('prop filter %a && %b')));
end;

// '@' sticks to the variable rules: a name is built with ',' or '.' like any variable name, and a word
// such as @%cl reads nothing, as %%cl reads nothing.
procedure TEuoPropLinesTests.TestAtFollowsTheVariableRules;
var
  V : TPropView;
  W : TPropWords;
begin
  V:=Mittens;
  Vars.Values['%cl']:='1060434';
  Vars.Values['!cl']:='1060434';
  Vars.Values['*cl']:='1060639';
  Vars.Values['%n']:='2';
  Vars.Values['%min']:='20';
  W:=LineWords('prop filter @ , %cl >= %min');
  AssertEquals('@1060434', W[0]);
  AssertTrue(PropFilterHolds(V,W));
  W:=LineWords('prop filter @ . %cl >= %min');
  AssertEquals('. glues too', '@1060434', W[0]);
  W:=LineWords('prop filter @ , !cl >= %min');
  AssertEquals('a ! variable', '@1060434', W[0]);
  W:=LineWords('prop filter @ , *cl , : , %n > 200');
  AssertEquals('a * variable and an argument', '@1060639:2', W[0]);
  AssertTrue(PropFilterHolds(V,W));
  // %%cl and !%cl read nothing: neither does @%cl
  W:=LineWords('prop filter @%cl >= %min');
  AssertEquals('@%cl stays as written', '@%cl', W[0]);
  AssertEquals('N/A', PropValueWord(V,W[0]));
  AssertFalse(PropFilterHolds(V,W));
  AssertEquals('as %%cl does', '%%cl', LineWords('prop filter %%cl')[0]);
  AssertEquals('and !%cl', '!%cl', LineWords('prop filter !%cl')[0]);
  // a '.' chain builds the name before it is read, as for variables: @%cl:2 reads nothing either
  W:=LineWords('prop filter @ . %cl . : . %n > 200');
  AssertEquals('@%cl:2', W[0]);
  AssertEquals('N/A', PropValueWord(V,W[0]));
end;

procedure TEuoPropLinesTests.TestFilterNeedsAValue;
begin
  AssertFalse(PropFilterHasValue(Words('1 = 1')));
  AssertFalse('N/A from a misspelled variable', PropFilterHasValue(Words('N/A')));
  AssertFalse('@ alone', PropFilterHasValue(Words('@ = 1')));
  AssertTrue(PropFilterHasValue(Words('@1 <> N/A')));
  AssertFalse(PropFilterHasValue(nil));
end;

procedure TEuoPropLinesTests.TestKeepItemsIn;
var
  List  : TList;
  Items : array[0..3] of TItemRes;
  I     : Integer;
  IDs   : TPropIDs;
begin
  List:=TList.Create;
  try
    for I:=0 to 3 do
    begin
      FillChar(Items[I],SizeOf(Items[I]),0);
      Items[I].ItemID:=100+I;
      List.Add(@Items[I]);
    end;
    SetLength(IDs,3);
    IDs[0]:=103;
    IDs[1]:=101;
    IDs[2]:=999;
    KeepItemsIn(List,IDs);
    AssertEquals(2, List.Count);
    AssertEquals('order kept', 101, TItemRes(List[0]^).ItemID);
    AssertEquals(103, TItemRes(List[1]^).ItemID);
    KeepItemsIn(List,nil);
    AssertEquals('none kept', 0, List.Count);
  finally
    List.Free;
  end;
end;

// Every condition of the Examples table on the site's commands/prop.md (and of its scripts), on items whose
// lines are as a shard sends them: each keeps exactly the items the table says. If the page changes, change
// this test with it.
procedure TEuoPropLinesTests.TestFilterExamplesOfThePropPage;
var
  RingA, RingB, Book, Mitt, Katana, Plate, Stack, Helm, Robe, Tools, Bod20, Bod15 : TPropView;

  // "K" for each item the condition keeps, "." for the others, in the order above
  function Keeps(const Cond : String) : String;
  var
    All : array[0..11] of TPropView;
    I   : Integer;
    W   : TPropWords;
  begin
    All[0]:=RingA; All[1]:=RingB; All[2]:=Book; All[3]:=Mitt; All[4]:=Katana; All[5]:=Plate;
    All[6]:=Stack; All[7]:=Helm; All[8]:=Robe; All[9]:=Tools; All[10]:=Bod20; All[11]:=Bod15;
    W:=LineWords('prop filter '+Cond);
    Result:='';
    for I:=0 to High(All) do
      if PropFilterHolds(All[I],W) then Result:=Result+'K' else Result:=Result+'.';
  end;

begin
  Texts.AddOrSetValue(1000010,'gold ring');
  Texts.AddOrSetValue(1000011,'spellbook');
  Texts.AddOrSetValue(1000012,'katana');
  Texts.AddOrSetValue(1000013,'platemail tunic');
  Texts.AddOrSetValue(1000014,'bone helm');
  Texts.AddOrSetValue(1000015,'robe');
  Texts.AddOrSetValue(1027864,'tool kit');
  Texts.AddOrSetValue(1060413,'faster casting ~1_val~');
  Texts.AddOrSetValue(1060483,'spell damage increase ~1_val~%');
  Texts.AddOrSetValue(1038021,'Blessed');
  Texts.AddOrSetValue(1044085,'Magery');
  Texts.AddOrSetValue(1060584,'uses remaining: ~1_val~');
  Texts.AddOrSetValue(1045151,'a bulk order deed');
  Texts.AddOrSetValue(1060654,'small bulk order');
  Texts.AddOrSetValue(1045141,'All items must be exceptional.');
  Texts.AddOrSetValue(1045143,'All items must be made with shadow iron ingots.');
  Texts.AddOrSetValue(1060656,'amount to make: ~1_val~');
  Texts.AddOrSetValue(1060658,'~1_val~: ~2_val~');
  Texts.AddOrSetValue(1025130,'helmet');
  RingA:=View([L(1000010),L(1060433,'10'),L(1060412,'1')]);
  RingB:=View([L(1000010),L(1060434,'20'),L(1060413,'1'),L(1060483,'12')]);
  Book:=View([L(1000011),L(1038021),L(1060412,'2'),L(1060413,'1')]);
  Mitt:=Mittens;            // lower reagent cost 30, resists 20 3 20 4 4, durability 157 / 219
  Katana:=View([L(1000012),L(1060636),L(1050043,'Shaka of Virgo'),L(1060639,'40'#9'225')]);
  Plate:=View([L(1000013),L(1060448,'25'),L(1060447,'15'),L(1060445,'15'),L(1060449,'10'),L(1060446,'10'),
    L(1060639,'90'#9'200')]);
  Stack:=View([L(1050039,'150'#9'#1023613')]);
  Helm:=View([L(1000014),L(1060448,'4')]);
  Robe:=View([L(1000015),L(1060451,'#1044085'#9'12')]);
  Tools:=View([L(1027864),L(1060584,'7')]);
  Bod20:=View([L(1045151),L(1038021),L(1060654),L(1045141),L(1045143),L(1060656,'20'),L(1060658,'#1025130'#9'0')]);
  Bod15:=View([L(1045151),L(1038021),L(1060654),L(1045141),L(1045143),L(1060656,'15'),L(1060658,'#1025130'#9'0')]);

  //                                                     RingA RingB Book Mitt Katana Plate Stack Helm Robe Tools Bod20 Bod15
  AssertEquals('cliloc',      'K...........', Keeps('@1060433 >= 10'));
  AssertEquals('text',        'K...........', Keeps('@lower_mana_cost >= 10'));
  AssertEquals('position',    '......K.....', Keeps('@1 >= 100'));
  AssertEquals(':0 in',       'KK..........', Keeps('ring in @1:0'));
  AssertEquals(':0 notin',    'KKKKKKK.KKKK', Keeps('bone notin @1:0'));
  AssertEquals(':2',          '...KKK......', Keeps('@1060639:2 >= 200'));
  AssertEquals('has',         '....K.......', Keeps('@1060636 <> N/A'));
  AssertEquals('has not',     'KK.KKKKKKK..', Keeps('@1038021 = N/A'));
  AssertEquals('text value',  '....K.......', Keeps('@1050043 = Shaka_of_Virgo'));
  AssertEquals('in a value',  '....K.......', Keeps('shaka in @1050043'));
  AssertEquals('skill',       '........K...', Keeps('@magery:2 >= 10'));
  AssertEquals('and',         'K...........', Keeps('@1060433 >= 10 && @1060412 >= 1'));
  AssertEquals('or',          '...K.K......', Keeps('@1060447 >= 15 || @1060445 >= 15'));
  AssertEquals('not',         'KKKK.KKKKKKK', Keeps('! ( @1060636 <> N/A )'));
  AssertEquals('nested',      '.K..........',
    Keeps('( @1060433 >= 10 || @1060434 >= 20 ) && ( @1060412 >= 2 || ( @1060413 >= 1 && @1060483 >= 10 ) )'));
  AssertEquals('sum',         '.....K......', Keeps('@1060448 + @1060447 + @1060445 + @1060449 + @1060446 >= 70'));
  AssertEquals('page: a missing fire resist adds 0', '.....K......', Keeps('@1060448 + @1060447 >= 30'));
  AssertEquals('the helm (4, no fire resist) adds 0', '...K.K.K....', Keeps('@1060448 + @1060447 >= 4'));
  AssertEquals('worn',        '....KK......', Keeps('@1060639 <> N/A && @1060639:1 * 100 / @1060639:2 < 50'));
  // why the page tests the line first: dividing by a missing value (0) gives 0, below 50
  AssertEquals('worn, unguarded', 'KKK.KKKKKKKK', Keeps('@1060639:1 * 100 / @1060639:2 < 50'));
  AssertEquals('uses',        '.........K..', Keeps('@1060584 < 10'));
  AssertEquals('bod',         '..........K.',
    Keeps('@1060654 <> N/A && @1045141 <> N/A && @1045143 <> N/A && @1060656 = 20'));
  // N/A in a comparison: false both ways
  AssertEquals('>= on N/A',   'K...........', Keeps('@1060433 >= 10'));
  AssertEquals('< on N/A',    '............', Keeps('@1060433 < 10'));
  // the order of operations: && before ||
  AssertEquals('&& first', Keeps('@1060433 >= 10 || ( @1060434 >= 20 && @1060412 >= 2 )'),
    Keeps('@1060433 >= 10 || @1060434 >= 20 && @1060412 >= 2'));
  // the variable forms
  Vars.Values['%min']:='10';
  Vars.Values['%op']:='>=';
  Vars.Values['%cl']:='1060433';
  AssertEquals('%min',        'K...........', Keeps('@1060433 >= %min'));
  AssertEquals('%op',         'K...........', Keeps('@1060433 %op %min'));
  AssertEquals('@ , %cl',     'K...........', Keeps('@ , %cl >= 10'));
  AssertEquals('@ , %cl %op', 'K...........', Keeps('@ , %cl %op %min'));
  Vars.Values['%cl']:='1060639';
  Vars.Values['%n']:='2';
  AssertEquals('@ , %cl , : , %n', '...KKK......', Keeps('@ , %cl , : , %n >= 200'));
  Vars.Values['%cond']:='( @1060433 >= 10 || @1060434 >= 20 ) && ( @1060412 >= 2 || ( @1060413 >= 1 && @1060483 >= 10 ) )';
  AssertEquals('%cond',       '.K..........', Keeps('%cond'));
  // two filters in a row narrow twice, like one with &&
  AssertEquals('second filter on the first one''s items',
    Keeps('@1060448 + @1060447 + @1060445 + @1060449 + @1060446 >= 70 && @1060639 <> N/A && ' +
      '@1060639:1 * 100 / @1060639:2 < 50'),
    '.....K......');
end;

// The page's run-time conditions are built with SET lines: what SET stores (its words glued as ParseLine glues
// them, the first one kept) is the condition PROP FILTER then cuts at spaces.
procedure TEuoPropLinesTests.TestFilterConditionsFromSetLines;
var
  V : TPropView;

  procedure SetLine(const Line : String);
  var
    Par : TStringList;
  begin
    Par:=TStringList.Create;
    try
      Par.Delimiter:=' ';
      Par.StrictDelimiter:=True;
      Par.DelimitedText:=Line;
      GlueWords(Par,Subst,True);
      Vars.Values[Par[1]]:=Par[2];
    finally
      Par.Free;
    end;
  end;

begin
  Vars.Values['#spc']:=' ';
  Vars.Values['%lmc']:='10';
  SetLine('set %cond @1060433 , #spc , >= , #spc , %lmc');
  AssertEquals('@1060433 >= 10', Vars.Values['%cond']);
  SetLine('set %cond %cond , #spc , && , #spc , @1060412 , #spc , >= , #spc , 1');
  AssertEquals('@1060433 >= 10 && @1060412 >= 1', Vars.Values['%cond']);
  SetLine('set %cond @1060433 , #spc , >= , #spc , %lmc');
  SetLine('set %cond ( , #spc , %cond , #spc , ) , #spc , || , #spc , @1060636 , #spc , <> , #spc , N/A');
  AssertEquals('( @1060433 >= 10 ) || @1060636 <> N/A', Vars.Values['%cond']);
  V:=View([L(1020000),L(1060636)]);
  AssertTrue('exceptional passes the wrapped condition', PropFilterHolds(V,LineWords('prop filter %cond')));
  V:=View([L(1020000),L(1060433,'12')]);
  AssertTrue('so does lower mana cost 12', PropFilterHolds(V,LineWords('prop filter %cond')));
  V:=View([L(1020000),L(1060433,'5')]);
  AssertFalse('lower mana cost 5 does not', PropFilterHolds(V,LineWords('prop filter %cond')));
end;

initialization
  RegisterTest(TEuoPropLinesTests);
end.
