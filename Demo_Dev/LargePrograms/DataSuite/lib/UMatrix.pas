unit UMatrix;
{ Flat row-major integer matrices, maximum 8x8. Keeping one flat array instead
  of a two dimensional dynamic array matches how TP units passed matrices to
  procedures and keeps the argument list simple. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

type
  TMatrix = array[0..63] of Integer;

procedure MatZero(var M: TMatrix; Rows, Cols: Integer);
procedure MatIdentity(var M: TMatrix; N: Integer);
procedure MatFillSeq(var M: TMatrix; Rows, Cols: Integer);
procedure MatCopy(const Src: TMatrix; Rows, Cols: Integer; var Dst: TMatrix);
function MatGet(const M: TMatrix; Rows, Cols, R, C: Integer): Integer;
procedure MatSet(var M: TMatrix; Rows, Cols, R, C, Value: Integer);
function MatAdd(const A, B: TMatrix; Rows, Cols: Integer; var C: TMatrix): Boolean;
function MatMul(const A, B: TMatrix; N, P, Q: Integer; var C: TMatrix): Boolean;
function MatTrace(const M: TMatrix; N: Integer): Int64;
procedure MatTranspose(const M: TMatrix; Rows, Cols: Integer; var T: TMatrix);
function MatSum(const M: TMatrix; Rows, Cols: Integer): Int64;
function MatMax(const M: TMatrix; Rows, Cols: Integer): Integer;
function MatDeterminant3(const M: TMatrix): Int64;
function MatToString(const M: TMatrix; Rows, Cols: Integer): string;
function MatIsSymmetric(const M: TMatrix; N: Integer): Boolean;

implementation

function IndexOf(Rows, Cols, R, C: Integer): Integer;
begin
  Result := R * Cols + C;
end;

procedure MatZero(var M: TMatrix; Rows, Cols: Integer);
var
  I: Integer;
begin
  for I := 0 to Rows * Cols - 1 do
      M[I] := 0;
end;

procedure MatIdentity(var M: TMatrix; N: Integer);
var
  R, C: Integer;
begin
  MatZero(M, N, N);
  for R := 0 to N - 1 do
      M[IndexOf(N, N, R, R)] := 1;
end;

procedure MatFillSeq(var M: TMatrix; Rows, Cols: Integer);
var
  R, C: Integer;
begin
  for R := 0 to Rows - 1 do
      for C := 0 to Cols - 1 do
          M[IndexOf(Rows, Cols, R, C)] := R * Cols + C + 1;
end;

procedure MatCopy(const Src: TMatrix; Rows, Cols: Integer; var Dst: TMatrix);
var
  I: Integer;
begin
  for I := 0 to Rows * Cols - 1 do
      Dst[I] := Src[I];
end;

function MatGet(const M: TMatrix; Rows, Cols, R, C: Integer): Integer;
begin
  Result := M[IndexOf(Rows, Cols, R, C)];
end;

procedure MatSet(var M: TMatrix; Rows, Cols, R, C, Value: Integer);
begin
  M[IndexOf(Rows, Cols, R, C)] := Value;
end;

function MatAdd(const A, B: TMatrix; Rows, Cols: Integer; var C: TMatrix): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 0 to Rows * Cols - 1 do
      C[I] := A[I] + B[I];
end;

function MatMul(const A, B: TMatrix; N, P, Q: Integer; var C: TMatrix): Boolean;
var
  R, Col, K: Integer;
  Acc: Int64;
begin
  Result := True;
  for R := 0 to N - 1 do
      for Col := 0 to Q - 1 do
        begin
          Acc := 0;
          for K := 0 to P - 1 do
              Acc := Acc + A[IndexOf(N, P, R, K)] * B[IndexOf(P, Q, K, Col)];
          C[IndexOf(N, Q, R, Col)] := Acc;
        end;
end;

function MatTrace(const M: TMatrix; N: Integer): Int64;
var
  I: Integer;
  Acc: Int64;
begin
  Acc := 0;
  for I := 0 to N - 1 do
      Acc := Acc + M[IndexOf(N, N, I, I)];
  Result := Acc;
end;

procedure MatTranspose(const M: TMatrix; Rows, Cols: Integer; var T: TMatrix);
var
  R, C: Integer;
begin
  for R := 0 to Rows - 1 do
      for C := 0 to Cols - 1 do
          T[IndexOf(Cols, Rows, C, R)] := M[IndexOf(Rows, Cols, R, C)];
end;

function MatSum(const M: TMatrix; Rows, Cols: Integer): Int64;
var
  I: Integer;
  Acc: Int64;
begin
  Acc := 0;
  for I := 0 to Rows * Cols - 1 do
      Acc := Acc + M[I];
  Result := Acc;
end;

function MatMax(const M: TMatrix; Rows, Cols: Integer): Integer;
var
  I, Best: Integer;
begin
  Best := M[0];
  for I := 1 to Rows * Cols - 1 do
      if M[I] > Best then
          Best := M[I];
  Result := Best;
end;

function MatDeterminant3(const M: TMatrix): Int64;
var
  A, B, C, D, E, F, G, H, I: Int64;
begin
  A := M[0]; B := M[1]; C := M[2];
  D := M[3]; E := M[4]; F := M[5];
  G := M[6]; H := M[7]; I := M[8];
  Result := A * (E * I - F * H) -
            B * (D * I - F * G) +
            C * (D * H - E * G);
end;

function MatToString(const M: TMatrix; Rows, Cols: Integer): string;
var
  R, C: Integer;
  S: string;
begin
  S := '';
  for R := 0 to Rows - 1 do
    begin
      if R > 0 then
          S := S + ' / ';
      for C := 0 to Cols - 1 do
        begin
          if C > 0 then
              S := S + ' ';
          S := S + IntToStr(M[IndexOf(Rows, Cols, R, C)]);
        end;
    end;
  Result := S;
end;

function MatIsSymmetric(const M: TMatrix; N: Integer): Boolean;
var
  R, C: Integer;
begin
  Result := False;
  for R := 0 to N - 1 do
      for C := 0 to N - 1 do
          if M[IndexOf(N, N, R, C)] <> M[IndexOf(N, N, C, R)] then
              Exit;
  Result := True;
end;

end.
