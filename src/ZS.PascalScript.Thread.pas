{ -----------------------------------------------------------------------------
  Unit: Z.PascalScript.Thread
  Layer: engine threading facade
  Purpose: run independent script engines on worker threads without sharing
           interpreter state. One TRTInterpreter belongs to exactly one thread.
  Notes:
    - The wrapper owns an engine created inside Execute. Do not access
      Engine/Interpreter from the host while the thread is running.
    - OutputText/LastError are valid after WaitFor.
  ----------------------------------------------------------------------------- }
unit ZS.PascalScript.Thread;

{$DEFINE FPC_DELPHI_MODE}
{$I ZS.Define.inc}

interface

uses SysUtils, Classes, ZS.Core, ZS.PascalStrings, ZS.PascalScript.Engine;

type
  TZPSScriptOutputEvent = procedure(Sender: TObject; const S: string) of object;

  { A worker thread that owns its own engine. Source and method are immutable
    for the lifetime of the thread; use one thread object per script run. }
  TZPSScriptThread = class(TThread)
  private
    FSource: string;
    FMethod: string;
    FUnitSearchPaths: TStringList;
    FOutputText: string;
    FLastError: string;
    FRunResult: Boolean;
    FOutputEvent: TZPSScriptOutputEvent;
    procedure CaptureOutput(const S: string);
  protected
    procedure Execute; override;
  public
    constructor Create(const ASource, AMethod: string;
      AUnitSearchPaths: TStrings = nil);
    destructor Destroy; override;
    property OutputText: string read FOutputText;
    property LastError: string read FLastError;
    property RunResult: Boolean read FRunResult;
    property OnOutput: TZPSScriptOutputEvent read FOutputEvent write FOutputEvent;
  end;

  { Lightweight dispatcher: spawns independent engine threads and joins them.
    It is deliberately not a shared-global thread pool; each task has isolated
    global variables and interpreter state. }
  TZPSParallelRunner = class(TCore_Object_Intermediate)
  private
    FThreads: TCore_ObjectList;
    function GetCount: Integer;
    function GetThread(AIndex: Integer): TZPSScriptThread;
  public
    constructor Create;
    destructor Destroy; override;
    function Spawn(const ASource, AMethod: string;
      AUnitSearchPaths: TStrings = nil): TZPSScriptThread;
    procedure WaitAll;
    procedure TerminateAll;
    property Count: Integer read GetCount;
    property Threads[AIndex: Integer]: TZPSScriptThread read GetThread;
  end;

implementation

constructor TZPSScriptThread.Create(const ASource, AMethod: string;
  AUnitSearchPaths: TStrings);
begin
  inherited Create(True);
  FSource := ASource;
  FMethod := AMethod;
  if FMethod = '' then
      FMethod := 'Run';
  FUnitSearchPaths := TStringList.Create;
  if AUnitSearchPaths <> nil then
      FUnitSearchPaths.Assign(AUnitSearchPaths);
  FOutputText := '';
  FLastError := '';
  FRunResult := False;
  FOutputEvent := nil;
  FreeOnTerminate := False;
end;

destructor TZPSScriptThread.Destroy;
begin
  if not Finished then
    begin
      Terminate;
      WaitFor;
    end;
  DisposeObject(FUnitSearchPaths);
  inherited Destroy;
end;

procedure TZPSScriptThread.CaptureOutput(const S: string);
begin
  FOutputText := FOutputText + S;
  if Assigned(FOutputEvent) then
      FOutputEvent(Self, S);
end;

procedure TZPSScriptThread.Execute;
var
  engine: TZPascalScriptEngine;
  i: Integer;
begin
  engine := TZPascalScriptEngine.Create;
  try
    engine.OnOutput := CaptureOutput;
    for i := 0 to FUnitSearchPaths.Count - 1 do
        engine.AddUnitSearchPath(FUnitSearchPaths[i]);
    if not engine.Load(FSource) then
      begin
        FLastError := engine.LastError;
        FRunResult := False;
        Exit;
      end;
    FRunResult := engine.Run(FMethod);
    if not FRunResult then
        FLastError := engine.LastError;
  finally
    DisposeObject(engine);
  end;
end;

constructor TZPSParallelRunner.Create;
begin
  inherited Create;
  FThreads := TCore_ObjectList.Create(True);
end;

destructor TZPSParallelRunner.Destroy;
begin
  TerminateAll;
  DisposeObject(FThreads);
  inherited Destroy;
end;

function TZPSParallelRunner.GetCount: Integer;
begin
  Result := FThreads.Count;
end;

function TZPSParallelRunner.GetThread(AIndex: Integer): TZPSScriptThread;
begin
  if (AIndex >= 0) and (AIndex < FThreads.Count) then
      Result := TZPSScriptThread(FThreads[AIndex])
  else
      Result := nil;
end;

function TZPSParallelRunner.Spawn(const ASource, AMethod: string;
  AUnitSearchPaths: TStrings): TZPSScriptThread;
begin
  Result := TZPSScriptThread.Create(ASource, AMethod, AUnitSearchPaths);
  FThreads.Add(Result);
  Result.Start;
end;

procedure TZPSParallelRunner.WaitAll;
var
  i: Integer;
begin
  for i := 0 to FThreads.Count - 1 do
    if not TZPSScriptThread(FThreads[i]).Finished then
        TZPSScriptThread(FThreads[i]).WaitFor;
end;

procedure TZPSParallelRunner.TerminateAll;
var
  i: Integer;
begin
  for i := 0 to FThreads.Count - 1 do
    if not TZPSScriptThread(FThreads[i]).Finished then
      begin
        TZPSScriptThread(FThreads[i]).Terminate;
        TZPSScriptThread(FThreads[i]).WaitFor;
      end;
end;

end.
