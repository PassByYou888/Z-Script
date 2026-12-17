unit UDList;
{ Doubly linked list with a head and tail, array slots and explicit free
  chain. Supports O(1) push/pop at both ends and value removal. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UStr;

type
  TDList = record
    Head: Integer;
    Tail: Integer;
    Count: Integer;
    FreeHead: Integer;
    Nexts: array[0..127] of Integer;
    Prevs: array[0..127] of Integer;
    Data: array[0..127] of Integer;
  end;

procedure DListInit(var D: TDList);
function DListNew(var D; Value: Integer): Integer;
procedure DListPushFront(var D; Value: Integer);
procedure DListPushBack(var D; Value: Integer);
function DListPopFront(var D): Integer;
function DListPopBack(var D): Integer;
function DListRemove(var D; Value: Integer): Boolean;
function DListLength(const D: TDList): Integer;
function DListToString(const D: TDList): string;
function DListBackString(const D: TDList): string;

implementation

procedure DListInit(var D: TDList);
var
  I: Integer;
begin
  D.Head := -1;
  D.Tail := -1;
  D.Count := 0;
  D.FreeHead := 1;
  for I := 0 to 127 do
    begin
      D.Nexts[I] := -1;
      D.Prevs[I] := -1;
      D.Data[I] := 0;
    end;
  for I := 1 to 126 do
      D.Nexts[I] := I + 1;
  D.Nexts[127] := -1;
end;

function DListNew(var D; Value: Integer): Integer;
begin
  Result := D.FreeHead;
  if Result < 0 then
    begin
      Result := -1;
      Exit;
    end;
  D.FreeHead := D.Nexts[Result];
  D.Nexts[Result] := -1;
  D.Prevs[Result] := -1;
  D.Data[Result] := Value;
end;

procedure DListPushFront(var D; Value: Integer);
var
  N: Integer;
begin
  N := DListNew(D, Value);
  if N < 0 then
      Exit;
  D.Prevs[N] := -1;
  D.Nexts[N] := D.Head;
  if D.Head >= 0 then
      D.Prevs[D.Head] := N
  else
      D.Tail := N;
  D.Head := N;
  D.Count := D.Count + 1;
end;

procedure DListPushBack(var D; Value: Integer);
var
  N: Integer;
begin
  N := DListNew(D, Value);
  if N < 0 then
      Exit;
  D.Nexts[N] := -1;
  D.Prevs[N] := D.Tail;
  if D.Tail >= 0 then
      D.Nexts[D.Tail] := N
  else
      D.Head := N;
  D.Tail := N;
  D.Count := D.Count + 1;
end;

function DListPopFront(var D): Integer;
var
  N: Integer;
begin
  Result := -1;
  N := D.Head;
  if N < 0 then
      Exit;
  Result := D.Data[N];
  D.Head := D.Nexts[N];
  if D.Head >= 0 then
      D.Prevs[D.Head] := -1
  else
      D.Tail := -1;
  D.Nexts[N] := D.FreeHead;
  D.FreeHead := N;
  D.Count := D.Count - 1;
end;

function DListPopBack(var D): Integer;
var
  N: Integer;
begin
  Result := -1;
  N := D.Tail;
  if N < 0 then
      Exit;
  Result := D.Data[N];
  D.Tail := D.Prevs[N];
  if D.Tail >= 0 then
      D.Nexts[D.Tail] := -1
  else
      D.Head := -1;
  D.Nexts[N] := D.FreeHead;
  D.FreeHead := N;
  D.Count := D.Count - 1;
end;

function DListRemove(var D; Value: Integer): Boolean;
var
  P: Integer;
begin
  Result := False;
  P := D.Head;
  while P >= 0 do
    begin
      if D.Data[P] = Value then
        begin
          if D.Prevs[P] >= 0 then
              D.Nexts[D.Prevs[P]] := D.Nexts[P]
          else
              D.Head := D.Nexts[P];
          if D.Nexts[P] >= 0 then
              D.Prevs[D.Nexts[P]] := D.Prevs[P]
          else
              D.Tail := D.Prevs[P];
          D.Nexts[P] := D.FreeHead;
          D.FreeHead := P;
          D.Count := D.Count - 1;
          Result := True;
          Exit;
        end;
      P := D.Nexts[P];
    end;
end;

function DListLength(const D: TDList): Integer;
begin
  Result := D.Count;
end;

function DListToString(const D: TDList): string;
var
  P: Integer;
  S: string;
begin
  S := '';
  P := D.Head;
  while P >= 0 do
    begin
      if S <> '' then
          S := S + ' <-> ';
      S := S + IntToStr(D.Data[P]);
      P := D.Nexts[P];
    end;
  if S = '' then
      Result := '(empty)'
  else
      Result := S;
end;

function DListBackString(const D: TDList): string;
var
  P: Integer;
  S: string;
begin
  S := '';
  P := D.Tail;
  while P >= 0 do
    begin
      if S <> '' then
          S := S + ' <-> ';
      S := S + IntToStr(D.Data[P]);
      P := D.Prevs[P];
    end;
  if S = '' then
      Result := '(empty)'
  else
      Result := S;
end;

end.
