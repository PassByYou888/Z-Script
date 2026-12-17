unit _003_PascalScript_HostBridge_Frm;

{ -----------------------------------------------------------------------------
  Demo 003: PascalScript Host Bridge
  Purpose : show the full round trip script -> host object -> UI.
              * the script creates TCalcHost and calls its methods/properties;
              * the host object pushes every operation to the form;
              * the form displays live object state and a call trace.
  Notes   : - RegisterHostModule is idempotent, so calling it after the unit's
              own initialization hook is safe and makes the dependency obvious;
            - "-autotest" runs the script, writes log + screenshot, closes.
  ----------------------------------------------------------------------------- }

{$I ..\..\src\ZS.Define.inc}
interface

uses
  Winapi.Windows, Winapi.Messages,
  System.SysUtils, System.Classes, System.Diagnostics, System.Types, System.StrUtils,
  System.UITypes,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls,
  Vcl.ExtCtrls, Vcl.ComCtrls, Vcl.Imaging.pngimage,

  ZS.Core, ZS.PascalStrings, ZS.PascalScript.Engine,
  _003_PascalScript_HostBridge_Host,
  _003_PascalScript_HostBridge_Wrapper;

type
  T_003_PascalScript_HostBridge_Form = class(TForm)
    Source_Memo: TMemo;
    Source_Splitter: TSplitter;
    Right_Panel: TPanel;
    Calls_Label: TLabel;
    Calls_Memo: TMemo;
    State_Group: TGroupBox;
    Name_Cap: TLabel;
    Name_Val: TLabel;
    Value_Cap: TLabel;
    Value_Val: TLabel;
    Note_Cap: TLabel;
    Note_Val: TLabel;
    Calls_Cap: TLabel;
    Calls_Val: TLabel;
    State_Hint: TLabel;
    Status_Bar: TStatusBar;
    Tool_Panel: TPanel;
    Run_Button: TButton;
    Clear_Button: TButton;
    Hint_Label: TLabel;
    Auto_Close_Timer: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure Run_ButtonClick(Sender: TObject);
    procedure Clear_ButtonClick(Sender: TObject);
    procedure Auto_Close_TimerTimer(Sender: TObject);
  private
    FEngine: TZPascalScriptEngine;
    FDir: string;
    FBase: string;
    FScriptFile: string;
    FLogFile: string;
    FShotFile: string;
    FElapsedMS: Double;
    FRunOK: Boolean;
    FRunCount: Integer;
    FAutoTest: Boolean;
    FLayoutOK: Boolean;
    FLayoutAfterResizeOK: Boolean;
    procedure Build_Paths;
    procedure Ensure_Script_File;
    procedure Load_Source_File;
    procedure Run_Script;
    procedure Host_Trace(AHost: TCalcHost; const AText: string);
    procedure Capture_Output(const S: string);
    procedure Set_Status;
    procedure Save_Run_Log;
    procedure Save_Screen_Shot;
    function Layout_OK: Boolean;
    function Layout_Report: string;
    procedure Check_Layout_With_Resize;
  public
  end;

var
  _003_PascalScript_HostBridge_Form: T_003_PascalScript_HostBridge_Form;

implementation

{$R *.dfm}

const
  CDefaultScript =
    'unit HostBridgeScript;' + sLineBreak +
    '' + sLineBreak +
    'interface' + sLineBreak +
    '' + sLineBreak +
    'var' + sLineBreak +
    '  H: TCalcHost;' + sLineBreak +
    '' + sLineBreak +
    'procedure Run;' + sLineBreak +
    '' + sLineBreak +
    'implementation' + sLineBreak +
    '' + sLineBreak +
    'procedure Run;' + sLineBreak +
    'begin' + sLineBreak +
    '  H := TCalcHost.Create(''session-A'');' + sLineBreak +
    '  WriteLn(''Name = '' + H.Name);' + sLineBreak +
    '  WriteLn(''Add(7, 5) = '' + IntToStr(H.Add(7, 5)));' + sLineBreak +
    '  WriteLn(''Mul(6, 7) = '' + IntToStr(H.Mul(6, 7)));' + sLineBreak +
    '  H.Value := 42;' + sLineBreak +
    '  H.Note := ''value written by the script'';' + sLineBreak +
    '  WriteLn(''after set: '' + H.Describe);' + sLineBreak +
    '  H.Log(''script finished its work'');' + sLineBreak +
    '  WriteLn(''call count = '' + IntToStr(H.CallCount));' + sLineBreak +
    '  H.Free;' + sLineBreak +
    '  WriteLn(''host released'');' + sLineBreak +
    'end;' + sLineBreak +
    '' + sLineBreak +
    'end.';

procedure T_003_PascalScript_HostBridge_Form.FormCreate(Sender: TObject);
begin
  FAutoTest := FindCmdLineSwitch('autotest');
  FRunCount := 0;
  FRunOK := False;
  FElapsedMS := 0;
  FLayoutOK := False;
  FLayoutAfterResizeOK := False;
  FEngine := nil;

  Build_Paths;
  Ensure_Script_File;
  Load_Source_File;

  FEngine := TZPascalScriptEngine.Create;
  FEngine.OnOutput := Capture_Output;
  { The wrapper unit already self-registers during its initialization; the
    engine de-duplicates by procedure address, so this call documents the
    dependency instead of adding a second registration. }
  FEngine.RegisterHostModule(@Register_Calc_Host);

  OnHostTrace := Host_Trace;

  Set_Status;

  if FAutoTest then
    begin
      Run_Script;
      Check_Layout_With_Resize;
      Auto_Close_Timer.Enabled := True;
    end;
end;

procedure T_003_PascalScript_HostBridge_Form.FormClose(Sender: TObject;
  var Action: TCloseAction);
begin
  Save_Run_Log;
  Save_Screen_Shot;
end;

procedure T_003_PascalScript_HostBridge_Form.FormDestroy(Sender: TObject);
begin
  OnHostTrace := nil;
  FreeAndNil(FEngine);
end;

procedure T_003_PascalScript_HostBridge_Form.Build_Paths;
begin
  FDir := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)));
  FBase := ChangeFileExt(ExtractFileName(ParamStr(0)), '');
  FScriptFile := FDir + FBase + '_script.pas';
  FLogFile := FDir + FBase + '_run.log';
  FShotFile := FDir + FBase + '_screen.png';
end;

procedure T_003_PascalScript_HostBridge_Form.Ensure_Script_File;
var
  sl: TStringList;
begin
  if FileExists(FScriptFile) then
      Exit;
  sl := TStringList.Create;
  try
    sl.Text := CDefaultScript;
    sl.SaveToFile(FScriptFile);
  finally
    sl.Free;
  end;
end;

procedure T_003_PascalScript_HostBridge_Form.Load_Source_File;
var
  sl: TStringList;
begin
  if not FileExists(FScriptFile) then
      Exit;
  sl := TStringList.Create;
  try
    sl.LoadFromFile(FScriptFile);
    Source_Memo.Lines.Assign(sl);
  finally
    sl.Free;
  end;
end;

procedure T_003_PascalScript_HostBridge_Form.Host_Trace(AHost: TCalcHost;
  const AText: string);
begin
  Calls_Memo.Lines.Add(Format('[%s] %s',
    [FormatDateTime('hh:nn:ss.zzz', Now), AText]));
  if AHost <> nil then
    begin
      Name_Val.Caption := AHost.Name;
      Value_Val.Caption := IntToStr(AHost.Value);
      if AHost.Note = '' then
          Note_Val.Caption := '(empty)'
      else
          Note_Val.Caption := AHost.Note;
      Calls_Val.Caption := IntToStr(AHost.CallCount);
    end
  else
      Calls_Val.Caption := Calls_Val.Caption + '  [released]';
  Set_Status;
end;

procedure T_003_PascalScript_HostBridge_Form.Capture_Output(const S: string);
var
  part: string;
begin
  for part in S.Split([sLineBreak]) do
    if part <> '' then
        Calls_Memo.Lines.Add('script> ' + part);
end;

procedure T_003_PascalScript_HostBridge_Form.Run_Script;
var
  watch: TStopwatch;
  ok: Boolean;
begin
  Calls_Memo.Lines.Add('--- run ' + IntToStr(FRunCount + 1) + ' ---');
  Calls_Val.Caption := '0';

  watch := TStopwatch.StartNew;
  ok := FEngine.Load(Source_Memo.Text);
  if ok then
      ok := FEngine.Run('Run');
  watch.Stop;

  FElapsedMS := watch.Elapsed.TotalMilliseconds;
  Inc(FRunCount);
  FRunOK := ok;

  if not ok then
      Calls_Memo.Lines.Add('*** engine error: ' + FEngine.LastError)
  else
      Calls_Memo.Lines.Add('--- done ---');
  Set_Status;
end;

procedure T_003_PascalScript_HostBridge_Form.Set_Status;
begin
  Status_Bar.Panels[0].Text := Format('script: %s   host class: TCalcHost',
    [ExtractFileName(FScriptFile)]);
  if FRunCount = 0 then
      Status_Bar.Panels[1].Text := 'result: not run'
  else if FRunOK then
      Status_Bar.Panels[1].Text := Format('result: OK   runs: %d', [FRunCount])
  else
      Status_Bar.Panels[1].Text := Format('result: ERROR   runs: %d', [FRunCount]);
  Status_Bar.Panels[2].Text := Format('%.2f ms', [FElapsedMS]);
end;

procedure T_003_PascalScript_HostBridge_Form.Save_Run_Log;
var
  sl: TStringList;
begin
  if FLogFile = '' then
      Exit;
  sl := TStringList.Create;
  try
    sl.Add('PascalScript 003 - Host Bridge');
    sl.Add('time       : ' + DateTimeToStr(Now));
    sl.Add('exe        : ' + ExtractFileName(ParamStr(0)));
    sl.Add('script     : ' + ExtractFileName(FScriptFile));
    sl.Add('run count  : ' + IntToStr(FRunCount));
    sl.Add('result     : ' + BoolToStr(FRunOK, True));
    sl.Add('elapsed ms : ' + FormatFloat('0.000', FElapsedMS));
    sl.Add('layout ok  : ' + BoolToStr(FLayoutOK, True) +
      '   after resize: ' + BoolToStr(FLayoutAfterResizeOK, True));
    sl.Add('layout     : ' + Layout_Report);
    sl.Add('host state : name=' + Name_Val.Caption + ' value=' + Value_Val.Caption +
      ' note=' + Note_Val.Caption + ' calls=' + Calls_Val.Caption);
    sl.Add('');
    sl.Add('--- trace ---');
    sl.AddStrings(Calls_Memo.Lines);
    sl.SaveToFile(FLogFile, TEncoding.UTF8);
  finally
    sl.Free;
  end;
end;

procedure T_003_PascalScript_HostBridge_Form.Save_Screen_Shot;
var
  bmp: TBitmap;
  png: TPngImage;
begin
  if FShotFile = '' then
      Exit;
  { TBitmap.SaveToFile writes BMP data whatever the file extension says, so the
    capture has to pass through TPngImage to become a real PNG. }
  bmp := GetFormImage;
  try
    png := TPngImage.Create;
    try
      png.Assign(bmp);
      png.SaveToFile(FShotFile);
    finally
      png.Free;
    end;
  finally
    bmp.Free;
  end;
end;

function T_003_PascalScript_HostBridge_Form.Layout_OK: Boolean;
begin
  Result :=
    (Source_Memo.Left = 0) and
    (Source_Memo.Top = Tool_Panel.Height) and
    (Source_Memo.Width = Source_Splitter.Left) and
    (Source_Memo.Height = ClientHeight - Tool_Panel.Height - Status_Bar.Height) and
    (Source_Splitter.Left = ClientWidth - Right_Panel.Width - Source_Splitter.Width) and
    (Right_Panel.Left = ClientWidth - Right_Panel.Width) and
    (Right_Panel.Top = Tool_Panel.Height) and
    (Right_Panel.Height = Source_Memo.Height) and
    (State_Group.Top = 0) and
    (Calls_Label.Top = State_Group.Height) and
    (Calls_Memo.Top = State_Group.Height + Calls_Label.Height) and
    (Calls_Memo.Height = Right_Panel.ClientHeight - Calls_Memo.Top) and
    (Status_Bar.Top + Status_Bar.Height = ClientHeight);
end;

function T_003_PascalScript_HostBridge_Form.Layout_Report: string;
begin
  Result := Format
    ('client=%dx%d toolbar=%d source=%d..%d splitter=%d right=%d..%d state=%d label=%d calls=%d..%d status=%d',
    [ClientWidth, ClientHeight, Tool_Panel.Height,
     Source_Memo.Left, Source_Memo.Left + Source_Memo.Width,
     Source_Splitter.Left,
     Right_Panel.Left, Right_Panel.Left + Right_Panel.Width,
     State_Group.Height, Calls_Label.Height,
     Calls_Memo.Top, Calls_Memo.Top + Calls_Memo.Height, Status_Bar.Top]);
end;

procedure T_003_PascalScript_HostBridge_Form.Check_Layout_With_Resize;
var
  w0, h0: Integer;
begin
  Application.ProcessMessages;
  FLayoutOK := Layout_OK;
  if not FAutoTest then
      Exit;
  w0 := Width;
  h0 := Height;
  Width := 1420;
  Height := 860;
  Application.ProcessMessages;
  FLayoutAfterResizeOK := Layout_OK;
  Width := w0;
  Height := h0;
  Application.ProcessMessages;
end;

procedure T_003_PascalScript_HostBridge_Form.FormKeyDown(Sender: TObject;
  var Key: Word; Shift: TShiftState);
begin
  if Key = VK_F9 then
    begin
      Key := 0;
      Run_Script;
    end;
end;

procedure T_003_PascalScript_HostBridge_Form.Run_ButtonClick(Sender: TObject);
begin
  Run_Script;
end;

procedure T_003_PascalScript_HostBridge_Form.Clear_ButtonClick(Sender: TObject);
begin
  Calls_Memo.Clear;
  Value_Val.Caption := '0';
  Note_Val.Caption := '(empty)';
  Calls_Val.Caption := '0';
  Name_Val.Caption := '(none)';
end;

procedure T_003_PascalScript_HostBridge_Form.Auto_Close_TimerTimer(Sender: TObject);
begin
  Auto_Close_Timer.Enabled := False;
  Close;
end;

end.
