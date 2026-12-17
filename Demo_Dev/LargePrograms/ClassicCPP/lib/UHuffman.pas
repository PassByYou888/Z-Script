unit UHuffman;
{ Huffman coding: frequency table, min-heap merge, tree nodes in arrays,
  recursive code and bit-count walks. Classic priority-queue exercise. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UStr, UHeap;

type
  THuffman = record
    Root: Integer;
    NodeCount: Integer;
    Chars: array[0..63] of string;
    Freqs: array[0..63] of Integer;
    Lefts: array[0..63] of Integer;
    Rights: array[0..63] of Integer;
  end;

function HuffmanBuild(const Text: string; var H: THuffman): Boolean;
function HuffmanCodes(const H: THuffman): string;
function HuffmanBits(const H: THuffman): Integer;

implementation

function CharSlot(const Text: string; Pos: Integer; var H: THuffman;
  var Count: Integer): Integer;
var
  I: Integer;
  Ch: string;
begin
  Ch := Copy(Text, Pos, 1);
  Result := -1;
  for I := 0 to Count - 1 do
      if H.Chars[I] = Ch then
        begin
          Result := I;
          Exit;
        end;
  if Count >= 32 then
    begin
      Result := -1;
      Exit;
    end;
  H.Chars[Count] := Ch;
  H.Freqs[Count] := 0;
  H.Lefts[Count] := -1;
  H.Rights[Count] := -1;
  Result := Count;
  Count := Count + 1;
end;

function HuffmanBuild(const Text: string; var H: THuffman): Boolean;
var
  Hp: THeap;
  Count, I, Slot, A, B, P: Integer;
  Payload, Key: Integer;
  Ok: Boolean;
begin
  Result := False;
  H.Root := -1;
  Count := 0;
  for I := 0 to 63 do
    begin
      H.Chars[I] := '';
      H.Freqs[I] := 0;
      H.Lefts[I] := -1;
      H.Rights[I] := -1;
    end;
  for I := 1 to Length(Text) do
    begin
      Slot := CharSlot(Text, I, H, Count);
      if Slot < 0 then
          Exit;
      H.Freqs[Slot] := H.Freqs[Slot] + 1;
    end;
  if Count = 0 then
      Exit;
  H.NodeCount := Count;
  HeapInit(Hp);
  for I := 0 to Count - 1 do
      HeapPush(Hp, I, H.Freqs[I]);
  while HeapCount(Hp) > 1 do
    begin
      Ok := HeapPop(Hp, Payload, Key);
      A := Payload;
      Ok := HeapPop(Hp, Payload, Key);
      B := Payload;
      P := H.NodeCount;
      H.NodeCount := P + 1;
      H.Chars[P] := '';
      H.Freqs[P] := H.Freqs[A] + H.Freqs[B];
      H.Lefts[P] := A;
      H.Rights[P] := B;
      HeapPush(Hp, P, H.Freqs[P]);
    end;
  Ok := HeapPop(Hp, Payload, Key);
  H.Root := Payload;
  Result := True;
end;

procedure CodeWalk(const H: THuffman; Node: Integer; const Prefix: string;
  var S: string);
var
  P0, P1: string;
begin
  if Node < 0 then
      Exit;
  if H.Lefts[Node] < 0 then
    begin
      if S <> '' then
          S := S + ', ';
      S := S + H.Chars[Node] + '=' + Prefix;
      Exit;
    end;
  P0 := Prefix + '0';
  CodeWalk(H, H.Lefts[Node], P0, S);
  P1 := Prefix + '1';
  CodeWalk(H, H.Rights[Node], P1, S);
end;

function HuffmanCodes(const H: THuffman): string;
var
  S: string;
begin
  S := '';
  CodeWalk(H, H.Root, '', S);
  Result := S;
end;

procedure BitWalk(const H: THuffman; Node, Depth: Integer; var Bits: Integer);
begin
  if Node < 0 then
      Exit;
  if H.Lefts[Node] < 0 then
    begin
      Bits := Bits + H.Freqs[Node] * Depth;
      Exit;
    end;
  BitWalk(H, H.Lefts[Node], Depth + 1, Bits);
  BitWalk(H, H.Rights[Node], Depth + 1, Bits);
end;

function HuffmanBits(const H: THuffman): Integer;
var
  Bits: Integer;
begin
  Bits := 0;
  BitWalk(H, H.Root, 0, Bits);
  Result := Bits;
end;

end.
