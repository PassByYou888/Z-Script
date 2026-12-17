unit UResponses;
{ The response bank. Every topic has three variants so repeated input does not
  produce the identical sentence twice in a row. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

function ResponseFor(const Topic: string; Variant: Integer): string;
function FallbackFor(Variant: Integer): string;
function GreetingText: string;
function ClosingText: string;
function TopicHint(const Topic: string): string;

implementation

function V3(A, B, C: string; Variant: Integer): string;
begin
  if Variant mod 3 = 0 then
      Result := A
  else if Variant mod 3 = 1 then
      Result := B
  else
      Result := C;
end;

function ResponseFor(const Topic: string; Variant: Integer): string;
begin
  if Topic = 'happy' then
      Result := V3('How long have you been happy?',
                   'What made you feel happy today?',
                   'Do you often feel this good?', Variant)
  else if Topic = 'sad' then
      Result := V3('I am sorry you feel sad. What is on your mind?',
                   'How long have you felt this way?',
                   'Tell me what made you sad.', Variant)
  else if Topic = 'angry' then
      Result := V3('What made you angry?',
                   'Does the anger feel close to the surface?',
                   'Who or what is the anger aimed at?', Variant)
  else if Topic = 'feel' then
      Result := V3('Tell me more about that feeling.',
                   'When did you first notice it?',
                   'What does the feeling remind you of?', Variant)
  else if Topic = 'think' then
      Result := V3('Why do you think that is so?',
                   'Does that thought come back often?',
                   'What would change if you thought otherwise?', Variant)
  else if Topic = 'want' then
      Result := V3('What would having it mean to you?',
                   'How long have you wanted that?',
                   'What stands in the way?', Variant)
  else if Topic = 'need' then
      Result := V3('What do you need most right now?',
                   'Who could help you with that need?',
                   'Is the need urgent or long term?', Variant)
  else if Topic = 'cannot' then
      Result := V3('What makes it feel impossible?',
                   'Has there been a time you could?',
                   'What would a small first step look like?', Variant)
  else if Topic = 'mother' then
      Result := V3('Tell me more about your mother.',
                   'How does your mother fit into this?',
                   'What is your mother like?', Variant)
  else if Topic = 'father' then
      Result := V3('Tell me more about your father.',
                   'How does your father fit into this?',
                   'What is your father like?', Variant)
  else if Topic = 'family' then
      Result := V3('Family can be complicated. Who are you closest to?',
                   'How does your family react to this?',
                   'What role does your family play?', Variant)
  else if Topic = 'friend' then
      Result := V3('Tell me about your friend.',
                   'How long have you known this friend?',
                   'What does this friend mean to you?', Variant)
  else if Topic = 'job' then
      Result := V3('How do you feel about your job?',
                   'What part of the job is hardest?',
                   'Does the job leave you time for yourself?', Variant)
  else if Topic = 'school' then
      Result := V3('What is school like for you?',
                   'Which subject matters most right now?',
                   'Do you feel seen at school?', Variant)
  else if Topic = 'dream' then
      Result := V3('What did you dream about?',
                   'Does the dream stay with you after waking?',
                   'What feeling did the dream leave behind?', Variant)
  else if Topic = 'fear' then
      Result := V3('What are you afraid might happen?',
                   'How do you cope with the fear?',
                   'When is the fear strongest?', Variant)
  else if Topic = 'because' then
      Result := V3('Is that the only reason?',
                   'What else contributes to it?',
                   'Does that explanation satisfy you?', Variant)
  else if Topic = 'always' then
      Result := V3('Always is a strong word. Can you give an example?',
                   'Has there ever been an exception?',
                   'What would it take to break the pattern?', Variant)
  else if Topic = 'never' then
      Result := V3('Never is a strong word. Is that literally true?',
                   'What would you like to happen instead?',
                   'Who told you it would never happen?', Variant)
  else if Topic = 'sorry' then
      Result := V3('There is no need to apologise here.',
                   'What are you sorry about?',
                   'Apologies are fine, but what lies underneath?', Variant)
  else if Topic = 'yes' then
      Result := V3('I see. Can you say more?',
                   'Why do you answer yes so quickly?',
                   'What does yes mean in this context?', Variant)
  else if Topic = 'no' then
      Result := V3('Why not?',
                   'What would make it a yes?',
                   'Is no a firm boundary or a habit?', Variant)
  else if Topic = 'hello' then
      Result := V3('Hello. What would you like to talk about?',
                   'Hi there. How are you feeling today?',
                   'Hello. Tell me what is on your mind.', Variant)
  else if Topic = 'computer' then
      Result := V3('Do computers make you feel understood?',
                   'What do you think about machines that talk?',
                   'Does talking to a program feel strange?', Variant)
  else if Topic = 'help' then
      Result := V3('What kind of help would be useful?',
                   'Who else could you ask for help?',
                   'What have you already tried?', Variant)
  else
      Result := FallbackFor(Variant);
end;

function FallbackFor(Variant: Integer): string;
begin
  Result := V3('Please go on.',
               'What does that suggest to you?',
               'How does that make you feel?', Variant);
end;

function GreetingText: string;
begin
  Result := 'ELIZA-style consultation started. Type statements or questions.';
end;

function ClosingText: string;
begin
  Result := 'Session ended. The transcript is printed below.';
end;

function TopicHint(const Topic: string): string;
begin
  if Topic = 'unknown' then
      Result := 'no keyword'
  else
      Result := 'topic=' + Topic;
end;

end.
