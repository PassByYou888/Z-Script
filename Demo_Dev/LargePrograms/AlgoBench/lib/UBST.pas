unit UBST;
{ Binary search tree over an array node pool. Node 0 is never data; free
  slots are threaded through the Right array. Supports insert, search,
  delete, height, min/max and in-order traversal. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UStr;

type
  TBST = record
    Root: Integer;
    Count: Integer;
    FreeHead: Integer;
    Keys: array[0..127] of Integer;
    Lefts: array[0..127] of Integer;
    Rights: array[0..127] of Integer;
  end;

procedure BstInit(var T: TBST);
function BstInsert(var T; Key: Integer): Boolean;
function BstContains(const T: TBST; Key: Integer): Boolean;
function BstMin(const T: TBST): Integer;
function BstMax(const T: TBST): Integer;
function BstHeight(const T: TBST): Integer;
function BstCountNodes(const T: TBST): Integer;
function BstInOrder(const T: TBST): string;
function BstDelete(var T; Key: Integer): Boolean;

implementation

procedure BstInit(var T: TBST);
var
  I: Integer;
begin
  T.Root := -1;
  T.Count := 0;
  T.FreeHead := 1;
  for I := 0 to 127 do
    begin
      T.Keys[I] := 0;
      T.Lefts[I] := -1;
      T.Rights[I] := -1;
    end;
  for I := 1 to 126 do
      T.Rights[I] := I + 1;
  T.Rights[127] := -1;
end;

function BstNew(var T; Key: Integer): Integer;
begin
  Result := T.FreeHead;
  if Result < 0 then
    begin
      Result := -1;
      Exit;
    end;
  T.FreeHead := T.Rights[Result];
  T.Keys[Result] := Key;
  T.Lefts[Result] := -1;
  T.Rights[Result] := -1;
end;

function BstInsert(var T; Key: Integer): Boolean;
var
  N, P: Integer;
begin
  Result := False;
  if T.Root < 0 then
    begin
      N := BstNew(T, Key);
      if N < 0 then
          Exit;
      T.Root := N;
      T.Count := T.Count + 1;
      Result := True;
      Exit;
    end;
  P := T.Root;
  while True do
    begin
      if Key = T.Keys[P] then
          Exit;
      if Key < T.Keys[P] then
        begin
          if T.Lefts[P] < 0 then
            begin
              N := BstNew(T, Key);
              if N < 0 then
                  Exit;
              T.Lefts[P] := N;
              T.Count := T.Count + 1;
              Result := True;
              Exit;
            end;
          P := T.Lefts[P];
        end
      else
        begin
          if T.Rights[P] < 0 then
            begin
              N := BstNew(T, Key);
              if N < 0 then
                  Exit;
              T.Rights[P] := N;
              T.Count := T.Count + 1;
              Result := True;
              Exit;
            end;
          P := T.Rights[P];
        end;
    end;
end;

function BstContains(const T: TBST; Key: Integer): Boolean;
var
  P: Integer;
begin
  Result := False;
  P := T.Root;
  while P >= 0 do
    begin
      if Key = T.Keys[P] then
        begin
          Result := True;
          Exit;
        end;
      if Key < T.Keys[P] then
          P := T.Lefts[P]
      else
          P := T.Rights[P];
    end;
end;

function BstMin(const T: TBST): Integer;
var
  P: Integer;
begin
  Result := -1;
  P := T.Root;
  if P < 0 then
      Exit;
  while T.Lefts[P] >= 0 do
      P := T.Lefts[P];
  Result := T.Keys[P];
end;

function BstMax(const T: TBST): Integer;
var
  P: Integer;
begin
  Result := -1;
  P := T.Root;
  if P < 0 then
      Exit;
  while T.Rights[P] >= 0 do
      P := T.Rights[P];
  Result := T.Keys[P];
end;

function HeightNode(const T: TBST; N: Integer): Integer;
var
  L, R: Integer;
begin
  if N < 0 then
    begin
      Result := 0;
      Exit;
    end;
  L := HeightNode(T, T.Lefts[N]);
  R := HeightNode(T, T.Rights[N]);
  if L > R then
      Result := L + 1
  else
      Result := R + 1;
end;

function BstHeight(const T: TBST): Integer;
begin
  Result := HeightNode(T, T.Root);
end;

function BstCountNodes(const T: TBST): Integer;
begin
  Result := T.Count;
end;

function InOrderNode(const T: TBST; N: Integer): string;
var
  S, Sub: string;
begin
  S := '';
  if N < 0 then
    begin
      Result := '';
      Exit;
    end;
  Sub := InOrderNode(T, T.Lefts[N]);
  if Sub <> '' then
      S := S + Sub + ' ';
  S := S + IntToStr(T.Keys[N]);
  Sub := InOrderNode(T, T.Rights[N]);
  if Sub <> '' then
      S := S + ' ' + Sub;
  Result := S;
end;

function BstInOrder(const T: TBST): string;
var
  S: string;
begin
  S := InOrderNode(T, T.Root);
  if S = '' then
      Result := '(empty)'
  else
      Result := S;
end;

function DeleteNode(var T: TBST; N: Integer; Key: Integer): Integer;
var
  MinNode: Integer;
begin
  if N < 0 then
    begin
      Result := -1;
      Exit;
    end;
  if Key < T.Keys[N] then
    begin
      T.Lefts[N] := DeleteNode(T, T.Lefts[N], Key);
      Result := N;
      Exit;
    end;
  if Key > T.Keys[N] then
    begin
      T.Rights[N] := DeleteNode(T, T.Rights[N], Key);
      Result := N;
      Exit;
    end;
  if T.Lefts[N] < 0 then
    begin
      Result := T.Rights[N];
      T.Rights[N] := T.FreeHead;
      T.FreeHead := N;
      T.Count := T.Count - 1;
      Exit;
    end;
  if T.Rights[N] < 0 then
    begin
      Result := T.Lefts[N];
      T.Rights[N] := T.FreeHead;
      T.FreeHead := N;
      T.Count := T.Count - 1;
      Exit;
    end;
  MinNode := T.Rights[N];
  while T.Lefts[MinNode] >= 0 do
      MinNode := T.Lefts[MinNode];
  T.Keys[N] := T.Keys[MinNode];
  T.Rights[N] := DeleteNode(T, T.Rights[N], T.Keys[MinNode]);
  Result := N;
end;

function BstDelete(var T; Key: Integer): Boolean;
begin
  if not BstContains(T, Key) then
    begin
      Result := False;
      Exit;
    end;
  T.Root := DeleteNode(T, T.Root, Key);
  Result := True;
end;

end.
