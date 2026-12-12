unit uogumpelems;

{
  Port addition (gump generic read, docs\gump-content-analysis.md sections 4, 5, 5.1, 5.2 and 7): the elements
  of a server gump, read from the client's generic gump object, and the text the #GenericGumpElem... variables
  and uo.dll's GetGenericGumpElem show for them. No process access: ReadGumpElems reads through a callback, so
  the test suite feeds it fake gumps of both layouts; TUOCmd.GumpRead (uocommands.pas) passes its
  ReadProcessMemory reader and checks that the gump is still the one ScanGumps saw, before and after.
  TGumpData is the buffer the later `gump new` / `gump add` will fill too.

  Where things are (uoclidata.pas B_GUMPITEMS ... B_GUMPHTMLTEXT for the gump and its HTML control; the
  element record is the same on every build that has those rows, $98 bytes on the beta, $94 on client.exe):
    +$08 page, +$10 group, +$14 / +$18 / +$1C / +$20 x, y, w, h (text, croppedtext and textentry store
    w + 2, h + 2; a text's size is the client's measure of it), +$24 art (the hue for the text kinds),
    +$28 second art, +$2C first child (a group's elements), +$30 next, +$3C kind, +$40 text (UTF-16),
    +$44 button flags (bit 0: it answers), +$48 the ID a click sends, +$4C a button's page, the shard's
    state of a checkbox or radio, a text entry's length limit (1024: a plain textentry) or picinpic's sx,
    +$50 picinpic's sy or buttontileart's art, +$54 / +$58 / +$5C buttontileart's hue, x, y, +$60 the live
    state of a checkbox or radio, +$64 the hue of gumppic, tilepic and picinpic, +$78 the tooltip cliloc
    (-123: none). An HTML element's control holds its flags ($80 no background, $04 no scrollbar) and its
    text object, which keeps the colour at +$10 (15-bit RGB; 1, or $7BDE with a scrollbar and no
    background, when the shard sent none).

  The walk follows +$30 and, for an element with children, reads them right after it (a group's children
  in their order). It stops at GUMP_ELEM_MAX elements, so a broken list cannot loop, and reports
  grsBadLayout when an element's kind is not one the client has: the rows do not fit this build.

  The variables, GumpElemFieldText, decided by the owner (docs\gump-system-prompt.md, phase 1):
  numbers in decimal; a value the element does not have is N/A (False). #GenericGumpElemKind is the layout word
  (textentrylimited when the limit is not 1024, gumppicphued / picinpicphued for kinds 15 / 17).
  #GenericGumpElemArgs is what follows that word in the layout, in the layout's order with the text last instead
  of a line index (the form `gump add` will take): gumppic x y id [hue], tilepic x y id [hue], resizepic
  x y id w h, gumppictiled x y w h id, picinpic x y id sx sy w h [hue], checkertrans x y w h, text x y hue
  text, croppedtext x y w h hue text, textentry x y w h hue id text, textentrylimited x y w h hue id max
  text, button x y up down type page id, buttontileart the same and art hue ax ay, checkbox / radio
  x y off on state id (the shard's state, not the live one), htmlgump x y w h bg scroll text (a colour
  the shard sent goes around the text as <BASEFONT COLOR=#rrggbb>), group n. Line breaks and tabs in a text
  become spaces there, and the end is trimmed. #GenericGumpElemText is the text as the client keeps it, markup
  included; #GenericGumpElemPlain the same with an HTML element's markup removed (ClilocToPlain).
}

{$mode delphi}{$H+}

interface
uses
  SysUtils;

const
  GUMP_ELEM_MAX    = 2048;     // elements read from one gump
  GUMP_TEXT_MAX    = 8192;     // characters read from one text
  GUMP_TEXT_TOTAL  = 65536;    // characters read from one gump's texts together

  // The client's element kinds (docs\gump-content-analysis.md section 5.1).
  GK_GROUP         = 0;
  GK_GUMPPIC       = 1;
  GK_TILEPIC       = 2;
  GK_RESIZEPIC     = 3;
  GK_TEXT          = 4;
  GK_BUTTON        = 5;
  GK_CHECKBOX      = 6;
  GK_RADIO         = 7;
  GK_TEXTENTRY     = 8;
  GK_CROPPEDTEXT   = 9;
  GK_HTML          = 10;
  GK_CHECKERTRANS  = 11;
  GK_GUMPPICTILED  = 12;
  GK_BUTTONTILEART = 13;
  GK_PICINPIC      = 14;
  GK_GUMPPICPHUED  = 15;
  GK_PICINPICPHUED = 17;
  GK_LAST          = 17;       // 16 is not used by the client

  TEXTENTRY_PLAIN  = 1024;     // the length limit of a plain textentry
  TOOLTIP_NONE     = -123;
  HTML_NOBG        = $80;
  HTML_NOSCROLL    = $04;
  HTML_COLOUR      = $10;      // in the HTML text object
  HTML_DEFAULT     = 1;        // the colour the client puts there when the shard sent none ...
  HTML_DEFAULT_SB  = $7BDE;    // ... and with a scrollbar and no background

  // The element record (see above).
  GE_PAGE = $08; GE_GROUP = $10; GE_X = $14; GE_Y = $18; GE_W = $1C; GE_H = $20; GE_ART = $24;
  GE_ART2 = $28; GE_CHILD = $2C; GE_NEXT = $30; GE_KIND = $3C; GE_TEXT = $40; GE_FLAGS = $44;
  GE_ID = $48; GE_PARAM = $4C; GE_PARAM2 = $50; GE_TILEHUE = $54; GE_TILEX = $58; GE_TILEY = $5C;
  GE_STATE = $60; GE_HUE = $64; GE_TOOLTIP = $78;
  GE_READ = $7C;               // the bytes read from each record

type
  // Reads Len bytes at Addr in the client into Buf; False when it could not.
  TGumpMemRead = function(Addr : Cardinal; Buf : Pointer; Len : Cardinal) : Boolean of object;

  // The table rows a read needs (uoclidata.pas); 0 = unknown on this build.
  TGumpLayout = record
    Items       : Cardinal;      // B_GUMPITEMS
    Page        : Cardinal;      // B_GUMPPAGE
    Flags       : Cardinal;      // B_GUMPFLAGS
    Html        : Cardinal;      // B_GUMPHTML
    HtmlFlags   : Cardinal;      // B_GUMPHTMLFLAGS
    HtmlText    : Cardinal;      // B_GUMPHTMLTEXT
  end;

  TGumpElem = record
    Kind        : Integer;       // GK_...
    X, Y        : Integer;
    W, H        : Integer;       // as the layout had them (the client's +2 taken off)
    Page        : Integer;
    Group       : Integer;
    ID          : Integer;       // what a click sends (button, checkbox, radio, text entry)
    Art         : Integer;       // gump or tile art; a button's up art, a checkbox's off art
    Art2        : Integer;       // a button's down art, a checkbox's on art
    Hue         : Integer;       // text hue for the text kinds, else the art's hue
    State       : Boolean;       // checkbox, radio: ticked now
    InitState   : Boolean;       // checkbox, radio: as the shard sent it
    ButtonType  : Integer;       // 1 = it answers, 0 = it only turns the page
    ButtonPage  : Integer;
    MaxLen      : Integer;       // text entry: the length limit (TEXTENTRY_PLAIN = none given)
    SrcX, SrcY  : Integer;       // picinpic: the source offset
    TileArt     : Integer;       // buttontileart: the tile, its hue and offset
    TileHue     : Integer;
    TileX       : Integer;
    TileY       : Integer;
    Text        : String;        // UTF-8, as the client keeps it
    Tooltip     : Integer;       // cliloc, TOOLTIP_NONE = none
    HtmlValid   : Boolean;       // HtmlBg / HtmlScroll / HtmlColour were read
    HtmlBg      : Boolean;
    HtmlScroll  : Boolean;
    HtmlColour  : Cardinal;      // 15-bit RGB, as the text object keeps it
  end;

  TGumpData = record
    Serial      : Cardinal;
    TypeID      : Cardinal;
    X, Y        : Integer;       // where the window is (#GumpPosX / #GumpPosY when it was read)
    Page        : Integer;       // the page it shows
    PageValid   : Boolean;       // B_GUMPPAGE is known on this build
    FlagsValid  : Boolean;
    Movable     : Boolean;
    Disposable  : Boolean;
    Closable    : Boolean;
    Elems       : array of TGumpElem;
    Count       : Integer;
    Truncated   : Boolean;       // the list was cut at GUMP_ELEM_MAX
  end;

  TGumpReadStatus = (grsOk, grsBadLayout, grsUnreadable);

  TGumpElemField = (geKind, gePosX, gePosY, geSizeX, geSizeY, gePage, geGroup, geID, geArt, geArt2,
                    geHue, geState, geText, gePlain, geTooltip, geArgs);

procedure ClearGumpData(out D : TGumpData);
// Reads the elements of the generic gump at Gump into D (Elems, Count, Truncated, Page and the flags;
// the caller fills Serial, TypeID, X and Y).
function ReadGumpElems(Read : TGumpMemRead; Gump : Cardinal; const L : TGumpLayout;
           var D : TGumpData) : TGumpReadStatus;

// The layout word of E ('button', 'textentrylimited', ...).
function GumpElemWord(const E : TGumpElem) : String;
// The text of field F of E (Valid: E is a selected element). False = N/A.
function GumpElemFieldText(const E : TGumpElem; Valid : Boolean; F : TGumpElemField; out Text : String) : Boolean;
// The colour the client shows by default for that background / scrollbar.
function GumpHtmlDefault(Bg, Scroll : Boolean) : Cardinal;
// A 15-bit colour as #rrggbb, each 5-bit value v widened to (v shl 3) or (v shr 2).
function GumpHtmlRGB(Colour : Cardinal) : String;

implementation
uses
  uocommands;

////////////////////////////////////////////////////////////////////////////////
procedure ClearGumpData(out D : TGumpData);
begin
  D.Serial:=0;
  D.TypeID:=0;
  D.X:=0;
  D.Y:=0;
  D.Page:=0;
  D.PageValid:=False;
  D.FlagsValid:=False;
  D.Movable:=False;
  D.Disposable:=False;
  D.Closable:=False;
  SetLength(D.Elems,0);
  D.Count:=0;
  D.Truncated:=False;
end;

////////////////////////////////////////////////////////////////////////////////
type
  TElemRec = array[0..GE_READ-1] of Byte;

  TElemReader = class
    Read      : TGumpMemRead;
    TextLeft  : Integer;
    function  U32(Addr : Cardinal) : Cardinal;
    function  Wide(Addr : Cardinal) : String;
  end;

function TElemReader.U32(Addr : Cardinal) : Cardinal;
begin
  Result:=0;
  if (Addr=0) or not Read(Addr,@Result,4) then Result:=0;
end;

// NUL-terminated UTF-16 at Addr as UTF-8, read in pieces that never cross a page end.
function TElemReader.Wide(Addr : Cardinal) : String;
var
  Buf   : array[0..127] of WideChar;
  W     : UnicodeString;
  Chunk : Integer;
  I,L   : Integer;
  Limit : Integer;
begin
  Result:='';
  W:='';
  if Addr=0 then Exit;
  Limit:=GUMP_TEXT_MAX;
  if Limit>TextLeft then Limit:=TextLeft;
  while Length(W)<Limit do
  begin
    Chunk:=Integer(($1000-(Addr and $FFF)) div 2);
    if Chunk>Length(Buf) then Chunk:=Length(Buf);
    if Chunk<1 then Chunk:=1;
    if not Read(Addr,@Buf[0],Chunk*2) then Break;
    I:=0;
    while (I<Chunk) and (Buf[I]<>#0) do Inc(I);
    if I>0 then
    begin
      L:=Length(W);
      SetLength(W,L+I);
      System.Move(Buf[0],W[L+1],I*2);
    end;
    if I<Chunk then Break;
    Inc(Addr,Chunk*2);
  end;
  if Length(W)>Limit then SetLength(W,Limit);
  Dec(TextLeft,Length(W));
  Result:=UTF8Encode(W);
end;

////////////////////////////////////////////////////////////////////////////////
function ReadGumpElems(Read : TGumpMemRead; Gump : Cardinal; const L : TGumpLayout;
  var D : TGumpData) : TGumpReadStatus;
var
  R      : TElemReader;
  Rec    : TElemRec;
  Stack  : array of Cardinal;
  SP     : Integer;
  E,Ctl  : Cardinal;
  Child  : Cardinal;
  Next   : Cardinal;
  Fl     : Cardinal;
  TObj   : Cardinal;
  G      : TGumpElem;

  function I32(Off : Integer) : Integer;
  begin
    Result:=PInteger(@Rec[Off])^;
  end;

begin
  Result:=grsOk;
  SetLength(D.Elems,0);
  D.Count:=0;
  D.Truncated:=False;
  D.Page:=0;
  D.PageValid:=False;
  D.FlagsValid:=False;
  if (Gump=0) or (L.Items=0) then
  begin
    Result:=grsBadLayout;
    Exit;
  end;
  R:=TElemReader.Create;
  try
    R.Read:=Read;
    R.TextLeft:=GUMP_TEXT_TOTAL;
    if L.Page<>0 then
    begin
      D.PageValid:=True;
      D.Page:=Integer(R.U32(Gump+L.Page));
    end;
    if L.Flags<>0 then
    begin
      D.FlagsValid:=True;
      D.Movable:=R.U32(Gump+L.Flags)<>0;
      D.Disposable:=R.U32(Gump+L.Flags+4)<>0;
      D.Closable:=R.U32(Gump+L.Flags+8)<>0;
    end;
    Stack:=nil;
    SP:=0;
    E:=R.U32(Gump+L.Items);
    while (E<>0) or (SP>0) do
    begin
      if E=0 then
      begin
        Dec(SP);
        E:=Stack[SP];
        Continue;
      end;
      if D.Count>=GUMP_ELEM_MAX then
      begin
        D.Truncated:=True;
        Break;
      end;
      Rec:=Default(TElemRec);
      // Every element starts with its vtable: a record of zeros was not read (TUOCmd's reader leaves
      // zeros where ReadProcessMemory fails).
      if not Read(E,@Rec[0],SizeOf(Rec)) or (PCardinal(@Rec[0])^=0) then
      begin
        Result:=grsUnreadable;
        Break;
      end;
      G:=Default(TGumpElem);
      G.Kind:=I32(GE_KIND);
      if (G.Kind<0) or (G.Kind>GK_LAST) then
      begin
        Result:=grsBadLayout;
        Break;
      end;
      G.X:=I32(GE_X);
      G.Y:=I32(GE_Y);
      G.W:=I32(GE_W);
      G.H:=I32(GE_H);
      if G.Kind in [GK_TEXT,GK_TEXTENTRY,GK_CROPPEDTEXT] then
      begin
        Dec(G.W,2);
        Dec(G.H,2);
      end;
      G.Page:=I32(GE_PAGE);
      G.Group:=I32(GE_GROUP);
      G.ID:=I32(GE_ID);
      G.Art:=I32(GE_ART);
      G.Art2:=I32(GE_ART2);
      G.Tooltip:=I32(GE_TOOLTIP);
      G.Text:='';
      case G.Kind of
        GK_TEXT, GK_CROPPEDTEXT:
          G.Hue:=I32(GE_ART);
        GK_TEXTENTRY:
          begin
            G.Hue:=I32(GE_ART);
            G.MaxLen:=I32(GE_PARAM);
          end;
        GK_GUMPPIC, GK_TILEPIC, GK_GUMPPICPHUED:
          G.Hue:=I32(GE_HUE);
        GK_PICINPIC, GK_PICINPICPHUED:
          begin
            G.Hue:=I32(GE_HUE);
            G.SrcX:=I32(GE_PARAM);
            G.SrcY:=I32(GE_PARAM2);
          end;
        GK_BUTTON, GK_BUTTONTILEART:
          begin
            G.ButtonType:=I32(GE_FLAGS) and 1;
            G.ButtonPage:=I32(GE_PARAM);
            if G.Kind=GK_BUTTONTILEART then
            begin
              G.TileArt:=I32(GE_PARAM2);
              G.TileHue:=I32(GE_TILEHUE);
              G.TileX:=I32(GE_TILEX);
              G.TileY:=I32(GE_TILEY);
              G.Hue:=G.TileHue;
            end;
          end;
        GK_CHECKBOX, GK_RADIO:
          begin
            G.InitState:=I32(GE_PARAM)<>0;
            G.State:=I32(GE_STATE)<>0;
          end;
      end;
      if G.Kind in [GK_TEXT,GK_TEXTENTRY,GK_CROPPEDTEXT,GK_HTML] then
        G.Text:=R.Wide(Cardinal(I32(GE_TEXT)));
      if (G.Kind=GK_HTML) and (L.Html<>0) and (L.HtmlFlags<>0) and (L.HtmlText<>0) then
      begin
        Ctl:=R.U32(E+L.Html);
        if Ctl<>0 then
        begin
          Fl:=R.U32(Ctl+L.HtmlFlags);
          G.HtmlValid:=True;
          G.HtmlBg:=Fl and HTML_NOBG=0;
          G.HtmlScroll:=Fl and HTML_NOSCROLL=0;
          TObj:=R.U32(Ctl+L.HtmlText);
          if TObj<>0 then G.HtmlColour:=R.U32(TObj+HTML_COLOUR)
          else G.HtmlColour:=GumpHtmlDefault(G.HtmlBg,G.HtmlScroll);
        end;
      end;
      if D.Count>=Length(D.Elems) then SetLength(D.Elems,D.Count*2+16);
      D.Elems[D.Count]:=G;
      Inc(D.Count);
      Child:=Cardinal(I32(GE_CHILD));
      Next:=Cardinal(I32(GE_NEXT));
      if Child<>0 then
      begin
        if SP>=Length(Stack) then SetLength(Stack,SP*2+16);
        Stack[SP]:=Next;
        Inc(SP);
        E:=Child;
      end
      else E:=Next;
    end;
    SetLength(D.Elems,D.Count);
  finally
    R.Free;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
function GumpElemWord(const E : TGumpElem) : String;
begin
  case E.Kind of
    GK_GROUP         : Result:='group';
    GK_GUMPPIC       : Result:='gumppic';
    GK_TILEPIC       : Result:='tilepic';
    GK_RESIZEPIC     : Result:='resizepic';
    GK_TEXT          : Result:='text';
    GK_BUTTON        : Result:='button';
    GK_CHECKBOX      : Result:='checkbox';
    GK_RADIO         : Result:='radio';
    GK_TEXTENTRY     : if E.MaxLen=TEXTENTRY_PLAIN then Result:='textentry'
                       else Result:='textentrylimited';
    GK_CROPPEDTEXT   : Result:='croppedtext';
    GK_HTML          : Result:='htmlgump';
    GK_CHECKERTRANS  : Result:='checkertrans';
    GK_GUMPPICTILED  : Result:='gumppictiled';
    GK_BUTTONTILEART : Result:='buttontileart';
    GK_PICINPIC      : Result:='picinpic';
    GK_GUMPPICPHUED  : Result:='gumppicphued';
    GK_PICINPICPHUED : Result:='picinpicphued';
  else
    Result:='kind'+IntToStr(E.Kind);
  end;
end;

////////////////////////////////////////////////////////////////////////////////
function GumpHtmlDefault(Bg, Scroll : Boolean) : Cardinal;
begin
  if Scroll and not Bg then Result:=HTML_DEFAULT_SB
  else Result:=HTML_DEFAULT;
end;

function GumpHtmlRGB(Colour : Cardinal) : String;

  function Wide5(V : Cardinal) : Cardinal;
  begin
    V:=V and 31;
    Result:=(V shl 3) or (V shr 2);
  end;

begin
  Result:=Format('#%.2X%.2X%.2X',[Wide5(Colour shr 10),Wide5(Colour shr 5),Wide5(Colour)]);
end;

////////////////////////////////////////////////////////////////////////////////
// The colour the shard sent an HTML element, 0 when it is the default (or none was sent).
function HtmlSent(const E : TGumpElem) : Cardinal;
begin
  if E.HtmlColour=GumpHtmlDefault(E.HtmlBg,E.HtmlScroll) then Result:=0
  else Result:=E.HtmlColour;
end;

// A text as the last word of the arguments: on one line, the end trimmed.
function ArgText(const S : String) : String;
var
  I : Integer;
begin
  Result:=S;
  for I:=1 to Length(Result) do
    if Result[I] in [#9,#10,#13] then Result[I]:=' ';
  Result:=TrimRight(Result);
end;

function ElemArgs(const E : TGumpElem; out S : String) : Boolean;

  function N(const V : array of Integer) : String;
  var
    I : Integer;
  begin
    Result:='';
    for I:=0 to High(V) do
    begin
      if I>0 then Result:=Result+' ';
      Result:=Result+IntToStr(V[I]);
    end;
  end;

  function OptHue : String;
  begin
    if E.Hue<>0 then Result:=' '+IntToStr(E.Hue) else Result:='';
  end;

var
  T : String;
begin
  Result:=True;
  case E.Kind of
    GK_GROUP         : S:=IntToStr(E.Group);
    GK_GUMPPIC,
    GK_TILEPIC       : S:=N([E.X,E.Y,E.Art])+OptHue;
    GK_GUMPPICPHUED  : S:=N([E.X,E.Y,E.Art,E.Hue]);
    GK_RESIZEPIC     : S:=N([E.X,E.Y,E.Art,E.W,E.H]);
    GK_GUMPPICTILED  : S:=N([E.X,E.Y,E.W,E.H,E.Art]);
    GK_PICINPIC      : S:=N([E.X,E.Y,E.Art,E.SrcX,E.SrcY,E.W,E.H])+OptHue;
    GK_PICINPICPHUED : S:=N([E.X,E.Y,E.Art,E.SrcX,E.SrcY,E.W,E.H,E.Hue]);
    GK_CHECKERTRANS  : S:=N([E.X,E.Y,E.W,E.H]);
    GK_TEXT          : S:=N([E.X,E.Y,E.Hue])+' '+ArgText(E.Text);
    GK_CROPPEDTEXT   : S:=N([E.X,E.Y,E.W,E.H,E.Hue])+' '+ArgText(E.Text);
    GK_TEXTENTRY     : if E.MaxLen=TEXTENTRY_PLAIN then
                         S:=N([E.X,E.Y,E.W,E.H,E.Hue,E.ID])+' '+ArgText(E.Text)
                       else
                         S:=N([E.X,E.Y,E.W,E.H,E.Hue,E.ID,E.MaxLen])+' '+ArgText(E.Text);
    GK_BUTTON        : S:=N([E.X,E.Y,E.Art,E.Art2,E.ButtonType,E.ButtonPage,E.ID]);
    GK_BUTTONTILEART : S:=N([E.X,E.Y,E.Art,E.Art2,E.ButtonType,E.ButtonPage,E.ID,E.TileArt,E.TileHue,
                         E.TileX,E.TileY]);
    GK_CHECKBOX,
    GK_RADIO         : S:=N([E.X,E.Y,E.Art,E.Art2,Ord(E.InitState),E.ID]);
    GK_HTML          : begin
                         Result:=E.HtmlValid;
                         if not Result then Exit;
                         T:=ArgText(E.Text);
                         if HtmlSent(E)<>0 then
                           T:='<BASEFONT COLOR='+GumpHtmlRGB(HtmlSent(E))+'>'+T+'</BASEFONT>';
                         S:=N([E.X,E.Y,E.W,E.H,Ord(E.HtmlBg),Ord(E.HtmlScroll)])+' '+T;
                       end;
  else
    Result:=False;
  end;
  if Result then S:=TrimRight(S) else S:='';
end;

////////////////////////////////////////////////////////////////////////////////
function GumpElemFieldText(const E : TGumpElem; Valid : Boolean; F : TGumpElemField; out Text : String) : Boolean;
begin
  Text:='';
  Result:=Valid;
  if not Valid then Exit;
  case F of
    geKind    : Text:=GumpElemWord(E);
    gePosX    : begin Result:=E.Kind<>GK_GROUP; Text:=IntToStr(E.X); end;
    gePosY    : begin Result:=E.Kind<>GK_GROUP; Text:=IntToStr(E.Y); end;
    geSizeX   : begin Result:=E.Kind<>GK_GROUP; Text:=IntToStr(E.W); end;
    geSizeY   : begin Result:=E.Kind<>GK_GROUP; Text:=IntToStr(E.H); end;
    gePage    : Text:=IntToStr(E.Page);
    geGroup   : Text:=IntToStr(E.Group);
    geID      : begin
                  Result:=E.Kind in [GK_BUTTON,GK_BUTTONTILEART,GK_CHECKBOX,GK_RADIO,GK_TEXTENTRY];
                  Text:=IntToStr(E.ID);
                end;
    geArt     : begin
                  Result:=E.Kind in [GK_GUMPPIC,GK_TILEPIC,GK_RESIZEPIC,GK_BUTTON,GK_CHECKBOX,GK_RADIO,
                    GK_GUMPPICTILED,GK_BUTTONTILEART,GK_PICINPIC,GK_GUMPPICPHUED,GK_PICINPICPHUED];
                  Text:=IntToStr(E.Art);
                end;
    geArt2    : begin
                  Result:=E.Kind in [GK_BUTTON,GK_CHECKBOX,GK_RADIO,GK_BUTTONTILEART];
                  Text:=IntToStr(E.Art2);
                end;
    geHue     : if E.Kind=GK_HTML then
                begin
                  Result:=E.HtmlValid;
                  Text:=IntToStr(HtmlSent(E));
                end
                else
                begin
                  Result:=E.Kind in [GK_TEXT,GK_TEXTENTRY,GK_CROPPEDTEXT,GK_GUMPPIC,GK_TILEPIC,
                    GK_PICINPIC,GK_GUMPPICPHUED,GK_PICINPICPHUED,GK_BUTTONTILEART];
                  Text:=IntToStr(E.Hue);
                end;
    geState   : begin
                  Result:=E.Kind in [GK_CHECKBOX,GK_RADIO];
                  if E.State then Text:='-1' else Text:='0';
                end;
    geText    : begin
                  Result:=E.Kind in [GK_TEXT,GK_TEXTENTRY,GK_CROPPEDTEXT,GK_HTML];
                  Text:=E.Text;
                end;
    gePlain   : begin
                  Result:=E.Kind in [GK_TEXT,GK_TEXTENTRY,GK_CROPPEDTEXT,GK_HTML];
                  if E.Kind=GK_HTML then Text:=ClilocToPlain(E.Text) else Text:=E.Text;
                end;
    geTooltip : begin
                  Result:=E.Tooltip<>TOOLTIP_NONE;
                  Text:=IntToStr(E.Tooltip);
                end;
    geArgs    : Result:=ElemArgs(E,Text);
  end;
  if not Result then Text:='';
end;

end.
