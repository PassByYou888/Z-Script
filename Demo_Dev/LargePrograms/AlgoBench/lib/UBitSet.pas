unit UBitSet;
{ Bitset of 128 bits in four 32-bit words. Supports set/clear/toggle/test,
  population count and bitwise union/intersection/xor. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UStr;

type
  TBitSet = record
    Words: array[0..3] of Integer;
  end;

procedure BitClearAll(var B: TBitSet);
procedure BitSet(var B; ABit: Integer);
procedure BitReset(var B; ABit: Integer);
procedure BitToggle(var B; ABit: Integer);
function BitTest(const B: TBitSet; ABit: Integer): Boolean;
function BitCount(const B: TBitSet): Integer;
procedure BitUnion(var B; const Other: TBitSet);
procedure BitIntersect(var B; const Other: TBitSet);
procedure BitXor(var B; const Other: TBitSet);
function BitToString(const B: TBitSet): string;

implementation

procedure BitClearAll(var B: TBitSet);
var
  I: Integer;
begin
  for I := 0 to 3 do
      B.Words[I] := 0;
end;

function WordIndex(ABit: Integer): Integer;
begin
  Result := ABit div 32;
end;

function BitMask(ABit: Integer): Integer;
var
  I, M: Integer;
begin
  if (ABit mod 32) = 31 then
    begin
      Result := 0 - 2147483647 - 1;
      Exit;
    end;
  M := 1;
  for I := 1 to ABit mod 32 do
      M := M * 2;
  Result := M;
end;

procedure BitSet(var B; ABit: Integer);
begin
  if (ABit < 0) or (ABit > 127) then
      Exit;
  B.Words[WordIndex(ABit)] := B.Words[WordIndex(ABit)] or BitMask(ABit);
end;

procedure BitReset(var B; ABit: Integer);
begin
  if (ABit < 0) or (ABit > 127) then
      Exit;
  B.Words[WordIndex(ABit)] := B.Words[WordIndex(ABit)] and (0 - 1 - BitMask(ABit));
end;

procedure BitToggle(var B; ABit: Integer);
begin
  if (ABit < 0) or (ABit > 127) then
      Exit;
  B.Words[WordIndex(ABit)] := B.Words[WordIndex(ABit)] xor BitMask(ABit);
end;

function BitTest(const B: TBitSet; ABit: Integer): Boolean;
begin
  Result := (B.Words[WordIndex(ABit)] and BitMask(ABit)) <> 0;
end;

function BitCount(const B: TBitSet): Integer;
var
  I, W, N: Integer;
begin
  N := 0;
  for I := 0 to 3 do
    begin
      W := B.Words[I];
      while W <> 0 do
        begin
          if (W and 1) <> 0 then
              N := N + 1;
          W := W div 2;
        end;
    end;
  Result := N;
end;

procedure BitUnion(var B; const Other: TBitSet);
var
  I: Integer;
begin
  for I := 0 to 3 do
      B.Words[I] := B.Words[I] or Other.Words[I];
end;

procedure BitIntersect(var B; const Other: TBitSet);
var
  I: Integer;
begin
  for I := 0 to 3 do
      B.Words[I] := B.Words[I] and Other.Words[I];
end;

procedure BitXor(var B; const Other: TBitSet);
var
  I: Integer;
begin
  for I := 0 to 3 do
      B.Words[I] := B.Words[I] xor Other.Words[I];
end;

function BitToString(const B: TBitSet): string;
var
  I: Integer;
  S: string;
begin
  S := '';
  for I := 0 to 127 do
      if BitTest(B, I) then
        begin
          if S <> '' then
              S := S + ',';
          S := S + IntToStr(I);
        end;
  if S = '' then
      Result := '(empty)'
  else
      Result := S;
end;

end.
