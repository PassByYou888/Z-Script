unit ULexer;
{ Tokenizer for the TinyLang interpreter. Token kinds are plain integers:
  0 EOF, 1 number, 2 identifier, 3 '+', 4 '-', 5 '*', 6 '/', 7 '(', 8 ')',
  9 '=', 10 print, 11 if, 12 while, 13 begin, 14 end, 15 ';', 16 '<',
  17 '>', 18 then, 19 else, 20 do. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

type
  TLexer = record
    Src: string;
    Cursor: Integer;
    Kind: Integer;
    Number: Integer;
    Ident: string;
    ErrorText: string;
  end;

procedure LexInit(var L: TLexer; const ASource: string);
procedure LexNext(var L: TLexer);
function LexKindOf(const L: TLexer): Integer;
function LexNumberOf(const L: TLexer): Integer;
function LexIdentOf(const L: TLexer): string;
function LexAtEnd(const L: TLexer): Boolean;
function LexErrorOf(const L: TLexer): string;
function LexTokenName(Kind: Integer): string;

implementation

uses UStr;

procedure LexInit(var L: TLexer; const ASource: string);
var
  Local: string;
begin
  Local := ASource;
  L.Src := Local;
  L.Cursor := 1;
  L.Kind := 0;
  L.Number := 0;
  L.Ident := '';
  L.ErrorText := '';
  LexNext(L);
end;

procedure LexNext(var L: TLexer);
var
  Ch: string;
  StartPos: Integer;
  Digits: string;
  Probe: Integer;
  Token: string;
  LowerToken: string;
begin
  L.Kind := 0;
  L.Number := 0;
  L.Ident := '';
  while (L.Cursor <= Length(L.Src)) and (Copy(L.Src, L.Cursor, 1) = ' ') do
      L.Cursor := L.Cursor + 1;
  if L.Cursor > Length(L.Src) then
    begin
      L.Kind := 0;
      Exit;
    end;
  Ch := Copy(L.Src, L.Cursor, 1);
  Probe := Pos(Ch, '0123456789');
  if Probe > 0 then
    begin
      Digits := '';
      while (L.Cursor <= Length(L.Src)) and
            (Pos(Copy(L.Src, L.Cursor, 1), '0123456789') > 0) do
        begin
          Digits := Digits + Copy(L.Src, L.Cursor, 1);
          L.Cursor := L.Cursor + 1;
        end;
      L.Kind := 1;
      L.Number := StrToInt(Digits);
      Exit;
    end;
  if ((Ch >= 'a') and (Ch <= 'z')) or ((Ch >= 'A') and (Ch <= 'Z')) then
    begin
      StartPos := L.Cursor;
      while (L.Cursor <= Length(L.Src)) and
            (((Copy(L.Src, L.Cursor, 1) >= 'a') and (Copy(L.Src, L.Cursor, 1) <= 'z')) or
             ((Copy(L.Src, L.Cursor, 1) >= 'A') and (Copy(L.Src, L.Cursor, 1) <= 'Z')) or
             ((Copy(L.Src, L.Cursor, 1) >= '0') and (Copy(L.Src, L.Cursor, 1) <= '9')) or
             (Copy(L.Src, L.Cursor, 1) = '_')) do
          L.Cursor := L.Cursor + 1;
      Token := Copy(L.Src, StartPos, L.Cursor - StartPos);
      LowerToken := LowerStr(Token);
      L.Ident := LowerToken;
      if L.Ident = 'print' then
          L.Kind := 10
      else if L.Ident = 'if' then
          L.Kind := 11
      else if L.Ident = 'while' then
          L.Kind := 12
      else if L.Ident = 'begin' then
          L.Kind := 13
      else if L.Ident = 'end' then
          L.Kind := 14
      else if L.Ident = 'then' then
          L.Kind := 18
      else if L.Ident = 'else' then
          L.Kind := 19
      else if L.Ident = 'do' then
          L.Kind := 20
      else
          L.Kind := 2;
      Exit;
    end;
  L.Cursor := L.Cursor + 1;
  if Ch = '+' then L.Kind := 3
  else if Ch = '-' then L.Kind := 4
  else if Ch = '*' then L.Kind := 5
  else if Ch = '/' then L.Kind := 6
  else if Ch = '(' then L.Kind := 7
  else if Ch = ')' then L.Kind := 8
  else if Ch = '=' then L.Kind := 9
  else if Ch = ';' then L.Kind := 15
  else if Ch = '<' then L.Kind := 16
  else if Ch = '>' then L.Kind := 17
  else
    begin
      L.Kind := 0;
      L.ErrorText := 'unexpected character: ' + Ch;
    end;
end;

function LexKindOf(const L: TLexer): Integer;
begin
  Result := L.Kind;
end;

function LexNumberOf(const L: TLexer): Integer;
begin
  Result := L.Number;
end;

function LexIdentOf(const L: TLexer): string;
begin
  Result := L.Ident;
end;

function LexAtEnd(const L: TLexer): Boolean;
begin
  Result := L.Kind = 0;
end;

function LexErrorOf(const L: TLexer): string;
begin
  Result := L.ErrorText;
end;

function LexTokenName(Kind: Integer): string;
begin
  if Kind = 0 then Result := 'EOF'
  else if Kind = 1 then Result := 'NUMBER'
  else if Kind = 2 then Result := 'IDENT'
  else if Kind = 3 then Result := '+'
  else if Kind = 4 then Result := '-'
  else if Kind = 5 then Result := '*'
  else if Kind = 6 then Result := '/'
  else if Kind = 7 then Result := '('
  else if Kind = 8 then Result := ')'
  else if Kind = 9 then Result := '='
  else if Kind = 10 then Result := 'print'
  else if Kind = 11 then Result := 'if'
  else if Kind = 12 then Result := 'while'
  else if Kind = 13 then Result := 'begin'
  else if Kind = 14 then Result := 'end'
  else if Kind = 15 then Result := ';'
  else if Kind = 16 then Result := '<'
  else if Kind = 17 then Result := '>'
  else if Kind = 18 then Result := 'then'
  else if Kind = 19 then Result := 'else'
  else if Kind = 20 then Result := 'do'
  else Result := '?';
end;

end.
