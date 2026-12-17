unit UGenClass;
{$I ..\..\..\..\src\ZS.Define.inc}
interface
type
  generic TBox<T> = class
    FValue: T;
    constructor Create(A: T);
    procedure SetValue(A: T);
    function GetValue: T;
  end;
  TIntBox = specialize TBox<Integer>;
implementation
generic constructor TBox<T>.Create(A: T);
begin
  FValue := A;
end;
generic procedure TBox<T>.SetValue(A: T);
begin
  FValue := A;
end;
generic function TBox<T>.GetValue: T;
begin
  Result := FValue;
end;
end.
