unit UStr;
{ Minimal string helpers for the ElizaChat program. Kept separate from the
  DataSuite toolbox so each large program owns its library set. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

function UpperStr(const S: string): string;
function LowerStr(const S: string): string;
function TrimBoth(const S: string): string;
function RepeatStr(const S: string; Times: Integer): string;
function PadLeft(const S: string; Width: Integer; Fill: string): string;
function PadRight(const S: string; Width: Integer; Fill: string): string;
function ReplaceChar(const S, OldCh, NewCh: string): string;
function ReplaceAllText(const S, OldPat, NewPat: string): string;
function StartsWith(const S, Prefix: string): Boolean;
function ContainsText(const S, Needle: string): Boolean;
function CountChar(const S: string; Ch: string): Integer;
function ReverseStr(const S: string): string;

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

function ReplaceAllText(const S, OldPat, NewPat: string): string;
var
  P, Start, Q: Integer;
  Head, Tail: string;
begin
  Result := S;
  if OldPat = '' then
      Exit;
  P := Pos(OldPat, Result);
  while P > 0 do
    begin
      Head := Copy(Result, 1, P - 1);
      Tail := Copy(Result, P + Length(OldPat), Length(Result) - P - Length(OldPat) + 1);
      Result := Head + NewPat + Tail;
      Start := P + Length(NewPat);
      Q := Pos(OldPat, Copy(Result, Start, Length(Result) - Start + 1));
      if Q > 0 then
          P := Start + Q - 1
      else
          P := 0;
    end;
end;

function StartsWith(const S, Prefix: string): Boolean;
begin
  Result := (Length(Prefix) <= Length(S)) and
            (Copy(S, 1, Length(Prefix)) = Prefix);
end;

function ContainsText(const S, Needle: string): Boolean;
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

function ReverseStr(const S: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := Length(S) downto 1 do
      Result := Result + Copy(S, I, 1);
end;

end.
