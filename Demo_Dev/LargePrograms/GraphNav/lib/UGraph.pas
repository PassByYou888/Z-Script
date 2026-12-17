unit UGraph;
{ Weighted undirected graph on a 16-node adjacency matrix with string
  labels. Weights are positive; 0 means no edge. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UStr;

type
  TVisited = array[0..15] of Integer;

  TGraph = record
    N: Integer;
    Adjs: array[0..15, 0..15] of Integer;
    Labels: array[0..15] of string;
  end;

procedure GraphInit(var G: TGraph; N: Integer);
procedure GraphSetLabel(var G; Node: Integer; const Name: string);
function GraphLabel(const G: TGraph; Node: Integer): string;
procedure GraphAddEdge(var G; A, B, Weight: Integer);
procedure GraphAddArc(var G; A, B, Weight: Integer);
function GraphWeight(const G: TGraph; A, B: Integer): Integer;
function GraphHasEdge(const G: TGraph; A, B: Integer): Boolean;
function GraphDegree(const G: TGraph; Node: Integer): Integer;
function GraphEdgeCount(const G: TGraph): Integer;
function GraphToString(const G: TGraph): string;

implementation

procedure GraphInit(var G: TGraph; N: Integer);
var
  I, J: Integer;
begin
  G.N := N;
  for I := 0 to 15 do
    begin
      G.Labels[I] := '?';
      for J := 0 to 15 do
          G.Adjs[I, J] := 0;
    end;
end;

procedure GraphSetLabel(var G; Node: Integer; const Name: string);
begin
  if (Node >= 0) and (Node < G.N) then
      G.Labels[Node] := Name;
end;

function GraphLabel(const G: TGraph; Node: Integer): string;
begin
  Result := G.Labels[Node];
end;

procedure GraphAddEdge(var G; A, B, Weight: Integer);
begin
  if (A < 0) or (A >= G.N) or (B < 0) or (B >= G.N) then
      Exit;
  G.Adjs[A, B] := Weight;
  G.Adjs[B, A] := Weight;
end;

procedure GraphAddArc(var G; A, B, Weight: Integer);
begin
  if (A < 0) or (A >= G.N) or (B < 0) or (B >= G.N) then
      Exit;
  G.Adjs[A, B] := Weight;
end;

function GraphWeight(const G: TGraph; A, B: Integer): Integer;
begin
  Result := G.Adjs[A, B];
end;

function GraphHasEdge(const G: TGraph; A, B: Integer): Boolean;
begin
  Result := G.Adjs[A, B] > 0;
end;

function GraphDegree(const G: TGraph; Node: Integer): Integer;
var
  J, D: Integer;
begin
  D := 0;
  for J := 0 to G.N - 1 do
      if G.Adjs[Node, J] > 0 then
          D := D + 1;
  Result := D;
end;

function GraphEdgeCount(const G: TGraph): Integer;
var
  I, J, E: Integer;
begin
  E := 0;
  for I := 0 to G.N - 1 do
      for J := I + 1 to G.N - 1 do
          if G.Adjs[I, J] > 0 then
              E := E + 1;
  Result := E;
end;

function GraphToString(const G: TGraph): string;
var
  I, J: Integer;
  S: string;
begin
  S := '';
  for I := 0 to G.N - 1 do
      for J := I + 1 to G.N - 1 do
          if G.Adjs[I, J] > 0 then
            begin
              if S <> '' then
                  S := S + ', ';
              S := S + G.Labels[I] + '-' + G.Labels[J] + '(' +
                   IntToStr(G.Adjs[I, J]) + ')';
            end;
  Result := S;
end;

end.
