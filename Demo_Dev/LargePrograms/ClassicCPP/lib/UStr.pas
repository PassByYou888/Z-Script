unit UStr;
{ Small string toolbox. Everything is 1-based, matching the script runtime. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

function UpperStr(const S: string): string;
function LowerStr(const S: string): string;
function ReverseStr(const S: string): string;
function RepeatStr(const S: string; Times: Integer): string;
function PadLeft(const S: string; Width: Integer; Fill: string): string;
function PadRight(const S: string; Width: Integer; Fill: string): string;
function StartsWith(const S, Prefix: string): Boolean;
function EndsWith(const S, Suffix: string): Boolean;
function ContainsStr(const S, Needle: string): Boolean;
function CountChar(const S: string; Ch: string): Integer;
function ReplaceChar(const S, OldCh, NewCh: string): string;
function TrimBoth(const S: string): string;
function IsAllDigits(const S: string): Boolean;
function LeftOf(const S, Separator: string): string;
function RightOf(const S, Separator: string): string;
function CharAt(const S: string; APos: Integer): string;
function FirstWord(const S: string): string;
function LastWord(const S: string): string;
function WordCount(const S: string): Integer;

implementation

function UpperStr(const S: string): string;
var
  I: Integer;
  Ch: string;
begin
  Result := '';
  for I := 1 to Length(S) do
    begin
      Ch := Copy(S, I, 1);
      if (Ch >= 'a') and (Ch <= 'z') then
          Ch := Copy('ABCDEFGHIJKLMNOPQRSTUVWXYZ', Pos(Ch, 'abcdefghijklmnopqrstuvwxyz'), 1);
      Result := Result + Ch;
    end;
end;

function LowerStr(const S: string): string;
var
  I: Integer;
  Ch: string;
begin
  Result := '';
  for I := 1 to Length(S) do
    begin
      Ch := Copy(S, I, 1);
      if (Ch >= 'A') and (Ch <= 'Z') then
          Ch := Copy('abcdefghijklmnopqrstuvwxyz', Pos(Ch, 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'), 1);
      Result := Result + Ch;
    end;
end;

function ReverseStr(const S: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := Length(S) downto 1 do
      Result := Result + Copy(S, I, 1);
end;

function RepeatStr(const S: string; Times: Integer): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Times do
      Result := Result + S;
end;

function PadLeft(const S: string; Width: Integer; Fill: string): string;
var
  Need: Integer;
begin
  Need := Width - Length(S);
  if Need <= 0 then
    begin
      Result := S;
      Exit;
    end;
  if Fill = '' then
      Fill := ' ';
  Result := RepeatStr(Fill, (Need + Length(Fill) - 1) div Length(Fill));
  Result := Copy(Result, 1, Need) + S;
end;

function PadRight(const S: string; Width: Integer; Fill: string): string;
var
  Need: Integer;
begin
  Need := Width - Length(S);
  if Need <= 0 then
    begin
      Result := S;
      Exit;
    end;
  if Fill = '' then
      Fill := ' ';
  Result := S + RepeatStr(Fill, (Need + Length(Fill) - 1) div Length(Fill));
  Result := Copy(Result, 1, Width);
end;

function StartsWith(const S, Prefix: string): Boolean;
begin
  Result := (Length(Prefix) <= Length(S)) and
            (Copy(S, 1, Length(Prefix)) = Prefix);
end;

function EndsWith(const S, Suffix: string): Boolean;
begin
  Result := (Length(Suffix) <= Length(S)) and
            (Copy(S, Length(S) - Length(Suffix) + 1, Length(Suffix)) = Suffix);
end;

function ContainsStr(const S, Needle: string): Boolean;
begin
  Result := Pos(Needle, S) > 0;
end;

function CountChar(const S: string; Ch: string): Integer;
var
  I, Acc: Integer;
begin
  Acc := 0;
  for I := 1 to Length(S) do
      if Copy(S, I, 1) = Ch then
          Acc := Acc + 1;
  Result := Acc;
end;

function ReplaceChar(const S, OldCh, NewCh: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(S) do
    begin
      if Copy(S, I, 1) = OldCh then
          Result := Result + NewCh
      else
          Result := Result + Copy(S, I, 1);
    end;
end;

function TrimBoth(const S: string): string;
var
  L, R: Integer;
begin
  L := 1;
  R := Length(S);
  while (L <= R) and (Copy(S, L, 1) = ' ') do
      L := L + 1;
  while (R >= L) and (Copy(S, R, 1) = ' ') do
      R := R - 1;
  if R < L then
      Result := ''
  else
      Result := Copy(S, L, R - L + 1);
end;

function IsAllDigits(const S: string): Boolean;
var
  I: Integer;
  Ch: string;
begin
  Result := False;
  if S = '' then
      Exit;
  for I := 1 to Length(S) do
    begin
      Ch := Copy(S, I, 1);
      if (Ch < '0') or (Ch > '9') then
          Exit;
    end;
  Result := True;
end;

function LeftOf(const S, Separator: string): string;
var
  P: Integer;
begin
  P := Pos(Separator, S);
  if P = 0 then
      Result := S
  else
      Result := Copy(S, 1, P - 1);
end;

function RightOf(const S, Separator: string): string;
var
  P: Integer;
begin
  P := Pos(Separator, S);
  if P = 0 then
      Result := ''
  else
      Result := Copy(S, P + Length(Separator), Length(S) - P - Length(Separator) + 1);
end;

function CharAt(const S: string; APos: Integer): string;
begin
  if (APos < 1) or (APos > Length(S)) then
      Result := ''
  else
      Result := Copy(S, APos, 1);
end;

function FirstWord(const S: string): string;
var
  I: Integer;
begin
  Result := '';
  I := 1;
  while (I <= Length(S)) and (Copy(S, I, 1) = ' ') do
      I := I + 1;
  while (I <= Length(S)) and (Copy(S, I, 1) <> ' ') do
    begin
      Result := Result + Copy(S, I, 1);
      I := I + 1;
    end;
end;

function LastWord(const S: string): string;
var
  I: Integer;
begin
  Result := '';
  I := Length(S);
  while (I >= 1) and (Copy(S, I, 1) = ' ') do
      I := I - 1;
  while (I >= 1) and (Copy(S, I, 1) <> ' ') do
    begin
      Result := Copy(S, I, 1) + Result;
      I := I - 1;
    end;
end;

function WordCount(const S: string): Integer;
var
  I, Acc: Integer;
  InWord: Boolean;
begin
  Acc := 0;
  InWord := False;
  for I := 1 to Length(S) do
    begin
      if Copy(S, I, 1) = ' ' then
          InWord := False
      else if not InWord then
        begin
          InWord := True;
          Acc := Acc + 1;
        end;
    end;
  Result := Acc;
end;

end.
