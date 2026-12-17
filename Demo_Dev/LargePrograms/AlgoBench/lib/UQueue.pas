unit UQueue;
{ Circular FIFO queue over a 128-slot array. Head walks forward and wraps,
  Count distinguishes full from empty. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UStr;

type
  TQueue = record
    Head: Integer;
    Count: Integer;
    Items: array[0..127] of Integer;
  end;

procedure QueueInit(var Q: TQueue);
procedure QueuePush(var Q; Value: Integer);
function QueuePop(var Q): Integer;
function QueueFront(const Q: TQueue): Integer;
function QueueCount(const Q: TQueue): Integer;
function QueueEmpty(const Q: TQueue): Boolean;
function QueueToString(const Q: TQueue): string;

implementation

procedure QueueInit(var Q: TQueue);
begin
  Q.Head := 0;
  Q.Count := 0;
end;

procedure QueuePush(var Q; Value: Integer);
var
  Tail: Integer;
begin
  if Q.Count >= 128 then
      Exit;
  Tail := Q.Head + Q.Count;
  if Tail >= 128 then
      Tail := Tail - 128;
  Q.Items[Tail] := Value;
  Q.Count := Q.Count + 1;
end;

function QueuePop(var Q): Integer;
begin
  Result := -1;
  if Q.Count = 0 then
      Exit;
  Result := Q.Items[Q.Head];
  Q.Head := Q.Head + 1;
  if Q.Head >= 128 then
      Q.Head := 0;
  Q.Count := Q.Count - 1;
end;

function QueueFront(const Q: TQueue): Integer;
begin
  if Q.Count = 0 then
      Result := -1
  else
      Result := Q.Items[Q.Head];
end;

function QueueCount(const Q: TQueue): Integer;
begin
  Result := Q.Count;
end;

function QueueEmpty(const Q: TQueue): Boolean;
begin
  Result := Q.Count = 0;
end;

function QueueToString(const Q: TQueue): string;
var
  I, P: Integer;
  S: string;
begin
  S := '';
  for I := 0 to Q.Count - 1 do
    begin
      P := Q.Head + I;
      if P >= 128 then
          P := P - 128;
      if S <> '' then
          S := S + ' ';
      S := S + IntToStr(Q.Items[P]);
    end;
  if S = '' then
      Result := '(empty)'
  else
      Result := S;
end;

end.
