program ShimGenSmoke;

{$IFDEF UNIX}
{$DEFINE UseCThreads}
{$ENDIF}

{ Smoke test for the wrapper generator core, used by Build\Test-All.ps1.

  It regenerates the wrapper for the demo host class and checks that the
  generated unit contains the three anchors every consumer relies on: the
  generated host object, the registration call and the AddClass line for the
  target class.

  Paths are resolved from the executable location instead of the current
  directory: the smoke binary ships in Bin and is started from anywhere, while
  the sources it reads live in Tools\ScriptEditor. The generated wrapper is
  written to tst\tmp so a smoke run never touches a tracked file. }

{$APPTYPE CONSOLE}
{$DEFINE FPC_DELPHI_MODE}
{$I ..\src\ZS.Define.inc}

uses
  {$IFDEF UseCThreads}cthreads,{$ENDIF}
  SysUtils, ZS.Core, ZS.PascalStrings, ShimGenCore;

function FindRepoRoot: string;
var
  dir: string;
begin
  dir := ExcludeTrailingPathDelimiter(ExtractFileDir(ParamStr(0)));
  while (dir <> '') and (ExtractFileDir(dir) <> dir) do
    begin
      if DirectoryExists(IncludeTrailingPathDelimiter(dir) + 'Tools' + PathDelim + 'ScriptEditor') then
          Exit(dir);
      dir := ExcludeTrailingPathDelimiter(ExtractFileDir(dir));
    end;
  Result := ExcludeTrailingPathDelimiter(ExtractFileDir(ExtractFileDir(ParamStr(0))));
end;

var
  core: TShimGenCore;
  code, err, rootDir: string;
  outFile: string;
  ok: Boolean;
begin
  rootDir := FindRepoRoot;
  ForceDirectories(IncludeTrailingPathDelimiter(rootDir) + 'tst' + PathDelim + 'tmp');
  outFile := IncludeTrailingPathDelimiter(rootDir) +
    'tst' + PathDelim + 'tmp' + PathDelim + 'Z.PascalScript.ZSynEditDemoHostWrapper.pas';

  core := TShimGenCore.Create;
  try
    ok := core.BuildFromFile(
      IncludeTrailingPathDelimiter(rootDir) + 'Tools' + PathDelim + 'ScriptEditor' + PathDelim + 'ZSynEditDemoHost.pas',
      'ZSynEditDemoHost',
      'Z.PascalScript.ZSynEditDemoHostWrapper',
      outFile,
      code, err);
    if not ok then
      begin
        WriteLn('SHIMGEN_ERROR=', err);
        WriteLn('SHIMGEN_SMOKE_RESULT=False');
        Halt(1);
      end;
    WriteLn('SHIMGEN_OUTPUT=', core.LastOutputFile);
    WriteLn('SHIMGEN_CODE_LENGTH=', Length(code));
    if (Pos('TGeneratedHost', code) > 0) and
      (Pos('RegisterGeneratedHost', code) > 0) and
      (Pos('AddClass(''TDemoHost''', code) > 0) then
        WriteLn('SHIMGEN_SMOKE_RESULT=True')
    else
        WriteLn('SHIMGEN_SMOKE_RESULT=False');
  finally
    DisposeObject(core);
  end;
end.
