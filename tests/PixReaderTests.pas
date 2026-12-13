unit PixReaderTests;

{ The pixel reader behind SAVEPIX, CMPPIX and uo.dll's GetPix (port change, uo\uopixels.pas;
  docs\pixel-capture-analysis.md). With a fake TPixSource: a window whose process doesn't draw with
  OpenGL is never captured (asked again later), GetPixel stays where it reads the window,
  a stale GDI surface switches the window to captures, a flat or mostly undrawn capture is not trusted
  (a flat one keeps GetPixel where GDI shows a picture, as on client.exe; an undrawn one in capture mode
  goes back to GetPixel), a capture is reused
  for MaxAge only, a new window or size is checked again, and every case where the caller must read
  GetPixel as before (no window, unusable, outside the client area, a failed capture). With real windows
  of our own: a capture gives exactly the COLORREF GetPixel gives, also where another window covers it,
  and the reader keeps GetPixel for such a window; the OpenGL question answers yes only once our own
  process has loaded opengl32.dll. }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Windows, Forms, Controls, Graphics, fpcunit, testregistry, uopixels;

type
  // What a client window shows (Win) and what its GDI surface holds (Gdi), on a clock of our own.
  TFakePixSource = class(TPixSource)
  public
    W, H      : Integer;
    Gdi, Win  : array of Cardinal;
    Clock     : QWord;
    UsableOK  : Boolean;
    GdiOK     : Boolean;
    CaptureOK : Boolean;
    UnpaintedCol : Cardinal;
    GL        : Boolean;   // the window's process draws with OpenGL
    GLAsks    : Integer;
    constructor Create(AW, AH : Integer);
    procedure Resize(AW, AH : Integer);
    function  ClientSize(Wnd : HWND; out AW, AH : Integer) : Boolean; override;
    function  Usable(Wnd : HWND) : Boolean; override;
    function  ReadGdi(Wnd : HWND; AW, AH : Integer; Px : PCardinal) : Boolean; override;
    function  Capture(Wnd : HWND; AW, AH : Integer; Px : PCardinal) : Boolean; override;
    function  Unpainted(Wnd : HWND) : Cardinal; override;
    function  DrawsWithOpenGL(Wnd : HWND) : Boolean; override;
    function  Now : QWord; override;
  end;

  TPixReaderTests = class(TTestCase)
  private
    S : TFakePixSource;
    R : TPixReader;
    Shown : array of TForm;
    procedure Game(var A : array of Cardinal; Seed : Cardinal);
    procedure Flat(var A : array of Cardinal; C : Cardinal);
    function  ReadAt(X, Y : Cardinal; out Col : Cardinal) : Boolean;
    procedure PaintPattern(Sender : TObject);
    function  NewForm(X, Y, AW, AH : Integer; C : TColor; OnTop : Boolean) : TForm;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestNoWindowReadsGetPixel;
    procedure TestNonOpenGLWindowIsNeverCaptured;
    procedure TestNonOpenGLWindowIsAskedAgainLater;
    procedure TestOpenGLAnswerIsKept;
    procedure TestGdiAgreesKeepsGetPixel;
    procedure TestGetPixelModeIsCheckedAgainLater;
    procedure TestStaleGdiReadsCapture;
    procedure TestColourIsColorRef;
    procedure TestFlatCaptureKeepsGetPixel;
    procedure TestFlatCaptureAndFlatGdiIsCheckedAgainSoon;
    procedure TestHalfDrawnCaptureIsNotTrusted;
    procedure TestUndrawnCaptureInCaptureModeReadsGetPixel;
    procedure TestUndecidedIsCheckedAgainSoon;
    procedure TestCaptureReusedForMaxAgeOnly;
    procedure TestSizeChangeChecksAgain;
    procedure TestOtherWindowChecksAgain;
    procedure TestUnusableWindowReadsGetPixel;
    procedure TestOutsideClientAreaReadsGetPixel;
    procedure TestFailedCaptureReadsGetPixelUntilNextCheck;
    procedure TestFailedGdiReadIsCheckedAgainSoon;
    procedure TestRealWindowCaptureEqualsGetPixel;
    procedure TestRealOpenGLQuestion;
  end;

implementation

const
  WND = HWND($1234);

////////////////////////////////////////////////////////////////////////////////
constructor TFakePixSource.Create(AW, AH : Integer);
begin
  inherited Create;
  UsableOK:=True;
  GdiOK:=True;
  CaptureOK:=True;
  UnpaintedCol:=$ABABAB;   // COLOR_APPWORKSPACE
  GL:=True;                // the beta; the tests of the check need it
  Clock:=1000;
  Resize(AW,AH);
end;

procedure TFakePixSource.Resize(AW, AH : Integer);
begin
  W:=AW;
  H:=AH;
  SetLength(Gdi,W*H);
  SetLength(Win,W*H);
end;

function TFakePixSource.ClientSize(Wnd : HWND; out AW, AH : Integer) : Boolean;
begin
  AW:=W;
  AH:=H;
  Result:=(W>0) and (H>0);
end;

function TFakePixSource.Usable(Wnd : HWND) : Boolean;
begin
  Result:=UsableOK;
end;

function TFakePixSource.ReadGdi(Wnd : HWND; AW, AH : Integer; Px : PCardinal) : Boolean;
begin
  Result:=GdiOK and (AW=W) and (AH=H);
  if Result then Move(Gdi[0],Px^,W*H*SizeOf(Cardinal));
end;

function TFakePixSource.Capture(Wnd : HWND; AW, AH : Integer; Px : PCardinal) : Boolean;
begin
  Result:=CaptureOK and (AW=W) and (AH=H);
  if Result then Move(Win[0],Px^,W*H*SizeOf(Cardinal));
end;

function TFakePixSource.Unpainted(Wnd : HWND) : Cardinal;
begin
  Result:=UnpaintedCol;
end;

function TFakePixSource.DrawsWithOpenGL(Wnd : HWND) : Boolean;
begin
  Inc(GLAsks);
  Result:=GL;
end;

function TFakePixSource.Now : QWord;
begin
  Result:=Clock;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TPixReaderTests.SetUp;
begin
  S:=TFakePixSource.Create(200,120);
  R:=TPixReader.Create(S);   // R frees S
  Game(S.Win,1);
  S.Gdi:=Copy(S.Win);
  Shown:=nil;
end;

procedure TPixReaderTests.TearDown;
var
  i : Integer;
begin
  R.Free;
  for i:=0 to High(Shown) do Shown[i].Free;
  Shown:=nil;
end;

// Many colours, as a game picture has.
procedure TPixReaderTests.Game(var A : array of Cardinal; Seed : Cardinal);
var
  i : Integer;
begin
  for i:=0 to High(A) do A[i]:=(Cardinal(i)*2654435761+Seed*40503) and $FFFFFF;
end;

procedure TPixReaderTests.Flat(var A : array of Cardinal; C : Cardinal);
var
  i : Integer;
begin
  for i:=0 to High(A) do A[i]:=C;
end;

function TPixReaderTests.ReadAt(X, Y : Cardinal; out Col : Cardinal) : Boolean;
begin
  Result:=R.Read(WND,X,Y,Col);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TPixReaderTests.TestNoWindowReadsGetPixel;
var
  C : Cardinal;
begin
  AssertFalse('no client: GetPixel (of the screen, as before)',R.Read(0,5,5,C));
  AssertEquals('nothing checked',0,R.Checks);
  AssertEquals('nothing captured',0,R.Captures);
end;

procedure TPixReaderTests.TestNonOpenGLWindowIsNeverCaptured;
var
  C : Cardinal;
begin
  S.GL:=False;           // client.exe: DirectDraw
  Flat(S.Gdi,$ABABAB);   // even a GDI read that looks stale doesn't make it capture
  AssertFalse('GetPixel',ReadAt(10,10,C));
  AssertTrue('GetPixel mode',R.Mode=pmGetPixel);
  AssertFalse(R.OpenGL);
  AssertEquals('asked once',1,S.GLAsks);
  AssertEquals('no check',0,R.Checks);
  AssertEquals('never captured',0,R.Captures);
  S.Clock:=S.Clock+R.MaxAge+1;
  AssertFalse(ReadAt(10,10,C));
  AssertEquals('not asked on every read',1,S.GLAsks);
  AssertEquals(0,R.Captures);
end;

procedure TPixReaderTests.TestNonOpenGLWindowIsAskedAgainLater;
var
  C : Cardinal;
begin
  S.GL:=False;
  Flat(S.Gdi,$ABABAB);
  ReadAt(10,10,C);
  S.Clock:=S.Clock+R.RecheckLater-1;
  ReadAt(10,10,C);
  AssertEquals('not before RecheckLater',1,S.GLAsks);
  S.Clock:=S.Clock+1;
  ReadAt(10,10,C);
  AssertEquals('asked again',2,S.GLAsks);
  AssertEquals('still never captured',0,R.Captures);
  S.GL:=True;            // OpenGL loaded after the window appeared
  S.Clock:=S.Clock+R.RecheckLater;
  AssertTrue('now checked: the stale surface is captured',ReadAt(10,10,C));
  AssertTrue(R.OpenGL);
  AssertEquals(1,R.Checks);
  AssertTrue(R.Mode=pmCapture);
end;

procedure TPixReaderTests.TestOpenGLAnswerIsKept;
var
  C : Cardinal;
begin
  ReadAt(10,10,C);
  AssertEquals(1,S.GLAsks);
  S.Clock:=S.Clock+R.RecheckLater;
  ReadAt(10,10,C);
  AssertEquals('checked again',2,R.Checks);
  AssertEquals('the yes is kept: not asked again',1,S.GLAsks);
  S.Resize(160,90);
  Game(S.Win,3);
  S.Gdi:=Copy(S.Win);
  ReadAt(5,5,C);
  AssertEquals('asked again after a size change',2,S.GLAsks);
end;

procedure TPixReaderTests.TestGdiAgreesKeepsGetPixel;
var
  C : Cardinal;
begin
  AssertFalse('GetPixel reads the window: the caller reads it',ReadAt(10,10,C));
  AssertTrue('GetPixel mode',R.Mode=pmGetPixel);
  AssertEquals('one check',1,R.Checks);
  AssertEquals('all equal',100,R.LastSame);
  AssertFalse(ReadAt(11,10,C));
  AssertEquals('no second check right away',1,R.Checks);
end;

procedure TPixReaderTests.TestGetPixelModeIsCheckedAgainLater;
var
  C : Cardinal;
begin
  ReadAt(10,10,C);
  S.Clock:=S.Clock+R.RecheckLater-1;
  ReadAt(10,10,C);
  AssertEquals('not before RecheckLater',1,R.Checks);
  S.Clock:=S.Clock+1;
  Flat(S.Gdi,$ABABAB);   // the GDI surface went stale meanwhile
  AssertTrue('checked again, now captures',ReadAt(10,10,C));
  AssertEquals(2,R.Checks);
  AssertTrue(R.Mode=pmCapture);
end;

procedure TPixReaderTests.TestStaleGdiReadsCapture;
var
  C : Cardinal;
begin
  Flat(S.Gdi,$ABABAB);   // COLOR_APPWORKSPACE, as on the NVIDIA-rendered beta
  AssertTrue('the reader answers',ReadAt(37,21,C));
  AssertTrue('capture mode',R.Mode=pmCapture);
  AssertEquals('the window''s colour',PixToColorRef(S.Win[21*200+37]),C);
  AssertEquals('the check''s capture is used, not a second one',1,R.Captures);
end;

procedure TPixReaderTests.TestColourIsColorRef;
var
  C : Cardinal;
begin
  Flat(S.Gdi,$ABABAB);
  S.Win[3*200+4]:=$00112233;   // in a DIB: blue $33, green $22, red $11
  AssertTrue(ReadAt(4,3,C));
  AssertEquals('$00BBGGRR, as GetPixel',Cardinal($00332211),C);
  AssertEquals(Cardinal($00332211),PixToColorRef($FF112233));
end;

procedure TPixReaderTests.TestFlatCaptureKeepsGetPixel;
var
  C : Cardinal;
begin
  Flat(S.Win,$ABABAB);   // client.exe (DirectDraw): PrintWindow gives plain grey, GDI the game
  AssertFalse('GetPixel',ReadAt(10,10,C));
  AssertTrue('GetPixel mode',R.Mode=pmGetPixel);
  AssertTrue('a flat capture',R.LastColours<PIX_MIN_COLOURS);
  AssertTrue('a picture in GDI',R.LastGdiColours>=PIX_MIN_COLOURS);
  S.Clock:=S.Clock+R.RecheckLater-1;
  ReadAt(10,10,C);
  AssertEquals('not checked again before RecheckLater',1,R.Checks);
  S.Clock:=S.Clock+1;
  ReadAt(10,10,C);
  AssertEquals('checked again after RecheckLater',2,R.Checks);
end;

procedure TPixReaderTests.TestFlatCaptureAndFlatGdiIsCheckedAgainSoon;
var
  C : Cardinal;
begin
  Flat(S.Win,0);         // a capture that came back black
  Flat(S.Gdi,$ABABAB);   // and a stale GDI surface: neither can be trusted
  AssertFalse('GetPixel',ReadAt(10,10,C));
  AssertTrue('undecided',R.Mode=pmUnknown);
  S.Clock:=S.Clock+R.RecheckSoon;
  ReadAt(10,10,C);
  AssertEquals('checked again soon',2,R.Checks);
end;

procedure TPixReaderTests.TestHalfDrawnCaptureIsNotTrusted;
var
  C : Cardinal;
  i : Integer;
begin
  // client.exe caught half painted: the top bar drawn, the rest the undrawn grey. Many colours, few
  // points equal to GDI, but not the game.
  Flat(S.Win,$ABABAB);
  for i:=0 to 12*200-1 do S.Win[i]:=S.Gdi[i];
  AssertFalse('GetPixel',ReadAt(10,60,C));
  AssertTrue('not capture mode',R.Mode<>pmCapture);
  AssertTrue('enough colours',R.LastColours>=PIX_MIN_COLOURS);
  AssertTrue('mostly undrawn',R.LastUnpainted>=PIX_MAX_UNPAINTED);
  AssertTrue('few points equal',R.LastSame<=PIX_DISAGREE);
  S.Clock:=S.Clock+R.RecheckSoon;
  Flat(S.Win,$ABABAB);   // the next capture is plain grey: GetPixel for 30 s
  ReadAt(10,60,C);
  AssertEquals('checked again soon',2,R.Checks);
  AssertTrue(R.Mode=pmGetPixel);
end;

procedure TPixReaderTests.TestUndrawnCaptureInCaptureModeReadsGetPixel;
var
  C : Cardinal;
begin
  Flat(S.Gdi,$ABABAB);   // the stale beta surface
  AssertTrue('capture mode',ReadAt(5,5,C));
  Flat(S.Win,$ABABAB);   // a later capture shows nothing drawn
  S.Clock:=S.Clock+R.MaxAge+1;
  AssertFalse('the undrawn capture is not used: GetPixel',ReadAt(5,5,C));
  AssertTrue('not capture mode',R.Mode<>pmCapture);
  AssertEquals(2,R.Captures);
  AssertFalse(ReadAt(5,5,C));
  AssertEquals('no capture on every read',2,R.Captures);
  Game(S.Win,3);
  S.Clock:=S.Clock+R.RecheckSoon;
  AssertTrue('checked again: captures',ReadAt(5,5,C));
  AssertEquals(2,R.Checks);
end;

procedure TPixReaderTests.TestUndecidedIsCheckedAgainSoon;
var
  C : Cardinal;
  i : Integer;
begin
  // about 70% equal: animation, not a stale surface
  for i:=0 to High(S.Gdi) do
    if i mod 10<3 then S.Gdi[i]:=S.Win[i] xor $010101;
  AssertFalse(ReadAt(10,10,C));
  AssertTrue('undecided',R.Mode=pmUnknown);
  AssertTrue('between the thresholds',(R.LastSame>PIX_DISAGREE) and (R.LastSame<PIX_AGREE));
  S.Clock:=S.Clock+R.RecheckSoon-1;
  ReadAt(10,10,C);
  AssertEquals(1,R.Checks);
  S.Clock:=S.Clock+1;
  ReadAt(10,10,C);
  AssertEquals('checked again after RecheckSoon',2,R.Checks);
end;

procedure TPixReaderTests.TestCaptureReusedForMaxAgeOnly;
var
  C, Old : Cardinal;
begin
  Flat(S.Gdi,$ABABAB);
  AssertTrue(ReadAt(50,50,C));
  Old:=C;
  Game(S.Win,2);   // the client draws a new frame
  S.Clock:=S.Clock+R.MaxAge;
  AssertTrue(ReadAt(50,50,C));
  AssertEquals('still the same capture',Old,C);
  AssertEquals(1,R.Captures);
  S.Clock:=S.Clock+1;
  AssertTrue(ReadAt(50,50,C));
  AssertEquals('a new capture after MaxAge',PixToColorRef(S.Win[50*200+50]),C);
  AssertEquals(2,R.Captures);
  AssertEquals('captures don''t check again',1,R.Checks);
end;

procedure TPixReaderTests.TestSizeChangeChecksAgain;
var
  C : Cardinal;
begin
  Flat(S.Gdi,$ABABAB);
  AssertTrue(ReadAt(5,5,C));
  S.Resize(160,90);
  Game(S.Win,3);
  S.Gdi:=Copy(S.Win);   // after the resize GDI reads the window
  AssertFalse('checked again: GetPixel',ReadAt(5,5,C));
  AssertEquals(2,R.Checks);
  AssertTrue(R.Mode=pmGetPixel);
end;

procedure TPixReaderTests.TestOtherWindowChecksAgain;
var
  C : Cardinal;
begin
  AssertFalse(ReadAt(5,5,C));
  AssertFalse(R.Read(WND+1,5,5,C));
  AssertEquals('a new window is checked',2,R.Checks);
end;

procedure TPixReaderTests.TestUnusableWindowReadsGetPixel;
var
  C : Cardinal;
begin
  Flat(S.Gdi,$ABABAB);
  S.UsableOK:=False;   // minimized, hung or gone
  AssertFalse(ReadAt(5,5,C));
  AssertEquals('not touched',0,R.Checks+R.Captures);
  S.UsableOK:=True;
  AssertTrue(ReadAt(5,5,C));
  S.UsableOK:=False;
  S.Clock:=S.Clock+R.MaxAge+1;
  AssertFalse('not captured while unusable',ReadAt(5,5,C));
  AssertEquals(1,R.Captures);
end;

procedure TPixReaderTests.TestOutsideClientAreaReadsGetPixel;
var
  C : Cardinal;
begin
  Flat(S.Gdi,$ABABAB);
  AssertFalse('x past the edge',ReadAt(200,5,C));
  AssertFalse('y past the edge',ReadAt(5,120,C));
  AssertFalse('a negative number as a Cardinal',ReadAt(Cardinal(-1),5,C));
  AssertEquals(0,R.Checks);
  AssertTrue('the last pixel',ReadAt(199,119,C));
  AssertEquals(PixToColorRef(S.Win[119*200+199]),C);
end;

procedure TPixReaderTests.TestFailedCaptureReadsGetPixelUntilNextCheck;
var
  C : Cardinal;
begin
  Flat(S.Gdi,$ABABAB);
  AssertTrue(ReadAt(5,5,C));
  S.CaptureOK:=False;
  S.Clock:=S.Clock+R.MaxAge+1;
  AssertFalse('the capture failed: GetPixel',ReadAt(5,5,C));
  AssertEquals(2,R.Captures);
  AssertFalse(ReadAt(5,5,C));
  AssertEquals('no capture on every read',2,R.Captures);
  S.CaptureOK:=True;
  S.Clock:=S.Clock+R.RecheckSoon;
  AssertTrue('checked again: captures',ReadAt(5,5,C));
  AssertEquals(2,R.Checks);
end;

procedure TPixReaderTests.TestFailedGdiReadIsCheckedAgainSoon;
var
  C : Cardinal;
begin
  S.GdiOK:=False;
  AssertFalse(ReadAt(5,5,C));
  AssertTrue(R.Mode=pmUnknown);
  ReadAt(5,5,C);
  AssertEquals(1,R.Checks);
  S.GdiOK:=True;
  S.Clock:=S.Clock+R.RecheckSoon;
  ReadAt(5,5,C);
  AssertEquals(2,R.Checks);
  AssertTrue(R.Mode=pmGetPixel);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TPixReaderTests.PaintPattern(Sender : TObject);
const
  Cols : array[0..7] of TColor = ($0000FF,$00FF00,$FF0000,$00FFFF,$FF00FF,$FFFF00,$203040,$C0C0C0);
var
  F : TForm;
  i : Integer;
begin
  F:=TForm(Sender);
  for i:=0 to 7 do
  begin
    F.Canvas.Brush.Color:=Cols[i];
    F.Canvas.FillRect(Types.Rect((i mod 4)*F.ClientWidth div 4,(i div 4)*F.ClientHeight div 2,
      (i mod 4+1)*F.ClientWidth div 4,(i div 4+1)*F.ClientHeight div 2));
  end;
end;

function TPixReaderTests.NewForm(X, Y, AW, AH : Integer; C : TColor; OnTop : Boolean) : TForm;
begin
  Result:=TForm.CreateNew(nil);
  Result.BorderStyle:=bsNone;
  Result.ShowInTaskBar:=stNever;
  Result.SetBounds(X,Y,AW,AH);
  Result.Color:=C;
  if OnTop then Result.FormStyle:=fsStayOnTop;
  SetLength(Shown,Length(Shown)+1);
  Shown[High(Shown)]:=Result;
end;

procedure TPixReaderTests.TestRealWindowCaptureEqualsGetPixel;
var
  F, Cover : TForm;
  Src      : TPixSource;
  W, H     : Integer;
  Px       : array of Cardinal;
  i, j, x, y, Tries, Bad : Integer;
  DC       : HDC;
  G, C     : Cardinal;
  Reader   : TPixReader;
begin
  Application.Initialize;   // console runner never does; registers the window classes
  F:=NewForm(120,120,240,160,clWhite,False);
  F.OnPaint:=@PaintPattern;
  F.Show;
  Cover:=NewForm(220,150,90,80,clBlack,True);   // covers part of F's right half
  Cover.Show;
  Src:=TPixSource.Create;
  try
    AssertTrue('client size',Src.ClientSize(F.Handle,W,H));
    SetLength(Px,W*H);
    Bad:=-1;
    for Tries:=1 to 20 do   // a window just shown is not composed at once
    begin
      Application.ProcessMessages;
      Sleep(100);
      if not Src.Capture(F.Handle,W,H,@Px[0]) then Continue;
      Bad:=0;
      DC:=GetDC(F.Handle);
      for j:=0 to 7 do
        for i:=0 to 11 do
        begin
          x:=(2*i+1)*W div 24;
          y:=(2*j+1)*H div 16;
          G:=GetPixel(DC,x,y);
          if G<>PixToColorRef(Px[y*W+x]) then Inc(Bad);
        end;
      ReleaseDC(F.Handle,DC);
      if Bad=0 then Break;
    end;
    if Bad<0 then Ignore('PrintWindow can''t capture in this session');
    AssertEquals('capture = GetPixel at every point, covered or not',0,Bad);
  finally
    Src.Free;
  end;
  Reader:=TPixReader.Create;
  try
    AssertFalse('GetPixel reads this window: the caller reads it',Reader.Read(F.Handle,10,10,C));
    AssertTrue('GetPixel mode',Reader.Mode=pmGetPixel);
  finally
    Reader.Free;
  end;
end;

procedure TPixReaderTests.TestRealOpenGLQuestion;
var
  F   : TForm;
  Src : TPixSource;
  Lib : HMODULE;
  Had : Boolean;
begin
  Application.Initialize;
  F:=NewForm(100,100,50,40,clWhite,False);
  Src:=TPixSource.Create;
  Lib:=0;
  try
    Had:=GetModuleHandle('opengl32.dll')<>0;
    AssertEquals('our process: opengl32.dll loaded or not',Had,Src.DrawsWithOpenGL(F.Handle));
    Lib:=LoadLibrary('opengl32.dll');
    AssertTrue('opengl32.dll loads',Lib<>0);
    AssertTrue('now it draws with OpenGL',Src.DrawsWithOpenGL(F.Handle));
    AssertFalse('no window: no',Src.DrawsWithOpenGL(0));
  finally
    if Lib<>0 then FreeLibrary(Lib);
    Src.Free;
  end;
end;

initialization
  RegisterTest(TPixReaderTests);
end.
