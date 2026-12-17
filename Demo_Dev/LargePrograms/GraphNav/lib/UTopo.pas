unit UTopo;
{ Kahn topological sort for directed acyclic graphs. The undirected graph
  record is read as directed A->B wherever Adjs[A,B] > 0, so the driver
  builds a DAG in the same matrix. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UGraph, UQueue, UStr;

function TopoOrder(const G: TGraph; var Ok: Boolean): string;
function IsDag(const G: TGraph): Boolean;

implementation

function TopoOrder(const G: TGraph; var Ok: Boolean): string;
var
  Indeg: array[0..15] of Integer;
  Q: TQueue;
  I, J, Cur, Seen: Integer;
  S: string;
begin
  Ok := False;
  for I := 0 to 15 do
      Indeg[I] := 0;
  for I := 0 to G.N - 1 do
      for J := 0 to G.N - 1 do
          if G.Adjs[I, J] > 0 then
              Indeg[J] := Indeg[J] + 1;
  QueueInit(Q);
  for I := 0 to G.N - 1 do
      if Indeg[I] = 0 then
          QueuePush(Q, I);
  S := '';
  Seen := 0;
  while not QueueEmpty(Q) do
    begin
      Cur := QueuePop(Q);
      if S <> '' then
          S := S + ' ';
      S := S + G.Labels[Cur];
      Seen := Seen + 1;
      for J := 0 to G.N - 1 do
          if G.Adjs[Cur, J] > 0 then
            begin
              Indeg[J] := Indeg[J] - 1;
              if Indeg[J] = 0 then
                  QueuePush(Q, J);
            end;
    end;
  if Seen = G.N then
      Ok := True;
  Result := S;
end;

function IsDag(const G: TGraph): Boolean;
var
  OK: Boolean;
  S: string;
begin
  S := TopoOrder(G, OK);
  Result := OK;
end;

end.
