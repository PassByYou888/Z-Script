unit _008_PascalScript_Threading_Frm;

{ -----------------------------------------------------------------------------
  Demo 008: Threaded Run and Cancel
  Purpose : run a long script without freezing the UI and cancel it safely.
              * the engine lives entirely inside a Z.Core TCompute worker;
              * the worker publishes output lines plus its engine pointer through
                a critical section, the UI only reads copies;
              * Stop sets TRTInterpreter.AbortRequested, which the interpreter
                polls after every statement, so cancellation is cooperative;
              * OnDone is delivered through Z.Core's main-thread queue, which is
                pumped by CheckThreadSync inside the UI timer.
  Notes   : - "-autotest" starts the script, stops it after ~1.2 s, then checks
              that the worker ended and the UI is still usable.
  ----------------------------------------------------------------------------- }

{$I ..\..\src\ZS.Define.inc}
interface

uses
  Winapi.Windows, Winapi.Messages,
  System.SysUtils, System.Classes, System.SyncObjs, System.UITypes, System.StrUtils,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls,
  Vcl.ExtCtrls, Vcl.ComCtrls, Vcl.Imaging.pngimage,

  ZS.Core, ZS.PascalStrings, ZS.PascalScript.Engine;

type
  T_008_PascalScript_Threading_Form = class(TForm)
    Tool_Panel: TPanel;
    Start_Button: TButton;
    Stop_Button: TButton;
    Hint_Label: TLabel;
    Status_Bar: TStatusBar;
    Output_Group: TGroupBox;
    Output_Memo: TMemo;
    Ui_Timer: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure Start_ButtonClick(Sender: TObject);
    procedure Stop_ButtonClick(Sender: TObject);
    procedure Ui_TimerTimer(Sender: TObject);
  private
    FLock: TCriticalSection;
    FLines: TStringList;
    FEngine: TZPascalScriptEngine;
    FSourceSnapshot: string;
    FDir: string;
    FBase: string;
    FScriptFile: string;
    FLogFile: string;
    FShotFile: string;
    FDiagFile: string;
    FAutoTest: Boolean;
    FThreadActive: Boolean;
    FIsRunning: Boolean;
    FIsExit: Boolean;
    FFinished: Boolean;
    FRunOK: Boolean;
    FRunError: string;
    FRunCancelled: Boolean;
    FAbortRequested: Boolean;
    FStartTick: Cardinal;
    FStopTick: Cardinal;
    FElapsedMS: Double;
    FLastProgress: string;
    FLayoutOK: Boolean;
    FLayoutAfterResizeOK: Boolean;
    procedure Build_Paths;
    procedure Ensure_Script_File;
    procedure Load_Script_File;
    procedure Worker_Run(Sender: TCompute);
    procedure Worker_Done(Sender: TCompute);
    procedure Worker_Output(const S: string);
    procedure Start_Run;
    procedure Request_Stop;
    procedure Update_Status;
    function Layout_OK: Boolean;
    function Layout_Report: string;
    procedure Check_Layout_With_Resize;
    procedure Save_Run_Log;
    procedure Save_Screen_Shot;
    procedure Diag(const AText: string);
  public
  end;

var
  _008_PascalScript_Threading_Form: T_008_PascalScript_Threading_Form;

implementation

{$R *.dfm}

const
  CDefaultScript =
    'unit Spin;' + sLineBreak +
    '' + sLineBreak +
    'interface' + sLineBreak +
    '' + sLineBreak +
    'procedure Go;' + sLineBreak +
    '' + sLineBreak +
    'implementation' + sLineBreak +
    '' + sLineBreak +
    'procedure Go;' + sLineBreak +
    'var' + sLineBreak +
    '  i, s: Integer;' + sLineBreak +
    'begin' + sLineBreak +
    '  s := 0;' + sLineBreak +
    '  for i := 1 to 1000000 do' + sLineBreak +
    '    begin' + sLineBreak +
    '      s := (s + i) mod 1000003;' + sLineBreak +
    '      if (i mod 25000) = 0 then' + sLineBreak +
    '          WriteLn(''progress '' + IntToStr(i) + ''  sum '' + IntToStr(s));' + sLineBreak +
    '    end;' + sLineBreak +
    '  WriteLn(''done sum = '' + IntToStr(s));' + sLineBreak +
    'end;' + sLineBreak +
    '' + sLineBreak +
    'end.';

procedure T_008_PascalScript_Threading_Form.FormCreate(Sender: TObject);
begin
  FAutoTest := FindCmdLineSwitch('autotest');
  FLock := TCriticalSection.Create;
  FLines := TStringList.Create;
  FEngine := nil;
  FThreadActive := False;
  FFinished := False;
  FRunOK := False;
  FRunError := '';
  FRunCancelled := False;
  FAbortRequested := False;
  FElapsedMS := 0;
  FLastProgress := 'none';
  FLayoutOK := False;
  FLayoutAfterResizeOK := False;

  Build_Paths;
  Ensure_Script_File;
  Load_Script_File;
  Output_Memo.ReadOnly := True;
  Update_Status;
end;

procedure T_008_PascalScript_Threading_Form.FormShow(Sender: TObject);
begin
  Application.ProcessMessages;
  FLayoutOK := Layout_OK;
  if FAutoTest then
      Start_Run;
end;

procedure T_008_PascalScript_Threading_Form.FormClose(Sender: TObject;
  var Action: TCloseAction);
var
  started: Cardinal;
begin
  { Detach the worker before the form disappears; the abort is cooperative, so
    pump the sync queue until OnDone has run. }
  if FThreadActive then
    begin
      Request_Stop;
      started := GetTickCount;
      while FThreadActive and (GetTickCount - started < 5000) do
        begin
          CheckThreadSync;
          Application.ProcessMessages;
          Sleep(1);
        end;
    end;
  Save_Run_Log;
  Save_Screen_Shot;
end;

procedure T_008_PascalScript_Threading_Form.FormDestroy(Sender: TObject);
begin
  Ui_Timer.Enabled := False;
  FLines.Free;
  FLock.Free;
end;

procedure T_008_PascalScript_Threading_Form.Build_Paths;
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

procedure T_008_PascalScript_Threading_Form.Diag(const AText: string);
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

procedure T_008_PascalScript_Threading_Form.Ensure_Script_File;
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

procedure T_008_PascalScript_Threading_Form.Load_Script_File;
var
  sl: TStringList;
begin
  if not FileExists(FScriptFile) then
      Exit;
  sl := TStringList.Create;
  try
    sl.LoadFromFile(FScriptFile);
    FSourceSnapshot := sl.Text;
  finally
    sl.Free;
  end;
end;

procedure T_008_PascalScript_Threading_Form.Start_Run;
begin
  if FThreadActive then
      Exit;
  Output_Memo.Clear;
  FFinished := False;
  FRunOK := False;
  FRunError := '';
  FRunCancelled := False;
  FAbortRequested := False;
  FElapsedMS := 0;
  FLastProgress := 'none';
  FStartTick := GetTickCount;
  FStopTick := 0;
  FThreadActive := True;
  Update_Status;
  Diag('start run');
  TCompute.RunM(nil, nil, Worker_Run, Worker_Done, @FIsRunning, @FIsExit);
end;

procedure T_008_PascalScript_Threading_Form.Worker_Run(Sender: TCompute);
var
  engine: TZPascalScriptEngine;
  ok: Boolean;
begin
  engine := TZPascalScriptEngine.Create;
  try
    engine.OnOutput := Worker_Output;
    FLock.Enter;
    FEngine := engine;
    FLock.Leave;
    Diag('worker: engine ready');

    ok := engine.Load(FSourceSnapshot);
    Diag('worker: load ok=' + BoolToStr(ok, True));
    if ok then
      begin
        ok := engine.Run('Go');
        Diag('worker: run returned ok=' + BoolToStr(ok, True) + ' err=' + engine.LastError);
      end;

    FLock.Enter;
    FEngine := nil;
    FRunOK := ok;
    { Abort is reported inconsistently by the engine: Run can return either True
      or False depending on whether the abort lands inside a host call such as
      WriteLn, and a cancellaton never fills LastError. Decide by our own flag
      instead of trusting the return value. }
    if FAbortRequested then
        FRunCancelled := True
    else if not ok then
        FRunError := engine.LastError;
    FLock.Leave;
  finally
    engine.Free;
  end;
end;

procedure T_008_PascalScript_Threading_Form.Worker_Done(Sender: TCompute);
begin
  Diag('worker done');
  FThreadActive := False;
  FFinished := True;
  FElapsedMS := GetTickCount - FStartTick;
  Update_Status;
end;

procedure T_008_PascalScript_Threading_Form.Worker_Output(const S: string);
begin
  FLock.Enter;
  try
    FLines.Add(S);
  finally
    FLock.Leave;
  end;
end;

procedure T_008_PascalScript_Threading_Form.Request_Stop;
var
  engine: TZPascalScriptEngine;
begin
  if not FThreadActive then
      Exit;
  FAbortRequested := True;
  if FStopTick = 0 then
      FStopTick := GetTickCount;
  FLock.Enter;
  try
    engine := FEngine;
  finally
    FLock.Leave;
  end;
  if engine <> nil then
    begin
      { Cooperative cancel: the interpreter checks this flag after each
        statement, so a runaway loop still ends within milliseconds. }
      engine.Interpreter.AbortRequested := True;
      Diag('stop requested, flag set');
    end
  else
      Diag('stop requested, engine not published yet');
  Update_Status;
end;

procedure T_008_PascalScript_Threading_Form.Start_ButtonClick(Sender: TObject);
begin
  Start_Run;
end;

procedure T_008_PascalScript_Threading_Form.Stop_ButtonClick(Sender: TObject);
begin
  Request_Stop;
end;

procedure T_008_PascalScript_Threading_Form.Ui_TimerTimer(Sender: TObject);
var
  pending: TStringList;
  i: Integer;
  s: string;
begin
  { Pump Z.Core's main-thread queue so TCompute.OnDone is delivered. }
  CheckThreadSync;

  pending := TStringList.Create;
  try
    FLock.Enter;
    try
      pending.Assign(FLines);
      FLines.Clear;
    finally
      FLock.Leave;
    end;
    for i := 0 to pending.Count - 1 do
      begin
        s := Trim(pending[i]);
        if StartsText('progress ', s) then
            FLastProgress := s;
        Output_Memo.SelStart := Output_Memo.GetTextLen;
        Output_Memo.SelLength := 0;
        Output_Memo.SelText := pending[i];
      end;
  finally
    pending.Free;
  end;

  Update_Status;

  if FAutoTest then
    begin
      if FThreadActive and (not FAbortRequested) and
         (GetTickCount - FStartTick > 1200) then
        begin
          Diag('autotest: requesting stop after ' +
            IntToStr(GetTickCount - FStartTick) + ' ms');
          Request_Stop;
        end;
      if FFinished then
        begin
          { Stop the timer before closing: otherwise it can fire once more while
            the window is already going away. Save the artefacts explicitly too,
            because a Close() issued from a timer does not always reach OnClose. }
          Ui_Timer.Enabled := False;
          Diag('autotest: finished, layout check');
          Check_Layout_With_Resize;
          Diag('layout ' + BoolToStr(FLayoutOK, True) + '/' +
            BoolToStr(FLayoutAfterResizeOK, True) + ' | ' + Layout_Report);
          Save_Run_Log;
          Save_Screen_Shot;
          Close;
        end;
    end;
end;

procedure T_008_PascalScript_Threading_Form.Update_Status;
var
  stateText: string;
begin
  if not FThreadActive and not FFinished then
      stateText := 'idle'
  else if FThreadActive then
      stateText := 'running'
  else if FAbortRequested then
      stateText := 'stopped'
  else if FRunOK then
      stateText := 'finished'
  else
      stateText := 'error: ' + FRunError;

  Stop_Button.Enabled := FThreadActive;
  Start_Button.Enabled := not FThreadActive;

  Status_Bar.Panels[0].Text := 'state: ' + stateText;
  Status_Bar.Panels[1].Text := 'last: ' + FLastProgress;
  if FThreadActive then
      Status_Bar.Panels[2].Text := Format('%d ms', [GetTickCount - FStartTick])
  else
      Status_Bar.Panels[2].Text := Format('%.0f ms', [FElapsedMS]);
end;

procedure T_008_PascalScript_Threading_Form.FormKeyDown(Sender: TObject;
  var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_F9:
      begin
        Key := 0;
        Start_ButtonClick(nil);
      end;
    VK_F10:
      begin
        Key := 0;
        Stop_ButtonClick(nil);
      end;
  end;
end;

function T_008_PascalScript_Threading_Form.Layout_OK: Boolean;
begin
  Result :=
    (Output_Group.Left = 0) and
    (Output_Group.Top = Tool_Panel.Height) and
    (Output_Group.Width = ClientWidth) and
    (Output_Group.Top + Output_Group.Height = Status_Bar.Top) and
    (Status_Bar.Top + Status_Bar.Height = ClientHeight) and
    (Output_Memo.Left = 2) and
    (Output_Memo.Top > 0) and
    (Output_Memo.Left + Output_Memo.Width = Output_Group.ClientWidth - 2) and
    (Output_Memo.Top + Output_Memo.Height = Output_Group.ClientHeight - 2);
end;

function T_008_PascalScript_Threading_Form.Layout_Report: string;
begin
  Result := Format
    ('client=%dx%d toolbar=%d status=%d | output=%d..%d x=%d..%d | memo=%d..%d/%d..%d ch=%d',
    [ClientWidth, ClientHeight, Tool_Panel.Height, Status_Bar.Top,
     Output_Group.Top, Output_Group.Top + Output_Group.Height,
     Output_Group.Left, Output_Group.Left + Output_Group.Width,
     Output_Memo.Left, Output_Memo.Left + Output_Memo.Width,
     Output_Memo.Top, Output_Memo.Top + Output_Memo.Height,
     Output_Group.ClientHeight]);
end;

procedure T_008_PascalScript_Threading_Form.Check_Layout_With_Resize;
var
  w0, h0: Integer;
begin
  Application.ProcessMessages;
  FLayoutOK := Layout_OK;
  if not FAutoTest then
      Exit;
  w0 := Width;
  h0 := Height;
  Width := 1300;
  Height := 820;
  Application.ProcessMessages;
  FLayoutAfterResizeOK := Layout_OK;
  Width := w0;
  Height := h0;
  Application.ProcessMessages;
end;

procedure T_008_PascalScript_Threading_Form.Save_Run_Log;
var
  sl: TStringList;
begin
  if FLogFile = '' then
      Exit;
  sl := TStringList.Create;
  try
    sl.Add('PascalScript 008 - Threaded Run and Cancel');
    sl.Add('time       : ' + DateTimeToStr(Now));
    sl.Add('exe        : ' + ExtractFileName(ParamStr(0)));
    sl.Add('script     : ' + ExtractFileName(FScriptFile));
    sl.Add('aborted    : ' + BoolToStr(FAbortRequested, True));
    sl.Add('run ok     : ' + BoolToStr(FRunOK, True));
    sl.Add('cancelled  : ' + BoolToStr(FRunCancelled, True));
    if FRunError <> '' then
        sl.Add('error      : ' + FRunError);
    sl.Add('elapsed ms : ' + FormatFloat('0.000', FElapsedMS));
    sl.Add('thread done: ' + BoolToStr(FFinished, True));
    sl.Add('last       : ' + FLastProgress);
    sl.Add('layout ok  : ' + BoolToStr(FLayoutOK, True) +
      '   after resize: ' + BoolToStr(FLayoutAfterResizeOK, True));
    sl.Add('layout     : ' + Layout_Report);
    sl.Add('');
    sl.Add('--- output ---');
    sl.AddStrings(Output_Memo.Lines);
    sl.SaveToFile(FLogFile, TEncoding.UTF8);
  finally
    sl.Free;
  end;
end;

procedure T_008_PascalScript_Threading_Form.Save_Screen_Shot;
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

end.
