unit ZSynEditDemoHost;

{$DEFINE FPC_DELPHI_MODE}
{$I ..\src\ZS.Define.inc}

interface

type
                     
                                                                              
  TDemoHost = class
  private
    FValue: Integer;
    FName: string;
    function GetValue: Integer;
    procedure SetValue(AValue: Integer);
  public
    constructor Create(AValue: Integer);
    function Add(A, B: Integer): Integer;
    function Describe: string;
    class function Twice(AValue: Integer): Integer;
    property Value: Integer read GetValue write SetValue;
    property Name: string read FName write FName;
  end;

implementation

uses SysUtils;

constructor TDemoHost.Create(AValue: Integer);
begin
  inherited Create;
  FValue := AValue;
  FName := 'demo';
end;

function TDemoHost.Add(A, B: Integer): Integer;
begin
  Result := A + B;
end;

function TDemoHost.Describe: string;
begin
  Result := FName + '=' + IntToStr(FValue);
end;

function TDemoHost.GetValue: Integer;
begin
  Result := FValue;
end;

procedure TDemoHost.SetValue(AValue: Integer);
begin
  FValue := AValue;
end;

class function TDemoHost.Twice(AValue: Integer): Integer;
begin
  Result := AValue * 2;
end;

end.
