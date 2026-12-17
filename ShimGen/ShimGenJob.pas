unit ShimGenJob;

{ Background wrapper import.

  Why a thread: a class-first import walks the whole uses closure. On this
  machine TForm resolves 155 units, parses ~10 MB of RTL/VCL source and takes
  minutes on the first run after the index is built. Doing that on the UI
  thread froze both forms, so the import now runs on one worker thread while
  the form keeps painting.

  Design:
  - exactly one worker per job; the GUI never starts a second one while a job
    is running;
  - the worker owns its own TShimGenCore (Quiet = True) so no Z.Status hook is
    called from a foreign thread. Messages go into a locked queue that the
    form drains on a timer, and then forwards them to Z.Status on the main
    thread - that keeps the global log and the memo identical;
  - every message is also appended to a log file so a failed import can be
    inspected after the GUI is gone;
  - cancellation is cooperative: the generator progress callback raises
    EAbort when the thread has been asked to terminate, which aborts the
    import at the next phase boundary. }

{$DEFINE FPC_DELPHI_MODE}
{$I ..\src\ZS.Define.inc}

interface

uses
  SysUtils, Classes, ZS.Core, ZS.PascalStrings, ZS.ListEngine, ZS.Status,
  {$IFDEF FPC}SyncObjs{$ELSE}System.SyncObjs{$ENDIF},
  ZS.PascalScript.ShimGenBatch, ZS.PascalScript.WrapperGen, ShimGenCore;

type
  TShimGenJobKind = (jkAutoImport, jkFromFile, jkUnitFromFile, jkBatch);

  TShimGenJobState = (jsPending, jsRunning, jsDone, jsFailed, jsCancelled);

  TShimGenJob = class(TThread)
  private
    FKind: TShimGenJobKind;
    FCore: TShimGenCore;
    FLock: TCriticalSection;
    FPending: TPascalStringList;
    FLogPath: string;
    FState: TShimGenJobState;
    FPhase: string;
    FDetail: string;
    FStartedAt: TDateTime;
    FFinishedAt: TDateTime;
    FSuccess: Boolean;
    FCode: string;
    FError: string;
    FDiagnostics: string;
    FOutputFile: string;
    FClassName: string;
    FSourceFile: string;
    FBaseUnit: string;
    FGenUnit: string;
    FOutput: string;
    FSearchPaths: string;
    FImportNames: string;
    FBatchRequest: TZPSShimBatchRequest;
    FSummary: string;

    { Request parameters, captured at construction so the UI can keep editing
      its fields while the worker runs. }
    procedure ConfigureAutoImport(const AClassName, AGenUnit, AOutput,
      ASearchPaths: string);
    procedure ConfigureFromFile(const ASourceFile, ABaseUnit, AGenUnit,
      AOutput, AImportNames: string);
    procedure ConfigureUnitFromFile(const ASourceFile, ABaseUnit, AGenUnit,
      AOutput: string);
    procedure ConfigureBatch(const ARequest: TZPSShimBatchRequest);

    procedure PostLine(const S: string);
    procedure AppendToLogFile(const S: string);
    procedure Progress(const APhase, ADetail: string);
    procedure SetState(AState: TShimGenJobState; const APhase, ADetail: string);
  protected
    procedure Execute; override;
  public
    constructor Create(const ALogPath: string); overload;
    destructor Destroy; override;

    { Factories: configure the immutable request and return a suspended
      thread. Call Start after installing it in the form. }
    class function CreateAutoImport(const AClassName, AGenUnit, AOutput,
      ASearchPaths, ALogPath: string): TShimGenJob;
    class function CreateFromFile(const ASourceFile, ABaseUnit, AGenUnit,
      AOutput, AImportNames, ALogPath: string): TShimGenJob;
    class function CreateUnitFromFile(const ASourceFile, ABaseUnit, AGenUnit,
      AOutput, ALogPath: string): TShimGenJob;

    { Batch job: analyzes every unit below ARequest.InputPaths and writes one
      wrapper per unit plus a report. The request is copied, so the caller may
      free its own strings' storage as soon as this returns. }
    class function CreateBatch(const ARequest: TZPSShimBatchRequest;
      const ALogPath: string): TShimGenJob;

    { Drains queued log lines into AText (line-broken, ready to append to a
      memo) and returns the number of lines consumed. Safe to call from the
      main thread only; the queue itself is locked. }
    function DrainLog(out AText: string): Integer;
    function GetPhase(out APhase, ADetail: string): Boolean;

    { Cooperative cancel: the worker stops at the next progress callback. }
    procedure Cancel;

    property Kind: TShimGenJobKind read FKind;
    property State: TShimGenJobState read FState;
    property Success: Boolean read FSuccess;
    property Code: string read FCode;
    property Error: string read FError;
    property Diagnostics: string read FDiagnostics;
    { One line batch counters (total/ok/failed/skipped/unresolved/elapsed). }
    property Summary: string read FSummary;
    property OutputFile: string read FOutputFile;
    property LogPath: string read FLogPath;
    property StartedAt: TDateTime read FStartedAt;
    property FinishedAt: TDateTime read FFinishedAt;
  end;

{ Returns a per-run log path under the repository's tst\log directory. The
  caller passes the repository root so the unit stays path-agnostic. }
function ShimGenJobDefaultLogPath(const ARootDir: string): string;

implementation

function KindName(AKind: TShimGenJobKind): string;
begin
  case AKind of
    jkAutoImport: Result := 'auto-import';
    jkFromFile: Result := 'from-file';
    jkUnitFromFile: Result := 'unit-from-file';
    jkBatch: Result := 'batch';
  else
    Result := 'unknown';
  end;
end;

function ShimGenJobDefaultLogPath(const ARootDir: string): string;
var
  stamp: string;
begin
  stamp := FormatDateTime('yyyymmdd-hhnnss', Now);
  Result := IncludeTrailingPathDelimiter(ARootDir) + 'tst\log\shimgen-' +
    stamp + '.log';
end;

constructor TShimGenJob.Create(const ALogPath: string);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FLogPath := ALogPath;
  FState := jsPending;
  FSuccess := False;
  FStartedAt := 0;
  FFinishedAt := 0;
  FSummary := '';
  FBatchRequest := ZPSShimBatchDefaultRequest;
  FLock := TCriticalSection.Create;
  FPending := TPascalStringList.Create;
  FCore := TShimGenCore.Create;
  { The worker must not touch the global status hook: its target is a form. }
  FCore.Quiet := True;
  FCore.OnProgress := Progress;
end;

class function TShimGenJob.CreateAutoImport(const AClassName, AGenUnit, AOutput,
  ASearchPaths, ALogPath: string): TShimGenJob;
begin
  Result := TShimGenJob.Create(ALogPath);
  Result.ConfigureAutoImport(AClassName, AGenUnit, AOutput, ASearchPaths);
end;

class function TShimGenJob.CreateFromFile(const ASourceFile, ABaseUnit,
  AGenUnit, AOutput, AImportNames, ALogPath: string): TShimGenJob;
begin
  Result := TShimGenJob.Create(ALogPath);
  Result.ConfigureFromFile(ASourceFile, ABaseUnit, AGenUnit, AOutput,
    AImportNames);
end;

class function TShimGenJob.CreateUnitFromFile(const ASourceFile, ABaseUnit,
  AGenUnit, AOutput, ALogPath: string): TShimGenJob;
begin
  Result := TShimGenJob.Create(ALogPath);
  Result.ConfigureUnitFromFile(ASourceFile, ABaseUnit, AGenUnit, AOutput);
end;

class function TShimGenJob.CreateBatch(const ARequest: TZPSShimBatchRequest;
  const ALogPath: string): TShimGenJob;
begin
  Result := TShimGenJob.Create(ALogPath);
  Result.ConfigureBatch(ARequest);
end;

destructor TShimGenJob.Destroy;
begin
  if not Finished then
    begin
      Terminate;
      WaitFor;
    end;
  DisposeObject(FCore);
  DisposeObject(FPending);
  FLock.Free;
  inherited Destroy;
end;

procedure TShimGenJob.ConfigureAutoImport(const AClassName, AGenUnit,
  AOutput, ASearchPaths: string);
begin
  FKind := jkAutoImport;
  FClassName := AClassName;
  FGenUnit := AGenUnit;
  FOutput := AOutput;
  FSearchPaths := ASearchPaths;
end;

procedure TShimGenJob.ConfigureFromFile(const ASourceFile, ABaseUnit, AGenUnit,
  AOutput, AImportNames: string);
begin
  FKind := jkFromFile;
  FSourceFile := ASourceFile;
  FBaseUnit := ABaseUnit;
  FGenUnit := AGenUnit;
  FOutput := AOutput;
  FImportNames := AImportNames;
end;

procedure TShimGenJob.ConfigureUnitFromFile(const ASourceFile, ABaseUnit,
  AGenUnit, AOutput: string);
begin
  FKind := jkUnitFromFile;
  FSourceFile := ASourceFile;
  FBaseUnit := ABaseUnit;
  FGenUnit := AGenUnit;
  FOutput := AOutput;
end;

procedure TShimGenJob.ConfigureBatch(const ARequest: TZPSShimBatchRequest);
begin
  FKind := jkBatch;
  FBatchRequest := ARequest;
end;

procedure TShimGenJob.AppendToLogFile(const S: string);
var
  f: TextFile;
  dir: string;
begin
  if FLogPath = '' then
      Exit;
  try
    dir := ExtractFileDir(FLogPath);
    if (dir <> '') and (not DirectoryExists(dir)) then
        ForceDirectories(dir);
    AssignFile(f, FLogPath);
    if FileExists(FLogPath) then
        Append(f)
    else
        Rewrite(f);
    try
      WriteLn(f, FormatDateTime('hh:nn:ss', Now), ' ', S);
    finally
      CloseFile(f);
    end;
  except
    { Logging must never abort an import. }
  end;
end;

procedure TShimGenJob.PostLine(const S: string);
begin
  AppendToLogFile(S);
  FLock.Acquire;
  try
    FPending.Add(S);
  finally
    FLock.Release;
  end;
end;

procedure TShimGenJob.Progress(const APhase, ADetail: string);
begin
  FLock.Acquire;
  try
    FPhase := APhase;
    FDetail := ADetail;
  finally
    FLock.Release;
  end;
  PostLine(APhase + ': ' + ADetail);
  if Terminated then
      Abort;
end;

procedure TShimGenJob.SetState(AState: TShimGenJobState; const APhase,
  ADetail: string);
begin
  FLock.Acquire;
  try
    FState := AState;
    FPhase := APhase;
    FDetail := ADetail;
  finally
    FLock.Release;
  end;
end;

procedure TShimGenJob.Execute;
var
  ok: Boolean;
  phase: string;
  batch: TZPSShimBatch;
begin
  FStartedAt := Now;
  SetState(jsRunning, 'start', 'worker thread started');
  PostLine('job: kind=' + KindName(FKind) + ' started');
  ok := False;
  phase := 'run';
  try
    try
      if FKind = jkBatch then
        begin
          { A batch job owns the analyzer instead of the single-target core:
            the analyzer reports progress through the same queue, so the GUI
            drains both kinds of job with one code path. }
          batch := nil;
          batch := TZPSShimBatch.Create;
          try
            batch.Request := FBatchRequest;
            batch.OnProgress := Progress;
            ok := batch.Run;
            FSuccess := ok;
            FSummary := batch.SummaryText;
            FCode := batch.ReportText;
            FDiagnostics := batch.Diagnostics.Text;
            if ok then
                FOutputFile := batch.ReportFile
            else
                FError := batch.FatalError;
            PostLine('batch: ' + FSummary);
          finally
            DisposeObject(batch);
          end;
        end
      else
        begin
          case FKind of
            jkAutoImport:
              ok := FCore.BuildAutoImport(FClassName, FGenUnit, FOutput,
                FSearchPaths, FCode, FError);
            jkFromFile:
              ok := FCore.BuildFromFile(FSourceFile, FBaseUnit, FGenUnit, FOutput,
                FCode, FError, FImportNames);
            jkUnitFromFile:
              ok := FCore.BuildUnitFromFile(FSourceFile, FBaseUnit, FGenUnit,
                FOutput, FCode, FError);
          end;
          FSuccess := ok;
          FDiagnostics := FCore.LastDiagnostics;
          if ok then
              FOutputFile := FCore.LastOutputFile
          else
              FError := FCore.LastError;
        end;
    except
      on e: EAbort do
        begin
          FSuccess := False;
          FError := 'cancelled';
          phase := 'cancel';
        end;
      on e: Exception do
        begin
          FSuccess := False;
          if FError = '' then
              FError := e.ClassName + ': ' + e.Message;
          phase := 'exception';
        end;
    end;
  finally
    FFinishedAt := Now;
    if Terminated then
      begin
        SetState(jsCancelled, 'cancelled', 'terminated by user');
        PostLine('job: cancelled');
      end
    else if FSuccess then
      begin
        SetState(jsDone, 'done', FOutputFile);
        PostLine('job: finished ok, output=' + FOutputFile);
      end
    else
      begin
        SetState(jsFailed, phase, FError);
        PostLine('job: failed ' + FError);
      end;
  end;
end;

function TShimGenJob.DrainLog(out AText: string): Integer;
begin
  AText := '';
  Result := 0;
  FLock.Acquire;
  try
    if FPending.Count = 0 then
        Exit;
    AText := FPending.AsText;
    if AText <> '' then
        AText := AText + #13#10;
    Result := FPending.Count;
    FPending.Clear;
  finally
    FLock.Release;
  end;
end;

function TShimGenJob.GetPhase(out APhase, ADetail: string): Boolean;
begin
  FLock.Acquire;
  try
    APhase := FPhase;
    ADetail := FDetail;
    Result := FPhase <> '';
  finally
    FLock.Release;
  end;
end;

procedure TShimGenJob.Cancel;
begin
  if not Finished then
      Terminate;
end;

end.
