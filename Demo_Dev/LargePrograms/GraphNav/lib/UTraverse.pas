unit UTraverse;
{ Breadth-first and depth-first traversals plus connected-component counting
  over the graph unit. BFS uses UQueue, DFS is recursive. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UGraph, UQueue, UStack, UStr;

function BfsOrder(const G: TGraph; Start: Integer): string;
function DfsOrder(const G: TGraph; Start: Integer): string;
function ComponentCount(const G: TGraph): Integer;
function IsConnected(const G: TGraph): Boolean;

implementation

function BfsOrder(const G: TGraph; Start: Integer): string;
var
  Q: TQueue;
  V: TVisited;
  I, Cur: Integer;
  S: string;
begin
  for I := 0 to 15 do
      V[I] := 0;
  S := '';
  if (Start < 0) or (Start >= G.N) then
    begin
      Result := '(bad start)';
      Exit;
    end;
  QueueInit(Q);
  QueuePush(Q, Start);
  V[Start] := 1;
  while not QueueEmpty(Q) do
    begin
      Cur := QueuePop(Q);
      if S <> '' then
          S := S + ' ';
      S := S + G.Labels[Cur];
      for I := 0 to G.N - 1 do
          if (G.Adjs[Cur, I] > 0) and (V[I] = 0) then
            begin
              V[I] := 1;
              QueuePush(Q, I);
            end;
    end;
  Result := S;
end;

procedure DfsVisit(const G: TGraph; Node: Integer; var V: TVisited;
  var S: string);
var
  I: Integer;
begin
  V[Node] := 1;
  if S <> '' then
      S := S + ' ';
  S := S + G.Labels[Node];
  for I := 0 to G.N - 1 do
      if (G.Adjs[Node, I] > 0) and (V[I] = 0) then
          DfsVisit(G, I, V, S);
end;

function DfsOrder(const G: TGraph; Start: Integer): string;
var
  V: TVisited;
  I: Integer;
  S: string;
begin
  for I := 0 to 15 do
      V[I] := 0;
  S := '';
  if (Start < 0) or (Start >= G.N) then
    begin
      Result := '(bad start)';
      Exit;
    end;
  DfsVisit(G, Start, V, S);
  Result := S;
end;

function ComponentCount(const G: TGraph): Integer;
var
  V: TVisited;
  I, C: Integer;
  S: string;
begin
  for I := 0 to 15 do
      V[I] := 0;
  C := 0;
  for I := 0 to G.N - 1 do
      if V[I] = 0 then
        begin
          C := C + 1;
          S := '';
          DfsVisit(G, I, V, S);
        end;
  Result := C;
end;

function IsConnected(const G: TGraph): Boolean;
begin
  Result := ComponentCount(G) <= 1;
end;

end.
