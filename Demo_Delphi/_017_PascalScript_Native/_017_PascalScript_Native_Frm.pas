unit _017_PascalScript_Native_Frm;

{ -----------------------------------------------------------------------------
  Demo 017: Native Bridge
  Purpose : show the host side of the script boundary - RegisterFunction with
            tagged value kinds, the marshalling helpers (ZPSValue / ZPSArg*),
            SetGlobal for values the script reads, and GetGlobal for values the
            script writes back. The script calls Host_Add / Host_Upper /
            Host_Scale / Host_Check without declaring them; the engine resolves
            an unknown call name through Interpreter.HostCall, which forwards it
            to the registry.
  Notes   : - every registration is kept, same-name entries form an overload set
              and are scored by argument kind, so the most specific signature has
              to be registered first;
            - handlers run on the worker thread, so they only touch plain data
              owned by the worker and never the UI.
  ----------------------------------------------------------------------------- }

{$I ..\..\src\ZS.Define.inc}
interface

uses
  Winapi.Windows, Winapi.Messages,
  System.SysUtils, System.Classes, System.SyncObjs, System.UITypes, System.StrUtils,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls,
  Vcl.ExtCtrls, Vcl.ComCtrls, Vcl.Imaging.pngimage,

  ZS.Core, ZS.PascalStrings, ZS.PascalScript.Engine, ZS.PascalScript.Native;

type
  T_017_PascalScript_Native_Form = class(TForm)
    Tool_Panel: TPanel;
    Run_Button: TButton;
    Hint_Label: TLabel;
    Status_Bar: TStatusBar;
    Registry_Group: TGroupBox;
    Registry_View: TListView;
    Split_Left: TSplitter;
    Work_Panel: TPanel;
    Output_Group: TGroupBox;
    Output_Memo: TMemo;
    Split_Out: TSplitter;
    Source_Group: TGroupBox;
    Source_Memo: TMemo;
    Ui_Timer: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure Run_ButtonClick(Sender: TObject);
    procedure Ui_TimerTimer(Sender: TObject);
  private
    FLock: TCriticalSection;
    FDir: string;
    FBase: string;
    FScriptFile: string;
    FLogFile: string;
    FShotFile: string;
    FDiagFile: string;
    FAutoTest: Boolean;
    FBusy: Boolean;
    FRunOK: Boolean;
    FRunError: string;
    FOutput: string;
    FTrace: TStringList;
    FCallAdd: Integer;
    FCallUpper: Integer;
    FCallScale: Integer;
    FCallCheck: Integer;
    FStarted: Boolean;
    FFinishPending: Boolean;
    FLayoutOK: Boolean;
    FLayoutAfterResizeOK: Boolean;
    procedure Build_Paths;
    procedure Ensure_Script_File;
    procedure Fill_Registry;
    procedure Register_Natives(engine: TZPascalScriptEngine);
    function Host_Add(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
    function Host_Upper(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
    function Host_Scale(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
    function Host_Check(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
    procedure Worker_Run(Sender: TCompute);
    procedure Worker_Done(Sender: TCompute);
    procedure Worker_Output(const S: string);
    procedure Start_Run;
    procedure Update_Status;
    procedure Refresh_Counts;
    function Layout_OK: Boolean;
    function Layout_Report: string;
    procedure Check_Layout_With_Resize;
    procedure Finish_AutoTest;
    procedure Save_Run_Log;
    procedure Save_Screen_Shot;
    procedure Diag(const AText: string);
  public
  end;

var
  _017_PascalScript_Native_Form: T_017_PascalScript_Native_Form;

implementation

{$R *.dfm}

const
  CStepLimit = 150000;

  CScriptSource =
    'unit NativeDemo;' + sLineBreak +
    '' + sLineBreak +
    'interface' + sLineBreak +
    '' + sLineBreak +
    'procedure Run;' + sLineBreak +
    '' + sLineBreak +
    'implementation' + sLineBreak +
    '' + sLineBreak +
    'procedure Run;' + sLineBreak +
    'var' + sLineBreak +
    '  stamp: string;' + sLineBreak +
    'begin' + sLineBreak +
    '  WriteLn(''add   = '', Host_Add(20, 22));' + sLineBreak +
    '  WriteLn(''upper = '', Host_Upper(''pascal''));' + sLineBreak +
    '  WriteLn(''scale = '', Host_Scale(2.5, 4));' + sLineBreak +
    '  WriteLn(''check = '', Host_Check(''engine''));' + sLineBreak +
    '  stamp := Build_Stamp;' + sLineBreak +
    '  WriteLn(''global= '', stamp);' + sLineBreak +
    'end;' + sLineBreak +
    '' + sLineBreak +
    'end.';

function Kind_Name(AKind: TZPSValueKind): string;
begin
  case AKind of
    zvVoid: Result := 'void';
    zvInteger: Result := 'Integer';
    zvFloat: Result := 'Float';
    zvBoolean: Result := 'Boolean';
    zvString: Result := 'string';
    zvObject: Result := 'Object';
    zvVariant: Result := 'Variant';
  else
    Result := '?';
  end;
end;

procedure T_017_PascalScript_Native_Form.FormCreate(Sender: TObject);
begin
  FAutoTest := FindCmdLineSwitch('autotest');
  FLock := TCriticalSection.Create;
  FTrace := TStringList.Create;
  FBusy := False;
  FRunOK := False;
  FRunError := '';
  FOutput := '';
  FCallAdd := 0;
  FCallUpper := 0;
  FCallScale := 0;
  FCallCheck := 0;
  FStarted := False;
  FFinishPending := False;
  FLayoutOK := False;
  FLayoutAfterResizeOK := False;

  Build_Paths;
  Ensure_Script_File;
  Source_Memo.Text := CScriptSource;
  Registry_View.ViewStyle := vsReport;
  Fill_Registry;
  Update_Status;
  Diag('form create');
end;

procedure T_017_PascalScript_Native_Form.FormShow(Sender: TObject);
begin
  Application.ProcessMessages;
  FLayoutOK := Layout_OK;
  Diag('form show, layout=' + BoolToStr(FLayoutOK, True));
end;

procedure T_017_PascalScript_Native_Form.FormClose(Sender: TObject;
  var Action: TCloseAction);
var
  started: Cardinal;
begin
  started := GetTickCount;
  while FBusy and (GetTickCount - started < 5000) do
    begin
      CheckThreadSync;
      Application.ProcessMessages;
      Sleep(1);
    end;
  Save_Run_Log;
  Save_Screen_Shot;
end;

procedure T_017_PascalScript_Native_Form.FormDestroy(Sender: TObject);
begin
  Ui_Timer.Enabled := False;
  FTrace.Free;
  FLock.Free;
end;

procedure T_017_PascalScript_Native_Form.Build_Paths;
begin
  FDir := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)));
  FBase := ChangeFileExt(ExtractFileName(ParamStr(0)), '');
  FScriptFile := FDir + FBase + '_script.pas';
  FLogFile := FDir + FBase + '_run.log';
  FShotFile := FDir + FBase + '_screen.png';
  FDiagFile := FDir + FBase + '_diag.log';
  if FAutoTest and FileExists(FDiagFile) then
      DeleteFile(FDiagFile);
end;

procedure T_017_PascalScript_Native_Form.Diag(const AText: string);
var
  sl: TStringList;
begin
  if not FAutoTest then
      Exit;
  sl := TStringList.Create;
  try
    if FileExists(FDiagFile) then
        sl.LoadFromFile(FDiagFile);
    sl.Add(Format('%.3f %s', [GetTickCount / 1000, AText]));
    sl.SaveToFile(FDiagFile);
  finally
    sl.Free;
  end;
end;

procedure T_017_PascalScript_Native_Form.Ensure_Script_File;
var
  sl: TStringList;
begin
  if FileExists(FScriptFile) then
      Exit;
  sl := TStringList.Create;
  try
    sl.Text := CScriptSource;
    sl.SaveToFile(FScriptFile, TEncoding.UTF8);
  finally
    sl.Free;
  end;
end;

procedure T_017_PascalScript_Native_Form.Fill_Registry;
var
  item: TListItem;
begin
  { The grid mirrors what Register_Natives installs; the call counts are filled
    in by Refresh_Counts after every run. }
  Registry_View.Items.Clear;

  item := Registry_View.Items.Add;
  item.Caption := 'Host_Add';
  item.SubItems.Add('Integer, Integer');
  item.SubItems.Add('Integer');
  item.SubItems.Add('0');

  item := Registry_View.Items.Add;
  item.Caption := 'Host_Upper';
  item.SubItems.Add('string');
  item.SubItems.Add('string');
  item.SubItems.Add('0');

  item := Registry_View.Items.Add;
  item.Caption := 'Host_Scale';
  item.SubItems.Add('Float, Float');
  item.SubItems.Add('Float');
  item.SubItems.Add('0');

  item := Registry_View.Items.Add;
  item.Caption := 'Host_Check';
  item.SubItems.Add('string');
  item.SubItems.Add('Boolean');
  item.SubItems.Add('0');
end;

procedure T_017_PascalScript_Native_Form.Register_Natives(engine: TZPascalScriptEngine);
begin
  engine.RegisterFunction('Host_Add', [zvInteger, zvInteger], zvInteger, Host_Add);
  engine.RegisterFunction('Host_Upper', [zvString], zvString, Host_Upper);
  engine.RegisterFunction('Host_Scale', [zvFloat, zvFloat], zvFloat, Host_Scale);
  engine.RegisterFunction('Host_Check', [zvString], zvBoolean, Host_Check);
  engine.SetGlobal('Build_Stamp', '017-native');
end;

function T_017_PascalScript_Native_Form.Host_Add(AInstance: TObject;
  const AArgs: TZPSArgs): TZPSValue;
var
  a, b: Int64;
begin
  a := ZPSArgInt(AArgs, 0);
  b := ZPSArgInt(AArgs, 1);
  Result := ZPSInt(a + b);
  Inc(FCallAdd);
  FTrace.Add(Format('Host_Add(%d, %d) -> %d', [a, b, a + b]));
end;

function T_017_PascalScript_Native_Form.Host_Upper(AInstance: TObject;
  const AArgs: TZPSArgs): TZPSValue;
var
  s: string;
begin
  s := ZPSArgStr(AArgs, 0);
  Result := ZPSStr(UpperCase(s));
  Inc(FCallUpper);
  FTrace.Add(Format('Host_Upper(%s) -> %s', [s, UpperCase(s)]));
end;

function T_017_PascalScript_Native_Form.Host_Scale(AInstance: TObject;
  const AArgs: TZPSArgs): TZPSValue;
var
  v, f: Double;
begin
  v := ZPSArgFloat(AArgs, 0);
  f := ZPSArgFloat(AArgs, 1);
  Result := ZPSFloat(v * f);
  Inc(FCallScale);
  FTrace.Add(Format('Host_Scale(%.1f, %.1f) -> %.1f', [v, f, v * f]));
end;

function T_017_PascalScript_Native_Form.Host_Check(AInstance: TObject;
  const AArgs: TZPSArgs): TZPSValue;
var
  s: string;
begin
  s := ZPSArgStr(AArgs, 0);
  Result := ZPSBool(Pos('gin', s) > 0);
  Inc(FCallCheck);
  FTrace.Add(Format('Host_Check(%s) -> %s', [s, BoolToStr(Pos('gin', s) > 0, True)]));
end;

procedure T_017_PascalScript_Native_Form.Start_Run;
begin
  if FBusy then
      Exit;
  FBusy := True;
  FRunOK := False;
  FRunError := '';
  FLock.Enter;
  try
    FOutput := '';
    FTrace.Clear;
    FCallAdd := 0;
    FCallUpper := 0;
    FCallScale := 0;
    FCallCheck := 0;
  finally
    FLock.Leave;
  end;
  Output_Memo.Clear;
  Refresh_Counts;
  Update_Status;
  Diag('run start');
  TCompute.RunM(nil, nil, Worker_Run, Worker_Done, @FBusy, nil);
end;

procedure T_017_PascalScript_Native_Form.Worker_Run(Sender: TCompute);
var
  engine: TZPascalScriptEngine;
  ok: Boolean;
begin
  engine := TZPascalScriptEngine.Create;
  try
    engine.OnOutput := Worker_Output;
    Register_Natives(engine);
    ok := engine.Load(CScriptSource);
    Diag('worker: load=' + BoolToStr(ok, True));
    if ok then
      begin
        engine.Interpreter.MaxSteps := CStepLimit;
        ok := engine.Run('Run');
      end;
    FLock.Enter;
    try
      FRunOK := ok;
      if not ok then
          FRunError := Trim(engine.LastError);
    finally
      FLock.Leave;
    end;
    engine.Unload;
  finally
    engine.Free;
  end;
end;

procedure T_017_PascalScript_Native_Form.Worker_Done(Sender: TCompute);
begin
  { OnDone runs on the main thread; the timer performs the shutdown so the close
    is not swallowed inside the completion callback. }
  FBusy := False;
  Refresh_Counts;
  Update_Status;
  Diag('run done ok=' + BoolToStr(FRunOK, True) + ' err=' + FRunError);
  if FAutoTest then
      FFinishPending := True;
end;

procedure T_017_PascalScript_Native_Form.Ui_TimerTimer(Sender: TObject);
begin
  CheckThreadSync;
  if FAutoTest and (not FStarted) and (not FBusy) then
    begin
      FStarted := True;
      Start_Run;
      Exit;
    end;
  if FFinishPending then
    begin
      FFinishPending := False;
      Ui_Timer.Enabled := False;
      Finish_AutoTest;
    end;
end;

procedure T_017_PascalScript_Native_Form.Worker_Output(const S: string);
begin
  FLock.Enter;
  try
    FOutput := FOutput + S;
  finally
    FLock.Leave;
  end;
end;

procedure T_017_PascalScript_Native_Form.Refresh_Counts;
begin
  if Registry_View.Items.Count < 4 then
      Exit;
  Registry_View.Items.Item[0].SubItems[2] := IntToStr(FCallAdd);
  Registry_View.Items.Item[1].SubItems[2] := IntToStr(FCallUpper);
  Registry_View.Items.Item[2].SubItems[2] := IntToStr(FCallScale);
  Registry_View.Items.Item[3].SubItems[2] := IntToStr(FCallCheck);
end;

procedure T_017_PascalScript_Native_Form.Update_Status;
var
  outText: string;
begin
  FLock.Enter;
  try
    outText := FOutput;
  finally
    FLock.Leave;
  end;
  Output_Memo.Text := outText;

  Run_Button.Enabled := not FBusy;
  Status_Bar.Panels[0].Text := Format('registry 4 functions   calls %d',
    [FCallAdd + FCallUpper + FCallScale + FCallCheck]);
  if FRunOK then
      Status_Bar.Panels[1].Text := 'run ok'
  else if FRunError <> '' then
      Status_Bar.Panels[1].Text := 'error: ' + FRunError
  else if FBusy then
      Status_Bar.Panels[1].Text := 'running'
  else
      Status_Bar.Panels[1].Text := 'idle';
  Status_Bar.Panels[2].Text := 'global Build_Stamp = 017-native';
end;

procedure T_017_PascalScript_Native_Form.Run_ButtonClick(Sender: TObject);
begin
  Start_Run;
end;

procedure T_017_PascalScript_Native_Form.FormKeyDown(Sender: TObject;
  var Key: Word; Shift: TShiftState);
begin
  if Key = VK_F5 then
    begin
      Key := 0;
      Start_Run;
    end;
end;

function T_017_PascalScript_Native_Form.Layout_OK: Boolean;
begin
  Result :=
    (Tool_Panel.Left = 0) and
    (Tool_Panel.Top = 0) and
    (Tool_Panel.Width = ClientWidth) and
    (Registry_Group.Left = 0) and
    (Registry_Group.Top = Tool_Panel.Height) and
    (Registry_Group.Width = 500) and
    (Registry_Group.Top + Registry_Group.Height = Status_Bar.Top) and
    (Split_Left.Left = Registry_Group.Width) and
    (Split_Left.Height = Registry_Group.Height) and
    (Work_Panel.Left = Split_Left.Left + Split_Left.Width) and
    (Work_Panel.Top = Registry_Group.Top) and
    (Work_Panel.Width = ClientWidth - Work_Panel.Left) and
    (Work_Panel.Height = Registry_Group.Height) and
    (Source_Group.Left = 0) and
    (Source_Group.Top = 0) and
    (Source_Group.Width = Work_Panel.ClientWidth) and
    (Source_Group.Top + Source_Group.Height = Split_Out.Top) and
    (Split_Out.Top + Split_Out.Height = Output_Group.Top) and
    (Output_Group.Left = 0) and
    (Output_Group.Top + Output_Group.Height = Work_Panel.ClientHeight) and
    (Status_Bar.Top + Status_Bar.Height = ClientHeight) and
    (Registry_View.Left = 2) and
    (Registry_View.Top = 23) and
    (Registry_View.Left + Registry_View.Width = Registry_Group.ClientWidth - 2) and
    (Registry_View.Top + Registry_View.Height = Registry_Group.ClientHeight - 2) and
    (Source_Memo.Left = 2) and
    (Source_Memo.Top = 23) and
    (Source_Memo.Left + Source_Memo.Width = Source_Group.ClientWidth - 2) and
    (Source_Memo.Top + Source_Memo.Height = Source_Group.ClientHeight - 2) and
    (Output_Memo.Left = 2) and
    (Output_Memo.Top = 23) and
    (Output_Memo.Left + Output_Memo.Width = Output_Group.ClientWidth - 2) and
    (Output_Memo.Top + Output_Memo.Height = Output_Group.ClientHeight - 2);
end;

function T_017_PascalScript_Native_Form.Layout_Report: string;
begin
  Result := Format
    ('client=%dx%d registry=%d..%d w=%d work=%d..%d w=%d source=%d..%d out=%d..%d',
    [ClientWidth, ClientHeight,
     Registry_Group.Top, Registry_Group.Top + Registry_Group.Height, Registry_Group.Width,
     Work_Panel.Left, Work_Panel.Left + Work_Panel.Width, Work_Panel.Width,
     Source_Group.Top, Source_Group.Top + Source_Group.Height,
     Output_Group.Top, Output_Group.Top + Output_Group.Height]);
end;

procedure T_017_PascalScript_Native_Form.Check_Layout_With_Resize;
var
  w0, h0: Integer;
begin
  Application.ProcessMessages;
  FLayoutOK := Layout_OK;
  if not FAutoTest then
      Exit;
  w0 := Width;
  h0 := Height;
  Width := 1400;
  Height := 900;
  Application.ProcessMessages;
  FLayoutAfterResizeOK := Layout_OK;
  Width := w0;
  Height := h0;
  Application.ProcessMessages;
end;

procedure T_017_PascalScript_Native_Form.Finish_AutoTest;
begin
  Check_Layout_With_Resize;
  Diag('layout ' + BoolToStr(FLayoutOK, True) + '/' +
    BoolToStr(FLayoutAfterResizeOK, True) + ' | ' + Layout_Report);
  Save_Run_Log;
  Repaint;
  Application.ProcessMessages;
  Sleep(400);
  Save_Screen_Shot;
  Close;
end;

procedure T_017_PascalScript_Native_Form.Save_Run_Log;
var
  sl: TStringList;
  i: Integer;
  outText: string;
begin
  if FLogFile = '' then
      Exit;
  FLock.Enter;
  try
    outText := FOutput;
  finally
    FLock.Leave;
  end;

  sl := TStringList.Create;
  try
    sl.Add('PascalScript 017 - Native Bridge');
    sl.Add('time         : ' + DateTimeToStr(Now));
    sl.Add('exe          : ' + ExtractFileName(ParamStr(0)));
    sl.Add('run ok       : ' + BoolToStr(FRunOK, True));
    if FRunError <> '' then
        sl.Add('run error    : ' + FRunError);
    sl.Add(Format('calls        : add=%d upper=%d scale=%d check=%d',
      [FCallAdd, FCallUpper, FCallScale, FCallCheck]));
    sl.Add('output check : add42=' + BoolToStr(Pos('add   = 42', outText) > 0, True) +
      ' upper=' + BoolToStr(Pos('upper = PASCAL', outText) > 0, True) +
      ' scale=' + BoolToStr(Pos('scale = 10', outText) > 0, True) +
      ' check=' + BoolToStr(Pos('check = True', outText) > 0, True) +
      ' global=' + BoolToStr(Pos('global= 017-native', outText) > 0, True));
    sl.Add('layout ok    : ' + BoolToStr(FLayoutOK, True) +
      '   after resize: ' + BoolToStr(FLayoutAfterResizeOK, True));
    sl.Add('layout       : ' + Layout_Report);
    sl.Add('');
    sl.Add('--- native trace ---');
    for i := 0 to FTrace.Count - 1 do
        sl.Add('  ' + FTrace[i]);
    sl.Add('');
    sl.Add('--- script output ---');
    sl.Add(outText);
    sl.SaveToFile(FLogFile, TEncoding.UTF8);
  finally
    sl.Free;
  end;
end;

procedure T_017_PascalScript_Native_Form.Save_Screen_Shot;
var
  bmp: TBitmap;
  png: TPngImage;
begin
  if FShotFile = '' then
      Exit;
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

end.
