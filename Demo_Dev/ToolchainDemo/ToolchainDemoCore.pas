{ -----------------------------------------------------------------------------
  Demo: ToolchainDemo
  Purpose: shared console demo for the FPC, Lazarus and Delphi entry points.
           One script, one host bridge, three toolchains; the output must match.
  Build:  Build\Build-All.ps1, or the commands in README.md.
  ----------------------------------------------------------------------------- }

unit ToolchainDemoCore;

{$IFDEF FPC}
{$MODE DELPHI}
{$ENDIF}
{$H+}

interface

function RunToolchainDemo(const ABackend: string): Integer;

implementation

uses
  SysUtils, Classes, Variants,
  ZS.Core, ZS.PascalScript.Engine;

const
  DefaultScript =
    'unit ToolchainDemoScript;' + #13#10 +
    '' + #13#10 +
    'interface' + #13#10 +
    '' + #13#10 +
    'var' + #13#10 +
    '  DemoSeed: Integer;' + #13#10 +
    '  DemoResult: Integer;' + #13#10 +
    '' + #13#10 +
    'procedure Run;' + #13#10 +
    '' + #13#10 +
    'implementation' + #13#10 +
    '' + #13#10 +
    'procedure Run;' + #13#10 +
    'var' + #13#10 +
    '  i, total: Integer;' + #13#10 +
    'begin' + #13#10 +
    '  total := 0;' + #13#10 +
    '  for i := 1 to 5 do' + #13#10 +
    '    total := total + i;' + #13#10 +
    '  WriteLn(''seed='' + IntToStr(DemoSeed));' + #13#10 +
    '  WriteLn(''sum='' + IntToStr(total));' + #13#10 +
    '  DemoResult := DemoSeed * 2;' + #13#10 +
    'end;' + #13#10 +
    '' + #13#10 +
    'end.';

function ReadAllText(const AFile: string): string;
var
  sl: TStringList;
begin
  sl := TStringList.Create;
  try
    sl.LoadFromFile(AFile);
    Result := sl.Text;
  finally
    sl.Free;
  end;
end;

function ResolveScriptFile: string;
begin
  Result := ExtractFilePath(ParamStr(0)) + 'ToolchainDemo.zps';
  if FileExists(Result) then
      Exit;
  Result := 'ToolchainDemo.zps';
  if not FileExists(Result) then
      Result := '';
end;

function RunToolchainDemo(const ABackend: string): Integer;
var
  engine: TZPascalScriptEngine;
  source, scriptFile: string;
begin
  Result := 0;
  WriteLn('TOOLCHAIN=', ABackend);
  scriptFile := ResolveScriptFile;
  if scriptFile <> '' then
      source := ReadAllText(scriptFile)
  else
      source := DefaultScript;

  engine := TZPascalScriptEngine.Create;
  try
    if not engine.Load(source) then
      begin
        WriteLn('LOAD_ERROR=', engine.LastError);
        Exit(1);
      end;

    { Host -> script: a normal global, not a generated wrapper. }
    engine.SetGlobal('DemoSeed', 21);

    if not engine.Run('Run') then
      begin
        WriteLn('RUN_ERROR=', engine.LastError);
        Exit(2);
      end;

    Write(engine.OutputText);
    { Script -> host: read the global the script assigned. }
    WriteLn('RESULT=', VarToStr(engine.GetGlobal('DemoResult')));
    WriteLn('STATUS=OK');
  finally
    engine.Free;
  end;
end;

end.
