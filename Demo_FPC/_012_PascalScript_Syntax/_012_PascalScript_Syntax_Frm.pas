unit _012_PascalScript_Syntax_Frm;

{ -----------------------------------------------------------------------------
  Demo 012: Syntax Bench  (Lazarus / FPC port of
  S:\PascalScript_Demo\_012_PascalScript_Syntax)

  Purpose : a small editor front end for CheckSyntax - the engine's static checker
            that parses without executing anything.
              * every keystroke arms a 400 ms idle timer, so the check runs while
                the user types instead of only on a button press;
              * the report is plain English text ("line 12, col 5: ..."), so the
                host parses it back into line/column pairs and lets a double click
                put the caret exactly on the offending token;
              * Run executes the same buffer in a Z.Core TCompute worker, with the
                interpreter step guard armed, so a broken or runaway script costs
                a status line instead of the window.
  Port    : LCL instead of VCL; TStopwatch became KitQpc/KitMsSince (GetTickCount
            only ticks every ~15 ms and made short checks look like 0 ms); the
            caret jump lost EM_SCROLLCARET because LCL has no TControl.Perform, so
            it sets SelStart/SelLength and reports want/got through CaretPos; the
            worker reads a snapshot taken on the UI thread instead of touching the
            memo across threads; the read-only memo is appended through the Kit
            (LCL silently drops SelText on a read-only edit); the timer is stopped
            in FormCreate and started in FormShow so the first capture is painted.
  Notes   : - "-autotest" checks a deliberately broken sample, then a clean one,
              then runs the clean one, and only closes when all three finished.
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
  T_012_PascalScript_Syntax_Form = class(TForm)
    Tool_Panel: TPanel;
    Check_Button: TButton;
    Run_Button: TButton;
    Reset_Button: TButton;
    Hint_Label: TLabel;
    Status_Bar: TStatusBar;
    Output_Group: TGroupBox;
    Output_Memo: TMemo;
    Split_Out: TSplitter;
    Issues_Group: TGroupBox;
    Issues_View: TListView;
    Split_Iss: TSplitter;
    Source_Group: TGroupBox;
    Source_Memo: TMemo;
    Ui_Timer: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormClose(Sender: TObject; var ACloseAction: TCloseAction);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure Check_ButtonClick(Sender: TObject);
    procedure Run_ButtonClick(Sender: TObject);
    procedure Reset_ButtonClick(Sender: TObject);
    procedure Issues_ViewDblClick(Sender: TObject);
    procedure Source_MemoChange(Sender: TObject);
    procedure Ui_TimerTimer(Sender: TObject);
  private
    FLock: SyncObjs.TCriticalSection;
    FLines: TStringList;
    FScriptFile: string;
    FLogFile: string;
    FShotFile: string;
    FDiagFile: string;
    FAutoTest: Boolean;
    FLoading: Boolean;
    FDirty: Boolean;
    FIdleTicks: Integer;
    FBusy: Boolean;
    FIsRunning: Boolean;
    FIsExit: Boolean;
    FClean: Boolean;
    FIssueCount: Integer;
    FFatalCount: Integer;
    FCheckMS: Double;
    FLastReport: string;
    FBrokenMS: Double;
    FCleanMS: Double;
    FBrokenReport: string;
    FRunOK: Boolean;
    FRunError: string;
    FPhase: Integer;
    FBrokenIssues: Integer;
    FCleanIssues: Integer;
    FRunPass: Boolean;
    FElapsedMS: Double;
    FStartTick: Int64;
    FLayoutOK: Boolean;
    FLayoutAfterResizeOK: Boolean;
    FShotOK: Boolean;
    FShowTick: Int64;
    FSourceSnapshot: string;
    FJumpHint: string;
    procedure Build_Paths;
    procedure Ensure_Script_File;
    procedure Load_Script_File;
    procedure Load_Text(const AText: string);
    procedure Do_Check;
    procedure Fill_Issues(const AReport: string);
    procedure Jump_To_Issue(AItem: TListItem);
    procedure Worker_Run(Sender: TCompute);
    procedure Worker_Done(Sender: TCompute);
    procedure Worker_Output(const S: string);
    procedure Start_Run;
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
  _012_PascalScript_Syntax_Form: T_012_PascalScript_Syntax_Form;

implementation

{$R *.lfm}

const
  { Same reasoning as demo 011: the guard is off by default, so a corpus of user
    typed code needs the host to arm it. }
  CStepLimit = 150000;

  CSampleBroken =
    'unit bench;' + LineEnding +
    '' + LineEnding +
    'interface' + LineEnding +
    '' + LineEnding +
    'procedure Run;' + LineEnding +
    '' + LineEnding +
    'implementation' + LineEnding +
    '' + LineEnding +
    'procedure Run;' + LineEnding +
    'var' + LineEnding +
    '  x: Integer' + LineEnding +          { missing semicolon }
    'begin' + LineEnding +
    '  x := 1' + LineEnding +              { missing semicolon }
    '  WriteLn(x);' + LineEnding +
    'end;' + LineEnding +
    '' + LineEnding +
    'end.' + LineEnding;

  CSampleClean =
    'unit bench;' + LineEnding +
    '' + LineEnding +
    'interface' + LineEnding +
    '' + LineEnding +
    'procedure Run;' + LineEnding +
    '' + LineEnding +
    'implementation' + LineEnding +
    '' + LineEnding +
    'procedure Run;' + LineEnding +
    'var' + LineEnding +
    '  x: Integer;' + LineEnding +
    'begin' + LineEnding +
    '  x := 1;' + LineEnding +
    '  WriteLn(''x = '' + IntToStr(x));' + LineEnding +
    'end;' + LineEnding +
    '' + LineEnding +
    'end.' + LineEnding;

procedure T_012_PascalScript_Syntax_Form.FormCreate(Sender: TObject);
begin
  { LCL's TTimer.Enabled defaults to True and would start the autotest phase
    machine before the window can paint. FormShow starts it again. }
  Ui_Timer.Enabled := False;
  FAutoTest := KitHasSwitch('autotest');
  FLock := SyncObjs.TCriticalSection.Create;
  FLines := TStringList.Create;
  FLoading := False;
  FDirty := False;
  FIdleTicks := 0;
  FBusy := False;
  FClean := False;
  FIssueCount := 0;
  FFatalCount := 0;
  FCheckMS := 0;
  FRunOK := False;
  FRunError := '';
  FPhase := 0;
  FBrokenIssues := -1;
  FCleanIssues := -1;
  FRunPass := False;
  FElapsedMS := 0;
  FLayoutOK := False;
  FLayoutAfterResizeOK := False;
  FShotOK := False;
  FShowTick := 0;
  FJumpHint := 'n/a';

  Build_Paths;
  Ensure_Script_File;
  Load_Script_File;
  Output_Memo.ReadOnly := True;
  Issues_View.ViewStyle := vsReport;
  Update_Status;
end;

procedure T_012_PascalScript_Syntax_Form.FormShow(Sender: TObject);
begin
  Application.ProcessMessages;
  FShowTick := KitQpc;
  FLayoutOK := Layout_OK;
  Diag('form show, layout=' + KitBoolStr(FLayoutOK));
  { The phase machine lives in the timer and is never reset here: resetting would
    restart the run on whatever text the previous phase left behind. }
  Ui_Timer.Enabled := True;
  if not FAutoTest then
      Do_Check;
end;

procedure T_012_PascalScript_Syntax_Form.FormClose(Sender: TObject;
  var ACloseAction: TCloseAction);
var
  started: Int64;
begin
  if FBusy then
    begin
      started := KitQpc;
      while FBusy and (KitMsSince(started) < 5000) do
        begin
          CheckThreadSync;
          Application.ProcessMessages;
          Sleep(1);
        end;
    end;
  Save_Run_Log;
  if not FShotOK then
      Save_Screen_Shot;
end;

procedure T_012_PascalScript_Syntax_Form.FormDestroy(Sender: TObject);
begin
  Ui_Timer.Enabled := False;
  FLines.Free;
  FLock.Free;
end;

procedure T_012_PascalScript_Syntax_Form.Build_Paths;
begin
  FScriptFile := ExeSideFile('_script.pas');
  FLogFile := ExeSideFile('_run.log');
  FShotFile := ExeSideFile('_screen.png');
  FDiagFile := ExeSideFile('_diag.log');
  if FAutoTest and FileExists(FDiagFile) then
      DeleteFile(FDiagFile);
end;

procedure T_012_PascalScript_Syntax_Form.Diag(const AText: string);
var
  sl: TStringList;
begin
  if not FAutoTest then
      Exit;
  { Both threads reach this routine (the worker reports nothing here, but the
    timer and the close path do), and a failed write must never break the demo. }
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
end;

procedure T_012_PascalScript_Syntax_Form.Ensure_Script_File;
var
  sl: TStringList;
begin
  if FileExists(FScriptFile) then
      Exit;
  sl := TStringList.Create;
  try
    sl.Text := CSampleBroken;
    KitSaveUtf8Text(FScriptFile, sl);
  finally
    sl.Free;
  end;
end;

procedure T_012_PascalScript_Syntax_Form.Load_Script_File;
var
  sl: TStringList;
begin
  if not FileExists(FScriptFile) then
      Exit;
  sl := TStringList.Create;
  try
    if KitLoadText(FScriptFile, sl) then
        Load_Text(sl.Text);
  finally
    sl.Free;
  end;
end;

procedure T_012_PascalScript_Syntax_Form.Load_Text(const AText: string);
begin
  { Loading the buffer must not look like typing, otherwise the idle timer fires a
    check for text the user never wrote. }
  FLoading := True;
  try
    Source_Memo.Text := AText;
  finally
    FLoading := False;
  end;
  FDirty := False;
  FIdleTicks := 0;
end;

procedure T_012_PascalScript_Syntax_Form.Source_MemoChange(Sender: TObject);
begin
  if FLoading then
      Exit;
  FDirty := True;
  FIdleTicks := 0;
  Update_Status;
end;

procedure T_012_PascalScript_Syntax_Form.Do_Check;
var
  engine: TZPascalScriptEngine;
  src, report: string;
  t0: Int64;
begin
  src := Source_Memo.Text;
  FDirty := False;
  FIdleTicks := 0;
  { GetTickCount only ticks every ~15 ms, which made a small file look like 0 ms.
    The checker is fast enough that the difference matters. }
  t0 := KitQpc;
  engine := TZPascalScriptEngine.Create;
  try
    { CheckSyntax builds a private parser, so it neither disturbs a loaded script
      nor needs the engine to be in any particular state. }
    FClean := engine.CheckSyntax(src, report);
  finally
    DisposeObject(engine);
  end;
  FCheckMS := KitMsSince(t0);
  FLastReport := report;
  Fill_Issues(report);
  Diag('check done clean=' + KitBoolStr(FClean) + ' issues=' +
    IntToStr(FIssueCount) + ' ms=' + FormatFloat('0.0', FCheckMS));
  Update_Status;
end;

procedure T_012_PascalScript_Syntax_Form.Fill_Issues(const AReport: string);
{ The report is "line L, col C: message" per diagnostic, but a message may itself
  span several lines and may end with a " (fatal)" marker. So a new row only starts
  on a header line; everything else is glued to the row above it. }
var
  sl: TStringList;
  i, p, line, col: Integer;
  lineBuf, rest, msg: string;
  item, last: TListItem;
  fatalCur: Boolean;

  procedure Flush_Row;
  begin
    if last = nil then
        Exit;
    { The " (fatal)" marker sits at the very end of a diagnostic, which for a
      multi-line message is not the header line - so the flag is decided here,
      on the assembled text, not while parsing the header. }
    if EndsText(' (fatal)', msg) then
      begin
        fatalCur := True;
        msg := Trim(Copy(msg, 1, Length(msg) - Length(' (fatal)')));
      end;
    { A list cell is one line; keep the continuation text but flatten the breaks. }
    msg := StringReplace(msg, LineEnding, ' / ', [rfReplaceAll]);
    last.SubItems[2] := IfThen(fatalCur, 'yes', 'no');
    last.SubItems[3] := Trim(msg);
    if fatalCur then
        Inc(FFatalCount);
    Inc(FIssueCount);
    last := nil;
  end;

begin
  Issues_View.Items.BeginUpdate;
  try
    Issues_View.Items.Clear;
    FIssueCount := 0;
    FFatalCount := 0;
    last := nil;
    msg := '';
    fatalCur := False;
    if Trim(AReport) = '' then
        Exit;

    sl := TStringList.Create;
    try
      sl.Text := AReport;
      for i := 0 to sl.Count - 1 do
        begin
          lineBuf := TrimRight(sl[i]);
          if Trim(lineBuf) = '' then
              Continue;

          line := -1;
          col := -1;
          if StartsText('line ', lineBuf) then
            begin
              rest := Copy(lineBuf, 6, MaxInt);
              p := Pos(', col ', rest);
              if p > 0 then
                begin
                  line := StrToIntDef(Trim(Copy(rest, 1, p - 1)), -1);
                  rest := Copy(rest, p + 6, MaxInt);
                  p := Pos(':', rest);
                  if p > 0 then
                      col := StrToIntDef(Trim(Copy(rest, 1, p - 1)), -1);
                end;
            end;

          if (line >= 0) and (col >= 0) then
            begin
              Flush_Row;
              p := Pos(':', rest);
              msg := Trim(Copy(rest, p + 1, MaxInt));
              fatalCur := EndsText(' (fatal)', msg);
              if fatalCur then
                  msg := Trim(Copy(msg, 1, Length(msg) - Length(' (fatal)')));
              item := Issues_View.Items.Add;
              item.Caption := IntToStr(Issues_View.Items.Count);
              item.SubItems.Add(IntToStr(line));
              item.SubItems.Add(IntToStr(col));
              item.SubItems.Add('no');
              item.SubItems.Add('');
              last := item;
            end
          else if last <> nil then
              msg := msg + LineEnding + Trim(lineBuf)
          else
            begin
              { Diagnostics without a position still deserve a row. }
              item := Issues_View.Items.Add;
              item.Caption := IntToStr(Issues_View.Items.Count);
              item.SubItems.Add('-1');
              item.SubItems.Add('-1');
              item.SubItems.Add('no');
              item.SubItems.Add(Trim(lineBuf));
              Inc(FIssueCount);
            end;
        end;
      Flush_Row;
    finally
      sl.Free;
    end;
  finally
    Issues_View.Items.EndUpdate;
  end;
end;

procedure T_012_PascalScript_Syntax_Form.Jump_To_Issue(AItem: TListItem);
var
  line, col, i, offset: Integer;
begin
  if AItem = nil then
      Exit;
  line := StrToIntDef(AItem.SubItems[0], -1);
  col := StrToIntDef(AItem.SubItems[1], -1);
  if (line < 1) or (line > Source_Memo.Lines.Count) then
      Exit;
  offset := 0;
  for i := 0 to line - 2 do
      Inc(offset, Length(Source_Memo.Lines[i]) + 2);
  if col > 0 then
      Inc(offset, col - 1);
  if offset > Source_Memo.GetTextLen then
      offset := Source_Memo.GetTextLen;
  Source_Memo.SetFocus;
  Source_Memo.SelStart := offset;
  { LCL has no EM_SCROLLCARET: setting SelStart on a focused edit control scrolls
    the caret into view through the widgetset. The caret is read back BEFORE the
    one-character selection is applied, because a selection parks the caret at its
    end and would report column+1. }
  FJumpHint := Format('caret want=%d:%d got=%d:%d', [line, col,
    Source_Memo.CaretPos.Y + 1, Source_Memo.CaretPos.X + 1]);
  Source_Memo.SelLength := 1;
  Diag(FJumpHint);
  Status_Bar.Panels[2].Text := Format('caret %d:%d', [line, col]);
end;

procedure T_012_PascalScript_Syntax_Form.Issues_ViewDblClick(Sender: TObject);
begin
  Jump_To_Issue(Issues_View.Selected);
end;

procedure T_012_PascalScript_Syntax_Form.Check_ButtonClick(Sender: TObject);
begin
  Do_Check;
end;

procedure T_012_PascalScript_Syntax_Form.Reset_ButtonClick(Sender: TObject);
begin
  Load_Text(CSampleBroken);
  Do_Check;
end;

procedure T_012_PascalScript_Syntax_Form.Start_Run;
begin
  if FBusy then
      Exit;
  if not FClean then
    begin
      { Running a buffer that failed the check would only repeat the parser error
        through Load; be explicit about it instead. }
      Output_Memo.Lines.Text := 'syntax errors present - fix them before running';
      Exit;
    end;
  Output_Memo.Clear;
  { The worker must not read the memo across threads, so the text is snapshotted
    here, on the UI thread, before the worker starts. }
  FSourceSnapshot := Source_Memo.Text;
  FLock.Enter;
  try
    FLines.Clear;
  finally
    FLock.Leave;
  end;
  FRunOK := False;
  FRunError := '';
  FBusy := True;
  FStartTick := KitQpc;
  Update_Status;
  Diag('run start');
  TCompute.RunM(nil, nil, @Worker_Run, @Worker_Done, @FIsRunning, @FIsExit);
end;

procedure T_012_PascalScript_Syntax_Form.Worker_Run(Sender: TCompute);
var
  engine: TZPascalScriptEngine;
  ok: Boolean;
begin
  engine := TZPascalScriptEngine.Create;
  try
    engine.OnOutput := @Worker_Output;
    ok := engine.Load(FSourceSnapshot);
    if ok then
      begin
        engine.Interpreter.MaxSteps := CStepLimit;
        { The step guard surfaces as an exception in some FPC builds, so the run is
          wrapped and the flag is classified by the returned value plus LastError. }
        try
          ok := engine.Run('Run');
        except
          on E: Exception do
            begin
              ok := False;
              Diag('worker: run raised ' + E.ClassName + ': ' + E.Message);
            end;
        end;
      end;
    FLock.Enter;
    try
      FRunOK := ok;
      if not ok then
          FRunError := Trim(engine.LastError);
    finally
      FLock.Leave;
    end;
  finally
    DisposeObject(engine);
  end;
end;

procedure T_012_PascalScript_Syntax_Form.Worker_Done(Sender: TCompute);
begin
  FBusy := False;
  FElapsedMS := KitMsSince(FStartTick);
  Diag('run done ok=' + KitBoolStr(FRunOK) + ' err=' + FRunError);
  Update_Status;
end;

procedure T_012_PascalScript_Syntax_Form.Worker_Output(const S: string);
begin
  FLock.Enter;
  try
    FLines.Add(S);
  finally
    FLock.Leave;
  end;
end;

procedure T_012_PascalScript_Syntax_Form.Ui_TimerTimer(Sender: TObject);
var
  pending: TStringList;
begin
  { Pump Z.Core's main-thread queue so TCompute.OnDone is delivered. }
  CheckThreadSync;

  if FLines.Count > 0 then
    begin
      pending := TStringList.Create;
      try
        FLock.Enter;
        try
          pending.Assign(FLines);
          FLines.Clear;
        finally
          FLock.Leave;
        end;
        { LCL silently drops SelText on a read-only memo; the Kit toggles ReadOnly
          around the append for us. Engine output already ends with CRLF. }
        KitMemoAppendRaw(Output_Memo, pending.Text);
      finally
        pending.Free;
      end;
    end;

  { Idle-driven re-check: 400 ms of silence after the last keystroke. }
  if FDirty and (not FBusy) then
    begin
      Inc(FIdleTicks);
      if FIdleTicks * Integer(Ui_Timer.Interval) >= 400 then
          Do_Check;
    end;

  Update_Status;

  if FAutoTest then
    case FPhase of
      0:
        begin
          FPhase := 1;
          Do_Check;
          FBrokenIssues := FIssueCount;
          FBrokenMS := FCheckMS;
          FBrokenReport := FLastReport;
          { Exercise the caret jump on a real diagnostic before the buffer changes. }
          if Issues_View.Items.Count > 0 then
              Jump_To_Issue(Issues_View.Items[0]);
          Diag('autotest: broken sample issues=' + IntToStr(FBrokenIssues));
        end;
      1:
        begin
          FPhase := 2;
          Load_Text(CSampleClean);
          Do_Check;
          FCleanIssues := FIssueCount;
          FCleanMS := FCheckMS;
          Diag('autotest: clean sample issues=' + IntToStr(FCleanIssues));
        end;
      2:
        begin
          FPhase := 3;
          Start_Run;
        end;
      3:
        if not FBusy then
          begin
            FPhase := 4;
            FRunPass := FRunOK;
            Finish_AutoTest;
          end;
    end;
end;

procedure T_012_PascalScript_Syntax_Form.Finish_AutoTest;
begin
  { Stop the timer before closing: a Close() issued from a timer does not always
    reach OnClose, so the artefacts are written here explicitly. }
  Ui_Timer.Enabled := False;
  Diag('autotest: finished, layout check');
  Check_Layout_With_Resize;
  Diag('layout ' + KitBoolStr(FLayoutOK) + '/' +
    KitBoolStr(FLayoutAfterResizeOK) + ' | ' + Layout_Report);
  Repaint;
  Application.ProcessMessages;
  Save_Screen_Shot;
  Save_Run_Log;
  Close;
end;

procedure T_012_PascalScript_Syntax_Form.Update_Status;
var
  stateText: string;
begin
  if FDirty then
      stateText := 'typing (check pending)'
  else if FBusy then
      stateText := 'running'
  else if FClean then
      stateText := 'clean'
  else
      stateText := Format('%d issue(s)', [FIssueCount]);

  Check_Button.Enabled := not FBusy;
  Run_Button.Enabled := (not FBusy) and FClean;

  Status_Bar.Panels[0].Text := 'state: ' + stateText;
  if FClean and (FIssueCount = 0) then
      Status_Bar.Panels[1].Text := Format('checked in %.1f ms', [FCheckMS])
  else
      Status_Bar.Panels[1].Text := Format('issues %d  fatal %d  in %.1f ms',
        [FIssueCount, FFatalCount, FCheckMS]);
  if FBusy then
      Status_Bar.Panels[2].Text := 'running'
  else if FRunOK then
      Status_Bar.Panels[2].Text := Format('run ok %.0f ms', [FElapsedMS])
  else if FRunError <> '' then
      Status_Bar.Panels[2].Text := 'run error';
end;

procedure T_012_PascalScript_Syntax_Form.FormKeyDown(Sender: TObject;
  var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_F9:
      begin
        Key := 0;
        Check_ButtonClick(nil);
      end;
    VK_F5:
      begin
        Key := 0;
        Run_ButtonClick(nil);
      end;
    VK_F7:
      begin
        Key := 0;
        Reset_ButtonClick(nil);
      end;
  end;
end;

procedure T_012_PascalScript_Syntax_Form.Run_ButtonClick(Sender: TObject);
begin
  Start_Run;
end;

function T_012_PascalScript_Syntax_Form.Layout_OK: Boolean;
begin
  { Aligned children fill their container: LCL client rects start at (0,0), there
    is no VCL style 2 px group box inset. }
  Result :=
    (Tool_Panel.Left = 0) and
    (Tool_Panel.Top = 0) and
    (Tool_Panel.Width = ClientWidth) and
    (Source_Group.Left = 0) and
    (Source_Group.Top = Tool_Panel.Height) and
    (Source_Group.Width = ClientWidth) and
    (Source_Group.Top + Source_Group.Height = Split_Iss.Top) and
    (Split_Iss.Left = 0) and
    (Split_Iss.Width = ClientWidth) and
    (Split_Iss.Top + Split_Iss.Height = Issues_Group.Top) and
    (Issues_Group.Left = 0) and
    (Issues_Group.Width = ClientWidth) and
    (Issues_Group.Top + Issues_Group.Height = Split_Out.Top) and
    (Split_Out.Left = 0) and
    (Split_Out.Width = ClientWidth) and
    (Split_Out.Top + Split_Out.Height = Output_Group.Top) and
    (Output_Group.Left = 0) and
    (Output_Group.Width = ClientWidth) and
    (Output_Group.Top + Output_Group.Height = Status_Bar.Top) and
    (Status_Bar.Top + Status_Bar.Height = ClientHeight) and
    (Source_Memo.Left = 0) and
    (Source_Memo.Top = 0) and
    (Source_Memo.Width = Source_Group.ClientWidth) and
    (Source_Memo.Height = Source_Group.ClientHeight) and
    (Issues_View.Left = 0) and
    (Issues_View.Top = 0) and
    (Issues_View.Width = Issues_Group.ClientWidth) and
    (Issues_View.Height = Issues_Group.ClientHeight) and
    (Output_Memo.Left = 0) and
    (Output_Memo.Top = 0) and
    (Output_Memo.Width = Output_Group.ClientWidth) and
    (Output_Memo.Height = Output_Group.ClientHeight);
end;

function T_012_PascalScript_Syntax_Form.Layout_Report: string;
begin
  Result := Format
    ('client=%dx%d toolbar=%d source=%d..%d split_iss=%d issues=%d..%d split_out=%d output=%d..%d status=%d | memo=%d..%d/%d..%d issues=%d..%d/%d..%d',
    [ClientWidth, ClientHeight, Tool_Panel.Height,
     Source_Group.Top, Source_Group.Top + Source_Group.Height,
     Split_Iss.Top,
     Issues_Group.Top, Issues_Group.Top + Issues_Group.Height,
     Split_Out.Top,
     Output_Group.Top, Output_Group.Top + Output_Group.Height,
     Status_Bar.Top,
     Source_Memo.Left, Source_Memo.Left + Source_Memo.Width,
     Source_Memo.Top, Source_Memo.Top + Source_Memo.Height,
     Issues_View.Left, Issues_View.Left + Issues_View.Width,
     Issues_View.Top, Issues_View.Top + Issues_View.Height]);
end;

procedure T_012_PascalScript_Syntax_Form.Check_Layout_With_Resize;
var
  w0, h0: Integer;
begin
  Application.ProcessMessages;
  FLayoutOK := Layout_OK;
  if not FAutoTest then
      Exit;
  w0 := Width;
  h0 := Height;
  Width := 1320;
  Height := 840;
  Application.ProcessMessages;
  FLayoutAfterResizeOK := Layout_OK;
  Width := w0;
  Height := h0;
  Application.ProcessMessages;
end;

procedure T_012_PascalScript_Syntax_Form.Save_Run_Log;
var
  sl: TStringList;
  resizeText: string;
begin
  if FLogFile = '' then
      Exit;
  if FAutoTest then
      resizeText := KitBoolStr(FLayoutAfterResizeOK)
  else
      resizeText := 'n/a (manual run)';

  sl := TStringList.Create;
  try
    sl.Add('PascalScript 012 - Syntax Bench');
    sl.Add('time          : ' + DateTimeToStr(Now));
    sl.Add('exe           : ' + ExtractFileName(ParamStr(0)));
    sl.Add('script        : ' + ExtractFileName(FScriptFile));
    sl.Add('broken issues : ' + IntToStr(FBrokenIssues) + ' in ' +
      FormatFloat('0.0', FBrokenMS) + ' ms');
    sl.Add('clean issues  : ' + IntToStr(FCleanIssues) + ' in ' +
      FormatFloat('0.0', FCleanMS) + ' ms');
    sl.Add('check clean   : ' + KitBoolStr(FClean));
    sl.Add('run ok        : ' + KitBoolStr(FRunPass));
    if FRunError <> '' then
        sl.Add('run error     : ' + FRunError);
    sl.Add('run ms        : ' + FormatFloat('0.000', FElapsedMS));
    sl.Add('caret jump    : ' + FJumpHint);
    sl.Add('layout ok     : ' + KitBoolStr(FLayoutOK) +
      '   after resize: ' + resizeText);
    sl.Add('layout        : ' + Layout_Report);
    sl.Add('screenshot    : ' + KitBoolStr(FShotOK));
    sl.Add('');
    sl.Add('--- issues of the broken sample ---');
    if Trim(FBrokenReport) = '' then
        sl.Add('none')
    else
        sl.Add(FBrokenReport);
    sl.Add('');
    sl.Add('--- run output ---');
    sl.AddStrings(Output_Memo.Lines);
    KitSaveUtf8Text(FLogFile, sl);
  finally
    sl.Free;
  end;
end;

procedure T_012_PascalScript_Syntax_Form.Save_Screen_Shot;
begin
  if FShotFile = '' then
      Exit;
  FShotOK := KitSaveFormPng(Self, FShotFile);
end;

end.
