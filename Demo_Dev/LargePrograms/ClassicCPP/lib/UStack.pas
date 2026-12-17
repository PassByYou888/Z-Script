unit UStack;
{ Array-backed LIFO stack with a fixed capacity of 128 entries. Classic
  push/pop/peek; pop returns -1 when empty. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UStr;

type
  TStack = record
    Top: Integer;
    Items: array[0..127] of Integer;
  end;

procedure StackInit(var S: TStack);
procedure StackPush(var S; Value: Integer);
function StackPop(var S): Integer;
function StackPeek(const S: TStack): Integer;
function StackCount(const S: TStack): Integer;
function StackEmpty(const S: TStack): Boolean;
function StackToString(const S: TStack): string;

implementation

procedure StackInit(var S: TStack);
begin
  S.Top := -1;
end;

procedure StackPush(var S; Value: Integer);
begin
  if S.Top >= 127 then
      Exit;
  S.Top := S.Top + 1;
  S.Items[S.Top] := Value;
end;

function StackPop(var S): Integer;
begin
  Result := -1;
  if S.Top < 0 then
      Exit;
  Result := S.Items[S.Top];
  S.Top := S.Top - 1;
end;

function StackPeek(const S: TStack): Integer;
begin
  if S.Top < 0 then
      Result := -1
  else
      Result := S.Items[S.Top];
end;

function StackCount(const S: TStack): Integer;
begin
  Result := S.Top + 1;
end;

function StackEmpty(const S: TStack): Boolean;
begin
  Result := S.Top < 0;
end;

function StackToString(const S: TStack): string;
var
  I: Integer;
  T: string;
begin
  T := '';
  for I := 0 to S.Top do
    begin
      if T <> '' then
          T := T + ' ';
      T := T + IntToStr(S.Items[I]);
    end;
  if T = '' then
      Result := '(empty)'
  else
      Result := T;
end;

end.
