unit UShortest;
{ Dijkstra shortest paths with a lazy min-heap: stale heap entries are
  discarded when their distance exceeds the current best. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UGraph, UHeap, UStr;

type
  TShortest = record
    N: Integer;
    Dist: array[0..15] of Integer;
    Parent: array[0..15] of Integer;
  end;

procedure Dijkstra(var S: TShortest; const G: TGraph; Source: Integer);
function ShortestText(const S: TShortest; const G: TGraph): string;
function ShortestPath(const S: TShortest; const G: TGraph; Target: Integer): string;
function ShortestCost(const S: TShortest; Target: Integer): Integer;

implementation

procedure Dijkstra(var S: TShortest; const G: TGraph; Source: Integer);
var
  H: THeap;
  Used: array[0..15] of Integer;
  I, Cur, D, NewD, Payload, Key: Integer;
  Ok: Boolean;
begin
  S.N := G.N;
  for I := 0 to 15 do
    begin
      S.Dist[I] := 1000000;
      S.Parent[I] := -1;
      Used[I] := 0;
    end;
  S.Dist[Source] := 0;
  HeapInit(H);
  HeapPush(H, Source, 0);
  while not HeapEmpty(H) do
    begin
      Ok := HeapPop(H, Payload, Key);
      if Ok then
        begin
          Cur := Payload;
          D := Key;
          if (Used[Cur] = 0) and (D <= S.Dist[Cur]) then
            begin
              Used[Cur] := 1;
              for I := 0 to G.N - 1 do
                  if G.Adjs[Cur, I] > 0 then
                    begin
                      NewD := D + G.Adjs[Cur, I];
                      if NewD < S.Dist[I] then
                        begin
                          S.Dist[I] := NewD;
                          S.Parent[I] := Cur;
                          HeapPush(H, I, NewD);
                        end;
                    end;
            end;
        end;
    end;
end;

function ShortestCost(const S: TShortest; Target: Integer): Integer;
begin
  Result := S.Dist[Target];
end;

function ShortestText(const S: TShortest; const G: TGraph): string;
var
  I: Integer;
  T: string;
begin
  T := '';
  for I := 0 to S.N - 1 do
    begin
      if T <> '' then
          T := T + ', ';
      T := T + G.Labels[I] + '=' + IntToStr(S.Dist[I]);
    end;
  Result := T;
end;

function ShortestPath(const S: TShortest; const G: TGraph; Target: Integer): string;
var
  Path: array[0..15] of Integer;
  N, Cur: Integer;
  T: string;
begin
  if S.Dist[Target] >= 1000000 then
    begin
      Result := '(unreachable)';
      Exit;
    end;
  N := 0;
  Cur := Target;
  while Cur >= 0 do
    begin
      Path[N] := Cur;
      N := N + 1;
      Cur := S.Parent[Cur];
    end;
  T := '';
  while N > 0 do
    begin
      N := N - 1;
      if T <> '' then
          T := T + ' -> ';
      T := T + G.Labels[Path[N]];
    end;
  Result := T;
end;

end.
