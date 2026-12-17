unit ShimGenBatchLazForm;

{ Batch window of the Lazarus/FPC front end.

  Purpose:
    One run over a whole library folder instead of one class at a time. The
    window builds a TZPSShimBatchRequest from its fields, hands it to a
    TShimGenJob batch worker and drains that worker's queue from a timer. It
    contains no analysis code: everything lives in Z.PascalScript.ShimGenBatch
    so the Delphi window, the console probe and a host program share one
    implementation.

  Headless mode (used by build scripts and the regression test):
      ShimGenLaz.exe --batch-input=<path> [--batch-roots=<paths>]
                     [--batch-out=<dir>] [--batch-limit=<n>]
                     [--batch-combine=<unit>] [--batch-report=<file>]
    The run starts immediately and finishes by writing
    <output>\shimgen-batch-status.txt, so a script can assert on the result
    without a human click. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, ExtCtrls,
  ComCtrls,
  ZS.Core, ZS.PascalStrings, ZS.Status, ZS.ListEngine,
  ZS.PascalScript.ShimGenBatch, ShimGenCore, ShimGenJob;

type
  TShimGenBatchLazForm = class(TForm)
    BtnCancel: TButton;
    BtnInputClear: TButton;
    BtnInputDir: TButton;
    BtnInputFile: TButton;
    BtnInputRemove: TButton;
    BtnOut: TButton;
    BtnRoots: TButton;
    BtnStart: TButton;
    CheckOverwrite: TCheckBox;
    CheckRecurse: TCheckBox;
    CheckRuntime: TCheckBox;
    EditCombine: TEdit;
    EditOut: TEdit;
    EditPrefix: TEdit;
    EditRoots: TEdit;
    LabelCombine: TLabel;
    LabelInput: TLabel;
    LabelInputHint: TLabel;
    LabelOut: TLabel;
    LabelPhase: TLabel;
    LabelPrefix: TLabel;
    LabelRoots: TLabel;
    ListInput: TListBox;
    MemoLog: TMemo;
    MemoReport: TMemo;
    PanelFields: TPanel;
    ProgressBusy: TProgressBar;
    SplitterLog: TSplitter;
    TimerStatus: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormClose(Sender: TObject; var CloseAction: TCloseAction);
    procedure BtnInputDirClick(Sender: TObject);
    procedure BtnInputFileClick(Sender: TObject);
    procedure BtnInputRemoveClick(Sender: TObject);
    procedure BtnInputClearClick(Sender: TObject);
    procedure BtnRootsClick(Sender: TObject);
    procedure BtnOutClick(Sender: TObject);
    procedure BtnStartClick(Sender: TObject);
    procedure BtnCancelClick(Sender: TObject);
    procedure TimerStatusTimer(Sender: TObject);
  private
    FJob: TShimGenJob;
    FLogLines: TPascalStringList;
    FOpenDialog: TOpenDialog;
    FHeadless: Boolean;
    FHeadlessStarted: Boolean;
    FStatusWritten: Boolean;
    FTraceFile: string;
    FMaxItems: Integer;
    FReportFile: string;
    FOutputDir: string;
    procedure Trace(const Text_: string);
    procedure AppendLog(const Text_: SystemString; const ID: Integer);
    procedure AppendLogBlock(const AText: string);
    { Input list handling. A batch run works on a set of files, so every entry
      point (dialog, folder pick, headless argument) goes through the same
      helpers and the count label cannot drift from the list. }
    procedure AddInputPath(const APath: string);
    procedure AddInputPaths(const APaths: string);
    procedure RemoveSelectedInputs;
    procedure UpdateInputCount;
    function InputPathsText: string;
    procedure SetBusy(ABusy: Boolean);
    procedure StartJob;
    procedure CancelJob;
    procedure FinishJob;
    procedure RunHeadlessStep;
    procedure WriteStatusFile(const ANote: string);
    procedure InstallStatusHook;
    procedure UninstallStatusHook;
    procedure StatusHook(Text_: SystemString; const ID: Integer);
  public
    property Headless: Boolean read FHeadless write FHeadless;
    property HeadlessReportFile: string read FReportFile write FReportFile;
    property HeadlessMaxItems: Integer read FMaxItems write FMaxItems;
    { Seeds the input list from a ';' separated path list; the main window uses
      it to hand over the path it is currently looking at. }
    procedure SelectInputs(const APaths: string);
  end;

implementation

{$R *.lfm}

const
  CMaxLogLines = 4000;

function ArgValue(const AName, ADefault: string): string;
var
  i: Integer;
  prefix: string;
begin
  Result := ADefault;
  prefix := '--' + AName + '=';
  for i := 1 to ParamCount do
    if Copy(ParamStr(i), 1, Length(prefix)) = prefix then
      begin
        Result := Copy(ParamStr(i), Length(prefix) + 1, MaxInt);
        Exit;
      end;
end;

procedure TShimGenBatchLazForm.Trace(const Text_: string);
var
  sl: TStringList;
begin
  if Trim(FTraceFile) = '' then
      Exit;
  sl := TStringList.Create;
  try
    try
      if FileExists(FTraceFile) then
          sl.LoadFromFile(FTraceFile);
      sl.Add(FormatDateTime('hh:nn:ss.zzz', Now) + ' ' + Text_);
      while sl.Count > 3000 do
          sl.Delete(0);
      sl.SaveToFile(FTraceFile);
    except
      { A trace failure must never disturb the run. }
    end;
  finally
    sl.Free;
  end;
end;

procedure TShimGenBatchLazForm.InstallStatusHook;
begin
  AddDoStatusHookM(Self, @StatusHook);
end;

procedure TShimGenBatchLazForm.UninstallStatusHook;
begin
  DeleteDoStatusHook(Self);
end;

procedure TShimGenBatchLazForm.StatusHook(Text_: SystemString; const ID: Integer);
begin
  AppendLog(Text_, ID);
end;

procedure TShimGenBatchLazForm.FormCreate(Sender: TObject);
var
  inputPath: string;
begin
  FLogLines := TPascalStringList.Create;
  FJob := nil;
  FHeadlessStarted := False;
  FStatusWritten := False;
  FTraceFile := '';
  FMaxItems := 0;
  FReportFile := '';
  FOutputDir := '';
  InstallStatusHook;

  { ofAllowMultiSelect is the point of this dialog: the batch exists for the
    case where a user marks a dozen units at once and wants them all wrapped in
    one run. }
  FOpenDialog := TOpenDialog.Create(Self);
  FOpenDialog.Title := 'Select one or more Pascal sources to analyze';
  FOpenDialog.Filter :=
    'Pascal source (*.pas;*.pp;*.inc)|*.pas;*.pp;*.inc|' +
    'Pascal unit (*.pas;*.pp)|*.pas;*.pp|Include fragment (*.inc)|*.inc|' +
    'All files (*.*)|*.*';
  FOpenDialog.Options := [ofFileMustExist, ofAllowMultiSelect, ofHideReadOnly];

  { Defaults aim at the normal case: analyze the repository's own ScriptEngine
    folder into the tool's output folder. }
  EditOut.Text := ShimGenDefaultOutputDir;
  EditRoots.Text := ShimGenRepoRoot;
  CheckRecurse.Checked := True;
  CheckRuntime.Checked := True;
  CheckOverwrite.Checked := True;
  UpdateInputCount;

  inputPath := ArgValue('batch-input', '');
  FHeadless := inputPath <> '';
  if FHeadless then
    begin
      AddInputPaths(inputPath);
      if ArgValue('batch-roots', '') <> '' then
          EditRoots.Text := ArgValue('batch-roots', '');
      if ArgValue('batch-out', '') <> '' then
          EditOut.Text := ArgValue('batch-out', '');
      if ArgValue('batch-prefix', '') <> '' then
          EditPrefix.Text := ArgValue('batch-prefix', '');
      if ArgValue('batch-combine', '') <> '' then
          EditCombine.Text := ArgValue('batch-combine', '');
      FMaxItems := StrToIntDef(ArgValue('batch-limit', '0'), 0);
      FReportFile := ArgValue('batch-report', '');
      FOutputDir := Trim(EditOut.Text);
      if FOutputDir = '' then
        begin
          FOutputDir := ShimGenDefaultOutputDir;
          EditOut.Text := FOutputDir;
        end;
      ForceDirectories(FOutputDir);
      { A headless run must leave evidence even when it dies before writing the
        report, so the trace file comes first. }
      FTraceFile := IncludeTrailingPathDelimiter(FOutputDir) +
        'shimgen-batch-trace.txt';
      Trace('form create: input=' + InputPathsText + ' roots=' + EditRoots.Text +
        ' out=' + FOutputDir + ' limit=' + IntToStr(FMaxItems) + ' report=' +
        FReportFile);
      doStatus('ShimGen batch: headless mode, input=' + inputPath);
    end
  else
    doStatus('ShimGen batch: add source files (or a folder), set the library roots, press "Analyze & generate".');
end;

procedure TShimGenBatchLazForm.AddInputPath(const APath: string);
var
  s: string;
begin
  s := Trim(APath);
  if s = '' then
      Exit;
  { Case insensitive de-duplication: the same unit picked twice must not become
    two items, which would only produce a duplicate-unit report line. }
  if ListInput.Items.IndexOf(s) >= 0 then
      Exit;
  ListInput.Items.Add(s);
  UpdateInputCount;
end;

procedure TShimGenBatchLazForm.AddInputPaths(const APaths: string);
var
  parts: TStringList;
  i: Integer;
begin
  parts := TStringList.Create;
  try
    parts.StrictDelimiter := True;
    parts.Delimiter := ';';
    parts.DelimitedText := APaths;
    for i := 0 to parts.Count - 1 do
        AddInputPath(parts[i]);
  finally
    parts.Free;
  end;
end;

procedure TShimGenBatchLazForm.RemoveSelectedInputs;
var
  i: Integer;
begin
  for i := ListInput.Items.Count - 1 downto 0 do
    if ListInput.Selected[i] then
        ListInput.Items.Delete(i);
  UpdateInputCount;
end;

procedure TShimGenBatchLazForm.UpdateInputCount;
begin
  LabelInput.Caption := Format('Source files (%d)', [ListInput.Items.Count]);
end;

function TShimGenBatchLazForm.InputPathsText: string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to ListInput.Items.Count - 1 do
    begin
      if Result <> '' then
          Result := Result + ';';
      Result := Result + ListInput.Items[i];
    end;
end;

procedure TShimGenBatchLazForm.SelectInputs(const APaths: string);
begin
  AddInputPaths(APaths);
  doStatus('ShimGen batch: ' + IntToStr(ListInput.Items.Count) + ' input(s) queued');
end;

procedure TShimGenBatchLazForm.FormClose(Sender: TObject;
  var CloseAction: TCloseAction);
begin
  TimerStatus.Enabled := False;
  if FJob <> nil then
    begin
      FJob.Cancel;
      FJob.WaitFor;
      FreeAndNil(FJob);
    end;
  if FHeadless and (not FStatusWritten) then
      WriteStatusFile('closed before finish');
  UninstallStatusHook;
  DisposeObject(FLogLines);
  FLogLines := nil;
end;

procedure TShimGenBatchLazForm.AppendLog(const Text_: SystemString;
  const ID: Integer);
var
  lineText: string;
begin
  if FLogLines = nil then
      Exit;
  if ID <> 0 then
      lineText := Format('[%s][%d] %s', [FormatDateTime('hh:nn:ss', Now), ID, Text_])
  else
      lineText := Format('[%s] %s', [FormatDateTime('hh:nn:ss', Now), Text_]);
  FLogLines.Add(lineText);
  while FLogLines.Count > CMaxLogLines do
      FLogLines.Delete(0);
  MemoLog.Text := FLogLines.Text;
  MemoLog.SelStart := Length(MemoLog.Text);
  MemoLog.SelLength := 0;
end;

procedure TShimGenBatchLazForm.AppendLogBlock(const AText: string);
var
  block: TPascalStringList;
  i: Integer;
  lineText: string;
begin
  if (AText = '') or (FLogLines = nil) then
      Exit;
  block := TPascalStringList.Create;
  try
    block.AsText := AText;
    for i := 0 to block.Count - 1 do
      begin
        lineText := block[i];
        if Trim(lineText) = '' then
            Continue;
        FLogLines.Add('[' + FormatDateTime('hh:nn:ss', Now) + '][job] ' +
          lineText);
      end;
  finally
    DisposeObject(block);
  end;
  while FLogLines.Count > CMaxLogLines do
      FLogLines.Delete(0);
  MemoLog.Text := FLogLines.Text;
  MemoLog.SelStart := Length(MemoLog.Text);
  MemoLog.SelLength := 0;
end;

procedure TShimGenBatchLazForm.SetBusy(ABusy: Boolean);
begin
  BtnStart.Enabled := not ABusy;
  BtnCancel.Enabled := ABusy;
  ListInput.Enabled := not ABusy;
  BtnInputDir.Enabled := not ABusy;
  BtnInputFile.Enabled := not ABusy;
  BtnInputRemove.Enabled := not ABusy;
  BtnInputClear.Enabled := not ABusy;
  BtnRoots.Enabled := not ABusy;
  BtnOut.Enabled := not ABusy;
  ProgressBusy.Visible := ABusy;
  if ABusy then
    begin
      { LCL only re-applies anchors on a parent resize, so a control hidden while
        the window grew keeps its old width. Restore it here. }
      ProgressBusy.Width := ProgressBusy.Parent.ClientWidth -
        (ProgressBusy.Left * 2);
      ProgressBusy.Style := pbstMarquee;
    end
  else
    begin
      ProgressBusy.Style := pbstNormal;
      ProgressBusy.Position := 0;
    end;
end;

procedure TShimGenBatchLazForm.BtnInputDirClick(Sender: TObject);
var
  d: string;
begin
  d := '';
  if not SelectDirectory('Select the folder that contains the units', '', d) then
      Exit;
  AddInputPath(d);
  doStatus('ShimGen batch: added folder ' + d + ' (' +
    IntToStr(ListInput.Items.Count) + ' input(s) queued)');
end;

procedure TShimGenBatchLazForm.BtnInputFileClick(Sender: TObject);
var
  i: Integer;
begin
  if FOpenDialog = nil then
      Exit;
  if not FOpenDialog.Execute then
      Exit;
  { Files.Count is 1 for a single pick and N for a multi-select, so the same
    handler serves "add one more" and "add a dozen". }
  for i := 0 to FOpenDialog.Files.Count - 1 do
      AddInputPath(FOpenDialog.Files[i]);
  doStatus('ShimGen batch: ' + IntToStr(ListInput.Items.Count) + ' input(s) queued');
end;

procedure TShimGenBatchLazForm.BtnInputRemoveClick(Sender: TObject);
begin
  RemoveSelectedInputs;
  doStatus('ShimGen batch: ' + IntToStr(ListInput.Items.Count) + ' input(s) queued');
end;

procedure TShimGenBatchLazForm.BtnInputClearClick(Sender: TObject);
begin
  ListInput.Items.Clear;
  UpdateInputCount;
  doStatus('ShimGen batch: input list cleared');
end;

procedure TShimGenBatchLazForm.BtnRootsClick(Sender: TObject);
var
  d: string;
begin
  d := Trim(EditRoots.Text);
  if not SelectDirectory('Select a system library root', '', d) then
      Exit;
  if Trim(d) = '' then
      Exit;
  if Trim(EditRoots.Text) = '' then
      EditRoots.Text := d
  else
      EditRoots.Text := EditRoots.Text + ';' + d;
  doStatus('ShimGen batch: library root added: ' + d);
end;

procedure TShimGenBatchLazForm.BtnOutClick(Sender: TObject);
var
  d: string;
begin
  d := Trim(EditOut.Text);
  if not SelectDirectory('Select the wrapper output folder', '', d) then
      Exit;
  if Trim(d) = '' then
      Exit;
  EditOut.Text := d;
end;

procedure TShimGenBatchLazForm.StartJob;
var
  req: TZPSShimBatchRequest;
  logPath: string;
begin
  if FJob <> nil then
      Exit;
  req := ZPSShimBatchDefaultRequest;
  req.InputPaths := InputPathsText;
  if req.InputPaths = '' then
    begin
      doStatus('ShimGen batch: add one or more source files (or a folder) first.', 1);
      Exit;
    end;
  req.SearchPaths := Trim(EditRoots.Text);
  req.OutputDir := Trim(EditOut.Text);
  if req.OutputDir = '' then
    begin
      req.OutputDir := ShimGenDefaultOutputDir;
      EditOut.Text := req.OutputDir;
    end;
  req.UnitPrefix := Trim(EditPrefix.Text);
  req.CombineUnit := Trim(EditCombine.Text);
  req.Recursive := CheckRecurse.Checked;
  req.IncludeRuntimeSources := CheckRuntime.Checked;
  req.Overwrite := CheckOverwrite.Checked;
  req.MaxItems := FMaxItems;
  if Trim(FReportFile) <> '' then
      req.ReportFile := FReportFile;

  logPath := Trim(ShimGenRepoRoot);
  if logPath = '' then
      logPath := req.OutputDir;
  logPath := ShimGenJobDefaultLogPath(logPath);
  Trace('start: input=' + req.InputPaths + ' roots=' + req.SearchPaths +
    ' out=' + req.OutputDir + ' prefix=' + req.UnitPrefix + ' combine=' +
    req.CombineUnit + ' limit=' + IntToStr(req.MaxItems) + ' log=' + logPath);

  FJob := TShimGenJob.CreateBatch(req, logPath);
  FJob.Start;
  SetBusy(True);
  LabelPhase.Caption := 'starting worker thread';
  doStatus('ShimGen batch: started; log file = ' + logPath);
  FOutputDir := req.OutputDir;
  Trace('start: worker thread started');
end;

procedure TShimGenBatchLazForm.CancelJob;
begin
  if FJob = nil then
      Exit;
  FJob.Cancel;
  LabelPhase.Caption := 'cancelling at next item boundary';
  doStatus('ShimGen batch: cancel requested');
end;

procedure TShimGenBatchLazForm.FinishJob;
var
  jobRef: TShimGenJob;
  logText: string;
begin
  jobRef := FJob;
  if jobRef = nil then
      Exit;
  FJob := nil;
  logText := '';
  if jobRef.DrainLog(logText) > 0 then
      AppendLogBlock(logText);

  MemoReport.Text := jobRef.Code;

  if jobRef.Success then
    begin
      { The engine picks the concrete report name (timestamped when the caller
        did not pin one), so keep the path that actually exists: headless
        automation reads it back from the status file. }
      if Trim(jobRef.OutputFile) <> '' then
          FReportFile := jobRef.OutputFile;
      doStatus('ShimGen batch: ' + jobRef.Summary);
      AppendLog('ShimGen batch: ' + jobRef.Summary, 0);
      AppendLog('ShimGen batch: report = ' + jobRef.OutputFile, 0);
      LabelPhase.Caption := jobRef.Summary;
    end
  else if jobRef.State = jsCancelled then
    begin
      doStatus('ShimGen batch: cancelled.', 1);
      LabelPhase.Caption := 'cancelled';
    end
  else
    begin
      doStatus('ShimGen batch: ' + jobRef.Error, 1);
      LabelPhase.Caption := 'failed: ' + jobRef.Error;
      if Trim(jobRef.Diagnostics) <> '' then
          AppendLogBlock(jobRef.Diagnostics);
    end;

  SetBusy(False);
  Trace('job finished: state=' + IntToStr(Ord(jobRef.State)) + ' success=' +
    BoolToStr(jobRef.Success, True) + ' summary=' + jobRef.Summary);
  jobRef.Free;

  if FHeadless then
    begin
      WriteStatusFile('finished');
      TimerStatus.Enabled := False;
      ModalResult := mrOk;
    end;
end;

procedure TShimGenBatchLazForm.WriteStatusFile(const ANote: string);
var
  dir, statusFile: string;
  sl: TPascalStringList;
begin
  dir := FOutputDir;
  if Trim(dir) = '' then
      dir := Trim(EditOut.Text);
  if Trim(dir) = '' then
      dir := GetCurrentDir;
  ForceDirectories(dir);
  statusFile := IncludeTrailingPathDelimiter(dir) + 'shimgen-batch-status.txt';
  sl := TPascalStringList.Create;
  try
    sl.Add('batch_status_begin');
    sl.Add('note=' + ANote);
    sl.Add('summary=' + LabelPhase.Caption);
    sl.Add('report=' + Trim(FReportFile));
    sl.Add('output_dir=' + dir);
    sl.Add('finished=1');
    sl.Add('batch_status_end');
    try
      sl.SaveToFile(statusFile);
      FStatusWritten := True;
    except
      on e: Exception do
          AppendLog('ShimGen batch: cannot write status file: ' + e.Message, 1);
    end;
  finally
    DisposeObject(sl);
  end;
  Trace('status written: note=' + ANote);
end;

procedure TShimGenBatchLazForm.BtnStartClick(Sender: TObject);
begin
  StartJob;
end;

procedure TShimGenBatchLazForm.BtnCancelClick(Sender: TObject);
begin
  CancelJob;
end;

procedure TShimGenBatchLazForm.RunHeadlessStep;
begin
  if FHeadlessStarted then
      Exit;
  FHeadlessStarted := True;
  Trace('headless: starting job');
  StartJob;
  if FJob = nil then
    begin
      { StartJob refused the request (empty input, empty output). Report it
        instead of waiting forever for a worker that does not exist. }
      Trace('headless: job was not created');
      WriteStatusFile('start refused');
      TimerStatus.Enabled := False;
      ModalResult := mrOk;
    end
  else
      Trace('headless: job created');
end;

procedure TShimGenBatchLazForm.TimerStatusTimer(Sender: TObject);
var
  logText, phase, detail: string;
begin
  { Any exception in a timer handler would otherwise become a modal dialog and
    freeze a headless run, so it is logged and turned into a failed status. }
  try
    if FHeadless and (not FHeadlessStarted) then
        RunHeadlessStep;

    if FJob <> nil then
      begin
        logText := '';
        if FJob.DrainLog(logText) > 0 then
            AppendLogBlock(logText);
        if FJob.GetPhase(phase, detail) then
          begin
            if detail = '' then
                LabelPhase.Caption := phase
            else
                LabelPhase.Caption := phase + ': ' + detail;
          end;
        if FJob.Finished then
            FinishJob;
      end;

    CheckDoStatus();
  except
    on e: Exception do
      begin
        Trace('timer exception: ' + e.ClassName + ': ' + e.Message);
        DoStatus('ShimGen batch: ' + e.ClassName + ': ' + e.Message, 1);
        LabelPhase.Caption := 'failed: ' + e.Message;
        if FHeadless then
          begin
            WriteStatusFile('exception: ' + e.ClassName + ': ' + e.Message);
            TimerStatus.Enabled := False;
            ModalResult := mrOk;
          end;
      end;
  end;
end;

end.
