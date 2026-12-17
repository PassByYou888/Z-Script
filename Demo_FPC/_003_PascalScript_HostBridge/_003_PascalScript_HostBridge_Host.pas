unit _003_PascalScript_HostBridge_Host;

{ -----------------------------------------------------------------------------
  Demo 003: host object used from script        (Lazarus / FPC port of
  S:\PascalScript_Demo\_003_PascalScript_HostBridge\_003_PascalScript_HostBridge_Host.pas)

  Purpose : a plain class that the script creates and drives. Every public
            operation reports itself through OnHostTrace so the form can show
            live state without polling.
  Port    : no behaviour change. Only the Delphi dotted unit names in `uses`
            were rewritten (System.SysUtils -> SysUtils, System.Classes ->
            Classes); the class is toolkit free, which is why it ports as is.
  Notes   : - the class must not depend on the UI; the form subscribes to the
              trace event and copies fields into LCL labels;
            - the destructor emits a final trace with AHost = nil semantics:
              the text is "destroy" and the receiver must not read fields.
  ----------------------------------------------------------------------------- }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes;

type
  TCalcHost = class;

  { AHost is nil when the object is already being destroyed; the receiver must
    then only display AText. }
  THostTraceEvent = procedure(AHost: TCalcHost; const AText: string) of object;

  TCalcHost = class
  private
    FName: string;
    FValue: Integer;
    FNote: string;
    FCalls: Integer;
    procedure Trace(const AText: string);
    procedure Set_Value(const AValue: Integer);
    procedure Set_Note(const AValue: string);
  public
    constructor Create(const AName: string);
    destructor Destroy; override;
    function Add(A, B: Integer): Integer;
    function Mul(A, B: Integer): Integer;
    function Describe: string;
    procedure Log(const AText: string);
    property Name: string read FName;
    property Value: Integer read FValue write Set_Value;
    property Note: string read FNote write Set_Note;
    property CallCount: Integer read FCalls;
  end;

var
  { Single subscriber, which is enough for a demo and keeps the host unit free
    of lists and lifetime bookkeeping. }
  OnHostTrace: THostTraceEvent = nil;

implementation

constructor TCalcHost.Create(const AName: string);
begin
  inherited Create;
  FName := AName;
  FValue := 0;
  FNote := '';
  FCalls := 0;
  Trace('created as "' + FName + '"');
end;

destructor TCalcHost.Destroy;
begin
  if Assigned(OnHostTrace) then
      OnHostTrace(nil, 'destroyed "' + FName + '" after ' + IntToStr(FCalls) + ' calls');
  inherited Destroy;
end;

procedure TCalcHost.Trace(const AText: string);
begin
  Inc(FCalls);
  if Assigned(OnHostTrace) then
      OnHostTrace(Self, AText);
end;

function TCalcHost.Add(A, B: Integer): Integer;
begin
  Result := A + B;
  Trace(Format('Add(%d, %d) -> %d', [A, B, Result]));
end;

function TCalcHost.Mul(A, B: Integer): Integer;
begin
  Result := A * B;
  Trace(Format('Mul(%d, %d) -> %d', [A, B, Result]));
end;

function TCalcHost.Describe: string;
begin
  { Trace() increments the counter, so the text reports the post-increment
    value; otherwise the UI would always be one call behind. }
  Result := Format('%s: value=%d note="%s" calls=%d',
    [FName, FValue, FNote, FCalls + 1]);
  Trace('Describe -> ' + Result);
end;

procedure TCalcHost.Log(const AText: string);
begin
  Trace('Log("' + AText + '")');
end;

procedure TCalcHost.Set_Value(const AValue: Integer);
begin
  FValue := AValue;
  { Setters trace too: the UI must react to script writes, not only to method
    calls, otherwise the state panel would lag one call behind. }
  Trace('Value := ' + IntToStr(AValue));
end;

procedure TCalcHost.Set_Note(const AValue: string);
begin
  FNote := AValue;
  Trace('Note := "' + AValue + '"');
end;

end.
