unit UoGumpElemsTests;

{ gump generic read without a client (port addition, uo\uogumpelems.pas): ReadGumpElems over fake gumps laid out
  as the client keeps them (docs\gump-content-analysis.md sections 4, 5, 5.1 and 5.2), on both layouts,
  and the text the #GenericGumpElem... variables show for each kind: the layout word, the arguments in the
  layout's order with the text last, the N/A rules, the HTML colour and its defaults. Also what a broken
  gump must not do: loop, read a kind the client has not got, or fail on a text it cannot read. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry, uogumpelems;

type
  // A piece of fake client memory: reads outside it fail, as ReadProcessMemory's do.
  TFakeGumpMem = class
  public
    Mem    : array of Byte;
    Base   : Cardinal;
    Top    : Cardinal;
    L      : TGumpLayout;
    constructor Create(Modern : Boolean);
    function  Read(Addr : Cardinal; Buf : Pointer; Len : Cardinal) : Boolean;
    function  Alloc(Size : Cardinal) : Cardinal;
    procedure D(Addr, V : Cardinal);
    procedure Wide(Addr : Cardinal; const W : UnicodeString);
    function  NewGump : Cardinal;
    function  Elem(Kind, X, Y, W, H : Integer) : Cardinal;
    procedure Text(E : Cardinal; const W : UnicodeString);
    procedure Html(E, Flags, Colour : Cardinal);
    procedure Chain(First : Cardinal; const Elems : array of Cardinal);
  end;

  TUoGumpElemsTests = class(TTestCase)
  private
    M : TFakeGumpMem;
    G : Cardinal;
    Data : TGumpData;
    procedure Open(Modern : Boolean);
    function  ReadAll : TGumpReadStatus;
    function  Field(const E : TGumpElem; F : TGumpElemField) : String;
    function  One(E : Cardinal) : TGumpElem;
    procedure Kind(E : Cardinal; const Word, Args : String);
  protected
    procedure TearDown; override;
  published
    procedure TestElementsInLayoutOrderWithGroupChildren;
    procedure TestModernLayoutReadsTheSame;
    procedure TestPageAndFlags;
    procedure TestTextKindsLoseTheTwoPixels;
    procedure TestWordsAndArgsPerKind;
    procedure TestTextEntryLimited;
    procedure TestButtonPageAndReply;
    procedure TestHtmlColourAndDefaults;
    procedure TestHtmlWithoutItsRowsReadsNA;
    procedure TestPlainText;
    procedure TestNotAvailableFields;
    procedure TestCheckboxLiveAndShardState;
    procedure TestArgsTextOnOneLine;
    procedure TestUnicodeText;
    procedure TestLoopStopsAtTheCap;
    procedure TestUnknownKindIsBadLayout;
    procedure TestUnreadableElement;
    procedure TestUnreadableTextIsEmpty;
    procedure TestLongTextIsCut;
    procedure TestNoItemsRow;
    procedure TestHtmlRGB;
  end;

implementation

const
  FakeBase = $20000000;
  FakeSize = $100000;
  VTable   = $00927DE0;

constructor TFakeGumpMem.Create(Modern : Boolean);
begin
  inherited Create;
  SetLength(Mem, FakeSize);
  FillChar(Mem[0], FakeSize, 0);
  Base := FakeBase;
  Top := FakeBase + $100;
  if Modern then
  begin
    L.Items := $188; L.Page := $154; L.Flags := $16C;
    L.Html := $A0; L.HtmlFlags := $1F8; L.HtmlText := $20C;
  end
  else
  begin
    L.Items := $E8; L.Page := $BC; L.Flags := $D4;
    L.Html := $94; L.HtmlFlags := $108; L.HtmlText := $11C;
  end;
end;

function TFakeGumpMem.Read(Addr : Cardinal; Buf : Pointer; Len : Cardinal) : Boolean;
begin
  Result := (Addr >= Base) and (QWord(Addr) + Len <= QWord(Base) + Length(Mem));
  if Result then Move(Mem[Addr - Base], Buf^, Len);
end;

function TFakeGumpMem.Alloc(Size : Cardinal) : Cardinal;
begin
  Result := Top;
  Top := (Top + Size + 15) and not Cardinal(15);
end;

procedure TFakeGumpMem.D(Addr, V : Cardinal);
begin
  Move(V, Mem[Addr - Base], 4);
end;

procedure TFakeGumpMem.Wide(Addr : Cardinal; const W : UnicodeString);
begin
  if W <> '' then Move(W[1], Mem[Addr - Base], Length(W) * 2);
  Mem[Addr - Base + Cardinal(Length(W)) * 2] := 0;
  Mem[Addr - Base + Cardinal(Length(W)) * 2 + 1] := 0;
end;

function TFakeGumpMem.NewGump : Cardinal;
begin
  Result := Alloc($300);
  D(Result, $00927E04);
end;

function TFakeGumpMem.Elem(Kind, X, Y, W, H : Integer) : Cardinal;
begin
  Result := Alloc($C0);
  D(Result, VTable);
  D(Result + GE_KIND, Cardinal(Kind));
  D(Result + GE_X, Cardinal(X));
  D(Result + GE_Y, Cardinal(Y));
  D(Result + GE_W, Cardinal(W));
  D(Result + GE_H, Cardinal(H));
  D(Result + GE_TOOLTIP, Cardinal(TOOLTIP_NONE));
end;

procedure TFakeGumpMem.Text(E : Cardinal; const W : UnicodeString);
var
  A : Cardinal;
begin
  A := Alloc(Length(W) * 2 + 2);
  Wide(A, W);
  D(E + GE_TEXT, A);
end;

procedure TFakeGumpMem.Html(E, Flags, Colour : Cardinal);
var
  Ctl, T : Cardinal;
begin
  Ctl := Alloc($240);
  T := Alloc($20);
  D(E + L.Html, Ctl);
  D(Ctl + L.HtmlFlags, Flags);
  D(Ctl + L.HtmlText, T);
  D(T + HTML_COLOUR, Colour);
end;

// First's list (a gump's +Items, or a group's +$2C) through +$30.
procedure TFakeGumpMem.Chain(First : Cardinal; const Elems : array of Cardinal);
var
  I : Integer;
begin
  D(First, Elems[0]);
  for I := 0 to High(Elems) - 1 do D(Elems[I] + GE_NEXT, Elems[I + 1]);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TUoGumpElemsTests.Open(Modern : Boolean);
begin
  FreeAndNil(M);
  M := TFakeGumpMem.Create(Modern);
  G := M.NewGump;
  ClearGumpData(Data);
end;

procedure TUoGumpElemsTests.TearDown;
begin
  FreeAndNil(M);
end;

function TUoGumpElemsTests.ReadAll : TGumpReadStatus;
begin
  Result := ReadGumpElems(@M.Read, G, M.L, Data);
end;

function TUoGumpElemsTests.Field(const E : TGumpElem; F : TGumpElemField) : String;
begin
  if not GumpElemFieldText(E, True, F, Result) then Result := 'N/A';
end;

// The element E alone in the gump, read back.
function TUoGumpElemsTests.One(E : Cardinal) : TGumpElem;
begin
  M.D(E + GE_NEXT, 0);
  M.D(G + M.L.Items, E);
  AssertTrue('read', ReadAll = grsOk);
  AssertEquals('one element', 1, Data.Count);
  Result := Data.Elems[0];
end;

procedure TUoGumpElemsTests.Kind(E : Cardinal; const Word, Args : String);
var
  R : TGumpElem;
begin
  R := One(E);
  AssertEquals(Word + ': word', Word, Field(R, geKind));
  AssertEquals(Word + ': args', Args, Field(R, geArgs));
end;

////////////////////////////////////////////////////////////////////////////////
procedure TUoGumpElemsTests.TestElementsInLayoutOrderWithGroupChildren;
var
  Bg, Grp, R1, R2, Btn, Pic : Cardinal;
begin
  Open(False);
  Bg := M.Elem(GK_RESIZEPIC, 0, 0, 300, 200);
  Grp := M.Elem(GK_GROUP, 0, 0, 0, 0);
  M.D(Grp + GE_GROUP, 1);
  R1 := M.Elem(GK_RADIO, 10, 10, 20, 20);
  R2 := M.Elem(GK_RADIO, 10, 40, 20, 20);
  M.D(R1 + GE_GROUP, 1);
  M.D(R2 + GE_GROUP, 1);
  M.D(R2 + GE_ID, 2);
  Btn := M.Elem(GK_BUTTON, 50, 150, 60, 20);
  Pic := M.Elem(GK_GUMPPIC, 5, 5, 0, 0);
  M.Chain(G + M.L.Items, [Bg, Grp, Btn, Pic]);
  M.Chain(Grp + GE_CHILD, [R1, R2]);
  AssertTrue('ok', ReadAll = grsOk);
  AssertEquals('six elements', 6, Data.Count);
  AssertEquals('resizepic', Field(Data.Elems[0], geKind));
  AssertEquals('group', Field(Data.Elems[1], geKind));
  AssertEquals('group args: its number', '1', Field(Data.Elems[1], geArgs));
  AssertEquals('its children next', 'radio', Field(Data.Elems[2], geKind));
  AssertEquals('radio', Field(Data.Elems[3], geKind));
  AssertEquals('second radio', '2', Field(Data.Elems[3], geID));
  AssertEquals('child group', '1', Field(Data.Elems[3], geGroup));
  AssertEquals('then the rest of the list', 'button', Field(Data.Elems[4], geKind));
  AssertEquals('to its end', 'gumppic', Field(Data.Elems[5], geKind));
  AssertFalse(Data.Truncated);
end;

procedure TUoGumpElemsTests.TestModernLayoutReadsTheSame;
var
  A, B : Cardinal;
begin
  Open(True);
  A := M.Elem(GK_TEXT, 30, 40, 52, 18);
  M.D(A + GE_ART, 1152);
  M.Text(A, 'Hello');
  B := M.Elem(GK_HTML, 10, 60, 200, 100);
  M.Text(B, 'Hi');
  M.Html(B, 0, HTML_DEFAULT);
  M.Chain(G + M.L.Items, [A, B]);
  M.D(G + M.L.Page, 1);
  AssertTrue('ok', ReadAll = grsOk);
  AssertEquals(2, Data.Count);
  AssertEquals('30 40 1152 Hello', Field(Data.Elems[0], geArgs));
  AssertEquals('html control at +$A0', '10 60 200 100 1 1 Hi', Field(Data.Elems[1], geArgs));
  AssertEquals('page at +$154', 1, Data.Page);
end;

procedure TUoGumpElemsTests.TestPageAndFlags;
begin
  Open(False);
  M.Chain(G + M.L.Items, [M.Elem(GK_GUMPPIC, 0, 0, 0, 0)]);
  M.D(G + M.L.Page, 2);
  M.D(G + M.L.Flags, 1);
  M.D(G + M.L.Flags + 4, 0);
  M.D(G + M.L.Flags + 8, 1);
  AssertTrue(ReadAll = grsOk);
  AssertTrue('page known', Data.PageValid);
  AssertEquals('page', 2, Data.Page);
  AssertTrue(Data.FlagsValid);
  AssertTrue('movable', Data.Movable);
  AssertFalse('disposable', Data.Disposable);
  AssertTrue('closable', Data.Closable);
  M.L.Page := 0;
  M.L.Flags := 0;
  AssertTrue(ReadAll = grsOk);
  AssertFalse('no page row', Data.PageValid);
  AssertFalse('no flags row', Data.FlagsValid);
  AssertEquals('the elements all the same', 1, Data.Count);
end;

procedure TUoGumpElemsTests.TestTextKindsLoseTheTwoPixels;
var
  E : Cardinal;
begin
  Open(False);
  E := M.Elem(GK_CROPPEDTEXT, 1, 2, 102, 22);
  AssertEquals('croppedtext', '100', Field(One(E), geSizeX));
  AssertEquals('20', Field(One(E), geSizeY));
  E := M.Elem(GK_TEXTENTRY, 1, 2, 202, 22);
  M.D(E + GE_PARAM, TEXTENTRY_PLAIN);
  AssertEquals('textentry', '200', Field(One(E), geSizeX));
  E := M.Elem(GK_TEXT, 1, 2, 47, 18);
  AssertEquals('text', '45', Field(One(E), geSizeX));
  E := M.Elem(GK_RESIZEPIC, 1, 2, 300, 200);
  AssertEquals('other kinds keep theirs', '300', Field(One(E), geSizeX));
end;

procedure TUoGumpElemsTests.TestWordsAndArgsPerKind;
var
  E : Cardinal;
begin
  Open(False);
  E := M.Elem(GK_GUMPPIC, 10, 20, 0, 0); M.D(E + GE_ART, 5000);
  Kind(E, 'gumppic', '10 20 5000');
  M.D(E + GE_HUE, 33);
  Kind(E, 'gumppic', '10 20 5000 33');
  E := M.Elem(GK_TILEPIC, 10, 20, 0, 0); M.D(E + GE_ART, 3821); M.D(E + GE_HUE, 1153);
  Kind(E, 'tilepic', '10 20 3821 1153');
  E := M.Elem(GK_GUMPPICPHUED, 10, 20, 0, 0); M.D(E + GE_ART, 5000);
  Kind(E, 'gumppicphued', '10 20 5000 0');
  E := M.Elem(GK_RESIZEPIC, 0, 0, 300, 200); M.D(E + GE_ART, 9200);
  Kind(E, 'resizepic', '0 0 9200 300 200');
  E := M.Elem(GK_GUMPPICTILED, 0, 0, 50, 60); M.D(E + GE_ART, 2624);
  Kind(E, 'gumppictiled', '0 0 50 60 2624');
  E := M.Elem(GK_PICINPIC, 1, 2, 6, 7); M.D(E + GE_ART, 3); M.D(E + GE_PARAM, 4); M.D(E + GE_PARAM2, 5);
  Kind(E, 'picinpic', '1 2 3 4 5 6 7');
  M.D(E + GE_HUE, 9);
  Kind(E, 'picinpic', '1 2 3 4 5 6 7 9');
  M.D(E + GE_KIND, GK_PICINPICPHUED);
  Kind(E, 'picinpicphued', '1 2 3 4 5 6 7 9');
  E := M.Elem(GK_CHECKERTRANS, 5, 6, 70, 80);
  Kind(E, 'checkertrans', '5 6 70 80');
  E := M.Elem(GK_TEXT, 30, 40, 52, 18); M.D(E + GE_ART, 1152); M.Text(E, 'Hello there');
  Kind(E, 'text', '30 40 1152 Hello there');
  E := M.Elem(GK_CROPPEDTEXT, 30, 40, 102, 22); M.Text(E, 'Long');
  Kind(E, 'croppedtext', '30 40 100 20 0 Long');
  E := M.Elem(GK_BUTTONTILEART, 1, 2, 0, 0);
  M.D(E + GE_ART, 4005); M.D(E + GE_ART2, 4007); M.D(E + GE_FLAGS, 1); M.D(E + GE_ID, 3);
  M.D(E + GE_PARAM2, 3821); M.D(E + GE_TILEHUE, 1153); M.D(E + GE_TILEX, 20); M.D(E + GE_TILEY, 30);
  Kind(E, 'buttontileart', '1 2 4005 4007 1 0 3 3821 1153 20 30');
  AssertEquals('its hue is the tile''s', '1153', Field(One(E), geHue));
  E := M.Elem(GK_CHECKBOX, 1, 2, 0, 0);
  M.D(E + GE_ART, 210); M.D(E + GE_ART2, 211); M.D(E + GE_PARAM, 1); M.D(E + GE_ID, 9);
  Kind(E, 'checkbox', '1 2 210 211 1 9');
  M.D(E + GE_KIND, GK_RADIO);
  Kind(E, 'radio', '1 2 210 211 1 9');
  E := M.Elem(GK_HTML, 10, 10, 200, 100); M.Text(E, '<B>Hi</B>'); M.Html(E, 0, HTML_DEFAULT);
  Kind(E, 'htmlgump', '10 10 200 100 1 1 <B>Hi</B>');
end;

procedure TUoGumpElemsTests.TestTextEntryLimited;
var
  E : Cardinal;
begin
  Open(False);
  E := M.Elem(GK_TEXTENTRY, 30, 40, 202, 22);
  M.D(E + GE_ID, 7);
  M.D(E + GE_PARAM, TEXTENTRY_PLAIN);
  M.Text(E, 'typed');
  Kind(E, 'textentry', '30 40 200 20 0 7 typed');
  M.D(E + GE_PARAM, 12);
  Kind(E, 'textentrylimited', '30 40 200 20 0 7 12 typed');
  AssertEquals('its ID', '7', Field(One(E), geID));
end;

procedure TUoGumpElemsTests.TestButtonPageAndReply;
var
  E : Cardinal;
begin
  Open(False);
  E := M.Elem(GK_BUTTON, 10, 10, 0, 0);
  M.D(E + GE_ART, 4005); M.D(E + GE_ART2, 4007);
  M.D(E + GE_FLAGS, 2);                           // turns the page, sends nothing
  M.D(E + GE_PARAM, 2);
  Kind(E, 'button', '10 10 4005 4007 0 2 0');
  M.D(E + GE_FLAGS, 1);                           // answers
  M.D(E + GE_PARAM, 0);
  M.D(E + GE_ID, 1);
  Kind(E, 'button', '10 10 4005 4007 1 0 1');
  AssertEquals('art', '4005', Field(One(E), geArt));
  AssertEquals('art2', '4007', Field(One(E), geArt2));
  AssertEquals('no hue', 'N/A', Field(One(E), geHue));
end;

procedure TUoGumpElemsTests.TestHtmlColourAndDefaults;
var
  E : Cardinal;
begin
  Open(False);
  E := M.Elem(GK_HTML, 0, 0, 100, 50);
  M.Text(E, 'text');
  M.Html(E, 0, HTML_DEFAULT);
  AssertEquals('bg, scroll, no colour', '0 0 100 50 1 1 text', Field(One(E), geArgs));
  AssertEquals('hue 0', '0', Field(One(E), geHue));
  M.Html(E, HTML_NOBG, HTML_DEFAULT_SB);
  AssertEquals('no bg, scroll: $7BDE is the default', '0 0 100 50 0 1 text', Field(One(E), geArgs));
  AssertEquals('0', Field(One(E), geHue));
  M.Html(E, HTML_NOSCROLL, $7C00);
  AssertEquals('a colour sent', '0 0 100 50 1 0 <BASEFONT COLOR=#FF0000>text</BASEFONT>', Field(One(E), geArgs));
  AssertEquals(IntToStr($7C00), Field(One(E), geHue));
  M.Html(E, HTML_NOBG, HTML_DEFAULT);
  AssertEquals('1 is not the default with a scrollbar and no bg',
    '0 0 100 50 0 1 <BASEFONT COLOR=#000008>text</BASEFONT>', Field(One(E), geArgs));
  AssertEquals('1', Field(One(E), geHue));
  M.Html(E, HTML_NOBG or HTML_NOSCROLL, HTML_DEFAULT);
  AssertEquals('neither', '0 0 100 50 0 0 text', Field(One(E), geArgs));
  AssertEquals('the text keeps its markup', 'text', Field(One(E), geText));
end;

procedure TUoGumpElemsTests.TestHtmlWithoutItsRowsReadsNA;
var
  E : Cardinal;
begin
  Open(False);
  E := M.Elem(GK_HTML, 0, 0, 100, 50);
  M.Text(E, 'text');
  M.Html(E, 0, $7C00);
  M.L.Html := 0;
  AssertEquals('args', 'N/A', Field(One(E), geArgs));
  AssertEquals('hue', 'N/A', Field(One(E), geHue));
  AssertEquals('the text is still read', 'text', Field(One(E), geText));
  AssertEquals('htmlgump', Field(One(E), geKind));
end;

procedure TUoGumpElemsTests.TestPlainText;
var
  E : Cardinal;
begin
  Open(False);
  E := M.Elem(GK_HTML, 0, 0, 100, 50);
  M.Text(E, '<BASEFONT COLOR=#FFFFFF>Hello<BR>world</BASEFONT>');
  M.Html(E, 0, HTML_DEFAULT);
  AssertEquals('Hello world', Field(One(E), gePlain));
  AssertEquals('<BASEFONT COLOR=#FFFFFF>Hello<BR>world</BASEFONT>', Field(One(E), geText));
  E := M.Elem(GK_TEXT, 0, 0, 10, 10);
  M.Text(E, 'a <b> c');
  AssertEquals('only HTML loses its markup', 'a <b> c', Field(One(E), gePlain));
  E := M.Elem(GK_GUMPPIC, 0, 0, 0, 0);
  AssertEquals('no text', 'N/A', Field(One(E), gePlain));
  AssertEquals('N/A', Field(One(E), geText));
end;

procedure TUoGumpElemsTests.TestNotAvailableFields;
var
  E : Cardinal;
  R : TGumpElem;
  F : TGumpElemField;
  S : String;
begin
  Open(False);
  E := M.Elem(GK_GROUP, 0, 0, 0, 0);
  R := One(E);
  AssertEquals('a group has no position', 'N/A', Field(R, gePosX));
  AssertEquals('N/A', Field(R, geSizeY));
  AssertEquals('0', Field(R, gePage));
  E := M.Elem(GK_TEXT, 0, 0, 10, 10);
  R := One(E);
  AssertEquals('a text sends nothing', 'N/A', Field(R, geID));
  AssertEquals('nor has art', 'N/A', Field(R, geArt));
  AssertEquals('nor a state', 'N/A', Field(R, geState));
  AssertEquals('no tooltip', 'N/A', Field(R, geTooltip));
  M.D(E + GE_TOOLTIP, 1061114);
  AssertEquals('a tooltip', '1061114', Field(One(E), geTooltip));
  for F := Low(TGumpElemField) to High(TGumpElemField) do
  begin
    AssertFalse('nothing selected', GumpElemFieldText(R, False, F, S));
    AssertEquals('', S);
  end;
end;

procedure TUoGumpElemsTests.TestCheckboxLiveAndShardState;
var
  E : Cardinal;
begin
  Open(False);
  E := M.Elem(GK_CHECKBOX, 1, 2, 0, 0);
  M.D(E + GE_ART, 210); M.D(E + GE_ART2, 211); M.D(E + GE_ID, 4);
  M.D(E + GE_PARAM, 0);
  M.D(E + GE_STATE, 1);                           // ticked by the player since
  AssertEquals('ticked now', '-1', Field(One(E), geState));
  AssertEquals('args: as the shard sent it', '1 2 210 211 0 4', Field(One(E), geArgs));
  M.D(E + GE_STATE, 0);
  AssertEquals('0', Field(One(E), geState));
end;

procedure TUoGumpElemsTests.TestArgsTextOnOneLine;
var
  E : Cardinal;
begin
  Open(False);
  E := M.Elem(GK_TEXTENTRY, 0, 0, 12, 12);
  M.D(E + GE_PARAM, TEXTENTRY_PLAIN);
  M.Text(E, 'a'#13#10'b'#9'c  ');
  AssertEquals('0 0 10 10 0 0 a  b c', Field(One(E), geArgs));
  AssertEquals('the text as it is', 'a'#13#10'b'#9'c  ', Field(One(E), geText));
  E := M.Elem(GK_TEXT, 0, 0, 2, 2);
  AssertEquals('no text', '0 0 0', Field(One(E), geArgs));
end;

procedure TUoGumpElemsTests.TestUnicodeText;
var
  E : Cardinal;
begin
  Open(False);
  E := M.Elem(GK_TEXT, 0, 0, 10, 10);
  M.Text(E, UnicodeString('Citt') + WideChar($E0) + ' ' + WideChar($142));
  AssertEquals('UTF-8', 'Citt' + #$C3#$A0 + ' ' + #$C5#$82, Field(One(E), geText));
end;

procedure TUoGumpElemsTests.TestLoopStopsAtTheCap;
var
  E : Cardinal;
begin
  Open(False);
  E := M.Elem(GK_GUMPPIC, 0, 0, 0, 0);
  M.D(G + M.L.Items, E);
  M.D(E + GE_NEXT, E);                            // a list that never ends
  AssertTrue('ok', ReadAll = grsOk);
  AssertEquals('the cap', GUMP_ELEM_MAX, Data.Count);
  AssertTrue('truncated', Data.Truncated);
end;

procedure TUoGumpElemsTests.TestUnknownKindIsBadLayout;
var
  A, B : Cardinal;
begin
  Open(False);
  A := M.Elem(GK_GUMPPIC, 0, 0, 0, 0);
  B := M.Elem(40, 0, 0, 0, 0);
  M.Chain(G + M.L.Items, [A, B]);
  AssertTrue('a kind the client has not got', ReadAll = grsBadLayout);
  M.D(B + GE_KIND, Cardinal(-1));
  AssertTrue(ReadAll = grsBadLayout);
  M.D(B + GE_KIND, 16);
  AssertTrue('16 is in range', ReadAll = grsOk);
  AssertEquals('kind16', Field(Data.Elems[1], geKind));
  AssertEquals('N/A', Field(Data.Elems[1], geArgs));
end;

procedure TUoGumpElemsTests.TestUnreadableElement;
var
  A : Cardinal;
begin
  Open(False);
  A := M.Elem(GK_GUMPPIC, 0, 0, 0, 0);
  M.Chain(G + M.L.Items, [A]);
  M.D(A + GE_NEXT, $10);                          // outside the client's memory
  AssertTrue('read failed', ReadAll = grsUnreadable);
  M.D(A + GE_NEXT, M.Alloc($C0));                 // zeros: no vtable
  AssertTrue('zeros are not an element', ReadAll = grsUnreadable);
end;

procedure TUoGumpElemsTests.TestUnreadableTextIsEmpty;
var
  E : Cardinal;
begin
  Open(False);
  E := M.Elem(GK_TEXT, 0, 0, 10, 10);
  M.D(E + GE_TEXT, $10);
  AssertEquals('', Field(One(E), geText));
end;

procedure TUoGumpElemsTests.TestLongTextIsCut;
var
  E : Cardinal;
  W : UnicodeString;
begin
  Open(False);
  W := UnicodeString(StringOfChar('x', GUMP_TEXT_MAX + 500));
  E := M.Elem(GK_TEXT, 0, 0, 10, 10);
  M.Text(E, W);
  AssertEquals(GUMP_TEXT_MAX, Length(Field(One(E), geText)));
end;

procedure TUoGumpElemsTests.TestNoItemsRow;
begin
  Open(False);
  M.L.Items := 0;
  AssertTrue(ReadAll = grsBadLayout);
  AssertEquals(0, Data.Count);
end;

procedure TUoGumpElemsTests.TestHtmlRGB;
begin
  AssertEquals('#FF0000', GumpHtmlRGB($7C00));
  AssertEquals('#00FF00', GumpHtmlRGB($03E0));
  AssertEquals('#0000FF', GumpHtmlRGB($001F));
  AssertEquals('#000008', GumpHtmlRGB(1));
  AssertEquals('#FFFFFF', GumpHtmlRGB($7FFF));
  AssertEquals('#7BDE is grey', '#F7F7F7', GumpHtmlRGB($7BDE));
  AssertEquals(HTML_DEFAULT_SB, GumpHtmlDefault(False, True));
  AssertEquals(HTML_DEFAULT, GumpHtmlDefault(True, True));
  AssertEquals(HTML_DEFAULT, GumpHtmlDefault(False, False));
end;

initialization
  RegisterTest(TUoGumpElemsTests);
end.
