unit ShimGenCore;

{ GUI adapter around TZPSWrapperGenerator. It keeps the last code/error/output
  for the forms and routes progress through Z.Status, but contains no parsing
  or emitting logic of its own. The source-level API lives in
  Z.PascalScript.ShimGenCodeTool for hosts that do not need the GUI. }

{$DEFINE FPC_DELPHI_MODE}
{$I ..\src\ZS.Define.inc}

interface

uses
  SysUtils, Classes, ZS.Core, ZS.PascalStrings, ZS.ListEngine, ZS.Status,
  ZS.PascalScript.UnitResolver, ZS.PascalScript.WrapperGen;

type
  TShimGenCore = class(TCore_Object_Intermediate)
  private
    FLastCode: string;
    FLastError: string;
    FLastOutputFile: string;
    FLastDiagnostics: string;
    FQuiet: Boolean;
    FOnProgress: TZPSWrapperProgressEvent;
    procedure SetError(const AError: string);
    function CheckNames(const ASourceFile, ABaseUnit, AGenUnit, AOutputFile: string): Boolean;
    function SaveCode(const ACode, AOutputFile: string): Boolean;
    procedure AttachProgress(AGenerator: TZPSWrapperGenerator);
  public
    constructor Create;
    destructor Destroy; override;

    { Source-file entry point kept for existing callers and for projects that
      pass a concrete unit file. AImportNames filters emitted classes; an empty
      value honors import(...) directives inside the source. }
    function BuildFromFile(const ASourceFile, ABaseUnit, AGenUnit, AOutputFile: string;
      out ACode, AError: string; const AImportNames: string = ''): Boolean;

    { In-memory variant used by tools and tests. }
    function BuildFromText(const ASourceText, ABaseUnit, AGenUnit, AOutputFile: string;
      out ACode, AError: string; const AImportNames: string = ''): Boolean;

    { Class-first entry point: resolve AClassName through the source search
      paths, follow the uses closure, and write one auto-registering wrapper.
      AClassName may contain several comma/semicolon separated targets and may
      use the Unit.Class form to disambiguate a duplicate class name. }
    function BuildAutoImport(const AClassName, AGenUnit, AOutputFile,
      ASearchPaths: string; out ACode, AError: string): Boolean;

    { Whole-unit variants: all interface classes, routines, constants and enum
      members are emitted; import(...) is ignored in this mode. }
    function BuildUnitFromFile(const ASourceFile, ABaseUnit, AGenUnit, AOutputFile: string;
      out ACode, AError: string): Boolean;
    function BuildUnitFromText(const ASourceText, ABaseUnit, AGenUnit, AOutputFile: string;
      out ACode, AError: string): Boolean;

    property LastCode: string read FLastCode;
    property LastError: string read FLastError;
    property LastOutputFile: string read FLastOutputFile;
    property LastDiagnostics: string read FLastDiagnostics;

    { Set by the background job: status messages then belong to the caller's
      queue instead of the global Z.Status hook, which is not thread safe when
      its target is a form. }
    property Quiet: Boolean read FQuiet write FQuiet;

    { Mirrors TZPSWrapperGenerator.OnProgress. Every public entry point installs
      it on the generator it creates, so callers get 'index', 'load',
      'collect', 'assemble', 'done' phases without owning generator internals. }
    property OnProgress: TZPSWrapperProgressEvent read FOnProgress write FOnProgress;
  end;

{ Names derived from a source file path. }
function ShimGenBaseUnitName(const ASourceFile: string): string;
function ShimGenSuggestedUnitName(const ASourceFile: string): string;

{ Suggests a valid wrapper unit name for a class-first request. Only the first
  target and its last dotted segment are used, so "System.Classes.TList" maps
  to "Z.PascalScript.TListWrapper". }
function ShimGenSuggestedUnitNameForClass(const AClassName: string): string;

{ Returns the host's own source roots: Lazarus/FPC or Delphi/VCL, selected at
  compile time. ZPS_SOURCE_PATH overrides the discovery completely. }
function ShimGenDefaultSearchPath: string;

{ Appends one timestamped breadcrumb to the file named by the environment
  variable SHIMGEN_BOOT_TRACE and does nothing when the variable is empty.

  Why a file and not Z.Status: when a GUI front end dies or blocks before its
  message loop runs, no log sink is visible, no window exists and no output
  file is written - exactly the "silent start-up" case this helper is for.
  Start-up must never fail because tracing failed, so every error is swallowed. }
procedure ShimGenBootTrace(const AMsg: string);

{ Repository root, found by walking up from the executable until a directory
  that carries both Tools\ShimGen and the core units is reached. Tools must not
  hard-code a drive-qualified repository path (the checkout can move), and
  the walk keeps default outputs inside the checkout. Returns '' when the
  layout is not recognised so callers can fall back to GetCurrentDir. }
function ShimGenRepoRoot: string;

{ Default directory for generated wrappers and intermediate files: the
  repository's tst\tmp folder when the repository is visible from the running
  executable, otherwise the current directory. }
function ShimGenDefaultOutputDir: string;

implementation

constructor TShimGenCore.Create;
begin
  inherited Create;
  FLastCode := '';
  FLastError := '';
  FLastOutputFile := '';
  FLastDiagnostics := '';
  FQuiet := False;
  FOnProgress := nil;
end;

destructor TShimGenCore.Destroy;
begin
  inherited Destroy;
end;

procedure TShimGenCore.AttachProgress(AGenerator: TZPSWrapperGenerator);
begin
  if (AGenerator <> nil) and Assigned(FOnProgress) then
      AGenerator.OnProgress := FOnProgress;
end;

procedure TShimGenCore.SetError(const AError: string);
begin
  FLastError := AError;
  if not FQuiet then
      DoStatus('ShimGen: ' + AError, 1);
end;

function TShimGenCore.CheckNames(const ASourceFile, ABaseUnit, AGenUnit,
  AOutputFile: string): Boolean;
begin
  Result := False;
  if (ASourceFile <> '') and (not FileExists(ASourceFile)) then
    begin
      SetError('Source file does not exist: ' + ASourceFile);
      Exit;
    end;
  if Trim(ABaseUnit) = '' then
    begin
      SetError('Base unit name cannot be empty.');
      Exit;
    end;
  if Trim(AGenUnit) = '' then
    begin
      SetError('Generated unit name cannot be empty.');
      Exit;
    end;
  if Trim(AOutputFile) = '' then
    begin
      SetError('Output file cannot be empty.');
      Exit;
    end;
  if (ASourceFile <> '') and
    SameText(ExpandFileName(AOutputFile), ExpandFileName(ASourceFile)) then
    begin
      SetError('Output file cannot overwrite source file: ' + AOutputFile);
      Exit;
    end;
  Result := True;
end;

function TShimGenCore.SaveCode(const ACode, AOutputFile: string): Boolean;
var
  sl: TPascalStringList;
  dir: string;
begin
  Result := False;
  dir := ExtractFileDir(ExpandFileName(AOutputFile));
  if (dir <> '') and (not DirectoryExists(dir)) then
    begin
      try
        ForceDirectories(dir);
      except
        on e: Exception do
          begin
            SetError('Cannot create output directory: ' + e.Message);
            Exit;
          end;
      end;
    end;
  sl := TPascalStringList.Create;
  try
    try
      sl.AsText := ACode;
      sl.SaveToFile(AOutputFile);
      Result := True;
    except
      on e: Exception do
        SetError('Cannot write output file: ' + e.Message);
    end;
  finally
    DisposeObject(sl);
  end;
end;

function TShimGenCore.BuildFromFile(const ASourceFile, ABaseUnit, AGenUnit,
  AOutputFile: string; out ACode, AError: string;
  const AImportNames: string): Boolean;
var
  sl: TPascalStringList;
  sourceText, code, err: string;
begin
  Result := False;
  FLastCode := '';
  FLastError := '';
  FLastOutputFile := '';
  FLastDiagnostics := '';
  ACode := '';
  AError := '';

  if not CheckNames(ASourceFile, ABaseUnit, AGenUnit, AOutputFile) then
    begin
      AError := FLastError;
      Exit;
    end;

  sl := TPascalStringList.Create;
  try
    try
      sl.LoadFromFile(ASourceFile);
      sourceText := sl.AsText;
    except
      on e: Exception do
        begin
          SetError('Cannot read source file: ' + e.Message);
          AError := FLastError;
          Exit;
        end;
    end;
  finally
    DisposeObject(sl);
  end;

  if not FQuiet then
      DoStatus('ShimGen: parsing source file ' + ASourceFile);
  Result := BuildFromText(sourceText, ABaseUnit, AGenUnit, AOutputFile, code, err,
    AImportNames);
  if Result then
    begin
      ACode := code;
      AError := '';
      Result := True;
    end
  else
      AError := err;
end;

function TShimGenCore.BuildFromText(const ASourceText, ABaseUnit, AGenUnit,
  AOutputFile: string; out ACode, AError: string;
  const AImportNames: string): Boolean;
var
  gen: TZPSWrapperGenerator;
  code, err, diag: string;
  ok: Boolean;
begin
  Result := False;
  FLastCode := '';
  FLastError := '';
  FLastOutputFile := '';
  FLastDiagnostics := '';
  ACode := '';
  AError := '';

  if Trim(ASourceText) = '' then
    begin
      SetError('Source text cannot be empty.');
      AError := FLastError;
      Exit;
    end;
  if not CheckNames('', ABaseUnit, AGenUnit, AOutputFile) then
    begin
      AError := FLastError;
      Exit;
    end;

  if not FQuiet then
      DoStatus('ShimGen: generating ' + AGenUnit);
  gen := TZPSWrapperGenerator.Create;
  AttachProgress(gen);
  try
    try
      if Trim(AImportNames) <> '' then
        ok := gen.GenerateEx(ASourceText, ABaseUnit, AGenUnit, AImportNames,
          code, err)
      else
        ok := gen.Generate(ASourceText, ABaseUnit, AGenUnit, code, err);
      diag := gen.Diagnostics.Text;
    except
      on e: Exception do
        begin
          ok := False;
          err := e.Message;
          diag := gen.Diagnostics.Text;
        end;
    end;
    FLastDiagnostics := diag;
    if not ok then
      begin
        SetError('Generation failed: ' + err);
        AError := FLastError;
        Exit;
      end;
    ACode := code;
    FLastCode := code;
    if not SaveCode(code, AOutputFile) then
      begin
        AError := FLastError;
        Exit;
      end;
    FLastOutputFile := ExpandFileName(AOutputFile);
    if not FQuiet then
        DoStatus('ShimGen: generated ' + FLastOutputFile);
    Result := True;
  finally
    DisposeObject(gen);
  end;
end;

function TShimGenCore.BuildAutoImport(const AClassName, AGenUnit, AOutputFile,
  ASearchPaths: string; out ACode, AError: string): Boolean;
{ Class-first path used by the GUI. The generator owns all parsing and symbol
  resolution; this adapter only validates the request, supplies defaults and
  persists the result. LastDiagnostics is populated even when generation fails
  so the user can see duplicate owners and skipped members. }
var
  gen: TZPSWrapperGenerator;
  code, err, searchPath, genUnit: string;
begin
  Result := False;
  FLastCode := '';
  FLastError := '';
  FLastOutputFile := '';
  FLastDiagnostics := '';
  ACode := '';
  AError := '';

  if Trim(AClassName) = '' then
    begin
      SetError('Class name cannot be empty.');
      AError := FLastError;
      Exit;
    end;
  if Trim(AOutputFile) = '' then
    begin
      SetError('Output file cannot be empty.');
      AError := FLastError;
      Exit;
    end;
  genUnit := Trim(AGenUnit);
  if genUnit = '' then
      genUnit := ShimGenSuggestedUnitNameForClass(AClassName);
  searchPath := Trim(ASearchPaths);
  if searchPath = '' then
      searchPath := ShimGenDefaultSearchPath;
  if Trim(searchPath) = '' then
    begin
      SetError('No source search path is available; set ZPS_SOURCE_PATH or edit the search path field.');
      AError := FLastError;
      Exit;
    end;

  if not FQuiet then
    begin
      DoStatus('ShimGen: auto import class=' + AClassName);
      DoStatus('ShimGen: search paths=' + searchPath);
    end;
  gen := TZPSWrapperGenerator.Create;
  AttachProgress(gen);
  try
    try
      Result := gen.GenerateAutoImportClasses(AClassName, genUnit,
        searchPath, code, err);
      FLastDiagnostics := gen.Diagnostics.Text;
    except
      on e: Exception do
        begin
          Result := False;
          err := e.Message;
          FLastDiagnostics := gen.Diagnostics.Text;
        end;
    end;
    if not Result then
      begin
        SetError('Auto import failed: ' + err);
        AError := FLastError;
        Exit;
      end;
    ACode := code;
    FLastCode := code;
    if not SaveCode(code, AOutputFile) then
      begin
        AError := FLastError;
        Exit;
      end;
    FLastOutputFile := ExpandFileName(AOutputFile);
    if not FQuiet then
        DoStatus('ShimGen: generated ' + FLastOutputFile);
    Result := True;
  finally
    DisposeObject(gen);
  end;
end;

function TShimGenCore.BuildUnitFromFile(const ASourceFile, ABaseUnit, AGenUnit,
  AOutputFile: string; out ACode, AError: string): Boolean;
var
  sl: TPascalStringList;
  sourceText, code, err: string;
begin
  Result := False;
  FLastCode := '';
  FLastError := '';
  FLastOutputFile := '';
  FLastDiagnostics := '';
  ACode := '';
  AError := '';

  if not CheckNames(ASourceFile, ABaseUnit, AGenUnit, AOutputFile) then
    begin
      AError := FLastError;
      Exit;
    end;

  sl := TPascalStringList.Create;
  try
    try
      sl.LoadFromFile(ASourceFile);
      sourceText := sl.AsText;
    except
      on e: Exception do
        begin
          SetError('Cannot read source file: ' + e.Message);
          AError := FLastError;
          Exit;
        end;
    end;
  finally
    DisposeObject(sl);
  end;

  Result := BuildUnitFromText(sourceText, ABaseUnit, AGenUnit, AOutputFile,
    code, err);
  if Result then
    begin
      ACode := code;
      AError := '';
    end
  else
      AError := err;
end;

function TShimGenCore.BuildUnitFromText(const ASourceText, ABaseUnit, AGenUnit,
  AOutputFile: string; out ACode, AError: string): Boolean;
var
  gen: TZPSWrapperGenerator;
  code, err, diag: string;
  ok: Boolean;
begin
  Result := False;
  FLastCode := '';
  FLastError := '';
  FLastOutputFile := '';
  FLastDiagnostics := '';
  ACode := '';
  AError := '';

  if Trim(ASourceText) = '' then
    begin
      SetError('Source text cannot be empty.');
      AError := FLastError;
      Exit;
    end;
  if not CheckNames('', ABaseUnit, AGenUnit, AOutputFile) then
    begin
      AError := FLastError;
      Exit;
    end;

  if not FQuiet then
      DoStatus('ShimGen: generating whole unit ' + AGenUnit);
  gen := TZPSWrapperGenerator.Create;
  AttachProgress(gen);
  try
    try
      ok := gen.GenerateUnit(ASourceText, ABaseUnit, AGenUnit, code, err);
      diag := gen.Diagnostics.Text;
    except
      on e: Exception do
        begin
          ok := False;
          err := e.Message;
          diag := gen.Diagnostics.Text;
        end;
    end;
    FLastDiagnostics := diag;
    if not ok then
      begin
        SetError('Unit generation failed: ' + err);
        AError := FLastError;
        Exit;
      end;
    ACode := code;
    FLastCode := code;
    if not SaveCode(code, AOutputFile) then
      begin
        AError := FLastError;
        Exit;
      end;
    FLastOutputFile := ExpandFileName(AOutputFile);
    if not FQuiet then
        DoStatus('ShimGen: generated ' + FLastOutputFile);
    Result := True;
  finally
    DisposeObject(gen);
  end;
end;

function ShimGenBaseUnitName(const ASourceFile: string): string;
begin
  Result := ChangeFileExt(ExtractFileName(ASourceFile), '');
end;

function ShimGenSuggestedUnitName(const ASourceFile: string): string;
begin
  Result := 'Z.PascalScript.' + ShimGenBaseUnitName(ASourceFile) + 'Wrapper';
end;

function ShimGenSuggestedUnitNameForClass(const AClassName: string): string;
var
  s, firstName: string;
  p, i: Integer;
begin
  s := Trim(AClassName);
  p := Length(s);
  for i := 1 to Length(s) do
    if (s[i] = ',') or (s[i] = ';') then
      begin
        p := i - 1;
        Break;
      end;
  firstName := Trim(Copy(s, 1, p));
  p := Length(firstName);
  while (p > 0) and (firstName[p] <> '.') do
      Dec(p);
  if (p > 0) and (p < Length(firstName)) then
      firstName := Copy(firstName, p + 1, Length(firstName));
  if firstName = '' then
      firstName := 'Host';
  Result := 'Z.PascalScript.' + firstName + 'Wrapper';
end;

function ShimGenDefaultSearchPath: string;
begin
  Result := ZPSDefaultSourceSearchPath;
end;

procedure ShimGenBootTrace(const AMsg: string);
var
  target: string;
  stream: TFileStream;
  line: UTF8String;
begin
  target := Trim(GetEnvironmentVariable('SHIMGEN_BOOT_TRACE'));
  if target = '' then
      Exit;
  try
    line := UTF8String(FormatDateTime('hh:nn:ss.zzz', Now) + ' | ' + AMsg +
      sLineBreak);
    if FileExists(target) then
        stream := TFileStream.Create(target, fmOpenWrite or fmShareDenyNone)
    else
        stream := TFileStream.Create(target, fmCreate or fmShareDenyNone);
    try
      stream.Seek(0, soEnd);
      if Length(line) > 0 then
          stream.WriteBuffer(line[1], Length(line));
    finally
      FreeAndNil(stream);
    end;
  except
    { A failed breadcrumb must never change behaviour. }
  end;
end;

function ShimGenRepoRoot: string;
var
  probe, parent: string;
  guard: Integer;
begin
  Result := '';
  probe := ExtractFileDir(ExpandFileName(ParamStr(0)));
  for guard := 0 to 7 do
    begin
      if (probe = '') or (probe = ExtractFileDrive(probe)) then
          Exit;
      if DirectoryExists(probe + '\Tools\ShimGen') and
        FileExists(probe + '\Z.PascalScript.PascalStruct.pas') then
        begin
          Result := probe;
          Exit;
        end;
      parent := ExtractFileDir(probe);
      if (parent = probe) or (parent = '') then
          Exit;
      probe := parent;
    end;
end;

function ShimGenDefaultOutputDir: string;
var
  repo: string;
begin
  repo := ShimGenRepoRoot;
  if repo <> '' then
      Result := IncludeTrailingPathDelimiter(repo) + 'tst' + PathDelim + 'tmp'
  else
      Result := GetCurrentDir;
end;

end.
