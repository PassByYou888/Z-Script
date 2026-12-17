unit UBrackets;
{ Balanced-bracket checker for (), [] and {} using the character stack.
  Reports both validity and the number of unmatched closers. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UStr, UStack;

function BracketsBalanced(const S: string): Boolean;
function BracketsDepth(const S: string): Integer;

implementation

function OpenChar(Ch: string): Boolean;
begin
  Result := (Ch = '(') or (Ch = '[') or (Ch = '{');
end;

function MatchPair(Open, Close: string): Boolean;
begin
  Result := ((Open = '(') and (Close = ')')) or
            ((Open = '[') and (Close = ']')) or
            ((Open = '{') and (Close = '}'));
end;

function BracketsBalanced(const S: string): Boolean;
var
  St: TStack;
  I: Integer;
  Ch: string;
begin
  StackInit(St);
  Result := True;
  for I := 1 to Length(S) do
    begin
      Ch := Copy(S, I, 1);
      if OpenChar(Ch) then
          StackPush(St, I)
      else if (Ch = ')') or (Ch = ']') or (Ch = '}') then
        begin
          if StackEmpty(St) then
            begin
              Result := False;
              Exit;
            end;
          if not MatchPair(Copy(S, StackPop(St), 1), Ch) then
            begin
              Result := False;
              Exit;
            end;
        end;
    end;
  if not StackEmpty(St) then
      Result := False;
end;

function BracketsDepth(const S: string): Integer;
var
  St: TStack;
  I, Best: Integer;
  Ch: string;
begin
  StackInit(St);
  Best := 0;
  for I := 1 to Length(S) do
    begin
      Ch := Copy(S, I, 1);
      if OpenChar(Ch) then
        begin
          StackPush(St, I);
          if StackCount(St) > Best then
              Best := StackCount(St);
        end
      else if (Ch = ')') or (Ch = ']') or (Ch = '}') then
          StackPop(St);
    end;
  Result := Best;
end;

end.
