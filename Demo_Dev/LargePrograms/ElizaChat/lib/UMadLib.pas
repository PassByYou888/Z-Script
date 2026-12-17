unit UMadLib;
{ Deterministic word substitution game used as a light warm-up exercise in the
  chat transcript. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UStr;

function MadLibStory(const Noun, Verb, Adjective, Animal: string): string;
function MadLibShort(const Noun, Verb, Adjective: string): string;
function ReverseMadLib(const Text: string): string;

implementation

function MadLibStory(const Noun, Verb, Adjective, Animal: string): string;
begin
  Result := 'Yesterday a {adj} {noun} decided to {verb} with a {animal}.';
  Result := ReplaceAllText(Result, '{adj}', Adjective);
  Result := ReplaceAllText(Result, '{noun}', Noun);
  Result := ReplaceAllText(Result, '{verb}', Verb);
  Result := ReplaceAllText(Result, '{animal}', Animal);
  Result := 'Yesterday a ' + Adjective + ' ' + Noun +
            ' decided to ' + Verb + ' with a ' + Animal + '.';
end;

function MadLibShort(const Noun, Verb, Adjective: string): string;
begin
  Result := 'The ' + Adjective + ' ' + Noun + ' likes to ' + Verb + '.';
end;

function ReverseMadLib(const Text: string): string;
begin
  Result := ReverseStr(Text);
end;

end.
