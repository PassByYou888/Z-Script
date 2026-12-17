unit UKeyword;
{ Keyword table and ranking. Ranks follow the ELIZA convention: the first
  matching keyword in the table wins, so specific phrases are placed first.
  Parallel arrays are used because the script runtime indexes arrays of
  scalars far more reliably than arrays of records. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

type
  TKeywordTable = record
    Count: Integer;
    Words: array[0..31] of string;
    Topics: array[0..31] of string;
    Ranks: array[0..31] of Integer;
  end;

procedure KeywordsInit(var K: TKeywordTable);
function KeywordFind(const K: TKeywordTable; const Text: string): Integer;
function KeywordWord(const K: TKeywordTable; AIndex: Integer): string;
function KeywordTopic(const K: TKeywordTable; AIndex: Integer): string;
function KeywordCount(const K: TKeywordTable): Integer;

implementation

uses UStr;

procedure AddKeyword(var K: TKeywordTable; const Word, Topic: string; Rank: Integer);
begin
  if K.Count >= 32 then
      Exit;
  K.Words[K.Count] := Word;
  K.Topics[K.Count] := Topic;
  K.Ranks[K.Count] := Rank;
  K.Count := K.Count + 1;
end;

procedure KeywordsInit(var K: TKeywordTable);
begin
  K.Count := 0;
  AddKeyword(K, 'i am happy', 'happy', 100);
  AddKeyword(K, 'i am sad', 'sad', 100);
  AddKeyword(K, 'i am angry', 'angry', 100);
  AddKeyword(K, 'i feel', 'feel', 90);
  AddKeyword(K, 'i think', 'think', 80);
  AddKeyword(K, 'i want', 'want', 80);
  AddKeyword(K, 'i need', 'need', 80);
  AddKeyword(K, 'i cannot', 'cannot', 80);
  AddKeyword(K, 'my mother', 'mother', 70);
  AddKeyword(K, 'my father', 'father', 70);
  AddKeyword(K, 'my family', 'family', 70);
  AddKeyword(K, 'my friend', 'friend', 70);
  AddKeyword(K, 'my job', 'job', 60);
  AddKeyword(K, 'my school', 'school', 60);
  AddKeyword(K, 'my dream', 'dream', 60);
  AddKeyword(K, 'my fear', 'fear', 60);
  AddKeyword(K, 'because', 'because', 50);
  AddKeyword(K, 'always', 'always', 40);
  AddKeyword(K, 'never', 'never', 40);
  AddKeyword(K, 'sorry', 'sorry', 30);
  AddKeyword(K, 'yes', 'yes', 20);
  AddKeyword(K, 'no', 'no', 20);
  AddKeyword(K, 'hello', 'hello', 10);
  AddKeyword(K, 'computer', 'computer', 10);
  AddKeyword(K, 'dream', 'dream', 10);
  AddKeyword(K, 'help', 'help', 10);
end;

function KeywordFind(const K: TKeywordTable; const Text: string): Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to K.Count - 1 do
      if ContainsText(Text, K.Words[I]) then
        begin
          Result := I;
          Exit;
        end;
end;

function KeywordWord(const K: TKeywordTable; AIndex: Integer): string;
begin
  if (AIndex < 0) or (AIndex >= K.Count) then
      Result := ''
  else
      Result := K.Words[AIndex];
end;

function KeywordTopic(const K: TKeywordTable; AIndex: Integer): string;
begin
  if (AIndex < 0) or (AIndex >= K.Count) then
      Result := 'unknown'
  else
      Result := K.Topics[AIndex];
end;

function KeywordCount(const K: TKeywordTable): Integer;
begin
  Result := K.Count;
end;

end.
