unit mdfontdlg;

{
  Port addition: the MENU Designer's font dialog, Windows' own through LCL's TFontDialog. For a
  control whose text colour cannot be set (a tab control's captions and a status bar's text keep the
  system's colour, so they have no "fontcolor"), the dialog's colour list and its label are hidden.
  Windows has no flag for that alone (CF_EFFECTS shows underline, strike-out and the colour
  together), so a CBT hook on this thread, set only while the dialog runs, hides the two when the
  dialog is activated, before it is drawn.
}

{$mode delphi}{$H+}

interface
uses
  Graphics;

const
  FontDlgColourList  = $473;   // cmb4 in Windows' font dialog (dlgs.h)
  FontDlgColourLabel = $443;   // stc4, its label

// Font into Windows' font dialog and, when it is closed with OK, back; False on Cancel. Without
// WithColour the dialog offers no colour, and Font.Color comes back as it went in.
function PickFont(Font : TFont; WithColour : Boolean) : Boolean;

implementation

uses
  Windows, Dialogs;

var
  Hook : HHOOK = 0;

function HideColour(Code : Integer; WParam : WPARAM; LParam : LPARAM) : LRESULT; stdcall;
begin
  if Code=HCBT_ACTIVATE then
  begin
    ShowWindow(GetDlgItem(HWND(WParam),FontDlgColourList),SW_HIDE);
    ShowWindow(GetDlgItem(HWND(WParam),FontDlgColourLabel),SW_HIDE);
  end;
  Result:=CallNextHookEx(Hook,Code,WParam,LParam);
end;

function PickFont(Font : TFont; WithColour : Boolean) : Boolean;
var
  FD  : TFontDialog;
  Col : TColor;
begin
  FD:=TFontDialog.Create(nil);
  try
    FD.Font.Assign(Font);
    if not WithColour then Hook:=SetWindowsHookEx(WH_CBT,@HideColour,0,GetCurrentThreadId);
    try
      Result:=FD.Execute;
    finally
      if Hook<>0 then UnhookWindowsHookEx(Hook);
      Hook:=0;
    end;
    if Result then
    begin
      Col:=Font.Color;
      Font.Assign(FD.Font);
      if not WithColour then Font.Color:=Col;
    end;
  finally
    FD.Free;
  end;
end;

end.
