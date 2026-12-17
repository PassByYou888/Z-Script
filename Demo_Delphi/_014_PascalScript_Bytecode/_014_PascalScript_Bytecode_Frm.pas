unit _014_PascalScript_Bytecode_Frm;

{ -----------------------------------------------------------------------------
  Demo 014: Bytecode Inspector
  Purpose : look at what the engine compiles the script into, and at what the
            stack VM actually executes.
              * CompileBytecode turns the parse tree into TZPSBytecodeProgram;
                every method gets one TZPSVMCode block, and each block dumps its
                instruction stream with the opcode names the engine exports;
              * the VM is a real second backend, not a preview: the same script
                runs on the tree walker and on the VM, and both outputs have to
                match;
              * VM.ExecutedInstructions is the only counter that tells how much
                work the bytecode path did, which is what makes the comparison
                meaningful instead of just "two timings".
  Notes   : - the inspector keeps one loaded engine so the dump stays stable
              while the user clicks around; the comparison runs on its own
              engines in a worker, because a backend switch is not thread safe
              against a live dump;
            - "-autotest" compiles, checks the dump is non-empty, compares the
              two backends, checks the layout, then writes log and screenshot.
  ----------------------------------------------------------------------------- }

{$I ..\..\src\ZS.Define.inc}
interface

uses
  Winapi.Windows, Winapi.Messages,
  System.SysUtils, System.Classes, System.SyncObjs, System.UITypes, System.StrUtils,
  System.Diagnostics,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls,
  Vcl.ExtCtrls, Vcl.ComCtrls, Vcl.Imaging.pngimage,

  ZS.Core, ZS.PascalStrings, ZS.PascalScript.Engine, ZS.PascalScript.Bytecode;

type
  T_014_PascalScript_Bytecode_Form = class(TForm)
    Tool_Panel: TPanel;
    Compile_Button: TButton;
    Compare_Button: TButton;
    Hint_Label: TLabel;
    Status_Bar: TStatusBar;
    Left_Panel: TPanel;
    Info_Group: TGroupBox;
    Info_Memo: TMemo;
    Codes_Group: TGroupBox;
    Codes_List: TListBox;
    Split_Left: TSplitter;
    Work_Panel: TPanel;
    Source_Group: TGroupBox;
    Source_Memo: TMemo;
    Split_Out: TSplitter;
    Dump_Group: TGroupBox;
    Dump_Memo: TMemo;
    Ui_Timer: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure Compile_ButtonClick(Sender: TObject);
    procedure Compare_ButtonClick(Sender: TObject);
    procedure Codes_ListClick(Sender: TObject);
    procedure Ui_TimerTimer(Sender: TObject);
  private
    FLock: TCriticalSection;
    FEngine: TZPascalScriptEngine;
    FDir: string;
    FBase: string;
    FScriptFile: string;
    FLogFile: string;
    FShotFile: string;
    FDiagFile: string;
    FAutoTest: Boolean;
    FSource: string;
    FCompileOK: Boolean;
    FCompileError: string;
    FParseMS: Double;
    FCompileMS: Double;
    FCodeCount: Integer;
    FInstrCount: Integer;
    FSelectedCode: string;
    FTreeMS: Double;
    FVMMS: Double;
    FVMOps: Int64;
    FTreeOK: Boolean;
    FVMRunOK: Boolean;
    FOutputMatch: Boolean;
    FRunError: string;
    FBusy: Boolean;
    FIsRunning: Boolean;
    FIsExit: Boolean;
    FPhase: Integer;
    FLayoutOK: Boolean;
    FLayoutAfterResizeOK: Boolean;
    FWorkerText: string;
    procedure Build_Paths;
    procedure Ensure_Script_File;
    procedure Load_Source;
    procedure Compile_Now;
    procedure Fill_Codes;
    procedure Show_Code(AIndex: Integer);
    procedure Show_Stats;
    procedure Compare_Backends;
    procedure Worker_Compare(Sender: TCompute);
    procedure Worker_Output(const S: string);
    procedure Worker_Done(Sender: TCompute);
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
  _014_PascalScript_Bytecode_Form: T_014_PascalScript_Bytecode_Form;

implementation

{$R *.dfm}

const
  { MaxSteps is charged per statement on the tree walker but per instruction on
    the VM: the VM runs many instructions for one statement, so an identical
    budget trips far earlier there. Hosts that arm the guard must scale it per
    backend. 150000 statements and 4000000 VM instructions are roughly
    comparable for the script below. }
  CStepLimitTree = 150000;
  CStepLimitVM = 4000000;

  CScript =
    'unit BytecodeBench;' + sLineBreak +
    '' + sLineBreak +
    'interface' + sLineBreak +
    '' + sLineBreak +
    'function Work: Integer;' + sLineBreak +
    'procedure Run;' + sLineBreak +
    '' + sLineBreak +
    'implementation' + sLineBreak +
    '' + sLineBreak +
    'function Work: Integer;' + sLineBreak +
    'var' + sLineBreak +
    '  i, total: Integer;' + sLineBreak +
    'begin' + sLineBreak +
    '  total := 0;' + sLineBreak +
    '  for i := 1 to 20000 do' + sLineBreak +
    '      total := total + (i mod 7);' + sLineBreak +
    '  Result := total;' + sLineBreak +
    'end;' + sLineBreak +
    '' + sLineBreak +
    'procedure Run;' + sLineBreak +
    'begin' + sLineBreak +
    '  WriteLn(''work = '' + IntToStr(Work));' + sLineBreak +
    'end;' + sLineBreak +
    '' + sLineBreak +
    'end.';

procedure T_014_PascalScript_Bytecode_Form.FormCreate(Sender: TObject);
begin
  FAutoTest := FindCmdLineSwitch('autotest');
  FLock := TCriticalSection.Create;
  FEngine := nil;
  FCompileOK := False;
  FCompileError := '';
  FParseMS := 0;
  FCompileMS := 0;
  FCodeCount := 0;
  FInstrCount := 0;
  FSelectedCode := '';
  FTreeMS := 0;
  FVMMS := 0;
  FVMOps := 0;
  FTreeOK := False;
  FVMRunOK := False;
  FOutputMatch := False;
  FRunError := '';
  FBusy := False;
  FPhase := 0;
  FLayoutOK := False;
  FLayoutAfterResizeOK := False;
  FWorkerText := '';

  Build_Paths;
  Ensure_Script_File;
  Load_Source;
  Compile_Now;
  Update_Status;
end;

procedure T_014_PascalScript_Bytecode_Form.FormShow(Sender: TObject);
begin
  Application.ProcessMessages;
  FLayoutOK := Layout_OK;
  Diag('form show, layout=' + BoolToStr(FLayoutOK, True));
end;

procedure T_014_PascalScript_Bytecode_Form.FormClose(Sender: TObject;
  var Action: TCloseAction);
var
  started: Cardinal;
begin
  if FBusy then
    begin
      started := GetTickCount;
      while FBusy and (GetTickCount - started < 5000) do
        begin
          CheckThreadSync;
          Application.ProcessMessages;
          Sleep(1);
        end;
    end;
  Save_Run_Log;
  Save_Screen_Shot;
end;

procedure T_014_PascalScript_Bytecode_Form.FormDestroy(Sender: TObject);
begin
  Ui_Timer.Enabled := False;
  if FEngine <> nil then
    begin
      FEngine.Unload;
      FreeAndNil(FEngine);
    end;
  FLock.Free;
end;

procedure T_014_PascalScript_Bytecode_Form.Build_Paths;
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

procedure T_014_PascalScript_Bytecode_Form.Diag(const AText: string);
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

procedure T_014_PascalScript_Bytecode_Form.Ensure_Script_File;
var
  sl: TStringList;
begin
  if FileExists(FScriptFile) then
      Exit;
  sl := TStringList.Create;
  try
    sl.Text := CScript;
    sl.SaveToFile(FScriptFile, TEncoding.UTF8);
  finally
    sl.Free;
  end;
end;

procedure T_014_PascalScript_Bytecode_Form.Load_Source;
var
  sl: TStringList;
begin
  sl := TStringList.Create;
  try
    if FileExists(FScriptFile) then
        sl.LoadFromFile(FScriptFile, TEncoding.UTF8);
    FSource := sl.Text;
  finally
    sl.Free;
  end;
  Source_Memo.Text := FSource;
end;

procedure T_014_PascalScript_Bytecode_Form.Compile_Now;
var
  sw: TStopwatch;
begin
  if FEngine <> nil then
    begin
      FEngine.Unload;
      FreeAndNil(FEngine);
    end;
  Codes_List.Items.Clear;
  Dump_Memo.Clear;
  Info_Memo.Clear;
  FCompileOK := False;
  FCompileError := '';
  FCodeCount := 0;
  FInstrCount := 0;
  FSelectedCode := '';

  FEngine := TZPascalScriptEngine.Create;
  sw := TStopwatch.StartNew;
  if not FEngine.Load(FSource) then
      FCompileError := 'load: ' + Trim(FEngine.LastError)
  else
    begin
      FParseMS := sw.Elapsed.TotalMilliseconds;
      sw := TStopwatch.StartNew;
      if not FEngine.CompileBytecode then
          FCompileError := 'compile: ' + Trim(FEngine.LastError)
      else
        begin
          FCompileMS := sw.Elapsed.TotalMilliseconds;
          FCodeCount := FEngine.BytecodeProgram.Count;
          FInstrCount := FEngine.BytecodeProgram.InstructionCount;
          { An empty program would still return True from Compile; treat it as a
            failure because there is nothing to inspect. }
          FCompileOK := (FCodeCount > 0) and (FInstrCount > 0);
          if not FCompileOK then
              FCompileError := 'program is empty';
        end;
    end;

  Fill_Codes;
  Show_Stats;
  Diag(Format('compile ok=%s codes=%d instr=%d parse=%.1f compile=%.1f err=%s',
    [BoolToStr(FCompileOK, True), FCodeCount, FInstrCount,
     FParseMS, FCompileMS, FCompileError]));
  Update_Status;
end;

procedure T_014_PascalScript_Bytecode_Form.Fill_Codes;
var
  i: Integer;
  code: TZPSVMCode;
  itemText: string;
begin
  Codes_List.Items.Clear;
  if not FCompileOK then
      Exit;
  for i := 0 to FEngine.BytecodeProgram.Count - 1 do
    begin
      code := FEngine.BytecodeProgram.Items[i];
      itemText := code.Name.Text;
      if Trim(itemText) = '' then
          itemText := 'code #' + IntToStr(i);
      Codes_List.Items.Add(Format('%-22s %4d instr', [itemText, code.Count]));
    end;
  if Codes_List.Items.Count > 0 then
      Codes_List.ItemIndex := 0;
  Show_Code(0);
end;

procedure T_014_PascalScript_Bytecode_Form.Show_Code(AIndex: Integer);
var
  code: TZPSVMCode;
  sl: TStringList;
begin
  Dump_Memo.Clear;
  if not FCompileOK then
      Exit;
  if (AIndex < 0) or (AIndex >= FEngine.BytecodeProgram.Count) then
      Exit;
  code := FEngine.BytecodeProgram.Items[AIndex];
  FSelectedCode := code.Name.Text;
  sl := TStringList.Create;
  try
    sl.Add('block        : ' + FSelectedCode);
    sl.Add('instructions : ' + IntToStr(code.Count));
    if code.Count > 0 then
      begin
        sl.Add('first op     : ' + ZPSVMOpcodeName(code.Instructions[0].Op));
        sl.Add('last op      : ' + ZPSVMOpcodeName(code.Instructions[code.Count - 1].Op));
      end;
    sl.Add('');
    sl.Add('--- instruction stream ---');
    { The engine's own dump already knows how to print operands, so it is used as
      is: this pane must show exactly what the VM would execute. }
    sl.Add(code.Dump);
    Dump_Memo.Lines.Assign(sl);
  finally
    sl.Free;
  end;
end;

procedure T_014_PascalScript_Bytecode_Form.Show_Stats;
var
  sl: TStringList;
begin
  sl := TStringList.Create;
  try
    sl.Add('compile ok : ' + BoolToStr(FCompileOK, True));
    if FCompileError <> '' then
        sl.Add('error      : ' + FCompileError);
    sl.Add(Format('parse ms   : %.1f', [FParseMS]));
    sl.Add(Format('compile ms : %.1f', [FCompileMS]));
    sl.Add('blocks     : ' + IntToStr(FCodeCount));
    sl.Add('instrs     : ' + IntToStr(FInstrCount));
    sl.Add('step budget: tree ' + IntToStr(CStepLimitTree) + ' stmt / vm ' + IntToStr(CStepLimitVM) + ' instr');
    sl.Add('');
    sl.Add('--- backend comparison ---');
    if FVMOps > 0 then
      begin
        sl.Add(Format('treewalk   : %s  %.1f ms', [BoolToStr(FTreeOK, True), FTreeMS]));
        sl.Add(Format('vm         : %s  %.1f ms', [BoolToStr(FVMRunOK, True), FVMMS]));
        sl.Add('vm ops     : ' + IntToStr(FVMOps));
        sl.Add('same output: ' + BoolToStr(FOutputMatch, True));
        if FRunError <> '' then
            sl.Add('error      : ' + FRunError);
      end
    else
        sl.Add('(press F5 to run both backends)');
    Info_Memo.Lines.Assign(sl);
  finally
    sl.Free;
  end;
end;

procedure T_014_PascalScript_Bytecode_Form.Codes_ListClick(Sender: TObject);
begin
  Show_Code(Codes_List.ItemIndex);
end;

procedure T_014_PascalScript_Bytecode_Form.Compile_ButtonClick(Sender: TObject);
begin
  Compile_Now;
end;

procedure T_014_PascalScript_Bytecode_Form.Compare_ButtonClick(Sender: TObject);
begin
  Compare_Backends;
end;

procedure T_014_PascalScript_Bytecode_Form.Compare_Backends;
begin
  if FBusy then
      Exit;
  if not FCompileOK then
    begin
      Info_Memo.Lines.Add('(compile failed - nothing to compare)');
      Exit;
    end;
  FBusy := True;
  FTreeOK := False;
  FVMRunOK := False;
  FOutputMatch := False;
  FTreeMS := 0;
  FVMMS := 0;
  FVMOps := 0;
  FRunError := '';
  Update_Status;
  Diag('compare start');
  TCompute.RunM(nil, nil, Worker_Compare, Worker_Done, @FIsRunning, @FIsExit);
end;

procedure T_014_PascalScript_Bytecode_Form.Worker_Output(const S: string);
begin
  { Runs on the worker thread; the lock also covers the two sequential engines
    that share this sink. }
  FLock.Enter;
  try
    FWorkerText := FWorkerText + S;
  finally
    FLock.Leave;
  end;
end;

procedure T_014_PascalScript_Bytecode_Form.Worker_Compare(Sender: TCompute);

  function Run_Once(AUseVM: Boolean; out AOutput: string; out AMS: Double;
    out AOps: Int64; out AOK: Boolean; out AError: string): Boolean;
  var
    engine: TZPascalScriptEngine;
    sw: TStopwatch;
  begin
    AOutput := '';
    AMS := 0;
    AOps := 0;
    AOK := False;
    AError := '';
    FLock.Enter;
    try
      FWorkerText := '';
    finally
      FLock.Leave;
    end;

    engine := TZPascalScriptEngine.Create;
    try
      { Each backend gets its own engine: the interpreter holds the loaded state,
        so reusing one engine across backends could leave a stale VM behind. }
      engine.OnOutput := Worker_Output;
      Result := engine.Load(FSource);
      if not Result then
        begin
          AError := Trim(engine.LastError);
          Exit;
        end;
      if AUseVM then
          engine.Interpreter.MaxSteps := CStepLimitVM
      else
          engine.Interpreter.MaxSteps := CStepLimitTree;
      if AUseVM then
          engine.ExecutionBackend := ebBytecode;
      sw := TStopwatch.StartNew;
      AOK := engine.Run('Run');
      AMS := sw.Elapsed.TotalMilliseconds;
      if not AOK then
          AError := Trim(engine.LastError)
      else
        begin
          FLock.Enter;
          try
            AOutput := FWorkerText;
          finally
            FLock.Leave;
          end;
          if AUseVM and (engine.VM <> nil) then
              AOps := engine.VM.ExecutedInstructions;
        end;
      engine.Unload;
    finally
      engine.Free;
    end;
  end;

var
  outTree, outVM, err: string;
  okTree, okVM: Boolean;
begin
  Run_Once(False, outTree, FTreeMS, FVMOps, okTree, err);
  FTreeOK := okTree;
  if not okTree then
      FRunError := 'treewalk: ' + err;

  Run_Once(True, outVM, FVMMS, FVMOps, okVM, err);
  FVMRunOK := okVM;
  if not okVM then
      FRunError := 'vm: ' + err;

  { Both backends have to produce the same text: that is the actual correctness
    claim, the timings alone prove nothing. }
  FOutputMatch := okTree and okVM and (Trim(outTree) <> '') and
    (Trim(outTree) = Trim(outVM));
end;

procedure T_014_PascalScript_Bytecode_Form.Worker_Done(Sender: TCompute);
begin
  FBusy := False;
  Show_Stats;
  Diag(Format('compare done tree=%s vm=%s ops=%d match=%s',
    [BoolToStr(FTreeOK, True), BoolToStr(FVMRunOK, True), FVMOps,
     BoolToStr(FOutputMatch, True)]));
  Update_Status;
end;

procedure T_014_PascalScript_Bytecode_Form.Ui_TimerTimer(Sender: TObject);
begin
  CheckThreadSync;
  Update_Status;

  if FAutoTest then
    case FPhase of
      0:
        begin
          FPhase := 1;
          Diag('autotest: compile already done, starting compare');
          Compare_Backends;
        end;
      1:
        if not FBusy then
          begin
            FPhase := 2;
            Finish_AutoTest;
          end;
    end;
end;

procedure T_014_PascalScript_Bytecode_Form.Finish_AutoTest;
begin
  Ui_Timer.Enabled := False;
  Diag('autotest: finished, layout check');
  Check_Layout_With_Resize;
  Diag('layout ' + BoolToStr(FLayoutOK, True) + '/' +
    BoolToStr(FLayoutAfterResizeOK, True) + ' | ' + Layout_Report);
  Save_Run_Log;
  { The capture happens right after a resize test: without a repaint the
    memos can still be blank in the bitmap even though their text is present. }
  Repaint;
  Application.ProcessMessages;
  Sleep(80);
  Save_Screen_Shot;
  Close;
end;

procedure T_014_PascalScript_Bytecode_Form.Update_Status;
var
  stateText: string;
begin
  if FBusy then
      stateText := 'comparing backends'
  else if FCompileOK and FOutputMatch then
      stateText := 'compiled + verified'
  else if FCompileOK then
      stateText := 'compiled'
  else
      stateText := 'compile failed';

  Compile_Button.Enabled := not FBusy;
  Compare_Button.Enabled := (not FBusy) and FCompileOK;

  Status_Bar.Panels[0].Text := 'state: ' + stateText;
  Status_Bar.Panels[1].Text := Format('blocks %d   instrs %d   ops %d',
    [FCodeCount, FInstrCount, FVMOps]);
  if FVMOps > 0 then
      Status_Bar.Panels[2].Text := Format('tree %.1f / vm %.1f ms', [FTreeMS, FVMMS])
  else
      Status_Bar.Panels[2].Text := 'no run yet';
end;

procedure T_014_PascalScript_Bytecode_Form.FormKeyDown(Sender: TObject;
  var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_F7:
      begin
        Key := 0;
        Compile_ButtonClick(nil);
      end;
    VK_F5:
      begin
        Key := 0;
        Compare_ButtonClick(nil);
      end;
  end;
end;

function T_014_PascalScript_Bytecode_Form.Layout_OK: Boolean;
begin
  Result :=
    (Tool_Panel.Left = 0) and
    (Tool_Panel.Top = 0) and
    (Tool_Panel.Width = ClientWidth) and
    (Left_Panel.Left = 0) and
    (Left_Panel.Top = Tool_Panel.Height) and
    (Left_Panel.Width = 380) and
    (Left_Panel.Top + Left_Panel.Height = Status_Bar.Top) and
    (Info_Group.Left = 0) and
    (Info_Group.Width = Left_Panel.ClientWidth) and
    (Info_Group.Top + Info_Group.Height = Left_Panel.ClientHeight) and
    (Codes_Group.Left = 0) and
    (Codes_Group.Top = 0) and
    (Codes_Group.Width = Left_Panel.ClientWidth) and
    (Codes_Group.Top + Codes_Group.Height = Info_Group.Top) and
    (Split_Left.Left = Left_Panel.Width) and
    (Split_Left.Top = Left_Panel.Top) and
    (Split_Left.Height = Left_Panel.Height) and
    (Work_Panel.Left = Split_Left.Left + Split_Left.Width) and
    (Work_Panel.Top = Left_Panel.Top) and
    (Work_Panel.Width = ClientWidth - Work_Panel.Left) and
    (Work_Panel.Height = Left_Panel.Height) and
    (Dump_Group.Left = 0) and
    (Dump_Group.Top = 0) and
    (Dump_Group.Width = Work_Panel.ClientWidth) and
    (Dump_Group.Top + Dump_Group.Height = Split_Out.Top) and
    (Split_Out.Top + Split_Out.Height = Source_Group.Top) and
    (Split_Out.Width = Work_Panel.ClientWidth) and
    (Source_Group.Left = 0) and
    (Source_Group.Width = Work_Panel.ClientWidth) and
    (Source_Group.Top + Source_Group.Height = Work_Panel.ClientHeight) and
    (Status_Bar.Top + Status_Bar.Height = ClientHeight) and
    (Codes_List.Left = 2) and
    (Codes_List.Top = 23) and
    (Codes_List.Left + Codes_List.Width = Codes_Group.ClientWidth - 2) and
    (Codes_List.Top + Codes_List.Height = Codes_Group.ClientHeight - 2) and
    (Info_Memo.Left = 2) and
    (Info_Memo.Top = 23) and
    (Info_Memo.Left + Info_Memo.Width = Info_Group.ClientWidth - 2) and
    (Info_Memo.Top + Info_Memo.Height = Info_Group.ClientHeight - 2) and
    (Dump_Memo.Left = 2) and
    (Dump_Memo.Top = 23) and
    (Dump_Memo.Left + Dump_Memo.Width = Dump_Group.ClientWidth - 2) and
    (Dump_Memo.Top + Dump_Memo.Height = Dump_Group.ClientHeight - 2) and
    (Source_Memo.Left = 2) and
    (Source_Memo.Top = 23) and
    (Source_Memo.Left + Source_Memo.Width = Source_Group.ClientWidth - 2) and
    (Source_Memo.Top + Source_Memo.Height = Source_Group.ClientHeight - 2);
end;

function T_014_PascalScript_Bytecode_Form.Layout_Report: string;
begin
  Result := Format
    ('client=%dx%d toolbar=%d status=%d | left=%d..%d w=%d codes=%d..%d info=%d..%d | work=%d..%d w=%d dump=%d..%d source=%d..%d | dump_memo=%d..%d/%d..%d',
    [ClientWidth, ClientHeight, Tool_Panel.Height, Status_Bar.Top,
     Left_Panel.Left, Left_Panel.Left + Left_Panel.Width, Left_Panel.Width,
     Codes_Group.Top, Codes_Group.Top + Codes_Group.Height,
     Info_Group.Top, Info_Group.Top + Info_Group.Height,
     Work_Panel.Left, Work_Panel.Left + Work_Panel.Width, Work_Panel.Width,
     Dump_Group.Top, Dump_Group.Top + Dump_Group.Height,
     Source_Group.Top, Source_Group.Top + Source_Group.Height,
     Dump_Memo.Left, Dump_Memo.Left + Dump_Memo.Width,
     Dump_Memo.Top, Dump_Memo.Top + Dump_Memo.Height]);
end;

procedure T_014_PascalScript_Bytecode_Form.Check_Layout_With_Resize;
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
  Height := 880;
  Application.ProcessMessages;
  FLayoutAfterResizeOK := Layout_OK;
  Width := w0;
  Height := h0;
  Application.ProcessMessages;
end;

procedure T_014_PascalScript_Bytecode_Form.Save_Run_Log;
var
  sl: TStringList;
  resizeText: string;
begin
  if FLogFile = '' then
      Exit;
  if FAutoTest then
      resizeText := BoolToStr(FLayoutAfterResizeOK, True)
  else
      resizeText := 'n/a (manual run)';

  sl := TStringList.Create;
  try
    sl.Add('PascalScript 014 - Bytecode Inspector');
    sl.Add('time         : ' + DateTimeToStr(Now));
    sl.Add('exe          : ' + ExtractFileName(ParamStr(0)));
    sl.Add('script       : ' + ExtractFileName(FScriptFile));
    sl.Add('compile ok   : ' + BoolToStr(FCompileOK, True));
    if FCompileError <> '' then
        sl.Add('compile error: ' + FCompileError);
    sl.Add('parse ms     : ' + FormatFloat('0.0', FParseMS));
    sl.Add('compile ms   : ' + FormatFloat('0.0', FCompileMS));
    sl.Add('blocks       : ' + IntToStr(FCodeCount));
    sl.Add('instructions : ' + IntToStr(FInstrCount));
    sl.Add('treewalk     : ' + BoolToStr(FTreeOK, True) + '  ' +
      FormatFloat('0.0', FTreeMS) + ' ms');
    sl.Add('vm           : ' + BoolToStr(FVMRunOK, True) + '  ' +
      FormatFloat('0.0', FVMMS) + ' ms');
    sl.Add('vm ops       : ' + IntToStr(FVMOps));
    sl.Add('same output  : ' + BoolToStr(FOutputMatch, True));
    if FRunError <> '' then
        sl.Add('run error    : ' + FRunError);
    sl.Add('layout ok    : ' + BoolToStr(FLayoutOK, True) +
      '   after resize: ' + resizeText);
    sl.Add('layout       : ' + Layout_Report);
    sl.Add('');
    sl.Add('--- stats pane ---');
    sl.AddStrings(Info_Memo.Lines);
    sl.Add('');
    sl.Add('--- dump of the selected block (' + FSelectedCode + ') ---');
    sl.AddStrings(Dump_Memo.Lines);
    sl.SaveToFile(FLogFile, TEncoding.UTF8);
  finally
    sl.Free;
  end;
end;

procedure T_014_PascalScript_Bytecode_Form.Save_Screen_Shot;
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
