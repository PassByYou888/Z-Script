unit UNumber;
{ Number-theory helpers from classic C exercises: gcd/lcm, modular power,
  prime sieve, integer square root and binary representation. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UStr;

function Gcd(A, B: Integer): Integer;
function Lcm(A, B: Integer): Integer;
function PowMod(Base, Exp, Modulus: Integer): Integer;
function SieveCount(N: Integer): Integer;
function SieveString(N: Integer): string;
function IntSqrt(N: Integer): Integer;
function ToBinary(N: Integer): string;

implementation

function Gcd(A, B: Integer): Integer;
var
  T: Integer;
begin
  if A < 0 then A := 0 - A;
  if B < 0 then B := 0 - B;
  while B <> 0 do
    begin
      T := A mod B;
      A := B;
      B := T;
    end;
  Result := A;
end;

function Lcm(A, B: Integer): Integer;
begin
  if (A = 0) or (B = 0) then
      Result := 0
  else
      Result := (A div Gcd(A, B)) * B;
end;

function PowMod(Base, Exp, Modulus: Integer): Integer;
var
  R, B, E: Integer;
begin
  R := 1;
  B := Base mod Modulus;
  E := Exp;
  while E > 0 do
    begin
      if (E mod 2) = 1 then
          R := (R * B) mod Modulus;
      B := (B * B) mod Modulus;
      E := E div 2;
    end;
  Result := R;
end;

function IsPrime(N: Integer): Boolean;
var
  D: Integer;
begin
  Result := True;
  if N < 2 then
    begin
      Result := False;
      Exit;
    end;
  D := 2;
  while D * D < N + 1 do
    begin
      if (N mod D) = 0 then
        begin
          Result := False;
          Exit;
        end;
      D := D + 1;
    end;
end;

function SieveCount(N: Integer): Integer;
var
  I, C: Integer;
begin
  C := 0;
  for I := 2 to N do
      if IsPrime(I) then
          C := C + 1;
  Result := C;
end;

function SieveString(N: Integer): string;
var
  I: Integer;
  S: string;
begin
  S := '';
  for I := 2 to N do
      if IsPrime(I) then
        begin
          if S <> '' then
              S := S + ' ';
          S := S + IntToStr(I);
        end;
  Result := S;
end;

function IntSqrt(N: Integer): Integer;
var
  X: Integer;
begin
  if N <= 0 then
    begin
      Result := 0;
      Exit;
    end;
  X := 1;
  while (X + 1) * (X + 1) <= N do
      X := X + 1;
  Result := X;
end;

function ToBinary(N: Integer): string;
var
  S, T: string;
  I: Integer;
begin
  if N = 0 then
    begin
      Result := '0';
      Exit;
    end;
  S := '';
  while N > 0 do
    begin
      if (N mod 2) = 1 then
          S := S + '1'
      else
          S := S + '0';
      N := N div 2;
    end;
  T := '';
  for I := Length(S) downto 1 do
      T := T + Copy(S, I, 1);
  Result := T;
end;

end.
