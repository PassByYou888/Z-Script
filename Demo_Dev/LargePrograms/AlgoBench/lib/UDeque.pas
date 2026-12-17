unit UDeque;
{ Double-ended queue over a circular 128-slot array. Both ends are O(1);
  head points at the front element and Count separates full from empty. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UStr;

type
  TDeque = record
    Head: Integer;
    Count: Integer;
    Items: array[0..127] of Integer;
  end;

procedure DequeInit(var D: TDeque);
procedure DequePushBack(var D; Value: Integer);
procedure DequePushFront(var D; Value: Integer);
function DequePopFront(var D): Integer;
function DequePopBack(var D): Integer;
function DequeFront(const D: TDeque): Integer;
function DequeBack(const D: TDeque): Integer;
function DequeCount(const D: TDeque): Integer;
function DequeToString(const D: TDeque): string;

implementation

procedure DequeInit(var D: TDeque);
begin
  D.Head := 0;
  D.Count := 0;
end;

procedure DequePushBack(var D; Value: Integer);
var
  Tail: Integer;
begin
  if D.Count >= 128 then
      Exit;
  Tail := D.Head + D.Count;
  if Tail >= 128 then
      Tail := Tail - 128;
  D.Items[Tail] := Value;
  D.Count := D.Count + 1;
end;

procedure DequePushFront(var D; Value: Integer);
begin
  if D.Count >= 128 then
      Exit;
  D.Head := D.Head - 1;
  if D.Head < 0 then
      D.Head := 127;
  D.Items[D.Head] := Value;
  D.Count := D.Count + 1;
end;

function DequePopFront(var D): Integer;
begin
  Result := -1;
  if D.Count = 0 then
      Exit;
  Result := D.Items[D.Head];
  D.Head := D.Head + 1;
  if D.Head >= 128 then
      D.Head := 0;
  D.Count := D.Count - 1;
end;

function DequePopBack(var D): Integer;
var
  Tail: Integer;
begin
  Result := -1;
  if D.Count = 0 then
      Exit;
  Tail := D.Head + D.Count - 1;
  if Tail >= 128 then
      Tail := Tail - 128;
  Result := D.Items[Tail];
  D.Count := D.Count - 1;
end;

function DequeFront(const D: TDeque): Integer;
begin
  if D.Count = 0 then
      Result := -1
  else
      Result := D.Items[D.Head];
end;

function DequeBack(const D: TDeque): Integer;
var
  Tail: Integer;
begin
  if D.Count = 0 then
    begin
      Result := -1;
      Exit;
    end;
  Tail := D.Head + D.Count - 1;
  if Tail >= 128 then
      Tail := Tail - 128;
  Result := D.Items[Tail];
end;

function DequeCount(const D: TDeque): Integer;
begin
  Result := D.Count;
end;

function DequeToString(const D: TDeque): string;
var
  I, P: Integer;
  S: string;
begin
  S := '';
  for I := 0 to D.Count - 1 do
    begin
      P := D.Head + I;
      if P >= 128 then
          P := P - 128;
      if S <> '' then
          S := S + ' ';
      S := S + IntToStr(D.Items[P]);
    end;
  if S = '' then
      Result := '(empty)'
  else
      Result := S;
end;

end.
