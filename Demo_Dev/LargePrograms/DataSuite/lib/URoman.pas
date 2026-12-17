unit URoman;
{ Roman numeral conversion, 1..3999, with strict validation on the way back. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

function ToRoman(Value: Integer): string;
function FromRoman(const Text: string): Integer;
function IsRoman(const Text: string): Boolean;
function RomanValueOfChar(Ch: string): Integer;

implementation

function RomanValueOfChar(Ch: string): Integer;
begin
  if Ch = 'I' then
      Result := 1
  else if Ch = 'V' then
      Result := 5
  else if Ch = 'X' then
      Result := 10
  else if Ch = 'L' then
      Result := 50
  else if Ch = 'C' then
      Result := 100
  else if Ch = 'D' then
      Result := 500
  else if Ch = 'M' then
      Result := 1000
  else
      Result := 0;
end;

function ToRoman(Value: Integer): string;
var
  N: Integer;
begin
  Result := '';
  N := Value;
  if (N < 1) or (N > 3999) then
      Exit;
  while N >= 1000 do
    begin
      Result := Result + 'M';
      N := N - 1000;
    end;
  if N >= 900 then
    begin
      Result := Result + 'CM';
      N := N - 900;
    end;
  if N >= 500 then
    begin
      Result := Result + 'D';
      N := N - 500;
    end;
  if N >= 400 then
    begin
      Result := Result + 'CD';
      N := N - 400;
    end;
  while N >= 100 do
    begin
      Result := Result + 'C';
      N := N - 100;
    end;
  if N >= 90 then
    begin
      Result := Result + 'XC';
      N := N - 90;
    end;
  if N >= 50 then
    begin
      Result := Result + 'L';
      N := N - 50;
    end;
  if N >= 40 then
    begin
      Result := Result + 'XL';
      N := N - 40;
    end;
  while N >= 10 do
    begin
      Result := Result + 'X';
      N := N - 10;
    end;
  if N >= 9 then
    begin
      Result := Result + 'IX';
      N := N - 9;
    end;
  if N >= 5 then
    begin
      Result := Result + 'V';
      N := N - 5;
    end;
  if N >= 4 then
    begin
      Result := Result + 'IV';
      N := N - 4;
    end;
  while N >= 1 do
    begin
      Result := Result + 'I';
      N := N - 1;
    end;
end;

function FromRoman(const Text: string): Integer;
var
  I, Cur, Next, Acc: Integer;
begin
  Acc := 0;
  if Text = '' then
    begin
      Result := 0;
      Exit;
    end;
  for I := 1 to Length(Text) do
    begin
      Cur := RomanValueOfChar(Copy(Text, I, 1));
      if Cur = 0 then
        begin
          Result := 0;
          Exit;
        end;
      if I < Length(Text) then
        begin
          Next := RomanValueOfChar(Copy(Text, I + 1, 1));
          if Cur < Next then
              Acc := Acc - Cur
          else
              Acc := Acc + Cur;
        end
      else
          Acc := Acc + Cur;
    end;
  Result := Acc;
end;

function IsRoman(const Text: string): Boolean;
var
  Round: Integer;
begin
  Result := False;
  if (Text = '') or (Length(Text) > 15) then
      Exit;
  Round := FromRoman(Text);
  if Round < 1 then
      Exit;
  Result := ToRoman(Round) = Text;
end;

end.
