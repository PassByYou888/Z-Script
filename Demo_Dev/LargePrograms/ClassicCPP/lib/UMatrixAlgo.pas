unit UMatrixAlgo;
{ 3x3 integer matrix utilities: determinant by cofactor expansion, trace,
  transpose and row-major text. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UStr;

type
  TMat3 = record
    M: array[0..2, 0..2] of Integer;
  end;

procedure MatClear(var A: TMat3);
procedure MatSet(var A; R, C, Value: Integer);
function MatGet(const A: TMat3; R, C: Integer): Integer;
function MatDet(const A: TMat3): Integer;
function MatTrace(const A: TMat3): Integer;
procedure MatTranspose(var A: TMat3);
function MatText(const A: TMat3): string;

implementation

procedure MatClear(var A: TMat3);
var
  R, C: Integer;
begin
  for R := 0 to 2 do
      for C := 0 to 2 do
          A.M[R, C] := 0;
end;

procedure MatSet(var A; R, C, Value: Integer);
begin
  A.M[R, C] := Value;
end;

function MatGet(const A: TMat3; R, C: Integer): Integer;
begin
  Result := A.M[R, C];
end;

function MatDet(const A: TMat3): Integer;
begin
  Result := A.M[0, 0] * (A.M[1, 1] * A.M[2, 2] - A.M[1, 2] * A.M[2, 1])
          - A.M[0, 1] * (A.M[1, 0] * A.M[2, 2] - A.M[1, 2] * A.M[2, 0])
          + A.M[0, 2] * (A.M[1, 0] * A.M[2, 1] - A.M[1, 1] * A.M[2, 0]);
end;

function MatTrace(const A: TMat3): Integer;
begin
  Result := A.M[0, 0] + A.M[1, 1] + A.M[2, 2];
end;

procedure MatTranspose(var A: TMat3);
var
  R, C, T: Integer;
begin
  for R := 0 to 2 do
      for C := R + 1 to 2 do
        begin
          T := A.M[R, C];
          A.M[R, C] := A.M[C, R];
          A.M[C, R] := T;
        end;
end;

function MatText(const A: TMat3): string;
var
  R, C: Integer;
  S, Row: string;
begin
  S := '';
  for R := 0 to 2 do
    begin
      Row := '';
      for C := 0 to 2 do
        begin
          if C > 0 then
              Row := Row + ' ';
          Row := Row + IntToStr(A.M[R, C]);
        end;
      if S <> '' then
          S := S + ' / ';
      S := S + Row;
    end;
  Result := S;
end;

end.
