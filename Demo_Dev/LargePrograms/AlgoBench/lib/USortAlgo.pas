unit USortAlgo;
{ Classic C-style sorting routines over a fixed 128-int array: Lomuto
  quicksort, bottom-up merge sort, heapsort and a verification helper. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UTypes;

procedure SortQuick(var A: TIntArray; N: Integer);
procedure SortMerge(var A: TIntArray; N: Integer);
procedure SortHeap(var A: TIntArray; N: Integer);
function SortSorted(const A: TIntArray; N: Integer): Boolean;

implementation

procedure QuickRange(var A: TIntArray; Lo, Hi: Integer);
var
  P, I, J, T: Integer;
begin
  if Lo >= Hi then
      Exit;
  P := A[Hi];
  I := Lo - 1;
  for J := Lo to Hi - 1 do
      if A[J] <= P then
        begin
          I := I + 1;
          T := A[I];
          A[I] := A[J];
          A[J] := T;
        end;
  I := I + 1;
  T := A[I];
  A[I] := A[Hi];
  A[Hi] := T;
  QuickRange(A, Lo, I - 1);
  QuickRange(A, I + 1, Hi);
end;

procedure SortQuick(var A: TIntArray; N: Integer);
begin
  if N > 1 then
      QuickRange(A, 0, N - 1);
end;

procedure SortMerge(var A: TIntArray; N: Integer);
var
  Tmp: TIntArray;
  Width, Lo, Mid, Hi, I, J, K: Integer;
begin
  Width := 1;
  while Width < N do
    begin
      Lo := 0;
      while Lo < N do
        begin
          Mid := Lo + Width;
          if Mid > N then
              Mid := N;
          Hi := Lo + Width * 2;
          if Hi > N then
              Hi := N;
          I := Lo;
          J := Mid;
          K := Lo;
          while (I < Mid) and (J < Hi) do
            begin
              if A[I] <= A[J] then
                begin
                  Tmp[K] := A[I];
                  I := I + 1;
                end
              else
                begin
                  Tmp[K] := A[J];
                  J := J + 1;
                end;
              K := K + 1;
            end;
          while I < Mid do
            begin
              Tmp[K] := A[I];
              I := I + 1;
              K := K + 1;
            end;
          while J < Hi do
            begin
              Tmp[K] := A[J];
              J := J + 1;
              K := K + 1;
            end;
          Lo := Hi;
        end;
      for I := 0 to N - 1 do
          A[I] := Tmp[I];
      Width := Width * 2;
    end;
end;

procedure SortHeap(var A: TIntArray; N: Integer);
var
  I, J, L, R, Big, T: Integer;
begin
  if N < 2 then
      Exit;
  I := N div 2 - 1;
  while I >= 0 do
    begin
      J := I;
      while True do
        begin
          L := J * 2 + 1;
          R := L + 1;
          Big := J;
          if L < N then
              if A[L] > A[Big] then
                  Big := L;
          if R < N then
              if A[R] > A[Big] then
                  Big := R;
          if Big = J then
              Break;
          T := A[J];
          A[J] := A[Big];
          A[Big] := T;
          J := Big;
        end;
      I := I - 1;
    end;
  I := N - 1;
  while I > 0 do
    begin
      T := A[0];
      A[0] := A[I];
      A[I] := T;
      J := 0;
      while True do
        begin
          L := J * 2 + 1;
          R := L + 1;
          Big := J;
          if L < I then
              if A[L] > A[Big] then
                  Big := L;
          if R < I then
              if A[R] > A[Big] then
                  Big := R;
          if Big = J then
              Break;
          T := A[J];
          A[J] := A[Big];
          A[Big] := T;
          J := Big;
        end;
      I := I - 1;
    end;
end;

function SortSorted(const A: TIntArray; N: Integer): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 1 to N - 1 do
      if A[I - 1] > A[I] then
        begin
          Result := False;
          Exit;
        end;
end;

end.
