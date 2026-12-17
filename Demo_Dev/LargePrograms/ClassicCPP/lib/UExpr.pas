unit UExpr;
{ Integer expression evaluator using two stacks (shunting-yard), supporting
  + - * / and parentheses over non-negative integer literals. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

procedure EvalExpr(const S: string; var Value: Integer; var Ok: Boolean);
function ExprPrec(Op: string): Integer;

implementation

function ExprPrec(Op: string): Integer;
begin
  if (Op = '+') or (Op = '-') then
      Result := 1
  else if (Op = '*') or (Op = '/') then
      Result := 2
  else
      Result := 0;
end;

procedure EvalExpr(const S: string; var Value: Integer; var Ok: Boolean);
var
  Vals: array[0..63] of Integer;
  Ops: array[0..63] of string;
  VSp, OSp, I, N, A, B, D: Integer;
  Ch, Op: string;
  Digit: Boolean;
begin
  VSp := 0;
  OSp := 0;
  I := 1;
  Ok := True;
  Value := 0;
  N := Length(S);
  while I <= N do
    begin
      Ch := Copy(S, I, 1);
      if Ch = ' ' then
          I := I + 1
      else if (Ch >= '0') and (Ch <= '9') then
        begin
          A := 0;
          Digit := True;
          while Digit and (I <= N) do
            begin
              Ch := Copy(S, I, 1);
              if (Ch >= '0') and (Ch <= '9') then
                begin
                  if Ch = '0' then D := 0
                  else if Ch = '1' then D := 1
                  else if Ch = '2' then D := 2
                  else if Ch = '3' then D := 3
                  else if Ch = '4' then D := 4
                  else if Ch = '5' then D := 5
                  else if Ch = '6' then D := 6
                  else if Ch = '7' then D := 7
                  else if Ch = '8' then D := 8
                  else D := 9;
                  A := A * 10 + D;
                  I := I + 1;
                end
              else
                  Digit := False;
            end;
          Vals[VSp] := A;
          VSp := VSp + 1;
        end
      else if Ch = '(' then
        begin
          Ops[OSp] := Ch;
          OSp := OSp + 1;
          I := I + 1;
        end
      else if Ch = ')' then
        begin
          while (OSp > 0) and (Ops[OSp - 1] <> '(') do
            begin
              Op := Ops[OSp - 1];
              OSp := OSp - 1;
              if VSp < 2 then
                begin
                  Ok := False;
                  Exit;
                end;
              B := Vals[VSp - 1];
              A := Vals[VSp - 2];
              VSp := VSp - 2;
              if Op = '+' then Vals[VSp] := A + B
              else if Op = '-' then Vals[VSp] := A - B
              else if Op = '*' then Vals[VSp] := A * B
              else if B <> 0 then Vals[VSp] := A div B
              else
                begin
                  Ok := False;
                  Exit;
                end;
              VSp := VSp + 1;
            end;
          if OSp > 0 then
              OSp := OSp - 1;
          I := I + 1;
        end
      else if (Ch = '+') or (Ch = '-') or (Ch = '*') or (Ch = '/') then
        begin
          while (OSp > 0) and (Ops[OSp - 1] <> '(') and
                (ExprPrec(Ops[OSp - 1]) >= ExprPrec(Ch)) do
            begin
              Op := Ops[OSp - 1];
              OSp := OSp - 1;
              if VSp < 2 then
                begin
                  Ok := False;
                  Exit;
                end;
              B := Vals[VSp - 1];
              A := Vals[VSp - 2];
              VSp := VSp - 2;
              if Op = '+' then Vals[VSp] := A + B
              else if Op = '-' then Vals[VSp] := A - B
              else if Op = '*' then Vals[VSp] := A * B
              else if B <> 0 then Vals[VSp] := A div B
              else
                begin
                  Ok := False;
                  Exit;
                end;
              VSp := VSp + 1;
            end;
          Ops[OSp] := Ch;
          OSp := OSp + 1;
          I := I + 1;
        end
      else
        begin
          Ok := False;
          Exit;
        end;
    end;
  while OSp > 0 do
    begin
      Op := Ops[OSp - 1];
      OSp := OSp - 1;
      if (Op = '(') or (VSp < 2) then
        begin
          Ok := False;
          Exit;
        end;
      B := Vals[VSp - 1];
      A := Vals[VSp - 2];
      VSp := VSp - 2;
      if Op = '+' then Vals[VSp] := A + B
      else if Op = '-' then Vals[VSp] := A - B
      else if Op = '*' then Vals[VSp] := A * B
      else if B <> 0 then Vals[VSp] := A div B
      else
        begin
          Ok := False;
          Exit;
        end;
      VSp := VSp + 1;
    end;
  if VSp <> 1 then
    begin
      Ok := False;
      Exit;
    end;
  Value := Vals[0];
end;

end.
