{ UGenReport: the composition layer. It drives UGenText into TIntArray,
  hands that array to UGenAlgo for sorting and top-two extraction, and
  builds a score from the generic pair. This is the cross-unit path the
  closed-loop test asserts. }

unit UGenReport;

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses
  UGenCore, UGenAlgo, UGenText;

procedure FillWordLengths(const S: string; var A: TIntArray);
function AverageWordLength(const S: string): Integer;
function ScoreText(const S: string): Integer;
function GradeText(const S: string): string;
function LongestAndSecond(const S: string; var P: TIntPair): Integer;

implementation

procedure FillWordLengths(const S: string; var A: TIntArray);
var
  W: TStrArray;
  I: Integer;
begin
  SplitWords(S, W);
  ArrayInitInt(A);
  for I := 0 to W.Count - 1 do
      ArrayAddInt(A, Length(W.Data[I]));
end;

function AverageWordLength(const S: string): Integer;
var
  A: TIntArray;
begin
  FillWordLengths(S, A);
  if A.Count = 0 then
      Result := 0
  else
      Result := ArraySumInt(A) div A.Count;
end;

function ScoreText(const S: string): Integer;
var
  A: TIntArray;
  P: TIntPair;
begin
  FillWordLengths(S, A);
  InsertionSort(A);
  TopTwo(A, P);
  if A.Count = 0 then
      Result := 0
  else
      Result := PairKeyInt(P) * 10 + PairValInt(P) + A.Count * 3;
end;

function GradeText(const S: string): string;
var
  N: Integer;
begin
  N := ScoreText(S);
  if N > 79 then
      Result := 'A'
  else if N > 49 then
      Result := 'B'
  else if N > 19 then
      Result := 'C'
  else
      Result := 'D';
end;

function LongestAndSecond(const S: string; var P: TIntPair): Integer;
var
  A: TIntArray;
begin
  FillWordLengths(S, A);
  InsertionSort(A);
  TopTwo(A, P);
  Result := A.Count;
end;

end.
