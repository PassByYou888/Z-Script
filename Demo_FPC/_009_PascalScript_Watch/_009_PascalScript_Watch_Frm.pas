unit _009_PascalScript_Watch_Frm;

{ -----------------------------------------------------------------------------
  Demo 009: Watch and Evaluate  (Lazarus / FPC port of
  S:\PascalScript_Demo\_009_PascalScript_Watch)

  Purpose : evaluate expressions and change variables while a script sits on a
            breakpoint - the classic "watch window" workflow.
              * the engine and the debugger live in a Z.Core TCompute worker;
              * WaitForHost is True, so the worker blocks inside the pause
                callback until the UI thread calls Continue;
              * EvaluateText / SetVariableExpression are called from the UI
                thread while the worker is parked, which the debugger supports
                exactly for this mode;
              * the pause snapshot travels as plain text through a critical
                section, so the UI never touches interpreter objects.
  Port    : LCL has no EM_LINEINDEX, so the pause highlight computes the
            character offset itself and logs want/got; SyncObjs.TCriticalSection
            is qualified (LCLType shadow); engine.Free became DisposeObject;
            memo writes go through the Kit; Diag is serialised on the demo lock
            because the worker logs through it too.
  Notes   : - "-autotest" stops on the marked line, evaluates a fixed set of
              expressions, rewrites one variable, continues to the end, then
              writes the log plus a screenshot and closes.
            - the whole demo is relocatable: the script is created next to the
              executable on first run and nothing outside that folder is read.
  ----------------------------------------------------------------------------- }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, StrUtils, LCLType, Graphics, Controls, Forms,
  StdCtrls, ExtCtrls, ComCtrls,
  SyncObjs,
  ZS.Core, ZS.PascalStrings, ZS.PascalScript.Engine, ZS.PascalScript.Runtime,
  ZS.PascalScript.Debugger,
  PascalScriptDemo.Kit;

type
  T_009_PascalScript_Watch_Form = class(TForm)
    Tool_Panel: TPanel;
    Run_Button: TButton;
    Continue_Button: TButton;
    Eval_Button: TButton;
    Assign_Button: TButton;
    Expr_Edit: TEdit;
    Hint_Label: TLabel;
    Source_Group: TGroupBox;
    Source_Memo: TMemo;
    Split_1: TSplitter;
    Right_Panel: TPanel;
    Watch_Group: TGroupBox;
    Watch_View: TListView;
    Split_H: TSplitter;
    Locals_Group: TGroupBox;
    Locals_View: TListView;
    Output_Group: TGroupBox;
    Output_Memo: TMemo;
    Status_Bar: TStatusBar;
    Ui_Timer: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormClose(Sender: TObject; var ACloseAction: TCloseAction);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure Run_ButtonClick(Sender: TObject);
    procedure Continue_ButtonClick(Sender: TObject);
    procedure Eval_ButtonClick(Sender: TObject);
    procedure Assign_ButtonClick(Sender: TObject);
    procedure Ui_TimerTimer(Sender: TObject);
  private
    FLock: SyncObjs.TCriticalSection;
    FWorkerOutput: TStringList;
    FPauseLines: TStringList;
    FPausePending: Boolean;
    FPauseReason: string;
    FDebugger: TZPSDebugger;
    FSourceSnapshot: string;
    FBreakLine: Integer;
    FCurrentLine: Integer;
    FThreadActive: Boolean;
    FFinished: Boolean;
    FRunOK: Boolean;
    FRunError: string;
    FElapsedMS: Double;
    FStartTick: Int64;
    FIsRunning: Boolean;
    FIsExit: Boolean;
    FPauseCount: Integer;
    FAutoTest: Boolean;
    FDiagOn: Boolean;
    FDir: string;
    FBase: string;
    FScriptFile: string;
    FLogFile: string;
    FShotFile: string;
    FDiagFile: string;
    FLayoutOK: Boolean;
    FLayoutAfterResizeOK: Boolean;
    FShotOK: Boolean;
    FLineSelectHint: string;
    FWatchLog: TStringList;
    procedure Build_Paths;
    procedure Ensure_Script_File;
    procedure Load_Source_File;
    procedure Thread_Run(Sender: TCompute);
    procedure Thread_Done(Sender: TCompute);
    procedure Worker_Output(const S: string);
    procedure Worker_Pause(Sender: TObject; AReason: TZPSDebugPauseReason);
    procedure Start_Debug;
    procedure Drain_Output;
    procedure Apply_Pause;
    procedure Select_Source_Line(ALine: Integer);
    procedure Update_Buttons;
    procedure Update_Status;
    function Enabled_Debugger: TZPSDebugger;
    function Do_Evaluate(const AExpression: string): string;
    function Do_Assign(const AName, AExpression: string): Boolean;
    procedure Add_Watch(const AExpression, AValue: string);
    procedure Auto_Watch_Session;
    procedure Continue_Run;
    function Layout_OK: Boolean;
    function Layout_Report: string;
    procedure Check_Layout_With_Resize;
    procedure Save_Run_Log;
    procedure Save_Screen_Shot;
    procedure Diag(const AText: string);
  public
  end;

var
  _009_PascalScript_Watch_Form: T_009_PascalScript_Watch_Form;

implementation

{$R *.lfm}

const
  CDefaultScript =
    'unit WatchScript;' + LineEnding +
    '' + LineEnding +
    'interface' + LineEnding +
    '' + LineEnding +
    'procedure Run;' + LineEnding +
    '' + LineEnding +
    'implementation' + LineEnding +
    '' + LineEnding +
    'procedure Run;' + LineEnding +
    'var' + LineEnding +
    '  i, s: Integer;' + LineEnding +
    '  tag: string;' + LineEnding +
    'begin' + LineEnding +
    '  s := 0;' + LineEnding +
    '  tag := ''watch'';' + LineEnding +
    '  for i := 1 to 6 do' + LineEnding +
    '    begin' + LineEnding +
    '      s := s + i * i; // watch here' + LineEnding +
    '      WriteLn(''step '' + IntToStr(i) + ''  s = '' + IntToStr(s));' + LineEnding +
    '    end;' + LineEnding +
    '  WriteLn(''final s = '' + IntToStr(s));' + LineEnding +
    'end;' + LineEnding +
    '' + LineEnding +
    'end.';

  { The expression list the self test evaluates on the first pause. Values are
    fixed, so the log can be compared between runs. }
  CAutoWatch: array[0..4] of string =
    ('i', 'i * 10', 's + 1', 'tag', 'i * i');

procedure T_009_PascalScript_Watch_Form.FormCreate(Sender: TObject);
var
  i: Integer;
begin
  FAutoTest := KitHasSwitch('autotest');
  FShotOK := False;
  FLock := SyncObjs.TCriticalSection.Create;
  FWorkerOutput := TStringList.Create;
  FPauseLines := TStringList.Create;
  FWatchLog := TStringList.Create;
  FPausePending := False;
  FDebugger := nil;
  FThreadActive := False;
  FFinished := False;
  FRunOK := False;
  FRunError := '';
  FCurrentLine := 0;
  FElapsedMS := 0;
  FPauseCount := 0;
  FBreakLine := 0;
  FIsRunning := False;
  FIsExit := False;
  FLayoutOK := False;
  FLayoutAfterResizeOK := False;

  Build_Paths;
  Ensure_Script_File;
  Load_Source_File;
  { LCL drops a selection when the memo loses focus; a paused line must stay
    visible while the user works the toolbar. }
  Source_Memo.HideSelection := False;

  { Pre-arm the breakpoint on the marked statement so the first pause is a real
    breakpoint hit rather than a bare step. }
  for i := 0 to Source_Memo.Lines.Count - 1 do
    if Pos('// watch here', Source_Memo.Lines[i]) > 0 then
      begin
        FBreakLine := i + 1;
        Break;
      end;

  Update_Buttons;
  Update_Status;
  Diag('form create autotest=' + KitBoolStr(FAutoTest) + ' break line=' +
    IntToStr(FBreakLine) + ' lines=' + IntToStr(Source_Memo.Lines.Count));
end;

procedure T_009_PascalScript_Watch_Form.FormShow(Sender: TObject);
begin
  Application.ProcessMessages;
  FLayoutOK := Layout_OK;
  if FAutoTest then
      Start_Debug;
end;

procedure T_009_PascalScript_Watch_Form.FormClose(Sender: TObject;
  var ACloseAction: TCloseAction);
var
  dbg: TZPSDebugger;
  startTick: Int64;
begin
  Diag('form close, thread active=' + KitBoolStr(FThreadActive));
  { Never let the worker outlive the form: the pause wait would keep it parked
    forever, so detach the debugger and pump until OnDone arrives. }
  if FThreadActive then
    begin
      dbg := Enabled_Debugger;
      if dbg <> nil then
          dbg.Stop;
      startTick := KitQpc;
      while FThreadActive and (KitMsSince(startTick) < 5000) do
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

procedure T_009_PascalScript_Watch_Form.FormDestroy(Sender: TObject);
begin
  Ui_Timer.Enabled := False;
  FWatchLog.Free;
  FPauseLines.Free;
  FWorkerOutput.Free;
  FLock.Free;
end;

procedure T_009_PascalScript_Watch_Form.Build_Paths;
begin
  FDir := ExeFolder;
  FBase := ChangeFileExt(ExtractFileName(ParamStr(0)), '');
  FScriptFile := FDir + FBase + '_script.pas';
  FLogFile := FDir + FBase + '_run.log';
  FShotFile := FDir + FBase + '_screen.png';
  FDiagFile := FDir + FBase + '_diag.log';
  FDiagOn := FAutoTest or KitHasSwitch('diag');
  if FDiagOn and FileExists(FDiagFile) then
      DeleteFile(FDiagFile);
end;

{ Called from the worker (Thread_Run, Worker_Pause) and from the UI thread, so
  the load/append/save cycle is serialised on the demo lock; without it the
  second writer gets "file is in use" and LCL raises a modal dialog. See 008. }
procedure T_009_PascalScript_Watch_Form.Diag(const AText: string);
var
  sl: TStringList;
begin
  if not FDiagOn then
      Exit;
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

procedure T_009_PascalScript_Watch_Form.Ensure_Script_File;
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

procedure T_009_PascalScript_Watch_Form.Load_Source_File;
var
  sl: TStringList;
begin
  if not FileExists(FScriptFile) then
      Exit;
  sl := TStringList.Create;
  try
    if KitLoadText(FScriptFile, sl) then
        Source_Memo.Lines.Assign(sl);
  finally
    sl.Free;
  end;
end;

function T_009_PascalScript_Watch_Form.Enabled_Debugger: TZPSDebugger;
begin
  FLock.Enter;
  try
    Result := FDebugger;
  finally
    FLock.Leave;
  end;
end;

procedure T_009_PascalScript_Watch_Form.Start_Debug;
begin
  if FThreadActive then
      Exit;
  FSourceSnapshot := Source_Memo.Text;
  Output_Memo.Clear;
  Watch_View.Items.Clear;
  Locals_View.Items.Clear;
  FWatchLog.Clear;
  FFinished := False;
  FRunOK := False;
  FRunError := '';
  FCurrentLine := 0;
  FElapsedMS := 0;
  FPauseCount := 0;
  FStartTick := KitQpc;
  FIsRunning := True;
  FIsExit := False;
  FThreadActive := True;
  Update_Buttons;
  Update_Status;
  Diag('start debug break=' + IntToStr(FBreakLine));
  TCompute.RunM(nil, nil, @Thread_Run, @Thread_Done, @FIsRunning, @FIsExit);
end;

procedure T_009_PascalScript_Watch_Form.Thread_Run(Sender: TCompute);
var
  engine: TZPascalScriptEngine;
  dbg: TZPSDebugger;
  ok: Boolean;
begin
  engine := TZPascalScriptEngine.Create;
  ok := False;
  try
    engine.OnOutput := @Worker_Output;
    ok := engine.Load(FSourceSnapshot);
    Diag('worker: load ok=' + KitBoolStr(ok));
    if ok then
      begin
        dbg := engine.Debugger;
        dbg.WaitForHost := True;
        { WaitTimeoutMs = 0 means "wait until the host answers"; a timeout would
          silently drop the pause while the user is still typing an expression. }
        dbg.WaitTimeoutMs := 0;
        dbg.OnPause := @Worker_Pause;
        if FBreakLine > 0 then
            dbg.AddBreakpointLine(FBreakLine);

        FLock.Enter;
        FDebugger := dbg;
        FLock.Leave;

        { A fresh debugger reports dsFinished, and a state change during the
          first frame enter would swallow a pending request, so ClearFinished is
          still required. StepInto is deliberately NOT armed here: a step stops
          on the very first statement of Run, which is before any local has a
          useful value, while the breakpoint below stops on the marked line. }
        dbg.ClearFinished;
        { Stop on the host thread tears the pause wait down; on FPC that surfaces
          as an exception out of Run, so it is caught and classified by the
          caller-owned stop flag instead of being left to unwind into TCompute. }
        try
          ok := engine.Run('Run');
          Diag('worker: run returned ok=' + KitBoolStr(ok) + ' err=' + engine.LastError);
        except
          on E: Exception do
            begin
              ok := False;
              Diag('worker: run raised ' + E.ClassName + ': ' + E.Message);
            end;
        end;
      end;

    FLock.Enter;
    FDebugger := nil;
    FRunOK := ok;
    if not ok then
        FRunError := engine.LastError;
    FLock.Leave;
  finally
    DisposeObject(engine);
  end;
end;

procedure T_009_PascalScript_Watch_Form.Thread_Done(Sender: TCompute);
begin
  Diag('thread done');
  FThreadActive := False;
  FFinished := True;
  FElapsedMS := KitMsSince(FStartTick);
  Update_Buttons;
  Update_Status;
end;

procedure T_009_PascalScript_Watch_Form.Worker_Output(const S: string);
begin
  FLock.Enter;
  try
    FWorkerOutput.Add(S);
  finally
    FLock.Leave;
  end;
end;

procedure T_009_PascalScript_Watch_Form.Worker_Pause(Sender: TObject;
  AReason: TZPSDebugPauseReason);
var
  dbg: TZPSDebugger;
  locals: TZPSDebugVariableList;
  varItem: TZPSDebugVariable;
  i: Integer;
begin
  { Runs on the worker thread inside the paused interpreter: publish text only. }
  dbg := TZPSDebugger(Sender);
  FLock.Enter;
  try
    FPauseLines.Clear;
    FPauseLines.Add(IntToStr(dbg.CurrentLine));
    case AReason of
      dprBreakpoint: FPauseReason := 'breakpoint';
      dprStep: FPauseReason := 'step';
      dprPauseRequest: FPauseReason := 'pause request';
    else
      FPauseReason := 'unknown';
    end;

    locals := dbg.GetLocals;
    if locals <> nil then
      try
        for i := 0 to locals.Count - 1 do
          begin
            varItem := TZPSDebugVariable(locals[i]);
            FPauseLines.Add('LOCAL|' + varItem.Name.Text + '|' +
              varItem.TypeName.Text + '|' + varItem.ValueText.Text);
          end;
      finally
        DisposeObject(locals);
      end;

    FPausePending := True;
    Diag('pause published line=' + IntToStr(dbg.CurrentLine) + ' reason=' +
      FPauseReason);
  finally
    FLock.Leave;
  end;
end;

procedure T_009_PascalScript_Watch_Form.Ui_TimerTimer(Sender: TObject);
begin
  { TCompute delivers OnDone through Z.Core's main-thread queue, which only runs
    when the main thread pumps it; CheckThreadSync covers both that queue and
    the plain post queue. }
  CheckThreadSync;
  Drain_Output;
  Apply_Pause;
  if FAutoTest and FFinished then
    begin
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

procedure T_009_PascalScript_Watch_Form.Drain_Output;
var
  pending: TStringList;
  i: Integer;
begin
  pending := TStringList.Create;
  try
    FLock.Enter;
    try
      pending.Assign(FWorkerOutput);
      FWorkerOutput.Clear;
    finally
      FLock.Leave;
    end;
    for i := 0 to pending.Count - 1 do
        { The engine already terminates every WriteLn with CRLF. }
        KitMemoAppendRaw(Output_Memo, pending[i]);
  finally
    pending.Free;
  end;
end;

procedure T_009_PascalScript_Watch_Form.Apply_Pause;
var
  snapshot: TStringList;
  i: Integer;
  line: Integer;
  a, b, c: string;
  item: TListItem;
  pending: Boolean;
begin
  snapshot := TStringList.Create;
  try
    FLock.Enter;
    try
      pending := FPausePending;
      if pending then
        begin
          snapshot.Assign(FPauseLines);
          FPausePending := False;
        end;
    finally
      FLock.Leave;
    end;
    if not pending then
        Exit;

    line := StrToIntDef(snapshot[0], 0);
    Locals_View.Items.Clear;
    for i := 1 to snapshot.Count - 1 do
      if LeftStr(snapshot[i], 6) = 'LOCAL|' then
        begin
          a := Copy(snapshot[i], 7, MaxInt);        { name|type|value }
          b := a;
          c := '';
          if Pos('|', a) > 0 then
            begin
              b := Copy(a, 1, Pos('|', a) - 1);
              c := Copy(a, Pos('|', a) + 1, MaxInt);
            end;
          item := Locals_View.Items.Add;
          item.Caption := b;
          if Pos('|', c) > 0 then
            begin
              item.SubItems.Add(Copy(c, 1, Pos('|', c) - 1));
              item.SubItems.Add(Copy(c, Pos('|', c) + 1, MaxInt));
            end
          else
            begin
              item.SubItems.Add('');
              item.SubItems.Add(c);
            end;
        end;

    Inc(FPauseCount);
    FCurrentLine := line;
    Select_Source_Line(line);
    Update_Buttons;
    Update_Status;
    Status_Bar.Panels[0].Text := Format('paused at line %d (%s), pause #%d',
      [line, FPauseReason, FPauseCount]);
    Diag('apply pause line=' + IntToStr(line) + ' locals=' +
      IntToStr(Locals_View.Items.Count));

    if FAutoTest then
      begin
        if FPauseCount = 1 then
            Auto_Watch_Session;
        Continue_Run;
      end;
  finally
    snapshot.Free;
  end;
end;

procedure T_009_PascalScript_Watch_Form.Select_Source_Line(ALine: Integer);
var
  idx, i, startPos, len: Integer;
begin
  idx := ALine - 1;
  if (idx < 0) or (idx >= Source_Memo.Lines.Count) then
      Exit;
  { LCL has no EM_LINEINDEX: accumulate the CRLF-separated offset and verify the
    result through CaretPos, so a wrong separator shows up as want<>got. }
  startPos := 0;
  for i := 0 to idx - 1 do
      startPos := startPos + Length(Source_Memo.Lines[i]) + 2;
  len := Length(Source_Memo.Lines[idx]);
  Source_Memo.SelStart := startPos;
  Source_Memo.SelLength := len;
  FLineSelectHint := Format('line select: want=%d got=%d',
    [ALine, Source_Memo.CaretPos.Y + 1]);
  Diag(FLineSelectHint);
end;

function T_009_PascalScript_Watch_Form.Do_Evaluate(const AExpression: string): string;
var
  dbg: TZPSDebugger;
  v: TP_String;
begin
  Result := '';
  dbg := Enabled_Debugger;
  if dbg = nil then
    begin
      Result := '(not paused)';
      Exit;
    end;
  v := dbg.EvaluateText(AExpression);
  { TPascalString on FPC: read .Text, never cast it to string. }
  Result := v.Text;
  if (Result = '') and (dbg.LastError <> '') then
      Result := 'error: ' + dbg.LastError;
end;

function T_009_PascalScript_Watch_Form.Do_Assign(const AName,
  AExpression: string): Boolean;
var
  dbg: TZPSDebugger;
begin
  Result := False;
  dbg := Enabled_Debugger;
  if dbg = nil then
      Exit;
  Result := dbg.SetVariableExpression(AName, AExpression);
  if not Result then
      Diag('assign failed ' + AName + ' = ' + AExpression + ' : ' + dbg.LastError);
end;

procedure T_009_PascalScript_Watch_Form.Add_Watch(const AExpression, AValue: string);
var
  item: TListItem;
begin
  item := Watch_View.Items.Add;
  item.Caption := AExpression;
  item.SubItems.Add(AValue);
  item.MakeVisible(False);
  FWatchLog.Add(AExpression + ' = ' + AValue);
end;

procedure T_009_PascalScript_Watch_Form.Auto_Watch_Session;
var
  i: Integer;
  value: string;
begin
  { Fixed, reproducible walk through the debugger API: read a few expressions,
    then rewrite one variable and read it back. }
  for i := Low(CAutoWatch) to High(CAutoWatch) do
    begin
      value := Do_Evaluate(CAutoWatch[i]);
      Add_Watch(CAutoWatch[i], value);
      Diag('watch "' + CAutoWatch[i] + '" -> "' + value + '"');
    end;

  { s is an integer local in the script frame; the expression form allows the
    new value to be computed from the old one instead of hard-coding a literal. }
  if Do_Assign('s', 's + 100') then
    begin
      value := Do_Evaluate('s');
      Add_Watch('s := s + 100  then s', value);
      Diag('assign s := s + 100 -> "' + value + '"');
    end
  else
    Add_Watch('s := s + 100', '(failed)');
end;

procedure T_009_PascalScript_Watch_Form.Continue_Run;
var
  dbg: TZPSDebugger;
begin
  dbg := Enabled_Debugger;
  if dbg = nil then
      Exit;
  dbg.Continue;
end;

procedure T_009_PascalScript_Watch_Form.Run_ButtonClick(Sender: TObject);
begin
  Start_Debug;
end;

procedure T_009_PascalScript_Watch_Form.Continue_ButtonClick(Sender: TObject);
begin
  Continue_Run;
end;

procedure T_009_PascalScript_Watch_Form.Eval_ButtonClick(Sender: TObject);
var
  expr, value: string;
begin
  expr := Trim(Expr_Edit.Text);
  if expr = '' then
      Exit;
  value := Do_Evaluate(expr);
  Add_Watch(expr, value);
end;

procedure T_009_PascalScript_Watch_Form.Assign_ButtonClick(Sender: TObject);
var
  { "Text" is declared in unit Controls, so the local must use another name. }
  input, varName, expr: string;
begin
  { "name = expression" - the left side is the variable, the right side is any
    expression the interpreter can evaluate in the current frame. }
  input := Trim(Expr_Edit.Text);
  if Pos('=', input) <= 0 then
    begin
      Add_Watch(input, '(use "name = expr")');
      Exit;
    end;
  varName := Trim(Copy(input, 1, Pos('=', input) - 1));
  expr := Trim(Copy(input, Pos('=', input) + 1, MaxInt));
  if (varName = '') or (expr = '') then
    begin
      Add_Watch(input, '(use "name = expr")');
      Exit;
    end;
  if Do_Assign(varName, expr) then
      Add_Watch(input, 'ok, ' + varName + ' = ' + Do_Evaluate(varName))
  else
      Add_Watch(input, 'failed: ' + Do_Evaluate(varName));
end;

procedure T_009_PascalScript_Watch_Form.Update_Buttons;
begin
  Run_Button.Enabled := not FThreadActive;
  Continue_Button.Enabled := FThreadActive and (FPauseCount > 0);
  Eval_Button.Enabled := FThreadActive and (FPauseCount > 0);
  Assign_Button.Enabled := FThreadActive and (FPauseCount > 0);
end;

procedure T_009_PascalScript_Watch_Form.Update_Status;
var
  stateText: string;
begin
  if not FThreadActive and not FFinished then
      stateText := 'idle'
  else if FThreadActive and (FPauseCount = 0) then
      stateText := 'starting'
  else if FThreadActive then
      stateText := 'paused'
  else if FRunOK then
      stateText := 'finished'
  else
      stateText := 'error: ' + FRunError;

  Status_Bar.Panels[0].Text := 'state: ' + stateText;
  Status_Bar.Panels[1].Text := Format('pauses: %d   line: %d   watch: %d',
    [FPauseCount, FCurrentLine, Watch_View.Items.Count]);
  if FThreadActive then
      Status_Bar.Panels[2].Text := Format('%d ms', [Round(KitMsSince(FStartTick))])
  else
      Status_Bar.Panels[2].Text := Format('%.0f ms', [FElapsedMS]);
end;

procedure T_009_PascalScript_Watch_Form.FormKeyDown(Sender: TObject;
  var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_F9:
      begin
        Key := 0;
        Run_ButtonClick(nil);
      end;
    VK_F10:
      begin
        Key := 0;
        Continue_ButtonClick(nil);
      end;
  end;
end;

function T_009_PascalScript_Watch_Form.Layout_OK: Boolean;
begin
  { Aligned children are asserted as filling their container - see demo 005 for
    the VCL 2 px group box inset versus LCL's client rect origin. }
  Result :=
    (Tool_Panel.Left = 0) and
    (Tool_Panel.Top = 0) and
    (Tool_Panel.Width = ClientWidth) and
    (Source_Group.Left = 0) and
    (Source_Group.Top = Tool_Panel.Height) and
    (Source_Group.Width = 560) and
    (Source_Group.Top + Source_Group.Height = Output_Group.Top) and
    (Split_1.Left = Source_Group.Width) and
    (Split_1.Height = Source_Group.Height) and
    (Right_Panel.Left = Split_1.Left + Split_1.Width) and
    (Right_Panel.Top = Source_Group.Top) and
    (Right_Panel.Width = ClientWidth - Right_Panel.Left) and
    (Right_Panel.Height = Source_Group.Height) and
    (Watch_Group.Left = 0) and
    (Watch_Group.Top = 0) and
    (Watch_Group.Width = Right_Panel.ClientWidth) and
    (Split_H.Top = Watch_Group.Top + Watch_Group.Height) and
    (Locals_Group.Top = Split_H.Top + Split_H.Height) and
    (Locals_Group.Width = Watch_Group.Width) and
    (Locals_Group.Top + Locals_Group.Height = Right_Panel.ClientHeight) and
    (Output_Group.Left = 0) and
    (Output_Group.Width = ClientWidth) and
    (Output_Group.Top + Output_Group.Height = Status_Bar.Top) and
    (Status_Bar.Top + Status_Bar.Height = ClientHeight) and
    (Source_Memo.Left = 0) and
    (Source_Memo.Top = 0) and
    (Source_Memo.Width = Source_Group.ClientWidth) and
    (Source_Memo.Height = Source_Group.ClientHeight) and
    (Output_Memo.Left = 0) and
    (Output_Memo.Top = 0) and
    (Output_Memo.Width = Output_Group.ClientWidth) and
    (Output_Memo.Height = Output_Group.ClientHeight) and
    (Watch_View.Left = 0) and
    (Watch_View.Top = 0) and
    (Watch_View.Width = Watch_Group.ClientWidth) and
    (Watch_View.Height = Watch_Group.ClientHeight) and
    (Locals_View.Left = 0) and
    (Locals_View.Top = 0) and
    (Locals_View.Width = Locals_Group.ClientWidth) and
    (Locals_View.Height = Locals_Group.ClientHeight);
end;

function T_009_PascalScript_Watch_Form.Layout_Report: string;
begin
  Result := Format
    ('client=%dx%d toolbar=%d status=%d output=%d..%d | source=%d..%d h=%d | ' +
     'split=%d | right=%d..%d h=%d | watch=%d..%d | locals=%d..%d | memo=%d..%d/%d..%d',
    [ClientWidth, ClientHeight, Tool_Panel.Height, Status_Bar.Top,
     Output_Group.Top, Output_Group.Top + Output_Group.Height,
     Source_Group.Left, Source_Group.Left + Source_Group.Width, Source_Group.Height,
     Split_1.Width,
     Right_Panel.Left, Right_Panel.Left + Right_Panel.Width, Right_Panel.Height,
     Watch_Group.Top, Watch_Group.Top + Watch_Group.Height,
     Locals_Group.Top, Locals_Group.Top + Locals_Group.Height,
     Source_Memo.Left, Source_Memo.Left + Source_Memo.Width,
     Source_Memo.Top, Source_Memo.Top + Source_Memo.Height]);
end;

procedure T_009_PascalScript_Watch_Form.Check_Layout_With_Resize;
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
  Height := 900;
  Application.ProcessMessages;
  FLayoutAfterResizeOK := Layout_OK;
  Width := w0;
  Height := h0;
  Application.ProcessMessages;
end;

procedure T_009_PascalScript_Watch_Form.Save_Run_Log;
var
  sl: TStringList;
  i: Integer;
begin
  if FLogFile = '' then
      Exit;
  sl := TStringList.Create;
  try
    sl.Add('PascalScript 009 - Watch and Evaluate');
    sl.Add('time       : ' + DateTimeToStr(Now));
    sl.Add('exe        : ' + ExtractFileName(ParamStr(0)));
    sl.Add('script     : ' + ExtractFileName(FScriptFile));
    sl.Add('break line : ' + IntToStr(FBreakLine));
    sl.Add('pauses     : ' + IntToStr(FPauseCount));
    sl.Add('run ok     : ' + KitBoolStr(FRunOK));
    if FRunError <> '' then
        sl.Add('error      : ' + FRunError);
    sl.Add('elapsed ms : ' + FormatFloat('0.000', FElapsedMS));
    sl.Add('locals     : ' + IntToStr(Locals_View.Items.Count));
    sl.Add('watches    : ' + IntToStr(Watch_View.Items.Count));
    sl.Add('line sel   : ' + FLineSelectHint);
    sl.Add('layout ok  : ' + KitBoolStr(FLayoutOK) +
      '   after resize: ' + KitBoolStr(FLayoutAfterResizeOK));
    sl.Add('layout     : ' + Layout_Report);
    sl.Add('screenshot : ' + KitBoolStr(FShotOK));
    sl.Add('');
    sl.Add('--- watch results ---');
    for i := 0 to FWatchLog.Count - 1 do
        sl.Add('  ' + FWatchLog[i]);
    sl.Add('');
    sl.Add('--- locals at last pause ---');
    for i := 0 to Locals_View.Items.Count - 1 do
        sl.Add(Format('  %s : %s = %s', [Locals_View.Items[i].Caption,
          Locals_View.Items[i].SubItems[0], Locals_View.Items[i].SubItems[1]]));
    sl.Add('');
    sl.Add('--- output ---');
    sl.AddStrings(Output_Memo.Lines);
    KitSaveUtf8Text(FLogFile, sl);
  finally
    sl.Free;
  end;
end;

procedure T_009_PascalScript_Watch_Form.Save_Screen_Shot;
begin
  if FShotFile = '' then
      Exit;
  FShotOK := KitSaveFormPng(Self, FShotFile);
end;

end.
