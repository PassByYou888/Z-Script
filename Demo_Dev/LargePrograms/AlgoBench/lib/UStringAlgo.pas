unit UStringAlgo;
{ String algorithms ported from classic C/C++ exercises: KMP substring
  search, longest common subsequence, Levenshtein edit distance, palindrome
  and character counting. Inputs are capped at 63 characters for the DP
  tables. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UStr;

function KmpSearch(const Text, Pat: string): Integer;
function LcsLength(const A, B: string): Integer;
function EditDistance(const A, B: string): Integer;
function IsPalindrome(const S: string): Boolean;
function CountChar(const S: string; Ch: string): Integer;
function ReverseStr(const S: string): string;

implementation

function KmpSearch(const Text, Pat: string): Integer;
var
  Fail: array[0..127] of Integer;
  I, K, M, N: Integer;
begin
  Result := -1;
  M := Length(Pat);
  N := Length(Text);
  if M = 0 then
    begin
      Result := 0;
      Exit;
    end;
  Fail[0] := 0;
  K := 0;
  I := 2;
  while I <= M do
    begin
      while (K > 0) and (Copy(Pat, K + 1, 1) <> Copy(Pat, I, 1)) do
          K := Fail[K - 1];
      if Copy(Pat, K + 1, 1) = Copy(Pat, I, 1) then
          K := K + 1;
      Fail[I - 1] := K;
      I := I + 1;
    end;
  K := 0;
  I := 1;
  while I <= N do
    begin
      while (K > 0) and (Copy(Pat, K + 1, 1) <> Copy(Text, I, 1)) do
          K := Fail[K - 1];
      if Copy(Pat, K + 1, 1) = Copy(Text, I, 1) then
          K := K + 1;
      if K = M then
        begin
          Result := I - M;
          Exit;
        end;
      I := I + 1;
    end;
end;

function LcsLength(const A, B: string): Integer;
var
  Dp: array[0..63, 0..63] of Integer;
  I, J, N, M: Integer;
begin
  N := Length(A);
  M := Length(B);
  if N > 63 then N := 63;
  if M > 63 then M := 63;
  for I := 0 to N do
      Dp[I, 0] := 0;
  for J := 0 to M do
      Dp[0, J] := 0;
  for I := 1 to N do
      for J := 1 to M do
          if Copy(A, I, 1) = Copy(B, J, 1) then
              Dp[I, J] := Dp[I - 1, J - 1] + 1
          else if Dp[I - 1, J] >= Dp[I, J - 1] then
              Dp[I, J] := Dp[I - 1, J]
          else
              Dp[I, J] := Dp[I, J - 1];
  Result := Dp[N, M];
end;

function EditDistance(const A, B: string): Integer;
var
  Dp: array[0..63, 0..63] of Integer;
  I, J, N, M, Cost, Best: Integer;
begin
  N := Length(A);
  M := Length(B);
  if N > 63 then N := 63;
  if M > 63 then M := 63;
  for I := 0 to N do
      Dp[I, 0] := I;
  for J := 0 to M do
      Dp[0, J] := J;
  for I := 1 to N do
      for J := 1 to M do
        begin
          if Copy(A, I, 1) = Copy(B, J, 1) then
              Cost := 0
          else
              Cost := 1;
          Best := Dp[I - 1, J] + 1;
          if Dp[I, J - 1] + 1 < Best then
              Best := Dp[I, J - 1] + 1;
          if Dp[I - 1, J - 1] + Cost < Best then
              Best := Dp[I - 1, J - 1] + Cost;
          Dp[I, J] := Best;
        end;
  Result := Dp[N, M];
end;

function IsPalindrome(const S: string): Boolean;
var
  I, N: Integer;
begin
  Result := True;
  N := Length(S);
  for I := 1 to N div 2 do
      if Copy(S, I, 1) <> Copy(S, N - I + 1, 1) then
        begin
          Result := False;
          Exit;
        end;
end;

function CountChar(const S: string; Ch: string): Integer;
var
  I, N, C: Integer;
begin
  C := 0;
  N := Length(S);
  for I := 1 to N do
      if Copy(S, I, 1) = Ch then
          C := C + 1;
  Result := C;
end;

function ReverseStr(const S: string): string;
var
  I, N: Integer;
  T: string;
begin
  T := '';
  N := Length(S);
  for I := N downto 1 do
      T := T + Copy(S, I, 1);
  Result := T;
end;

end.
