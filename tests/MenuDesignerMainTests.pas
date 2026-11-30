unit MenuDesignerMainTests;

{
  The MENU Designer's main window (tools/EUOMenuDesigner/mdmain.pas), driven as the user drives
  it: a design applied from the script pane, components placed on the canvas, picked in the tree,
  values typed or picked in the inspector, Undo from the menu or as a Ctrl+Z key press wherever
  the focus is. Undo, Delete and the like free every tab and view and make new ones. Hand test 5
  saw an access violation after Ctrl+Z: a shortcut reaches the menu while the focused control
  is still handling its key, and Undo freed that control (a canvas view) there, whose handler
  then wrote into whatever was made in its memory next. Commands now run from the message loop;
  each key test checks that the control it presses the key in is still there when its key-down
  message returns, which the old code failed every time, not only when the memory was reused.
}

{$mode delphi}{$H+}

interface

uses
  Windows, Classes, SysUtils, Forms, Controls, StdCtrls, ComCtrls, ExtCtrls, Menus, Grids, SynEdit,
  Buttons, Graphics, fpcunit, testregistry, mdtypes, mdmodel, mdinspector, mdcanvas, mdgeometry,
  mdicons, mdfontdlg, mdmain;

type
  TMenuDesignerMainTests = class(TTestCase)
  private
    Win  : TMdMainForm;
    Insp : TMdInspector;
    Tree : TTreeView;
    procedure Settle;
    function  Find(AClass : TClass) : TComponent;
    procedure Command(const Caption : String);
    procedure ApplyScript(const Lines : array of String);
    procedure Pick(const Name : String);
    function  Picked : TMdComponent;
    procedure PickInList(const Caption, Value : String);
    procedure TypeIn(const Caption, Value : String);
    function  View(Index : Integer) : TMdFormView;
    procedure Place(Index : Integer; T : TMdType; X, Y : Integer);
    function  Press(Key : Word; Ctrl : Boolean; Target : TWinControl = nil) : Boolean;
    function  ParentOf(const Name : String) : String;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestUndoAfterMovingToAnotherForm;
    procedure TestHandTest5UpToUndo;
    procedure TestUndoKeyOnTheTabs;
    procedure TestUndoKeyOnTheCanvas;
    procedure TestUndoKeyOnTheTree;
    procedure TestDeleteKeyOnTheCanvas;
    procedure TestNewDesignStartsANewHistory;
    procedure TestPaletteOrder;
    procedure TestTheTreeHasRoom;
    procedure TestEveryCommandHasAnIcon;
    procedure TestMemoScrollBarsAndWordWrap;
    procedure TestGroupOnTheCanvas;
    procedure TestTabsOnTheCanvas;
    procedure TestStatusOnTheCanvas;
    procedure TestFontDialogColour;
    procedure TestMenusOnTheCanvas;
    procedure TestBarUnderlinesAsWindowsDoes;
  end;

implementation

type
  // Select is what the combo box does when an item is picked from its list.
  TPickCrack = class(TPickListCellEditor);
  // A click on the canvas.
  TViewCrack = class(TMdFormView);

  // Told when the component it watches is freed.
  TFreeWatch = class(TComponent)
  protected
    procedure Notification(AComponent : TComponent; Operation : TOperation); override;
  public
    Gone : Boolean;
  end;

procedure TFreeWatch.Notification(AComponent : TComponent; Operation : TOperation);
begin
  inherited Notification(AComponent,Operation);
  if Operation=opRemove then Gone:=True;
end;

type
  // Answers the next question the window asks: LCL's own modal dialog, or Windows' task dialog
  // (what MessageDlg shows when the program has a common-controls 6 manifest). A timer, since
  // both modal loops go on dispatching its ticks.
  TAnswer = class
  private
    Timer : TTimer;
    procedure Tick(Sender : TObject);
  public
    Reply : TModalResult;
    Done  : Boolean;
    constructor Create(AReply : TModalResult);
    destructor  Destroy; override;
  end;

constructor TAnswer.Create(AReply : TModalResult);
begin
  inherited Create;
  Reply:=AReply;
  Timer:=TTimer.Create(nil);
  Timer.Interval:=20;
  Timer.OnTimer:=Tick;
end;

destructor TAnswer.Destroy;
begin
  Timer.Free;
  inherited Destroy;
end;

type
  // Looks at Windows' font dialog while it is open: are its colour list and label shown? Then
  // cancels it. A timer, which the dialog's modal loop goes on dispatching.
  TFontLook = class
  private
    Timer : TTimer;
    procedure Tick(Sender : TObject);
  public
    Seen, ListShown, LabelShown, HasLabel : Boolean;
    constructor Create;
    destructor  Destroy; override;
  end;

constructor TFontLook.Create;
begin
  inherited Create;
  Timer:=TTimer.Create(nil);
  Timer.Interval:=20;
  Timer.OnTimer:=Tick;
end;

destructor TFontLook.Destroy;
begin
  Timer.Free;
  inherited Destroy;
end;

procedure TFontLook.Tick(Sender : TObject);
var
  H   : HWND;
  Pid : DWORD;
begin
  H:=FindWindowEx(0,0,'#32770',nil);
  while H<>0 do
  begin
    GetWindowThreadProcessId(H,Pid);
    if (Pid=GetCurrentProcessId) and IsWindowVisible(H) and (GetDlgItem(H,FontDlgColourList)<>0) then
    begin
      Seen:=True;
      ListShown:=IsWindowVisible(GetDlgItem(H,FontDlgColourList));
      HasLabel:=GetDlgItem(H,FontDlgColourLabel)<>0;
      LabelShown:=IsWindowVisible(GetDlgItem(H,FontDlgColourLabel));
      Timer.Enabled:=False;
      PostMessage(H,WM_COMMAND,IDCANCEL,0);
      Exit;
    end;
    H:=FindWindowEx(0,H,'#32770',nil);
  end;
end;

procedure TAnswer.Tick(Sender : TObject);
var
  Cnt : Integer;
  H   : HWND;
  Pid : DWORD;
  Id  : Integer;
begin
  for Cnt:=0 to Screen.CustomFormCount-1 do
    if fsModal in Screen.CustomForms[Cnt].FormState then
    begin
      Screen.CustomForms[Cnt].ModalResult:=Reply;
      Done:=True;
    end;
  if not Done then
  begin
    case Reply of
      mrYes: Id:=IDYES;
      mrNo:  Id:=IDNO;
    else     Id:=IDCANCEL;
    end;
    H:=FindWindowEx(0,0,'#32770',nil);
    while H<>0 do
    begin
      GetWindowThreadProcessId(H,Pid);
      if (Pid=GetCurrentProcessId) and IsWindowVisible(H) then
      begin
        SendMessage(H,WM_USER+102,Id,0);   // TDM_CLICK_BUTTON
        Done:=True;
        Break;
      end;
      H:=FindWindowEx(0,H,'#32770',nil);
    end;
  end;
  if Done then Timer.Enabled:=False;
end;

procedure TMenuDesignerMainTests.SetUp;
begin
  Application.Initialize;
  Win:=TMdMainForm.Create(nil);
  Win.Show;
  Settle;
  Insp:=TMdInspector(Find(TMdInspector));
  Tree:=TTreeView(Find(TTreeView));
end;

procedure TMenuDesignerMainTests.TearDown;
begin
  Win.Free;
  Settle;
end;

procedure TMenuDesignerMainTests.Settle;
var
  Cnt : Integer;
begin
  for Cnt:=1 to 5 do
    Application.ProcessMessages;
end;

function TMenuDesignerMainTests.Find(AClass : TClass) : TComponent;
var
  Cnt : Integer;
begin
  for Cnt:=0 to Win.ComponentCount-1 do
    if Win.Components[Cnt] is AClass then Exit(Win.Components[Cnt]);
  Fail('the window has a '+AClass.ClassName);
  Result:=nil;
end;

// A menu item by its caption without the '&', as a click on it.
procedure TMenuDesignerMainTests.Command(const Caption : String);

  function Search(M : TMenuItem) : Boolean;
  var
    Cnt : Integer;
  begin
    for Cnt:=0 to M.Count-1 do
    begin
      if StringReplace(M[Cnt].Caption,'&','',[rfReplaceAll])=Caption then
      begin
        M[Cnt].Click;
        Exit(True);
      end;
      if Search(M[Cnt]) then Exit(True);
    end;
    Result:=False;
  end;

begin
  AssertTrue('the menu has '+Caption, Search(Win.Menu.Items));
  Settle;
end;

procedure TMenuDesignerMainTests.ApplyScript(const Lines : array of String);
var
  Syn : TSynEdit;
  Cnt : Integer;
  B   : TButton;
begin
  Syn:=TSynEdit(Find(TSynEdit));
  Syn.Lines.Clear;
  for Cnt:=Low(Lines) to High(Lines) do
    Syn.Lines.Add(Lines[Cnt]);
  B:=nil;
  for Cnt:=0 to Win.ComponentCount-1 do
    if (Win.Components[Cnt] is TButton) and (Pos('Apply',TButton(Win.Components[Cnt]).Caption)=1) then
      B:=TButton(Win.Components[Cnt]);
  AssertTrue('there is an Apply button', B<>nil);
  B.Click;
  Settle;
end;

procedure TMenuDesignerMainTests.Pick(const Name : String);
var
  N : TTreeNode;
begin
  N:=Tree.Items.GetFirstNode;
  while (N<>nil) and (TMdComponent(N.Data).Name<>Name) do
    N:=N.GetNext;
  AssertTrue(Name+' is in the tree', N<>nil);
  Tree.Selected:=N;
  Tree.OnChange(Tree,N);   // as a click does; set in code, LCL may not call it
  Settle;
end;

function TMenuDesignerMainTests.Picked : TMdComponent;
begin
  AssertTrue('the tree has a selection', Tree.Selected<>nil);
  Result:=TMdComponent(Tree.Selected.Data);
end;

// What the user does: the cell gets its list, and an item of it is picked.
procedure TMenuDesignerMainTests.PickInList(const Caption, Value : String);
var
  Row : Integer;
  E   : TPickListCellEditor;
begin
  Row:=Insp.Strings.IndexOfName(Caption)+Insp.FixedRows;
  AssertTrue(Caption+' is a row: '+Insp.Strings.CommaText, Row>=Insp.FixedRows);
  Insp.Col:=1;
  Insp.Row:=Row;
  Insp.EditorMode:=True;
  AssertTrue('the cell has a list', Insp.Editor is TPickListCellEditor);
  E:=TPickListCellEditor(Insp.Editor);
  E.ItemIndex:=E.Items.IndexOf(Value);
  AssertTrue(Value+' is in the list', E.ItemIndex>=0);
  TPickCrack(E).Select;
  Settle;
end;

// What the user does: text typed into the cell, then Enter.
procedure TMenuDesignerMainTests.TypeIn(const Caption, Value : String);
var
  Row : Integer;
  Key : Char;
begin
  Row:=Insp.Strings.IndexOfName(Caption)+Insp.FixedRows;
  AssertTrue(Caption+' is a row: '+Insp.Strings.CommaText, Row>=Insp.FixedRows);
  Insp.Col:=1;
  Insp.Row:=Row;
  Insp.EditorMode:=True;
  AssertTrue('the cell has an editor', Insp.Editor is TCustomEdit);
  TCustomEdit(Insp.Editor).Text:=Value;
  Key:=#13;
  Insp.EditorKeyPress(Insp.Editor,Key);
  Settle;
end;

// The view on tab Index.
function TMenuDesignerMainTests.View(Index : Integer) : TMdFormView;
var
  Pages : TPageControl;
  Cnt   : Integer;

  function Search(W : TWinControl) : TMdFormView;
  var
    I : Integer;
  begin
    for I:=0 to W.ControlCount-1 do
    begin
      if W.Controls[I] is TMdFormView then Exit(TMdFormView(W.Controls[I]));
      if W.Controls[I] is TWinControl then
      begin
        Result:=Search(TWinControl(W.Controls[I]));
        if Result<>nil then Exit;
      end;
    end;
    Result:=nil;
  end;

begin
  Pages:=TPageControl(Find(TPageControl));
  AssertTrue('there is a tab '+IntToStr(Index), Index<Pages.PageCount);
  Result:=Search(Pages.Pages[Index]);
  AssertTrue('tab '+IntToStr(Index)+' has a view', Result<>nil);
  Cnt:=0;
end;

// A palette button, then a click on the form at X, Y (inside the form, below the title).
procedure TMenuDesignerMainTests.Place(Index : Integer; T : TMdType; X, Y : Integer);
var
  V : TMdFormView;
begin
  V:=View(Index);
  V.Placing:=True;
  V.PlaceType:=T;
  TViewCrack(V).MouseDown(mbLeft,[],X,Y+24);
  Settle;
  V:=View(Index);
  TViewCrack(V).MouseUp(mbLeft,[],X,Y+24);
  Settle;
end;

// Key pressed in Target (nil: the inspector's cell editor) through the window messages a key
// press sends, Ctrl down as GetKeyState reads it (the thread's keyboard state). The result: was
// Target still there when its key-down message returned? What the key starts must not free the
// control while that control is still handling it.
function TMenuDesignerMainTests.Press(Key : Word; Ctrl : Boolean; Target : TWinControl) : Boolean;
var
  Keys  : TKeyboardState;
  Old   : TKeyboardState;
  H     : HWND;
  Edit  : HWND;
  Watch : TFreeWatch;
begin
  if Target=nil then
  begin
    AssertTrue('the inspector has its editor', Insp.Editor<>nil);
    Target:=TWinControl(Insp.Editor);
  end;
  H:=Target.Handle;
  Edit:=FindWindowEx(H,0,'Edit',nil);   // a combo box's text is a child window
  if Edit<>0 then H:=Edit;
  Watch:=TFreeWatch.Create(nil);
  try
    Target.FreeNotification(Watch);
    GetKeyboardState(Old);
    Keys:=Old;
    if Ctrl then Keys[VK_CONTROL]:=$80;
    SetKeyboardState(Keys);
    try
      SendMessage(H,WM_KEYDOWN,Key,1);
      Result:=not Watch.Gone;
      if Ctrl and not Watch.Gone then SendMessage(H,WM_CHAR,Key-Ord('A')+1,1);
      Settle;
    finally
      SetKeyboardState(Old);
    end;
    if not Watch.Gone then SendMessage(H,WM_KEYUP,Key,LPARAM($C0000001));
    Settle;
  finally
    Watch.Free;   // takes itself off Target's list, if Target is still there
  end;
end;

function TMenuDesignerMainTests.ParentOf(const Name : String) : String;
var
  N : TTreeNode;
begin
  N:=Tree.Items.GetFirstNode;
  while (N<>nil) and (TMdComponent(N.Data).Name<>Name) do
    N:=N.GetNext;
  AssertTrue(Name+' is in the tree', N<>nil);
  Result:=TMdComponent(N.Data).Parent.Name;
end;

procedure TMenuDesignerMainTests.TestUndoAfterMovingToAnotherForm;
begin
  ApplyScript(['menu reforge mode 1.6',
               'menu form options 300 100 160 80 Options',
               'menu setdef parent options',
               'menu button ok 10 10 60 25 OK']);
  AssertEquals('options', ParentOf('ok'));
  Pick('ok');
  PickInList('Parent','form0');
  AssertEquals('moved', 'form0', ParentOf('ok'));
  Command('Undo');
  AssertEquals('back', 'options', ParentOf('ok'));
  Command('Redo');
  AssertEquals('moved again', 'form0', ParentOf('ok'));
end;

// Hand test 5, steps 1 to 6, in the order the owner did them.
procedure TMenuDesignerMainTests.TestHandTest5UpToUndo;
begin
  Command('New form');
  Command('New form');
  Place(0,mdtButton,20,20);
  Place(1,mdtButton,20,20);
  Place(2,mdtButton,20,20);
  Pick('form1');
  PickInList('Shown','yes');
  PickInList('Shown','no');
  Pick('form1');
  TypeIn('Name','options');
  Pick('button2');
  AssertEquals('options', ParentOf('button2'));
  TypeIn('Name','ok');
  Pick('button3');
  TypeIn('Name','ok');
  AssertEquals('refused', 'form2', ParentOf('button3'));
  Pick('form2');
  Command('Move left');
  Pick('form0');
  Command('Move left');
  Command('Move right');
  Pick('ok');
  PickInList('Parent','form0');
  AssertEquals('moved', 'form0', ParentOf('ok'));
  AssertTrue('the cell editor outlives its key', Press(Ord('Z'),True));
  AssertEquals('back', 'options', ParentOf('ok'));
end;

// Ctrl+Z with the tabs focused, as after a click on a tab to look at the moved component.
procedure TMenuDesignerMainTests.TestUndoKeyOnTheTabs;
var
  Pages : TPageControl;
begin
  Command('New form');
  Place(1,mdtButton,20,20);
  Pick('button1');
  PickInList('Parent','form0');
  AssertEquals('moved', 'form0', ParentOf('button1'));
  Pages:=TPageControl(Find(TPageControl));
  Pages.ActivePageIndex:=0;
  Settle;
  AssertTrue('the tabs outlive their key', Press(Ord('Z'),True,Pages));
  AssertEquals('back', 'form1', ParentOf('button1'));
end;

// Ctrl+Z with a canvas focused, as after a click on the moved component. Undo frees every view;
// it used to do so inside the focused view's key handler, which then wrote into whatever was
// made in its memory next (an access violation later, when that memory was reused).
procedure TMenuDesignerMainTests.TestUndoKeyOnTheCanvas;
begin
  Command('New form');
  Place(1,mdtButton,20,20);
  Pick('button1');
  PickInList('Parent','form0');
  AssertEquals('moved', 'form0', ParentOf('button1'));
  AssertTrue('the view outlives its key', Press(Ord('Z'),True,View(0)));
  AssertEquals('back', 'form1', ParentOf('button1'));
end;

// Del on the canvas: deleting rebuilds every view too.
procedure TMenuDesignerMainTests.TestDeleteKeyOnTheCanvas;
var
  V : TMdFormView;
begin
  Place(0,mdtButton,20,20);
  AssertEquals('placed', 'form0', ParentOf('button1'));
  V:=View(0);
  Win.ActiveControl:=V;
  AssertTrue('the view outlives its key', Press(VK_DELETE,False,V));
  AssertTrue('deleted', Tree.Items.Count=1);
end;

// Ctrl+Z with the tree focused, as after a click on the moved component in it.
procedure TMenuDesignerMainTests.TestUndoKeyOnTheTree;
begin
  Command('New form');
  Place(1,mdtButton,20,20);
  Pick('button1');
  PickInList('Parent','form0');
  AssertEquals('moved', 'form0', ParentOf('button1'));
  Pick('button1');
  AssertTrue('the tree outlives its key', Press(Ord('Z'),True,Tree));
  AssertEquals('back', 'form1', ParentOf('button1'));
end;

// New design (Open and Paste script likewise) starts a history of its own: Undo used to go back
// into the design before, under the new one's file name, for Save to write over that file.
procedure TMenuDesignerMainTests.TestNewDesignStartsANewHistory;
var
  A : TAnswer;
begin
  Place(0,mdtButton,20,20);
  Place(0,mdtButton,20,60);
  AssertEquals('form0 and two buttons', 3, Tree.Items.Count);
  A:=TAnswer.Create(mrNo);   // "Save the changes?"
  try
    Command('New design');
    AssertTrue('the save question was asked', A.Done);
  finally
    A.Free;
  end;
  AssertEquals('a new design', 1, Tree.Items.Count);
  Command('Undo');
  AssertEquals('Undo brings nothing back', 1, Tree.Items.Count);
  Command('Redo');
  AssertEquals('nor does Redo', 1, Tree.Items.Count);
end;

// The palette's buttons, read across its two columns: every kind of control but a form, by name,
// each with its icon; those of EasyUO 1.6 first, then those Reforged adds, each part in
// alphabetical order. No button is under the scroll bar a short window gives the palette.
procedure TMenuDesignerMainTests.TestPaletteOrder;
var
  L     : TList;
  Cnt   : Integer;
  B     : TSpeedButton;
  S     : String;
  T     : TMdType;
  N     : Integer;
  Added : Boolean;
  Room  : Integer;
begin
  L:=TList.Create;
  try
    for Cnt:=0 to Win.ComponentCount-1 do
      if Win.Components[Cnt] is TSpeedButton then
      begin
        B:=TSpeedButton(Win.Components[Cnt]);
        N:=0;
        while (N<L.Count) and ((TSpeedButton(L[N]).Top<B.Top) or
          (TSpeedButton(L[N]).Top=B.Top) and (TSpeedButton(L[N]).Left<B.Left)) do Inc(N);
        L.Insert(N,B);
      end;
    N:=0;
    for T:=Low(TMdType) to High(TMdType) do
      if (T<>mdtForm) and not MdTypeRows[T].OffPalette then Inc(N);   // menu items: the Items dialog
    AssertEquals('one button per kind of control', N, L.Count);
    Room:=TSpeedButton(L[0]).Parent.Width-GetSystemMetrics(SM_CXVSCROLL);
    S:='';
    Added:=False;
    for Cnt:=0 to L.Count-1 do
    begin
      B:=TSpeedButton(L[Cnt]);
      T:=TMdType(B.Tag);
      AssertTrue(B.Caption+' has an icon', (B.Images<>nil) and (B.ImageIndex>=0) and
        (B.ImageIndex<B.Images.Count));
      AssertEquals('the caption is the name', MdTypeRows[T].Name, B.Caption);
      AssertTrue(B.Caption+' is clear of a scroll bar', B.Left+B.Width<=Room);
      if MdTypeRows[T].Reforged and not Added then
      begin
        Added:=True;
        S:='';
      end;
      AssertEquals(B.Caption+': the Reforged ones come last', Added, MdTypeRows[T].Reforged);
      AssertTrue(B.Caption+' after '+S, CompareText(S,B.Caption)<0);
      S:=B.Caption;
    end;
    AssertTrue('there is a Reforged part', Added);
  finally
    L.Free;
  end;
end;

// The structure tree keeps room below the palette: the tree has at least MdTreeMin, the palette
// is cut only to leave it that, and it shows a scroll bar exactly when it is cut; in a shorter
// window it scrolls. On a screen that holds the window's own size the whole palette shows there.
// (In one column the 15 kinds of control filled the whole side: the tree had none. The rule, not
// the outcome, is what holds on every screen: CI's runners have a smaller one, where the window's
// own size leaves the palette a little short, and it rightly scrolls.)
procedure TMenuDesignerMainTests.TestTheTreeHasRoom;
var
  Pal : TScrollBox;
  Cnt : Integer;

  function Measures : String;
  begin
    Result:=Format('the palette needs %d and has %d, the tree is %d high, the side %d, in a window '+
      'of %d on a work area of %d',[Pal.VertScrollBar.Range,Pal.Height,Tree.Height,
      Pal.Parent.ClientHeight,Win.Height,Screen.WorkAreaHeight]);
  end;

  procedure Check(const When : String);
  var
    Cut : Boolean;
  begin
    AssertTrue(When+': the tree has room: '+Measures, Tree.Height>=MdTreeMin);
    Cut:=Pal.Height<Pal.VertScrollBar.Range;
    AssertEquals(When+': a scroll bar exactly when the palette is cut: '+Measures, Cut,
      Pal.VertScrollBar.IsScrollBarVisible);
    AssertTrue(When+': cut only to leave the tree its least height: '+Measures,
      not Cut or (Tree.Height<=MdTreeMin+4));
  end;

begin
  Pal:=nil;
  for Cnt:=0 to Win.ComponentCount-1 do
    if Win.Components[Cnt] is TSpeedButton then Pal:=TSpeedButton(Win.Components[Cnt]).Parent as TScrollBox;
  AssertTrue('the palette is a scroll box', Pal<>nil);
  Check('at the window''s own size');
  if Screen.WorkAreaHeight>=900 then
    AssertFalse('a screen that holds the window: the whole palette shows: '+Measures,
      Pal.VertScrollBar.IsScrollBarVisible);
  Win.Height:=640;
  Settle;
  Check('a shorter window');
  AssertTrue('a shorter window: the palette scrolls: '+Measures, Pal.VertScrollBar.IsScrollBarVisible);
  Win.Height:=780;
  Settle;
  Check('back to its own size');
end;

// Every command in the menu and on the toolbar has an icon, but the View toggles, whose check
// mark shows instead.
procedure TMenuDesignerMainTests.TestEveryCommandHasAnIcon;
var
  Bar  : TToolBar;
  Cnt  : Integer;
  Imgs : Integer;

  procedure Walk(M : TMenuItem);
  var
    I : Integer;
  begin
    for I:=0 to M.Count-1 do
    begin
      if M[I].Count>0 then Walk(M[I])
      else if (M[I].Caption<>'-') and not M[I].AutoCheck and
              (Pos('Show',M[I].Caption)<>1) and (Pos('Snap',M[I].Caption)<>1) then
        AssertTrue(M[I].Caption+' has an icon', (M[I].ImageIndex>=0) and (M[I].ImageIndex<Imgs));
    end;
  end;

begin
  AssertEquals('the align icons follow TMdAlignOp', Ord(icSameSize)-Ord(icAlignLeft),
    Ord(High(TMdAlignOp)));
  AssertTrue('the menu has its images', Win.Menu.Images<>nil);
  Imgs:=Win.Menu.Images.Count;
  AssertEquals('one image per icon', Ord(High(TMdIcon))+1, Imgs);
  Walk(Win.Menu.Items);
  Bar:=TToolBar(Find(TToolBar));
  AssertTrue('the toolbar has the same images', Bar.Images=Win.Menu.Images);
  for Cnt:=0 to Bar.ButtonCount-1 do
    if Bar.Buttons[Cnt].Style<>tbsSeparator then
      AssertTrue(Bar.Buttons[Cnt].Caption+' has an icon', (Bar.Buttons[Cnt].ImageIndex>=0) and
        (Bar.Buttons[Cnt].ImageIndex<Imgs));
end;

// A memo's Scroll bars and Word wrap rows change the model, and the canvas, which runs the
// generated lines through a real TMenu16, shows the memo that way.
procedure TMenuDesignerMainTests.TestMemoScrollBarsAndWordWrap;

  function FindMemo(W : TWinControl) : TMemo;
  var
    I : Integer;
  begin
    for I:=0 to W.ControlCount-1 do
    begin
      if W.Controls[I] is TMemo then Exit(TMemo(W.Controls[I]));
      if W.Controls[I] is TWinControl then
      begin
        Result:=FindMemo(TWinControl(W.Controls[I]));
        if Result<>nil then Exit;
      end;
    end;
    Result:=nil;
  end;

var
  M : TMemo;
begin
  Place(0,mdtMemo,20,20);
  Pick('memo1');
  AssertEquals('both bars at first', 3, Picked.ScrollBars);
  AssertFalse('no wrap at first', Picked.WordWrap);
  AssertTrue('the memo has a Word wrap row', Insp.Strings.IndexOfName('Word wrap')>=0);
  PickInList('Scroll bars','2 vertical');
  Pick('memo1');
  PickInList('Word wrap','yes');
  Pick('memo1');
  AssertEquals('scroll bars', 2, Picked.ScrollBars);
  AssertTrue('word wrap', Picked.WordWrap);
  M:=FindMemo(View(0));
  AssertTrue('the canvas has the memo', M<>nil);
  AssertTrue('the canvas memo wraps', M.WordWrap);
  AssertTrue('the canvas memo has the vertical bar only', M.ScrollBars in [ssVertical,ssAutoVertical]);
  Place(0,mdtEdit,20,120);
  Pick('edit1');
  AssertTrue('an edit has no Scroll bars row', Insp.Strings.IndexOfName('Scroll bars')<0);
  AssertTrue('an edit has no Word wrap row', Insp.Strings.IndexOfName('Word wrap')<0);
end;

// A group box's children are counted from inside its frame, below its caption, as the script
// counts them: a click inside it places a component there, the outline lands on the real control,
// a click finds it, and a click on the caption finds the box.
procedure TMenuDesignerMainTests.TestGroupOnTheCanvas;

  function FindCtl(W : TWinControl; AClass : TClass; const Cap : String) : TControl;
  var
    I : Integer;
  begin
    for I:=0 to W.ControlCount-1 do
    begin
      if (W.Controls[I] is AClass) and (W.Controls[I].Caption=Cap) then Exit(W.Controls[I]);
      if W.Controls[I] is TWinControl then
      begin
        Result:=FindCtl(TWinControl(W.Controls[I]),AClass,Cap);
        if Result<>nil then Exit;
      end;
    end;
    Result:=nil;
  end;

var
  V     : TMdFormView;
  GB    : TGroupBox;
  Btn   : TControl;
  Shift : TPoint;
  Want  : TPoint;
  P     : TPoint;
  G, B  : TMdComponent;
  R     : TRect;
begin
  Place(0,mdtGroup,40,40);
  Pick('group1');
  G:=Picked;
  AssertTrue('a group box', G.TypeId=mdtGroup);
  V:=View(0);
  GB:=TGroupBox(FindCtl(V,TGroupBox,G.Text));
  AssertTrue('the canvas has it', GB<>nil);
  Shift:=GB.ClientOrigin;
  P:=GB.Parent.ClientToScreen(Point(GB.Left,GB.Top));
  Shift:=Point(Shift.X-P.X,Shift.Y-P.Y);
  AssertTrue('its inside starts below its caption', (Shift.X>0) and (Shift.Y>10));

  Place(0,mdtButton,G.Left+40,G.Top+40);
  Pick('button1');
  B:=Picked;
  AssertEquals('into the group box', 'group1', B.Parent.Name);
  V:=View(0);
  Want:=Point(40-Shift.X,40-Shift.Y);
  if V.Snap.ToGrid and (V.Snap.Grid>1) then
    Want:=Point(Round(Want.X/V.Snap.Grid)*V.Snap.Grid,Round(Want.Y/V.Snap.Grid)*V.Snap.Grid);
  AssertEquals('left, from inside the frame', Want.X, B.Left);
  AssertEquals('top, from below the caption', Want.Y, B.Top);

  Btn:=FindCtl(V,TCustomControl,B.Text);
  AssertTrue('the canvas has the button', Btn<>nil);
  P:=V.ScreenToClient(TWinControl(Btn).ClientOrigin);
  R:=V.ViewRect(B);
  AssertEquals('the outline is on the real button', P.X, R.Left);
  AssertEquals('the outline is on the real button', P.Y, R.Top);
  AssertTrue('a click on it finds it', V.ComponentAt(Point(R.Left+3,R.Top+3))=B);
  R:=V.ViewRect(G);
  AssertTrue('a click on the caption finds the box',
    V.ComponentAt(Point(R.Left+Shift.X+1,R.Top+2))=G);
end;

// A tab control on the canvas: it comes with one page; the palette's page adds one and shows it;
// a click on a tab shows that page and selects it without a step in the history (Undo takes back
// the page added before the click); a control placed on the tab row lands on the page shown; and
// selecting a control on another page in the tree shows that page.
procedure TMenuDesignerMainTests.TestTabsOnTheCanvas;

  function FindTabs(W : TWinControl) : TPageControl;
  var
    I : Integer;
  begin
    for I:=0 to W.ControlCount-1 do
    begin
      if W.Controls[I] is TPageControl then Exit(TPageControl(W.Controls[I]));
      if W.Controls[I] is TWinControl then
      begin
        Result:=FindTabs(TWinControl(W.Controls[I]));
        if Result<>nil then Exit;
      end;
    end;
    Result:=nil;
  end;

var
  V    : TMdFormView;
  T    : TMdComponent;
  PC   : TPageControl;
  R    : TRect;
  P    : TPoint;
begin
  Place(0,mdtTabs,20,20);
  Pick('tabs1');
  T:=Picked;
  AssertEquals('a new tab control has one page', 1, T.ChildCount);
  AssertEquals('page1', T.Child(0).Name);
  AssertEquals('tabs1', ParentOf('page1'));

  Place(0,mdtPage,T.Left+40,T.Top+60);
  AssertEquals('the palette page goes at the end', 2, T.ChildCount);
  AssertEquals('page2', T.Child(1).Name);
  AssertEquals('and is shown', 2, T.ShownPage);
  V:=View(0);
  PC:=FindTabs(V);
  AssertTrue('the canvas has the tab control', PC<>nil);
  AssertEquals('the canvas shows it', 1, PC.ActivePageIndex);

  // a click on the first tab
  R:=PC.TabRect(0);
  P:=V.ScreenToClient(PC.ClientToScreen(Point((R.Left+R.Right) div 2,(R.Top+R.Bottom) div 2)));
  TViewCrack(V).MouseDown(mbLeft,[],P.X,P.Y);
  Settle;
  TViewCrack(View(0)).MouseUp(mbLeft,[],P.X,P.Y);
  Settle;
  AssertEquals('the click shows page 1', 1, T.ShownPage);
  AssertEquals('page1 is selected', 'page1', Picked.Name);
  PC:=FindTabs(View(0));
  AssertEquals('on the canvas too', 0, PC.ActivePageIndex);
  AssertEquals('the script still starts on page 1', 1, T.ActivePage);

  // a button aimed at the tab row lands on the page shown
  Place(0,mdtButton,T.Left+T.Width-30,T.Top+8);
  Pick('button1');
  AssertEquals('onto the page shown', 'page1', ParentOf('button1'));
  AssertTrue('inside it', (Picked.Left>=0) and (Picked.Top>=0));

  // Undo takes back the button, then page2: the tab click was no step
  Command('Undo');
  Command('Undo');
  Pick('tabs1');
  AssertEquals('undone: one page again', 1, Picked.ChildCount);

  // a button on page 2, selected in the tree: page 2 is shown
  Command('Redo');
  Pick('tabs1');
  T:=Picked;
  AssertEquals(2, T.ChildCount);
  Pick('page2');
  AssertEquals('picking page2 shows it', 2, T.ShownPage);
  Place(0,mdtButton,T.Left+20,T.Top+50);
  Pick('button1');
  AssertEquals('onto page2', 'page2', ParentOf('button1'));
  Pick('page1');
  AssertEquals(1, T.ShownPage);
  Pick('button1');
  AssertEquals('selecting what is on page 2 shows page 2', 2, T.ShownPage);
  PC:=FindTabs(View(0));
  AssertEquals(1, PC.ActivePageIndex);
end;

// A status bar on the canvas: a palette click anywhere on a form (a panel too) puts it at the
// form's bottom, below the space the form's height gives, and a second is refused; a click finds
// it, but it is never dragged, nudged or aligned; resizing the form changes the space above it.
procedure TMenuDesignerMainTests.TestStatusOnTheCanvas;

  function InTree(const Name : String) : Boolean;
  var
    N : TTreeNode;
  begin
    N:=Tree.Items.GetFirstNode;
    while (N<>nil) and (TMdComponent(N.Data).Name<>Name) do
      N:=N.GetNext;
    Result:=N<>nil;
  end;

var
  V    : TMdFormView;
  S    : TMdComponent;
  H    : Integer;
  R    : TRect;
  FR   : TRect;
  X, Y : Integer;
begin
  Pick('form0');
  H:=Picked.Height;
  Place(0,mdtPanel,20,20);
  Place(0,mdtButton,90,100);
  Pick('panel1');
  Place(0,mdtStatus,Picked.Left+10,Picked.Top+10);   // aimed at the panel
  AssertEquals('on the form, not the panel', 'form0', ParentOf('status1'));
  Pick('form0');
  AssertEquals('the form''s height: still the space above', H, Picked.Height);
  Pick('status1');
  S:=Picked;
  V:=View(0);
  R:=V.ViewRect(S);
  AssertEquals('drawn below the space above', TitleH+H, R.Top);
  FR:=V.ViewRect(S.Parent);
  AssertEquals('the form''s outline takes it in', FR.Bottom, R.Bottom);
  AssertTrue('a click on it finds it', V.ComponentAt(Point(R.Left+30,(R.Top+R.Bottom) div 2))=S);

  Place(0,mdtStatus,50,50);
  AssertFalse('a second one is refused', InTree('status2'));

  // a drag does nothing to it
  Pick('status1');
  V:=View(0);
  R:=V.ViewRect(Picked);
  TViewCrack(V).MouseDown(mbLeft,[],R.Left+30,R.Top+5);
  TViewCrack(V).MouseMove([ssAlt],R.Left+70,R.Top-60);
  TViewCrack(V).MouseUp(mbLeft,[ssAlt],R.Left+70,R.Top-60);
  Settle;
  AssertEquals('not dragged', 'form0', ParentOf('status1'));
  Pick('status1');
  AssertEquals(0, Picked.Left);
  AssertEquals(0, Picked.Top);
  View(0).Nudge(5,5,False);
  Settle;
  Pick('status1');
  AssertEquals('not nudged', 0, Picked.Left);

  // Select all, then align: the others move, the bar does not
  Pick('form0');
  Command('Select all'#9'Ctrl+A');
  Command('Align left edges');
  Pick('panel1');
  X:=Picked.Left;
  Pick('button1');
  AssertEquals('the others are aligned', X, Picked.Left);
  Pick('status1');
  AssertEquals('the bar is left alone', 0, Picked.Left);

  // the form's bottom handle is under the bar; dragging it changes the space above
  Pick('form0');
  V:=View(0);
  FR:=V.ViewRect(Picked);
  X:=FR.Right;
  Y:=FR.Bottom;
  TViewCrack(V).MouseDown(mbLeft,[],X,Y);
  TViewCrack(V).MouseMove([ssAlt],X,Y+30);
  TViewCrack(V).MouseUp(mbLeft,[ssAlt],X,Y+30);
  Settle;
  Pick('form0');
  AssertEquals('the space above grew', H+30, Picked.Height);
  Pick('status1');
  V:=View(0);
  AssertEquals('the bar is still below it', TitleH+H+30, V.ViewRect(Picked).Top);
end;

// Menus on the canvas: a form with menu-bar items gets the bar drawn under its title bar, the
// inside moving down by it; a click on an item there selects it; a palette popup clicked anywhere
// goes onto the form, listed in the tree; Select all leaves the menus out.
procedure TMenuDesignerMainTests.TestMenusOnTheCanvas;
var
  V : TMdFormView;
  R : TRect;
  N : TTreeNode;
  Y : Integer;
begin
  ApplyScript(['menu reforge mode 1.6','menu window size 300 150','menu button b 10 10 60 25 B',
    'menu item game form0 &Game','menu item new game New','menu item help form0 Help']);
  V:=View(0);
  AssertEquals('the bar under the title bar', TitleH+GetSystemMetrics(SM_CYMENU)+1, V.SurfaceTop);
  Pick('b');
  R:=V.ViewRect(Picked);
  AssertEquals('the inside starts below the bar', V.SurfaceTop+10, R.Top);
  Y:=TitleH+3;
  AssertTrue('a click on the first bar item finds it', V.ComponentAt(Point(10,Y)).Name='game');
  AssertTrue('the bar''s empty end: the form', V.ComponentAt(Point(V.Width-5,Y)).IsForm);
  AssertTrue('an item below is not on the canvas', V.ComponentAt(Point(40,V.SurfaceTop+120)).IsForm);

  Place(0,mdtPopup,200,100);
  AssertEquals('a palette popup goes onto the form', 'form0', ParentOf('popup1'));
  N:=Tree.Items.GetFirstNode;
  while (N<>nil) and (TMdComponent(N.Data).Name<>'new') do N:=N.GetNext;
  AssertTrue('the tree lists the sub-item', N<>nil);
  AssertEquals('under its item', 'game', TMdComponent(N.Data).Parent.Name);

  Pick('form0');
  Command('Select all'#9'Ctrl+A');
  Pick('b');   // what Select all took is read back through the tree's selection
  AssertEquals('b', Picked.Name);

  // as in the script, a bar whose items are all hidden is not there (the check list's step 5)
  ApplyScript(['menu reforge mode 1.6','menu window size 300 150','menu button b 10 10 60 25 B',
    'menu item game form0 &Game','menu item help form0 Help','menu setprop help visible #false']);
  AssertEquals('one item shows: the bar is there', TitleH+GetSystemMetrics(SM_CYMENU)+1, View(0).SurfaceTop);
  ApplyScript(['menu reforge mode 1.6','menu window size 300 150','menu button b 10 10 60 25 B',
    'menu item game form0 &Game','menu item help form0 Help','menu setprop help visible #false',
    'menu setprop game visible #false']);
  AssertEquals('none shows: no bar strip', TitleH, View(0).SurfaceTop);
  Pick('b');
  AssertEquals('the inside right under the title bar', TitleH+10, View(0).ViewRect(Picked).Top);
end;

// The drawn bar underlines the letter after '&' only when Windows does (its "underline access keys"
// setting; off by default, when the real window shows them only once Alt is pressed).
procedure TMenuDesignerMainTests.TestBarUnderlinesAsWindowsDoes;
var
  Cues : BOOL;
begin
  Cues:=False;
  AssertTrue(SystemParametersInfo(SPI_GETKEYBOARDCUES,0,@Cues,0));
  if Cues then AssertEquals('underlines shown, as Windows shows them', 0, BarPrefixFlag)
  else AssertEquals('underlines hidden, as Windows hides them', DT_HIDEPREFIX, BarPrefixFlag);
end;

// The font dialog (the Font style row's '...') offers a colour only to a control that has a font
// colour: a status bar or a tab control keeps the system's text colour, so its dialog hides the
// colour list and label (Windows has no option for that alone). Cancel changes nothing.
procedure TMenuDesignerMainTests.TestFontDialogColour;
var
  Look : TFontLook;
  Fnt  : TFont;
begin
  Fnt:=TFont.Create;
  try
    Fnt.Name:='Arial';
    Fnt.Color:=clRed;
    Look:=TFontLook.Create;
    try
      AssertFalse('cancelled', PickFont(Fnt,True));
      AssertTrue('the font dialog opened', Look.Seen);
      AssertTrue('with its colour list', Look.ListShown);
      AssertTrue('and its label', Look.HasLabel and Look.LabelShown);
    finally
      Look.Free;
    end;
    Look:=TFontLook.Create;
    try
      AssertFalse('cancelled', PickFont(Fnt,False));
      AssertTrue('the font dialog opened', Look.Seen);
      AssertFalse('no colour list', Look.ListShown);
      AssertTrue('the label is there', Look.HasLabel);
      AssertFalse('and hidden', Look.LabelShown);
    finally
      Look.Free;
    end;
    AssertEquals('Cancel changes nothing', clRed, Fnt.Color);
  finally
    Fnt.Free;
  end;
  AssertFalse('a status bar has no font colour', MdTypeHasProp(mdtStatus,'fontcolor'));
  AssertFalse('nor a tab control', MdTypeHasProp(mdtTabs,'fontcolor'));
  AssertTrue('a button has one', MdTypeHasProp(mdtButton,'fontcolor'));
end;

initialization
  RegisterTest(TMenuDesignerMainTests);
end.
