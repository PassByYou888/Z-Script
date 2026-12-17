unit _013_PascalScript_UnitStore_Frm;

{ -----------------------------------------------------------------------------
  Demo 013: Unit Store  (Lazarus / FPC port of
  S:\PascalScript_Demo\_013_PascalScript_UnitStore)

  Purpose : run a script whose units have no file on disk at all.
              * the host answers the two unit channels itself: OnResolveUnit maps
                a unit name to a pseudo path ("mem://Name") and OnReadUnitText
                hands the parser the source from a string table, so the resolver
                never touches the file system;
              * every lookup is traced, which is what an embedded / virtual file
                system needs in order to prove it served the unit;
              * the strict switch is exercised on purpose: a script that uses an
                unknown unit must fail at load time with a readable reason
                instead of silently compiling against a stub.
  Port    : LCL instead of VCL; TStopwatch became KitQpc/KitMsSince; the resolver
            trace is queued under the demo lock and drained by the UI timer,
            because OnResolveUnit/OnReadUnitText run on the worker thread and LCL
            controls must only be touched from the main thread; the memo append
            goes through the Kit; the timer is stopped in FormCreate and started
            in FormShow so OnDone is pumped and the first capture is painted.
  Notes   : - only the entry script comes from disk; the units never do, and the
              demo counts any unit file beside the exe to prove it;
            - "-autotest" loads, runs, validates the output, probes the strict
              failure, checks the layout, then writes the log and screenshot.
  ----------------------------------------------------------------------------- }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, StrUtils, LCLType, Graphics, Controls, Forms,
  StdCtrls, ExtCtrls, ComCtrls,
  SyncObjs,
  ZS.Core, ZS.ListEngine, ZS.PascalStrings, ZS.PascalScript.Engine,
  ZS.PascalScript.Runtime,
  PascalScriptDemo.Kit;

type
  T_013_PascalScript_UnitStore_Form = class(TForm)
    Tool_Panel: TPanel;
    Run_Button: TButton;
    Probe_Button: TButton;
    Hint_Label: TLabel;
    Status_Bar: TStatusBar;
    Left_Panel: TPanel;
    Resolve_Group: TGroupBox;
    Resolve_Memo: TMemo;
    Units_Group: TGroupBox;
    Units_List: TListBox;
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
    procedure FormClose(Sender: TObject; var ACloseAction: TCloseAction);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure Run_ButtonClick(Sender: TObject);
    procedure Probe_ButtonClick(Sender: TObject);
    procedure Units_ListClick(Sender: TObject);
    procedure Ui_TimerTimer(Sender: TObject);
  private
    FLock: SyncObjs.TCriticalSection;
    FStore: TStringList;
    FLines: TStringList;
    FTraceQueue: TStringList;
    FDir: string;
    FScriptFile: string;
    FLogFile: string;
    FShotFile: string;
    FDiagFile: string;
    FAutoTest: Boolean;
    FMainSource: string;
    FBusy: Boolean;
    FIsRunning: Boolean;
    FIsExit: Boolean;
    FLoadOK: Boolean;
    FRunOK: Boolean;
    FRunPass: Boolean;
    FRunError: string;
    FAllOutput: string;
    FResolveHits: Integer;
    FReadHits: Integer;
    FUnitFilesOnDisk: Integer;
    FStrictError: string;
    FStrictOK: Boolean;
    FElapsedMS: Double;
    FStartTick: Int64;
    FPhase: Integer;
    FLayoutOK: Boolean;
    FLayoutAfterResizeOK: Boolean;
    FShotOK: Boolean;
    FShowTick: Int64;
    procedure Build_Paths;
    procedure Build_Store;
    procedure Ensure_Script_File;
    procedure Show_Unit(ASource: string);
    procedure Reset_Trace;
    procedure Trace_Line(const AText: string);
    procedure Drain_Trace;
    function Resolve_Unit(const AUnitName: string; out AFileName: string): Boolean;
    function Read_Unit_Text(const AUnitName, AFileName: string;
      AText: TPascalStringList): Boolean;
    procedure Start_Run;
    procedure Worker_Run(Sender: TCompute);
    procedure Worker_Done(Sender: TCompute);
    procedure Worker_Output(const S: string);
    procedure Probe_Strict;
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
  _013_PascalScript_UnitStore_Form: T_013_PascalScript_UnitStore_Form;

implementation

{$R *.lfm}

const
  CStepLimit = 150000;

  CMathUnitName = 'StoreMath';
  CTextUnitName = 'StoreText';

  CMathSource =
    'unit StoreMath;' + LineEnding +
    '' + LineEnding +
    'interface' + LineEnding +
    '' + LineEnding +
    'function Add(A, B: Integer): Integer;' + LineEnding +
    'function Fact(N: Integer): Integer;' + LineEnding +
    '' + LineEnding +
    'implementation' + LineEnding +
    '' + LineEnding +
    'function Add(A, B: Integer): Integer;' + LineEnding +
    'begin' + LineEnding +
    '  Result := A + B;' + LineEnding +
    'end;' + LineEnding +
    '' + LineEnding +
    'function Fact(N: Integer): Integer;' + LineEnding +
    'begin' + LineEnding +
    '  if N <= 1 then' + LineEnding +
    '      Result := 1' + LineEnding +
    '  else' + LineEnding +
    '      Result := N * Fact(N - 1);' + LineEnding +
    'end;' + LineEnding +
    '' + LineEnding +
    'end.';

  CTextSource =
    'unit StoreText;' + LineEnding +
    '' + LineEnding +
    'interface' + LineEnding +
    '' + LineEnding +
    'function Repeat_Str(const S: string; N: Integer): string;' + LineEnding +
    '' + LineEnding +
    'implementation' + LineEnding +
    '' + LineEnding +
    'function Repeat_Str(const S: string; N: Integer): string;' + LineEnding +
    'var' + LineEnding +
    '  i: Integer;' + LineEnding +
    'begin' + LineEnding +
    '  Result := '''';' + LineEnding +
    '  for i := 1 to N do' + LineEnding +
    '      Result := Result + S;' + LineEnding +
    'end;' + LineEnding +
    '' + LineEnding +
    'end.';

  CMainSource =
    'unit UnitStoreMain;' + LineEnding +
    '' + LineEnding +
    'interface' + LineEnding +
    '' + LineEnding +
    'uses StoreMath, StoreText;' + LineEnding +
    '' + LineEnding +
    'procedure Run;' + LineEnding +
    '' + LineEnding +
    'implementation' + LineEnding +
    '' + LineEnding +
    'procedure Run;' + LineEnding +
    'var' + LineEnding +
    '  i, total: Integer;' + LineEnding +
    'begin' + LineEnding +
    '  total := 0;' + LineEnding +
    '  for i := 1 to 4 do' + LineEnding +
    '      total := total + Add(i, i);' + LineEnding +
    '  WriteLn(''add sum = '' + IntToStr(total));' + LineEnding +
    '  WriteLn(''fact(5) = '' + IntToStr(Fact(5)));' + LineEnding +
    '  WriteLn(''repeat  = '' + Repeat_Str(''ab'', 3));' + LineEnding +
    'end;' + LineEnding +
    '' + LineEnding +
    'end.';

procedure T_013_PascalScript_UnitStore_Form.FormCreate(Sender: TObject);
begin
  { LCL's TTimer.Enabled defaults to True; the autotest phase machine and the
    OnDone pump must not start before FormShow, or the capture is blank. }
  Ui_Timer.Enabled := False;
  FAutoTest := KitHasSwitch('autotest');
  FLock := SyncObjs.TCriticalSection.Create;
  FStore := TStringList.Create;
  FStore.NameValueSeparator := '=';
  FLines := TStringList.Create;
  FTraceQueue := TStringList.Create;
  FBusy := False;
  FLoadOK := False;
  FRunOK := False;
  FRunPass := False;
  FRunError := '';
  FAllOutput := '';
  FResolveHits := 0;
  FReadHits := 0;
  FUnitFilesOnDisk := 0;
  FStrictError := '';
  FStrictOK := False;
  FElapsedMS := 0;
  FStartTick := 0;
  FPhase := 0;
  FLayoutOK := False;
  FLayoutAfterResizeOK := False;
  FShotOK := False;
  FShowTick := 0;

  Build_Paths;
  Build_Store;
  Ensure_Script_File;
  Units_List.Items.Clear;
  Units_List.Items.Add(CMathUnitName + '  (' + IntToStr(Length(CMathSource)) + ' chars)');
  Units_List.Items.Add(CTextUnitName + '  (' + IntToStr(Length(CTextSource)) + ' chars)');
  if Units_List.Items.Count > 0 then
      Units_List.ItemIndex := 0;
  Show_Unit(CMathSource);
  Reset_Trace;
  Update_Status;
end;

procedure T_013_PascalScript_UnitStore_Form.FormShow(Sender: TObject);
begin
  Application.ProcessMessages;
  FShowTick := KitQpc;
  FLayoutOK := Layout_OK;
  Diag('form show, layout=' + KitBoolStr(FLayoutOK));
  { The autotest phase machine is armed in FormCreate only: the timer can reach
    OnShow after it already advanced, and resetting here would restart the run. }
  Ui_Timer.Enabled := True;
end;

procedure T_013_PascalScript_UnitStore_Form.FormClose(Sender: TObject;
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

procedure T_013_PascalScript_UnitStore_Form.FormDestroy(Sender: TObject);
begin
  Ui_Timer.Enabled := False;
  FLines.Free;
  FTraceQueue.Free;
  FStore.Free;
  FLock.Free;
end;

procedure T_013_PascalScript_UnitStore_Form.Build_Paths;
begin
  FDir := ExeFolder;
  FScriptFile := ExeSideFile('_script.pas');
  FLogFile := ExeSideFile('_run.log');
  FShotFile := ExeSideFile('_screen.png');
  FDiagFile := ExeSideFile('_diag.log');
  if FAutoTest and FileExists(FDiagFile) then
      DeleteFile(FDiagFile);
end;

procedure T_013_PascalScript_UnitStore_Form.Diag(const AText: string);
var
  sl: TStringList;
begin
  if not FAutoTest then
      Exit;
  { Reached from the worker as well, so the read/modify/write cycle sits on the
    demo lock and failures are swallowed - a diagnostic must never break a run. }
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

procedure T_013_PascalScript_UnitStore_Form.Build_Store;
begin
  FStore.Clear;
  { The value itself contains '=' characters and line breaks; TStringList keeps
    one element per entry and only splits on the FIRST separator when read back
    through IndexOfName/ValueFromIndex. }
  FStore.Values[CMathUnitName] := CMathSource;
  FStore.Values[CTextUnitName] := CTextSource;
end;

procedure T_013_PascalScript_UnitStore_Form.Ensure_Script_File;
var
  sl: TStringList;
begin
  { The entry script is a normal file: what this demo proves is that the units
    it uses are not. }
  if FileExists(FScriptFile) then
      Exit;
  sl := TStringList.Create;
  try
    sl.Text := CMainSource;
    KitSaveUtf8Text(FScriptFile, sl);
  finally
    sl.Free;
  end;
end;

procedure T_013_PascalScript_UnitStore_Form.Show_Unit(ASource: string);
begin
  Source_Memo.Lines.Text := ASource;
  Source_Memo.SelStart := 0;
end;

procedure T_013_PascalScript_UnitStore_Form.Units_ListClick(Sender: TObject);
begin
  if Units_List.ItemIndex = 0 then
      Show_Unit(CMathSource)
  else if Units_List.ItemIndex = 1 then
      Show_Unit(CTextSource);
end;

procedure T_013_PascalScript_UnitStore_Form.Reset_Trace;
begin
  FLock.Enter;
  try
    FTraceQueue.Clear;
    FResolveHits := 0;
    FReadHits := 0;
  finally
    FLock.Leave;
  end;
  Resolve_Memo.Clear;
end;

procedure T_013_PascalScript_UnitStore_Form.Trace_Line(const AText: string);
begin
  { Called from the worker (inside the resolver callbacks) and from the UI thread.
    Only the queue is touched here; the memo is filled by Drain_Trace on the main
    thread, because LCL controls may not be written from a worker. }
  FLock.Enter;
  try
    if FTraceQueue.Count < 500 then
        FTraceQueue.Add(AText);
  finally
    FLock.Leave;
  end;
end;

procedure T_013_PascalScript_UnitStore_Form.Drain_Trace;
var
  pending: TStringList;
  i: Integer;
begin
  if FTraceQueue.Count = 0 then
      Exit;
  pending := TStringList.Create;
  try
    FLock.Enter;
    try
      pending.Assign(FTraceQueue);
      FTraceQueue.Clear;
    finally
      FLock.Leave;
    end;
    for i := 0 to pending.Count - 1 do
      begin
        if Resolve_Memo.Lines.Count >= 500 then
            Break;
        KitMemoAppendLine(Resolve_Memo, pending[i]);
      end;
  finally
    pending.Free;
  end;
end;

function T_013_PascalScript_UnitStore_Form.Resolve_Unit(const AUnitName: string;
  out AFileName: string): Boolean;
begin
  { Returning True means "I own this name". The engine then never looks at the
    search paths for it, and the pseudo path is what the text channel receives. }
  AFileName := '';
  if FStore.IndexOfName(AUnitName) < 0 then
    begin
      Trace_Line('miss   ' + AUnitName);
      Exit(False);
    end;
  AFileName := 'mem://' + AUnitName;
  FLock.Enter;
  try
    Inc(FResolveHits);
  finally
    FLock.Leave;
  end;
  Trace_Line('hit    ' + AUnitName + ' -> ' + AFileName);
  Result := True;
end;

function T_013_PascalScript_UnitStore_Form.Read_Unit_Text(const AUnitName,
  AFileName: string; AText: TPascalStringList): Boolean;
var
  idx: Integer;
  body: string;
begin
  idx := FStore.IndexOfName(AUnitName);
  if idx < 0 then
      Exit(False);
  body := FStore.ValueFromIndex[idx];
  AText.Text := body;
  FLock.Enter;
  try
    Inc(FReadHits);
  finally
    FLock.Leave;
  end;
  Trace_Line(Format('read   %s from %s (%d chars)', [AUnitName, AFileName, Length(body)]));
  Result := True;
end;

procedure T_013_PascalScript_UnitStore_Form.Start_Run;
var
  sl: TStringList;
begin
  if FBusy then
      Exit;
  Reset_Trace;
  Output_Memo.Clear;
  FLoadOK := False;
  FRunOK := False;
  FRunPass := False;
  FRunError := '';
  FStrictError := '';
  FStrictOK := False;
  FLock.Enter;
  try
    FLines.Clear;
    FAllOutput := '';
  finally
    FLock.Leave;
  end;

  { Read the entry script on the main thread: the worker should do scripting,
    not file IO, and a missing file has to be reported before the run starts. }
  sl := TStringList.Create;
  try
    if FileExists(FScriptFile) then
        KitLoadText(FScriptFile, sl);
    FMainSource := sl.Text;
  finally
    sl.Free;
  end;
  if Trim(FMainSource) = '' then
    begin
      Output_Memo.Lines.Text := 'entry script is empty: ' + ExtractFileName(FScriptFile);
      Exit;
    end;

  FBusy := True;
  FStartTick := KitQpc;
  Update_Status;
  Diag('run start');
  TCompute.RunM(nil, nil, @Worker_Run, @Worker_Done, @FIsRunning, @FIsExit);
end;

procedure T_013_PascalScript_UnitStore_Form.Worker_Run(Sender: TCompute);
var
  engine: TZPascalScriptEngine;
  ok: Boolean;
begin
  engine := TZPascalScriptEngine.Create;
  try
    engine.OnOutput := @Worker_Output;
    engine.OnResolveUnit := @Resolve_Unit;
    engine.OnReadUnitText := @Read_Unit_Text;
    engine.ClearUnitSearchPaths;
    engine.StrictUnitResolution := True;

    ok := engine.Load(FMainSource);
    FLock.Enter;
    try
      FLoadOK := ok;
      if not ok then
          FRunError := Trim(engine.LastError);
    finally
      FLock.Leave;
    end;
    Trace_Line('load   ok=' + KitBoolStr(ok));

    if ok then
      begin
        engine.Interpreter.MaxSteps := CStepLimit;
        try
          ok := engine.Run('Run');
        except
          on E: Exception do
            begin
              ok := False;
              Diag('worker: run raised ' + E.ClassName + ': ' + E.Message);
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
        Trace_Line('run    ok=' + KitBoolStr(ok));
      end;
    engine.Unload;
  finally
    DisposeObject(engine);
  end;
end;

procedure T_013_PascalScript_UnitStore_Form.Worker_Done(Sender: TCompute);
begin
  FBusy := False;
  FElapsedMS := KitMsSince(FStartTick);
  { The assertion lives here so a wrong output cannot pass silently: three lines
    with known values must be present. }
  FRunPass := FLoadOK and FRunOK and
    (Pos('add sum = 20', FAllOutput) > 0) and
    (Pos('fact(5) = 120', FAllOutput) > 0) and
    (Pos('repeat  = ababab', FAllOutput) > 0);
  Diag(Format('run done load=%s run=%s pass=%s hits=%d read=%d',
    [KitBoolStr(FLoadOK), KitBoolStr(FRunOK),
     KitBoolStr(FRunPass), FResolveHits, FReadHits]));
  Update_Status;
end;

procedure T_013_PascalScript_UnitStore_Form.Worker_Output(const S: string);
begin
  FLock.Enter;
  try
    FLines.Add(S);
    FAllOutput := FAllOutput + S;
  finally
    FLock.Leave;
  end;
end;

procedure T_013_PascalScript_UnitStore_Form.Probe_Strict;
var
  engine: TZPascalScriptEngine;
  src: string;
begin
  { A separate engine on purpose: the strict failure must not disturb the state
    of the script that just ran. }
  src := 'unit ProbeMain;' + LineEnding +
         '' + LineEnding +
         'interface' + LineEnding +
         '' + LineEnding +
         'uses GhostUnit;' + LineEnding +
         '' + LineEnding +
         'procedure Run;' + LineEnding +
         '' + LineEnding +
         'implementation' + LineEnding +
         '' + LineEnding +
         'procedure Run;' + LineEnding +
         'begin' + LineEnding +
         'end;' + LineEnding +
         '' + LineEnding +
         'end.';
  engine := TZPascalScriptEngine.Create;
  try
    engine.OnResolveUnit := @Resolve_Unit;
    engine.OnReadUnitText := @Read_Unit_Text;
    engine.ClearUnitSearchPaths;
    engine.StrictUnitResolution := True;
    FStrictOK := not engine.Load(src);
    FStrictError := Trim(engine.LastError);
    if FStrictError = '' then
        FStrictError := Trim(engine.LastUnitError);
    FStrictError := StringReplace(FStrictError, LineEnding, ' / ', [rfReplaceAll]);
    engine.Unload;
  finally
    DisposeObject(engine);
  end;
  Trace_Line('strict fail expected=' + KitBoolStr(FStrictOK) +
    ' reason=' + FStrictError);
  Diag('strict probe expected=' + KitBoolStr(FStrictOK) + ' : ' + FStrictError);
  Update_Status;
end;

procedure T_013_PascalScript_UnitStore_Form.Probe_ButtonClick(Sender: TObject);
begin
  Probe_Strict;
end;

procedure T_013_PascalScript_UnitStore_Form.Run_ButtonClick(Sender: TObject);
begin
  Start_Run;
end;

procedure T_013_PascalScript_UnitStore_Form.Ui_TimerTimer(Sender: TObject);
var
  pending: TStringList;
  i: Integer;
begin
  { Pump Z.Core's main-thread queue so TCompute.OnDone is delivered. }
  CheckThreadSync;
  Drain_Trace;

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
        { Each engine WriteLn already carries its own CRLF, so the text is copied
          verbatim. Joining the list with its own separator would double every
          line break and turn the pane into one blank line per output line. }
        for i := 0 to pending.Count - 1 do
            KitMemoAppendRaw(Output_Memo, pending[i]);
      finally
        pending.Free;
      end;
    end;

  Update_Status;

  if FAutoTest then
    case FPhase of
      0:
        begin
          FPhase := 1;
          Diag('autotest: starting run');
          Start_Run;
        end;
      1:
        if not FBusy then
          begin
            FPhase := 2;
            Probe_Strict;
          end;
      2:
        begin
          FPhase := 3;
          Finish_AutoTest;
        end;
    end;
end;

procedure T_013_PascalScript_UnitStore_Form.Finish_AutoTest;

  function Count_Files(const APattern: string): Integer;
  var
    sr: TSearchRec;
  begin
    Result := 0;
    if FindFirst(FDir + APattern, faAnyFile, sr) = 0 then
      try
        repeat
          if (sr.Attr and faDirectory) = 0 then
              Inc(Result);
        until FindNext(sr) <> 0;
      finally
        FindClose(sr);
      end;
  end;

begin
  Ui_Timer.Enabled := False;
  Drain_Trace;
  { Count the files that must not exist. The pattern names the units exactly:
    a loose "*store*" also matches this demo's own entry script. }
  FUnitFilesOnDisk := Count_Files('*_' + LowerCase(CMathUnitName) + '*.pas') +
    Count_Files('*_' + LowerCase(CTextUnitName) + '*.pas') +
    Count_Files(LowerCase(CMathUnitName) + '.pas') +
    Count_Files(LowerCase(CTextUnitName) + '.pas');

  Diag('autotest: finished, layout check');
  Check_Layout_With_Resize;
  Diag('layout ' + KitBoolStr(FLayoutOK) + '/' +
    KitBoolStr(FLayoutAfterResizeOK) + ' | ' + Layout_Report);
  Save_Run_Log;
  { The capture happens right after a resize test: without a repaint the memos
    can still be blank in the bitmap even though their text is present. }
  Repaint;
  Application.ProcessMessages;
  Sleep(80);
  Save_Screen_Shot;
  Close;
end;

procedure T_013_PascalScript_UnitStore_Form.Update_Status;
var
  stateText: string;
begin
  if FBusy then
      stateText := 'running'
  else if FRunPass then
      stateText := 'run ok'
  else if FRunError <> '' then
      stateText := 'error'
  else
      stateText := 'idle';

  Run_Button.Enabled := not FBusy;
  Probe_Button.Enabled := not FBusy;

  Status_Bar.Panels[0].Text := 'state: ' + stateText;
  Status_Bar.Panels[1].Text := Format('units %d   resolve %d   read %d   disk %d',
    [FStore.Count, FResolveHits, FReadHits, FUnitFilesOnDisk]);
  if FBusy then
      Status_Bar.Panels[2].Text := 'running'
  else
      Status_Bar.Panels[2].Text := Format('%.0f ms', [FElapsedMS]);
end;

procedure T_013_PascalScript_UnitStore_Form.FormKeyDown(Sender: TObject;
  var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_F5:
      begin
        Key := 0;
        Run_ButtonClick(nil);
      end;
    VK_F9:
      begin
        Key := 0;
        Probe_ButtonClick(nil);
      end;
  end;
end;

function T_013_PascalScript_UnitStore_Form.Layout_OK: Boolean;
begin
  { Aligned children fill their container: LCL client rects start at (0,0), there
    is no VCL style 2 px group box inset. }
  Result :=
    (Tool_Panel.Left = 0) and
    (Tool_Panel.Top = 0) and
    (Tool_Panel.Width = ClientWidth) and
    (Left_Panel.Left = 0) and
    (Left_Panel.Top = Tool_Panel.Height) and
    (Left_Panel.Width = 360) and
    (Left_Panel.Top + Left_Panel.Height = Status_Bar.Top) and
    (Resolve_Group.Left = 0) and
    (Resolve_Group.Width = Left_Panel.ClientWidth) and
    (Resolve_Group.Top + Resolve_Group.Height = Left_Panel.ClientHeight) and
    (Units_Group.Left = 0) and
    (Units_Group.Top = 0) and
    (Units_Group.Width = Left_Panel.ClientWidth) and
    (Units_Group.Top + Units_Group.Height = Resolve_Group.Top) and
    (Split_Left.Left = Left_Panel.Width) and
    (Split_Left.Top = Left_Panel.Top) and
    (Split_Left.Height = Left_Panel.Height) and
    (Work_Panel.Left = Split_Left.Left + Split_Left.Width) and
    (Work_Panel.Top = Left_Panel.Top) and
    (Work_Panel.Width = ClientWidth - Work_Panel.Left) and
    (Work_Panel.Height = Left_Panel.Height) and
    (Source_Group.Left = 0) and
    (Source_Group.Top = 0) and
    (Source_Group.Width = Work_Panel.ClientWidth) and
    (Source_Group.Top + Source_Group.Height = Split_Out.Top) and
    (Split_Out.Top + Split_Out.Height = Output_Group.Top) and
    (Split_Out.Width = Work_Panel.ClientWidth) and
    (Output_Group.Left = 0) and
    (Output_Group.Width = Work_Panel.ClientWidth) and
    (Output_Group.Top + Output_Group.Height = Work_Panel.ClientHeight) and
    (Status_Bar.Top + Status_Bar.Height = ClientHeight) and
    (Units_List.Left = 0) and
    (Units_List.Top = 0) and
    (Units_List.Width = Units_Group.ClientWidth) and
    (Units_List.Height = Units_Group.ClientHeight) and
    (Resolve_Memo.Left = 0) and
    (Resolve_Memo.Top = 0) and
    (Resolve_Memo.Width = Resolve_Group.ClientWidth) and
    (Resolve_Memo.Height = Resolve_Group.ClientHeight) and
    (Source_Memo.Left = 0) and
    (Source_Memo.Top = 0) and
    (Source_Memo.Width = Source_Group.ClientWidth) and
    (Source_Memo.Height = Source_Group.ClientHeight) and
    (Output_Memo.Left = 0) and
    (Output_Memo.Top = 0) and
    (Output_Memo.Width = Output_Group.ClientWidth) and
    (Output_Memo.Height = Output_Group.ClientHeight);
end;

function T_013_PascalScript_UnitStore_Form.Layout_Report: string;
begin
  Result := Format
    ('client=%dx%d toolbar=%d status=%d | left=%d..%d w=%d units=%d..%d resolve=%d..%d | work=%d..%d w=%d source=%d..%d out=%d..%d | unit_list=%d..%d/%d..%d',
    [ClientWidth, ClientHeight, Tool_Panel.Height, Status_Bar.Top,
     Left_Panel.Left, Left_Panel.Left + Left_Panel.Width, Left_Panel.Width,
     Units_Group.Top, Units_Group.Top + Units_Group.Height,
     Resolve_Group.Top, Resolve_Group.Top + Resolve_Group.Height,
     Work_Panel.Left, Work_Panel.Left + Work_Panel.Width, Work_Panel.Width,
     Source_Group.Top, Source_Group.Top + Source_Group.Height,
     Output_Group.Top, Output_Group.Top + Output_Group.Height,
     Units_List.Left, Units_List.Left + Units_List.Width,
     Units_List.Top, Units_List.Top + Units_List.Height]);
end;

procedure T_013_PascalScript_UnitStore_Form.Check_Layout_With_Resize;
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

procedure T_013_PascalScript_UnitStore_Form.Save_Run_Log;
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
    sl.Add('PascalScript 013 - Unit Store');
    sl.Add('time         : ' + DateTimeToStr(Now));
    sl.Add('exe          : ' + ExtractFileName(ParamStr(0)));
    sl.Add('entry script : ' + ExtractFileName(FScriptFile));
    sl.Add('units        : ' + IntToStr(FStore.Count) + '  (' +
      CMathUnitName + ', ' + CTextUnitName + ')');
    sl.Add('resolve hits : ' + IntToStr(FResolveHits));
    sl.Add('text reads   : ' + IntToStr(FReadHits));
    sl.Add('unit files on disk : ' + IntToStr(FUnitFilesOnDisk));
    sl.Add('load ok      : ' + KitBoolStr(FLoadOK));
    sl.Add('run ok       : ' + KitBoolStr(FRunOK));
    sl.Add('run pass     : ' + KitBoolStr(FRunPass));
    if FRunError <> '' then
        sl.Add('run error    : ' + FRunError);
    sl.Add('strict probe : expected fail=' + KitBoolStr(FStrictOK) +
      '   reason=' + FStrictError);
    sl.Add('run ms       : ' + FormatFloat('0.000', FElapsedMS));
    sl.Add('layout ok    : ' + KitBoolStr(FLayoutOK) +
      '   after resize: ' + resizeText);
    sl.Add('layout       : ' + Layout_Report);
    sl.Add('screenshot   : ' + KitBoolStr(FShotOK));
    sl.Add('');
    sl.Add('--- resolve trace ---');
    sl.AddStrings(Resolve_Memo.Lines);
    sl.Add('');
    sl.Add('--- run output ---');
    sl.AddStrings(Output_Memo.Lines);
    KitSaveUtf8Text(FLogFile, sl);
  finally
    sl.Free;
  end;
end;

procedure T_013_PascalScript_UnitStore_Form.Save_Screen_Shot;
begin
  if FShotFile = '' then
      Exit;
  FShotOK := KitSaveFormPng(Self, FShotFile);
end;

end.
