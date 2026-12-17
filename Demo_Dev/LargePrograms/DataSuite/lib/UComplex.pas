unit UComplex;
{ Integer complex numbers. Re and Im are plain integers; division truncates,
  which is acceptable for the demonstration suite. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UMath;

type
  TComplex = record
    Re: Integer;
    Im: Integer;
  end;

function CxMake(Re, Im: Integer): TComplex;
function CxAdd(const A, B: TComplex): TComplex;
function CxSub(const A, B: TComplex): TComplex;
function CxMul(const A, B: TComplex): TComplex;
function CxNeg(const A: TComplex): TComplex;
function CxConjugate(const A: TComplex): TComplex;
function CxAbsSquared(const A: TComplex): Int64;
function CxAbsInt(const A: TComplex): Integer;
function CxEqual(const A, B: TComplex): Boolean;
function CxToString(const A: TComplex): string;
function CxPow(const A: TComplex; N: Integer): TComplex;

implementation

function CxMake(Re, Im: Integer): TComplex;
begin
  Result.Re := Re;
  Result.Im := Im;
end;

function CxAdd(const A, B: TComplex): TComplex;
begin
  Result.Re := A.Re + B.Re;
  Result.Im := A.Im + B.Im;
end;

function CxSub(const A, B: TComplex): TComplex;
begin
  Result.Re := A.Re - B.Re;
  Result.Im := A.Im - B.Im;
end;

function CxMul(const A, B: TComplex): TComplex;
begin
  Result.Re := A.Re * B.Re - A.Im * B.Im;
  Result.Im := A.Re * B.Im + A.Im * B.Re;
end;

function CxNeg(const A: TComplex): TComplex;
begin
  Result.Re := -A.Re;
  Result.Im := -A.Im;
end;

function CxConjugate(const A: TComplex): TComplex;
begin
  Result.Re := A.Re;
  Result.Im := -A.Im;
end;

function CxAbsSquared(const A: TComplex): Int64;
begin
  Result := A.Re * A.Re + A.Im * A.Im;
end;

function CxAbsInt(const A: TComplex): Integer;
begin
  Result := SqrtInt(CxAbsSquared(A));
end;

function CxEqual(const A, B: TComplex): Boolean;
begin
  Result := (A.Re = B.Re) and (A.Im = B.Im);
end;

function CxToString(const A: TComplex): string;
var
  SignText: string;
  ImText: Integer;
begin
  if A.Im < 0 then
    begin
      SignText := ' - ';
      ImText := -A.Im;
    end
  else
    begin
      SignText := ' + ';
      ImText := A.Im;
    end;
  Result := '(' + IntToStr(A.Re) + SignText + IntToStr(ImText) + 'i)';
end;

function CxPow(const A: TComplex; N: Integer): TComplex;
var
  I: Integer;
  Acc: TComplex;
begin
  Acc := CxMake(1, 0);
  for I := 1 to N do
      Acc := CxMul(Acc, A);
  Result := Acc;
end;

end.
