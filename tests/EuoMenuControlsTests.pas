unit EuoMenuControlsTests;

{
  The MENU controls Reforged adds to the 1.6 logic only (docs/menu-controls-prompt.md), driven
  through TMenu16 directly, as EuoMenuWindowTests does for the memo.

  "menu group": a group box, a container like a panel. A failed argument check creates nothing; the
  caption is "text" (getprop/setprop, menu get/set) and keeps "$" as written; the properties it has
  are a panel's plus the caption's font, the others leave #MenuRes alone. The controls created after
  it go into it, radio buttons in two boxes are two groups, and deleting the box, "menu clear" and
  the next start destroy it with its children (their windows are gone: the test build has no
  heaptrc to show a leak). A child at 0 0 sits inside the frame, below the caption: LCL's client
  origin of a group box, 2 pixels in and the caption font's height plus 3 down, which a bigger font
  moves. Its colour and font colour show in a window with no themes manifest, as the real programs
  have none (checked on a shown window; ignored where none can be shown).
}

{$mode delphi}{$H+}

interface

uses
  Windows, Classes, SysUtils, Graphics, Forms, Controls, StdCtrls, fpcunit, testregistry,
  EuoMenuCommon, EuoMenu16, mdscript;

type
  TEuoMenuGroupTests = class(TTestCase)
  private
    M : TMenu16;
    function  Res(const Line : String) : String;
    procedure Run(const Line : String);
    function  Ctrl(const Name : String) : TControl;
    function  Has(const Name : String) : Boolean;
    function  NameCount(const Name : String) : Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestCreate;
    procedure TestBadLinesCreateNothing;
    procedure TestTakenNameStillTakesTheControlsAfterIt;
    procedure TestCaption;
    procedure TestProperties;
    procedure TestHoldsControls;
    procedure TestRadioGroupsPerBox;
    procedure TestDeleteFreesChildren;
    procedure TestClearAndStartFreeIt;
    procedure TestDeletingItsFormFreesIt;
    procedure TestChildOriginIsInsideTheFrame;
    procedure TestColoursShow;
  end;

implementation

////////////////////////////////////////////////////////////////////////////////
procedure TEuoMenuGroupTests.SetUp;
begin
  Application.Initialize;   // the console runner never does; registers the window classes
  M:=TMenu16.Create;
  M.ScriptStart;
end;

procedure TEuoMenuGroupTests.TearDown;
begin
  M.Free;
end;

function TEuoMenuGroupTests.Res(const Line : String) : String;
begin
  M.MenuRes:='<unchanged>';
  RunMenuLine(M,Line);
  Result:=M.MenuRes;
end;

procedure TEuoMenuGroupTests.Run(const Line : String);
begin
  RunMenuLine(M,Line);
end;

function TEuoMenuGroupTests.Ctrl(const Name : String) : TControl;
var
  Cnt : Integer;
begin
  Result:=nil;
  for Cnt:=0 to M.RegistryCount-1 do
    if M.RegistryName(Cnt)=Name then Exit(M.RegistryCtrl(Cnt));
  Fail(Name+' is not registered');
end;

function TEuoMenuGroupTests.Has(const Name : String) : Boolean;
begin
  Result:=NameCount(Name)>0;
end;

function TEuoMenuGroupTests.NameCount(const Name : String) : Integer;
var
  Cnt : Integer;
begin
  Result:=0;
  for Cnt:=0 to M.RegistryCount-1 do
    if M.RegistryName(Cnt)=Name then Inc(Result);
end;

////////////////////////////////////////////////////////////////////////////////
procedure TEuoMenuGroupTests.TestCreate;
var
  Cnt : Integer;
  G   : TControl;
begin
  Run('menu group Opts 10 20 150 80 My options');
  G:=Ctrl('opts');
  AssertTrue('a group box', G is TGroupBox);
  for Cnt:=0 to M.RegistryCount-1 do
    if M.RegistryName(Cnt)='opts' then AssertEquals('its kind', MT_GROUP, M.RegistryKind(Cnt));
  AssertEquals('10', Res('menu getprop opts left'));
  AssertEquals('20', Res('menu getprop opts top'));
  AssertEquals('150', Res('menu getprop opts width'));
  AssertEquals('80', Res('menu getprop opts height'));
  AssertEquals('in form0', 'form0', Res('menu getprop opts parent'));
  AssertEquals('the caption', 'My options', G.Caption);
  AssertEquals('the default font', 'Arial', Res('menu getprop opts fontname'));
  AssertEquals('-1', Res('menu getprop opts visible'));

  Run('menu group plain 0 0 50 40');
  AssertEquals('no text: an empty caption', '', Res('menu getprop plain text'));
  Run('menu group off -5 -6 50 40 Off');
  AssertEquals('a negative position is fine', '-5', Res('menu getprop off left'));
end;

procedure TEuoMenuGroupTests.TestBadLinesCreateNothing;
begin
  Run('menu group a 10 20 150');
  Run('menu group b x 20 150 80 T');
  Run('menu group c 10 y 150 80 T');
  Run('menu group d 10 20 -5 80 T');
  Run('menu group e 10 20 150 -1 T');
  Run('menu group f 10 20 w 80 T');
  AssertFalse('too few words', Has('a'));
  AssertFalse('x not a number', Has('b'));
  AssertFalse('y not a number', Has('c'));
  AssertFalse('negative width', Has('d'));
  AssertFalse('negative height', Has('e'));
  AssertFalse('width not a number', Has('f'));
  AssertEquals('only form0', 1, M.RegistryCount);
  Run('menu text t 0 0 hi');
  AssertEquals('the default parent did not move', 'form0', Res('menu getprop t parent'));
end;

// As with a panel, a second box of a taken name is not registered, but the controls after it go
// into it.
procedure TEuoMenuGroupTests.TestTakenNameStillTakesTheControlsAfterIt;
var
  T : TControl;
begin
  Run('menu group g 10 10 100 60 First');
  Run('menu group g 10 80 100 60 Second');
  AssertEquals('one g', 1, NameCount('g'));
  AssertEquals('the first keeps the name', 'First', Res('menu getprop g text'));
  Run('menu text t 5 5 hi');
  T:=Ctrl('t');
  AssertTrue('in a group box', T.Parent is TGroupBox);
  AssertTrue('but not the registered one', T.Parent<>Ctrl('g'));
end;

procedure TEuoMenuGroupTests.TestCaption;
begin
  Run('menu group g 10 10 150 80 Start');
  AssertEquals('getprop text', 'Start', Res('menu getprop g text'));
  AssertEquals('menu get', 'Start', Res('menu get g'));
  Run('menu setprop g text Two words');
  AssertEquals('Two words', Res('menu getprop g text'));
  AssertEquals('Two words', Res('menu get g'));
  Run('menu set g Pay $5 now');
  AssertEquals('menu set keeps the $', 'Pay $5 now', Res('menu get g'));
  AssertEquals('on the box too', 'Pay $5 now', Ctrl('g').Caption);
  AssertEquals('getprop reads it', 'Pay $5 now', Res('menu getprop g text'));
  AssertEquals('getnum: not a number', '7', Res('menu getnum g 7'));
  Run('menu set nothere x');
  AssertEquals('menu get of no name', 'N/A', Res('menu get nothere'));
end;

procedure TEuoMenuGroupTests.TestProperties;
begin
  Run('menu group g 10 10 150 80 Box');
  Run('menu setprop g left 30');
  Run('menu setprop g top 40');
  Run('menu setprop g width 160');
  Run('menu setprop g height 90');
  AssertEquals('30', Res('menu getprop g left'));
  AssertEquals('40', Res('menu getprop g top'));
  AssertEquals('160', Res('menu getprop g width'));
  AssertEquals('90', Res('menu getprop g height'));
  Run('menu setprop g visible #false');
  AssertEquals('0', Res('menu getprop g visible'));
  Run('menu setprop g enabled #false');
  AssertEquals('0', Res('menu getprop g enabled'));
  Run('menu setprop g tooltip Pick one');
  AssertEquals('Pick one', Res('menu getprop g tooltip'));
  Run('menu setprop g color 255');
  AssertEquals('255', Res('menu getprop g color'));
  Run('menu setprop g fontcolor 16711680');
  AssertEquals('16711680', Res('menu getprop g fontcolor'));
  Run('menu setprop g fontname Courier New');
  AssertEquals('Courier New', Res('menu getprop g fontname'));
  Run('menu setprop g fontsize 12');
  AssertEquals('12', Res('menu getprop g fontsize'));
  Run('menu setprop g fontstyle 3');
  AssertEquals('3', Res('menu getprop g fontstyle'));

  AssertEquals('no checked', '<unchanged>', Res('menu getprop g checked'));
  AssertEquals('no alignment', '<unchanged>', Res('menu getprop g alignment'));
  AssertEquals('no scrollbars', '<unchanged>', Res('menu getprop g scrollbars'));
  AssertEquals('no wordwrap', '<unchanged>', Res('menu getprop g wordwrap'));
  Run('menu setprop g alignment 2');
  AssertEquals('setprop of one it lacks changes nothing', 'Box', Res('menu getprop g text'));

  Run('menu panel p 0 0 50 50');
  AssertEquals('a panel still has no text', '<unchanged>', Res('menu getprop p text'));
  AssertEquals('nor a font', '<unchanged>', Res('menu getprop p fontname'));
end;

procedure TEuoMenuGroupTests.TestHoldsControls;
begin
  Run('menu group g 10 10 200 120 Outer');
  AssertEquals('the default parent', 'g', Res('menu getdef parent'));
  Run('menu button b 5 5 60 20 Go');
  AssertEquals('created inside it', 'g', Res('menu getprop b parent'));
  Run('menu group h 5 30 150 60 Inner');
  AssertEquals('a box in a box', 'g', Res('menu getprop h parent'));
  Run('menu check c 5 5 100 20 #true Inside');
  AssertEquals('into the inner one', 'h', Res('menu getprop c parent'));

  Run('menu setdef parent form0');
  Run('menu edit e 10 140 100 hi');
  AssertEquals('form0', Res('menu getprop e parent'));
  Run('menu setprop e parent g');
  AssertEquals('moved into it', 'g', Res('menu getprop e parent'));
  AssertTrue('really', Ctrl('e').Parent=Ctrl('g'));
  Run('menu setdef parent h');
  AssertEquals('setdef parent to it', 'h', Res('menu getdef parent'));

  Run('menu setprop g parent g');
  AssertEquals('not into itself', 'form0', Res('menu getprop g parent'));
  Run('menu setprop g parent h');
  AssertEquals('not into its own child', 'form0', Res('menu getprop g parent'));
  Run('menu setprop b parent h');
  AssertEquals('a child into the other box', 'h', Res('menu getprop b parent'));
end;

procedure TEuoMenuGroupTests.TestRadioGroupsPerBox;
begin
  Run('menu group a 10 10 120 70 Size');
  Run('menu radio small 5 5 100 20 #true Small');
  Run('menu radio large 5 30 100 20 #false Large');
  Run('menu setdef parent form0');
  Run('menu group b 140 10 120 70 Speed');
  Run('menu radio slow 5 5 100 20 #true Slow');
  Run('menu radio fast 5 30 100 20 #false Fast');
  AssertEquals('small checked', '-1', Res('menu get small'));
  AssertEquals('slow checked too: another group', '-1', Res('menu get slow'));
  Run('menu set large 1');
  AssertEquals('large checked', '-1', Res('menu get large'));
  AssertEquals('small unchecked', '0', Res('menu get small'));
  AssertEquals('slow untouched', '-1', Res('menu get slow'));
  Run('menu setprop fast checked #true');
  AssertEquals('fast checked', '-1', Res('menu get fast'));
  AssertEquals('slow unchecked', '0', Res('menu get slow'));
  AssertEquals('large untouched', '-1', Res('menu get large'));
end;

procedure TEuoMenuGroupTests.TestDeleteFreesChildren;
var
  HG, HB, HH : HWND;
begin
  Run('menu group g 10 10 200 120 Outer');
  Run('menu button b 5 5 60 20 Go');
  Run('menu group h 5 30 150 60 Inner');
  Run('menu text t 5 5 hi');
  Run('menu setdef parent form0');
  Run('menu button keep 10 140 60 20 Keep');
  AssertEquals('form0, g, b, h, t, keep', 6, M.RegistryCount);
  HG:=TWinControl(Ctrl('g')).Handle;
  HB:=TWinControl(Ctrl('b')).Handle;
  HH:=TWinControl(Ctrl('h')).Handle;
  AssertTrue(IsWindow(HG) and IsWindow(HB) and IsWindow(HH));

  Run('menu delete g');
  AssertFalse('g gone', Has('g'));
  AssertFalse('its button gone', Has('b'));
  AssertFalse('the inner box gone', Has('h'));
  AssertFalse('its text gone', Has('t'));
  AssertTrue('the rest stays', Has('keep') and Has('form0'));
  AssertFalse('the box''s window is destroyed', IsWindow(HG));
  AssertFalse('the button''s', IsWindow(HB));
  AssertFalse('the inner box''s', IsWindow(HH));
  AssertEquals('getprop of a deleted child', '<unchanged>', Res('menu getprop b left'));
end;

procedure TEuoMenuGroupTests.TestClearAndStartFreeIt;
var
  HG, HB : HWND;
begin
  Run('menu group g 10 10 200 120 Outer');
  Run('menu button b 5 5 60 20 Go');
  HG:=TWinControl(Ctrl('g')).Handle;
  HB:=TWinControl(Ctrl('b')).Handle;
  Run('menu clear');
  AssertEquals('only form0 after menu clear', 1, M.RegistryCount);
  AssertFalse('the box''s window is destroyed', IsWindow(HG));
  AssertFalse('the button''s', IsWindow(HB));
  Run('menu text t 0 0 hi');
  AssertEquals('controls go into form0 again', 'form0', Res('menu getprop t parent'));

  Run('menu group g 10 10 200 120 Again');
  Run('menu button b 5 5 60 20 Go');
  HG:=TWinControl(Ctrl('g')).Handle;
  HB:=TWinControl(Ctrl('b')).Handle;
  M.ScriptStart;
  AssertEquals('only form0 after the next start', 1, M.RegistryCount);
  AssertFalse(IsWindow(HG));
  AssertFalse(IsWindow(HB));
end;

procedure TEuoMenuGroupTests.TestDeletingItsFormFreesIt;
const
  Title = 'EuoMenuGroupTests form';
var
  HG  : HWND;
  Cnt : Integer;
begin
  Run('menu form f 50 50 300 200 '+Title);
  Run('menu group g 10 10 200 120 In a form');
  Run('menu button b 5 5 60 20 Go');
  AssertEquals('in the form', 'f', Res('menu getprop g parent'));
  HG:=TWinControl(Ctrl('g')).Handle;
  Run('menu delete f');
  AssertFalse(Has('g') or Has('b') or Has('f'));
  AssertFalse('the box''s window is destroyed', IsWindow(HG));
  for Cnt:=0 to Screen.CustomFormCount-1 do
    AssertFalse('the form is gone', Screen.CustomForms[Cnt].Caption=Title);
end;

// LCL's client area of a group box: 2 pixels in, the caption font's height plus 3 down.
procedure TEuoMenuGroupTests.TestChildOriginIsInsideTheFrame;
var
  G    : TGroupBox;
  B    : TWinControl;
  O, K : TPoint;

  function TextHeight(F : TFont) : Integer;
  var
    DC  : HDC;
    Old : HGDIOBJ;
    TM  : Windows.TTextMetric;
  begin
    DC:=GetDC(0);
    Old:=SelectObject(DC,F.Reference.Handle);
    GetTextMetrics(DC,TM);
    SelectObject(DC,Old);
    ReleaseDC(0,DC);
    Result:=TM.tmHeight;
  end;

begin
  Run('menu font size 14');
  Run('menu group g 10 10 200 100 Caption');
  Run('menu button b 0 0 50 20 B');
  AssertEquals('reads 0', '0', Res('menu getprop b left'));
  AssertEquals('reads 0', '0', Res('menu getprop b top'));
  G:=TGroupBox(Ctrl('g'));
  B:=TWinControl(Ctrl('b'));
  G.HandleNeeded;
  B.HandleNeeded;
  O:=G.ClientOrigin;
  K:=G.Parent.ClientToScreen(Point(G.Left,G.Top));
  AssertEquals('2 pixels in', 2, O.X-K.X);
  AssertEquals('below the caption', TextHeight(G.Font)+3, O.Y-K.Y);
  AssertTrue('so lower than the caption''s text', O.Y-K.Y>14);
  AssertEquals('the button is there', O.X, B.ClientOrigin.X);
  AssertEquals('the button is there', O.Y, B.ClientOrigin.Y);

  Run('menu setprop g fontsize 24');
  O:=G.ClientOrigin;
  K:=G.Parent.ClientToScreen(Point(G.Left,G.Top));
  AssertEquals('a bigger caption moves it down', TextHeight(G.Font)+3, O.Y-K.Y);
  AssertEquals('the button with it', O.Y, B.ClientOrigin.Y);
  AssertEquals('still reads 0', '0', Res('menu getprop b top'));
end;

// What the window shows: the box's colour inside it, its font colour in the caption.
procedure TEuoMenuGroupTests.TestColoursShow;
const
  Title = 'EuoMenuGroupTests colours';
var
  F     : TCustomForm;
  G     : TGroupBox;
  Bmp   : TBitmap;
  X, Y  : Integer;
  Blues : Integer;
  Cnt   : Integer;
  C     : TColor;
begin
  Run('menu window title '+Title);
  Run('menu window size 260 160');
  Run('menu font size 14');
  Run('menu group g 10 10 220 120 WWWWWWWW');
  Run('menu setprop g color 255');            // $0000FF: red
  Run('menu setprop g fontcolor 16711680');   // $FF0000: blue
  Run('menu show 300 300');
  for Cnt:=1 to 20 do
  begin
    Application.ProcessMessages;
    Sleep(10);
  end;
  G:=TGroupBox(Ctrl('g'));
  F:=GetParentForm(G);
  if (F=nil) or not F.Showing then
  begin
    Ignore('MENU form could not be shown in this session');
    Exit;
  end;
  Bmp:=F.GetFormImage;
  try
    C:=ColorToRGB(Bmp.Canvas.Pixels[G.Left+G.Width div 2,G.Top+G.Height div 2]);
    if C=0 then
    begin
      Ignore('the window could not be captured in this session');
      Exit;
    end;
    AssertEquals('the box''s colour inside it', $0000FF, C);
    Blues:=0;
    for Y:=G.Top to G.Top+20 do
      for X:=G.Left+5 to G.Left+150 do
      begin
        C:=ColorToRGB(Bmp.Canvas.Pixels[X,Y]);
        if (Blue(C)>150) and (Red(C)<100) and (Green(C)<100) then Inc(Blues);
      end;
    AssertTrue('the caption in its font colour', Blues>50);
  finally
    Bmp.Free;
  end;
end;

////////////////////////////////////////////////////////////////////////////////
initialization
  RegisterTest(TEuoMenuGroupTests);
end.
