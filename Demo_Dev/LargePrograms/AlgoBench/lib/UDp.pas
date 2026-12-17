unit UDp;
{ Dynamic-programming classics: 0/1 knapsack, longest increasing subsequence,
  coin change with unlimited coins, and matrix-chain multiplication cost. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UTypes;

function Knapsack(const Weights, Values: TIntArray; N, Capacity: Integer): Integer;
function LisLength(const A: TIntArray; N: Integer): Integer;
function CoinChange(const Coins: TIntArray; N, Amount: Integer): Integer;
function MatrixChain(const Dims: TIntArray; N: Integer): Integer;

implementation

function Knapsack(const Weights, Values: TIntArray; N, Capacity: Integer): Integer;
var
  Dp: array[0..127] of Integer;
  I, W: Integer;
begin
  for W := 0 to Capacity do
      Dp[W] := 0;
  for I := 0 to N - 1 do
    begin
      W := Capacity;
      while W >= Weights[I] do
        begin
          if Dp[W - Weights[I]] + Values[I] > Dp[W] then
              Dp[W] := Dp[W - Weights[I]] + Values[I];
          W := W - 1;
        end;
    end;
  Result := Dp[Capacity];
end;

function LisLength(const A: TIntArray; N: Integer): Integer;
var
  Best: array[0..127] of Integer;
  I, J, M: Integer;
begin
  M := 0;
  for I := 0 to N - 1 do
    begin
      Best[I] := 1;
      for J := 0 to I - 1 do
          if (A[J] < A[I]) and (Best[J] + 1 > Best[I]) then
              Best[I] := Best[J] + 1;
      if Best[I] > M then
          M := Best[I];
    end;
  Result := M;
end;

function CoinChange(const Coins: TIntArray; N, Amount: Integer): Integer;
var
  Dp: array[0..127] of Integer;
  I, V, Take: Integer;
begin
  for V := 0 to Amount do
      Dp[V] := 1000000;
  Dp[0] := 0;
  for V := 1 to Amount do
      for I := 0 to N - 1 do
          if Coins[I] <= V then
            begin
              Take := Dp[V - Coins[I]] + 1;
              if Take < Dp[V] then
                  Dp[V] := Take;
            end;
  if Dp[Amount] >= 1000000 then
      Result := -1
  else
      Result := Dp[Amount];
end;

function MatrixChain(const Dims: TIntArray; N: Integer): Integer;
var
  Dp: array[0..63, 0..63] of Integer;
  I, J, K, Len, Cost: Integer;
begin
  for I := 0 to N - 1 do
      for J := 0 to N - 1 do
          Dp[I, J] := 0;
  for Len := 2 to N do
      for I := 0 to N - Len do
        begin
          J := I + Len - 1;
          Dp[I, J] := 1000000;
          for K := I to J - 1 do
            begin
              Cost := Dp[I, K] + Dp[K + 1, J] +
                      Dims[I] * Dims[K + 1] * Dims[J + 1];
              if Cost < Dp[I, J] then
                  Dp[I, J] := Cost;
            end;
        end;
  Result := Dp[0, N - 1];
end;

end.
