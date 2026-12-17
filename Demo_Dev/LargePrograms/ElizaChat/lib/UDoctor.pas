unit UDoctor;
{ The dialogue engine. It ties normalisation, keyword lookup, wildcard
  patterns, pronoun reflection, memory and the response bank together. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UStr, UTextNorm, UKeyword, UPattern, UPronoun, UResponses, UMemory,
     UTranscript, USentiment, UWordStats;

type
  TSession = record
    Memory: TMemory;
    Log: TTranscript;
    Keywords: TKeywordTable;
    Turn: Integer;
    LastTopic: string;
    LastMood: string;
  end;

procedure DoctorInit(var S: TSession);
function DoctorRespond(var S: TSession; const Input: string): string;
function DoctorAnalyse(const Input: string): string;

implementation

procedure DoctorInit(var S: TSession);
begin
  MemClear(S.Memory);
  TranscriptClear(S.Log);
  KeywordsInit(S.Keywords);
  S.Turn := 0;
  S.LastTopic := '';
  S.LastMood := 'neutral';
end;

function PatternReply(const Norm: string; Variant: Integer): string;
var
  Star, Reflected: string;
begin
  Result := '';
  if MatchPattern(Norm, 'i am *') then
    begin
      Star := StarText(Norm, 'i am *');
      Reflected := ReflectText(Star);
      if Variant mod 2 = 0 then
          Result := 'How long have you been ' + Reflected + '?'
      else
          Result := 'Why do you think you are ' + Reflected + '?';
      Exit;
    end;
  if MatchPattern(Norm, 'i feel *') then
    begin
      Star := StarText(Norm, 'i feel *');
      Result := 'What does feeling ' + ReflectText(Star) + ' bring up for you?';
      Exit;
    end;
  if MatchPattern(Norm, 'i want *') then
    begin
      Star := StarText(Norm, 'i want *');
      Result := 'What would it mean to you to have ' + ReflectText(Star) + '?';
      Exit;
    end;
  if MatchPattern(Norm, 'i cannot *') then
    begin
      Star := StarText(Norm, 'i cannot *');
      Result := 'What would help you ' + ReflectText(Star) + '?';
      Exit;
    end;
end;

function DoctorRespond(var S: TSession; const Input: string): string;
var
  Norm, Topic, Star: string;
  K: Integer;
  Reply: string;
begin
  S.Turn := S.Turn + 1;
  Norm := NormalizeText(ExpandContractions(LowerStr(Input)));
  S.LastMood := MoodLabel(Norm);
  K := KeywordFind(S.Keywords, Norm);
  Topic := KeywordTopic(S.Keywords, K);
  S.LastTopic := Topic;
  if Topic <> 'unknown' then
      MemPush(S.Memory, Topic);
  TranscriptAdd(S.Log, 'USER: ' + Input);
  Reply := PatternReply(Norm, S.Turn);
  if Reply = '' then
    begin
      if EndsWithQuestion(Input) then
        begin
          if S.Turn mod 2 = 0 then
              Reply := 'Why do you ask that?'
          else
              Reply := 'What would a good answer look like to you?';
          Topic := 'question';
        end
      else if Topic <> 'unknown' then
          Reply := ResponseFor(Topic, S.Turn)
      else if MemDepth(S.Memory) > 0 then
          Reply := 'Earlier you mentioned ' + MemPeek(S.Memory) + '. Tell me more.'
      else
          Reply := FallbackFor(S.Turn);
    end;
  TranscriptAdd(S.Log, 'ELIZA: ' + Reply);
  Result := Reply;
end;

function DoctorAnalyse(const Input: string): string;
var
  Norm: string;
begin
  Norm := NormalizeText(ExpandContractions(LowerStr(Input)));
  Result := 'mood=' + MoodLabel(Norm) +
            ' words=' + IntToStr(WordTotal(Norm)) +
            ' long=' + IntToStr(LongWordCount(Norm, 5)) +
            ' sentiment=' + IntToStr(SentimentScore(Norm));
end;

end.
