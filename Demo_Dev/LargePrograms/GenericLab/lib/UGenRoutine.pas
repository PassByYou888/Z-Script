unit UGenRoutine;

{ Library-level generic routines. The driver calls these directly, which
  exercises the cross-unit routine registry and caller-side cloning. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

generic function CrossSquare<T>(A: T): T;
generic function CrossSum<T>(A, B: T): T;
generic procedure CrossSwap<T>(var A, B: T);

implementation

generic function CrossSquare<T>(A: T): T;
begin
  Result := A * A;
end;

generic function CrossSum<T>(A, B: T): T;
begin
  Result := A + B;
end;

generic procedure CrossSwap<T>(var A, B: T);
var
  Tmp: T;
begin
  Tmp := A;
  A := B;
  B := Tmp;
end;

end.
