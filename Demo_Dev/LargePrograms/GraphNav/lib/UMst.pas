unit UMst;
{ Minimum spanning tree: Prim over the adjacency matrix and Kruskal over an
  explicit edge list sorted by weight, with union-find cycle rejection. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UGraph, UUnionFind, UStr;

function MstPrim(const G: TGraph; var Total: Integer): string;
function MstKruskal(const G: TGraph; var Total: Integer): string;

implementation

function MstPrim(const G: TGraph; var Total: Integer): string;
var
  Key, Parent, Used: array[0..15] of Integer;
  I, J, Best, BestNode: Integer;
  S: string;
begin
  Total := 0;
  S := '';
  for I := 0 to 15 do
    begin
      Key[I] := 1000000;
      Parent[I] := -1;
      Used[I] := 0;
    end;
  Key[0] := 0;
  for I := 0 to G.N - 1 do
    begin
      BestNode := -1;
      Best := 1000000;
      for J := 0 to G.N - 1 do
          if (Used[J] = 0) and (Key[J] < Best) then
            begin
              Best := Key[J];
              BestNode := J;
            end;
      if BestNode < 0 then
          Break;
      Used[BestNode] := 1;
      Total := Total + Key[BestNode];
      if Parent[BestNode] >= 0 then
        begin
          if S <> '' then
              S := S + ', ';
          S := S + G.Labels[Parent[BestNode]] + '-' +
               G.Labels[BestNode] + '(' + IntToStr(Key[BestNode]) + ')';
        end;
      for J := 0 to G.N - 1 do
          if (G.Adjs[BestNode, J] > 0) and (Used[J] = 0) then
              if G.Adjs[BestNode, J] < Key[J] then
                begin
                  Key[J] := G.Adjs[BestNode, J];
                  Parent[J] := BestNode;
                end;
    end;
  Result := S;
end;

function MstKruskal(const G: TGraph; var Total: Integer): string;
var
  EU, EV, EW: array[0..63] of Integer;
  EC, I, J, K, T, SU, SV: Integer;
  U: TUnionFind;
  S: string;
begin
  Total := 0;
  EC := 0;
  for I := 0 to G.N - 1 do
      for J := I + 1 to G.N - 1 do
          if G.Adjs[I, J] > 0 then
            begin
              EU[EC] := I;
              EV[EC] := J;
              EW[EC] := G.Adjs[I, J];
              EC := EC + 1;
            end;
  for I := 1 to EC - 1 do
    begin
      K := EW[I];
      SU := EU[I];
      SV := EV[I];
      J := I - 1;
      while (J >= 0) and (EW[J] > K) do
        begin
          EW[J + 1] := EW[J];
          EU[J + 1] := EU[J];
          EV[J + 1] := EV[J];
          J := J - 1;
        end;
      EW[J + 1] := K;
      EU[J + 1] := SU;
      EV[J + 1] := SV;
    end;
  UfInit(U, G.N);
  S := '';
  for I := 0 to EC - 1 do
      if UfUnion(U, EU[I], EV[I]) then
        begin
          Total := Total + EW[I];
          if S <> '' then
              S := S + ', ';
          S := S + G.Labels[EU[I]] + '-' + G.Labels[EV[I]] +
               '(' + IntToStr(EW[I]) + ')';
        end;
  Result := S;
end;

end.
