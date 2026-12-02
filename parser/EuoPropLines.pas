unit EuoPropLines;

{
  Port addition (PROP, 2026-12-01): what the PROP command makes of an item's tooltip lines, with no client
  and no interpreter, so all of it runs in the test suite. TEuoInterpreter.PropProc brings the lines
  (uopropscan.ReadItemView / ScanItemViews, read from the client's tooltip cache as SCANPROPS reads it) and
  puts the answer in #PropRes. docs/property-cache-analysis.md section 12; the reference is the site's
  commands/prop.md.

  - A line is chosen by a key: a whole number 1 to 64 is a position (1 = the name); 500000 and up is a cliloc
    number (a 1076226 line counts as the cliloc it names, uoprops.TPropFormatter.View); anything else is a
    text, found in the line's text as FINDJOURNAL finds its texts (EuoJournalSearch.HasAnyText: the IN test,
    ignoring case, a space matching '_'). The first match counts.
  - A line's value: 0 its text, n its n-th argument (numbered as the cliloc's ~n_~ tokens). A line without
    arguments has one empty argument, as the client's splitter gives. A line known only from #Property's
    text (old clients, objects the cache has nothing for) has a text and no arguments, and cliloc 0.
  - FILTER: the condition is an IF expression. Its words are cut again at every space (a whole condition may
    come from one variable); each word '@key' or '@key:n' becomes the item's value (n 1 when left out), its
    spaces written '_', or N/A when the item lacks that line or argument; then the words are evaluated by IF's
    own code (EuoScriptWords.WordsToParList, EuoExpression.Eval) and the item stays when the result is -1, as
    IF's test is. '@' is no variable prefix (EuoScriptWords.IsVar), so these words reach the filter as
    written: '@%x' reads nothing, as '%%x' reads nothing.
  - Every text here is UTF-8: PropViewUtf8 converts the client's one byte per letter, as #FindProp does.
  - Port addition (PROP speed, 2026-12-02): PropViewUtf8Keep converts only a view it has not just converted. The
    reader gives an unchanged tooltip back as the same array (uoprops.TPropCache), and the copy kept in Raw holds
    that array alive, so the same address means the same view.
}

{$mode delphi}{$H+}

interface

uses
  SysUtils, uoprops;

type
  TPropWords = array of String;

const
  PROP_NA       = 'N/A';
  PROP_MAX_LINE = 64;          // positions 1..64 (the most lines a tooltip read gives, TUOCmd.ReadPropEntry)
  PROP_MIN_CL   = 500000;      // a key from here up is a cliloc number

// The view with its texts and arguments in UTF-8 (RawArgs stays one byte per letter, for uo.dll).
function PropViewUtf8(const V : TPropView) : TPropView;
// PropViewUtf8 of V, kept in Raw / Utf8 (the caller's): when V is the view converted last, its copy again.
function PropViewUtf8Keep(const V : TPropView; var Raw, Utf8 : TPropView) : TPropView;

// The first line at or after From (1-based) that Key chooses, or 0.
function PropFindLine(const V : TPropView; const Key : String; From : Integer) : Integer;
// Line's (1-based) value: N=0 its text, N>=1 its N-th argument. False: no such line or argument.
function PropLineValue(const V : TPropView; Line, N : Integer; out Value : String) : Boolean;

// Whether VERB (upper case) takes that many words after it (the item included); checked before the item is
// read, so a broken line reads nothing.
function PropVerbValid(const Verb : String; Words : Integer) : Boolean;
// COUNT / GET / FIND / CLILOC: #PropRes for the item's lines. Params are the words after the item.
function PropAnswer(const V : TPropView; const Verb : String; const Params : array of String) : String;

// FILTER: the condition's words, cut at every space and tab.
function PropFilterWords(const Text : String) : TPropWords;
// Whether a word is an item value ('@' and at least one more character).
function PropIsValueWord(const W : String) : Boolean;
function PropFilterHasValue(const Words : TPropWords) : Boolean;
// The value a '@key[:n]' word stands for on this item.
function PropValueWord(const V : TPropView; const W : String) : String;
// Whether the condition holds for this item.
function PropFilterHolds(const V : TPropView; const Words : TPropWords) : Boolean;

implementation

uses
  Classes, EuoTokens, EuoScriptWords, EuoExpression, EuoJournalSearch, EuoTextEncoding;

////////////////////////////////////////////////////////////////////////////////
function PropViewUtf8(const V : TPropView) : TPropView;
var
  I, J : Integer;
begin
  SetLength(Result,Length(V));
  for I:=0 to High(V) do
  begin
    Result[I].Cl:=V[I].Cl;
    Result[I].Text:=Latin1ToUtf8(V[I].Text);
    SetLength(Result[I].Args,Length(V[I].Args));
    for J:=0 to High(V[I].Args) do Result[I].Args[J]:=Latin1ToUtf8(V[I].Args[J]);
    Result[I].RawArgs:=V[I].RawArgs;
    Result[I].HasArgs:=V[I].HasArgs;
  end;
end;

function PropViewUtf8Keep(const V : TPropView; var Raw, Utf8 : TPropView) : TPropView;
begin
  if (Length(V)=0) or (Pointer(V)<>Pointer(Raw)) then
  begin
    Raw:=V;
    Utf8:=PropViewUtf8(V);
  end;
  Result:=Utf8;
end;

////////////////////////////////////////////////////////////////////////////////
function AllDigits(const S : String) : Boolean;
var
  I : Integer;
begin
  Result:=(S<>'') and (Length(S)<=10);
  for I:=1 to Length(S) do
    if not (S[I] in ['0'..'9']) then Exit(False);
end;

function PropFindLine(const V : TPropView; const Key : String; From : Integer) : Integer;
var
  N    : Int64;
  I    : Integer;
  Text : String;
begin
  Result:=0;
  if From<1 then From:=1;
  if AllDigits(Key) then
  begin
    N:=StrToInt64(Key);
    if (N>=1) and (N<=PROP_MAX_LINE) then
    begin
      if (N>=From) and (N<=Length(V)) then Result:=N;
      Exit;
    end;
    if N>=PROP_MIN_CL then
    begin
      for I:=From-1 to High(V) do
        if V[I].Cl=N then Exit(I+1);
      Exit;
    end;
  end;
  Text:=StringReplace(Key,' ','_',[rfReplaceAll]);
  for I:=From-1 to High(V) do
    if HasAnyText(V[I].Text,[Text]) then Exit(I+1);
end;

function PropLineValue(const V : TPropView; Line, N : Integer; out Value : String) : Boolean;
begin
  Value:='';
  Result:=False;
  if (Line<1) or (Line>Length(V)) or (N<0) then Exit;
  if N=0 then Value:=V[Line-1].Text
  else begin
    if not V[Line-1].HasArgs or (N>Length(V[Line-1].Args)) then Exit;
    Value:=V[Line-1].Args[N-1];
  end;
  Result:=True;
end;

////////////////////////////////////////////////////////////////////////////////
function PropVerbValid(const Verb : String; Words : Integer) : Boolean;
begin
  if Verb='COUNT' then Result:=Words=1
  else if (Verb='GET') or (Verb='FIND') then Result:=(Words=2) or (Words=3)
  else if Verb='CLILOC' then Result:=Words=2
  else Result:=False;
end;

// A whole number from Min up, as written (no sign, no letters).
function WholeFrom(const S : String; Min : Integer; out N : Integer) : Boolean;
begin
  N:=0;
  Result:=AllDigits(S) and TryStrToInt(S,N) and (N>=Min);
end;

function PropAnswer(const V : TPropView; const Verb : String; const Params : array of String) : String;
var
  Line, N : Integer;
  Value   : String;
begin
  Result:=PROP_NA;
  if not PropVerbValid(Verb,Length(Params)+1) then Exit;
  if Verb='COUNT' then
  begin
    Result:=IntToStr(Length(V));
    Exit;
  end;
  if Verb='FIND' then
  begin
    N:=1;
    if (Length(Params)>1) and not WholeFrom(Params[1],1,N) then Exit;
    Result:=IntToStr(PropFindLine(V,Params[0],N));
    Exit;
  end;
  Line:=PropFindLine(V,Params[0],1);
  if Line=0 then Exit;
  if Verb='CLILOC' then
  begin
    Result:=IntToStr(V[Line-1].Cl);
    Exit;
  end;
  N:=0;                                              // GET
  if (Length(Params)>1) and not WholeFrom(Params[1],0,N) then Exit;
  if PropLineValue(V,Line,N,Value) then Result:=Value;
end;

////////////////////////////////////////////////////////////////////////////////
function PropFilterWords(const Text : String) : TPropWords;
var
  S    : String;
  P, N : Integer;
begin
  SetLength(Result,0);
  S:=StringReplace(Text,#9,' ',[rfReplaceAll])+' ';
  N:=0;
  repeat
    P:=Pos(' ',S);
    if P=0 then Break;
    if P>1 then
    begin
      SetLength(Result,N+1);
      Result[N]:=Copy(S,1,P-1);
      Inc(N);
    end;
    Delete(S,1,P);
  until S='';
end;

function PropIsValueWord(const W : String) : Boolean;
begin
  Result:=(Length(W)>=2) and (W[1]='@');
end;

function PropFilterHasValue(const Words : TPropWords) : Boolean;
var
  I : Integer;
begin
  Result:=False;
  for I:=0 to High(Words) do
    if PropIsValueWord(Words[I]) then Exit(True);
end;

// '@key' is argument 1 of the line key chooses; '@key:n' argument n (0 its text). A ':' not followed by
// digits up to the end belongs to the key ('@weight:' looks for the text 'weight:').
function PropValueWord(const V : TPropView; const W : String) : String;
var
  Key  : String;
  P, N : Integer;
  Line : Integer;
begin
  Result:=PROP_NA;
  Key:=Copy(W,2,MaxInt);
  N:=1;
  P:=LastDelimiter(':',Key);
  if (P>0) and AllDigits(Copy(Key,P+1,MaxInt)) and TryStrToInt(Copy(Key,P+1,MaxInt),N) then
    Key:=Copy(Key,1,P-1);
  if Key='' then Exit;
  Line:=PropFindLine(V,Key,1);
  if (Line>0) and PropLineValue(V,Line,N,Result) then
    Result:=StringReplace(Result,' ','_',[rfReplaceAll])
  else Result:=PROP_NA;
end;

function PropFilterHolds(const V : TPropView; const Words : TPropWords) : Boolean;
var
  L  : TStringList;
  PL : TParList;
  I  : Integer;
begin
  Result:=False;
  if Length(Words)=0 then Exit;
  L:=TStringList.Create;
  PL:=TParList.Create;
  try
    for I:=0 to High(Words) do
      if PropIsValueWord(Words[I]) then L.Add(PropValueWord(V,Words[I]))
      else L.Add(Words[I]);
    WordsToParList(L,PL);
    EuoExpression.Eval(PL,0);
    Result:=PL[0].Int=-1;
  finally
    PL.Free;
    L.Free;
  end;
end;

end.
