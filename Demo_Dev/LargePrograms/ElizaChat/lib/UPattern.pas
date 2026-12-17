unit UPattern;
{ Single wildcard pattern matching. A pattern such as "i am *" matches any
  suffix and StarText returns the captured part. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UStr;

function MatchPattern(const Text, Pattern: string): Boolean;
function StarText(const Text, Pattern: string): string;
function HasStar(const Pattern: string): Boolean;
function FillStar(const Template, Star: string): string;

implementation

function HasStar(const Pattern: string): Boolean;
begin
  Result := Pos('*', Pattern) > 0;
end;

function MatchPattern(const Text, Pattern: string): Boolean;
var
  P, Before, After: string;
begin
  Result := False;
  if Pattern = '' then
    begin
      Result := Text = '';
      Exit;
    end;
  if not HasStar(Pattern) then
    begin
      Result := Text = Pattern;
      Exit;
    end;
  P := Copy(Pattern, 1, Pos('*', Pattern) - 1);
  Before := Copy(Text, 1, Length(P));
  if Before <> P then
      Exit;
  After := Copy(Pattern, Pos('*', Pattern) + 1, Length(Pattern) - Pos('*', Pattern));
  if After = '' then
    begin
      Result := True;
      Exit;
    end;
  Result := (Length(Text) >= Length(P) + Length(After)) and
            (Copy(Text, Length(Text) - Length(After) + 1, Length(After)) = After);
end;

function StarText(const Text, Pattern: string): string;
var
  P, After: string;
  StartPos, EndPos: Integer;
begin
  Result := '';
  if not MatchPattern(Text, Pattern) then
      Exit;
  P := Copy(Pattern, 1, Pos('*', Pattern) - 1);
  After := Copy(Pattern, Pos('*', Pattern) + 1, Length(Pattern) - Pos('*', Pattern));
  StartPos := Length(P) + 1;
  EndPos := Length(Text) - Length(After);
  if EndPos < StartPos then
      Exit;
  Result := Copy(Text, StartPos, EndPos - StartPos + 1);
end;

function FillStar(const Template, Star: string): string;
var
  P: Integer;
begin
  P := Pos('*', Template);
  if P = 0 then
    begin
      Result := Template;
      Exit;
    end;
  Result := Copy(Template, 1, P - 1) + Star +
            Copy(Template, P + 1, Length(Template) - P);
end;

end.
