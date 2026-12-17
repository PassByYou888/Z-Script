unit _008_PascalScript_Threading_Frm;

{ -----------------------------------------------------------------------------
  Demo 008: Threaded Run and Cancel  (Lazarus / FPC port of
  S:\PascalScript_Demo\_008_PascalScript_Threading)

  Purpose : run a long script without freezing the UI and cancel it safely.
              * the engine lives entirely inside a Z.Core TCompute worker;
              * the worker publishes output lines plus its engine pointer through
                a critical section, the UI only reads copies;
              * Stop sets TRTInterpreter.AbortRequested, which the interpreter
                polls after every statement, so cancellation is cooperative;
              * OnDone is delivered through Z.Core's main-thread queue, which is
                pumped by CheckThreadSync inside the UI timer.
  Port    : SyncObjs.TCriticalSection is qualified because LCLType declares a
            PtrUInt with the same name, engine.Free became DisposeObject,
            GetTickCount became KitQpc, and memo writes go through the Kit.
  Notes   : - "-autotest" starts the script, stops it after ~1.2 s, then checks
              that the worker ended and the UI is still usable.
  ----------------------------------------------------------------------------- }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, StrUtils, LCLType, Graphics, Controls, Forms,
  StdCtrls, ExtCtrls, ComCtrls,
  SyncObjs,
  ZS.Core, ZS.PascalStrings, ZS.PascalScript.Engine, ZS.PascalScript.Runtime,
  PascalScriptDemo.Kit;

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
    procedure FormClose(Sender: TObject; var ACloseAction: TCloseAction);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure Start_ButtonClick(Sender: TObject);
    procedure Stop_ButtonClick(Sender: TObject);
    procedure Ui_TimerTimer(Sender: TObject);
  private
    { LCLType also exports a "TCriticalSection", a PtrUInt, and a unit listed
      after SyncObjs shadows the class - see the 004 notes. }
    FLock: SyncObjs.TCriticalSection;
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
    FStartTick: Int64;
    FStopTick: Int64;
    FElapsedMS: Double;
    FLastProgress: string;
    FLayoutOK: Boolean;
    FLayoutAfterResizeOK: Boolean;
    FShotOK: Boolean;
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

{$R *.lfm}

const
  CDefaultScript =
    'unit Spin;' + LineEnding +
    '' + LineEnding +
    'interface' + LineEnding +
    '' + LineEnding +
    'procedure Go;' + LineEnding +
    '' + LineEnding +
    'implementation' + LineEnding +
    '' + LineEnding +
    'procedure Go;' + LineEnding +
    'var' + LineEnding +
    '  i, s: Integer;' + LineEnding +
    'begin' + LineEnding +
    '  s := 0;' + LineEnding +
    '  for i := 1 to 1000000 do' + LineEnding +
    '    begin' + LineEnding +
    '      s := (s + i) mod 1000003;' + LineEnding +
    '      if (i mod 25000) = 0 then' + LineEnding +
    '          WriteLn(''progress '' + IntToStr(i) + ''  sum '' + IntToStr(s));' + LineEnding +
    '    end;' + LineEnding +
    '  WriteLn(''done sum = '' + IntToStr(s));' + LineEnding +
    'end;' + LineEnding +
    '' + LineEnding +
    'end.';

procedure T_008_PascalScript_Threading_Form.FormCreate(Sender: TObject);
begin
  FAutoTest := KitHasSwitch('autotest');
  FShotOK := False;
  FLock := SyncObjs.TCriticalSection.Create;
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
  var ACloseAction: TCloseAction);
var
  started: Int64;
begin
  { Detach the worker before the form disappears; the abort is cooperative, so
    pump the sync queue until OnDone has run. }
  if FThreadActive then
    begin
      Request_Stop;
      started := KitQpc;
      while FThreadActive and (KitMsSince(started) < 5000) do
        begin
          CheckThreadSync;
          Application.ProcessMessages;
          Sleep(1);
        end;
    end;
  if not FShotOK then
      Save_Screen_Shot;
  Save_Run_Log;
end;

procedure T_008_PascalScript_Threading_Form.FormDestroy(Sender: TObject);
begin
  Ui_Timer.Enabled := False;
  FLines.Free;
  FLock.Free;
end;

procedure T_008_PascalScript_Threading_Form.Build_Paths;
begin
  FDir := ExeFolder;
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
  { Called from both the worker and the UI thread: the load/append/save cycle
    runs under the same critical section as the output queue. Without it the
    second writer hits "file is in use" and LCL turns that into a modal dialog
    which freezes the demo - observed in the first screenshot of this port. A
    diagnostic must never interfere with the run, so the exception is swallowed
    after the lock is in place. }
  FLock.Enter;
  try
    try
      sl := TStringList.Create;
      try
        if FileExists(FDiagFile) then
            KitLoadText(FDiagFile, sl);
        sl.Add(Format('%.3f %s', [KitQpc / 1000000, AText]));
        KitSaveUtf8Text(FDiagFile, sl);
      finally
        sl.Free;
      end;
    except
      { best effort only }
    end;
  finally
    FLock.Leave;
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
    KitSaveUtf8Text(FScriptFile, sl);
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
    if KitLoadText(FScriptFile, sl) then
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
  FStartTick := KitQpc;
  FStopTick := 0;
  FThreadActive := True;
  Update_Status;
  Diag('start run');
  TCompute.RunM(nil, nil, @Worker_Run, @Worker_Done, @FIsRunning, @FIsExit);
end;

procedure T_008_PascalScript_Threading_Form.Worker_Run(Sender: TCompute);
var
  engine: TZPascalScriptEngine;
  ok: Boolean;
  excName: string;
begin
  engine := TZPascalScriptEngine.Create;
  ok := False;
  excName := '';
  try
    engine.OnOutput := @Worker_Output;
    FLock.Enter;
    FEngine := engine;
    FLock.Leave;
    Diag('worker: engine ready');

    ok := engine.Load(FSourceSnapshot);
    Diag('worker: load ok=' + KitBoolStr(ok));
    if ok then
      begin
        { On FPC the cooperative abort does not come back as Run := False: the
          interpreter raises out of Run and the exception would otherwise fly
          past this frame into TCompute, which swallows it, so the classification
          below would never run. Catch it, name it in the log, and let
          FAbortRequested decide what it means. }
        try
          ok := engine.Run('Go');
          Diag('worker: run returned ok=' + KitBoolStr(ok) + ' err=' + engine.LastError);
        except
          on E: Exception do
            begin
              excName := E.ClassName + ': ' + E.Message;
              ok := False;
              Diag('worker: run raised ' + excName);
            end;
        end;
      end;

    FLock.Enter;
    FEngine := nil;
    FRunOK := ok;
    { Abort is reported inconsistently by the engine: Run can return either True
      or False, or raise, depending on where the abort lands. Decide by our own
      flag instead of trusting the return value. }
    if FAbortRequested then
        FRunCancelled := True
    else if not ok then
      begin
        if excName <> '' then
            FRunError := excName
        else
            FRunError := engine.LastError;
      end;
    FLock.Leave;
  finally
    DisposeObject(engine);
  end;
end;

procedure T_008_PascalScript_Threading_Form.Worker_Done(Sender: TCompute);
begin
  Diag('worker done');
  FThreadActive := False;
  FFinished := True;
  FElapsedMS := KitMsSince(FStartTick);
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
      FStopTick := KitQpc;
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
        KitMemoAppendRaw(Output_Memo, pending[i]);
      end;
  finally
    pending.Free;
  end;

  Update_Status;

  if FAutoTest then
    begin
      if FThreadActive and (not FAbortRequested) and
         (KitMsSince(FStartTick) > 1200) then
        begin
          Diag('autotest: requesting stop after ' +
            IntToStr(Round(KitMsSince(FStartTick))) + ' ms');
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
          Diag('layout ' + KitBoolStr(FLayoutOK) + '/' +
            KitBoolStr(FLayoutAfterResizeOK) + ' | ' + Layout_Report);
          Save_Screen_Shot;
          Save_Run_Log;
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
      Status_Bar.Panels[2].Text := Format('%d ms', [Round(KitMsSince(FStartTick))])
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
  { Aligned child fills its container - see demo 005 for the VCL/LCL inset
    difference. }
  Result :=
    (Output_Group.Left = 0) and
    (Output_Group.Top = Tool_Panel.Height) and
    (Output_Group.Width = ClientWidth) and
    (Output_Group.Top + Output_Group.Height = Status_Bar.Top) and
    (Status_Bar.Top + Status_Bar.Height = ClientHeight) and
    (Output_Memo.Left = 0) and
    (Output_Memo.Top = 0) and
    (Output_Memo.Width = Output_Group.ClientWidth) and
    (Output_Memo.Height = Output_Group.ClientHeight);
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
    sl.Add('aborted    : ' + KitBoolStr(FAbortRequested));
    sl.Add('run ok     : ' + KitBoolStr(FRunOK));
    sl.Add('cancelled  : ' + KitBoolStr(FRunCancelled));
    if FRunError <> '' then
        sl.Add('error      : ' + FRunError);
    sl.Add('elapsed ms : ' + FormatFloat('0.000', FElapsedMS));
    sl.Add('thread done: ' + KitBoolStr(FFinished));
    sl.Add('last       : ' + FLastProgress);
    sl.Add('layout ok  : ' + KitBoolStr(FLayoutOK) +
      '   after resize: ' + KitBoolStr(FLayoutAfterResizeOK));
    sl.Add('layout     : ' + Layout_Report);
    sl.Add('screenshot : ' + KitBoolStr(FShotOK));
    sl.Add('');
    sl.Add('--- output ---');
    sl.AddStrings(Output_Memo.Lines);
    KitSaveUtf8Text(FLogFile, sl);
  finally
    sl.Free;
  end;
end;

procedure T_008_PascalScript_Threading_Form.Save_Screen_Shot;
begin
  if FShotFile = '' then
      Exit;
  FShotOK := KitSaveFormPng(Self, FShotFile);
end;

end.
