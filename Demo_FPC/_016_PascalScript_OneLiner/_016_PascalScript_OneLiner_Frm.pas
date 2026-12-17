unit _016_PascalScript_OneLiner_Frm;

{ -----------------------------------------------------------------------------
  Demo 016: One-Liner Console  (Lazarus / FPC port of
  S:\PascalScript_Demo\_016_PascalScript_OneLiner)

  Purpose : execute a single line of PascalScript in both situations a host
            really needs:
              1. nothing is running - the line is wrapped into a throwaway unit
                 and executed on a fresh engine;
              2. an engine is running and parked on a breakpoint - the line is
                 executed inside that paused instance, so it sees and changes
                 live locals (x := x + 10) and can be evaluated against them
                 (x * 2).

  Route   : standalone - wrap the text as "begin <line> end"; if that does not
            parse, retry as "WriteLn(<line>)" so a bare expression works too.
            paused - parse the same wrap and hand it to
            Interpreter.ExecuteStatement while the worker sits in
            Debugger.WaitForHost. Breakpoints are cleared first because an
            injected statement carries synthetic positions and must not re-enter
            the debugger. If the statement form fails, the text goes through
            Debugger.EvaluateText instead.

  Port    : LCL instead of VCL, TStopwatch became KitQpc, the capture goes
            through the Kit, and engine objects are released with DisposeObject
            because the whole Z engine descends from TCore_Object_Intermediate.
  Notes   : - engine and debugger live in the TCompute worker; the UI only gets
              text snapshots under a critical section;
            - "-autotest" runs one standalone line, starts the session, injects
              an assignment plus an expression into the paused frame, continues,
              and checks the final script output.
  ----------------------------------------------------------------------------- }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, StrUtils, LCLType, Graphics, Controls, Forms,
  StdCtrls, ExtCtrls, ComCtrls,
  SyncObjs,
  ZS.Core, ZS.PascalStrings, ZS.UPascalStrings, ZS.PascalScript.Engine, ZS.PascalScript.Debugger,
  ZS.PascalScript.Syntax, ZS.PascalScript.Parsing, ZS.PascalScript.Runtime,
  PascalScriptDemo.Kit;

type
  T_016_PascalScript_OneLiner_Form = class(TForm)
    Tool_Panel: TPanel;
    Start_Button: TButton;
    Continue_Button: TButton;
    Hint_Label: TLabel;
    Line_Panel: TPanel;
    Line_Edit: TEdit;
    Run_Line_Button: TButton;
    Target_Label: TLabel;
    Status_Bar: TStatusBar;
    History_Group: TGroupBox;
    History_View: TListView;
    Split_Left: TSplitter;
    Work_Panel: TPanel;
    Output_Group: TGroupBox;
    Output_Memo: TMemo;
    Split_Out: TSplitter;
    Context_Group: TGroupBox;
    Context_Memo: TMemo;
    Ui_Timer: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormClose(Sender: TObject; var ACloseAction: TCloseAction);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure Start_ButtonClick(Sender: TObject);
    procedure Continue_ButtonClick(Sender: TObject);
    procedure Run_Line_ButtonClick(Sender: TObject);
    procedure Line_EditKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure Ui_TimerTimer(Sender: TObject);
  private
    FLock: SyncObjs.TCriticalSection;
    FScriptFile: string;
    FLogFile: string;
    FShotFile: string;
    FDiagFile: string;
    FAutoTest: Boolean;
    FBreakLine: Integer;
    FStandaloneBusy: Boolean;
    FStandaloneOK: Boolean;
    FStandaloneForm: string;
    FStandaloneSource: string;
    FStandaloneOut: string;
    FStandaloneResult: string;
    FSessionRunning: Boolean;
    FSessionDone: Boolean;
    FSessionRunOK: Boolean;
    FSessionError: string;
    FSessionOut: string;
    FSessionPaused: Boolean;
    FPauseShown: Boolean;
    FPauseLine: Integer;
    FPauseText: string;
    FDebugger: TZPSDebugger;
    FAssignOK: Boolean;
    FAssignText: string;
    FExprResult: string;
    FExprOK: Boolean;
    FRowCount: Integer;
    FPhase: Integer;
    FLayoutOK: Boolean;
    FLayoutAfterResizeOK: Boolean;
    FShotOK: Boolean;
    FShowTick: Int64;
    procedure Build_Paths;
    procedure Ensure_Script_File;
    function Wrap_Statement(const ALine: string): string;
    function Wrap_Expression(const ALine: string): string;
    procedure Run_Standalone(const ALine, AForm: string; const ASource: string);
    procedure Standalone_Thread_Run(Sender: TCompute);
    procedure Standalone_Thread_Done(Sender: TCompute);
    procedure Standalone_Output(const S: string);
    procedure Start_Session;
    procedure Session_Thread_Run(Sender: TCompute);
    procedure Session_Thread_Done(Sender: TCompute);
    procedure Session_Output(const S: string);
    procedure Session_Pause(Sender: TObject; AReason: TZPSDebugPauseReason);
    procedure Show_Pause;
    procedure Continue_Session;
    procedure Run_Current_Line;
    procedure Run_On_Paused(const ALine: string);
    function Wants_Statement(const ALine: string): Boolean;
    function Try_Statement(dbg: TZPSDebugger; const ALine: string): Boolean;
    procedure Add_Row(const ATarget, ALine, AResult: string);
    procedure Update_Status;
    procedure Finish_AutoTest;
    function Layout_OK: Boolean;
    function Layout_Report: string;
    procedure Check_Layout_With_Resize;
    procedure Save_Run_Log;
    procedure Save_Screen_Shot;
    procedure Diag(const AText: string);
  public
  end;

var
  _016_PascalScript_OneLiner_Form: T_016_PascalScript_OneLiner_Form;

implementation

{$R *.lfm}

const
  CStepLimit = 200000;

  CSessionSource =
    'unit OneLinerSession;' + LineEnding +
    '' + LineEnding +
    'interface' + LineEnding +
    '' + LineEnding +
    'procedure Run;' + LineEnding +
    '' + LineEnding +
    'implementation' + LineEnding +
    '' + LineEnding +
    'procedure Run;' + LineEnding +
    'var' + LineEnding +
    '  x, i: Integer;' + LineEnding +
    'begin' + LineEnding +
    '  x := 1;' + LineEnding +
    '  for i := 1 to 3 do' + LineEnding +
    '      x := x + i;' + LineEnding +
    '  x := x * 2;' + LineEnding +
    '  WriteLn(''final x = '' + IntToStr(x));' + LineEnding +
    'end;' + LineEnding +
    '' + LineEnding +
    'end.';

  CBreakMarker = 'x := x + i;';

procedure T_016_PascalScript_OneLiner_Form.FormCreate(Sender: TObject);
var
  sl: TStringList;
  i: Integer;
begin
  { LCL's TTimer.Enabled is True by default; the six-phase autotest must not
    start before the window is shown and painted. }
  Ui_Timer.Enabled := False;
  FAutoTest := KitHasSwitch('autotest');
  FLock := SyncObjs.TCriticalSection.Create;
  FStandaloneBusy := False;
  FStandaloneOK := False;
  FStandaloneForm := '';
  FStandaloneSource := '';
  FStandaloneOut := '';
  FStandaloneResult := '';
  FSessionRunning := False;
  FSessionDone := False;
  FSessionRunOK := False;
  FSessionError := '';
  FSessionOut := '';
  FSessionPaused := False;
  FPauseShown := False;
  FPauseLine := 0;
  FPauseText := '';
  FDebugger := nil;
  FAssignOK := False;
  FAssignText := '';
  FExprResult := '';
  FExprOK := False;
  FRowCount := 0;
  FPhase := 0;
  FLayoutOK := False;
  FLayoutAfterResizeOK := False;
  FShotOK := False;
  FShowTick := 0;

  Build_Paths;
  Ensure_Script_File;

  { The breakpoint is located by text instead of a hard-coded line number, so
    editing the constant above cannot silently move it. }
  sl := TStringList.Create;
  try
    sl.Text := CSessionSource;
    FBreakLine := 0;
    for i := 0 to sl.Count - 1 do
      if Pos(CBreakMarker, sl[i]) > 0 then
        begin
          FBreakLine := i + 1;
          Break;
        end;
  finally
    sl.Free;
  end;

  History_View.ViewStyle := vsReport;
  Update_Status;
  Diag('form create, break line=' + IntToStr(FBreakLine));
end;

procedure T_016_PascalScript_OneLiner_Form.FormShow(Sender: TObject);
begin
  Application.ProcessMessages;
  FShowTick := KitQpc;
  FLayoutOK := Layout_OK;
  Diag('form show, layout=' + KitBoolStr(FLayoutOK));
  Ui_Timer.Enabled := True;
end;

procedure T_016_PascalScript_OneLiner_Form.FormClose(Sender: TObject;
  var ACloseAction: TCloseAction);
var
  started: Int64;
begin
  { A parked worker never returns by itself, so it is released before the form
    writes its artefacts. }
  if FSessionPaused then
      Continue_Session;
  started := KitQpc;
  while (FSessionRunning or FStandaloneBusy) and (KitMsSince(started) < 5000) do
    begin
      CheckThreadSync;
      Application.ProcessMessages;
      Sleep(1);
    end;
  Save_Run_Log;
  if not FShotOK then
      Save_Screen_Shot;
end;

procedure T_016_PascalScript_OneLiner_Form.FormDestroy(Sender: TObject);
begin
  Ui_Timer.Enabled := False;
  FLock.Free;
end;

procedure T_016_PascalScript_OneLiner_Form.Build_Paths;
begin
  FScriptFile := ExeSideFile('_script.pas');
  FLogFile := ExeSideFile('_run.log');
  FShotFile := ExeSideFile('_screen.png');
  FDiagFile := ExeSideFile('_diag.log');
  if FAutoTest and FileExists(FDiagFile) then
      DeleteFile(FDiagFile);
end;

procedure T_016_PascalScript_OneLiner_Form.Diag(const AText: string);
var
  sl: TStringList;
begin
  if not FAutoTest then
      Exit;
  { Written from the UI thread and from the session worker; the read/modify/write
    cycle must therefore sit on the lock, and any IO error is swallowed so a
    diagnostic can never surface as a modal box inside the worker. }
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

procedure T_016_PascalScript_OneLiner_Form.Ensure_Script_File;
var
  sl: TStringList;
begin
  if FileExists(FScriptFile) then
      Exit;
  sl := TStringList.Create;
  try
    sl.Text := CSessionSource;
    KitSaveUtf8Text(FScriptFile, sl);
  finally
    sl.Free;
  end;
end;

function T_016_PascalScript_OneLiner_Form.Wrap_Statement(const ALine: string): string;
var
  body: string;
begin
  body := Trim(ALine);
  if body = '' then
      Exit('');
  Result :=
    'unit OneLinerHost;' + LineEnding +
    '' + LineEnding +
    'interface' + LineEnding +
    '' + LineEnding +
    'procedure Run;' + LineEnding +
    '' + LineEnding +
    'implementation' + LineEnding +
    '' + LineEnding +
    'procedure Run;' + LineEnding +
    'begin' + LineEnding +
    '  ' + body + LineEnding +
    'end;' + LineEnding +
    '' + LineEnding +
    'end.';
end;

function T_016_PascalScript_OneLiner_Form.Wrap_Expression(const ALine: string): string;
begin
  Result := Wrap_Statement('WriteLn(' + Trim(ALine) + ');');
end;

procedure T_016_PascalScript_OneLiner_Form.Run_Standalone(const ALine, AForm: string;
  const ASource: string);
begin
  if FStandaloneBusy then
      Exit;
  FStandaloneForm := AForm;
  FStandaloneSource := ASource;
  FStandaloneOK := False;
  FStandaloneResult := '';
  FLock.Enter;
  try
    FStandaloneOut := '';
  finally
    FLock.Leave;
  end;
  FStandaloneBusy := True;
  Update_Status;
  Diag('standalone start form=' + AForm + ' line=' + ALine);
  { IsRuning_ is the flag Z.Core uses to keep the thread alive; funnelling the
    real state through it is what makes OnDone reliable. }
  TCompute.RunM(nil, nil, @Standalone_Thread_Run, @Standalone_Thread_Done,
    @FStandaloneBusy, nil);
end;

procedure T_016_PascalScript_OneLiner_Form.Standalone_Thread_Run(Sender: TCompute);
var
  engine: TZPascalScriptEngine;
  ok: Boolean;
begin
  engine := TZPascalScriptEngine.Create;
  try
    engine.OnOutput := @Standalone_Output;
    ok := engine.Load(FStandaloneSource);
    if ok then
      begin
        { Even one line can loop, so the guard is armed here as well. }
        engine.Interpreter.MaxSteps := CStepLimit;
        ok := engine.Run('Run');
      end;
    FLock.Enter;
    try
      FStandaloneOK := ok;
      if not ok then
          FStandaloneResult := 'error: ' + StringReplace(Trim(engine.LastError),
            LineEnding, ' / ', [rfReplaceAll]);
    finally
      FLock.Leave;
    end;
    engine.Unload;
  finally
    DisposeObject(engine);
  end;
end;

procedure T_016_PascalScript_OneLiner_Form.Standalone_Thread_Done(Sender: TCompute);
var
  outText: string;
begin
  { OnDone runs on the main thread. }
  FLock.Enter;
  try
    outText := Trim(FStandaloneOut);
  finally
    FLock.Leave;
  end;
  if FStandaloneOK then
    begin
      if outText = '' then
          FStandaloneResult := '(no output)'
      else
          FStandaloneResult := StringReplace(outText, LineEnding, ' | ', [rfReplaceAll]);
    end;
  Diag('standalone done ok=' + KitBoolStr(FStandaloneOK) +
    ' result=' + FStandaloneResult);
  Add_Row('standalone', Line_Edit.Text, FStandaloneResult);
  FStandaloneBusy := False;
  Update_Status;
end;

procedure T_016_PascalScript_OneLiner_Form.Standalone_Output(const S: string);
begin
  FLock.Enter;
  try
    FStandaloneOut := FStandaloneOut + S;
  finally
    FLock.Leave;
  end;
end;

procedure T_016_PascalScript_OneLiner_Form.Start_Session;
begin
  if FSessionRunning or FStandaloneBusy then
      Exit;
  FSessionRunning := True;
  FSessionDone := False;
  FSessionRunOK := False;
  FSessionError := '';
  FSessionPaused := False;
  FPauseShown := False;
  FAssignOK := False;
  FExprOK := False;
  FExprResult := '';
  FLock.Enter;
  try
    FSessionOut := '';
  finally
    FLock.Leave;
  end;
  Output_Memo.Clear;
  Context_Memo.Clear;
  Update_Status;
  Diag('session start, break=' + IntToStr(FBreakLine));
  TCompute.RunM(nil, nil, @Session_Thread_Run, @Session_Thread_Done,
    @FSessionRunning, nil);
end;

procedure T_016_PascalScript_OneLiner_Form.Session_Thread_Run(Sender: TCompute);
var
  engine: TZPascalScriptEngine;
  dbg: TZPSDebugger;
  ok: Boolean;
begin
  engine := TZPascalScriptEngine.Create;
  try
    engine.OnOutput := @Session_Output;
    ok := engine.Load(CSessionSource);
    Diag('session worker: load=' + KitBoolStr(ok));
    if ok then
      begin
        dbg := engine.Debugger;
        dbg.WaitForHost := True;
        { 0 means wait forever: the host decides when the pause ends. }
        dbg.WaitTimeoutMs := 0;
        dbg.OnPause := @Session_Pause;
        if FBreakLine > 0 then
            dbg.AddBreakpointLine(FBreakLine);

        FLock.Enter;
        try
          FDebugger := dbg;
        finally
          FLock.Leave;
        end;

        { A fresh debugger reports itself as finished; clearing that state keeps
          the first frame event from resetting the session. }
        dbg.ClearFinished;
        ok := engine.Run('Run');
        Diag('session worker: run returned ' + KitBoolStr(ok));
      end;

    FLock.Enter;
    try
      FDebugger := nil;
      FSessionRunOK := ok;
      if not ok then
          FSessionError := Trim(engine.LastError);
    finally
      FLock.Leave;
    end;
    engine.Unload;
  finally
    DisposeObject(engine);
  end;
end;

procedure T_016_PascalScript_OneLiner_Form.Session_Thread_Done(Sender: TCompute);
begin
  FSessionRunning := False;
  FSessionDone := True;
  FSessionPaused := False;
  Diag('session done ok=' + KitBoolStr(FSessionRunOK) + ' err=' + FSessionError);
  Update_Status;
end;

procedure T_016_PascalScript_OneLiner_Form.Session_Output(const S: string);
begin
  FLock.Enter;
  try
    FSessionOut := FSessionOut + S;
  finally
    FLock.Leave;
  end;
end;

procedure T_016_PascalScript_OneLiner_Form.Session_Pause(Sender: TObject;
  AReason: TZPSDebugPauseReason);
var
  dbg: TZPSDebugger;
  locals: TZPSDebugVariableList;
  dv: TZPSDebugVariable;
  i: Integer;
  pauseText: string;
begin
  { Runs on the worker thread while the interpreter is parked. Only text is
    published, the UI never touches engine objects. The local is not called
    "text" because TControl.Text is visible in this scope and FPC rejects the
    duplicate identifier. }
  dbg := TZPSDebugger(Sender);
  pauseText := 'paused at line ' + IntToStr(dbg.CurrentLine);
  case AReason of
    dprBreakpoint: pauseText := pauseText + ' (breakpoint)';
    dprStep: pauseText := pauseText + ' (step)';
    dprPauseRequest: pauseText := pauseText + ' (pause request)';
  end;
  pauseText := pauseText + LineEnding;
  if dbg.CurrentFrame <> nil then
      pauseText := pauseText + 'frame: ' + dbg.CurrentFrame.Name.Text + LineEnding;

  locals := dbg.GetLocals;
  try
    if locals <> nil then
      begin
        pauseText := pauseText + 'locals:' + LineEnding;
        for i := 0 to locals.Count - 1 do
          begin
            { An explicit local instead of a with-block: Name would otherwise
              shadow the form's own Name and the intent gets lost. }
            dv := TZPSDebugVariable(locals[i]);
            pauseText := pauseText + Format('  %-10s %-10s = %s',
              [dv.Name.Text, dv.TypeName.Text, dv.ValueText.Text]) + LineEnding;
          end;
      end;
  finally
    if locals <> nil then
        DisposeObject(locals);
  end;

  FLock.Enter;
  try
    FSessionPaused := True;
    FPauseLine := dbg.CurrentLine;
    FPauseText := pauseText;
  finally
    FLock.Leave;
  end;
end;

procedure T_016_PascalScript_OneLiner_Form.Show_Pause;
begin
  Context_Memo.Text := FPauseText;
  FPauseShown := True;
  Add_Row('session', '(paused at line ' + IntToStr(FPauseLine) + ')', 'ready');
  Diag('pause shown at line ' + IntToStr(FPauseLine));
  Update_Status;
end;

procedure T_016_PascalScript_OneLiner_Form.Continue_Session;
var
  dbg: TZPSDebugger;
begin
  if not FSessionPaused then
      Exit;
  dbg := FDebugger;
  if dbg = nil then
      Exit;
  { Clearing breakpoints is what makes "continue" mean "run to the end": the loop
    would otherwise park on the same line again. }
  dbg.ClearBreakpoints;
  FSessionPaused := False;
  Diag('continue');
  dbg.Continue;
  Add_Row('session', '(continue)', 'resumed');
  Update_Status;
end;

procedure T_016_PascalScript_OneLiner_Form.Run_Current_Line;
var
  line, stmtSrc, exprSrc, report: string;
  engine: TZPascalScriptEngine;
begin
  line := Trim(Line_Edit.Text);
  if line = '' then
      Exit;
  if FSessionPaused then
    begin
      Run_On_Paused(line);
      Exit;
    end;

  { Standalone: decide once, on the main thread, whether the text is a statement
    or an expression, so the history row can say which form actually ran. }
  stmtSrc := Wrap_Statement(line);
  exprSrc := Wrap_Expression(line);
  engine := TZPascalScriptEngine.Create;
  try
    if engine.CheckSyntax(stmtSrc, report) then
        Run_Standalone(line, 'stmt', stmtSrc)
    else
        Run_Standalone(line, 'expr', exprSrc);
  finally
    DisposeObject(engine);
  end;
end;

function T_016_PascalScript_OneLiner_Form.Wants_Statement(const ALine: string): Boolean;
const
  CKeywords: array[0..13] of string = ('if', 'for', 'while', 'repeat', 'begin',
    'case', 'with', 'try', 'inc', 'dec', 'writeln', 'write', 'setlength', 'exit');
var
  head, firstWord: string;
  i: Integer;
begin
  { "x * 2" parses as a valid statement too (the value is simply dropped), so the
    form cannot be decided by "did it parse"; the first token is what separates an
    inspector expression from real work. }
  if Pos(':=', ALine) > 0 then
      Exit(True);
  head := Trim(ALine);
  i := 1;
  while (i <= Length(head)) and (not CharInSet(head[i], [' ', '(', ';', #9])) do
      Inc(i);
  head := LowerCase(Copy(head, 1, i - 1));
  firstWord := head;
  Result := False;
  for i := Low(CKeywords) to High(CKeywords) do
    if firstWord = CKeywords[i] then
        Exit(True);
end;

function T_016_PascalScript_OneLiner_Form.Try_Statement(dbg: TZPSDebugger;
  const ALine: string): Boolean;
var
  parser: TSyntaxParser;
  stmt: TStatement;
  wrapped: TUPascalString;
begin
  Result := False;
  parser := nil;
  stmt := nil;
  try
    { The engine parser speaks the unicode Pascal string type on FPC; the host
      converts explicitly instead of relying on a record-to-record operator. }
    wrapped := U_From_P('begin ' + ALine + ' end');
    try
      parser := TSyntaxParser.Create(wrapped, 1);
      stmt := parser.ParseBlock;
      if stmt <> nil then
          Result := dbg.Interpreter.ExecuteStatement(stmt);
    except
      on E: Exception do
        begin
          Diag('inject parse failed: ' + E.ClassName + ': ' + E.Message);
          Result := False;
        end;
    end;
  finally
    if stmt <> nil then
        DisposeObject(stmt);
    if parser <> nil then
        DisposeObject(parser);
  end;
end;

procedure T_016_PascalScript_OneLiner_Form.Run_On_Paused(const ALine: string);
var
  dbg: TZPSDebugger;
  ok: Boolean;
  resText: string;
  rowResult: string;
  asStatement: Boolean;
begin
  dbg := FDebugger;
  if dbg = nil then
    begin
      Add_Row('paused', ALine, 'no debugger');
      Exit;
    end;

  { Synthetic positions must not hit a real breakpoint, and a pause in the middle
    of a host-side statement would deadlock the UI thread that issued it. }
  dbg.ClearBreakpoints;

  asStatement := Wants_Statement(ALine);
  rowResult := '';
  if asStatement then
    begin
      ok := Try_Statement(dbg, ALine);
      if ok then
        begin
          rowResult := 'statement ok';
          if Pos(':=', ALine) > 0 then
            begin
              FAssignOK := True;
              FAssignText := ALine;
            end;
        end;
    end;

  if rowResult = '' then
    begin
      { Inspector path: the value is what the host wants to show. }
      { Convert back through the native-type record: its Text property is the
        plain system string, which is exactly what the panes consume. }
      resText := P_From_U(dbg.EvaluateText(U_From_P(ALine))).Text;
      rowResult := resText;
      if Trim(rowResult) = '' then
          rowResult := 'error: ' + dbg.LastError.Text
      else
        begin
          FExprOK := True;
          FExprResult := rowResult;
        end;
    end;

  Add_Row('paused', ALine, rowResult);
  KitMemoAppendLine(Context_Memo, '> ' + ALine + '   =>   ' + rowResult);
  Context_Memo.SelStart := Context_Memo.GetTextLen;
  Context_Memo.SelLength := 0;
  Diag('inject "' + ALine + '" stmt=' + KitBoolStr(asStatement) +
    ' result=' + rowResult);
  Update_Status;
end;

procedure T_016_PascalScript_OneLiner_Form.Add_Row(const ATarget, ALine, AResult: string);
var
  item: TListItem;
begin
  Inc(FRowCount);
  item := History_View.Items.Add;
  item.Caption := IntToStr(FRowCount);
  item.SubItems.Add(ATarget);
  item.SubItems.Add(ALine);
  item.SubItems.Add(AResult);
  History_View.Items.Item[History_View.Items.Count - 1].MakeVisible(False);
end;

procedure T_016_PascalScript_OneLiner_Form.Start_ButtonClick(Sender: TObject);
begin
  Start_Session;
end;

procedure T_016_PascalScript_OneLiner_Form.Continue_ButtonClick(Sender: TObject);
begin
  Continue_Session;
end;

procedure T_016_PascalScript_OneLiner_Form.Run_Line_ButtonClick(Sender: TObject);
begin
  Run_Current_Line;
end;

procedure T_016_PascalScript_OneLiner_Form.Line_EditKeyDown(Sender: TObject;
  var Key: Word; Shift: TShiftState);
begin
  if Key = VK_RETURN then
    begin
      Key := 0;
      Run_Current_Line;
    end;
end;

procedure T_016_PascalScript_OneLiner_Form.Ui_TimerTimer(Sender: TObject);
var
  pendingOut: string;
begin
  CheckThreadSync;

  FLock.Enter;
  try
    pendingOut := FSessionOut;
    FSessionOut := '';
  finally
    FLock.Leave;
  end;
  { The engine's WriteLn already ends every line, so the snapshot is copied
    verbatim; SelText is used so the pane scrolls to the newest line. }
  if pendingOut <> '' then
    begin
      KitMemoAppendRaw(Output_Memo, pendingOut);
      Output_Memo.SelStart := Output_Memo.GetTextLen;
      Output_Memo.SelLength := 0;
    end;

  if FSessionPaused and (not FPauseShown) then
      Show_Pause;

  Update_Status;

  if not FAutoTest then
      Exit;
  { One phase per tick, so the window keeps painting between steps; the first
    tick waits for the first painted frame. }
  if KitMsSince(FShowTick) < 300 then
      Exit;
  case FPhase of
    0:
      begin
        FPhase := 1;
        Line_Edit.Text := 'WriteLn(2 + 3 * 4)';
        Diag('autotest: standalone line');
        Run_Current_Line;
      end;
    1:
      if not FStandaloneBusy then
        begin
          FPhase := 2;
          Diag('autotest: standalone result=' + FStandaloneResult);
          Line_Edit.Text := 'x := x + 10;';
          Start_Session;
        end;
    2:
      if FSessionPaused and FPauseShown then
        begin
          FPhase := 3;
          Diag('autotest: inject assignment');
          Run_Current_Line;
        end;
    3:
      begin
        FPhase := 4;
        Line_Edit.Text := 'x * 2';
        Diag('autotest: inject expression');
        Run_Current_Line;
      end;
    4:
      begin
        FPhase := 5;
        Diag('autotest: continue');
        Continue_Session;
      end;
    5:
      if FSessionDone then
        begin
          FPhase := 6;
          Diag('autotest: session finished, output="' + Trim(Output_Memo.Text) + '"');
          Finish_AutoTest;
        end;
  end;
end;

procedure T_016_PascalScript_OneLiner_Form.Update_Status;
begin
  Start_Button.Enabled := (not FSessionRunning) and (not FStandaloneBusy);
  Continue_Button.Enabled := FSessionPaused;
  Run_Line_Button.Enabled := (not FStandaloneBusy) and
    ((not FSessionRunning) or FSessionPaused);

  if FSessionPaused then
    begin
      Target_Label.Caption := 'target: paused instance';
      Status_Bar.Panels[0].Text := 'state: paused at line ' + IntToStr(FPauseLine);
    end
  else if FSessionRunning then
    begin
      Target_Label.Caption := 'target: running (waiting)';
      Status_Bar.Panels[0].Text := 'state: session running';
    end
  else
    begin
      Target_Label.Caption := 'target: standalone';
      Status_Bar.Panels[0].Text := 'state: no session';
    end;

  Status_Bar.Panels[1].Text := Format('lines %d   session %s',
    [FRowCount, IfThen(FSessionRunning, 'on', 'off')]);
  if FSessionError <> '' then
      Status_Bar.Panels[2].Text := 'session error'
  else
      Status_Bar.Panels[2].Text := IfThen(FStandaloneBusy, 'running line', 'idle');
end;

procedure T_016_PascalScript_OneLiner_Form.FormKeyDown(Sender: TObject;
  var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_F6:
      begin
        Key := 0;
        Start_Session;
      end;
    VK_F8:
      begin
        Key := 0;
        Continue_Session;
      end;
  end;
end;

function T_016_PascalScript_OneLiner_Form.Layout_OK: Boolean;
begin
  { Aligned children fill their container: LCL client rects start at (0,0), there
    is no VCL style 2 px group box inset and no 23 px caption band. }
  Result :=
    (Tool_Panel.Left = 0) and
    (Tool_Panel.Top = 0) and
    (Tool_Panel.Width = ClientWidth) and
    (Line_Panel.Left = 0) and
    (Line_Panel.Top = Tool_Panel.Height) and
    (Line_Panel.Width = ClientWidth) and
    (History_Group.Left = 0) and
    (History_Group.Top = Line_Panel.Top + Line_Panel.Height) and
    (History_Group.Width = 560) and
    (History_Group.Top + History_Group.Height = Status_Bar.Top) and
    (Split_Left.Left = History_Group.Width) and
    (Split_Left.Top = History_Group.Top) and
    (Split_Left.Height = History_Group.Height) and
    (Work_Panel.Left = Split_Left.Left + Split_Left.Width) and
    (Work_Panel.Top = History_Group.Top) and
    (Work_Panel.Width = ClientWidth - Work_Panel.Left) and
    (Work_Panel.Height = History_Group.Height) and
    (Context_Group.Left = 0) and
    (Context_Group.Top = 0) and
    (Context_Group.Width = Work_Panel.ClientWidth) and
    (Context_Group.Top + Context_Group.Height = Split_Out.Top) and
    (Split_Out.Top + Split_Out.Height = Output_Group.Top) and
    (Split_Out.Width = Work_Panel.ClientWidth) and
    (Output_Group.Left = 0) and
    (Output_Group.Width = Work_Panel.ClientWidth) and
    (Output_Group.Top + Output_Group.Height = Work_Panel.ClientHeight) and
    (Status_Bar.Top + Status_Bar.Height = ClientHeight) and
    (History_View.Left = 0) and
    (History_View.Top = 0) and
    (History_View.Width = History_Group.ClientWidth) and
    (History_View.Height = History_Group.ClientHeight) and
    (Context_Memo.Left = 0) and
    (Context_Memo.Top = 0) and
    (Context_Memo.Width = Context_Group.ClientWidth) and
    (Context_Memo.Height = Context_Group.ClientHeight) and
    (Output_Memo.Left = 0) and
    (Output_Memo.Top = 0) and
    (Output_Memo.Width = Output_Group.ClientWidth) and
    (Output_Memo.Height = Output_Group.ClientHeight);
end;

function T_016_PascalScript_OneLiner_Form.Layout_Report: string;
begin
  Result := Format
    ('client=%dx%d toolbar=%d line=%d..%d history=%d..%d w=%d | work=%d..%d w=%d context=%d..%d out=%d..%d | view=%d..%d/%d..%d',
    [ClientWidth, ClientHeight, Tool_Panel.Height,
     Line_Panel.Top, Line_Panel.Top + Line_Panel.Height,
     History_Group.Top, History_Group.Top + History_Group.Height, History_Group.Width,
     Work_Panel.Left, Work_Panel.Left + Work_Panel.Width, Work_Panel.Width,
     Context_Group.Top, Context_Group.Top + Context_Group.Height,
     Output_Group.Top, Output_Group.Top + Output_Group.Height,
     History_View.Left, History_View.Left + History_View.Width,
     History_View.Top, History_View.Top + History_View.Height]);
end;

procedure T_016_PascalScript_OneLiner_Form.Check_Layout_With_Resize;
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

procedure T_016_PascalScript_OneLiner_Form.Finish_AutoTest;
begin
  Ui_Timer.Enabled := False;
  Diag('autotest: finished, layout check');
  Check_Layout_With_Resize;
  Diag('layout ' + KitBoolStr(FLayoutOK) + '/' +
    KitBoolStr(FLayoutAfterResizeOK) + ' | ' + Layout_Report);
  Save_Run_Log;
  { The capture happens right after a resize test: without a repaint the panes
    can still be blank in the bitmap even though their text is present. }
  Repaint;
  Application.ProcessMessages;
  Sleep(250);
  Save_Screen_Shot;
  Close;
end;

procedure T_016_PascalScript_OneLiner_Form.Save_Run_Log;
var
  sl: TStringList;
  resizeText: string;
  finalText: string;
  i: Integer;
  row: TListItem;
begin
  if FLogFile = '' then
      Exit;
  { The timer drains FSessionOut into the memo, so the memo is the full record. }
  finalText := Trim(Output_Memo.Text);
  if FAutoTest then
      resizeText := KitBoolStr(FLayoutAfterResizeOK)
  else
      resizeText := 'n/a (manual run)';

  sl := TStringList.Create;
  try
    sl.Add('PascalScript 016 - One-Liner Console');
    sl.Add('time         : ' + DateTimeToStr(Now));
    sl.Add('exe          : ' + ExtractFileName(ParamStr(0)));
    sl.Add('break line   : ' + IntToStr(FBreakLine));
    sl.Add('standalone   : ' + KitBoolStr(FStandaloneOK) + '  form=' +
      FStandaloneForm + '  result=' + FStandaloneResult);
    sl.Add('paused stmt  : ' + KitBoolStr(FAssignOK) + '  ' + FAssignText);
    sl.Add('paused expr  : ' + KitBoolStr(FExprOK) + '  result=' + FExprResult);
    sl.Add('session run  : ' + KitBoolStr(FSessionRunOK));
    if FSessionError <> '' then
        sl.Add('session error: ' + FSessionError);
    sl.Add('final output : ' + finalText);
    sl.Add('final check  : ' + KitBoolStr(Pos('final x = 34', finalText) > 0));
    sl.Add('layout ok    : ' + KitBoolStr(FLayoutOK) +
      '   after resize: ' + resizeText);
    sl.Add('layout       : ' + Layout_Report);
    sl.Add('screenshot   : ' + KitBoolStr(FShotOK));
    sl.Add('');
    sl.Add('--- console history ---');
    for i := 0 to History_View.Items.Count - 1 do
      begin
        row := History_View.Items[i];
        sl.Add(Format('  %-3s %-12s %-24s %s',
          [row.Caption, row.SubItems[0], row.SubItems[1], row.SubItems[2]]));
      end;
    sl.Add('');
    sl.Add('--- paused frame ---');
    sl.AddStrings(Context_Memo.Lines);
    sl.Add('');
    sl.Add('--- session output ---');
    sl.AddStrings(Output_Memo.Lines);
    KitSaveUtf8Text(FLogFile, sl);
  finally
    sl.Free;
  end;
end;

procedure T_016_PascalScript_OneLiner_Form.Save_Screen_Shot;
begin
  if FShotFile = '' then
      Exit;
  FShotOK := KitSaveFormPng(Self, FShotFile);
end;

end.
