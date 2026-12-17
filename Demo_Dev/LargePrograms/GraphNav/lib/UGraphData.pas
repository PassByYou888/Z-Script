unit UGraphData;
{ Sample graphs for GraphNav: the classic eight-node Dijkstra example and a
  six-node DAG for topological sorting. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UGraph;

procedure BuildSample(var G: TGraph);
procedure BuildDag(var D: TGraph);

implementation

procedure BuildSample(var G: TGraph);
begin
  GraphInit(G, 8);
  GraphSetLabel(G, 0, 'A');
  GraphSetLabel(G, 1, 'B');
  GraphSetLabel(G, 2, 'C');
  GraphSetLabel(G, 3, 'D');
  GraphSetLabel(G, 4, 'E');
  GraphSetLabel(G, 5, 'F');
  GraphSetLabel(G, 6, 'G');
  GraphSetLabel(G, 7, 'H');
  GraphAddEdge(G, 0, 1, 4);
  GraphAddEdge(G, 0, 2, 2);
  GraphAddEdge(G, 1, 2, 1);
  GraphAddEdge(G, 1, 3, 5);
  GraphAddEdge(G, 2, 3, 8);
  GraphAddEdge(G, 2, 4, 10);
  GraphAddEdge(G, 3, 4, 2);
  GraphAddEdge(G, 3, 5, 6);
  GraphAddEdge(G, 4, 5, 3);
  GraphAddEdge(G, 4, 6, 5);
  GraphAddEdge(G, 5, 6, 1);
  GraphAddEdge(G, 5, 7, 7);
  GraphAddEdge(G, 6, 7, 4);
end;

procedure BuildDag(var D: TGraph);
begin
  GraphInit(D, 6);
  GraphSetLabel(D, 0, 'parse');
  GraphSetLabel(D, 1, 'typecheck');
  GraphSetLabel(D, 2, 'optimize');
  GraphSetLabel(D, 3, 'codegen');
  GraphSetLabel(D, 4, 'link');
  GraphSetLabel(D, 5, 'test');
  GraphAddArc(D, 0, 1, 1);
  GraphAddArc(D, 0, 2, 1);
  GraphAddArc(D, 1, 3, 1);
  GraphAddArc(D, 2, 3, 1);
  GraphAddArc(D, 3, 4, 1);
  GraphAddArc(D, 4, 5, 1);
  GraphAddArc(D, 2, 4, 1);
end;

end.
