unit USort;
{ Classic in-place sorts over the fixed vector type, written the way a Turbo
  Pascal sorting unit would be: procedures with var parameters, no classes. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UVector;

procedure SortBubble(var V: TVector; N: Integer);
procedure SortInsertion(var V: TVector; N: Integer);
procedure SortShell(var V: TVector; N: Integer);
procedure SortQuick(var V: TVector; N: Integer);
procedure SortHeap(var V: TVector; N: Integer);
function SortIsSorted(const V: TVector; N: Integer): Boolean;
function SortMedianOfThree(const V: TVector; N: Integer): Integer;

implementation

procedure SwapInt(var A, B: Integer);
var
  T: Integer;
begin
  T := A;
  A := B;
  B := T;
end;

procedure SortBubble(var V: TVector; N: Integer);
var
  I, J: Integer;
  Swapped: Boolean;
begin
  for I := 0 to N - 2 do
    begin
      Swapped := False;
      for J := 0 to N - 2 - I do
          if V[J] > V[J + 1] then
            begin
              SwapInt(V[J], V[J + 1]);
              Swapped := True;
            end;
      if not Swapped then
          Exit;
    end;
end;

procedure SortInsertion(var V: TVector; N: Integer);
var
  I, J, Key: Integer;
begin
  for I := 1 to N - 1 do
    begin
      Key := V[I];
      J := I - 1;
      while (J >= 0) and (V[J] > Key) do
        begin
          V[J + 1] := V[J];
          J := J - 1;
        end;
      V[J + 1] := Key;
    end;
end;

procedure SortShell(var V: TVector; N: Integer);
var
  Gap, I, J, T: Integer;
begin
  Gap := N div 2;
  while Gap > 0 do
    begin
      for I := Gap to N - 1 do
        begin
          T := V[I];
          J := I;
          while (J >= Gap) and (V[J - Gap] > T) do
            begin
              V[J] := V[J - Gap];
              J := J - Gap;
            end;
          V[J] := T;
        end;
      Gap := Gap div 2;
    end;
end;

function QuickPartition(var V: TVector; Lo, Hi: Integer): Integer;
var
  I, J, P, T: Integer;
begin
  P := V[Hi];
  I := Lo - 1;
  for J := Lo to Hi - 1 do
      if V[J] <= P then
        begin
          I := I + 1;
          T := V[I];
          V[I] := V[J];
          V[J] := T;
        end;
  I := I + 1;
  T := V[I];
  V[I] := V[Hi];
  V[Hi] := T;
  Result := I;
end;

procedure QuickRange(var V: TVector; Lo, Hi: Integer);
var
  Pivot: Integer;
begin
  if Lo >= Hi then
      Exit;
  Pivot := QuickPartition(V, Lo, Hi);
  QuickRange(V, Lo, Pivot - 1);
  QuickRange(V, Pivot + 1, Hi);
end;

procedure SortQuick(var V: TVector; N: Integer);
begin
  if N > 1 then
      QuickRange(V, 0, N - 1);
end;

procedure HeapSift(var V: TVector; Start, Finish: Integer);
var
  Root, Child, T: Integer;
begin
  Root := Start;
  while Root * 2 + 1 <= Finish do
    begin
      Child := Root * 2 + 1;
      if (Child + 1 <= Finish) and (V[Child] < V[Child + 1]) then
          Child := Child + 1;
      if V[Root] < V[Child] then
        begin
          T := V[Root];
          V[Root] := V[Child];
          V[Child] := T;
          Root := Child;
        end
      else
          Exit;
    end;
end;

procedure SortHeap(var V: TVector; N: Integer);
var
  I, T: Integer;
begin
  for I := (N div 2) - 1 downto 0 do
      HeapSift(V, I, N - 1);
  for I := N - 1 downto 1 do
    begin
      T := V[0];
      V[0] := V[I];
      V[I] := T;
      HeapSift(V, 0, I - 1);
    end;
end;

function SortIsSorted(const V: TVector; N: Integer): Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 1 to N - 1 do
      if V[I - 1] > V[I] then
        begin
          Result := False;
          Exit;
        end;
end;

function SortMedianOfThree(const V: TVector; N: Integer): Integer;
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

end.
