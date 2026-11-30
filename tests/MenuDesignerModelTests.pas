unit MenuDesignerModelTests;

{
  The MENU Designer's type table and document model (tools/EUOMenuDesigner/mdtypes.pas,
  mdmodel.pas; docs/menu-designer.md, sections 3.3 and 3.4): names, containment, radio
  groups, deep copies, and which properties each type has according to EuoMenu16's own table.
}

{$mode delphi}{$H+}

interface

uses
  Classes, SysUtils, fpcunit, testregistry, EuoMenu16, mdtypes, mdmodel;

type
  TMenuDesignerModelTests = class(TTestCase)
  private
    Doc : TMdDocument;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestNewDocumentHasForm0;
    procedure TestUniqueNames;
    procedure TestNameRules;
    procedure TestNamesUniqueAcrossForms;
    procedure TestForm0StaysFirst;
    procedure TestForm0CannotBeRemoved;
    procedure TestRemoveFreesChildren;
    procedure TestContainment;
    procedure TestRadioGroupsByParent;
    procedure TestMovingACheckedRadio;
    procedure TestGroupIsAContainer;
    procedure TestTabsHoldOnlyPages;
    procedure TestStartPageFollowsItsPage;
    procedure TestProgressBar;
    procedure TestStatusBar;
    procedure TestMenus;
    procedure TestCloneIsDeepAndEqual;
    procedure TestPropertiesFromEuoMenu16;
    procedure TestEveryKindHasARow;
    procedure TestTypeByName;
  end;

implementation

procedure TMenuDesignerModelTests.SetUp;
begin
  Doc:=TMdDocument.Create;
end;

procedure TMenuDesignerModelTests.TearDown;
begin
  Doc.Free;
end;

procedure TMenuDesignerModelTests.TestNewDocumentHasForm0;
var
  F0 : TMdComponent;
begin
  AssertEquals(1, Doc.FormCount);
  F0:=Doc.Form0;
  AssertEquals('form0', F0.Name);
  AssertTrue(F0.IsForm0);
  AssertEquals('EUO Menu', F0.Text);
  AssertEquals(100, F0.Left);
  AssertEquals(305, F0.Width);
  AssertEquals(180, F0.Height);
  AssertEquals(-1, F0.Transparency);
  AssertTrue('form0 is shown', F0.Visible);
end;

procedure TMenuDesignerModelTests.TestUniqueNames;
var
  B1, B2 : TMdComponent;
begin
  B1:=Doc.Add(mdtButton,Doc.Form0,10,10);
  B2:=Doc.Add(mdtButton,Doc.Form0,10,40);
  AssertEquals('button1', B1.Name);
  AssertEquals('button2', B2.Name);
  AssertEquals('a new button shows its name', 'button1', B1.Text);
  AssertEquals('form1', Doc.AddForm('').Name);
end;

procedure TMenuDesignerModelTests.TestNameRules;
var
  B : TMdComponent;
begin
  B:=Doc.Add(mdtButton,Doc.Form0,0,0,'ok');
  AssertEquals('', Doc.NameProblem('cancel',nil));
  AssertEquals('its own name is fine', '', Doc.NameProblem('OK',B));
  AssertTrue('empty', Doc.NameProblem('',nil)<>'');
  AssertTrue('two words', Doc.NameProblem('my button',nil)<>'');
  AssertTrue('a comment', Doc.NameProblem(';x',nil)<>'');
  AssertTrue('a variable', Doc.NameProblem('%x',nil)<>'');
  AssertTrue('a system variable', Doc.NameProblem('#true',nil)<>'');
  AssertTrue('a glue operator', Doc.NameProblem('.',nil)<>'');
  AssertTrue('form0 is reserved', Doc.NameProblem('form0',nil)<>'');
  AssertEquals('form0 may keep its name', '', Doc.NameProblem('form0',Doc.Form0));
  AssertEquals('"%" alone is not a variable', '', Doc.NameProblem('%',nil));
end;

procedure TMenuDesignerModelTests.TestNamesUniqueAcrossForms;
var
  F : TMdComponent;
begin
  Doc.Add(mdtButton,Doc.Form0,0,0,'ok');
  F:=Doc.AddForm('opts');
  AssertTrue('a name of another form''s control', Doc.NameProblem('ok',nil)<>'');
  AssertTrue('case does not matter', Doc.NameProblem('OK',nil)<>'');
  AssertTrue('a form''s name', Doc.NameProblem('opts',nil)<>'');
  AssertEquals('button1 is free', 'button1', Doc.Add(mdtButton,F,0,0).Name);
  AssertTrue('names are found in every form', Doc.FindName('button1')<>nil);
end;

procedure TMenuDesignerModelTests.TestForm0StaysFirst;
var
  A, B : TMdComponent;
begin
  A:=Doc.AddForm('a');
  B:=Doc.AddForm('b');
  Doc.MoveForm(B,0);
  AssertTrue(Doc.Form(0).IsForm0);
  AssertTrue(Doc.Form(1)=B);
  AssertTrue(Doc.Form(2)=A);
  Doc.MoveForm(Doc.Form0,2);
  AssertTrue(Doc.Form(0).IsForm0);
  AssertFalse('a new form starts hidden, as in 1.6', A.Visible);
end;

procedure TMenuDesignerModelTests.TestForm0CannotBeRemoved;
begin
  Doc.Remove(Doc.Form0);
  AssertEquals(1, Doc.FormCount);
  AssertEquals('form0', Doc.Form0.Name);
end;

procedure TMenuDesignerModelTests.TestRemoveFreesChildren;
var
  F, P : TMdComponent;
begin
  F:=Doc.AddForm('opts');
  P:=Doc.Add(mdtPanel,F,0,0,'box');
  Doc.Add(mdtCheck,P,5,5,'loot');
  Doc.Remove(F);
  AssertEquals(1, Doc.FormCount);
  AssertTrue(Doc.FindName('loot')=nil);
  AssertTrue(Doc.FindName('box')=nil);
end;

procedure TMenuDesignerModelTests.TestContainment;
var
  P1, P2, B : TMdComponent;
begin
  P1:=Doc.Add(mdtPanel,Doc.Form0,0,0,'p1');
  P2:=Doc.Add(mdtPanel,P1,0,0,'p2');
  B:=Doc.Add(mdtButton,Doc.Form0,0,0,'b');
  AssertTrue('into a panel', Doc.CanMoveTo(B,P2));
  AssertFalse('into a button', Doc.CanMoveTo(P2,B));
  AssertFalse('into itself', Doc.CanMoveTo(P1,P1));
  AssertFalse('into its own child', Doc.CanMoveTo(P1,P2));
  AssertFalse('a form goes nowhere', Doc.CanMoveTo(Doc.Form0,P1));
  Doc.MoveTo(B,P2);
  AssertTrue(B.Parent=P2);
  AssertEquals(0, Doc.Form0.Children.IndexOf(P1));
  AssertEquals(1, Doc.Form0.ChildCount);
  AssertTrue(B.FormOf=Doc.Form0);
end;

procedure TMenuDesignerModelTests.TestRadioGroupsByParent;
var
  P, R1, R2, R3 : TMdComponent;
begin
  R1:=Doc.Add(mdtRadio,Doc.Form0,0,0,'r1');
  R2:=Doc.Add(mdtRadio,Doc.Form0,0,20,'r2');
  P:=Doc.Add(mdtPanel,Doc.Form0,0,50,'p');
  R3:=Doc.Add(mdtRadio,P,0,0,'r3');
  Doc.SetChecked(R1,True);
  Doc.SetChecked(R3,True);
  Doc.SetChecked(R2,True);
  AssertFalse('same parent: unchecked', R1.Checked);
  AssertTrue(R2.Checked);
  AssertTrue('another parent: kept', R3.Checked);
end;

procedure TMenuDesignerModelTests.TestMovingACheckedRadio;
var
  P, R1, R2 : TMdComponent;
begin
  R1:=Doc.Add(mdtRadio,Doc.Form0,0,0,'r1');
  P:=Doc.Add(mdtPanel,Doc.Form0,0,50,'p');
  R2:=Doc.Add(mdtRadio,P,0,0,'r2');
  Doc.SetChecked(R1,True);
  Doc.SetChecked(R2,True);
  Doc.MoveTo(R1,P);
  AssertTrue(R1.Checked);
  AssertFalse(R2.Checked);
end;

// A group box holds components as a panel does, and gets its name as its caption.
procedure TMenuDesignerModelTests.TestGroupIsAContainer;
var
  G, H, B, R1, R2, R3 : TMdComponent;
begin
  G:=Doc.Add(mdtGroup,Doc.Form0,10,10,'g');
  AssertTrue(G.IsContainer);
  AssertEquals('its name as its caption', 'g', G.Text);
  AssertEquals('Reforged only', True, G.Row.Reforged);
  H:=Doc.Add(mdtGroup,G,5,5,'h');
  B:=Doc.Add(mdtButton,Doc.Form0,0,100,'b');
  AssertTrue('into a group box', Doc.CanMoveTo(B,G));
  AssertTrue('into one inside another', Doc.CanMoveTo(B,H));
  AssertFalse('not into its own child', Doc.CanMoveTo(G,H));
  AssertFalse('nor into a button', Doc.CanMoveTo(G,B));
  Doc.MoveTo(B,H);
  AssertTrue(B.Parent=H);
  AssertTrue(B.FormOf=Doc.Form0);
  R1:=Doc.Add(mdtRadio,G,0,40,'r1');
  R2:=Doc.Add(mdtRadio,H,0,40,'r2');
  R3:=Doc.Add(mdtRadio,G,0,60,'r3');
  Doc.SetChecked(R1,True);
  Doc.SetChecked(R2,True);
  AssertTrue('another box: kept', R1.Checked);
  Doc.SetChecked(R3,True);
  AssertFalse('the same box: unchecked', R1.Checked);
  AssertTrue(R2.Checked);
end;

// A tab control holds only pages, a page goes only into a tab control; the page shown and the
// page the script starts on are kept by a clone (undo).
procedure TMenuDesignerModelTests.TestTabsHoldOnlyPages;
var
  T, U, P1, P2, B, Pan : TMdComponent;
  D                    : TMdDocument;
begin
  T:=Doc.Add(mdtTabs,Doc.Form0,10,10,'t');
  P1:=Doc.Add(mdtPage,T,30,40,'p1');
  P2:=Doc.Add(mdtPage,T,0,0,'p2');
  U:=Doc.Add(mdtTabs,Doc.Form0,10,200,'u');
  B:=Doc.Add(mdtButton,Doc.Form0,0,0,'b');
  Pan:=Doc.Add(mdtPanel,Doc.Form0,0,0,'pan');
  AssertTrue(T.IsContainer);
  AssertEquals('a page has no position', 0, P1.Left);
  AssertEquals('a page has no position', 0, P1.Top);
  AssertEquals('its name as its caption', 'p1', P1.Text);
  AssertEquals('first page', 1, P1.PageNumber);
  AssertEquals('second page', 2, P2.PageNumber);
  AssertFalse('a button not into a tab control', Doc.CanMoveTo(B,T));
  AssertTrue('a button onto a page', Doc.CanMoveTo(B,P1));
  AssertFalse('a page not into a form', Doc.CanMoveTo(P1,Doc.Form0));
  AssertFalse('nor into a panel', Doc.CanMoveTo(P1,Pan));
  AssertFalse('nor into another page', Doc.CanMoveTo(P1,P2));
  AssertTrue('into another tab control', Doc.CanMoveTo(P1,U));
  AssertTrue('a tab control onto a page', Doc.CanMoveTo(U,P1));
  AssertTrue('shown: page 1', T.Shown=P1);
  T.ShownPage:=5;
  AssertTrue('shown: kept in range', T.Shown=P2);
  AssertTrue('no pages: nothing shown', U.Shown=nil);
  T.ActivePage:=2;
  T.TabPosition:=3;
  T.ShownPage:=2;
  D:=Doc.Clone;
  try
    AssertEquals('the start page cloned', 2, D.FindName('t').ActivePage);
    AssertEquals('the tab side cloned', 3, D.FindName('t').TabPosition);
    AssertEquals('the page shown cloned', 2, D.FindName('t').ShownPage);
  finally
    D.Free;
  end;
end;

// The page the script starts on and the page the canvas shows are pages, not numbers: reordering
// the pages, deleting one or moving one to another tab control keeps them on the same page. The
// page picked in the inspector's Page row must stay the one the script starts on (it was the page
// at the old number after a reorder, hand check 2026-11-29).
procedure TMenuDesignerModelTests.TestStartPageFollowsItsPage;
var
  T, U, P1, P2, P3 : TMdComponent;
begin
  T:=Doc.Add(mdtTabs,Doc.Form0,10,10,'t');
  P1:=Doc.Add(mdtPage,T,0,0,'p1');
  P2:=Doc.Add(mdtPage,T,0,0,'p2');
  P3:=Doc.Add(mdtPage,T,0,0,'p3');
  U:=Doc.Add(mdtTabs,Doc.Form0,10,200,'u');
  T.ActivePage:=2;   // p2
  T.ShownPage:=3;    // p3
  Doc.MoveTo(P3,T,0);   // p3 p1 p2
  AssertEquals('the start page is still p2, now the third', 3, T.ActivePage);
  AssertEquals('the page shown is still p3, now the first', 1, T.ShownPage);
  Doc.Remove(P1);       // p3 p2
  AssertEquals('p1 deleted: p2 is the second', 2, T.ActivePage);
  AssertEquals('p3 still first', 1, T.ShownPage);
  Doc.MoveTo(P2,U);     // t: p3; u: p2
  AssertEquals('the start page left: the one left is it', 1, T.ActivePage);
  AssertTrue(T.Shown=P3);
  AssertEquals('u starts on its only page', 1, U.ActivePage);
  AssertTrue(U.Shown=P2);
end;

// A progress bar: 0 to 100 at 0, the system's bar colour, blocks; its values cloned (undo).
procedure TMenuDesignerModelTests.TestProgressBar;
var
  B : TMdComponent;
  D : TMdDocument;
begin
  B:=Doc.Add(mdtProgress,Doc.Form0,10,10,'');
  AssertEquals('progress1', B.Name);
  AssertEquals(0, B.BarMin);
  AssertEquals(100, B.BarMax);
  AssertEquals(0, B.BarPos);
  AssertEquals(MdDefBarColor, B.BarColor);
  AssertFalse(B.Smooth);
  AssertFalse('not a container', B.IsContainer);
  AssertTrue(MdTypeHasProp(mdtProgress,'position'));
  AssertTrue(MdTypeHasProp(mdtProgress,'color'));
  AssertFalse('no text', MdTypeHasProp(mdtProgress,'text'));
  AssertFalse('no font', MdTypeHasProp(mdtProgress,'fontname'));
  B.BarMin:=10;
  B.BarMax:=50;
  B.BarPos:=20;
  B.BarColor:=255;
  B.Smooth:=True;
  D:=Doc.Clone;
  try
    AssertEquals('cloned', DumpComponent(B), DumpComponent(D.FindName('progress1')));
  finally
    D.Free;
  end;
end;

// A status bar: its text, no position or size, only onto a form, one per form.
procedure TMenuDesignerModelTests.TestStatusBar;
var
  S, P, F2 : TMdComponent;
begin
  S:=Doc.Add(mdtStatus,Doc.Form0,40,50,'');
  AssertEquals('status1', S.Name);
  AssertEquals('its text, as created', 'status1', S.Text);
  AssertEquals('no position', 0, S.Left);
  AssertEquals(0, S.Top);
  AssertFalse('not a container', S.IsContainer);
  AssertTrue('fixed: never dragged', MdFixed(S.Row));
  AssertTrue(Doc.Form0.StatusBar=S);
  AssertFalse('no position row', MdTypeHasProp(mdtStatus,'left'));
  AssertFalse('no size row', MdTypeHasProp(mdtStatus,'height'));
  AssertFalse('no font colour', MdTypeHasProp(mdtStatus,'fontcolor'));
  AssertFalse('no enabled', MdTypeHasProp(mdtStatus,'enabled'));
  AssertTrue(MdTypeHasProp(mdtStatus,'text'));
  AssertTrue(MdTypeHasProp(mdtStatus,'fontname'));
  AssertTrue(MdTypeHasProp(mdtStatus,'color'));

  P:=Doc.Add(mdtPanel,Doc.Form0,0,0,'p');
  F2:=Doc.AddForm('f2');
  AssertFalse('not into a panel', Doc.CanMoveTo(S,P));
  AssertTrue('onto a form without one', Doc.CanMoveTo(S,F2));
  AssertTrue('its own form is fine', Doc.CanMoveTo(S,Doc.Form0));
  Doc.Add(mdtStatus,F2,0,0,'s2');
  AssertFalse('not onto a form that has one', Doc.CanMoveTo(S,F2));
end;

// Menus: a popup is a child of its form, items of their form (its bar), popup or item; they never
// move (the Items dialog edits them); a control names a popup, and the name follows a rename and
// goes with the popup; clones keep it.
procedure TMenuDesignerModelTests.TestMenus;
var
  P, I, Sub, B, F2 : TMdComponent;
  D                : TMdDocument;
  L                : TStringList;
begin
  P:=Doc.Add(mdtPopup,Doc.Form0,30,40,'');
  AssertEquals('popup1', P.Name);
  AssertEquals('no position', 0, P.Left);
  AssertTrue('not on the canvas', P.Row.NonVisual and MdFixed(P.Row));
  I:=Doc.Add(mdtItem,Doc.Form0,0,0,'');
  AssertEquals('item1', I.Name);
  AssertEquals('its text, as created', 'item1', I.Text);
  Sub:=Doc.Add(mdtItem,I,0,0,'sub');
  AssertTrue(Sub.Parent=I);
  B:=Doc.Add(mdtButton,Doc.Form0,10,10,'b');
  F2:=Doc.AddForm('f2');
  AssertFalse('a popup never moves', Doc.CanMoveTo(P,F2));
  AssertFalse('an item never moves', Doc.CanMoveTo(I,F2));
  AssertFalse('nothing goes into an item', Doc.CanMoveTo(B,I));
  AssertTrue('every control can name a popup', MdTypeHasProp(mdtButton,'popup'));
  AssertTrue('a form too', MdTypeHasProp(mdtForm,'popup'));
  AssertFalse('an item has no position', MdTypeHasProp(mdtItem,'left'));
  AssertFalse('nor a colour', MdTypeHasProp(mdtItem,'color'));
  AssertTrue(MdTypeHasProp(mdtItem,'checked'));
  AssertFalse('a popup has no text', MdTypeHasProp(mdtPopup,'text'));
  L:=TStringList.Create;
  try
    Doc.PopupsOf(Doc.Form0,L);
    AssertEquals('popup1', L.CommaText);
    Doc.PopupsOf(F2,L);
    AssertEquals('', L.CommaText);
  finally
    L.Free;
  end;
  B.Popup:='popup1';
  Doc.Form0.Popup:='popup1';
  D:=Doc.Clone;
  try
    AssertEquals('cloned', DumpComponent(B), DumpComponent(D.FindName('b')));
    AssertTrue('the dump has it', Pos('popup="popup1"',DumpComponent(B))>0);
  finally
    D.Free;
  end;
  Doc.RenameRefs('popup1','pm');
  AssertEquals('a rename follows', 'pm', B.Popup);
  P.Name:='pm';
  Doc.Remove(P);
  AssertEquals('a removed popup leaves the control', '', B.Popup);
  AssertEquals('and the form', '', Doc.Form0.Popup);
end;

procedure TMenuDesignerModelTests.TestCloneIsDeepAndEqual;
var
  Dup  : TMdDocument;
  C    : TMdComponent;
  Op   : TMdDrawOp;
begin
  C:=Doc.Add(mdtCombo,Doc.Form0,5,5,'bag');
  C.Items.Add('Backpack');
  C.Selected:=1;
  C:=Doc.Add(mdtImage,Doc.AddForm('pic'),0,0,'img');
  Op:=Default(TMdDrawOp);
  Op.Kind:=dkLine;
  Op.X2:=10;
  Op.PenWidth:=1;
  C.AddOp(Op);
  Dup:=Doc.Clone;
  try
    AssertEquals(Doc.Dump, Dup.Dump);
    Dup.FindName('bag').Items.Add('Bank');
    Dup.FindName('img').Ops[0].X2:=20;
    AssertEquals('the copy owns its items', 1, Doc.FindName('bag').Items.Count);
    AssertEquals('the copy owns its drawing', 10, Doc.FindName('img').Ops[0].X2);
    AssertTrue(Dup.FindName('img').Parent=Dup.Form(1));
  finally
    Dup.Free;
  end;
end;

procedure TMenuDesignerModelTests.TestPropertiesFromEuoMenu16;
begin
  AssertTrue(MdTypeHasProp(mdtEdit,'text'));
  AssertTrue(MdTypeHasProp(mdtMemo,'fontname'));
  AssertTrue(MdTypeHasProp(mdtForm,'text'));
  AssertTrue(MdTypeHasProp(mdtForm,'width'));
  AssertFalse('forms have no parent', MdTypeHasProp(mdtForm,'parent'));
  AssertFalse('images have no colour', MdTypeHasProp(mdtImage,'color'));
  AssertFalse('shapes are images', MdTypeHasProp(mdtShape,'color'));
  AssertFalse(MdTypeHasProp(mdtPanel,'fontname'));
  AssertTrue(MdTypeHasProp(mdtRadio,'checked'));
  AssertFalse(MdTypeHasProp(mdtButton,'checked'));
  AssertFalse(MdTypeHasProp(mdtCombo,'text'));
  AssertTrue('a memo has scroll bars', MdTypeHasProp(mdtMemo,'scrollbars'));
  AssertTrue('a memo wraps', MdTypeHasProp(mdtMemo,'wordwrap'));
  AssertFalse('an edit has no scroll bars', MdTypeHasProp(mdtEdit,'scrollbars'));
  AssertFalse('an edit does not wrap', MdTypeHasProp(mdtEdit,'wordwrap'));
  AssertFalse('a form does not wrap', MdTypeHasProp(mdtForm,'wordwrap'));
  AssertTrue('a group box has a caption', MdTypeHasProp(mdtGroup,'text'));
  AssertTrue('in a font', MdTypeHasProp(mdtGroup,'fontname'));
  AssertTrue('and a colour', MdTypeHasProp(mdtGroup,'color'));
  AssertTrue(MdTypeHasProp(mdtGroup,'fontcolor'));
  AssertTrue(MdTypeHasProp(mdtGroup,'parent'));
  AssertFalse('no alignment', MdTypeHasProp(mdtGroup,'alignment'));
  AssertFalse(MdTypeHasProp(mdtGroup,'checked'));
  AssertFalse(MdTypeHasProp(mdtGroup,'scrollbars'));
end;

// Every property in EuoMenu16's table has a row in the designer's, and every MT_* kind but
// the defaults object has a type row.
procedure TMenuDesignerModelTests.TestEveryKindHasARow;
var
  Cnt   : Integer;
  Name  : String;
  PType : Integer;
  Mask  : Integer;
  Kinds : Integer;
  T     : TMdType;
begin
  for Cnt:=0 to Menu16PropCount-1 do
  begin
    Menu16PropRow(Cnt,Name,PType,Mask);
    AssertTrue(Name+' has a row', MdPropIndex(Name)>=0);
  end;
  Kinds:=0;
  for T:=Low(TMdType) to High(TMdType) do
    Kinds:=Kinds or MdTypeRows[T].Kind;
  AssertEquals('every control kind', MT_FORM or MT_PANEL or MT_TEXT or MT_BUTTON or MT_EDIT or
    MT_CHECK or MT_RADIO or MT_COMBO or MT_LIST or MT_IMAGE or MT_MEMO or MT_GROUP or MT_TABS or MT_PAGE or MT_PROGRESS or
    MT_STATUS or MT_POPUP or MT_ITEM, Kinds);
end;

procedure TMenuDesignerModelTests.TestTypeByName;
var
  T : TMdType;
begin
  AssertTrue(MdTypeByName('Shape',T));
  AssertTrue(T=mdtShape);
  AssertFalse(MdTypeByName('slider',T));
end;

initialization
  RegisterTest(TMenuDesignerModelTests);
end.
