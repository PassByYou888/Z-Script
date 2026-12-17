unit UMaze;
{ Builds a fixed 16x12 maze with vertical barriers and gaps. The layout is
  deterministic so A* results are stable across backends. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UAStar;

procedure BuildMaze(var G: TGrid);
procedure MarkPath(var G: TGrid; const Path: string);
function MazePathCost(const Path: string): Integer;

implementation

procedure BuildMaze(var G: TGrid);
var
  X, Y: Integer;
begin
  GridInit(G, 16, 12);
  for X := 3 to 3 do
      for Y := 1 to 10 do
          if (Y <> 4) and (Y <> 9) then
              GridWall(G, X, Y);
  for X := 7 to 7 do
      for Y := 1 to 10 do
          if (Y <> 3) and (Y <> 8) then
              GridWall(G, X, Y);
  for X := 11 to 11 do
      for Y := 1 to 10 do
          if (Y <> 5) and (Y <> 9) then
              GridWall(G, X, Y);
  for X := 4 to 6 do
      GridWall(G, X, 6);
  for X := 8 to 10 do
      GridWall(G, X, 2);
end;

procedure MarkPath(var G: TGrid; const Path: string);
var
  P, I, X, Y, Comma: Integer;
  Pair, XS, YS: string;
begin
  P := 1;
  while P <= Length(Path) do
    begin
      Comma := 0;
      I := P;
      while (I <= Length(Path)) and (Copy(Path, I, 1) <> ';') do
        begin
          if Copy(Path, I, 1) = ',' then
              Comma := I;
          I := I + 1;
        end;
      Pair := Copy(Path, P, I - P);
      if Comma > 0 then
        begin
          XS := Copy(Path, P, Comma - P);
          YS := Copy(Path, Comma + 1, I - Comma - 1);
          X := StrToInt(XS);
          Y := StrToInt(YS);
          GridMark(G, X, Y, 1);
        end;
      P := I + 1;
    end;
end;

function MazePathCost(const Path: string): Integer;
var
  I, C: Integer;
begin
  C := 0;
  for I := 1 to Length(Path) do
      if Copy(Path, I, 1) = ';' then
          C := C + 1;
  Result := C;
end;

end.
