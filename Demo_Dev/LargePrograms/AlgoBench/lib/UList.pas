unit UList;
{ Singly linked list stored in two parallel arrays. Node 0 is never a data
  node; FreeHead threads unused slots, so the list is a closed pool with no
  pointers. This is the C-style linked list ported to a script unit. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UStr;

type
  TList = record
    Head: Integer;
    Count: Integer;
    FreeHead: Integer;
    Nexts: array[0..127] of Integer;
    Data: array[0..127] of Integer;
    Used: array[0..127] of Integer;
  end;

procedure ListInit(var L: TList);
function ListNew(var L; Value: Integer): Integer;
procedure ListPushFront(var L; Value: Integer);
procedure ListPushBack(var L; Value: Integer);
function ListPopFront(var L): Integer;
function ListRemove(var L; Value: Integer): Boolean;
function ListFind(const L: TList; Value: Integer): Integer;
function ListLength(const L: TList): Integer;
procedure ListReverse(var L);
procedure ListSort(var L);
function ListSum(const L: TList): Integer;
function ListToString(const L: TList): string;

implementation

procedure ListInit(var L: TList);
var
  I: Integer;
begin
  L.Head := -1;
  L.Count := 0;
  L.FreeHead := 1;
  for I := 0 to 127 do
    begin
      L.Nexts[I] := -1;
      L.Data[I] := 0;
      L.Used[I] := 0;
    end;
  for I := 1 to 126 do
      L.Nexts[I] := I + 1;
  L.Nexts[127] := -1;
end;

function ListNew(var L; Value: Integer): Integer;
begin
  Result := L.FreeHead;
  if Result < 0 then
    begin
      Result := -1;
      Exit;
    end;
  L.FreeHead := L.Nexts[Result];
  L.Nexts[Result] := -1;
  L.Data[Result] := Value;
  L.Used[Result] := 1;
end;

procedure ListPushFront(var L; Value: Integer);
var
  N: Integer;
begin
  N := ListNew(L, Value);
  if N < 0 then
      Exit;
  L.Nexts[N] := L.Head;
  L.Head := N;
  L.Count := L.Count + 1;
end;

procedure ListPushBack(var L; Value: Integer);
var
  N, P: Integer;
begin
  N := ListNew(L, Value);
  if N < 0 then
      Exit;
  if L.Head < 0 then
      L.Head := N
  else
    begin
      P := L.Head;
      while L.Nexts[P] >= 0 do
          P := L.Nexts[P];
      L.Nexts[P] := N;
    end;
  L.Count := L.Count + 1;
end;

function ListPopFront(var L): Integer;
var
  N: Integer;
begin
  Result := -1;
  N := L.Head;
  if N < 0 then
      Exit;
  Result := L.Data[N];
  L.Head := L.Nexts[N];
  L.Nexts[N] := L.FreeHead;
  L.FreeHead := N;
  L.Used[N] := 0;
  L.Count := L.Count - 1;
end;

function ListRemove(var L; Value: Integer): Boolean;
var
  P, Prev: Integer;
begin
  Result := False;
  P := L.Head;
  Prev := -1;
  while P >= 0 do
    begin
      if L.Data[P] = Value then
        begin
          if Prev < 0 then
              L.Head := L.Nexts[P]
          else
              L.Nexts[Prev] := L.Nexts[P];
          L.Nexts[P] := L.FreeHead;
          L.FreeHead := P;
          L.Used[P] := 0;
          L.Count := L.Count - 1;
          Result := True;
          Exit;
        end;
      Prev := P;
      P := L.Nexts[P];
    end;
end;

function ListFind(const L: TList; Value: Integer): Integer;
var
  P, Pos: Integer;
begin
  Result := -1;
  P := L.Head;
  Pos := 0;
  while P >= 0 do
    begin
      if L.Data[P] = Value then
        begin
          Result := Pos;
          Exit;
        end;
      Pos := Pos + 1;
      P := L.Nexts[P];
    end;
end;

function ListLength(const L: TList): Integer;
begin
  Result := L.Count;
end;

procedure ListReverse(var L);
var
  P, Q, R: Integer;
begin
  P := L.Head;
  Q := -1;
  while P >= 0 do
    begin
      R := L.Nexts[P];
      L.Nexts[P] := Q;
      Q := P;
      P := R;
    end;
  L.Head := Q;
end;

procedure ListSort(var L);
var
  I, J, Count, Temp: Integer;
  Values: array[0..127] of Integer;
  P: Integer;
begin
  Count := L.Count;
  if Count < 2 then
      Exit;
  P := L.Head;
  I := 0;
  while P >= 0 do
    begin
      Values[I] := L.Data[P];
      I := I + 1;
      P := L.Nexts[P];
    end;
  for I := 1 to Count - 1 do
    begin
      Temp := Values[I];
      J := I - 1;
      while (J >= 0) and (Values[J] > Temp) do
        begin
          Values[J + 1] := Values[J];
          J := J - 1;
        end;
      Values[J + 1] := Temp;
    end;
  P := L.Head;
  I := 0;
  while P >= 0 do
    begin
      L.Data[P] := Values[I];
      I := I + 1;
      P := L.Nexts[P];
    end;
end;

function ListSum(const L: TList): Integer;
var
  P: Integer;
begin
  Result := 0;
  P := L.Head;
  while P >= 0 do
    begin
      Result := Result + L.Data[P];
      P := L.Nexts[P];
    end;
end;

function ListToString(const L: TList): string;
var
  P: Integer;
  S: string;
begin
  S := '';
  P := L.Head;
  while P >= 0 do
    begin
      if S <> '' then
          S := S + ' -> ';
      S := S + IntToStr(L.Data[P]);
      P := L.Nexts[P];
    end;
  if S = '' then
      Result := '(empty)'
  else
      Result := S;
end;

end.
