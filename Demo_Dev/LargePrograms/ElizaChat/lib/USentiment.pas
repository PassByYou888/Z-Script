unit USentiment;
{ Tiny lexicon based sentiment score. Positive and negative counts are
  weighted so a sentence with "not happy" still leans negative. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UStr;

function PositiveCount(const Text: string): Integer;
function NegativeCount(const Text: string): Integer;
function SentimentScore(const Text: string): Integer;
function MoodLabel(const Text: string): string;
function HasNegation(const Text: string): Boolean;

implementation

function PositiveCount(const Text: string): Integer;
var
  Acc: Integer;
begin
  Acc := 0;
  if ContainsText(Text, 'happy') then Acc := Acc + 1;
  if ContainsText(Text, 'good') then Acc := Acc + 1;
  if ContainsText(Text, 'great') then Acc := Acc + 1;
  if ContainsText(Text, 'love') then Acc := Acc + 1;
  if ContainsText(Text, 'like') then Acc := Acc + 1;
  if ContainsText(Text, 'hope') then Acc := Acc + 1;
  if ContainsText(Text, 'calm') then Acc := Acc + 1;
  if ContainsText(Text, 'proud') then Acc := Acc + 1;
  if ContainsText(Text, 'excited') then Acc := Acc + 1;
  if ContainsText(Text, 'grateful') then Acc := Acc + 1;
  Result := Acc;
end;

function NegativeCount(const Text: string): Integer;
var
  Acc: Integer;
begin
  Acc := 0;
  if ContainsText(Text, 'sad') then Acc := Acc + 1;
  if ContainsText(Text, 'angry') then Acc := Acc + 1;
  if ContainsText(Text, 'afraid') then Acc := Acc + 1;
  if ContainsText(Text, 'fear') then Acc := Acc + 1;
  if ContainsText(Text, 'hate') then Acc := Acc + 1;
  if ContainsText(Text, 'lonely') then Acc := Acc + 1;
  if ContainsText(Text, 'tired') then Acc := Acc + 1;
  if ContainsText(Text, 'worried') then Acc := Acc + 1;
  if ContainsText(Text, 'hurt') then Acc := Acc + 1;
  if ContainsText(Text, 'bad') then Acc := Acc + 1;
  Result := Acc;
end;

function HasNegation(const Text: string): Boolean;
begin
  Result := ContainsText(Text, 'not ') or ContainsText(Text, 'never') or
            ContainsText(Text, 'no ');
end;

function SentimentScore(const Text: string): Integer;
begin
  Result := PositiveCount(Text) - NegativeCount(Text);
  if HasNegation(Text) then
      Result := -Result - 1;
end;

function MoodLabel(const Text: string): string;
var
  Score: Integer;
begin
  Score := SentimentScore(Text);
  if Score > 0 then
      Result := 'positive'
  else if Score < 0 then
      Result := 'negative'
  else
      Result := 'neutral';
end;

end.
