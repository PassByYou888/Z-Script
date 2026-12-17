unit _003_PascalScript_HostBridge_Wrapper;

{ -----------------------------------------------------------------------------
  Demo 003: hand written equivalent of a ShimGen generated unit.
  Purpose : expose TCalcHost to the script ABI. Every method is a thin
            marshalling shell around the real class, exactly like the units
            produced by the wrapper generator.
  Port    : Delphi dotted units rewritten; every handler is passed as
            @FGen.Gen_Xxx, because under FPC an unadorned method name in an
            argument list is read as a call.
  Notes   : - the unit registers itself through ZPSRegisterHostModule, so a
              host only has to call engine.RegisterHostModule(@Register_Calc_Host)
              once;
            - keep marshalling dumb: conversions only, no business logic.
  ----------------------------------------------------------------------------- }

{$mode objfpc}{$H+}

interface

uses
  SysUtils,
  ZS.Core, ZS.PascalStrings,
  ZS.PascalScript.Native,
  _003_PascalScript_HostBridge_Host;

type
  TCalcHost_Gen = class
  public
    function Gen_Create(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
    function Gen_Add(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
    function Gen_Mul(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
    function Gen_Describe(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
    function Gen_Log(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
    function Gen_Get_Value(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
    function Gen_Set_Value(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
    function Gen_Get_Note(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
    function Gen_Set_Note(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
    function Gen_Get_CallCount(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
    function Gen_Get_Name(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
  end;

procedure Register_Calc_Host(ARegistry: TZPSHostRegistry);

implementation

var
  FGen: TCalcHost_Gen;

function TCalcHost_Gen.Gen_Create(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
begin
  Result := ZPSObj(TCalcHost.Create(AArgs[0].StrValue));
end;

function TCalcHost_Gen.Gen_Add(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
begin
  Result := ZPSInt(TCalcHost(AInstance).Add(AArgs[0].IntValue, AArgs[1].IntValue));
end;

function TCalcHost_Gen.Gen_Mul(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
begin
  Result := ZPSInt(TCalcHost(AInstance).Mul(AArgs[0].IntValue, AArgs[1].IntValue));
end;

function TCalcHost_Gen.Gen_Describe(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
begin
  Result := ZPSStr(TCalcHost(AInstance).Describe);
end;

function TCalcHost_Gen.Gen_Log(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
begin
  TCalcHost(AInstance).Log(AArgs[0].StrValue);
  Result := ZPSVoid;
end;

function TCalcHost_Gen.Gen_Get_Value(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
begin
  Result := ZPSInt(TCalcHost(AInstance).Value);
end;

function TCalcHost_Gen.Gen_Set_Value(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
begin
  TCalcHost(AInstance).Value := AArgs[0].IntValue;
  Result := ZPSVoid;
end;

function TCalcHost_Gen.Gen_Get_Note(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
begin
  Result := ZPSStr(TCalcHost(AInstance).Note);
end;

function TCalcHost_Gen.Gen_Set_Note(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
begin
  TCalcHost(AInstance).Note := AArgs[0].StrValue;
  Result := ZPSVoid;
end;

function TCalcHost_Gen.Gen_Get_CallCount(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
begin
  Result := ZPSInt(TCalcHost(AInstance).CallCount);
end;

function TCalcHost_Gen.Gen_Get_Name(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
begin
  Result := ZPSStr(TCalcHost(AInstance).Name);
end;

procedure Register_Calc_Host(ARegistry: TZPSHostRegistry);
var
  info: TZPSHostClassInfo;
begin
  if FGen = nil then
      FGen := TCalcHost_Gen.Create;
  info := ARegistry.AddClass('TCalcHost', 'TObject', TCalcHost);
  info.AddMethodSimple('Create', [zvString], zvObject, @FGen.Gen_Create, True, False);
  info.AddMethodSimple('Add', [zvInteger, zvInteger], zvInteger, @FGen.Gen_Add, False, False);
  info.AddMethodSimple('Mul', [zvInteger, zvInteger], zvInteger, @FGen.Gen_Mul, False, False);
  info.AddMethodSimple('Describe', [], zvString, @FGen.Gen_Describe, False, False);
  info.AddMethodSimple('Log', [zvString], zvVoid, @FGen.Gen_Log, False, False);
  info.AddProperty('Value', zvInteger, False, @FGen.Gen_Get_Value, @FGen.Gen_Set_Value);
  info.AddProperty('Note', zvString, False, @FGen.Gen_Get_Note, @FGen.Gen_Set_Note);
  info.AddProperty('CallCount', zvInteger, False, @FGen.Gen_Get_CallCount, nil);
  info.AddProperty('Name', zvString, False, @FGen.Gen_Get_Name, nil);
end;

initialization
  ZPSRegisterHostModule(@Register_Calc_Host);

finalization
  ZPSUnregisterHostModule(@Register_Calc_Host);
  FreeAndNil(FGen);

end.
