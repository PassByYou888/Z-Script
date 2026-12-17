unit ULife;
{ Conway's Game of Life on an 8x8 grid with toroidal edges. Implements the
  classic step rule with neighbour counting and a compact text renderer. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

type
  TLife = record
    Gen: Integer;
    Cells: array[0..7, 0..7] of Integer;
  end;

procedure LifeClear(var L: TLife);
procedure LifeSet(var L; R, C, Value: Integer);
function LifeGet(const L: TLife; R, C: Integer): Integer;
procedure LifeStep(var L: TLife);
function LifeCount(const L: TLife): Integer;
function LifeText(const L: TLife): string;

implementation

procedure LifeClear(var L: TLife);
var
  R, C: Integer;
begin
  L.Gen := 0;
  for R := 0 to 7 do
      for C := 0 to 7 do
          L.Cells[R, C] := 0;
end;

procedure LifeSet(var L; R, C, Value: Integer);
begin
  L.Cells[R, C] := Value;
end;

function LifeGet(const L: TLife; R, C: Integer): Integer;
begin
  Result := L.Cells[R, C];
end;

function Mod8(V: Integer): Integer;
begin
  Result := V mod 8;
  if Result < 0 then
      Result := Result + 8;
end;

function Neighbours(const L: TLife; R, C: Integer): Integer;
var
  DR, DC, RR, CC, N: Integer;
begin
  N := 0;
  for DR := -1 to 1 do
      for DC := -1 to 1 do
          if (DR <> 0) or (DC <> 0) then
            begin
              RR := Mod8(R + DR);
              CC := Mod8(C + DC);
              if L.Cells[RR, CC] > 0 then
                  N := N + 1;
            end;
  Result := N;
end;

procedure LifeStep(var L: TLife);
var
  R, C, N: Integer;
  Next: array[0..7, 0..7] of Integer;
begin
  for R := 0 to 7 do
      for C := 0 to 7 do
        begin
          N := Neighbours(L, R, C);
          if L.Cells[R, C] > 0 then
            begin
              if (N = 2) or (N = 3) then
                  Next[R, C] := 1
              else
                  Next[R, C] := 0;
            end
          else if N = 3 then
              Next[R, C] := 1
          else
              Next[R, C] := 0;
        end;
  for R := 0 to 7 do
      for C := 0 to 7 do
          L.Cells[R, C] := Next[R, C];
  L.Gen := L.Gen + 1;
end;

function LifeCount(const L: TLife): Integer;
var
  R, C, N: Integer;
begin
  N := 0;
  for R := 0 to 7 do
      for C := 0 to 7 do
          if L.Cells[R, C] > 0 then
              N := N + 1;
  Result := N;
end;

function LifeText(const L: TLife): string;
var
  R, C: Integer;
  S, Row: string;
begin
  S := '';
  for R := 0 to 7 do
    begin
      Row := '';
      for C := 0 to 7 do
          if L.Cells[R, C] > 0 then
              Row := Row + '*'
          else
              Row := Row + '.';
      if S <> '' then
          S := S + ' / ';
      S := S + Row;
    end;
  Result := S;
end;

end.
