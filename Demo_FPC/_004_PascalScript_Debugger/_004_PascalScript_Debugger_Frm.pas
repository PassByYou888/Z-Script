unit _004_PascalScript_Debugger_Frm;

{ -----------------------------------------------------------------------------
  Demo 004: PascalScript Step Debugger  (Lazarus / FPC port of
  S:\PascalScript_Demo\_004_PascalScript_Debugger)

  Purpose : drive the tree-walk debugger from an LCL window.
              * the script runs in a Z.Core TCompute worker thread;
              * every engine/interpreter/debugger object is created and freed in
                that worker, following the one-engine-per-thread rule;
              * the worker publishes pause snapshots through a critical section
                and the UI timer consumes them, so no LCL object is touched from
                the worker;
              * Continue / Step* are called from the UI thread, which the
                debugger explicitly supports when WaitForHost is True.
  Port    : four Delphi-only constructs had to be replaced, everything else is
            the original logic.
              1. EM_LINEINDEX / EM_LINEFROMCHAR do not exist in LCL: the caret is
                 placed by summing line lengths and the current line is read from
                 TCustomEdit.CaretPos. The run log records want/got so a wrong
                 offset would be visible instead of silently mis-highlighting.
              2. TArray<Integer> became a local dynamic array type.
              3. GetTickCount became KitQpc (microseconds, printed as ms).
              4. engine.Free in the worker became DisposeObject.
  Notes   : - "-autotest" steps over a few statements, then continues, writes
              the log plus a screenshot and closes.
            - "-diag" writes <exe>_diag.log with the worker/UI hand-shake trace.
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
  TIntArray = array of Integer;

  T_004_PascalScript_Debugger_Form = class(TForm)
    Source_Memo: TMemo;
    Right_Panel: TPanel;
    Stack_Group: TGroupBox;
    Stack_View: TListView;
    Locals_Group: TGroupBox;
    Locals_View: TListView;
    Break_Group: TGroupBox;
    Break_List: TListBox;
    Output_Splitter: TSplitter;
    Output_Memo: TMemo;
    Status_Bar: TStatusBar;
    Tool_Panel: TPanel;
    Run_Button: TButton;
    Step_Into_Button: TButton;
    Step_Over_Button: TButton;
    Step_Out_Button: TButton;
    Break_Button: TButton;
    Clear_Break_Button: TButton;
    Hint_Label: TLabel;
    Ui_Timer: TTimer;
    Auto_Close_Timer: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormClose(Sender: TObject; var ACloseAction: TCloseAction);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure Run_ButtonClick(Sender: TObject);
    procedure Step_Into_ButtonClick(Sender: TObject);
    procedure Step_Over_ButtonClick(Sender: TObject);
    procedure Step_Out_ButtonClick(Sender: TObject);
    procedure Break_ButtonClick(Sender: TObject);
    procedure Clear_Break_ButtonClick(Sender: TObject);
    procedure Ui_TimerTimer(Sender: TObject);
    procedure Auto_Close_TimerTimer(Sender: TObject);
  private
    { LCLType declares "TCriticalSection = PtrUInt" for widgetset handles, and a
      unit listed after SyncObjs shadows it, so the type is qualified here. }
    FLock: SyncObjs.TCriticalSection;
    FWorkerOutput: TStringList;
    FPauseLines: TStringList;
    FPausePending: Boolean;
    FPauseReason: string;
    FDebugger: TZPSDebugger;
    FSourceSnapshot: string;
    FBreakSnapshot: TIntArray;
    FThreadActive: Boolean;
    FIsRunning: Boolean;
    FIsExit: Boolean;
    FFinished: Boolean;
    FRunOK: Boolean;
    FRunError: string;
    FStartTick: Int64;
    FElapsedMS: Double;
    FCurrentLine: Integer;
    FDir: string;
    FBase: string;
    FScriptFile: string;
    FLogFile: string;
    FShotFile: string;
    FDiagFile: string;
    FDiagOn: Boolean;
    FAutoTest: Boolean;
    FShotOK: Boolean;
    FAutoSteps: Integer;
    FAutoResumes: Integer;
    FLayoutOK: Boolean;
    FLayoutAfterResizeOK: Boolean;
    FLineSelectHint: string;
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
    procedure Refresh_Break_List;
    procedure Update_Buttons;
    procedure Update_Status;
    procedure Auto_Drive;
    function Enabled_Debugger: TZPSDebugger;
    procedure Save_Run_Log;
    procedure Save_Screen_Shot;
    function Layout_OK: Boolean;
    function Layout_Report: string;
    procedure Check_Layout_With_Resize;
    procedure Diag(const AText: string);
  public
  end;

var
  _004_PascalScript_Debugger_Form: T_004_PascalScript_Debugger_Form;

implementation

{$R *.lfm}

const
  CDefaultScript =
    'unit DebugScript;' + LineEnding +
    '' + LineEnding +
    'interface' + LineEnding +
    '' + LineEnding +
    'function Fib(N: Integer): Integer;' + LineEnding +
    'procedure Run;' + LineEnding +
    '' + LineEnding +
    'implementation' + LineEnding +
    '' + LineEnding +
    'function Fib(N: Integer): Integer;' + LineEnding +
    'begin' + LineEnding +
    '  if N < 2 then' + LineEnding +
    '      Result := N' + LineEnding +
    '  else' + LineEnding +
    '      Result := Fib(N - 1) + Fib(N - 2);' + LineEnding +
    'end;' + LineEnding +
    '' + LineEnding +
    'procedure Run;' + LineEnding +
    'var' + LineEnding +
    '  i, s: Integer;' + LineEnding +
    'begin' + LineEnding +
    '  s := 0;' + LineEnding +
    '  for i := 1 to 6 do' + LineEnding +
    '    begin' + LineEnding +
    '      s := s + Fib(i); // stop here' + LineEnding +
    '      WriteLn(''fib('' + IntToStr(i) + '') = '' + IntToStr(Fib(i)));' + LineEnding +
    '    end;' + LineEnding +
    '  WriteLn(''sum = '' + IntToStr(s));' + LineEnding +
    'end;' + LineEnding +
    '' + LineEnding +
    'end.';

{ Small text helpers. The pause snapshot is a plain "TAG|field|field" line
  format, so a single split against the first delimiter is enough. Note the
  argument order: delimiter first, text second. }
function Left_Of(const ADelimiter, AText: string): string;
var
  p: Integer;
begin
  p := Pos(ADelimiter, AText);
  if p <= 0 then
      Result := Trim(AText)
  else
      Result := Trim(Copy(AText, 1, p - 1));
end;

function Right_Of(const ADelimiter, AText: string): string;
var
  p: Integer;
begin
  p := Pos(ADelimiter, AText);
  if p <= 0 then
      Result := ''
  else
      Result := Copy(AText, p + Length(ADelimiter), MaxInt);
end;

procedure T_004_PascalScript_Debugger_Form.FormCreate(Sender: TObject);
var
  i: Integer;
begin
  FAutoTest := KitHasSwitch('autotest');
  FShotOK := False;
  FLock := TCriticalSection.Create;
  FWorkerOutput := TStringList.Create;
  FPauseLines := TStringList.Create;
  FPausePending := False;
  FDebugger := nil;
  FThreadActive := False;
  FFinished := False;
  FRunOK := False;
  FCurrentLine := 0;
  FElapsedMS := 0;
  FAutoSteps := 0;
  FAutoResumes := 0;
  FLayoutOK := False;
  FLayoutAfterResizeOK := False;

  Build_Paths;
  Ensure_Script_File;
  Load_Source_File;

  { A debugger is only useful if the paused line stays visible while the user
    works the toolbar; the default hides the selection as soon as the memo
    loses focus. }
  Source_Memo.HideSelection := False;

  { Pre-set one breakpoint on the marked line so the first run shows a real
    breakpoint hit instead of a bare step. }
  for i := 0 to Source_Memo.Lines.Count - 1 do
    if Pos('// stop here', Source_Memo.Lines[i]) > 0 then
      begin
        Break_List.Items.Add(Format('%d: %s', [i + 1, Trim(Source_Memo.Lines[i])]));
        Break_List.ItemIndex := Break_List.Items.Count - 1;
      end;

  Refresh_Break_List;
  Update_Buttons;
  Update_Status;

  Diag('form create done autotest=' + KitBoolStr(FAutoTest) +
    ' lines=' + IntToStr(Source_Memo.Lines.Count) +
    ' breakpoints=' + IntToStr(Break_List.Items.Count));
end;

procedure T_004_PascalScript_Debugger_Form.FormShow(Sender: TObject);
begin
  { The debug session is started from OnShow: the worker needs a mapped window
    (its snapshots land in memos) and the layout must be final before it is
    measured. }
  if FAutoTest then
    begin
      FAutoSteps := 8;
      Start_Debug;
    end;
  Check_Layout_With_Resize;
end;

procedure T_004_PascalScript_Debugger_Form.FormClose(Sender: TObject;
  var ACloseAction: TCloseAction);
var
  startTick: Int64;
  dbg: TZPSDebugger;
begin
  Diag('form close, thread active=' + KitBoolStr(FThreadActive));
  { Never let the worker outlive the form: detach the debugger, then pump the
    message loop until the thread's OnDone has run. }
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

procedure T_004_PascalScript_Debugger_Form.FormDestroy(Sender: TObject);
begin
  Ui_Timer.Enabled := False;
  FWorkerOutput.Free;
  FPauseLines.Free;
  FLock.Free;
end;

procedure T_004_PascalScript_Debugger_Form.Build_Paths;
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

{ Append-only trace used while validating the worker/UI hand-shake. It stays
  silent unless -autotest or -diag is present, so a normal run writes nothing.
  It is called from the worker (Thread_Run, Worker_Pause) and from the UI
  thread, so the load/append/save cycle is serialised on the same critical
  section as the pause queue; without it the second writer gets "file is in
  use", and LCL turns that into a modal dialog that freezes the debugger (the
  same defect was reproduced and fixed in demo 008). }
procedure T_004_PascalScript_Debugger_Form.Diag(const AText: string);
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

procedure T_004_PascalScript_Debugger_Form.Ensure_Script_File;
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

procedure T_004_PascalScript_Debugger_Form.Load_Source_File;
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

function T_004_PascalScript_Debugger_Form.Enabled_Debugger: TZPSDebugger;
begin
  FLock.Enter;
  try
    Result := FDebugger;
  finally
    FLock.Leave;
  end;
end;

procedure T_004_PascalScript_Debugger_Form.Start_Debug;
var
  i, line: Integer;
  sl: TStringList;
begin
  if FThreadActive then
      Exit;

  FSourceSnapshot := Source_Memo.Text;

  sl := TStringList.Create;
  try
    for i := 0 to Break_List.Items.Count - 1 do
      begin
        line := StrToIntDef(Trim(Left_Of(':', Break_List.Items[i])), 0);
        if line > 0 then
            sl.Add(IntToStr(line));
      end;
    SetLength(FBreakSnapshot, sl.Count);
    for i := 0 to sl.Count - 1 do
        FBreakSnapshot[i] := StrToIntDef(sl[i], 0);
  finally
    sl.Free;
  end;

  Output_Memo.Clear;
  Locals_View.Items.Clear;
  Stack_View.Items.Clear;
  FFinished := False;
  FRunOK := False;
  FRunError := '';
  FCurrentLine := 0;
  FElapsedMS := 0;
  FStartTick := KitQpc;
  FIsRunning := True;
  FIsExit := False;
  FThreadActive := True;
  Update_Buttons;
  Update_Status;
  Diag('start_debug breaks=' + IntToStr(Length(FBreakSnapshot)));
  { Defect 9 workaround, same as the Delphi demo: the worker is started after
    the window has a handle, which is why Start_Debug is called from OnShow. }
  TCompute.RunM(nil, nil, @Thread_Run, @Thread_Done, @FIsRunning, @FIsExit);
end;

procedure T_004_PascalScript_Debugger_Form.Thread_Run(Sender: TCompute);
var
  engine: TZPascalScriptEngine;
  dbg: TZPSDebugger;
  ok: Boolean;
  i: Integer;
begin
  engine := TZPascalScriptEngine.Create;
  try
    Diag('worker: engine created');
    engine.OnOutput := @Worker_Output;
    ok := engine.Load(FSourceSnapshot);
    Diag('worker: load ok=' + KitBoolStr(ok));
    if ok then
      begin
        dbg := engine.Debugger;
        dbg.WaitForHost := True;
        dbg.WaitTimeoutMs := 0;
        dbg.OnPause := @Worker_Pause;
        Diag('worker: debugger ready');
        for i := 0 to High(FBreakSnapshot) do
          if FBreakSnapshot[i] > 0 then
              dbg.AddBreakpointLine(FBreakSnapshot[i]);

        FLock.Enter;
        FDebugger := dbg;
        FLock.Leave;

        { The debugger treats a freshly created state as "finished", and a frame
          enter resets any armed step mode in that state. ClearFinished first so
          the step request survives the first deFrameEnter and stops on the very
          first statement. }
        dbg.ClearFinished;
        dbg.StepInto;
        Diag('worker: stepinto armed, entering run');
        ok := engine.Run('Run');
        Diag('worker: run returned ok=' + KitBoolStr(ok) + ' err=' + engine.LastError);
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

procedure T_004_PascalScript_Debugger_Form.Thread_Done(Sender: TCompute);
begin
  { OnDone of TCompute.RunM is executed on the main thread. }
  Diag('thread done');
  FThreadActive := False;
  FFinished := True;
  FElapsedMS := KitMsSince(FStartTick);
  Update_Buttons;
  Update_Status;
end;

procedure T_004_PascalScript_Debugger_Form.Worker_Output(const S: string);
begin
  FLock.Enter;
  try
    FWorkerOutput.Add(S);
  finally
    FLock.Leave;
  end;
end;

procedure T_004_PascalScript_Debugger_Form.Worker_Pause(Sender: TObject;
  AReason: TZPSDebugPauseReason);
var
  dbg: TZPSDebugger;
  frame: TZPSDebugFrame;
  locals: TZPSDebugVariableList;
  stack: TZPSDebugFrameInfoList;
  varItem: TZPSDebugVariable;
  frameItem: TZPSDebugFrameInfo;
  i: Integer;
begin
  { Runs inside the paused interpreter, i.e. on the worker thread. Only plain
    text is published; the UI never receives engine objects. }
  dbg := TZPSDebugger(Sender);
  FLock.Enter;
  try
    FPauseLines.Clear;
    FPauseLines.Add(IntToStr(dbg.CurrentLine));

    { TZPSDebugFrame is owned by the interpreter and exposes only Name (the
      frame label); per-frame method names come from GetCallStack below. The
      property is hoisted into a local because FPC cannot take a property of a
      function result. }
    frame := dbg.CurrentFrame;
    if frame <> nil then
        FPauseLines.Add('METHOD|' + frame.Name.Text)
    else
        FPauseLines.Add('METHOD|(none)');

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

    stack := dbg.GetCallStack;
    if stack <> nil then
      try
        for i := 0 to stack.Count - 1 do
          begin
            frameItem := TZPSDebugFrameInfo(stack[i]);
            FPauseLines.Add('FRAME|' + frameItem.MethodName.Text + '|' +
              IntToStr(frameItem.Line));
          end;
      finally
        DisposeObject(stack);
      end;

    FPausePending := True;
    Diag('pause published line=' + IntToStr(dbg.CurrentLine) + ' reason=' + FPauseReason);
  finally
    FLock.Leave;
  end;
end;

procedure T_004_PascalScript_Debugger_Form.Ui_TimerTimer(Sender: TObject);
begin
  { Z.Core marshals TCompute.OnDone through its thread-synchronise queue, which
    the main thread has to pump explicitly; CheckThreadSync also drains the
    plain post queue, so one call covers both. }
  CheckThreadSync;
  Drain_Output;
  Apply_Pause;
  if FAutoTest and FFinished then
    begin
      Ui_Timer.Enabled := False;
      Auto_Close_Timer.Enabled := True;
    end;
end;

procedure T_004_PascalScript_Debugger_Form.Drain_Output;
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
        KitMemoAppendRaw(Output_Memo, pending[i]);
  finally
    pending.Free;
  end;
end;

procedure T_004_PascalScript_Debugger_Form.Apply_Pause;
var
  snapshot: TStringList;
  i: Integer;
  line: Integer;
  methodText, prefix, a, b, c: string;
  item: TListItem;
  frameIndex: Integer;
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
    methodText := '(none)';
    Locals_View.Items.Clear;
    Stack_View.Items.Clear;
    frameIndex := 0;

    for i := 1 to snapshot.Count - 1 do
      begin
        prefix := Left_Of('|', snapshot[i]);
        if prefix = 'METHOD' then
            methodText := Right_Of('|', snapshot[i])
        else if prefix = 'LOCAL' then
          begin
            a := Right_Of('|', snapshot[i]);            { name|type|value }
            b := Left_Of('|', a);                     { name }
            c := Right_Of('|', a);                      { type|value }
            item := Locals_View.Items.Add;
            item.Caption := b;
            item.SubItems.Add(Left_Of('|', c));
            item.SubItems.Add(Right_Of('|', c));
          end
        else if prefix = 'FRAME' then
          begin
            a := Right_Of('|', snapshot[i]);            { method|line }
            item := Stack_View.Items.Add;
            item.Caption := IntToStr(frameIndex);
            item.SubItems.Add(Left_Of('|', a));
            item.SubItems.Add(Right_Of('|', a));
            Inc(frameIndex);
          end;
      end;

    FCurrentLine := line;
    Diag('apply pause line=' + IntToStr(line) + ' locals=' +
      IntToStr(Locals_View.Items.Count) + ' frames=' + IntToStr(Stack_View.Items.Count));
    Select_Source_Line(line);
    Update_Buttons;
    Update_Status;
    Status_Bar.Panels[0].Text := Format('paused at line %d in %s (%s)',
      [line, methodText, FPauseReason]);

    Auto_Drive;
  finally
    snapshot.Free;
  end;
end;

procedure T_004_PascalScript_Debugger_Form.Select_Source_Line(ALine: Integer);
var
  idx, i, startPos, len: Integer;
begin
  idx := ALine - 1;
  if (idx < 0) or (idx >= Source_Memo.Lines.Count) then
      Exit;
  { LCL has no EM_LINEINDEX, so the character offset of the line start is
    accumulated here. The memo stores CRLF between lines on Windows; the result
    is read back through CaretPos and written to the log, so a wrong assumption
    about the separator shows up as want<>got instead of a silent mis-highlight. }
  startPos := 0;
  for i := 0 to idx - 1 do
      startPos := startPos + Length(Source_Memo.Lines[i]) + 2;
  len := Length(Source_Memo.Lines[idx]);
  Source_Memo.SelStart := startPos;
  Source_Memo.SelLength := len;
  FLineSelectHint := Format('line select: want=%d got=%d', [ALine, Source_Memo.CaretPos.Y + 1]);
  Diag(FLineSelectHint);
end;

procedure T_004_PascalScript_Debugger_Form.Auto_Drive;
var
  dbg: TZPSDebugger;
begin
  if not FAutoTest then
      Exit;
  dbg := Enabled_Debugger;
  if dbg = nil then
      Exit;
  if FAutoSteps > 0 then
    begin
      Dec(FAutoSteps);
      Diag('auto: stepover left=' + IntToStr(FAutoSteps));
      dbg.StepOver;
    end
  else if FAutoResumes < 64 then
    begin
      { Every further pause (breakpoint hits included) is resumed, with a hard
        guard so a script that never terminates cannot spin the demo forever. }
      Inc(FAutoResumes);
      Diag('auto: continue ' + IntToStr(FAutoResumes));
      dbg.Continue;
    end;
end;

procedure T_004_PascalScript_Debugger_Form.Refresh_Break_List;
begin
  Status_Bar.Panels[3].Text := Format('breakpoints: %d', [Break_List.Items.Count]);
  Update_Buttons;
end;

procedure T_004_PascalScript_Debugger_Form.Update_Buttons;
var
  dbg: TZPSDebugger;
  paused: Boolean;
begin
  dbg := Enabled_Debugger;
  paused := (dbg <> nil) and dbg.Paused;

  Run_Button.Enabled := (not FThreadActive) or paused;
  if FThreadActive then
      Run_Button.Caption := 'Continue (F9)'
  else
      Run_Button.Caption := 'Run (F9)';
  Step_Into_Button.Enabled := paused;
  Step_Over_Button.Enabled := paused;
  Step_Out_Button.Enabled := paused;
end;

procedure T_004_PascalScript_Debugger_Form.Update_Status;
var
  stateText: string;
begin
  if not FFinished and not FThreadActive then
      stateText := 'idle'
  else if FThreadActive then
    begin
      if Enabled_Debugger <> nil then
          stateText := 'paused'
      else
          stateText := 'loading';
    end
  else if FRunOK then
      stateText := 'finished'
  else
      stateText := 'error: ' + FRunError;

  if (FCurrentLine > 0) and (FCurrentLine <= Source_Memo.Lines.Count) then
      Status_Bar.Panels[0].Text := Format('line %d: %s',
        [FCurrentLine, Trim(Source_Memo.Lines[FCurrentLine - 1])])
  else
      Status_Bar.Panels[0].Text := 'no frame yet';
  Status_Bar.Panels[1].Text := 'state: ' + stateText;
  Status_Bar.Panels[2].Text := Format('%.0f ms', [FElapsedMS]);
end;

procedure T_004_PascalScript_Debugger_Form.Run_ButtonClick(Sender: TObject);
var
  dbg: TZPSDebugger;
begin
  dbg := Enabled_Debugger;
  if FThreadActive and (dbg <> nil) then
      dbg.Continue
  else
      Start_Debug;
end;

procedure T_004_PascalScript_Debugger_Form.Step_Into_ButtonClick(Sender: TObject);
var
  dbg: TZPSDebugger;
begin
  dbg := Enabled_Debugger;
  if (dbg <> nil) and dbg.Paused then
      dbg.StepInto;
end;

procedure T_004_PascalScript_Debugger_Form.Step_Over_ButtonClick(Sender: TObject);
var
  dbg: TZPSDebugger;
begin
  dbg := Enabled_Debugger;
  if (dbg <> nil) and dbg.Paused then
      dbg.StepOver;
end;

procedure T_004_PascalScript_Debugger_Form.Step_Out_ButtonClick(Sender: TObject);
var
  dbg: TZPSDebugger;
begin
  dbg := Enabled_Debugger;
  if (dbg <> nil) and dbg.Paused then
      dbg.StepOut;
end;

procedure T_004_PascalScript_Debugger_Form.Break_ButtonClick(Sender: TObject);
var
  line: Integer;
  i: Integer;
begin
  { LCL has no EM_LINEFROMCHAR; CaretPos already carries the caret line, which
    the memo's OnClick/OnKeyUp paths keep current. }
  line := Source_Memo.CaretPos.Y + 1;
  if (line < 1) or (line > Source_Memo.Lines.Count) then
      Exit;
  for i := 0 to Break_List.Items.Count - 1 do
    if StrToIntDef(Trim(Left_Of(':', Break_List.Items[i])), -1) = line then
      begin
        Break_List.Items.Delete(i);
        Refresh_Break_List;
        Exit;
      end;
  Break_List.Items.Add(Format('%d: %s', [line, Trim(Source_Memo.Lines[line - 1])]));
  Break_List.ItemIndex := Break_List.Items.Count - 1;
  Refresh_Break_List;
end;

procedure T_004_PascalScript_Debugger_Form.Clear_Break_ButtonClick(Sender: TObject);
begin
  Break_List.Items.Clear;
  Refresh_Break_List;
end;

procedure T_004_PascalScript_Debugger_Form.FormKeyDown(Sender: TObject;
  var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_F8:
      begin
        Key := 0;
        Break_ButtonClick(nil);
      end;
    VK_F9:
      begin
        Key := 0;
        Run_ButtonClick(nil);
      end;
    VK_F10:
      begin
        Key := 0;
        Step_Over_ButtonClick(nil);
      end;
    VK_F11:
      begin
        Key := 0;
        if ssShift in Shift then
            Step_Out_ButtonClick(nil)
        else
            Step_Into_ButtonClick(nil);
      end;
  end;
end;

procedure T_004_PascalScript_Debugger_Form.Save_Run_Log;
var
  sl: TStringList;
  i: Integer;
begin
  if FLogFile = '' then
      Exit;
  sl := TStringList.Create;
  try
    sl.Add('PascalScript 004 - Step Debugger');
    sl.Add('time       : ' + DateTimeToStr(Now));
    sl.Add('exe        : ' + ExtractFileName(ParamStr(0)));
    sl.Add('script     : ' + ExtractFileName(FScriptFile));
    sl.Add('result     : ' + KitBoolStr(FRunOK));
    if FRunError <> '' then
        sl.Add('error      : ' + FRunError);
    sl.Add('elapsed ms : ' + FormatFloat('0.000', FElapsedMS));
    sl.Add('last line  : ' + IntToStr(FCurrentLine));
    sl.Add('breakpoints: ' + IntToStr(Break_List.Items.Count));
    sl.Add('line select: ' + FLineSelectHint);
    sl.Add('layout ok  : ' + KitBoolStr(FLayoutOK) +
      '   after resize: ' + KitBoolStr(FLayoutAfterResizeOK));
    sl.Add('layout     : ' + Layout_Report);
    sl.Add('screenshot : ' + KitBoolStr(FShotOK));
    sl.Add('');
    sl.Add('--- locals (last pause) ---');
    for i := 0 to Locals_View.Items.Count - 1 do
        sl.Add(Format('  %s : %s = %s', [Locals_View.Items[i].Caption,
          Locals_View.Items[i].SubItems[0], Locals_View.Items[i].SubItems[1]]));
    sl.Add('');
    sl.Add('--- call stack (last pause) ---');
    for i := 0 to Stack_View.Items.Count - 1 do
        sl.Add(Format('  [%s] %s at line %s', [Stack_View.Items[i].Caption,
          Stack_View.Items[i].SubItems[0], Stack_View.Items[i].SubItems[1]]));
    sl.Add('');
    sl.Add('--- output ---');
    sl.AddStrings(Output_Memo.Lines);
    KitSaveUtf8Text(FLogFile, sl);
  finally
    sl.Free;
  end;
end;

procedure T_004_PascalScript_Debugger_Form.Save_Screen_Shot;
begin
  if FShotFile = '' then
      Exit;
  FShotOK := KitSaveFormPng(Self, FShotFile);
end;

function T_004_PascalScript_Debugger_Form.Layout_OK: Boolean;
begin
  Result :=
    (Source_Memo.Left = 0) and
    (Source_Memo.Top = Tool_Panel.Height) and
    (Source_Memo.Width = Right_Panel.Left) and
    (Source_Memo.Top + Source_Memo.Height = Output_Splitter.Top) and
    (Right_Panel.Left = ClientWidth - Right_Panel.Width) and
    (Right_Panel.Height = Source_Memo.Height) and
    (Output_Memo.Top = Output_Splitter.Top + Output_Splitter.Height) and
    (Output_Memo.Width = ClientWidth) and
    (Output_Memo.Top + Output_Memo.Height = Status_Bar.Top) and
    (Status_Bar.Top + Status_Bar.Height = ClientHeight) and
    (Break_Group.Top = 0) and
    (Locals_Group.Top = Break_Group.Height) and
    (Stack_Group.Top = Break_Group.Height + Locals_Group.Height) and
    (Stack_Group.Height = Right_Panel.ClientHeight - Stack_Group.Top);
end;

function T_004_PascalScript_Debugger_Form.Layout_Report: string;
begin
  Result := Format
    ('client=%dx%d toolbar=%d source=%d..%d right=%d..%d output=%d..%d status=%d ' +
     'break=%d locals=%d stack=%d..%d',
    [ClientWidth, ClientHeight, Tool_Panel.Height,
     Source_Memo.Left, Source_Memo.Left + Source_Memo.Width,
     Right_Panel.Left, Right_Panel.Left + Right_Panel.Width,
     Output_Memo.Top, Output_Memo.Top + Output_Memo.Height, Status_Bar.Top,
     Break_Group.Height, Locals_Group.Height,
     Stack_Group.Top, Stack_Group.Top + Stack_Group.Height]);
end;

procedure T_004_PascalScript_Debugger_Form.Check_Layout_With_Resize;
var
  w0, h0: Integer;
begin
  Application.ProcessMessages;
  FLayoutOK := Layout_OK;
  if not FAutoTest then
      Exit;
  w0 := Width;
  h0 := Height;
  Width := 1480;
  Height := 940;
  Application.ProcessMessages;
  FLayoutAfterResizeOK := Layout_OK;
  Width := w0;
  Height := h0;
  Application.ProcessMessages;
end;

procedure T_004_PascalScript_Debugger_Form.Auto_Close_TimerTimer(Sender: TObject);
begin
  Auto_Close_Timer.Enabled := False;
  Application.ProcessMessages;
  Save_Screen_Shot;
  Close;
end;

end.
