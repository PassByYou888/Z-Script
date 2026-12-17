unit ShimGenLazMain;

{ Lazarus/FPC front end for ShimGen.

  The form is deliberately thin: it collects the request, starts a
  TShimGenJob worker, then drains that worker's message queue from a timer.
  Nothing heavy runs here, so the window keeps painting during a long
  first-time import (a TForm import parses ~155 RTL/VCL units).

  Startup also probes the machine for Delphi and Lazarus installations (see
  ShimGenToolchain) and offers their source roots, so a fresh checkout needs
  no hand-typed search path. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, ExtCtrls,
  ComCtrls, SynEdit, SynHighlighterPas,
  ZS.Core, ZS.PascalStrings, ZS.Status, ZS.ListEngine,
  ShimGenCore, ShimGenToolchain, ShimGenJob;

type
  TShimGenLazForm = class(TForm)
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
    PanelFields: TPanel;
    PanelTools: TPanel;
    ProgressBusy: TProgressBar;
    SplitterLog: TSplitter;
    SynPasSyn: TSynPasSyn;
    SynPreview: TSynEdit;
    TimerStatus: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure BtnBrowseSearchClick(Sender: TObject);
    procedure BtnBrowseSourceClick(Sender: TObject);
    procedure BtnBrowseOutputClick(Sender: TObject);
    procedure BtnGenerateClick(Sender: TObject);
    procedure BtnDetectClick(Sender: TObject);
    procedure BtnApplyPathsClick(Sender: TObject);
    procedure BtnBatchClick(Sender: TObject);
    procedure BtnCancelClick(Sender: TObject);
    procedure TimerStatusTimer(Sender: TObject);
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

    { --selftest: the form detects toolchains, imports a known class through the
      real worker path, writes a report and closes itself. This is how the GUI
      is regression tested without a human click. }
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
  ShimGenLazForm: TShimGenLazForm;

implementation

{$R *.lfm}

{ The batch window is used from the implementation only: keeping it out of the
  interface section avoids a unit cycle if it ever needs the main form. }
uses
  ShimGenBatchLazForm, ShimGenUiProbe;

const
  CMaxLogLines = 2000;

procedure TShimGenLazForm.FormCreate(Sender: TObject);
begin
  ShimGenBootTrace('FormCreate: enter');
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
  ShimGenBootTrace('FormCreate: status hook installed');

  FCore := TShimGenCore.Create;
  ShimGenBootTrace('FormCreate: core created');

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
  ShimGenBootTrace('FormCreate: timer enabled');
  EditSearchPaths.Text := ShimGenDefaultSearchPath;
  ShimGenBootTrace('FormCreate: search path resolved');
  DoStatus('ZPascalScript_Shim_gen (Lazarus/FPC) ready');
  DoStatus('Enter a class name such as TForm, or select a source file.');
  ShimGenBootTrace('FormCreate: status written');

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
  ShimGenBootTrace('FormCreate: exit');
end;

procedure TShimGenLazForm.FormDestroy(Sender: TObject);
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

procedure TShimGenLazForm.InstallStatusHook;
begin
  AddDoStatusHookM(Self, @StatusHook);
end;

procedure TShimGenLazForm.UninstallStatusHook;
begin
  DeleteDoStatusHook(Self);
end;

procedure TShimGenLazForm.StatusHook(Text_: SystemString; const ID: Integer);
begin
  { Worker lines never reach Z.Status (the job runs with Quiet=True); they are
    drained and appended by the timer, so this hook only sees UI-thread
    messages. }
  AppendLog(Text_, ID);
end;

procedure TShimGenLazForm.AppendLog(const Text_: SystemString; const ID: Integer);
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

procedure TShimGenLazForm.AppendLogBlock(const AText: string);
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

procedure TShimGenLazForm.AppendDiagnostics(const ADiagnostics: string);
var
  s: string;
begin
  s := Trim(ADiagnostics);
  if s = '' then
      Exit;
  AppendLog('ShimGen diagnostics:', 1);
  AppendLogBlock(s);
end;

procedure TShimGenLazForm.LoadSourcePath(const AFileName: string);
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

procedure TShimGenLazForm.BtnBrowseSearchClick(Sender: TObject);
var
  d: string;
begin
  d := '';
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

procedure TShimGenLazForm.BtnBrowseSourceClick(Sender: TObject);
begin
  if FOpenDialog = nil then
      Exit;
  if not FOpenDialog.Execute then
      Exit;
  LoadSourcePath(FOpenDialog.FileName);
  DoStatus('ShimGen: source = ' + EditSource.Text);
end;

procedure TShimGenLazForm.BtnBrowseOutputClick(Sender: TObject);
begin
  if FSaveDialog = nil then
      Exit;
  FSaveDialog.FileName := EditGenUnit.Text + '.pas';
  if EditOutput.Text <> '' then
      FSaveDialog.InitialDir := ExtractFileDir(EditOutput.Text);
  if FSaveDialog.Execute then
      EditOutput.Text := FSaveDialog.FileName;
end;

procedure TShimGenLazForm.RefreshPreview(const ACode: string);
begin
  FPreviewLines.AsText := ACode;
  FPreviewLines.AssignTo(SynPreview.Lines);
  SynPreview.CaretX := 1;
  SynPreview.CaretY := 1;
end;

procedure TShimGenLazForm.DetectToolchains;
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

  { Take the source roots of the compiler family this executable was built
    with; that is what a wrapper for this host actually needs. }
{$IFDEF FPC}
  hostKind := tkLazarus;
{$ELSE}
  hostKind := tkDelphi;
{$ENDIF}
  roots := FTools.BestSourceRoots(hostKind);
  if Trim(roots) = '' then
      roots := FTools.BestSourceRoots(tkDelphi);
  if Trim(roots) <> '' then
    begin
      EditSearchPaths.Text := roots;
      DoStatus('ShimGen: search path set from detected toolchain');
    end;

  { Keep a current item so "Use source roots" works without a click first.
    Prefer the preferred Delphi entry, then fall back to the first one. }
  if ListTools.Items.Count > 0 then
      ListTools.ItemIndex := 0;
end;

procedure TShimGenLazForm.ApplySelectedToolchainPaths;
var
  tc: TShimGenToolchain;
begin
  if ListTools.ItemIndex < 0 then
    begin
      DoStatus('ShimGen: select a toolchain first.', 1);
      Exit;
    end;
  tc := ListTools.Items.Objects[ListTools.ItemIndex] as TShimGenToolchain;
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

function TShimGenLazForm.CurrentSearchPaths: string;
begin
  Result := Trim(EditSearchPaths.Text);
end;

procedure TShimGenLazForm.SetBusyState(ABusy: Boolean);
begin
  BtnGenerate.Enabled := not ABusy;
  BtnCancel.Enabled := ABusy;
  BtnDetect.Enabled := not ABusy;
  BtnApplyPaths.Enabled := not ABusy;
  ProgressBusy.Visible := ABusy;
  if ABusy then
    begin
      { LCL only re-applies anchors on a parent resize, so a control that was
        hidden while the window grew keeps its old width. Restore it here. }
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

procedure TShimGenLazForm.UpdatePhaseLabel;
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

procedure TShimGenLazForm.StartJob;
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
    begin
      if classText <> '' then
          EditOutput.Text := IncludeTrailingPathDelimiter(ShimGenDefaultOutputDir) +
            EditGenUnit.Text + '.pas'
      else
          EditOutput.Text := IncludeTrailingPathDelimiter(ShimGenDefaultOutputDir) +
            EditGenUnit.Text + '.pas';
    end;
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

procedure TShimGenLazForm.CancelJob;
begin
  if FJob = nil then
      Exit;
  FJob.Cancel;
  LabelPhase.Caption := 'cancelling at next phase boundary';
  DoStatus('ShimGen: cancel requested');
end;

procedure TShimGenLazForm.FinishJob;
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

procedure TShimGenLazForm.RunSelfTestStep;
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

procedure TShimGenLazForm.WriteSelfTestReport(ASuccess: Boolean;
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
    lines.Add('preview_lines=' + IntToStr(SynPreview.Lines.Count));
    lines.SaveToFile(report);
  finally
    DisposeObject(lines);
  end;
  DoStatus('ShimGen selftest: report = ' + report);
  TimerStatus.Enabled := False;
  Close;
end;

procedure TShimGenLazForm.GenerateCurrent;
begin
  if (FCore = nil) then
      Exit;
  StartJob;
end;

procedure TShimGenLazForm.BtnGenerateClick(Sender: TObject);
begin
  GenerateCurrent;
end;

procedure TShimGenLazForm.BtnDetectClick(Sender: TObject);
begin
  DetectToolchains;
end;

procedure TShimGenLazForm.BtnApplyPathsClick(Sender: TObject);
begin
  ApplySelectedToolchainPaths;
end;

procedure TShimGenLazForm.BtnCancelClick(Sender: TObject);
begin
  CancelJob;
end;

procedure TShimGenLazForm.BtnBatchClick(Sender: TObject);
begin
  { Interactive batch run. The window seeds itself from the current source
    field so the user does not have to pick the folder twice. }
  OpenBatchWindow(False);
end;

procedure TShimGenLazForm.RunUiProbe;
var
  probeError: string;
  mainOk, batchOk: Boolean;
  batch: TShimGenBatchLazForm;
  dir: string;
begin
  dir := ExpandFileName(FUiProbeDir);
  ForceDirectories(dir);
  mainOk := ShimGenUiProbeForm(Self, dir, 'ui-main', probeError);
  AppendLog('ShimGen ui probe (main): ' + BoolToStr(mainOk, True) + ' ' +
    probeError, 0);

  { The batch window is the second half of the tool and deserves the same
    treatment: create it, let it stream its designer file, probe, discard. }
  batchOk := False;
  batch := nil;
  try
    batch := TShimGenBatchLazForm.Create(Self);
    batch.Show;
    Application.ProcessMessages;
    batchOk := ShimGenUiProbeForm(batch, dir, 'ui-batch', probeError);
    AppendLog('ShimGen ui probe (batch): ' + BoolToStr(batchOk, True) + ' ' +
      probeError, 0);
  finally
    if batch <> nil then
        batch.Free;
  end;
end;

procedure TShimGenLazForm.OpenBatchWindow(AModal: Boolean);
var
  f: TShimGenBatchLazForm;
  seed: string;
begin
  f := TShimGenBatchLazForm.Create(Self);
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

procedure TShimGenLazForm.TimerStatusTimer(Sender: TObject);
var
  logText: string;
begin
  if not FToolsDetected then
      DetectToolchains;

  if FSelfTest and FToolsDetected then
      RunSelfTestStep;

  { Headless batch: open the batch window modally, let it finish and close the
    application. Doing it from the timer means the main window is already up,
    so the batch window can report progress through the normal status hook. }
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
