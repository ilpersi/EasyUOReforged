unit MenuDesignerInspectorTests;

{
  The MENU Designer's inspector (tools/EUOMenuDesigner/mdinspector.pas) in a real window: a value
  typed into a cell reaches the model on Enter, and before the inspector shows another
  component; rebuilding the rows does not turn the cell editor's leftover text into an edit.
  (This LCL never calls TValueListEditor.OnValidate, which the first version relied on: typed
  values were lost.)
}

{$mode delphi}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, StdCtrls, Grids, fpcunit, testregistry, mdtypes, mdmodel,
  mdinspector, mdmenudlg, eulinesdialog;

type
  TMenuDesignerInspectorTests = class(TTestCase)
  private
    Win      : TForm;
    Insp     : TMdInspector;
    Doc      : TMdDocument;
    Current  : TMdComponent;
    Befores  : Integer;
    Problems : TStringList;
    procedure BeforeChange(Sender : TObject);
    procedure AfterChange(F : TMdComponent);
    procedure Problem(const S : String);
    procedure Settle;
    procedure TypeInto(ARow : Integer; const Text : String);
    procedure PressEnter;
    function  RowOf(const Caption : String) : Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestEnterApplies;
    procedure TestOneUndoStepPerEdit;
    procedure TestSwitchingComponentsKeepsTheEdit;
    procedure TestRebuildingTheRowsChangesNothing;
    procedure TestARefusedValueIsShownAsItWas;
    procedure TestTheLinesDialogShowsItsButtons;
    procedure TestRowsAreInAlphabeticalOrder;
    procedure TestGroupRows;
    procedure TestTabsAndPageRows;
    procedure TestProgressRows;
    procedure TestStatusRows;
    procedure TestMenuRows;
    procedure TestItemsDialog;
    procedure TestEveryColourRowHasItsColour;
  end;

implementation

procedure TMenuDesignerInspectorTests.SetUp;
begin
  Application.Initialize;
  Problems:=TStringList.Create;
  Doc:=TMdDocument.Create;
  Win:=TForm.CreateNew(nil);
  Win.SetBounds(50,50,320,420);
  Insp:=TMdInspector.Create(Win);
  Insp.Parent:=Win;
  Insp.Align:=alClient;
  Insp.OnBeforeChange:=BeforeChange;
  Insp.OnAfterChange:=AfterChange;
  Insp.OnMessage:=Problem;
  Win.Show;
  Current:=Doc.Form0;
  Insp.ShowComponent(Doc,Current);
  Settle;
end;

procedure TMenuDesignerInspectorTests.TearDown;
begin
  Win.Free;
  Settle;
  Doc.Free;
  Problems.Free;
end;

procedure TMenuDesignerInspectorTests.BeforeChange(Sender : TObject);
begin
  Inc(Befores);
end;

// As the main window does: the model changed, the inspector shows the selection again.
procedure TMenuDesignerInspectorTests.AfterChange(F : TMdComponent);
begin
  Insp.ShowComponent(Doc,Current);
end;

procedure TMenuDesignerInspectorTests.Problem(const S : String);
begin
  Problems.Add(S);
end;

procedure TMenuDesignerInspectorTests.Settle;
var
  Cnt : Integer;
begin
  for Cnt:=1 to 5 do
    Application.ProcessMessages;
end;

function TMenuDesignerInspectorTests.RowOf(const Caption : String) : Integer;
begin
  Result:=Insp.Strings.IndexOfName(Caption)+Insp.FixedRows;
  AssertTrue(Caption+' is a row', Result>=Insp.FixedRows);
end;

// What the user does: the cell gets the editor, and the text is typed into it.
procedure TMenuDesignerInspectorTests.TypeInto(ARow : Integer; const Text : String);
begin
  Insp.Col:=1;
  Insp.Row:=ARow;
  Insp.EditorMode:=True;
  AssertTrue('the cell has an editor', Insp.Editor is TCustomEdit);
  TCustomEdit(Insp.Editor).Text:=Text;
end;

procedure TMenuDesignerInspectorTests.PressEnter;
var
  Key : Char;
begin
  Key:=#13;
  Insp.EditorKeyPress(Insp.Editor,Key);
  Settle;
end;

procedure TMenuDesignerInspectorTests.TestEnterApplies;
begin
  TypeInto(RowOf('Title'),'Hello');
  PressEnter;
  AssertEquals('Hello', Doc.Form0.Text);
  AssertEquals('the row shows it', 'Hello', Insp.Values['Title']);
end;

procedure TMenuDesignerInspectorTests.TestOneUndoStepPerEdit;
begin
  TypeInto(RowOf('Width (inside)'),'250');
  PressEnter;
  AssertEquals(250, Doc.Form0.Width);
  AssertEquals('one change, one undo step', 1, Befores);
end;

procedure TMenuDesignerInspectorTests.TestSwitchingComponentsKeepsTheEdit;
var
  B : TMdComponent;
begin
  B:=Doc.Add(mdtButton,Doc.Form0,10,10,'ok');
  TypeInto(RowOf('Tooltip'),'The main window');
  // no Enter: another component is selected (a click on the canvas)
  Current:=B;
  Insp.ShowComponent(Doc,B);
  Settle;
  AssertEquals('The main window', Doc.Form0.Tooltip);
  AssertEquals('the button is untouched', '', B.Tooltip);
  AssertEquals('ok', Insp.Values['Name']);
end;

procedure TMenuDesignerInspectorTests.TestRebuildingTheRowsChangesNothing;
begin
  TypeInto(RowOf('Title'),'Main');
  PressEnter;
  Insp.ShowComponent(Doc,Current);
  Settle;
  Insp.ShowComponent(Doc,Current);
  Settle;
  AssertEquals('form0', Doc.Form0.Name);
  AssertEquals('Main', Doc.Form0.Text);
  AssertEquals('no complaint: '+Problems.Text, 0, Problems.Count);
  AssertEquals(1, Befores);
end;

procedure TMenuDesignerInspectorTests.TestARefusedValueIsShownAsItWas;
begin
  TypeInto(RowOf('Width (inside)'),'wide');
  PressEnter;
  AssertEquals(305, Doc.Form0.Width);
  AssertEquals(1, Problems.Count);
  AssertEquals('305', Insp.Values['Width (inside)']);
end;

// The dialog behind a cell's '...' button (text, items, drawing), shown: OK and Cancel lie
// inside every parent up to the window, so neither is cut off. (They were placed from sizes the
// window did not have yet and ended past its right edge: what was typed could not be kept.)
procedure TMenuDesignerInspectorTests.TestTheLinesDialogShowsItsButtons;
var
  L      : TStringList;
  F      : TForm;
  M      : TMemo;
  Cnt    : Integer;
  B      : TButton;
  OK     : TButton;
  Cancel : TButton;
  C      : TControl;
begin
  L:=TStringList.Create;
  F:=nil;
  try
    L.Add('one');
    F:=LinesDialog('Text of text1','One line per line of text.',L,M);
    F.Show;
    Settle;
    AssertEquals('the memo has the lines', 'one', Trim(M.Lines.Text));
    OK:=nil;
    Cancel:=nil;
    for Cnt:=0 to F.ComponentCount-1 do
      if F.Components[Cnt] is TButton then
      begin
        B:=TButton(F.Components[Cnt]);
        if B.Caption='OK' then OK:=B else if B.Caption='Cancel' then Cancel:=B;
        AssertTrue(B.Caption+' is visible', B.IsVisible);
        C:=B;
        while C<>F do
        begin
          AssertTrue(Format('%s is inside %s: %d,%d-%d,%d in %dx%d',[B.Caption,C.Parent.ClassName,
            C.Left,C.Top,C.Left+C.Width,C.Top+C.Height,C.Parent.ClientWidth,C.Parent.ClientHeight]),
            (C.Left>=0) and (C.Top>=0) and (C.Left+C.Width<=C.Parent.ClientWidth) and
            (C.Top+C.Height<=C.Parent.ClientHeight));
          C:=C.Parent;
        end;
      end;
    AssertTrue('there is an OK and a Cancel', (OK<>nil) and (Cancel<>nil));
    AssertTrue('OK keeps the lines', OK.ModalResult=mrOK);
    AssertTrue('Cancel drops them', Cancel.ModalResult=mrCancel);
    AssertTrue('OK is left of Cancel', OK.Left+OK.Width<=Cancel.Left);
  finally
    F.Free;
    L.Free;
  end;
end;

// Every kind of component, form0 and another form among them, lists its rows by caption.
procedure TMenuDesignerInspectorTests.TestRowsAreInAlphabeticalOrder;
var
  T    : TMdType;
  C    : TMdComponent;
  Cnt  : Integer;
  Tabs : TMdComponent;

  procedure Check(Comp : TMdComponent);
  var
    I : Integer;
  begin
    Current:=Comp;
    Insp.ShowComponent(Doc,Comp);
    Settle;
    AssertTrue(Comp.Name+' has rows', Insp.Strings.Count>2);
    for I:=1 to Insp.Strings.Count-1 do
      AssertTrue(Format('%s: "%s" before "%s"',[Comp.Name,Insp.Strings.Names[I-1],Insp.Strings.Names[I]]),
        CompareText(Insp.Strings.Names[I-1],Insp.Strings.Names[I])<=0);
  end;

begin
  Check(Doc.Form0);
  Check(Doc.AddForm('opts'));
  Cnt:=0;
  Tabs:=nil;
  for T:=Low(TMdType) to High(TMdType) do
    if T<>mdtForm then
    begin
      // a page goes into the tab control made before it (mdtTabs comes first)
      if MdTypeRows[T].OnTabs then C:=Doc.Add(T,Tabs,0,0,'')
      else C:=Doc.Add(T,Doc.Form0,10,10+20*Cnt,'');
      if MdTypeRows[T].PagesOnly then Tabs:=C;
      Inc(Cnt);
      Check(C);
    end;
end;

// A group box: a caption in a font and colours, no alignment; and a place the Parent row offers.
procedure TMenuDesignerInspectorTests.TestGroupRows;
var
  G, B : TMdComponent;
begin
  G:=Doc.Add(mdtGroup,Doc.Form0,10,10,'g');
  B:=Doc.Add(mdtButton,Doc.Form0,10,120,'b');
  Current:=G;
  Insp.ShowComponent(Doc,G);
  Settle;
  RowOf('Text');
  RowOf('Font');
  RowOf('Font size');
  RowOf('Font colour');
  RowOf('Colour');
  RowOf('Parent');
  AssertTrue('no alignment', Insp.Strings.IndexOfName('Alignment')<0);
  AssertTrue('no checked', Insp.Strings.IndexOfName('Checked')<0);
  TypeInto(RowOf('Text'),'Loot options');
  PressEnter;
  AssertEquals('the caption', 'Loot options', G.Text);
  Current:=B;
  Insp.ShowComponent(Doc,B);
  Settle;
  AssertTrue('the Parent row offers the group box',
    Insp.ItemProps['Parent'].PickList.IndexOf('g')>=0);
end;

// A page: a caption, a tab to hide, no position; its Parent row offers tab controls only, and
// nothing else's offers one. A tab control: the page shown first and the side of its tabs.
procedure TMenuDesignerInspectorTests.TestTabsAndPageRows;
var
  T, P1, B : TMdComponent;
  Picks    : TStrings;
begin
  T:=Doc.Add(mdtTabs,Doc.Form0,10,10,'book');
  P1:=Doc.Add(mdtPage,T,0,0,'one');
  Doc.Add(mdtPage,T,0,0,'two');
  Doc.Add(mdtTabs,Doc.Form0,10,200,'other');
  B:=Doc.Add(mdtButton,Doc.Form0,10,300,'b');
  Current:=P1;
  Insp.ShowComponent(Doc,P1);
  Settle;
  RowOf('Text');
  RowOf('Visible');
  RowOf('Colour');
  RowOf('Tooltip');
  RowOf('Enabled');
  RowOf('Parent');
  AssertTrue('no Left', Insp.Strings.IndexOfName('Left')<0);
  AssertTrue('no Width', Insp.Strings.IndexOfName('Width')<0);
  AssertTrue('no Font', Insp.Strings.IndexOfName('Font')<0);
  Picks:=Insp.ItemProps['Parent'].PickList;
  AssertTrue('a page goes into a tab control', Picks.IndexOf('other')>=0);
  AssertTrue('not into a form', Picks.IndexOf('form0')<0);

  Current:=T;
  Insp.ShowComponent(Doc,T);
  Settle;
  RowOf('Page');
  RowOf('Tab position');
  RowOf('Font');
  AssertTrue('no Font colour: the tabs keep the system''s', Insp.Strings.IndexOfName('Font colour')<0);
  AssertTrue('no Text', Insp.Strings.IndexOfName('Text')<0);
  AssertEquals('page one shown first', 'one', Insp.Values['Page']);
  Picks:=Insp.ItemProps['Page'].PickList;
  AssertEquals('its pages to pick from', 2, Picks.Count);
  AssertEquals('two', Picks[1]);
  Picks:=Insp.ItemProps['Tab position'].PickList;
  AssertEquals(4, Picks.Count);

  Current:=B;
  Insp.ShowComponent(Doc,B);
  Settle;
  Picks:=Insp.ItemProps['Parent'].PickList;
  AssertTrue('a button onto a page', Picks.IndexOf('one')>=0);
  AssertTrue('not into a tab control', Picks.IndexOf('book')<0);
end;

// A progress bar: its range, position, colours and look; a range or position that cannot be is
// refused and shown as it was.
procedure TMenuDesignerInspectorTests.TestProgressRows;
var
  B : TMdComponent;
begin
  B:=Doc.Add(mdtProgress,Doc.Form0,10,10,'bar');
  Current:=B;
  Insp.ShowComponent(Doc,B);
  Settle;
  RowOf('Min');
  RowOf('Max');
  RowOf('Position');
  RowOf('Bar colour');
  RowOf('Smooth');
  RowOf('Colour');
  AssertTrue('no Text', Insp.Strings.IndexOfName('Text')<0);
  AssertTrue('no Font', Insp.Strings.IndexOfName('Font')<0);
  TypeInto(RowOf('Max'),'50');
  PressEnter;
  AssertEquals(50, B.BarMax);
  TypeInto(RowOf('Min'),'60');
  PressEnter;
  AssertEquals('a min above max is refused', 0, B.BarMin);
  AssertEquals(1, Problems.Count);
  TypeInto(RowOf('Position'),'70');
  PressEnter;
  AssertEquals('a position past max is refused', 0, B.BarPos);
  AssertEquals(2, Problems.Count);
  TypeInto(RowOf('Position'),'40');
  PressEnter;
  AssertEquals(40, B.BarPos);
  TypeInto(RowOf('Max'),'30');
  PressEnter;
  AssertEquals(30, B.BarMax);
  AssertEquals('a shrinking range clamps the position', 30, B.BarPos);
end;

// A status bar: its text and what shows of its font and colour, no position or size; its Parent row
// offers only forms without a bar, and refuses anything else.
procedure TMenuDesignerInspectorTests.TestStatusRows;
var
  S     : TMdComponent;
  Picks : TStrings;

  // the Parent row's list takes typed text too: what Enter applies
  procedure TypeParent(const V : String);
  begin
    Insp.Col:=1;
    Insp.Row:=RowOf('Parent');
    Insp.EditorMode:=True;
    AssertTrue('the Parent row has a list', Insp.Editor is TCustomComboBox);
    TCustomComboBox(Insp.Editor).Text:=V;
    PressEnter;
  end;

begin
  Doc.Add(mdtPanel,Doc.Form0,10,10,'p');
  S:=Doc.Add(mdtStatus,Doc.Form0,0,0,'sb');
  Doc.AddForm('two');
  Doc.Add(mdtStatus,Doc.AddForm('three'),0,0,'sb3');
  Current:=S;
  Insp.ShowComponent(Doc,S);
  Settle;
  RowOf('Text');
  RowOf('Font');
  RowOf('Font size');
  RowOf('Font style');
  RowOf('Colour');
  RowOf('Tooltip');
  RowOf('Visible');
  RowOf('Parent');
  AssertTrue('no Left', Insp.Strings.IndexOfName('Left')<0);
  AssertTrue('no Width', Insp.Strings.IndexOfName('Width')<0);
  AssertTrue('no Height', Insp.Strings.IndexOfName('Height')<0);
  AssertTrue('no Font colour: the text keeps the system''s', Insp.Strings.IndexOfName('Font colour')<0);
  AssertTrue('no Enabled: a disabled bar looks the same', Insp.Strings.IndexOfName('Enabled')<0);
  Picks:=Insp.ItemProps['Parent'].PickList;
  AssertTrue('a form without a bar', Picks.IndexOf('two')>=0);
  AssertTrue('not a form that has one', Picks.IndexOf('three')<0);
  AssertTrue('not a panel', Picks.IndexOf('p')<0);
  TypeParent('p');
  AssertEquals('a panel is refused', 'form0', S.Parent.Name);
  AssertEquals(1, Problems.Count);
  TypeParent('three');
  AssertEquals('a form that has one is refused', 'form0', S.Parent.Name);
  AssertEquals(2, Problems.Count);
  TypeParent('two');
  AssertEquals('onto the other form', 'two', S.Parent.Name);
  TypeInto(RowOf('Text'),'Ready');
  PressEnter;
  AssertEquals('Ready', S.Text);
end;

// Menus: a form's Menu bar and Popup rows; a popup's Items row and its read-only Parent; an
// item's rows; a control's Popup row offers its own form's popups only, and refuses another's.
procedure TMenuDesignerInspectorTests.TestMenuRows;
var
  P, I, B, F2 : TMdComponent;
  Picks       : TStrings;

  procedure TypePopup(const V : String);
  begin
    Insp.Col:=1;
    Insp.Row:=RowOf('Popup');
    Insp.EditorMode:=True;
    AssertTrue('the Popup row has a list', Insp.Editor is TCustomComboBox);
    TCustomComboBox(Insp.Editor).Text:=V;
    PressEnter;
  end;

begin
  P:=Doc.Add(mdtPopup,Doc.Form0,0,0,'pm');
  Doc.Add(mdtItem,P,0,0,'one');
  I:=Doc.Add(mdtItem,Doc.Form0,0,0,'game');
  B:=Doc.Add(mdtButton,Doc.Form0,10,10,'b');
  F2:=Doc.AddForm('f2');
  Doc.Add(mdtPopup,F2,0,0,'pm2');

  Current:=Doc.Form0;
  Insp.ShowComponent(Doc,Doc.Form0);
  Settle;
  AssertEquals('1 item', Insp.Values['Menu bar']);
  RowOf('Popup');

  Current:=P;
  Insp.ShowComponent(Doc,P);
  Settle;
  AssertEquals('1 item', Insp.Values['Items']);
  AssertEquals('form0', Insp.Values['Parent']);
  AssertTrue('its parent is read only', Insp.ItemProps['Parent'].ReadOnly);
  AssertTrue('no Text', Insp.Strings.IndexOfName('Text')<0);
  AssertTrue('no Left', Insp.Strings.IndexOfName('Left')<0);

  Current:=I;
  Insp.ShowComponent(Doc,I);
  Settle;
  RowOf('Text');
  RowOf('Checked');
  RowOf('Enabled');
  RowOf('Visible');
  AssertTrue('no Colour', Insp.Strings.IndexOfName('Colour')<0);
  AssertTrue('no Tooltip', Insp.Strings.IndexOfName('Tooltip')<0);
  TypeInto(RowOf('Text'),'&Play');
  PressEnter;
  AssertEquals('&Play', I.Text);

  Current:=B;
  Insp.ShowComponent(Doc,B);
  Settle;
  Picks:=Insp.ItemProps['Popup'].PickList;
  AssertTrue('its form''s popup', Picks.IndexOf('pm')>=0);
  AssertTrue('none', Picks.IndexOf('')>=0);
  AssertTrue('not another form''s', Picks.IndexOf('pm2')<0);
  TypePopup('pm2');
  AssertEquals('another form''s is refused', '', B.Popup);
  AssertEquals(1, Problems.Count);
  TypePopup('pm');
  AssertEquals('pm', B.Popup);
  TypePopup('');
  AssertEquals('none again', '', B.Popup);
end;

// The Items dialog, driven as its buttons do: items, a sub-item, a separator, a name that is taken
// refused, OK putting the copies in.
procedure TMenuDesignerInspectorTests.TestItemsDialog;
var
  D       : TMdMenuDialog;
  A, S, X : TMdComponent;
begin
  Doc.Add(mdtButton,Doc.Form0,10,10,'b');
  D:=TMdMenuDialog.CreateFor(Doc,Doc.Form0);
  try
    AssertEquals('an empty bar', 0, D.Tree.Items.Count);
    A:=D.AddItem(False);
    AssertEquals('item1', A.Name);
    S:=D.AddItem(True,'Sub');
    AssertTrue('a sub-item', S.Parent=A);
    D.Select(A);
    X:=D.AddItem(False,'-');
    AssertTrue('a separator at the top level', X.Parent=A.Parent);
    AssertEquals('-', X.Text);
    D.Select(S);
    D.NameEdit.Text:='b';
    AssertFalse('a name taken by a button', D.Check);
    D.NameEdit.Text:='opener';
    D.TextEdit.Text:='&Open';
    D.CheckBox.Checked:=True;
    AssertTrue(D.Check);
    D.Select(X);
    D.MoveSelected(-1);
    AssertEquals('moved up', 0, X.Parent.Children.IndexOf(X));
    AssertEquals('nothing changed before OK', 0, Doc.Form0.ChildCount-1);
    D.Apply;
  finally
    D.Free;
  end;
  AssertEquals('the bar''s items: a separator, then item1', 3, Doc.Form0.ChildCount);
  AssertEquals('-', Doc.Form0.Child(1).Text);
  AssertEquals('item1', Doc.Form0.Child(2).Name);
  AssertEquals('opener', Doc.Form0.Child(2).Child(0).Name);
  AssertEquals('&Open', Doc.Form0.Child(2).Child(0).Text);
  AssertTrue(Doc.Form0.Child(2).Child(0).Checked);
  AssertTrue('the copies belong to the design', Doc.FindName('opener')<>nil);
end;

// Every colour row (the 1.6 properties and the drawing's line and fill) reaches its own colour,
// which the '...' button's colour dialog changes. (Bar colour's button did nothing: the dialog
// had its own list of colour rows, which missed it.)
procedure TMenuDesignerInspectorTests.TestEveryColourRowHasItsColour;
var
  B   : TMdComponent;
  Cnt : Integer;
begin
  B:=Doc.Add(mdtProgress,Doc.Form0,10,10,'bar');
  for Cnt:=Low(MdProps) to High(MdProps) do
    if MdProps[Cnt].Editor=edColor then
      AssertTrue(MdProps[Cnt].Name+' has a colour', ColourField(B,MdProps[Cnt].Name)<>nil);
  AssertTrue('bar colour', ColourField(B,'barcolor')=@B.BarColor);
  AssertTrue('colour', ColourField(B,'color')=@B.Color);
  AssertTrue('font colour', ColourField(B,'fontcolor')=@B.FontColor);
  AssertTrue('line colour', ColourField(B,'linecolor')=@B.LineColor);
  AssertTrue('fill colour', ColourField(B,'fillcolor')=@B.FillColor);
  AssertTrue('the text is not a colour', ColourField(B,'text')=nil);
end;

initialization
  RegisterTest(TMenuDesignerInspectorTests);
end.
