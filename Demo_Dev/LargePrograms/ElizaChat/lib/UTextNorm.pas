unit UTextNorm;
{ Text normalisation for the chat program: case folding, punctuation removal,
  whitespace collapsing and contraction expansion. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UStr;

function NormalizeText(const S: string): string;
function CollapseSpaces(const S: string): string;
function StripPunctuation(const S: string): string;
function ExpandContractions(const S: string): string;
function IsQuestion(const S: string): Boolean;
function SentenceCase(const S: string): string;
function EndsWithQuestion(const S: string): Boolean;
function FirstSentence(const S: string): string;
function RemoveWords(const S, Word: string): string;

implementation

function CollapseSpaces(const S: string): string;
var
  I: Integer;
  LastSpace: Boolean;
begin
  Result := '';
  LastSpace := True;
  for I := 1 to Length(S) do
    begin
      if Copy(S, I, 1) = ' ' then
        begin
          if not LastSpace then
              Result := Result + ' ';
          LastSpace := True;
        end
      else
        begin
          Result := Result + Copy(S, I, 1);
          LastSpace := False;
        end;
    end;
  Result := TrimBoth(Result);
end;

function StripPunctuation(const S: string): string;
var
  I: Integer;
  Ch: string;
begin
  Result := '';
  for I := 1 to Length(S) do
    begin
      Ch := Copy(S, I, 1);
      if (Ch = '.') or (Ch = ',') or (Ch = '!') or (Ch = '?') or
         (Ch = ';') or (Ch = ':') or (Ch = '"') or (Ch = '''') or
         (Ch = '(') or (Ch = ')') or (Ch = '-') then
          Result := Result + ' '
      else
          Result := Result + Ch;
    end;
end;

function NormalizeText(const S: string): string;
begin
  Result := LowerStr(StripPunctuation(S));
  Result := CollapseSpaces(Result);
end;

function ExpandContractions(const S: string): string;
begin
  Result := S;
  Result := ReplaceAllText(Result, 'i m', 'i am');
  Result := ReplaceAllText(Result, 'i ve', 'i have');
  Result := ReplaceAllText(Result, 'i ll', 'i will');
  Result := ReplaceAllText(Result, 'can t', 'cannot');
  Result := ReplaceAllText(Result, 'don t', 'do not');
  Result := ReplaceAllText(Result, 'doesn t', 'does not');
  Result := ReplaceAllText(Result, 'didn t', 'did not');
  Result := ReplaceAllText(Result, 'won t', 'will not');
  Result := ReplaceAllText(Result, 'isn t', 'is not');
  Result := ReplaceAllText(Result, 'aren t', 'are not');
  Result := ReplaceAllText(Result, 'you re', 'you are');
  Result := ReplaceAllText(Result, 'it s', 'it is');
end;

function IsQuestion(const S: string): Boolean;
begin
  Result := Pos('?', S) > 0;
end;

function EndsWithQuestion(const S: string): Boolean;
begin
  Result := False;
  if TrimBoth(S) = '' then
      Exit;
  Result := Copy(TrimBoth(S), Length(TrimBoth(S)), 1) = '?';
end;

function SentenceCase(const S: string): string;
begin
  Result := S;
  if S <> '' then
      Result := UpperStr(Copy(S, 1, 1)) + Copy(S, 2, Length(S) - 1);
end;

function FirstSentence(const S: string): string;
var
  P: Integer;
begin
  P := Pos('.', S);
  if P = 0 then
      Result := S
  else
      Result := Copy(S, 1, P - 1);
end;

function RemoveWords(const S, Word: string): string;
var
  I, P: Integer;
  Token: string;
begin
  Result := '';
  Token := '';
  for I := 1 to Length(S) + 1 do
    begin
      if (I > Length(S)) or (Copy(S, I, 1) = ' ') then
        begin
          if Token <> '' then
            begin
              if LowerStr(Token) <> LowerStr(Word) then
                begin
                  if Result <> '' then
                      Result := Result + ' ';
                  Result := Result + Token;
                end;
              Token := '';
            end;
        end
      else
          Token := Token + Copy(S, I, 1);
    end;
end;

end.
