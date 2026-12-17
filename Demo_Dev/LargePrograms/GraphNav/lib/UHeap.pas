unit UHeap;
{ Binary min-heap in a fixed array of 128 entries. Payload and priority
  travel together; Pop returns the pair through var parameters. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UStr;

type
  THeap = record
    Count: Integer;
    Payloads: array[0..127] of Integer;
    Keys: array[0..127] of Integer;
  end;

procedure HeapInit(var H: THeap);
function HeapPush(var H; Payload, Key: Integer): Boolean;
function HeapPop(var H; var Payload, Key: Integer): Boolean;
function HeapPeekKey(const H: THeap): Integer;
function HeapCount(const H: THeap): Integer;
function HeapEmpty(const H: THeap): Boolean;
function HeapToString(const H: THeap): string;

implementation

procedure HeapInit(var H: THeap);
begin
  H.Count := 0;
end;

procedure SwapAt(var H; A, B: Integer);
var
  T: Integer;
begin
  T := H.Payloads[A];
  H.Payloads[A] := H.Payloads[B];
  H.Payloads[B] := T;
  T := H.Keys[A];
  H.Keys[A] := H.Keys[B];
  H.Keys[B] := T;
end;

function HeapPush(var H; Payload, Key: Integer): Boolean;
var
  I, Parent: Integer;
begin
  Result := False;
  if H.Count >= 128 then
      Exit;
  I := H.Count;
  H.Payloads[I] := Payload;
  H.Keys[I] := Key;
  H.Count := H.Count + 1;
  while I > 0 do
    begin
      Parent := (I - 1) div 2;
      if H.Keys[Parent] <= H.Keys[I] then
          Break;
      SwapAt(H, Parent, I);
      I := Parent;
    end;
  Result := True;
end;

function HeapPop(var H; var Payload, Key: Integer): Boolean;
var
  I, L, R, Small, Last: Integer;
begin
  Result := False;
  if H.Count = 0 then
      Exit;
  Payload := H.Payloads[0];
  Key := H.Keys[0];
  H.Count := H.Count - 1;
  if H.Count > 0 then
    begin
      H.Payloads[0] := H.Payloads[H.Count];
      H.Keys[0] := H.Keys[H.Count];
      I := 0;
      while True do
        begin
          L := I * 2 + 1;
          R := L + 1;
          Small := I;
          if L < H.Count then
              if H.Keys[L] < H.Keys[Small] then
                  Small := L;
          if R < H.Count then
              if H.Keys[R] < H.Keys[Small] then
                  Small := R;
          if Small = I then
              Break;
          SwapAt(H, I, Small);
          I := Small;
        end;
    end;
  Result := True;
end;

function HeapPeekKey(const H: THeap): Integer;
begin
  if H.Count = 0 then
      Result := -1
  else
      Result := H.Keys[0];
end;

function HeapCount(const H: THeap): Integer;
begin
  Result := H.Count;
end;

function HeapEmpty(const H: THeap): Boolean;
begin
  Result := H.Count = 0;
end;

function HeapToString(const H: THeap): string;
var
  I: Integer;
  S: string;
begin
  S := '';
  for I := 0 to H.Count - 1 do
    begin
      if S <> '' then
          S := S + ' ';
      S := S + IntToStr(H.Payloads[I]) + '/' + IntToStr(H.Keys[I]);
    end;
  if S = '' then
      Result := '(empty)'
  else
      Result := S;
end;

end.
