unit UWordStats;
{ Word level statistics for a normalised sentence. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UStr;

function WordTotal(const Text: string): Integer;
function UniqueWordTotal(const Text: string): Integer;
function LongestWord(const Text: string): string;
function AverageWordLength100(const Text: string): Integer;
function LongWordCount(const Text: string; MinLength: Integer): Integer;
function ShortWordCount(const Text: string; MaxLength: Integer): Integer;

implementation

function NthWord(const Text: string; AIndex: Integer): string;
var
  I, Seen: Integer;
  Token: string;
begin
  Result := '';
  Token := '';
  Seen := 0;
  for I := 1 to Length(Text) + 1 do
    begin
      if (I > Length(Text)) or (Copy(Text, I, 1) = ' ') then
        begin
          if Token <> '' then
            begin
              if Seen = AIndex then
                begin
                  Result := Token;
                  Exit;
                end;
              Seen := Seen + 1;
              Token := '';
            end;
        end
      else
          Token := Token + Copy(Text, I, 1);
    end;
end;

function WordTotal(const Text: string): Integer;
var
  I, Acc: Integer;
  InWord: Boolean;
begin
  Acc := 0;
  InWord := False;
  for I := 1 to Length(Text) do
      if Copy(Text, I, 1) = ' ' then
          InWord := False
      else if not InWord then
        begin
          InWord := True;
          Acc := Acc + 1;
        end;
  Result := Acc;
end;

function UniqueWordTotal(const Text: string): Integer;
var
  I, J, Acc: Integer;
  W, Prev: string;
  Duplicate: Boolean;
begin
  Acc := 0;
  for I := 0 to WordTotal(Text) - 1 do
    begin
      W := NthWord(Text, I);
      Duplicate := False;
      for J := 0 to I - 1 do
        begin
          Prev := NthWord(Text, J);
          if Prev = W then
            begin
              Duplicate := True;
              Break;
            end;
        end;
      if not Duplicate then
          Acc := Acc + 1;
    end;
  Result := Acc;
end;

function LongestWord(const Text: string): string;
var
  I: Integer;
  W, Best: string;
begin
  Best := '';
  for I := 0 to WordTotal(Text) - 1 do
    begin
      W := NthWord(Text, I);
      if Length(W) > Length(Best) then
          Best := W;
    end;
  Result := Best;
end;

function AverageWordLength100(const Text: string): Integer;
var
  I, TotalChars: Integer;
begin
  if WordTotal(Text) = 0 then
    begin
      Result := 0;
      Exit;
    end;
  TotalChars := 0;
  for I := 0 to WordTotal(Text) - 1 do
      TotalChars := TotalChars + Length(NthWord(Text, I));
  Result := TotalChars * 100 div WordTotal(Text);
end;

function LongWordCount(const Text: string; MinLength: Integer): Integer;
var
  I, Acc: Integer;
begin
  Acc := 0;
  for I := 0 to WordTotal(Text) - 1 do
      if Length(NthWord(Text, I)) >= MinLength then
          Acc := Acc + 1;
  Result := Acc;
end;

function ShortWordCount(const Text: string; MaxLength: Integer): Integer;
var
  I, Acc: Integer;
begin
  Acc := 0;
  for I := 0 to WordTotal(Text) - 1 do
      if Length(NthWord(Text, I)) <= MaxLength then
          Acc := Acc + 1;
  Result := Acc;
end;

end.
