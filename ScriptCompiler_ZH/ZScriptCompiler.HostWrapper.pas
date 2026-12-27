unit ZScriptCompiler.HostWrapper;

{$DEFINE FPC_DELPHI_MODE}
{$I ..\src\ZS.Define.inc}

interface

uses SysUtils, ZS.Core, ZS.PascalStrings, ZS.PascalScript.Native, ZScriptCompiler.Host;

type
  TGeneratedHost = class
  public
    function Gen_TDemoHost_Create_1(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
    function Gen_TDemoHost_Add_2(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
    function Gen_TDemoHost_Describe_3(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
    function Gen_TDemoHost_Twice_4(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
    function Gen_TDemoHost_Get_Value_5(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
    function Gen_TDemoHost_Set_Value_6(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
    function Gen_TDemoHost_Get_Name_7(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
    function Gen_TDemoHost_Set_Name_8(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
  end;

procedure RegisterGeneratedHost(ARegistry: TZPSHostRegistry);

implementation

var
  FHost: TGeneratedHost;

function TGeneratedHost.Gen_TDemoHost_Create_1(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
begin
  Result := ZPSObj(ZScriptCompiler.Host.TDemoHost.Create(Integer(AArgs[0].IntValue)));
end;

function TGeneratedHost.Gen_TDemoHost_Add_2(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
begin
  Result := ZPSInt(ZScriptCompiler.Host.TDemoHost(AInstance).Add(Integer(AArgs[0].IntValue), Integer(AArgs[1].IntValue)));
end;

function TGeneratedHost.Gen_TDemoHost_Describe_3(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
begin
  Result := ZPSStr(ZScriptCompiler.Host.TDemoHost(AInstance).Describe());
end;

function TGeneratedHost.Gen_TDemoHost_Twice_4(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
begin
  Result := ZPSInt(ZScriptCompiler.Host.TDemoHost.Twice(Integer(AArgs[0].IntValue)));
end;

function TGeneratedHost.Gen_TDemoHost_Get_Value_5(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
begin
  Result := ZPSInt(ZScriptCompiler.Host.TDemoHost(AInstance).Value);
end;

function TGeneratedHost.Gen_TDemoHost_Set_Value_6(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
begin
  ZScriptCompiler.Host.TDemoHost(AInstance).Value := Integer(AArgs[0].IntValue);
  Result := ZPSVoid;
end;

function TGeneratedHost.Gen_TDemoHost_Get_Name_7(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
begin
  Result := ZPSStr(ZScriptCompiler.Host.TDemoHost(AInstance).Name);
end;

function TGeneratedHost.Gen_TDemoHost_Set_Name_8(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
begin
  ZScriptCompiler.Host.TDemoHost(AInstance).Name := AArgs[0].StrValue;
  Result := ZPSVoid;
end;

procedure RegisterGeneratedHost(ARegistry: TZPSHostRegistry);
var
  info: TZPSHostClassInfo;
begin
  if FHost = nil then
      FHost := TGeneratedHost.Create;
  info := ARegistry.AddClass('TDemoHost', 'TObject', ZScriptCompiler.Host.TDemoHost);
  info.AddMethodSimple('Create', [zvInteger], zvObject, FHost.Gen_TDemoHost_Create_1, True, False);
  info.AddMethodSimple('Add', [zvInteger, zvInteger], zvInteger, FHost.Gen_TDemoHost_Add_2, False, False);
  info.AddMethodSimple('Describe', [], zvString, FHost.Gen_TDemoHost_Describe_3, False, False);
  info.AddMethodSimple('Twice', [zvInteger], zvInteger, FHost.Gen_TDemoHost_Twice_4, False, True);
  info.AddProperty('Value', zvInteger, False, FHost.Gen_TDemoHost_Get_Value_5, FHost.Gen_TDemoHost_Set_Value_6);
  info.AddProperty('Name', zvString, False, FHost.Gen_TDemoHost_Get_Name_7, FHost.Gen_TDemoHost_Set_Name_8);
end;

initialization
  ZPSRegisterHostModule(@RegisterGeneratedHost);

finalization
  ZPSUnregisterHostModule(@RegisterGeneratedHost);
  if FHost <> nil then
      FreeAndNil(FHost);

end.
