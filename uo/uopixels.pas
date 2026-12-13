unit uopixels;

{
  Port addition (savepix / cmppix on client_beta.exe, 2026-12-13; docs\pixel-capture-analysis.md).
  EasyUO 1.5 reads a pixel of the client with GetDC(window) + GetPixel, which reads the window's GDI
  surface. Some PCs never draw the OpenGL beta (client_beta.exe) into that surface: with the beta on an
  NVIDIA GPU (OpenGL present method "Auto") it holds a stale picture, so every read gives the wrong
  colour even though the game is plainly on screen. PrintWindow with PW_RENDERFULLCONTENT asks Windows
  for the window's own content and does show the game there.

  TPixReader decides per client window which of the two to use, so nothing changes where GetPixel
  already works:
  - Only a window whose process has loaded opengl32.dll is ever captured (the owner's choice,
    2026-12-13). PrintWindow blanks client.exe's window (DirectDraw) for a frame: right after the call
    GDI read it all grey in 7 of 16 calls, and the player sees a grey flash; and GetPixel reads it right
    anyway. Any other window gets GetPixel, as in EasyUO 1.5, and its process is asked again after
    RecheckLater ms of pixel reading, in case OpenGL was loaded after the window appeared.
  - The check: a BitBlt of the window DC (the same surface GetPixel reads) and, right after it, a
    capture, compared on a grid. They agree on a PC where GetPixel works (only the game's animation
    differs): GetPixel stays, and the check runs again after RecheckLater ms of pixel reading. The
    same when the capture is flat while GDI shows a picture: client.exe draws with DirectDraw, which
    PrintWindow gives as plain grey (171,171,171) while GetPixel reads it right. They disagree, and the
    capture shows a drawn window: the window is read from captures until its handle or size changes, or a
    capture fails or shows an undrawn window. Anything in between, or a failed read: GetPixel for now,
    checked again after RecheckSoon ms.
    A capture shows a drawn window when it has at least PIX_MIN_COLOURS distinct colours on the grid
    and less than PIX_MAX_UNPAINTED % of the grid in the colour Windows gives a client window nothing
    has drawn (COLOR_APPWORKSPACE, the 171 grey: the stale beta surface on NVIDIA shows it too). Now and
    then PrintWindow caught client.exe half painted (before the OpenGL rule), its top bar drawn and the
    rest grey: enough colours, but not the game (1 check in 4; in the editor it once put client.exe in
    capture mode, every read grey, 2026-12-13). The rule stays, for any window caught that way.
  - Read returns False whenever the caller should use GetPixel as before: no window (Wnd = 0, so
    GetDC(0) still reads the screen), a minimized or hung window, a point outside the client area, or
    GetPixel mode.
  - A capture is reused for MaxAge ms after it finished (a capture of a whole client takes 60 to 100 ms),
    so reads at a high LPC share it: about GetPixel's speed per read. A WAIT (50 ms a tick) and the
    executor's 50 ms pause between lines always outlast MaxAge, so a script polling a pixel sees every
    change, at the cost of one capture per poll. The owner chose this over keeping a capture until the
    script pauses (2026-12-13), which would be faster but needs a hook from the executor.
  - Colours are COLORREF ($00BBGGRR), as GetPixel returns them.
  PrintWindow goes through the client's message queue (it waits while the client's thread is busy), so
  a hung window (IsHungAppWindow) is never captured.
  TPixSource holds everything that touches Windows, so the tests can swap it.
}

{$mode delphi}{$H+}

interface
uses Windows, SysUtils;

type
  TPixMode = (pmUnknown, pmGetPixel, pmCapture);

  // The Windows side of TPixReader. Pixel buffers are W*H Cardinals, top row first, as a 32-bit DIB
  // holds them (blue in the low byte).
  TPixSource = class
  public
    function  ClientSize(Wnd : HWND; out W, H : Integer) : Boolean; virtual;
    function  Usable(Wnd : HWND) : Boolean; virtual;
    function  ReadGdi(Wnd : HWND; W, H : Integer; Px : PCardinal) : Boolean; virtual;
    function  Capture(Wnd : HWND; W, H : Integer; Px : PCardinal) : Boolean; virtual;
    function  Unpainted(Wnd : HWND) : Cardinal; virtual;   // as a DIB pixel: a client area nothing drew
    function  DrawsWithOpenGL(Wnd : HWND) : Boolean; virtual;   // Wnd's process has loaded opengl32.dll
    function  Now : QWord; virtual;
  end;

  TPixReader = class
  private
    FSrc        : TPixSource;
    FWnd        : HWND;
    FW, FH      : Integer;
    FMode       : TPixMode;
    FNextCheck  : QWord;
    FPix        : array of Cardinal;
    FHave       : Boolean;
    FTaken      : QWord;
    FSame       : Integer;
    FColours    : Integer;
    FGdiColours : Integer;
    FUnpainted  : Integer;
    FUnpaintedCol : Cardinal;
    FOpenGL     : Boolean;
    FChecks     : Integer;
    FCaptures   : Integer;
    procedure   Reset(Wnd : HWND; W, H : Integer);
    procedure   Check;
    function    TakeCapture : Boolean;
    function    GridIndex(i, j : Integer) : Integer;
    procedure   Survey(const Px : array of Cardinal; out Colours, UnpaintedPct : Integer);
  public
    MaxAge       : Cardinal;   // ms a capture is reused after it finished
    RecheckSoon  : Cardinal;   // ms to the next check after an undecided or failed one
    RecheckLater : Cardinal;   // ms to the next check after GetPixel was found right
    constructor Create(Src : TPixSource = nil);   // takes Src over; nil = the real Windows calls
    destructor  Destroy; override;
    // The colour at X,Y of Wnd's client area, when the reader should answer; False = use GetPixel.
    function    Read(Wnd : HWND; X, Y : Cardinal; out Col : Cardinal) : Boolean;
    property    Mode : TPixMode read FMode;
    property    LastSame : Integer read FSame;        // % of grid points equal in the last check
    property    LastColours : Integer read FColours;  // distinct capture colours in it, at most 8 counted
    property    LastGdiColours : Integer read FGdiColours;  // the same for the GDI read
    property    LastUnpainted : Integer read FUnpainted;    // % of the capture's grid in the undrawn colour
    property    OpenGL : Boolean read FOpenGL;   // the window's process was found to draw with OpenGL
    property    Checks : Integer read FChecks;   // checks with a capture (not the OpenGL question)
    property    Captures : Integer read FCaptures;
  end;

const
  PIX_GRID_X     = 48;
  PIX_GRID_Y     = 27;
  PIX_AGREE      = 90;   // % equal: GetPixel reads the window
  PIX_DISAGREE   = 50;   // % equal at most: it doesn't
  PIX_MIN_COLOURS = 8;   // fewer distinct colours on the grid: a flat picture, not the game
  PIX_MAX_UNPAINTED = 10; // % of the grid in the undrawn colour from which a capture is not the game

// A capture that shows a drawn window, by its Survey.
function PixDrawn(Colours, UnpaintedPct : Integer) : Boolean; inline;

// A DIB pixel as the COLORREF GetPixel gives.
function PixToColorRef(P : Cardinal) : Cardinal; inline;

implementation

const
  PW_CLIENTONLY       = 1;
  PW_RENDERFULLCONTENT = 2;

function PrintWindowApi(hWnd : HWND; hdcBlt : HDC; nFlags : UINT) : BOOL; stdcall;
  external 'user32.dll' name 'PrintWindow';
function IsHungAppWindowApi(hWnd : HWND) : BOOL; stdcall;
  external 'user32.dll' name 'IsHungAppWindow';

const
  TH32CS_SNAPMODULE   = $08;
  TH32CS_SNAPMODULE32 = $10;   // 32-bit modules too: the clients are 32-bit, Reforged 64-bit

type
  {$PACKRECORDS C}
  TModuleEntry32W = record
    dwSize        : DWORD;
    th32ModuleID  : DWORD;
    th32ProcessID : DWORD;
    GlblcntUsage  : DWORD;
    ProccntUsage  : DWORD;
    modBaseAddr   : PByte;
    modBaseSize   : DWORD;
    hModule       : HMODULE;
    szModule      : array[0..255] of WideChar;
    szExePath     : array[0..MAX_PATH-1] of WideChar;
  end;
  {$PACKRECORDS DEFAULT}

function CreateToolhelp32Snapshot(dwFlags, th32ProcessID : DWORD) : THandle; stdcall;
  external 'kernel32.dll';
function Module32FirstW(hSnapshot : THandle; var lpme : TModuleEntry32W) : BOOL; stdcall;
  external 'kernel32.dll';
function Module32NextW(hSnapshot : THandle; var lpme : TModuleEntry32W) : BOOL; stdcall;
  external 'kernel32.dll';

////////////////////////////////////////////////////////////////////////////////
function PixToColorRef(P : Cardinal) : Cardinal; inline;
begin
  Result:=((P and $FF) shl 16) or (P and $FF00) or ((P shr 16) and $FF);
end;

function PixDrawn(Colours, UnpaintedPct : Integer) : Boolean; inline;
begin
  Result:=(Colours>=PIX_MIN_COLOURS) and (UnpaintedPct<PIX_MAX_UNPAINTED);
end;

////////////////////////////////////////////////////////////////////////////////
/// TPixSource: the real Windows calls //////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////

function TPixSource.ClientSize(Wnd : HWND; out W, H : Integer) : Boolean;
var
  R : TRect;
begin
  W:=0;
  H:=0;
  Result:=GetClientRect(Wnd,R);
  if not Result then Exit;
  W:=R.Right;
  H:=R.Bottom;
  Result:=(W>0) and (H>0);
end;

function TPixSource.Usable(Wnd : HWND) : Boolean;
begin
  Result:=IsWindow(Wnd) and not IsIconic(Wnd) and not IsHungAppWindowApi(Wnd);
end;

// Copies the bitmap selected in MDC into Px as a top-down 32-bit DIB.
function CopyBits(MDC : HDC; Bmp : HBITMAP; W, H : Integer; Px : PCardinal) : Boolean;
var
  BI : TBitmapInfo;
begin
  FillChar(BI,SizeOf(BI),0);
  BI.bmiHeader.biSize:=SizeOf(BI.bmiHeader);
  BI.bmiHeader.biWidth:=W;
  BI.bmiHeader.biHeight:=-H;
  BI.bmiHeader.biPlanes:=1;
  BI.bmiHeader.biBitCount:=32;
  BI.bmiHeader.biCompression:=BI_RGB;
  Result:=GetDIBits(MDC,Bmp,0,H,Px,BI,DIB_RGB_COLORS)=H;
end;

// The client area into Px: a BitBlt of the window DC (what GetPixel reads), or with Print a
// PrintWindow (the window's own content).
function GrabWindow(Wnd : HWND; W, H : Integer; Px : PCardinal; Print : Boolean) : Boolean;
var
  DC  : HDC;
  MDC : HDC;
  Bmp : HBITMAP;
  Old : HGDIOBJ;
begin
  Result:=False;
  DC:=GetDC(Wnd);
  if DC=0 then Exit;
  MDC:=CreateCompatibleDC(DC);
  Bmp:=CreateCompatibleBitmap(DC,W,H);
  if (MDC<>0) and (Bmp<>0) then
  begin
    Old:=SelectObject(MDC,Bmp);
    if Print then
      Result:=PrintWindowApi(Wnd,MDC,PW_CLIENTONLY or PW_RENDERFULLCONTENT)
    else
      Result:=BitBlt(MDC,0,0,W,H,DC,0,0,SRCCOPY);
    SelectObject(MDC,Old);
    if Result then Result:=CopyBits(MDC,Bmp,W,H,Px);
  end;
  if Bmp<>0 then DeleteObject(Bmp);
  if MDC<>0 then DeleteDC(MDC);
  ReleaseDC(Wnd,DC);
end;

function TPixSource.ReadGdi(Wnd : HWND; W, H : Integer; Px : PCardinal) : Boolean;
begin
  Result:=GrabWindow(Wnd,W,H,Px,False);
end;

function TPixSource.Capture(Wnd : HWND; W, H : Integer; Px : PCardinal) : Boolean;
begin
  Result:=GrabWindow(Wnd,W,H,Px,True);
end;

function TPixSource.Unpainted(Wnd : HWND) : Cardinal;
begin
  // the UO clients' window classes have no background brush; Windows shows this colour where nothing
  // drew (both clients, on this PC and the reporter's). PixToColorRef swaps R and B both ways.
  Result:=PixToColorRef(GetSysColor(COLOR_APPWORKSPACE));
end;

// A module snapshot of the window's process: 2 to 6 ms on client.exe's 101 modules (asking each module's
// name with GetModuleBaseName took 17 to 21 ms). Reforged already opens the client's process to read its
// memory, so this needs no new access. When the process can't be read the answer is no: GetPixel, as in
// EasyUO 1.5, and no capture side effects.
function TPixSource.DrawsWithOpenGL(Wnd : HWND) : Boolean;
var
  Pid   : DWORD;
  Snap  : THandle;
  E     : TModuleEntry32W;
  Tries : Integer;
  S     : string;
begin
  Result:=False;
  Pid:=0;
  GetWindowThreadProcessId(Wnd,@Pid);
  if Pid=0 then Exit;
  Snap:=INVALID_HANDLE_VALUE;
  for Tries:=1 to 3 do   // ERROR_BAD_LENGTH while the process loads or unloads a module: try again
  begin
    Snap:=CreateToolhelp32Snapshot(TH32CS_SNAPMODULE or TH32CS_SNAPMODULE32,Pid);
    if (Snap<>INVALID_HANDLE_VALUE) or (GetLastError<>ERROR_BAD_LENGTH) then Break;
  end;
  if Snap=INVALID_HANDLE_VALUE then Exit;
  try
    FillChar(E,SizeOf(E),0);
    E.dwSize:=SizeOf(E);
    if Module32FirstW(Snap,E) then
      repeat
        S:=PWideChar(@E.szModule[0]);
        if SameText(S,'opengl32.dll') then Exit(True);
      until not Module32NextW(Snap,E);
  finally
    CloseHandle(Snap);
  end;
end;

function TPixSource.Now : QWord;
begin
  Result:=GetTickCount64;
end;

////////////////////////////////////////////////////////////////////////////////
/// TPixReader /////////////////////////////////////////////////////////////////
////////////////////////////////////////////////////////////////////////////////

constructor TPixReader.Create(Src : TPixSource = nil);
begin
  inherited Create;
  if Src=nil then Src:=TPixSource.Create;
  FSrc:=Src;
  MaxAge:=30;
  RecheckSoon:=2000;
  RecheckLater:=30000;
  Reset(0,0,0);
end;

destructor TPixReader.Destroy;
begin
  FSrc.Free;
  inherited Destroy;
end;

procedure TPixReader.Reset(Wnd : HWND; W, H : Integer);
begin
  FWnd:=Wnd;
  FW:=W;
  FH:=H;
  FMode:=pmUnknown;
  FNextCheck:=0;
  FPix:=nil;
  FHave:=False;
  FSame:=0;
  FColours:=0;
  FGdiColours:=0;
  FUnpainted:=0;
  FOpenGL:=False;
end;

function TPixReader.TakeCapture : Boolean;
begin
  if Length(FPix)<>FW*FH then SetLength(FPix,FW*FH);
  FHave:=FSrc.Capture(FWnd,FW,FH,@FPix[0]);
  FTaken:=FSrc.Now;
  Inc(FCaptures);
  Result:=FHave;
end;

// The point (i,j) of the check's grid, as an index into a W*H buffer.
function TPixReader.GridIndex(i, j : Integer) : Integer;
begin
  Result:=((2*j+1)*FH div (2*PIX_GRID_Y))*FW+(2*i+1)*FW div (2*PIX_GRID_X);
end;

// On the check's grid of Px: the distinct colours (at most PIX_MIN_COLOURS counted) and the % of
// points in the colour of a client area nothing drew.
procedure TPixReader.Survey(const Px : array of Cardinal; out Colours, UnpaintedPct : Integer);
var
  Cols    : array[0..PIX_MIN_COLOURS-1] of Cardinal;
  i, j, k : Integer;
  N, U    : Integer;
  C       : Cardinal;
  Known   : Boolean;
begin
  FillChar(Cols,SizeOf(Cols),0);
  Colours:=0;
  N:=0;
  U:=0;
  for j:=0 to PIX_GRID_Y-1 do
    for i:=0 to PIX_GRID_X-1 do
    begin
      C:=Px[GridIndex(i,j)] and $FFFFFF;
      Inc(N);
      if C=FUnpaintedCol then Inc(U);
      if Colours<PIX_MIN_COLOURS then
      begin
        Known:=False;
        for k:=0 to Colours-1 do
          if Cols[k]=C then Known:=True;
        if not Known then
        begin
          Cols[Colours]:=C;
          Inc(Colours);
        end;
      end;
    end;
  UnpaintedPct:=U*100 div N;
end;

procedure TPixReader.Check;
var
  G       : array of Cardinal;
  i, j, P : Integer;
  N, Same : Integer;
  Dummy   : Integer;
  OK      : Boolean;
begin
  // Not an OpenGL window (client.exe): never captured, since PrintWindow would flash it grey. Asked
  // again after RecheckLater; a yes is kept until the window or its size changes.
  if not FOpenGL then FOpenGL:=FSrc.DrawsWithOpenGL(FWnd);
  if not FOpenGL then
  begin
    FMode:=pmGetPixel;
    FNextCheck:=FSrc.Now+RecheckLater;
    FPix:=nil;
    FHave:=False;
    Exit;
  end;
  Inc(FChecks);
  FUnpaintedCol:=FSrc.Unpainted(FWnd) and $FFFFFF;
  SetLength(G,FW*FH);
  OK:=FSrc.ReadGdi(FWnd,FW,FH,@G[0]);
  OK:=TakeCapture and OK;
  if not OK then
  begin
    FNextCheck:=FSrc.Now+RecheckSoon;
    Exit;
  end;
  Same:=0;
  N:=0;
  for j:=0 to PIX_GRID_Y-1 do
    for i:=0 to PIX_GRID_X-1 do
    begin
      P:=GridIndex(i,j);
      Inc(N);
      if (FPix[P] and $FFFFFF)=(G[P] and $FFFFFF) then Inc(Same);
    end;
  FSame:=Same*100 div N;
  Survey(FPix,FColours,FUnpainted);
  Survey(G,FGdiColours,Dummy);
  if (FSame<=PIX_DISAGREE) and PixDrawn(FColours,FUnpainted) then
    FMode:=pmCapture
  else if (FSame>=PIX_AGREE) or
          ((FColours<PIX_MIN_COLOURS) and (FGdiColours>=PIX_MIN_COLOURS)) then
  begin
    // GetPixel reads the window: the two agree, or the capture is flat where GDI shows a picture
    // (client.exe). The capture isn't needed until the next check.
    FMode:=pmGetPixel;
    FNextCheck:=FSrc.Now+RecheckLater;
    FPix:=nil;
    FHave:=False;
  end
  else
    FNextCheck:=FSrc.Now+RecheckSoon;
end;

function TPixReader.Read(Wnd : HWND; X, Y : Cardinal; out Col : Cardinal) : Boolean;
var
  W, H : Integer;
begin
  Result:=False;
  Col:=0;
  if Wnd=0 then Exit;
  if not FSrc.Usable(Wnd) then Exit;
  if not FSrc.ClientSize(Wnd,W,H) then Exit;
  if (Wnd<>FWnd) or (W<>FW) or (H<>FH) then Reset(Wnd,W,H);
  if (X>=Cardinal(W)) or (Y>=Cardinal(H)) then Exit;
  if (FMode<>pmCapture) and (FSrc.Now>=FNextCheck) then Check;
  if FMode<>pmCapture then Exit;
  if (not FHave) or (FSrc.Now-FTaken>MaxAge) then
  begin
    if TakeCapture then
      Survey(FPix,FColours,FUnpainted);
    if not FHave or not PixDrawn(FColours,FUnpainted) then
    begin
      // GetPixel until the next check, rather than a failed or undrawn capture on every read
      FMode:=pmUnknown;
      FNextCheck:=FSrc.Now+RecheckSoon;
      FHave:=False;
      Exit;
    end;
  end;
  Col:=PixToColorRef(FPix[Y*Cardinal(W)+X]);
  Result:=True;
end;

end.
