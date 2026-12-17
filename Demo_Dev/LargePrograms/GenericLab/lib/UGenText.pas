{ UGenText: text helpers that store words in TStrArray and TStrStack.
  TStrArray is a specialization of the generic TArray<T> record, so the
  tokenizer and joiner exercise a generic container with string payloads. }

unit UGenText;

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses
  UGenCore;

function IsLetter(const Ch: string): Integer;
function IsSpace(const Ch: string): Integer;
procedure SplitWords(const S: string; var W: TStrArray);
function JoinWords(const W: TStrArray; const Sep: string): string;
function WordCount(const S: string): Integer;
function ReverseWords(const S: string): string;
function LongestWord(const S: string): string;
function CountChar(const S, Ch: string): Integer;
function IsPalindrome(const S: string): Integer;

implementation

function IsLetter(const Ch: string): Integer;
begin
  if Pos(Ch, 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz') > 0 then
      Result := 1
  else
      Result := 0;
end;

function IsSpace(const Ch: string): Integer;
begin
  if Ch = ' ' then
      Result := 1
  else
      Result := 0;
end;

procedure SplitWords(const S: string; var W: TStrArray);
var
  I: Integer;
  Ch, Cur: string;
begin
  ArrayInitStr(W);
  Cur := '';
  for I := 1 to Length(S) do
    begin
      Ch := Copy(S, I, 1);
      if IsSpace(Ch) = 1 then
        begin
          if Length(Cur) > 0 then
            begin
              ArrayAddStr(W, Cur);
              Cur := '';
            end;
        end
      else
          Cur := Cur + Ch;
    end;
  if Length(Cur) > 0 then
      ArrayAddStr(W, Cur);
end;

function JoinWords(const W: TStrArray; const Sep: string): string;
var
  I: Integer;
  OutText: string;
begin
  OutText := '';
  for I := 0 to W.Count - 1 do
    begin
      if I > 0 then
          OutText := OutText + Sep;
      OutText := OutText + W.Data[I];
    end;
  Result := OutText;
end;

function WordCount(const S: string): Integer;
var
  W: TStrArray;
begin
  SplitWords(S, W);
  Result := W.Count;
end;

function ReverseWords(const S: string): string;
var
  W: TStrArray;
  S1: TStrStack;
  I: Integer;
  OutText: string;
begin
  SplitWords(S, W);
  StackInitStr(S1);
  for I := 0 to W.Count - 1 do
      StackPushStr(S1, W.Data[I]);
  OutText := '';
  for I := 0 to W.Count - 1 do
    begin
      if I > 0 then
          OutText := OutText + ' ';
      OutText := OutText + StackPopStr(S1);
    end;
  Result := OutText;
end;

function LongestWord(const S: string): string;
var
  W: TStrArray;
  I: Integer;
  Best: string;
begin
  SplitWords(S, W);
  Best := '';
  for I := 0 to W.Count - 1 do
      if Length(W.Data[I]) > Length(Best) then
          Best := W.Data[I];
  Result := Best;
end;

function CountChar(const S, Ch: string): Integer;
var
  I, N: Integer;
begin
  N := 0;
  for I := 1 to Length(S) do
      if Copy(S, I, 1) = Ch then
          N := N + 1;
  Result := N;
end;

function IsPalindrome(const S: string): Integer;
var
  I, J, Ok: Integer;
  A, B: string;
begin
  Ok := 1;
  I := 1;
  J := Length(S);
  while (I < J) and (Ok = 1) do
    begin
      A := Copy(S, I, 1);
      B := Copy(S, J, 1);
      if A <> B then
          Ok := 0;
      I := I + 1;
      J := J - 1;
    end;
  Result := Ok;
end;

end.
