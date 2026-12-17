unit UMath;
{ Integer arithmetic helpers in the flavour of a Turbo Pascal toolbox unit:
  no classes, no host calls, only functions over scalar arguments. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

function AbsInt(Value: Integer): Integer;
function MinInt(A, B: Integer): Integer;
function MaxInt(A, B: Integer): Integer;
function SignOf(Value: Integer): Integer;
function Gcd(A, B: Integer): Integer;
function Lcm(A, B: Integer): Integer;
function IsPrime(Value: Integer): Boolean;
function SqrtInt(Value: Integer): Integer;
function PowInt(Base, Exp: Integer): Int64;
function PowMod(Base, Exp, Modulus: Integer): Integer;
function Factorial(N: Integer): Int64;
function Fibonacci(N: Integer): Int64;
function DigitSum(Value: Int64): Integer;
function DigitCount(Value: Int64): Integer;
function ReverseInt(Value: Int64): Int64;
function IsPalindromeInt(Value: Int64): Boolean;
function TriangleNumber(N: Integer): Int64;
function Binomial(N, K: Integer): Int64;

implementation

function AbsInt(Value: Integer): Integer;
begin
  if Value < 0 then
      Result := -Value
  else
      Result := Value;
end;

function MinInt(A, B: Integer): Integer;
begin
  if A < B then
      Result := A
  else
      Result := B;
end;

function MaxInt(A, B: Integer): Integer;
begin
  if A > B then
      Result := A
  else
      Result := B;
end;

function SignOf(Value: Integer): Integer;
begin
  if Value < 0 then
      Result := -1
  else if Value > 0 then
      Result := 1
  else
      Result := 0;
end;

function Gcd(A, B: Integer): Integer;
var
  X, Y, T: Integer;
begin
  X := AbsInt(A);
  Y := AbsInt(B);
  while Y <> 0 do
    begin
      T := X mod Y;
      X := Y;
      Y := T;
    end;
  Result := X;
end;

function Lcm(A, B: Integer): Integer;
var
  G: Integer;
begin
  G := Gcd(A, B);
  if G = 0 then
      Result := 0
  else
      Result := AbsInt(A div G) * AbsInt(B);
end;

function IsPrime(Value: Integer): Boolean;
var
  I: Integer;
  Stop: Integer;
begin
  Result := False;
  if Value < 2 then
      Exit;
  if Value = 2 then
    begin
      Result := True;
      Exit;
    end;
  if Value mod 2 = 0 then
      Exit;
  I := 3;
  Stop := SqrtInt(Value);
  while I <= Stop do
    begin
      if Value mod I = 0 then
          Exit;
      I := I + 2;
    end;
  Result := True;
end;

function SqrtInt(Value: Integer): Integer;
var
  X, Y: Integer;
begin
  if Value <= 0 then
    begin
      Result := 0;
      Exit;
    end;
  X := Value;
  Y := (X + 1) div 2;
  while Y < X do
    begin
      X := Y;
      Y := (X + Value div X) div 2;
    end;
  Result := X;
end;

function PowInt(Base, Exp: Integer): Int64;
var
  I: Integer;
  Acc: Int64;
begin
  Acc := 1;
  for I := 1 to Exp do
      Acc := Acc * Base;
  Result := Acc;
end;

function PowMod(Base, Exp, Modulus: Integer): Integer;
var
  Acc: Int64;
  B: Int64;
  E: Integer;
  M: Int64;
begin
  if Modulus <= 0 then
    begin
      Result := 0;
      Exit;
    end;
  Acc := 1;
  B := Base mod Modulus;
  if B < 0 then
      B := B + Modulus;
  E := Exp;
  M := Modulus;
  while E > 0 do
    begin
      if E mod 2 = 1 then
          Acc := (Acc * B) mod M;
      B := (B * B) mod M;
      E := E div 2;
    end;
  Result := Acc;
end;

function Factorial(N: Integer): Int64;
var
  I: Integer;
  Acc: Int64;
begin
  Acc := 1;
  if N > 0 then
    for I := 2 to N do
        Acc := Acc * I;
  Result := Acc;
end;

function Fibonacci(N: Integer): Int64;
var
  I: Integer;
  A, B, T: Int64;
begin
  if N <= 0 then
    begin
      Result := 0;
      Exit;
    end;
  A := 0;
  B := 1;
  for I := 2 to N do
    begin
      T := A + B;
      A := B;
      B := T;
    end;
  Result := B;
end;

function DigitSum(Value: Int64): Integer;
var
  N: Int64;
  Acc: Integer;
begin
  N := Value;
  if N < 0 then
      N := -N;
  Acc := 0;
  while N > 0 do
    begin
      Acc := Acc + Integer(N mod 10);
      N := N div 10;
    end;
  Result := Acc;
end;

function DigitCount(Value: Int64): Integer;
var
  N: Int64;
  Acc: Integer;
begin
  N := Value;
  if N < 0 then
      N := -N;
  Acc := 1;
  while N >= 10 do
    begin
      N := N div 10;
      Acc := Acc + 1;
    end;
  Result := Acc;
end;

function ReverseInt(Value: Int64): Int64;
var
  N: Int64;
  Acc: Int64;
  Digit: Int64;
begin
  N := Value;
  if N < 0 then
      N := -N;
  Acc := 0;
  while N > 0 do
    begin
      Digit := N mod 10;
      Acc := Acc * 10 + Digit;
      N := N div 10;
    end;
  if Value < 0 then
      Result := -Acc
  else
      Result := Acc;
end;

function IsPalindromeInt(Value: Int64): Boolean;
begin
  Result := Value = ReverseInt(Value);
end;

function TriangleNumber(N: Integer): Int64;
var
  I: Integer;
  Acc: Int64;
begin
  Acc := 0;
  for I := 1 to N do
      Acc := Acc + I;
  Result := Acc;
end;

function Binomial(N, K: Integer): Int64;
var
  I: Integer;
  Acc: Int64;
  KK: Integer;
begin
  if (K < 0) or (K > N) then
    begin
      Result := 0;
      Exit;
    end;
  KK := K;
  if KK > N - K then
      KK := N - K;
  Acc := 1;
  for I := 1 to KK do
      Acc := Acc * (N - KK + I) div I;
  Result := Acc;
end;

end.
