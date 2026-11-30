unit UoScanVerTests;

{
  Tests for uo\uoscanver.pas. ScanVer itself needs a live "Ultima Online"-classed
  process to fingerprint and is not exercised here (see the migration plan's Tier
  3/4 strategy -- that needs either a real client or the not-yet-built synthetic
  fake-client-process harness, deliberately deferred out of this phase). What IS
  genuinely testable without any of that:
  - GetExePath against this test process's own handle (GetModuleFileNameEx works
    fine for the calling process, no live UO client involved).
  - EnumCliWnd's exact window-class matching, using two real (invisible) windows
    created with distinct classes -- one literally named "Ultima Online", one not
    -- so the callback's own logic is exercised end-to-end, not just assumed.
  - EnumCliWnd with its list allocated above 4 GB. The list reaches the callback
    through EnumWindows' lParam; it was passed as Cardinal(List), so a list above
    4 GB arrived truncated and the callback crashed. This test process's heap sits
    below 4 GB, which is why nothing here caught it; uo.dll loaded into 64-bit
    Python, whose heap does not, crashed on startup.
  - ReadScan1 / ReadScan2, the version readers ScanVer calls when it finds one of
    the two old-client signatures, run against a crafted block in this process
    (below 4 GB, since their addresses are Cardinal). Both wrote the version into a
    string literal through @s[1], which FPC does not copy first (Delphi does): every
    client old enough to match crashed EasyUOReforged and EUOCli at startup (GitHub
    issue #2). Modern clients never match, which is why nothing caught it.
}

{$mode delphi}{$H+}

interface

uses
  Classes, SysUtils, Windows, fpcunit, testregistry, uoscanver;

type
  TUoScanVerTests = class(TTestCase)
  published
    procedure TestGetExePathAgainstOwnProcess;
    procedure TestGetExePathWithNullHandleReturnsEmpty;
    procedure TestEnumCliWndMatchesOnlyExactClassName;
    procedure TestEnumCliWndWithListAbove4GB;
    procedure TestReadScan1ReadsTheVersionString;
    procedure TestReadScan2ReadsTheVersionNumbers;
  end;

implementation

////////////////////////////////////////////////////////////////////////////////
procedure TUoScanVerTests.TestGetExePathAgainstOwnProcess;
var
  Path : String;
  Hnd  : THandle;
begin
  // Deliberately NOT GetCurrentProcess() -- that returns a sentinel pseudo-handle
  // (all 64 bits set), which the original PSAPI-loaded GetModuleFileNameEx (a
  // Cardinal-typed function pointer, unchanged from the original since real
  // OpenProcess handles to the always-32-bit remote client safely fit in 32 bits)
  // would receive truncated to the wrong value -- production code never calls
  // GetExePath with that pseudo-handle, only with a real OpenProcess handle, so
  // a real handle is what this test needs too.
  Hnd := OpenProcess(PROCESS_QUERY_INFORMATION or PROCESS_VM_READ, False,
    GetCurrentProcessId);
  AssertTrue('failed to open a handle to this test process', Hnd <> 0);
  try
    Path := GetExePath(Cardinal(Hnd));
    AssertTrue('expected a real exe path, got: ' + Path, FileExists(Path));
    AssertTrue('expected the path to point at this test binary',
      Pos('RUNTESTS', UpperCase(Path)) > 0);
  finally
    CloseHandle(Hnd);
  end;
end;

////////////////////////////////////////////////////////////////////////////////
procedure TUoScanVerTests.TestGetExePathWithNullHandleReturnsEmpty;
begin
  AssertEquals('', GetExePath(0));
end;

////////////////////////////////////////////////////////////////////////////////
function MakeInvisibleWindow(const ClassName, WindowTitle : String) : HWND;
var
  WC : TWndClass;
begin
  ZeroMemory(@WC, SizeOf(WC));
  WC.lpfnWndProc := @DefWindowProc;
  WC.hInstance := HInstance;
  WC.lpszClassName := PChar(ClassName);
  Windows.RegisterClass(WC);
  Result := CreateWindowEx(0, PChar(ClassName), PChar(WindowTitle), 0,
    0, 0, 0, 0, 0, 0, HInstance, nil);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TUoScanVerTests.TestEnumCliWndMatchesOnlyExactClassName;
var
  UOWnd, OtherWnd : HWND;
  List : TStringList;
begin
  UOWnd := MakeInvisibleWindow('Ultima Online', 'fake client for testing');
  OtherWnd := MakeInvisibleWindow('Not Ultima Online', 'unrelated window');
  AssertTrue('failed to create test windows', (UOWnd <> 0) and (OtherWnd <> 0));

  List := TStringList.Create;
  try
    EnumWindows(@EnumCliWnd, LPARAM(List));
    AssertTrue('the "Ultima Online"-classed window must be picked up',
      List.IndexOf(IntToStr(UOWnd)) >= 0);
    AssertTrue('a differently-classed window must NOT be picked up',
      List.IndexOf(IntToStr(OtherWnd)) < 0);
  finally
    List.Free;
    DestroyWindow(UOWnd);
    DestroyWindow(OtherWnd);
  end;
end;

////////////////////////////////////////////////////////////////////////////////
type
  // A TStringList whose instance lives at the top of the address space, far above 4 GB.
  THighStringList = class(TStringList)
  public
    class function NewInstance : TObject; override;
    procedure FreeInstance; override;
  end;

class function THighStringList.NewInstance : TObject;
var
  Mem : Pointer;
begin
  Mem := VirtualAlloc(nil, InstanceSize, MEM_RESERVE or MEM_COMMIT or MEM_TOP_DOWN, PAGE_READWRITE);
  if Mem = nil then
    raise EOutOfMemory.Create('VirtualAlloc failed');
  Result := InitInstance(Mem);
end;

procedure THighStringList.FreeInstance;
begin
  CleanupInstance;
  VirtualFree(Pointer(Self), 0, MEM_RELEASE);
end;

procedure TUoScanVerTests.TestEnumCliWndWithListAbove4GB;
var
  UOWnd : HWND;
  List : TStringList;
begin
  UOWnd := MakeInvisibleWindow('Ultima Online', 'fake client for testing');
  AssertTrue('failed to create the test window', UOWnd <> 0);

  List := THighStringList.Create;
  try
    AssertTrue('the list must sit above 4 GB for this test to mean anything',
      PtrUInt(List) > High(Cardinal));
    EnumWindows(@EnumCliWnd, LPARAM(List));
    AssertTrue('the "Ultima Online"-classed window must be picked up',
      List.IndexOf(IntToStr(UOWnd)) >= 0);
  finally
    List.Free;
    DestroyWindow(UOWnd);
  end;
end;

////////////////////////////////////////////////////////////////////////////////
// A zeroed, writable block below 4 GB, since ReadScan1/2 take Cardinal addresses.
function AllocBelow4GB(Size : Cardinal) : PByte;
var
  A : PtrUInt;
begin
  Result := nil;
  A := $10000000;
  while (Result = nil) and (A < $F0000000) do
  begin
    Result := VirtualAlloc(Pointer(A), Size, MEM_RESERVE or MEM_COMMIT, PAGE_READWRITE);
    Inc(A, $01000000);
  end;
end;

function OpenOwnProcess : THandle;
begin
  // A real handle, not GetCurrentProcess()'s pseudo-handle: see TestGetExePathAgainstOwnProcess.
  Result := OpenProcess(PROCESS_VM_READ, False, GetCurrentProcessId);
end;

procedure TUoScanVerTests.TestReadScan1ReadsTheVersionString;
const
  Ver : AnsiString = '2.0.3';
var
  Mem : PByte;
  Hnd : THandle;
begin
  Mem := AllocBelow4GB($1000);
  AssertTrue('no free block below 4 GB', Mem <> nil);
  Hnd := OpenOwnProcess;
  try
    AssertTrue('failed to open a handle to this test process', Hnd <> 0);
    // Base+10 is "mov eax, [P]": P points at a record whose +4 holds the version text.
    PCardinal(Mem + $100 + 11)^ := Cardinal(PtrUInt(Mem + $200));
    Move(Ver[1], (Mem + $200 + 4)^, Length(Ver));
    AssertEquals(Ver, ReadScan1(Cardinal(Hnd), Cardinal(PtrUInt(Mem + $100))));
  finally
    CloseHandle(Hnd);
    VirtualFree(Mem, 0, MEM_RELEASE);
  end;
end;

procedure TUoScanVerTests.TestReadScan2ReadsTheVersionNumbers;
var
  Mem  : PByte;
  Base : PByte;
  Hnd  : THandle;
begin
  Mem := AllocBelow4GB($1000);
  AssertTrue('no free block below 4 GB', Mem <> nil);
  Hnd := OpenOwnProcess;
  try
    AssertTrue('failed to open a handle to this test process', Hnd <> 0);
    // The sprintf call the signature belongs to: push "e"; push 11; push 0; push 4; push fmt.
    Base := Mem + $100;
    (Base - 16)^ := $68;
    PCardinal(Base - 15)^ := Cardinal(PtrUInt(Mem + $200));
    (Base - 11)^ := $6A;  (Base - 10)^ := 11;
    (Base - 9)^ := $6A;   (Base - 8)^ := 0;
    (Base - 7)^ := $6A;   (Base - 6)^ := 4;
    (Base - 5)^ := $68;
    (Mem + $200)^ := Ord('e');
    AssertEquals('4.0.11e', ReadScan2(Cardinal(Hnd), Cardinal(PtrUInt(Base))));
  finally
    CloseHandle(Hnd);
    VirtualFree(Mem, 0, MEM_RELEASE);
  end;
end;

////////////////////////////////////////////////////////////////////////////////
initialization
  RegisterTest(TUoScanVerTests);
end.
