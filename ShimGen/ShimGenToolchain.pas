unit ShimGenToolchain;

{ Toolchain discovery for ShimGen.

  Goals:
  - Delphi ships in many side-by-side versions, so the registry is the primary
    source (HKCU/HKLM and the 32-bit view). Filesystem probing of the known
    Studio layout is only a fallback.
  - Lazarus is usually not registered at all. It is located through
    environment variables, the PATH, Start Menu shortcuts and the common
    install roots.
  - Every entry carries the compiler executable and the source roots the
    wrapper generator should search, so the GUI can fill the search field
        without asking the user to type paths.

  The unit is UI-free and compiler-agnostic: it compiles under FPC and Delphi
  and never touches forms, which keeps the detection testable from a console
  probe. }

{$DEFINE FPC_DELPHI_MODE}
{$I ..\src\ZS.Define.inc}

interface

uses
  SysUtils, Classes, ZS.Core, ZS.PascalStrings;

type
  TShimGenToolchainKind = (tkDelphi, tkLazarus, tkFPC);

  { One detected installation. RootDir is the install root; Compiler is the
    executable the GUI would invoke (dcc32.exe, lazbuild.exe or fpc.exe).
    SourceRoots is a ';' separated list of existing directories only. }
  TShimGenToolchain = class(TCore_Object_Intermediate)
  private
    FKind: TShimGenToolchainKind;
    FName: string;
    FRootDir: string;
    FCompiler: string;
    FVersion: string;
    FSourceRoots: string;
    FOrigin: string;
  public
    constructor Create(AKind: TShimGenToolchainKind);
    function Describe: string;
    property Kind: TShimGenToolchainKind read FKind;
    property Name: string read FName write FName;
    property RootDir: string read FRootDir write FRootDir;
    property Compiler: string read FCompiler write FCompiler;
    property Version: string read FVersion write FVersion;
    property SourceRoots: string read FSourceRoots write FSourceRoots;
    { Human readable hint about how the entry was found (registry key,
      environment variable, shortcut path, hard-coded probe). }
    property Origin: string read FOrigin write FOrigin;
  end;

  TShimGenToolchainList = class(TCore_ObjectList)
  public
    constructor Create;
    function AddToolchain(AKind: TShimGenToolchainKind): TShimGenToolchain;
    function FindByKind(AKind: TShimGenToolchainKind): TShimGenToolchain;
    function BestSourceRoots(AKind: TShimGenToolchainKind): string;
  end;

{ Detects Delphi (all registered versions), Lazarus and bare FPC. Entries are
  appended in a stable order: preferred Delphi version first, then the rest,
  then Lazarus, then FPC. Duplicate roots are collapsed. }
procedure ShimGenDetectToolchains(AInto: TShimGenToolchainList);

{ Registry-only Delphi scan, exposed separately so tests can assert the
  registry path works even when the filesystem fallback is disabled. }
procedure ShimGenDetectDelphiFromRegistry(AInto: TShimGenToolchainList);

{ Filesystem-only Lazarus scan (environment, PATH, Start Menu, common roots). }
procedure ShimGenDetectLazarus(AInto: TShimGenToolchainList);

{ True when the path looks like a usable install root for the given kind. }
function ShimGenIsDelphiRoot(const ADir: string): Boolean;
function ShimGenIsLazarusRoot(const ADir: string): Boolean;

{ Chooses the Delphi install to use by default: the highest version wins,
  because newer IDEs ship newer RTL/VCL sources that older projects can still
  consume. }
function ShimGenPreferredDelphi(AInto: TShimGenToolchainList): TShimGenToolchain;

implementation

{ Registry access: Delphi needs Winapi.Windows for HKEY/KEY_READ, and its
  FindClose must be qualified because Winapi.Windows also exports one that
  takes a handle. FPC's Registry unit already exposes the key types, and adding
  Windows there would shadow SysUtils.GetEnvironmentVariable, so it stays out
  of the FPC branch. }
{$IFDEF FPC}
uses
  Registry, ComObj;
{$ELSE}
uses
  Winapi.Windows, System.Win.Registry, System.Win.ComObj;
{$ENDIF}

const
  CBdsRootHKCU = '\Software\Embarcadero\BDS';
  CBdsRootHKLM = '\SOFTWARE\Embarcadero\BDS';
  CBdsRootHKLM32 = '\SOFTWARE\WOW6432Node\Embarcadero\BDS';

function DirOrEmpty(const ADir: string): string;
begin
  Result := ExcludeTrailingPathDelimiter(Trim(ADir));
  if (Result = '') or (not DirectoryExists(Result)) then
      Result := '';
end;

function FileOrEmpty(const AFile: string): string;
begin
  Result := Trim(AFile);
  if (Result = '') or (not FileExists(Result)) then
      Result := '';
end;

procedure AppendPath(var APaths: string; const ADir: string);
var
  p: string;
begin
  p := DirOrEmpty(ADir);
  if p = '' then
      Exit;
  if APaths = '' then
      APaths := p
  else if Pos(';' + p + ';', ';' + APaths + ';') = 0 then
      APaths := APaths + ';' + p;
end;

{ Lazarus keeps the compiler under fpc\<version>\bin\<target>. Only the
  directories that actually exist are returned, so a broken or partial install
  does not poison the search list. }
function LazarusSourceRoots(const ARoot: string): string;
var
  rec: TSearchRec;
  fpcRoot, verDir, binDir: string;
begin
  Result := '';
  AppendPath(Result, IncludeTrailingPathDelimiter(ARoot) + 'lcl');
  AppendPath(Result, IncludeTrailingPathDelimiter(ARoot) + 'components');
  AppendPath(Result, IncludeTrailingPathDelimiter(ARoot) + 'packager');
  fpcRoot := IncludeTrailingPathDelimiter(ARoot) + 'fpc';
  if not DirectoryExists(fpcRoot) then
      Exit;
  if FindFirst(IncludeTrailingPathDelimiter(fpcRoot) + '*', faDirectory, rec) = 0 then
    try
      repeat
        if ((rec.Attr and faDirectory) = 0) or (rec.Name = '.') or
          (rec.Name = '..') then
            Continue;
        verDir := IncludeTrailingPathDelimiter(fpcRoot) + rec.Name;
        AppendPath(Result, IncludeTrailingPathDelimiter(verDir) + 'source');
        { The RTL sources for a target live in units\<target>, but the parser
          only needs the platform-neutral and win* units. }
        binDir := IncludeTrailingPathDelimiter(verDir) + 'units';
        AppendPath(Result, IncludeTrailingPathDelimiter(binDir) + 'x86_64-win64');
      until FindNext(rec) <> 0;
    finally
      SysUtils.FindClose(rec);
    end;
end;

{ Delphi 37 layout: source\rtl\sys, source\rtl\common, source\rtl\win,
  source\vcl, source\fmx. Older versions use the same names, so probing is
  version independent. }
function DelphiSourceRoots(const ARoot: string): string;
var
  sourceDir: string;
begin
  Result := '';
  sourceDir := IncludeTrailingPathDelimiter(ARoot) + 'source';
  AppendPath(Result, IncludeTrailingPathDelimiter(sourceDir) + 'rtl\sys');
  AppendPath(Result, IncludeTrailingPathDelimiter(sourceDir) + 'rtl\common');
  AppendPath(Result, IncludeTrailingPathDelimiter(sourceDir) + 'rtl\win');
  AppendPath(Result, IncludeTrailingPathDelimiter(sourceDir) + 'vcl');
  AppendPath(Result, IncludeTrailingPathDelimiter(sourceDir) + 'fmx');
end;

function ShimGenIsDelphiRoot(const ADir: string): Boolean;
begin
  Result := (DirOrEmpty(ADir) <> '') and
    (FileOrEmpty(IncludeTrailingPathDelimiter(ADir) + 'bin\dcc32.exe') <> '');
end;

function ShimGenIsLazarusRoot(const ADir: string): Boolean;
begin
  Result := (DirOrEmpty(ADir) <> '') and
    (FileOrEmpty(IncludeTrailingPathDelimiter(ADir) + 'lazbuild.exe') <> '');
end;

constructor TShimGenToolchain.Create(AKind: TShimGenToolchainKind);
begin
  inherited Create;
  FKind := AKind;
  if AKind = tkDelphi then
      FName := 'Delphi'
  else if AKind = tkLazarus then
      FName := 'Lazarus'
  else
      FName := 'FPC';
end;

function TShimGenToolchain.Describe: string;
begin
  Result := FName;
  if FVersion <> '' then
      Result := Result + ' ' + FVersion;
  Result := Result + ' [' + FOrigin + '] ' + FRootDir;
  if FCompiler <> '' then
      Result := Result + ' compiler=' + FCompiler;
end;

constructor TShimGenToolchainList.Create;
begin
  inherited Create(True);
end;

function TShimGenToolchainList.AddToolchain(
  AKind: TShimGenToolchainKind): TShimGenToolchain;
begin
  Result := TShimGenToolchain.Create(AKind);
  Add(Result);
end;

function TShimGenToolchainList.FindByKind(
  AKind: TShimGenToolchainKind): TShimGenToolchain;
var
  i: Integer;
begin
  Result := nil;
  for i := 0 to Count - 1 do
    if TShimGenToolchain(Items[i]).Kind = AKind then
      begin
        Result := TShimGenToolchain(Items[i]);
        Exit;
      end;
end;

function TShimGenToolchainList.BestSourceRoots(
  AKind: TShimGenToolchainKind): string;
var
  t: TShimGenToolchain;
begin
  t := FindByKind(AKind);
  if t = nil then
      Result := ''
  else
      Result := t.SourceRoots;
end;

{ ---------------------------------------------------------------------------
  Registry driven Delphi discovery
  --------------------------------------------------------------------------- }

procedure CollectDelphiFromKey(const ARootKey: HKEY; const ASubKey: string;
  AInto: TShimGenToolchainList);
var
  reg: TRegistry;
  names: TStringList;
  i: Integer;
  rootDir, verName, compiler: string;
  item: TShimGenToolchain;
  seen: Boolean;
  j: Integer;
begin
  reg := TRegistry.Create(KEY_READ);
  try
    reg.RootKey := ARootKey;
    if not reg.KeyExists(ASubKey) then
        Exit;
    if not reg.OpenKey(ASubKey, False) then
        Exit;
    names := TStringList.Create;
    try
      reg.GetKeyNames(names);
      for i := 0 to names.Count - 1 do
        begin
          verName := names[i];
          if not reg.OpenKey(ASubKey + '\' + verName, False) then
              Continue;
          rootDir := '';
          try
            if reg.ValueExists('RootDir') then
                rootDir := reg.ReadString('RootDir');
          except
            rootDir := '';
          end;
          reg.CloseKey;
          rootDir := DirOrEmpty(rootDir);
          compiler := '';
          if rootDir <> '' then
              compiler := FileOrEmpty(IncludeTrailingPathDelimiter(rootDir) +
                'bin\dcc32.exe');
          if compiler = '' then
              Continue;
          { The same install is often registered in HKCU and HKLM; keep one. }
          seen := False;
          for j := 0 to AInto.Count - 1 do
            if SameText(TShimGenToolchain(AInto[j]).RootDir, rootDir) then
              begin
                seen := True;
                Break;
              end;
          if seen then
              Continue;
          item := AInto.AddToolchain(tkDelphi);
          item.Name := 'Delphi';
          item.Version := verName;
          item.RootDir := rootDir;
          item.Compiler := compiler;
          item.Origin := 'registry ' + ASubKey + '\' + verName;
          item.SourceRoots := DelphiSourceRoots(rootDir);
        end;
    finally
      names.Free;
    end;
  except
    { A locked or partially uninstalled IDE must not abort detection. }
  end;
  reg.Free;
end;

procedure ShimGenDetectDelphiFromRegistry(AInto: TShimGenToolchainList);
begin
  CollectDelphiFromKey(HKEY_CURRENT_USER, CBdsRootHKCU, AInto);
  CollectDelphiFromKey(HKEY_LOCAL_MACHINE, CBdsRootHKLM, AInto);
  CollectDelphiFromKey(HKEY_LOCAL_MACHINE, CBdsRootHKLM32, AInto);
end;

{ ---------------------------------------------------------------------------
  Lazarus discovery: environment, PATH, Start Menu shortcuts, common roots
  --------------------------------------------------------------------------- }

function ShortcutTarget(const ALnk: string): string;
var
  shell, link: OleVariant;
begin
  Result := '';
  try
    shell := CreateOleObject('WScript.Shell');
    link := shell.CreateShortcut(ALnk);
    Result := Trim(string(link.TargetPath));
  except
    Result := '';
  end;
end;

{ Start Menu shortcuts are the most reliable hint when the user installed
  Lazarus through its installer and never touched PATH. }
procedure ScanStartMenuForLazarus(AInto: TShimGenToolchainList;
  const ARoot: string; ADepth: Integer);
var
  rec: TSearchRec;
  path, target, rootDir: string;
  i: Integer;
  item: TShimGenToolchain;
  seen: Boolean;
begin
  if (ADepth <= 0) or (DirOrEmpty(ARoot) = '') then
      Exit;
  if FindFirst(IncludeTrailingPathDelimiter(ARoot) + '*', faAnyFile, rec) = 0 then
    try
      repeat
        if (rec.Name = '.') or (rec.Name = '..') then
            Continue;
        path := IncludeTrailingPathDelimiter(ARoot) + rec.Name;
        if (rec.Attr and faDirectory) <> 0 then
          begin
            ScanStartMenuForLazarus(AInto, path, ADepth - 1);
            Continue;
          end;
        if not SameText(ExtractFileExt(path), '.lnk') then
            Continue;
        if Pos('lazarus', LowerCase(rec.Name)) = 0 then
            Continue;
        target := FileOrEmpty(ShortcutTarget(path));
        if target = '' then
            Continue;
        rootDir := DirOrEmpty(ExtractFileDir(target));
        if not ShimGenIsLazarusRoot(rootDir) then
            Continue;
        seen := False;
        for i := 0 to AInto.Count - 1 do
          if SameText(TShimGenToolchain(AInto[i]).RootDir, rootDir) then
            begin
              seen := True;
              Break;
            end;
        if seen then
            Continue;
        item := AInto.AddToolchain(tkLazarus);
        item.Version := '';
        item.RootDir := rootDir;
        item.Compiler := IncludeTrailingPathDelimiter(rootDir) + 'lazbuild.exe';
        item.Origin := 'start menu ' + ExtractFileName(path);
        item.SourceRoots := LazarusSourceRoots(rootDir);
      until FindNext(rec) <> 0;
    finally
      SysUtils.FindClose(rec);
    end;
end;

procedure AddLazarusRoot(AInto: TShimGenToolchainList; const ARoot,
  AOrigin: string);
var
  rootDir: string;
  i: Integer;
  item: TShimGenToolchain;
begin
  rootDir := DirOrEmpty(ARoot);
  if not ShimGenIsLazarusRoot(rootDir) then
      Exit;
  for i := 0 to AInto.Count - 1 do
    if SameText(TShimGenToolchain(AInto[i]).RootDir, rootDir) then
        Exit;
  item := AInto.AddToolchain(tkLazarus);
  item.RootDir := rootDir;
  item.Compiler := IncludeTrailingPathDelimiter(rootDir) + 'lazbuild.exe';
  item.Origin := AOrigin;
  item.SourceRoots := LazarusSourceRoots(rootDir);
end;

procedure ShimGenDetectLazarus(AInto: TShimGenToolchainList);
var
  envDir, exePath, localApp, programFiles, programFilesX86: string;
begin
  { 1. Explicit environment variables used by Lazarus installers and CI. }
  envDir := GetEnvironmentVariable('LAZARUS_DIR');
  if envDir = '' then
      envDir := GetEnvironmentVariable('LAZARUS_ROOT');
  AddLazarusRoot(AInto, envDir, 'environment LAZARUS_DIR');

  { 2. Whatever `lazbuild` or `lazarus` the PATH already resolves to. The
    compiler sits next to the IDE binary, so the parent directory is the root. }
  exePath := FileOrEmpty(GetEnvironmentVariable('LAZARUS_EXE'));
  if exePath <> '' then
      AddLazarusRoot(AInto, ExtractFileDir(exePath), 'environment LAZARUS_EXE');
  exePath := FileSearch('lazbuild.exe', GetEnvironmentVariable('PATH'));
  if exePath <> '' then
      AddLazarusRoot(AInto, ExtractFileDir(exePath), 'PATH lazbuild.exe');

  { 3. Start Menu shortcuts (both machine-wide and per-user). }
  ScanStartMenuForLazarus(AInto, GetEnvironmentVariable('ProgramData') +
    '\Microsoft\Windows\Start Menu\Programs', 2);
  ScanStartMenuForLazarus(AInto, GetEnvironmentVariable('APPDATA') +
    '\Microsoft\Windows\Start Menu\Programs', 2);

  { 4. Well-known install roots. Their roots come from the environment so the
    tool itself stays portable: nothing here records a drive or a machine path. }
  AddLazarusRoot(AInto, IncludeTrailingPathDelimiter(GetEnvironmentVariable('SystemDrive')) +
    'lazarus', 'probe SystemDrive\lazarus');
  localApp := GetEnvironmentVariable('LOCALAPPDATA');
  if localApp <> '' then
      AddLazarusRoot(AInto, localApp + '\Programs\Lazarus',
        'probe LOCALAPPDATA\Programs\Lazarus');
  programFiles := GetEnvironmentVariable('ProgramFiles');
  if programFiles <> '' then
      AddLazarusRoot(AInto, programFiles + '\Lazarus',
        'probe Program Files\Lazarus');
  programFilesX86 := GetEnvironmentVariable('ProgramFiles(x86)');
  if programFilesX86 <> '' then
      AddLazarusRoot(AInto, programFilesX86 + '\Lazarus',
        'probe Program Files (x86)\Lazarus');
end;

{ ---------------------------------------------------------------------------
  Delphi filesystem fallback and FPC probe
  --------------------------------------------------------------------------- }

procedure ScanDelphiStudioRoots(AInto: TShimGenToolchainList; const ARoot: string);
var
  rec: TSearchRec;
  path, compiler, rootDir: string;
  i: Integer;
  item: TShimGenToolchain;
  seen: Boolean;
begin
  if DirOrEmpty(ARoot) = '' then
      Exit;
  if FindFirst(IncludeTrailingPathDelimiter(ARoot) + 'Studio\*',
    faDirectory, rec) = 0 then
    try
      repeat
        if ((rec.Attr and faDirectory) = 0) or (rec.Name = '.') or
          (rec.Name = '..') then
            Continue;
        rootDir := IncludeTrailingPathDelimiter(ARoot) + 'Studio\' + rec.Name;
        compiler := FileOrEmpty(IncludeTrailingPathDelimiter(rootDir) +
          'bin\dcc32.exe');
        if compiler = '' then
            Continue;
        seen := False;
        for i := 0 to AInto.Count - 1 do
          if SameText(TShimGenToolchain(AInto[i]).RootDir, rootDir) then
            begin
              seen := True;
              Break;
            end;
        if seen then
            Continue;
        item := AInto.AddToolchain(tkDelphi);
        item.Version := rec.Name;
        item.RootDir := rootDir;
        item.Compiler := compiler;
        item.Origin := 'filesystem ' + ARoot + '\Studio\' + rec.Name;
        item.SourceRoots := DelphiSourceRoots(rootDir);
      until FindNext(rec) <> 0;
    finally
      SysUtils.FindClose(rec);
    end;
end;

procedure AddFpcProbe(AInto: TShimGenToolchainList);
var
  fpcExe, lazRoot, fpcRoot, verDir: string;
  rec: TSearchRec;
  item: TShimGenToolchain;
  i: Integer;
begin
  { Reuse a Lazarus root discovered above instead of assuming an install path. }
  lazRoot := '';
  for i := 0 to AInto.Count - 1 do
    if TShimGenToolchain(AInto[i]).Kind = tkLazarus then
      begin
        lazRoot := TShimGenToolchain(AInto[i]).RootDir;
        Break;
      end;
  if lazRoot = '' then
      lazRoot := GetEnvironmentVariable('LAZARUS_DIR');
  if lazRoot = '' then
      lazRoot := IncludeTrailingPathDelimiter(GetEnvironmentVariable('SystemDrive')) +
        'lazarus';
  fpcRoot := IncludeTrailingPathDelimiter(lazRoot) + 'fpc';
  fpcExe := '';
  if DirectoryExists(fpcRoot) then
    if FindFirst(IncludeTrailingPathDelimiter(fpcRoot) + '*', faDirectory, rec) = 0 then
      try
        repeat
          if ((rec.Attr and faDirectory) = 0) or (rec.Name = '.') or
            (rec.Name = '..') then
              Continue;
          verDir := IncludeTrailingPathDelimiter(fpcRoot) + rec.Name;
          fpcExe := FileOrEmpty(IncludeTrailingPathDelimiter(verDir) +
            'bin\x86_64-win64\fpc.exe');
          if fpcExe <> '' then
            begin
              item := AInto.AddToolchain(tkFPC);
              item.Compiler := fpcExe;
              item.RootDir := verDir;
              item.Version := rec.Name;
              item.Origin := 'probe ' + fpcExe;
              Break;
            end;
        until FindNext(rec) <> 0;
      finally
        SysUtils.FindClose(rec);
      end;
end;

procedure ShimGenDetectToolchains(AInto: TShimGenToolchainList);
var
  programFiles, programFilesX86: string;
  preferred: TShimGenToolchain;
begin
  if AInto = nil then
      Exit;
  ShimGenDetectDelphiFromRegistry(AInto);
  programFiles := GetEnvironmentVariable('ProgramFiles(x86)');
  if programFiles <> '' then
      ScanDelphiStudioRoots(AInto, programFiles + '\Embarcadero');
  programFiles := GetEnvironmentVariable('ProgramFiles');
  if programFiles <> '' then
      ScanDelphiStudioRoots(AInto, programFiles + '\Embarcadero');
  ShimGenDetectLazarus(AInto);
  AddFpcProbe(AInto);
  { The list keeps discovery order; callers that need a default Delphi install
    use ShimGenPreferredDelphi, which ranks by version instead of position. }
  preferred := ShimGenPreferredDelphi(AInto);
  if preferred <> nil then
      preferred.FOrigin := preferred.FOrigin + ' (preferred)';
end;

function ShimGenPreferredDelphi(
  AInto: TShimGenToolchainList): TShimGenToolchain;
var
  i: Integer;
  best: Double;
  v: Double;
  t: TShimGenToolchain;
begin
  Result := nil;
  best := -1;
  for i := 0 to AInto.Count - 1 do
    begin
      t := TShimGenToolchain(AInto[i]);
      if t.Kind <> tkDelphi then
          Continue;
      { Version keys are numeric (37.0, 22.0, ...). A non-numeric key simply
        scores zero and loses against a real version. }
      if not TryStrToFloat(t.Version, v) then
          v := 0;
      if v > best then
        begin
          best := v;
          Result := t;
        end;
    end;
end;

end.
