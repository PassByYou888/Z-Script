unit UStats;
{ Descriptive statistics with fixed point results. A Turbo Pascal unit could
  not assume a floating point coprocessor, so means and deviations are scaled
  by 100 and reported as integers. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UVector, USort, UMath;

function StatsSum(const V: TVector; N: Integer): Int64;
function StatsMean100(const V: TVector; N: Integer): Int64;
function StatsMin(const V: TVector; N: Integer): Integer;
function StatsMax(const V: TVector; N: Integer): Integer;
function StatsRange(const V: TVector; N: Integer): Integer;
function StatsVariance100(const V: TVector; N: Integer): Int64;
function StatsStdDev100(const V: TVector; N: Integer): Int64;
function StatsMedian(const V: TVector; N: Integer): Integer;
function StatsMode(const V: TVector; N: Integer): Integer;
function StatsPercentile(const V: TVector; N, Percent: Integer): Integer;
function StatsCorrelation1000(const A, B: TVector; N: Integer): Int64;
function StatsSkewHint(const V: TVector; N: Integer): Integer;
function StatsSummary(const V: TVector; N: Integer): string;

implementation

function StatsSum(const V: TVector; N: Integer): Int64;
var
  I: Integer;
  Acc: Int64;
begin
  Acc := 0;
  for I := 0 to N - 1 do
      Acc := Acc + V[I];
  Result := Acc;
end;

function StatsMean100(const V: TVector; N: Integer): Int64;
begin
  if N <= 0 then
    begin
      Result := 0;
      Exit;
    end;
  Result := (StatsSum(V, N) * 100) div N;
end;

function StatsMin(const V: TVector; N: Integer): Integer;
begin
  Result := VecMin(V, N);
end;

function StatsMax(const V: TVector; N: Integer): Integer;
begin
  Result := VecMax(V, N);
end;

function StatsRange(const V: TVector; N: Integer): Integer;
begin
  Result := VecMax(V, N) - VecMin(V, N);
end;

function StatsVariance100(const V: TVector; N: Integer): Int64;
var
  I: Integer;
  Mean100, SumSq: Int64;
  D: Int64;
begin
  if N <= 0 then
    begin
      Result := 0;
      Exit;
    end;
  Mean100 := StatsMean100(V, N);
  SumSq := 0;
  for I := 0 to N - 1 do
    begin
      D := V[I] * 100 - Mean100;
      SumSq := SumSq + D * D;
    end;
  Result := SumSq div (N * 100);
end;

function StatsStdDev100(const V: TVector; N: Integer): Int64;
begin
  Result := SqrtInt(StatsVariance100(V, N) * 10);
end;

function StatsMedian(const V: TVector; N: Integer): Integer;
var
  Sorted: TVector;
begin
  VecCopy(V, N, Sorted);
  SortInsertion(Sorted, N);
  if N mod 2 = 1 then
      Result := Sorted[N div 2]
  else
      Result := (Sorted[N div 2 - 1] + Sorted[N div 2]) div 2;
end;

function StatsMode(const V: TVector; N: Integer): Integer;
var
  I, J, BestValue, BestCount, Count: Integer;
begin
  BestValue := V[0];
  BestCount := 0;
  for I := 0 to N - 1 do
    begin
      Count := 0;
      for J := 0 to N - 1 do
          if V[J] = V[I] then
              Count := Count + 1;
      if Count > BestCount then
        begin
          BestCount := Count;
          BestValue := V[I];
        end;
    end;
  Result := BestValue;
end;

function StatsPercentile(const V: TVector; N, Percent: Integer): Integer;
var
  Sorted: TVector;
  Index: Integer;
begin
  VecCopy(V, N, Sorted);
  SortInsertion(Sorted, N);
  Index := (N - 1) * Percent div 100;
  Result := Sorted[Index];
end;

function StatsCorrelation1000(const A, B: TVector; N: Integer): Int64;
var
  I: Integer;
  SA, SB, SAA, SBB, SAB, Num, Den: Int64;
begin
  SA := 0;
  SB := 0;
  SAA := 0;
  SBB := 0;
  SAB := 0;
  for I := 0 to N - 1 do
    begin
      SA := SA + A[I];
      SB := SB + B[I];
      SAA := SAA + A[I] * A[I];
      SBB := SBB + B[I] * B[I];
      SAB := SAB + A[I] * B[I];
    end;
  Num := N * SAB - SA * SB;
  Den := (N * SAA - SA * SA) * (N * SBB - SB * SB);
  if Den <= 0 then
    begin
      Result := 0;
      Exit;
    end;
  Result := (Num * 1000) div SqrtInt(Den);
end;

function StatsSkewHint(const V: TVector; N: Integer): Integer;
var
  Mean100, Median100: Int64;
begin
  Mean100 := StatsMean100(V, N);
  Median100 := StatsMedian(V, N) * 100;
  Result := SignOf(Mean100 - Median100);
end;

function StatsSummary(const V: TVector; N: Integer): string;
begin
  Result := 'n=' + IntToStr(N) +
            ' sum=' + IntToStr(StatsSum(V, N)) +
            ' mean*100=' + IntToStr(StatsMean100(V, N)) +
            ' sd*100=' + IntToStr(StatsStdDev100(V, N)) +
            ' min=' + IntToStr(StatsMin(V, N)) +
            ' max=' + IntToStr(StatsMax(V, N));
end;

end.
