unit UAStar;
{ A* on a rectangular grid with 4-neighbour movement, Manhattan heuristic
  and a lazy min-heap. Grids are at most 16x16 (256 cells). }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UGraph, UHeap, UStr;

type
  TGrid = record
    W: Integer;
    H: Integer;
    Walls: array[0..255] of Integer;
    Marks: array[0..255] of Integer;
  end;

procedure GridInit(var G: TGrid; W, H: Integer);
procedure GridWall(var G; X, Y: Integer);
function GridIsWall(const G: TGrid; X, Y: Integer): Boolean;
procedure GridMark(var G; X, Y, Value: Integer);
function GridToText(const G: TGrid): string;
function AStar(const G: TGrid; SX, SY, TX, TY: Integer; var Cost: Integer): string;

implementation

procedure GridInit(var G: TGrid; W, H: Integer);
var
  I: Integer;
begin
  G.W := W;
  G.H := H;
  for I := 0 to 255 do
    begin
      G.Walls[I] := 0;
      G.Marks[I] := 0;
    end;
  for I := 0 to W - 1 do
    begin
      GridWall(G, I, 0);
      GridWall(G, I, H - 1);
    end;
  for I := 0 to H - 1 do
    begin
      GridWall(G, 0, I);
      GridWall(G, W - 1, I);
    end;
end;

procedure GridWall(var G; X, Y: Integer);
begin
  if (X >= 0) and (X < G.W) and (Y >= 0) and (Y < G.H) then
      G.Walls[Y * G.W + X] := 1;
end;

function GridIsWall(const G: TGrid; X, Y: Integer): Boolean;
begin
  if (X < 0) or (X >= G.W) or (Y < 0) or (Y >= G.H) then
      Result := True
  else
      Result := G.Walls[Y * G.W + X] > 0;
end;

procedure GridMark(var G; X, Y, Value: Integer);
begin
  if (X >= 0) and (X < G.W) and (Y >= 0) and (Y < G.H) then
      G.Marks[Y * G.W + X] := Value;
end;

function GridToText(const G: TGrid): string;
var
  X, Y: Integer;
  S, Row: string;
begin
  S := '';
  for Y := 0 to G.H - 1 do
    begin
      Row := '';
      for X := 0 to G.W - 1 do
          if GridIsWall(G, X, Y) then
              Row := Row + '#'
          else if G.Marks[Y * G.W + X] = 1 then
              Row := Row + '.'
          else if G.Marks[Y * G.W + X] = 2 then
              Row := Row + '*'
          else
              Row := Row + ' ';
      if S <> '' then
          S := S + ' / ';
      S := S + Row;
    end;
  Result := S;
end;

function GridAbs(V: Integer): Integer;
begin
  if V < 0 then
      Result := 0 - V
  else
      Result := V;
end;

function AStar(const G: TGrid; SX, SY, TX, TY: Integer; var Cost: Integer): string;
var
  GScore, FScore, Parent, Closed, OpenFlag: array[0..255] of Integer;
  H: THeap;
  Idx, SIdx, TIdx, X, Y, NX, NY, NIdx, D, NewG, Payload, Key: Integer;
  Ok: Boolean;
  Path: array[0..255] of Integer;
  NPath, Cur: Integer;
  S: string;
begin
  Cost := -1;
  SIdx := SY * G.W + SX;
  TIdx := TY * G.W + TX;
  for Idx := 0 to 255 do
    begin
      GScore[Idx] := 1000000;
      FScore[Idx] := 1000000;
      Parent[Idx] := -1;
      Closed[Idx] := 0;
      OpenFlag[Idx] := 0;
    end;
  if GridIsWall(G, SX, SY) or GridIsWall(G, TX, TY) then
    begin
      Result := '(blocked)';
      Exit;
    end;
  GScore[SIdx] := 0;
  FScore[SIdx] := GridAbs(TX - SX) + GridAbs(TY - SY);
  HeapInit(H);
  HeapPush(H, SIdx, FScore[SIdx]);
  OpenFlag[SIdx] := 1;
  while not HeapEmpty(H) do
    begin
      Ok := HeapPop(H, Payload, Key);
      if Ok then
        begin
          Idx := Payload;
          if Closed[Idx] = 0 then
            begin
              Closed[Idx] := 1;
              if Idx = TIdx then
                begin
                  Cost := GScore[Idx];
                  NPath := 0;
                  Cur := TIdx;
                  while Cur >= 0 do
                    begin
                      Path[NPath] := Cur;
                      NPath := NPath + 1;
                      Cur := Parent[Cur];
                    end;
                  S := '';
                  while NPath > 0 do
                    begin
                      NPath := NPath - 1;
                      Cur := Path[NPath];
                      X := Cur mod G.W;
                      Y := Cur div G.W;
                      if S <> '' then
                          S := S + ';';
                      S := S + IntToStr(X) + ',' + IntToStr(Y);
                    end;
                  Result := S;
                  Exit;
                end;
              X := Idx mod G.W;
              Y := Idx div G.W;
              for D := 0 to 3 do
                begin
                  NX := X;
                  NY := Y;
                  if D = 0 then NX := X + 1;
                  if D = 1 then NX := X - 1;
                  if D = 2 then NY := Y + 1;
                  if D = 3 then NY := Y - 1;
                  if not GridIsWall(G, NX, NY) then
                    begin
                      NIdx := NY * G.W + NX;
                      NewG := GScore[Idx] + 1;
                      if NewG < GScore[NIdx] then
                        begin
                          GScore[NIdx] := NewG;
                          Parent[NIdx] := Idx;
                          FScore[NIdx] := NewG + GridAbs(TX - NX) + GridAbs(TY - NY);
                          HeapPush(H, NIdx, FScore[NIdx]);
                          OpenFlag[NIdx] := 1;
                        end;
                    end;
                end;
            end;
        end;
    end;
  Result := '(no path)';
end;

end.
