unit UNQueens;
{ N-Queens backtracking for boards up to 8x8. Counts all solutions and
  records the first one as a column sequence. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UStr;

type
  TQueens = record
    N: Integer;
    Count: Integer;
    HasFirst: Integer;
    First: array[0..7] of Integer;
    Cols: array[0..7] of Integer;
  end;

procedure QueensInit(var Q: TQueens; N: Integer);
function QueensSolve(var Q: TQueens): Integer;
function QueensFirstText(const Q: TQueens): string;

implementation

procedure QueensInit(var Q: TQueens; N: Integer);
var
  I: Integer;
begin
  Q.N := N;
  Q.Count := 0;
  Q.HasFirst := 0;
  for I := 0 to 7 do
    begin
      Q.Cols[I] := 0;
      Q.First[I] := 0;
    end;
end;

function AbsVal(V: Integer): Integer;
begin
  if V < 0 then
      Result := 0 - V
  else
      Result := V;
end;

function PlaceOk(const Q: TQueens; Row, Col: Integer): Boolean;
var
  R: Integer;
begin
  Result := True;
  for R := 0 to Row - 1 do
      if (Q.Cols[R] = Col) or (AbsVal(Q.Cols[R] - Col) = Row - R) then
        begin
          Result := False;
          Exit;
        end;
end;

procedure Place(var Q: TQueens; Row: Integer);
var
  C, I: Integer;
begin
  if Row = Q.N then
    begin
      Q.Count := Q.Count + 1;
      if Q.HasFirst = 0 then
        begin
          Q.HasFirst := 1;
          for I := 0 to Q.N - 1 do
              Q.First[I] := Q.Cols[I];
        end;
      Exit;
    end;
  for C := 0 to Q.N - 1 do
      if PlaceOk(Q, Row, C) then
        begin
          Q.Cols[Row] := C;
          Place(Q, Row + 1);
        end;
end;

function QueensSolve(var Q: TQueens): Integer;
begin
  Q.Count := 0;
  Q.HasFirst := 0;
  Place(Q, 0);
  Result := Q.Count;
end;

function QueensFirstText(const Q: TQueens): string;
var
  I: Integer;
  S: string;
begin
  S := '';
  if Q.HasFirst = 0 then
    begin
      Result := '(none)';
      Exit;
    end;
  for I := 0 to Q.N - 1 do
    begin
      if S <> '' then
          S := S + ' ';
      S := S + IntToStr(Q.First[I]);
    end;
  Result := S;
end;

end.
