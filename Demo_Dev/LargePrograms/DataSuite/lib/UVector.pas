unit UVector;
{ Fixed-size integer vector helpers. Turbo Pascal had no dynamic arrays on the
  stack, so the whole suite uses a 128 slot vector plus an explicit length. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

type
  TVector = array[0..127] of Integer;

procedure VecFillSeq(var V: TVector; N, Start, Step: Integer);
procedure VecFillConst(var V: TVector; N, Value: Integer);
procedure VecCopy(const Src: TVector; N: Integer; var Dst: TVector);
function VecSum(const V: TVector; N: Integer): Int64;
function VecMin(const V: TVector; N: Integer): Integer;
function VecMax(const V: TVector; N: Integer): Integer;
function VecProduct(const V: TVector; N: Integer): Int64;
function VecDot(const A, B: TVector; N: Integer): Int64;
function VecCountIf(const V: TVector; N, Value: Integer): Integer;
function VecCountEven(const V: TVector; N: Integer): Integer;
function VecCountPositive(const V: TVector; N: Integer): Integer;
procedure VecReverse(var V: TVector; N: Integer);
procedure VecScale(var V: TVector; N, Factor: Integer);
procedure VecAddTo(var V: TVector; N, Delta: Integer);
function VecEqual(const A, B: TVector; N: Integer): Boolean;
function VecFind(const V: TVector; N, Value: Integer): Integer;
function VecToString(const V: TVector; N: Integer): string;

implementation

procedure VecFillSeq(var V: TVector; N, Start, Step: Integer);
var
  I: Integer;
begin
  for I := 0 to N - 1 do
      V[I] := Start + I * Step;
end;

procedure VecFillConst(var V: TVector; N, Value: Integer);
var
  I: Integer;
begin
  for I := 0 to N - 1 do
      V[I] := Value;
end;

procedure VecCopy(const Src: TVector; N: Integer; var Dst: TVector);
var
  I: Integer;
begin
  for I := 0 to N - 1 do
      Dst[I] := Src[I];
end;

function VecSum(const V: TVector; N: Integer): Int64;
var
  I: Integer;
  Acc: Int64;
begin
  Acc := 0;
  for I := 0 to N - 1 do
      Acc := Acc + V[I];
  Result := Acc;
end;

function VecMin(const V: TVector; N: Integer): Integer;
var
  I, Best: Integer;
begin
  Best := V[0];
  for I := 1 to N - 1 do
      if V[I] < Best then
          Best := V[I];
  Result := Best;
end;

function VecMax(const V: TVector; N: Integer): Integer;
var
  I, Best: Integer;
begin
  Best := V[0];
  for I := 1 to N - 1 do
      if V[I] > Best then
          Best := V[I];
  Result := Best;
end;

function VecProduct(const V: TVector; N: Integer): Int64;
var
  I: Integer;
  Acc: Int64;
begin
  Acc := 1;
  for I := 0 to N - 1 do
      Acc := Acc * V[I];
  Result := Acc;
end;

function VecDot(const A, B: TVector; N: Integer): Int64;
var
  I: Integer;
  Acc: Int64;
begin
  Acc := 0;
  for I := 0 to N - 1 do
      Acc := Acc + A[I] * B[I];
  Result := Acc;
end;

function VecCountIf(const V: TVector; N, Value: Integer): Integer;
var
  I, Acc: Integer;
begin
  Acc := 0;
  for I := 0 to N - 1 do
      if V[I] = Value then
          Acc := Acc + 1;
  Result := Acc;
end;

function VecCountEven(const V: TVector; N: Integer): Integer;
var
  I, Acc: Integer;
begin
  Acc := 0;
  for I := 0 to N - 1 do
      if V[I] mod 2 = 0 then
          Acc := Acc + 1;
  Result := Acc;
end;

function VecCountPositive(const V: TVector; N: Integer): Integer;
var
  I, Acc: Integer;
begin
  Acc := 0;
  for I := 0 to N - 1 do
      if V[I] > 0 then
          Acc := Acc + 1;
  Result := Acc;
end;

procedure VecReverse(var V: TVector; N: Integer);
var
  I, T: Integer;
begin
  for I := 0 to (N div 2) - 1 do
    begin
      T := V[I];
      V[I] := V[N - 1 - I];
      V[N - 1 - I] := T;
    end;
end;

procedure VecScale(var V: TVector; N, Factor: Integer);
var
  I: Integer;
begin
  for I := 0 to N - 1 do
      V[I] := V[I] * Factor;
end;

procedure VecAddTo(var V: TVector; N, Delta: Integer);
var
  I: Integer;
begin
  for I := 0 to N - 1 do
      V[I] := V[I] + Delta;
end;

function VecEqual(const A, B: TVector; N: Integer): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to N - 1 do
      if A[I] <> B[I] then
          Exit;
  Result := True;
end;

function VecFind(const V: TVector; N, Value: Integer): Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to N - 1 do
      if V[I] = Value then
        begin
          Result := I;
          Exit;
        end;
end;

function VecToString(const V: TVector; N: Integer): string;
var
  I: Integer;
  S: string;
begin
  S := '[';
  for I := 0 to N - 1 do
    begin
      if I > 0 then
          S := S + ' ';
      S := S + IntToStr(V[I]);
    end;
  Result := S + ']';
end;

end.
