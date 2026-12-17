unit UBigNum;
{ Arbitrary precision unsigned integers stored as decimal strings. The unit is
  deliberately string based: no pointers, no heap records, only the operations
  a TP programmer would have written for a bignum demo. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

function BigNormalize(const S: string): string;
function BigCompare(const A, B: string): Integer;
function BigAdd(const A, B: string): string;
function BigSub(const A, B: string): string;
function BigMulSmall(const A: string; Digit: Integer): string;
function BigMul(const A, B: string): string;
function BigPowSmall(Base, Exp: Integer): string;
function BigFactorial(N: Integer): string;
function BigPow2(N: Integer): string;
function BigDigitSum(const S: string): Integer;
function BigModSmall(const S: string; Modulus: Integer): Integer;
function BigReverse(const S: string): string;

implementation

function DigitValue(Ch: string): Integer;
begin
  Result := Pos(Ch, '0123456789') - 1;
end;

function DigitChar(Value: Integer): string;
begin
  Result := Copy('0123456789', Value + 1, 1);
end;

function BigNormalize(const S: string): string;
var
  I: Integer;
begin
  I := 1;
  while (I < Length(S)) and (Copy(S, I, 1) = '0') do
      I := I + 1;
  Result := Copy(S, I, Length(S) - I + 1);
  if Result = '' then
      Result := '0';
end;

function BigCompare(const A, B: string): Integer;
var
  L, R: string;
  I: Integer;
begin
  L := BigNormalize(A);
  R := BigNormalize(B);
  if Length(L) < Length(R) then
    begin
      Result := -1;
      Exit;
    end;
  if Length(L) > Length(R) then
    begin
      Result := 1;
      Exit;
    end;
  for I := 1 to Length(L) do
      if Copy(L, I, 1) < Copy(R, I, 1) then
        begin
          Result := -1;
          Exit;
        end
      else if Copy(L, I, 1) > Copy(R, I, 1) then
        begin
          Result := 1;
          Exit;
        end;
  Result := 0;
end;

function BigAdd(const A, B: string): string;
var
  I, J, Carry, Sum: Integer;
  DigitA, DigitB: Integer;
begin
  Result := '';
  I := Length(A);
  J := Length(B);
  Carry := 0;
  while (I >= 1) or (J >= 1) or (Carry > 0) do
    begin
      if I >= 1 then
          DigitA := DigitValue(Copy(A, I, 1))
      else
          DigitA := 0;
      if J >= 1 then
          DigitB := DigitValue(Copy(B, J, 1))
      else
          DigitB := 0;
      Sum := DigitA + DigitB + Carry;
      Result := DigitChar(Sum mod 10) + Result;
      Carry := Sum div 10;
      I := I - 1;
      J := J - 1;
    end;
  Result := BigNormalize(Result);
end;

function BigSub(const A, B: string): string;
var
  I, J, Borrow, Diff: Integer;
  DigitA, DigitB: Integer;
begin
  Result := '';
  I := Length(A);
  J := Length(B);
  Borrow := 0;
  while I >= 1 do
    begin
      DigitA := DigitValue(Copy(A, I, 1)) - Borrow;
      if J >= 1 then
          DigitB := DigitValue(Copy(B, J, 1))
      else
          DigitB := 0;
      if DigitA < DigitB then
        begin
          DigitA := DigitA + 10;
          Borrow := 1;
        end
      else
          Borrow := 0;
      Diff := DigitA - DigitB;
      Result := DigitChar(Diff) + Result;
      I := I - 1;
      J := J - 1;
    end;
  Result := BigNormalize(Result);
end;

function BigMulSmall(const A: string; Digit: Integer): string;
var
  I, Carry, Product: Integer;
begin
  Result := '';
  if Digit = 0 then
    begin
      Result := '0';
      Exit;
    end;
  Carry := 0;
  for I := Length(A) downto 1 do
    begin
      Product := DigitValue(Copy(A, I, 1)) * Digit + Carry;
      Result := DigitChar(Product mod 10) + Result;
      Carry := Product div 10;
    end;
  while Carry > 0 do
    begin
      Result := DigitChar(Carry mod 10) + Result;
      Carry := Carry div 10;
    end;
  Result := BigNormalize(Result);
end;

function BigMul(const A, B: string): string;
var
  I, J, Sum, Carry: Integer;
  Digits: array[0..255] of Integer;
begin
  if (A = '0') or (B = '0') then
    begin
      Result := '0';
      Exit;
    end;
  for I := 0 to 255 do
      Digits[I] := 0;
  for I := Length(A) downto 1 do
      for J := Length(B) downto 1 do
        begin
          Sum := DigitValue(Copy(A, I, 1)) * DigitValue(Copy(B, J, 1));
          Digits[Length(A) - I + Length(B) - J] :=
            Digits[Length(A) - I + Length(B) - J] + Sum;
        end;
  Carry := 0;
  for I := 0 to 255 do
    begin
      Sum := Digits[I] + Carry;
      Digits[I] := Sum mod 10;
      Carry := Sum div 10;
    end;
  Result := '';
  for I := 255 downto 0 do
      if (Digits[I] <> 0) or (Result <> '') then
          Result := Result + DigitChar(Digits[I]);
  if Result = '' then
      Result := '0';
end;

function BigPowSmall(Base, Exp: Integer): string;
var
  I: Integer;
begin
  Result := '1';
  for I := 1 to Exp do
      Result := BigMulSmall(Result, Base);
end;

function BigFactorial(N: Integer): string;
var
  I: Integer;
begin
  Result := '1';
  for I := 2 to N do
      Result := BigMulSmall(Result, I);
end;

function BigPow2(N: Integer): string;
begin
  Result := BigPowSmall(2, N);
end;

function BigDigitSum(const S: string): Integer;
var
  I, Acc: Integer;
begin
  Acc := 0;
  for I := 1 to Length(S) do
      Acc := Acc + DigitValue(Copy(S, I, 1));
  Result := Acc;
end;

function BigModSmall(const S: string; Modulus: Integer): Integer;
var
  I, Rem: Integer;
begin
  Rem := 0;
  for I := 1 to Length(S) do
      Rem := (Rem * 10 + DigitValue(Copy(S, I, 1))) mod Modulus;
  Result := Rem;
end;

function BigReverse(const S: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := Length(S) downto 1 do
      Result := Result + Copy(S, I, 1);
end;

end.
