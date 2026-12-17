unit UPronoun;
{ Pronoun reflection: turn the user's first person statement into a second
  person question fragment, the classic ELIZA transformation. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UStr;

function ReflectWord(const W: string): string;
function ReflectText(const S: string): string;

implementation

function ReflectWord(const W: string): string;
begin
  if W = 'i' then
      Result := 'you'
  else if W = 'me' then
      Result := 'you'
  else if W = 'my' then
      Result := 'your'
  else if W = 'mine' then
      Result := 'yours'
  else if W = 'am' then
      Result := 'are'
  else if W = 'myself' then
      Result := 'yourself'
  else if W = 'we' then
      Result := 'you'
  else if W = 'our' then
      Result := 'your'
  else if W = 'ours' then
      Result := 'yours'
  else if W = 'you' then
      Result := 'me'
  else if W = 'your' then
      Result := 'my'
  else if W = 'yours' then
      Result := 'mine'
  else
      Result := W;
end;

function ReflectText(const S: string): string;
var
  I: Integer;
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
              if Result <> '' then
                  Result := Result + ' ';
              Result := Result + ReflectWord(Token);
              Token := '';
            end;
        end
      else
          Token := Token + Copy(S, I, 1);
    end;
end;

end.
