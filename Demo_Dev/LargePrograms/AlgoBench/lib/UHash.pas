unit UHash;
{ Separate-chaining hash map with 32 buckets and 128 slots. Keys are
  integers; collisions are linked through Nexts. Used marks live entries. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UStr;

type
  THash = record
    Count: Integer;
    FreeHead: Integer;
    Buckets: array[0..31] of Integer;
    Keys: array[0..127] of Integer;
    Values: array[0..127] of Integer;
    Nexts: array[0..127] of Integer;
    Used: array[0..127] of Integer;
  end;

procedure HashInit(var H: THash);
function HashPut(var H; Key, Value: Integer): Boolean;
function HashGet(const H: THash; Key: Integer): Integer;
function HashContains(const H: THash; Key: Integer): Boolean;
function HashRemove(var H; Key: Integer): Boolean;
function HashCount(const H: THash): Integer;
function HashBucketCount(const H: THash; Bucket: Integer): Integer;
function HashToString(const H: THash): string;

implementation

procedure HashInit(var H: THash);
var
  I: Integer;
begin
  H.Count := 0;
  H.FreeHead := 0;
  for I := 0 to 31 do
      H.Buckets[I] := -1;
  for I := 0 to 127 do
    begin
      H.Keys[I] := 0;
      H.Values[I] := 0;
      H.Nexts[I] := -1;
      H.Used[I] := 0;
    end;
  for I := 0 to 126 do
      H.Nexts[I] := I + 1;
  H.Nexts[127] := -1;
end;

function HashNew(var H; Key, Value: Integer): Integer;
begin
  Result := H.FreeHead;
  if Result < 0 then
    begin
      Result := -1;
      Exit;
    end;
  H.FreeHead := H.Nexts[Result];
  H.Keys[Result] := Key;
  H.Values[Result] := Value;
  H.Nexts[Result] := -1;
  H.Used[Result] := 1;
end;

function HashPut(var H; Key, Value: Integer): Boolean;
var
  B, P, N: Integer;
begin
  Result := False;
  B := Key mod 32;
  if B < 0 then
      B := B + 32;
  P := H.Buckets[B];
  while P >= 0 do
    begin
      if H.Keys[P] = Key then
        begin
          H.Values[P] := Value;
          Result := True;
          Exit;
        end;
      P := H.Nexts[P];
    end;
  N := HashNew(H, Key, Value);
  if N < 0 then
      Exit;
  H.Nexts[N] := H.Buckets[B];
  H.Buckets[B] := N;
  H.Count := H.Count + 1;
  Result := True;
end;

function HashGet(const H: THash; Key: Integer): Integer;
var
  B, P: Integer;
begin
  Result := -1;
  B := Key mod 32;
  if B < 0 then
      B := B + 32;
  P := H.Buckets[B];
  while P >= 0 do
    begin
      if H.Keys[P] = Key then
        begin
          Result := H.Values[P];
          Exit;
        end;
      P := H.Nexts[P];
    end;
end;

function HashContains(const H: THash; Key: Integer): Boolean;
var
  B, P: Integer;
begin
  Result := False;
  B := Key mod 32;
  if B < 0 then
      B := B + 32;
  P := H.Buckets[B];
  while P >= 0 do
    begin
      if H.Keys[P] = Key then
        begin
          Result := True;
          Exit;
        end;
      P := H.Nexts[P];
    end;
end;

function HashRemove(var H; Key: Integer): Boolean;
var
  B, P, Prev: Integer;
begin
  Result := False;
  B := Key mod 32;
  if B < 0 then
      B := B + 32;
  P := H.Buckets[B];
  Prev := -1;
  while P >= 0 do
    begin
      if H.Keys[P] = Key then
        begin
          if Prev < 0 then
              H.Buckets[B] := H.Nexts[P]
          else
              H.Nexts[Prev] := H.Nexts[P];
          H.Nexts[P] := H.FreeHead;
          H.FreeHead := P;
          H.Used[P] := 0;
          H.Count := H.Count - 1;
          Result := True;
          Exit;
        end;
      Prev := P;
      P := H.Nexts[P];
    end;
end;

function HashCount(const H: THash): Integer;
begin
  Result := H.Count;
end;

function HashBucketCount(const H: THash; Bucket: Integer): Integer;
var
  P, N: Integer;
begin
  N := 0;
  P := H.Buckets[Bucket];
  while P >= 0 do
    begin
      N := N + 1;
      P := H.Nexts[P];
    end;
  Result := N;
end;

function HashToString(const H: THash): string;
var
  I, P: Integer;
  S: string;
begin
  S := '';
  for I := 0 to 31 do
    begin
      P := H.Buckets[I];
      while P >= 0 do
        begin
          if S <> '' then
              S := S + ', ';
          S := S + IntToStr(H.Keys[P]) + '=>' + IntToStr(H.Values[P]);
          P := H.Nexts[P];
        end;
    end;
  Result := S;
end;

end.
