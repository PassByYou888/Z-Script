unit USudoku;
{ 9x9 Sudoku solver using classic backtracking with row/column/box checks.
  The puzzle is loaded by the driver; Solve returns True when a solution
  exists and leaves the solved grid in place. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UStr;

type
  TSudoku = record
    Cells: array[0..8, 0..8] of Integer;
    Calls: Integer;
  end;

procedure SudokuClear(var S: TSudoku);
procedure SudokuSet(var S; Row, Col, Value: Integer);
function SudokuValue(const S: TSudoku; Row, Col: Integer): Integer;
function SudokuSolve(var S: TSudoku): Boolean;
function SudokuText(const S: TSudoku): string;

implementation

procedure SudokuClear(var S: TSudoku);
var
  R, C: Integer;
begin
  S.Calls := 0;
  for R := 0 to 8 do
      for C := 0 to 8 do
          S.Cells[R, C] := 0;
end;

procedure SudokuSet(var S; Row, Col, Value: Integer);
begin
  S.Cells[Row, Col] := Value;
end;

function SudokuValue(const S: TSudoku; Row, Col: Integer): Integer;
begin
  Result := S.Cells[Row, Col];
end;

function CanPlace(const S: TSudoku; Row, Col, Value: Integer): Boolean;
var
  I, R0, C0, R, C: Integer;
begin
  Result := False;
  for I := 0 to 8 do
      if S.Cells[Row, I] = Value then
          Exit;
  for I := 0 to 8 do
      if S.Cells[I, Col] = Value then
          Exit;
  R0 := (Row div 3) * 3;
  C0 := (Col div 3) * 3;
  for R := R0 to R0 + 2 do
      for C := C0 to C0 + 2 do
          if S.Cells[R, C] = Value then
              Exit;
  Result := True;
end;

function FindEmpty(const S: TSudoku; var Row, Col: Integer): Boolean;
var
  R, C: Integer;
begin
  Row := -1;
  Col := -1;
  for R := 0 to 8 do
      for C := 0 to 8 do
          if S.Cells[R, C] = 0 then
            begin
              Row := R;
              Col := C;
              Result := True;
              Exit;
            end;
  Result := False;
end;

function SolveAt(var S: TSudoku): Boolean;
var
  Row, Col, V: Integer;
  HasEmpty: Boolean;
begin
  S.Calls := S.Calls + 1;
  HasEmpty := FindEmpty(S, Row, Col);
  if not HasEmpty then
    begin
      Result := True;
      Exit;
    end;
  for V := 1 to 9 do
      if CanPlace(S, Row, Col, V) then
        begin
          S.Cells[Row, Col] := V;
          if SolveAt(S) then
            begin
              Result := True;
              Exit;
            end;
          S.Cells[Row, Col] := 0;
        end;
  Result := False;
end;

function SudokuSolve(var S: TSudoku): Boolean;
begin
  Result := SolveAt(S);
end;

function SudokuText(const S: TSudoku): string;
var
  R, C: Integer;
  T, Row: string;
begin
  T := '';
  for R := 0 to 8 do
    begin
      Row := '';
      for C := 0 to 8 do
          Row := Row + IntToStr(S.Cells[R, C]);
      if T <> '' then
          T := T + ' / ';
      T := T + Row;
    end;
    T := T + ' / ';
  Result := T;
end;

end.
