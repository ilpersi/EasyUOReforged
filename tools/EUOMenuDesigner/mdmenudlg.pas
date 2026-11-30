unit mdmenudlg;

{
  Port addition: the MENU Designer's Items dialog (docs/menu-designer.md), for a form's menu bar or
  a popup: a tree of their items with their sub-items, and an item's Name, Text, Checked and Enabled.
  It edits copies: OK checks the names (one registry for the whole design, as in 1.6), then puts the
  copies in place of the owner's items as one step of the history (BeforeApply, then Apply). A
  separator is an item whose text is "-", as for "menu item". Built in code, with no .lfm; the
  methods behind its buttons are public, so that the tests drive it without showing it.
}

{$mode delphi}{$H+}

interface
uses
  Classes, SysUtils, Controls, Forms, StdCtrls, ExtCtrls, ComCtrls, mdtypes, mdmodel;

type
  TMdMenuDialog = class(TForm)
  private
    FDoc      : TMdDocument;
    FOwner    : TMdComponent;
    Work      : TMdComponent;   // a stand-in for the owner, holding the copies
    Updating  : Boolean;
    procedure FillTree;
    procedure AddNodes(Parent : TTreeNode; C : TMdComponent);
    procedure NodeChange(Sender : TObject; Node : TTreeNode);
    procedure FieldChange(Sender : TObject);
    procedure ButtonClick(Sender : TObject);
    procedure OKClick(Sender : TObject);
    function  NewName : String;
    function  NameUsed(const Name : String; Except_ : TMdComponent) : Boolean;
    procedure Collect(C : TMdComponent; List : TList);
  public
    Tree      : TTreeView;
    NameEdit  : TEdit;
    TextEdit  : TEdit;
    CheckBox  : TCheckBox;
    EnableBox : TCheckBox;
    Problem   : String;     // why OK was refused, or ''
    constructor CreateFor(ADoc : TMdDocument; AOwner : TMdComponent); reintroduce;
    destructor  Destroy; override;
    function  Selected : TMdComponent;
    procedure Select(C : TMdComponent);
    function  AddItem(Sub : Boolean; const Text : String = '') : TMdComponent;
    procedure DeleteSelected;
    procedure MoveSelected(Delta : Integer);
    function  Check : Boolean;   // the names are fine (Problem says why not)
    procedure Apply;             // the copies in place of the owner's items
  end;

// The dialog for Owner's items; True when OK put them in (after BeforeApply(Sender)).
function EditMenuItems(Doc : TMdDocument; Owner : TMdComponent; BeforeApply : TNotifyEvent;
  Sender : TObject) : Boolean;

implementation

uses
  Math, Dialogs;

const
  TagItem = 1;  TagSub = 2;  TagSep = 3;  TagDelete = 4;  TagUp = 5;  TagDown = 6;

// C and its sub-items as copies under NewParent.
function CopyItem(C, NewParent : TMdComponent) : TMdComponent;
var
  Cnt : Integer;
begin
  Result:=TMdComponent.Create(C.TypeId);
  Result.Name:=C.Name;
  Result.AssignValues(C);
  Result.Parent:=NewParent;
  NewParent.Children.Add(Result);
  for Cnt:=0 to C.ChildCount-1 do
    CopyItem(C.Child(Cnt),Result);
end;

constructor TMdMenuDialog.CreateFor(ADoc : TMdDocument; AOwner : TMdComponent);
var
  Cnt   : Integer;
  Right : TPanel;
  Btns  : TPanel;
  Bottom: TPanel;
  L     : TLabel;
  B     : TButton;
  Y     : Integer;

  function Button(const Cap : String; ATag : Integer) : TButton;
  begin
    Result:=TButton.Create(Self);
    Result.Parent:=Btns;
    Result.Caption:=Cap;
    Result.Tag:=ATag;
    Result.SetBounds(4,Y,112,26);
    Result.OnClick:=ButtonClick;
    Inc(Y,30);
  end;

  function Field(const Cap : String) : TEdit;
  begin
    L:=TLabel.Create(Self);
    L.Parent:=Right;
    L.Caption:=Cap;
    L.SetBounds(8,Y,200,18);
    Inc(Y,18);
    Result:=TEdit.Create(Self);
    Result.Parent:=Right;
    Result.SetBounds(8,Y,200,24);
    Result.OnChange:=FieldChange;
    Inc(Y,32);
  end;

begin
  inherited CreateNew(nil);
  FDoc:=ADoc;
  FOwner:=AOwner;
  Work:=TMdComponent.Create(AOwner.TypeId);
  Work.Name:=AOwner.Name;
  for Cnt:=0 to AOwner.ChildCount-1 do
    if AOwner.Child(Cnt).TypeId=mdtItem then CopyItem(AOwner.Child(Cnt),Work);

  if AOwner.IsForm then Caption:='Menu bar of '+AOwner.Name
  else Caption:='Items of '+AOwner.Name;
  Position:=poScreenCenter;
  Width:=560;
  Height:=380;

  Bottom:=TPanel.Create(Self);
  Bottom.Parent:=Self;
  Bottom.Align:=alBottom;
  Bottom.Height:=40;
  Bottom.BevelOuter:=bvNone;
  B:=TButton.Create(Self);
  B.Parent:=Bottom;
  B.Caption:='Cancel';
  B.ModalResult:=mrCancel;
  B.Cancel:=True;
  B.SetBounds(0,8,80,26);
  B.AnchorSideRight.Control:=Bottom;
  B.AnchorSideRight.Side:=asrRight;
  B.BorderSpacing.Right:=8;
  B.Anchors:=[akTop,akRight];
  L:=nil;
  with TButton.Create(Self) do
  begin
    Parent:=Bottom;
    Caption:='OK';
    Default:=True;
    SetBounds(0,8,80,26);
    AnchorSideRight.Control:=B;
    AnchorSideRight.Side:=asrLeft;
    BorderSpacing.Right:=6;
    Anchors:=[akTop,akRight];
    OnClick:=OKClick;
  end;

  Right:=TPanel.Create(Self);
  Right.Parent:=Self;
  Right.Align:=alRight;
  Right.Width:=220;
  Right.BevelOuter:=bvNone;
  Y:=8;
  NameEdit:=Field('Name');
  TextEdit:=Field('Text ("-": a separator; "&&" before a letter: its Alt key)');
  CheckBox:=TCheckBox.Create(Self);
  CheckBox.Parent:=Right;
  CheckBox.Caption:='Checked';
  CheckBox.SetBounds(8,Y,200,22);
  CheckBox.OnClick:=FieldChange;
  Inc(Y,26);
  EnableBox:=TCheckBox.Create(Self);
  EnableBox.Parent:=Right;
  EnableBox.Caption:='Enabled';
  EnableBox.SetBounds(8,Y,200,22);
  EnableBox.OnClick:=FieldChange;

  Btns:=TPanel.Create(Self);
  Btns.Parent:=Self;
  Btns.Align:=alRight;
  Btns.Width:=120;
  Btns.BevelOuter:=bvNone;
  Y:=8;
  Button('Add item',TagItem);
  Button('Add sub-item',TagSub);
  Button('Add separator',TagSep);
  Button('Delete',TagDelete);
  Button('Up',TagUp);
  Button('Down',TagDown);

  Tree:=TTreeView.Create(Self);
  Tree.Parent:=Self;
  Tree.Align:=alClient;
  Tree.ReadOnly:=True;
  Tree.HideSelection:=False;
  Tree.OnChange:=NodeChange;
  FillTree;
  if Tree.Items.Count>0 then Tree.Selected:=Tree.Items.GetFirstNode;
  NodeChange(Tree,Tree.Selected);
end;

destructor TMdMenuDialog.Destroy;
begin
  Work.Free;
  inherited Destroy;
end;

procedure TMdMenuDialog.AddNodes(Parent : TTreeNode; C : TMdComponent);
var
  Cnt : Integer;
  N   : TTreeNode;
begin
  for Cnt:=0 to C.ChildCount-1 do
  begin
    N:=Tree.Items.AddChildObject(Parent,C.Child(Cnt).Name+'   '+C.Child(Cnt).Text,C.Child(Cnt));
    AddNodes(N,C.Child(Cnt));
  end;
end;

procedure TMdMenuDialog.FillTree;
var
  Keep : TMdComponent;
  N    : TTreeNode;
begin
  Keep:=Selected;
  Updating:=True;
  try
    Tree.Items.BeginUpdate;
    try
      Tree.Items.Clear;
      AddNodes(nil,Work);
      Tree.FullExpand;
    finally
      Tree.Items.EndUpdate;
    end;
    if Keep<>nil then
    begin
      N:=Tree.Items.GetFirstNode;
      while (N<>nil) and (N.Data<>Pointer(Keep)) do N:=N.GetNext;
      Tree.Selected:=N;
    end;
  finally
    Updating:=False;
  end;
end;

function TMdMenuDialog.Selected : TMdComponent;
begin
  if (Tree<>nil) and (Tree.Selected<>nil) then Result:=TMdComponent(Tree.Selected.Data)
  else Result:=nil;
end;

procedure TMdMenuDialog.Select(C : TMdComponent);
var
  N : TTreeNode;
begin
  N:=Tree.Items.GetFirstNode;
  while (N<>nil) and (N.Data<>Pointer(C)) do N:=N.GetNext;
  Tree.Selected:=N;
  NodeChange(Tree,N);
end;

// The fields show the item selected; with none they are off.
procedure TMdMenuDialog.NodeChange(Sender : TObject; Node : TTreeNode);
var
  C : TMdComponent;
begin
  if Updating then Exit;
  C:=Selected;
  Updating:=True;
  try
    NameEdit.Enabled:=C<>nil;
    TextEdit.Enabled:=C<>nil;
    CheckBox.Enabled:=C<>nil;
    EnableBox.Enabled:=C<>nil;
    if C=nil then
    begin
      NameEdit.Text:='';
      TextEdit.Text:='';
      CheckBox.Checked:=False;
      EnableBox.Checked:=False;
      Exit;
    end;
    NameEdit.Text:=C.Name;
    TextEdit.Text:=C.Text;
    CheckBox.Checked:=C.Checked;
    EnableBox.Checked:=C.Enabled;
  finally
    Updating:=False;
  end;
end;

// What is typed goes into the copy at once; the names are checked on OK.
procedure TMdMenuDialog.FieldChange(Sender : TObject);
var
  C : TMdComponent;
begin
  if Updating then Exit;
  C:=Selected;
  if C=nil then Exit;
  C.Name:=LowerCase(Trim(NameEdit.Text));
  C.Text:=TextEdit.Text;
  C.Checked:=CheckBox.Checked;
  C.Enabled:=EnableBox.Checked;
  Tree.Selected.Text:=C.Name+'   '+C.Text;
end;

procedure TMdMenuDialog.Collect(C : TMdComponent; List : TList);
var
  Cnt : Integer;
begin
  for Cnt:=0 to C.ChildCount-1 do
  begin
    List.Add(C.Child(Cnt));
    Collect(C.Child(Cnt),List);
  end;
end;

// Name is taken: by a copy here other than Except_, or in the design by anything but the owner's
// own items (which the copies replace).
function TMdMenuDialog.NameUsed(const Name : String; Except_ : TMdComponent) : Boolean;
var
  L     : TList;
  Cnt   : Integer;
  Other : TMdComponent;
begin
  Result:=False;
  L:=TList.Create;
  try
    Collect(Work,L);
    for Cnt:=0 to L.Count-1 do
      if (L[Cnt]<>Pointer(Except_)) and SameText(TMdComponent(L[Cnt]).Name,Name) then Exit(True);
  finally
    L.Free;
  end;
  Other:=FDoc.FindName(Name);
  if Other=nil then Exit;
  while (Other<>nil) and (Other<>FOwner) do Other:=Other.Parent;
  Result:=(Other=nil) or (FDoc.FindName(Name).TypeId<>mdtItem);
end;

function TMdMenuDialog.NewName : String;
var
  Nr : Integer;
begin
  Nr:=1;
  repeat
    Result:='item'+IntToStr(Nr);
    Inc(Nr);
  until not NameUsed(Result,nil);
end;

// A new item at the end of the owner (with the selected item's level), or (Sub) at the end of the
// selected item.
function TMdMenuDialog.AddItem(Sub : Boolean; const Text : String) : TMdComponent;
var
  Into : TMdComponent;
begin
  Into:=Work;
  if (Selected<>nil) then
    if Sub then Into:=Selected else Into:=Selected.Parent;
  Result:=TMdComponent.Create(mdtItem);
  Result.Name:=NewName;
  if Text<>'' then Result.Text:=Text else Result.Text:=Result.Name;
  Result.Parent:=Into;
  Into.Children.Add(Result);
  FillTree;
  Select(Result);
end;

procedure TMdMenuDialog.DeleteSelected;
var
  C : TMdComponent;
  P : TMdComponent;
  I : Integer;
begin
  C:=Selected;
  if C=nil then Exit;
  P:=C.Parent;
  I:=P.Children.IndexOf(C);
  P.Children.Remove(C);
  C.Free;
  FillTree;
  if P.ChildCount>0 then Select(P.Child(Min(I,P.ChildCount-1)))
  else if P<>Work then Select(P)
  else NodeChange(Tree,nil);
end;

procedure TMdMenuDialog.MoveSelected(Delta : Integer);
var
  C : TMdComponent;
  I : Integer;
begin
  C:=Selected;
  if C=nil then Exit;
  I:=C.Parent.Children.IndexOf(C);
  if (I+Delta<0) or (I+Delta>=C.Parent.ChildCount) then Exit;
  C.Parent.Children.Move(I,I+Delta);
  FillTree;
  Select(C);
end;

function TMdMenuDialog.Check : Boolean;
var
  L   : TList;
  Cnt : Integer;
  C   : TMdComponent;
begin
  Problem:='';
  L:=TList.Create;
  try
    Collect(Work,L);
    for Cnt:=0 to L.Count-1 do
    begin
      C:=TMdComponent(L[Cnt]);
      if NameUsed(C.Name,C) then
        Problem:='"'+C.Name+'" is already the name of something else in the design.'
      else   // the rest of the rules; a name only an item being replaced has is not taken
        Problem:=FDoc.NameProblem(C.Name,FDoc.FindName(C.Name));
      if Problem<>'' then
      begin
        Select(C);
        Exit(False);
      end;
    end;
  finally
    L.Free;
  end;
  Result:=True;
end;

procedure TMdMenuDialog.Apply;
var
  Cnt : Integer;
  C   : TMdComponent;
begin
  for Cnt:=FOwner.ChildCount-1 downto 0 do
    if FOwner.Child(Cnt).TypeId=mdtItem then
    begin
      C:=FOwner.Child(Cnt);
      FOwner.Children.Delete(Cnt);
      C.Free;
    end;
  for Cnt:=0 to Work.ChildCount-1 do
    CopyItem(Work.Child(Cnt),FOwner);
end;

procedure TMdMenuDialog.ButtonClick(Sender : TObject);
begin
  case TButton(Sender).Tag of
    TagItem:   AddItem(False);
    TagSub:    if Selected<>nil then AddItem(True);
    TagSep:    AddItem(False,'-');
    TagDelete: DeleteSelected;
    TagUp:     MoveSelected(-1);
    TagDown:   MoveSelected(1);
  end;
end;

procedure TMdMenuDialog.OKClick(Sender : TObject);
begin
  if Check then ModalResult:=mrOK
  else MessageDlg(Problem,mtWarning,[mbOK],0);
end;

function EditMenuItems(Doc : TMdDocument; Owner : TMdComponent; BeforeApply : TNotifyEvent;
  Sender : TObject) : Boolean;
var
  D : TMdMenuDialog;
begin
  D:=TMdMenuDialog.CreateFor(Doc,Owner);
  try
    Result:=D.ShowModal=mrOK;
    if not Result then Exit;
    if Assigned(BeforeApply) then BeforeApply(Sender);
    D.Apply;
  finally
    D.Free;
  end;
end;

end.
