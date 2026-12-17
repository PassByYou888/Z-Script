unit ShimGenDelphiMain;

{ Delphi/VCL front end for ShimGen. It mirrors ShimGenLazMain: collect the
  request, run it on a TShimGenJob worker thread, drain the worker's message
  queue from a timer, and offer the source roots of the toolchains detected on
  this machine. Symmetry between the two front ends is intentional - a bug fix
  in one file almost always has to be applied to the other. }

{$DEFINE FPC_DELPHI_MODE}
{$I ..\src\ZS.Define.inc}

interface

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils, System.Classes,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls,
  Vcl.ExtCtrls, Vcl.ComCtrls, Vcl.FileCtrl,
  ZS.Core, ZS.PascalStrings, ZS.Status, ZS.ListEngine,
  ShimGenCore, ShimGenToolchain, ShimGenJob;

type
  TShimGenDelphiForm = class(TForm)
    BtnApplyPaths: TButton;
    BtnBatch: TButton;
    BtnBrowseOutput: TButton;
    BtnBrowseSearch: TButton;
    BtnBrowseSource: TButton;
    BtnCancel: TButton;
    BtnDetect: TButton;
    BtnGenerate: TButton;
    EditBaseUnit: TEdit;
    EditClass: TEdit;
    EditGenUnit: TEdit;
    EditImports: TEdit;
    EditOutput: TEdit;
    EditSearchPaths: TEdit;
    EditSource: TEdit;
    LabelBaseUnit: TLabel;
    LabelClass: TLabel;
    LabelGenUnit: TLabel;
    LabelImports: TLabel;
    LabelOutput: TLabel;
    LabelPhase: TLabel;
    LabelSearch: TLabel;
    LabelSource: TLabel;
    ListTools: TListBox;
    MemoLog: TMemo;
    MemoPreview: TMemo;
    PanelFields: TPanel;
    PanelTools: TPanel;
    ProgressBusy: TProgressBar;
    SplitterLog: TSplitter;
    TimerStatus: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure BtnBrowseSearchClick(Sender: TObject);
    procedure BtnBrowseSourceClick(Sender: TObject);
    procedure BtnBrowseOutputClick(Sender: TObject);
    procedure BtnGenerateClick(Sender: TObject);
    procedure BtnBatchClick(Sender: TObject);
    procedure TimerStatusTimer(Sender: TObject);
    { Handlers referenced by the .dfm must be published: the VCL streaming
      system resolves event names through published RTTI only. }
    procedure BtnDetectClick(Sender: TObject);
    procedure BtnApplyPathsClick(Sender: TObject);
    procedure BtnCancelClick(Sender: TObject);
  private
    FCore: TShimGenCore;
    FLogLines: TPascalStringList;
    FPreviewLines: TPascalStringList;
    FOpenDialog: TOpenDialog;
    FSaveDialog: TSaveDialog;
    FOldStatusThreadID: Boolean;
    FJob: TShimGenJob;
    FTools: TShimGenToolchainList;
    FToolsDetected: Boolean;
    FSelfTest: Boolean;
    FSelfTestStarted: Boolean;

    { --batch-input=...: the batch window runs once, writes its status file and
      closes; the main window then closes too. Used by build scripts. }
    FBatchHeadless: Boolean;
    FBatchHeadlessDone: Boolean;

    { --ui-probe=<folder>: dump both windows and their screenshots, then close.
      Verifies layout, captions and the 12 pt body text without a human. }
    FUiProbeDir: string;
    FUiProbeDone: Boolean;

    procedure RunUiProbe;

    procedure RunSelfTestStep;
    procedure WriteSelfTestReport(ASuccess: Boolean; const ANote: string);
    procedure OpenBatchWindow(AModal: Boolean);
    procedure InstallStatusHook;
    procedure UninstallStatusHook;
    procedure StatusHook(Text_: SystemString; const ID: Integer);
    procedure AppendLog(const Text_: SystemString; const ID: Integer);
    procedure AppendLogBlock(const AText: string);
    procedure AppendDiagnostics(const ADiagnostics: string);
    procedure LoadSourcePath(const AFileName: string);
    procedure RefreshPreview(const ACode: string);
    procedure DetectToolchains;
    procedure ApplySelectedToolchainPaths;
    procedure SetBusyState(ABusy: Boolean);
    procedure UpdatePhaseLabel;
    procedure FinishJob;
    procedure StartJob;
    procedure CancelJob;
    function CurrentSearchPaths: string;
  public
    procedure GenerateCurrent;
  end;

var
  ShimGenDelphiForm: TShimGenDelphiForm;

implementation

{$R *.dfm}

{ The batch window is only referenced from the implementation: keeping it out
  of the interface section leaves room for a future unit cycle without
  touching the published form fields. }
uses
  ShimGenBatchDelphiForm, ShimGenUiProbe;

const
  CMaxLogLines = 2000;

procedure TShimGenDelphiForm.FormCreate(Sender: TObject);
begin
  FLogLines := TPascalStringList.Create;
  FPreviewLines := TPascalStringList.Create;
  FTools := TShimGenToolchainList.Create;
  FJob := nil;
  FToolsDetected := False;
  FSelfTest := SameText(ParamStr(1), '--selftest');
  FSelfTestStarted := False;
  FBatchHeadless := Copy(ParamStr(1), 1, 14) = '--batch-input=';
  FBatchHeadlessDone := False;
  FUiProbeDir := ShimGenUiProbeParam;
  FUiProbeDone := False;

  FOldStatusThreadID := StatusThreadID;
  StatusThreadID := False;
  InstallStatusHook;

  FCore := TShimGenCore.Create;

  FOpenDialog := TOpenDialog.Create(Self);
  FOpenDialog.Title := 'Select a Pascal class source file to generate a wrapper';
  FOpenDialog.Filter := 'Pascal unit (*.pas)|*.pas|All files (*.*)|*.*';
  FOpenDialog.Options := [ofFileMustExist];

  FSaveDialog := TSaveDialog.Create(Self);
  FSaveDialog.Title := 'Save generated wrapper unit';
  FSaveDialog.Filter := 'Pascal unit (*.pas)|*.pas|All files (*.*)|*.*';
  FSaveDialog.DefaultExt := 'pas';
  FSaveDialog.Options := [ofOverwritePrompt, ofPathMustExist];

  TimerStatus.Enabled := True;
  EditSearchPaths.Text := ShimGenDefaultSearchPath;
  DoStatus('ZPascalScript_Shim_gen (Delphi/VCL) ready');
  DoStatus('Enter a class name such as TForm, or select a source file.');

  if FSelfTest then
      LabelPhase.Caption := 'selftest: waiting for toolchain detection'
  else if FBatchHeadless then
      LabelPhase.Caption := 'batch: waiting for the batch window'
  else if FUiProbeDir <> '' then
      LabelPhase.Caption := 'ui probe: waiting for toolchain detection'
  else if ParamStr(1) <> '' then
      LoadSourcePath(ParamStr(1))
  else
    begin
      EditClass.Text := 'TForm';
      EditGenUnit.Text := ShimGenSuggestedUnitNameForClass(EditClass.Text);
      EditOutput.Text := IncludeTrailingPathDelimiter(ShimGenDefaultOutputDir) +
        EditGenUnit.Text + '.pas';
    end;
end;

procedure TShimGenDelphiForm.FormDestroy(Sender: TObject);
begin
  if TimerStatus <> nil then
      TimerStatus.Enabled := False;
  if FJob <> nil then
    begin
      FJob.Cancel;
      FJob.WaitFor;
      FreeAndNil(FJob);
    end;
  UninstallStatusHook;
  StatusThreadID := FOldStatusThreadID;
  DisposeObject(FCore);
  FCore := nil;
  DisposeObject(FTools);
  FTools := nil;
  DisposeObject(FLogLines);
  FLogLines := nil;
  DisposeObject(FPreviewLines);
  FPreviewLines := nil;
end;

procedure TShimGenDelphiForm.InstallStatusHook;
begin
  AddDoStatusHookM(Self, StatusHook);
end;

procedure TShimGenDelphiForm.UninstallStatusHook;
begin
  DeleteDoStatusHook(Self);
end;

procedure TShimGenDelphiForm.StatusHook(Text_: SystemString; const ID: Integer);
begin
  { Worker lines never reach Z.Status (the job runs with Quiet=True); the timer
    drains them, so this hook only sees UI-thread messages. }
  AppendLog(Text_, ID);
end;

procedure TShimGenDelphiForm.AppendLog(const Text_: SystemString;
  const ID: Integer);
var
  timeText, lineText: string;
begin
  if FLogLines = nil then
      Exit;
  timeText := FormatDateTime('hh:nn:ss', Now);
  if ID <> 0 then
      lineText := Format('[%s][%d] %s', [timeText, ID, Text_])
  else
      lineText := Format('[%s] %s', [timeText, Text_]);
  FLogLines.Add(lineText);
  while FLogLines.Count > CMaxLogLines do
      FLogLines.Delete(0);
  FLogLines.AssignTo(MemoLog.Lines);
  MemoLog.SelStart := Length(MemoLog.Text);
  MemoLog.SelLength := 0;
end;

procedure TShimGenDelphiForm.AppendLogBlock(const AText: string);
var
  block: TPascalStringList;
  i: Integer;
begin
  if (AText = '') or (FLogLines = nil) then
      Exit;
  block := TPascalStringList.Create;
  try
    block.AsText := AText;
    for i := 0 to block.Count - 1 do
      begin
        if block[i] = '' then
            Continue;
        FLogLines.Add('[' + FormatDateTime('hh:nn:ss', Now) + '][job] ' +
          block[i]);
      end;
  finally
    DisposeObject(block);
  end;
  while FLogLines.Count > CMaxLogLines do
      FLogLines.Delete(0);
  FLogLines.AssignTo(MemoLog.Lines);
  MemoLog.SelStart := Length(MemoLog.Text);
  MemoLog.SelLength := 0;
end;

procedure TShimGenDelphiForm.AppendDiagnostics(const ADiagnostics: string);
var
  s: string;
begin
  s := Trim(ADiagnostics);
  if s = '' then
      Exit;
  AppendLog('ShimGen diagnostics:', 1);
  AppendLogBlock(s);
end;

procedure TShimGenDelphiForm.LoadSourcePath(const AFileName: string);
var
  full: string;
begin
  full := ExpandFileName(AFileName);
  EditClass.Text := '';
  EditSource.Text := full;
  EditBaseUnit.Text := ShimGenBaseUnitName(full);
  EditGenUnit.Text := ShimGenSuggestedUnitName(full);
  EditOutput.Text := IncludeTrailingPathDelimiter(ShimGenDefaultOutputDir) +
    EditGenUnit.Text + '.pas';
end;

procedure TShimGenDelphiForm.BtnBrowseSearchClick(Sender: TObject);
var
  d: string;
begin
  d := GetCurrentDir;
  if not SelectDirectory('Select source search directory', '', d) then
      Exit;
  if Trim(d) = '' then
      Exit;
  if Trim(EditSearchPaths.Text) = '' then
      EditSearchPaths.Text := d
  else
      EditSearchPaths.Text := EditSearchPaths.Text + ';' + d;
  DoStatus('ShimGen: search path added: ' + d);
end;

procedure TShimGenDelphiForm.BtnBrowseSourceClick(Sender: TObject);
begin
  if FOpenDialog = nil then
      Exit;
  if not FOpenDialog.Execute then
      Exit;
  LoadSourcePath(FOpenDialog.FileName);
  DoStatus('ShimGen: source = ' + EditSource.Text);
end;

procedure TShimGenDelphiForm.BtnBrowseOutputClick(Sender: TObject);
begin
  if FSaveDialog = nil then
      Exit;
  FSaveDialog.FileName := EditGenUnit.Text + '.pas';
  if EditOutput.Text <> '' then
      FSaveDialog.InitialDir := ExtractFileDir(EditOutput.Text);
  if FSaveDialog.Execute then
      EditOutput.Text := FSaveDialog.FileName;
end;

procedure TShimGenDelphiForm.RefreshPreview(const ACode: string);
begin
  FPreviewLines.AsText := ACode;
  FPreviewLines.AssignTo(MemoPreview.Lines);
  MemoPreview.SelStart := 0;
  MemoPreview.SelLength := 0;
end;

procedure TShimGenDelphiForm.DetectToolchains;
var
  i: Integer;
  tc: TShimGenToolchain;
  roots: string;
  hostKind: TShimGenToolchainKind;
begin
  if FTools = nil then
      Exit;
  FTools.Clear;
  ShimGenDetectToolchains(FTools);
  ListTools.Items.BeginUpdate;
  try
    ListTools.Items.Clear;
    for i := 0 to FTools.Count - 1 do
      begin
        tc := FTools[i] as TShimGenToolchain;
        ListTools.Items.AddObject(tc.Describe, tc);
      end;
  finally
    ListTools.Items.EndUpdate;
  end;
  FToolsDetected := True;
  LabelPhase.Caption := Format('toolchains detected: %d', [FTools.Count]);
  DoStatus(Format('ShimGen: %d toolchain(s) detected', [FTools.Count]));

  { This executable is a Delphi build, so Delphi roots come first; fall back to
    Lazarus roots when only Lazarus is installed. }
{$IFDEF FPC}
  hostKind := tkLazarus;
{$ELSE}
  hostKind := tkDelphi;
{$ENDIF}
  roots := FTools.BestSourceRoots(hostKind);
  if Trim(roots) = '' then
      roots := FTools.BestSourceRoots(tkLazarus);
  if Trim(roots) <> '' then
    begin
      EditSearchPaths.Text := roots;
      DoStatus('ShimGen: search path set from detected toolchain');
    end;

  if ListTools.Items.Count > 0 then
      ListTools.ItemIndex := 0;
end;

procedure TShimGenDelphiForm.ApplySelectedToolchainPaths;
var
  tc: TShimGenToolchain;
begin
  if ListTools.ItemIndex < 0 then
    begin
      DoStatus('ShimGen: select a toolchain first.', 1);
      Exit;
    end;
  tc := TShimGenToolchain(ListTools.Items.Objects[ListTools.ItemIndex]);
  if tc = nil then
      Exit;
  if Trim(tc.SourceRoots) = '' then
    begin
      DoStatus('ShimGen: no source roots recorded for ' + tc.Name, 1);
      Exit;
    end;
  EditSearchPaths.Text := tc.SourceRoots;
  DoStatus('ShimGen: search path <- ' + tc.Name);
end;

function TShimGenDelphiForm.CurrentSearchPaths: string;
begin
  Result := Trim(EditSearchPaths.Text);
end;

procedure TShimGenDelphiForm.SetBusyState(ABusy: Boolean);
begin
  BtnGenerate.Enabled := not ABusy;
  BtnCancel.Enabled := ABusy;
  BtnDetect.Enabled := not ABusy;
  BtnApplyPaths.Enabled := not ABusy;
  ProgressBusy.Visible := ABusy;
  if ABusy then
    begin
      { Same rule as the Lazarus front end: a control that was hidden while the
        window grew only gets its width back on the next resize. }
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

procedure TShimGenDelphiForm.UpdatePhaseLabel;
var
  phase, detail: string;
begin
  if (FJob = nil) or (not FJob.GetPhase(phase, detail)) then
      Exit;
  if detail = '' then
      LabelPhase.Caption := phase
  else
      LabelPhase.Caption := phase + ': ' + detail;
end;

procedure TShimGenDelphiForm.StartJob;
var
  classText, logPath: string;
begin
  if FJob <> nil then
      Exit;
  classText := Trim(EditClass.Text);
  if (classText = '') and (Trim(EditSource.Text) = '') then
    begin
      DoStatus('ShimGen: enter a class name or select a source file first.', 1);
      Exit;
    end;
  if Trim(EditGenUnit.Text) = '' then
    begin
      if classText <> '' then
          EditGenUnit.Text := ShimGenSuggestedUnitNameForClass(classText)
      else
          EditGenUnit.Text := ShimGenSuggestedUnitName(EditSource.Text);
    end;
  if Trim(EditOutput.Text) = '' then
      EditOutput.Text := IncludeTrailingPathDelimiter(ShimGenDefaultOutputDir) +
        EditGenUnit.Text + '.pas';
  ForceDirectories(ExtractFileDir(ExpandFileName(EditOutput.Text)));

  logPath := ShimGenJobDefaultLogPath(ShimGenRepoRoot);
  if classText <> '' then
      FJob := TShimGenJob.CreateAutoImport(classText, EditGenUnit.Text,
        EditOutput.Text, CurrentSearchPaths, logPath)
  else
      FJob := TShimGenJob.CreateFromFile(EditSource.Text, EditBaseUnit.Text,
        EditGenUnit.Text, EditOutput.Text, EditImports.Text, logPath);

  FJob.Start;
  SetBusyState(True);
  LabelPhase.Caption := 'starting worker thread';
  DoStatus('ShimGen: import started on a background thread');
  DoStatus('ShimGen: live log file = ' + logPath);
end;

procedure TShimGenDelphiForm.CancelJob;
begin
  if FJob = nil then
      Exit;
  FJob.Cancel;
  LabelPhase.Caption := 'cancelling at next phase boundary';
  DoStatus('ShimGen: cancel requested');
end;

procedure TShimGenDelphiForm.FinishJob;
var
  logText: string;
  jobRef: TShimGenJob;
begin
  jobRef := FJob;
  if jobRef = nil then
      Exit;
  FJob := nil;

  logText := '';
  if jobRef.DrainLog(logText) > 0 then
      AppendLogBlock(logText);

  if jobRef.Success then
    begin
      RefreshPreview(jobRef.Code);
      DoStatus('ShimGen: wrapper generated: ' + jobRef.OutputFile);
      AppendLog('ShimGen: output = ' + jobRef.OutputFile, 0);
      AppendLog('ShimGen: log = ' + jobRef.LogPath, 0);
    end
  else if jobRef.State = jsCancelled then
      DoStatus('ShimGen: import cancelled.', 1)
  else
    begin
      DoStatus('ShimGen: ' + jobRef.Error, 1);
      AppendDiagnostics(jobRef.Diagnostics);
    end;

  LabelPhase.Caption := 'idle';
  SetBusyState(False);
  jobRef.Free;

  if FSelfTest then
      WriteSelfTestReport(True, 'gui job completed');
end;

procedure TShimGenDelphiForm.RunSelfTestStep;
var
  repo: string;
begin
  if FSelfTestStarted then
      Exit;
  FSelfTestStarted := True;
  repo := ShimGenRepoRoot;
  EditClass.Text := 'TDemoHost';
  EditSearchPaths.Text := IncludeTrailingPathDelimiter(repo) +
    'Tools' + PathDelim + 'ScriptEditor';
  EditGenUnit.Text := 'Z.PascalScript.TDemoHostGuiWrapper';
  EditOutput.Text := IncludeTrailingPathDelimiter(ShimGenDefaultOutputDir) +
    EditGenUnit.Text + '.pas';
  DoStatus('ShimGen selftest: importing TDemoHost through the GUI job');
  StartJob;
end;

procedure TShimGenDelphiForm.WriteSelfTestReport(ASuccess: Boolean;
  const ANote: string);
var
  report, dir: string;
  lines: TPascalStringList;
  i: Integer;
begin
  dir := IncludeTrailingPathDelimiter(ShimGenRepoRoot) + 'tst' + PathDelim +
    'log';
  ForceDirectories(dir);
  report := dir + PathDelim + 'shimgen-gui-selftest-' +
    FormatDateTime('yyyymmdd-hhnnss', Now) + '.txt';
  lines := TPascalStringList.Create;
  try
    lines.Add('shimgen gui selftest');
    lines.Add('note=' + ANote);
    lines.Add('success=' + BoolToStr(ASuccess, True));
    lines.Add(Format('toolchains=%d', [FTools.Count]));
    for i := 0 to FTools.Count - 1 do
        lines.Add('toolchain: ' + (FTools[i] as TShimGenToolchain).Describe);
    lines.Add('search_path=' + EditSearchPaths.Text);
    lines.Add('output=' + EditOutput.Text);
    lines.Add('output_exists=' + BoolToStr(FileExists(EditOutput.Text), True));
    lines.Add('preview_lines=' + IntToStr(MemoPreview.Lines.Count));
    lines.SaveToFile(report);
  finally
    DisposeObject(lines);
  end;
  DoStatus('ShimGen selftest: report = ' + report);
  TimerStatus.Enabled := False;
  Close;
end;

procedure TShimGenDelphiForm.GenerateCurrent;
begin
  if FCore = nil then
      Exit;
  StartJob;
end;

procedure TShimGenDelphiForm.BtnGenerateClick(Sender: TObject);
begin
  GenerateCurrent;
end;

procedure TShimGenDelphiForm.BtnDetectClick(Sender: TObject);
begin
  DetectToolchains;
end;

procedure TShimGenDelphiForm.BtnApplyPathsClick(Sender: TObject);
begin
  ApplySelectedToolchainPaths;
end;

procedure TShimGenDelphiForm.BtnCancelClick(Sender: TObject);
begin
  CancelJob;
end;

procedure TShimGenDelphiForm.BtnBatchClick(Sender: TObject);
begin
  OpenBatchWindow(False);
end;

procedure TShimGenDelphiForm.OpenBatchWindow(AModal: Boolean);
var
  f: TShimGenBatchDelphiForm;
  seed: string;
begin
  f := TShimGenBatchDelphiForm.Create(Self);
  try
    seed := Trim(EditSource.Text);
    if seed <> '' then
      begin
        if DirectoryExists(seed) then
            f.SelectInputs(seed)
        else if FileExists(seed) then
            f.SelectInputs(ExtractFileDir(seed));
      end;
    if AModal then
        f.ShowModal
    else
        f.Show;
  finally
    f.Free;
  end;
end;

procedure TShimGenDelphiForm.RunUiProbe;
var
  probeError: string;
  mainOk, batchOk: Boolean;
  batch: TShimGenBatchDelphiForm;
  dir: string;
begin
  dir := ExpandFileName(FUiProbeDir);
  ForceDirectories(dir);
  ShimGenBootTrace('uiprobe: main probe start');
  mainOk := ShimGenUiProbeForm(Self, dir, 'ui-main', probeError);
  ShimGenBootTrace('uiprobe: main probe done ok=' + BoolToStr(mainOk, True) +
    ' ' + probeError);
  AppendLog('ShimGen ui probe (main): ' + BoolToStr(mainOk, True) + ' ' +
    probeError, 0);

  batchOk := False;
  batch := nil;
  try
    ShimGenBootTrace('uiprobe: batch form create');
    batch := TShimGenBatchDelphiForm.Create(Self);
    ShimGenBootTrace('uiprobe: batch form show');
    batch.Show;
    Application.ProcessMessages;
    ShimGenBootTrace('uiprobe: batch probe start');
    batchOk := ShimGenUiProbeForm(batch, dir, 'ui-batch', probeError);
    ShimGenBootTrace('uiprobe: batch probe done ok=' + BoolToStr(batchOk, True) +
      ' ' + probeError);
    AppendLog('ShimGen ui probe (batch): ' + BoolToStr(batchOk, True) + ' ' +
      probeError, 0);
  finally
    if batch <> nil then
        batch.Free;
  end;
end;

procedure TShimGenDelphiForm.TimerStatusTimer(Sender: TObject);
var
  logText: string;
begin
  if not FToolsDetected then
      DetectToolchains;

  if FSelfTest and FToolsDetected then
      RunSelfTestStep;

  { Headless batch: open the batch window modally, let it finish, close the
    application. Doing it from the timer keeps the main window fully created so
    the batch window can report through the normal status hook. }
  if FBatchHeadless and (not FBatchHeadlessDone) and FToolsDetected then
    begin
      FBatchHeadlessDone := True;
      TimerStatus.Enabled := False;
      OpenBatchWindow(True);
      Close;
      Exit;
    end;

  { Headless UI probe: dump the main window, then the batch window, close. }
  if (FUiProbeDir <> '') and (not FUiProbeDone) and FToolsDetected then
    begin
      FUiProbeDone := True;
      TimerStatus.Enabled := False;
      RunUiProbe;
      Close;
      Exit;
    end;

  if FJob <> nil then
    begin
      logText := '';
      if FJob.DrainLog(logText) > 0 then
          AppendLogBlock(logText);
      UpdatePhaseLabel;
      if FJob.Finished then
          FinishJob;
    end;

  CheckDoStatus();
end;

end.
