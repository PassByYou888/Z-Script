unit URegress;
{ Least squares line fit using integer arithmetic. Coefficients are scaled by
  1000 so the caller can print them without a floating point formatter. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UVector;

function RegSlope1000(const X, Y: TVector; N: Integer): Int64;
function RegIntercept1000(const X, Y: TVector; N: Integer): Int64;
function RegRSquared1000(const X, Y: TVector; N: Integer): Int64;
function RegPredict1000(const X, Y: TVector; N, XValue: Integer): Int64;
function RegResidualSum(const X, Y: TVector; N: Integer): Int64;
function RegDescribe(const X, Y: TVector; N: Integer): string;

implementation

function SumX(const X: TVector; N: Integer): Int64;
var
  I: Integer;
  Acc: Int64;
begin
  Acc := 0;
  for I := 0 to N - 1 do
      Acc := Acc + X[I];
  Result := Acc;
end;

function SumY(const Y: TVector; N: Integer): Int64;
var
  I: Integer;
  Acc: Int64;
begin
  Acc := 0;
  for I := 0 to N - 1 do
      Acc := Acc + Y[I];
  Result := Acc;
end;

function SumXX(const X: TVector; N: Integer): Int64;
var
  I: Integer;
  Acc: Int64;
begin
  Acc := 0;
  for I := 0 to N - 1 do
      Acc := Acc + X[I] * X[I];
  Result := Acc;
end;

function SumXY(const X, Y: TVector; N: Integer): Int64;
var
  I: Integer;
  Acc: Int64;
begin
  Acc := 0;
  for I := 0 to N - 1 do
      Acc := Acc + X[I] * Y[I];
  Result := Acc;
end;

function RegSlope1000(const X, Y: TVector; N: Integer): Int64;
var
  SX, SY, SXX, SXY, Num, Den: Int64;
begin
  SX := SumX(X, N);
  SY := SumY(Y, N);
  SXX := SumXX(X, N);
  SXY := SumXY(X, Y, N);
  Num := N * SXY - SX * SY;
  Den := N * SXX - SX * SX;
  if Den = 0 then
    begin
      Result := 0;
      Exit;
    end;
  Result := (Num * 1000) div Den;
end;

function RegIntercept1000(const X, Y: TVector; N: Integer): Int64;
var
  SX, SY, Slope: Int64;
begin
  SX := SumX(X, N);
  SY := SumY(Y, N);
  Slope := RegSlope1000(X, Y, N);
  Result := ((SY * 1000 - Slope * SX) div N);
end;

function RegRSquared1000(const X, Y: TVector; N: Integer): Int64;
var
  Slope, Intercept: Int64;
  I: Integer;
  Pred, Err, Total, MeanY: Int64;
  SSRes, SSTot: Int64;
begin
  Slope := RegSlope1000(X, Y, N);
  Intercept := RegIntercept1000(X, Y, N);
  MeanY := (SumY(Y, N) * 1000) div N;
  SSRes := 0;
  SSTot := 0;
  for I := 0 to N - 1 do
    begin
      Pred := (Slope * X[I]) + Intercept;
      Err := Y[I] * 1000 - Pred;
      SSRes := SSRes + Err * Err;
      Total := Y[I] * 1000 - MeanY;
      SSTot := SSTot + Total * Total;
    end;
  if SSTot = 0 then
    begin
      Result := 1000;
      Exit;
    end;
  Result := 1000 - (SSRes * 1000) div SSTot;
end;

function RegPredict1000(const X, Y: TVector; N, XValue: Integer): Int64;
begin
  Result := RegSlope1000(X, Y, N) * XValue + RegIntercept1000(X, Y, N);
end;

function RegResidualSum(const X, Y: TVector; N: Integer): Int64;
var
  Slope, Intercept, I, Pred, Err: Int64;
begin
  Slope := RegSlope1000(X, Y, N);
  Intercept := RegIntercept1000(X, Y, N);
  Result := 0;
  for I := 0 to N - 1 do
    begin
      Pred := (Slope * X[I]) + Intercept;
      Err := Y[I] * 1000 - Pred;
      if Err < 0 then
          Err := -Err;
      Result := Result + Err;
    end;
end;

function RegDescribe(const X, Y: TVector; N: Integer): string;
begin
  Result := 'slope*1000=' + IntToStr(RegSlope1000(X, Y, N)) +
            ' intercept*1000=' + IntToStr(RegIntercept1000(X, Y, N)) +
            ' r2*1000=' + IntToStr(RegRSquared1000(X, Y, N)) +
            ' absres=' + IntToStr(RegResidualSum(X, Y, N));
end;

end.
