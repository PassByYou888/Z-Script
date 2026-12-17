program ZSynEditDemoSmoke;

{$IFDEF UNIX}
{$DEFINE UseCThreads}
{$ENDIF}

                          
                                                 
                                      

{$APPTYPE CONSOLE}
{$DEFINE FPC_DELPHI_MODE}
{$I ..\src\ZS.Define.inc}

uses
  {$IFDEF UseCThreads}cthreads,{$ENDIF}
  SysUtils, ZS.Core, ZS.PascalStrings, ZS.ListEngine, ZS.PascalScript.Engine,
  Z.PascalScript.ZSynEditDemoHostWrapper;

function BuildScript: TPascalStringList;
begin
  Result := TPascalStringList.Create;
  Result.Add('unit ZSynEditDemoSmokeScript;');
  Result.Add('');
  Result.Add('interface');
  Result.Add('');
  Result.Add('var');
  Result.Add('  H: TDemoHost;');
  Result.Add('');
  Result.Add('procedure Run;');
  Result.Add('');
  Result.Add('implementation');
  Result.Add('');
  Result.Add('procedure Run;');
  Result.Add('begin');
  Result.Add('  H := TDemoHost.Create(5);');
  Result.Add('  WriteLn(''VALUE='' + IntToStr(H.Value));');
  Result.Add('  WriteLn(''ADD='' + IntToStr(H.Add(3, 4)));');
  Result.Add('  H.Value := 9;');
  Result.Add('  H.Name := ''closed-loop'';');
  Result.Add('  WriteLn(''DESC='' + H.Describe);');
  Result.Add('  WriteLn(''TWICE='' + IntToStr(TDemoHost.Twice(6)));');
  Result.Add('  H.Free;');
  Result.Add('end;');
  Result.Add('');
  Result.Add('end.');
end;

var
  e: TZPascalScriptEngine;
  script: TPascalStringList;
  outputText: string;
  ok: Boolean;
begin
  script := BuildScript;
  e := TZPascalScriptEngine.Create;
  try
    e.RegisterHostModule(@RegisterGeneratedHost);
    ok := e.Load(script.AsText);
    if not ok then
      begin
        WriteLn('LOAD_ERROR=', e.LastError);
        Halt(1);
      end;
    ok := e.Run('Run');
    if not ok then
      begin
        WriteLn('RUN_ERROR=', e.LastError);
        Halt(2);
      end;
    outputText := e.OutputText;
    WriteLn('OUTPUT_BEGIN');
    Write(outputText);
    WriteLn('OUTPUT_END');
    if (Pos('VALUE=5', outputText) > 0) and
      (Pos('ADD=7', outputText) > 0) and
      (Pos('DESC=closed-loop=9', outputText) > 0) and
      (Pos('TWICE=12', outputText) > 0) then
        WriteLn('ZSYNEDIT_DEMO_SMOKE_RESULT=True')
    else
        WriteLn('ZSYNEDIT_DEMO_SMOKE_RESULT=False');
  finally
    DisposeObject(script);
    DisposeObject(e);
  end;
end.
