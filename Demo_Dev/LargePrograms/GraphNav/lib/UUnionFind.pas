unit UUnionFind;
{ Disjoint-set forest with path compression and union by rank, used by
  Kruskal. Indices 0..15. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

type
  TUnionFind = record
    Parents: array[0..15] of Integer;
    Ranks: array[0..15] of Integer;
    Count: Integer;
  end;

procedure UfInit(var U: TUnionFind; N: Integer);
function UfFind(var U; X: Integer): Integer;
function UfUnion(var U; A, B: Integer): Boolean;
function UfConnected(var U; A, B: Integer): Boolean;
function UfSets(const U: TUnionFind): Integer;

implementation

procedure UfInit(var U: TUnionFind; N: Integer);
var
  I: Integer;
begin
  U.Count := N;
  for I := 0 to 15 do
    begin
      U.Parents[I] := I;
      U.Ranks[I] := 0;
    end;
end;

function UfFind(var U; X: Integer): Integer;
var
  Root, P: Integer;
begin
  Root := X;
  while U.Parents[Root] <> Root do
      Root := U.Parents[Root];
  P := X;
  while U.Parents[P] <> P do
    begin
      U.Parents[P] := Root;
      P := U.Parents[P];
    end;
  Result := Root;
end;

function UfUnion(var U; A, B: Integer): Boolean;
var
  RA, RB: Integer;
begin
  RA := UfFind(U, A);
  RB := UfFind(U, B);
  if RA = RB then
    begin
      Result := False;
      Exit;
    end;
  if U.Ranks[RA] < U.Ranks[RB] then
      U.Parents[RA] := RB
  else if U.Ranks[RA] > U.Ranks[RB] then
      U.Parents[RB] := RA
  else
    begin
      U.Parents[RB] := RA;
      U.Ranks[RA] := U.Ranks[RA] + 1;
    end;
  U.Count := U.Count - 1;
  Result := True;
end;

function UfConnected(var U; A, B: Integer): Boolean;
begin
  Result := UfFind(U, A) = UfFind(U, B);
end;

function UfSets(const U: TUnionFind): Integer;
begin
  Result := U.Count;
end;

end.
