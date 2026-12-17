{ UGenAlgo: algorithms built on the generic containers from UGenCore.
  The unit never mentions template syntax: it consumes TIntStack, TIntQueue,
  TIntArray and TIntPair aliases, which is exactly the closed loop the demo
  wants to prove. }

unit UGenAlgo;

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses
  UGenCore;

type
  TGraph = record
    N: Integer;
    W: array[0..7, 0..7] of Integer;
  end;

function DigitValue(const Ch: string): Integer;
function EvalRPN(const Expr: string): Integer;

function BfsOrder(const G: TGraph; Start: Integer; var Order: TIntArray): Integer;
procedure InsertionSort(var A: TIntArray);
procedure TopTwo(const A: TIntArray; var P: TIntPair);
function CountGreater(const A: TIntArray; Limit: Integer): Integer;
function SumEven(const A: TIntArray): Integer;

implementation

function DigitValue(const Ch: string): Integer;
begin
  if Ch = '0' then Result := 0
  else if Ch = '1' then Result := 1
  else if Ch = '2' then Result := 2
  else if Ch = '3' then Result := 3
  else if Ch = '4' then Result := 4
  else if Ch = '5' then Result := 5
  else if Ch = '6' then Result := 6
  else if Ch = '7' then Result := 7
  else if Ch = '8' then Result := 8
  else if Ch = '9' then Result := 9
  else Result := -1;
end;

function EvalRPN(const Expr: string): Integer;
var
  S: TIntStack;
  I, A, B, D: Integer;
  Ch: string;
begin
  StackInitInt(S);
  for I := 1 to Length(Expr) do
    begin
      Ch := Copy(Expr, I, 1);
      if Ch = ' ' then
        begin
          { skip separator }
        end
      else
        begin
          D := DigitValue(Ch);
          if D >= 0 then
              StackPushInt(S, D)
          else if Ch = '+' then
            begin
              B := StackPopInt(S);
              A := StackPopInt(S);
              StackPushInt(S, A + B);
            end
          else if Ch = '-' then
            begin
              B := StackPopInt(S);
              A := StackPopInt(S);
              StackPushInt(S, A - B);
            end
          else if Ch = '*' then
            begin
              B := StackPopInt(S);
              A := StackPopInt(S);
              StackPushInt(S, A * B);
            end
          else if Ch = '/' then
            begin
              B := StackPopInt(S);
              A := StackPopInt(S);
              if B <> 0 then
                  StackPushInt(S, A div B);
            end;
        end;
    end;
  Result := StackPopInt(S);
end;

function BfsOrder(const G: TGraph; Start: Integer; var Order: TIntArray): Integer;
var
  Q: TIntQueue;
  Seen: TIntArray;
  V, J: Integer;
begin
  QueueInitInt(Q);
  ArrayInitInt(Order);
  ArrayInitInt(Seen);
  for J := 0 to 7 do
      Seen.Data[J] := 0;
  if (Start < 0) or (Start >= G.N) then
    begin
      Result := 0;
      Exit;
    end;
  Seen.Data[Start] := 1;
  QueuePushInt(Q, Start);
  while QueueCountInt(Q) > 0 do
    begin
      V := QueuePopInt(Q);
      ArrayAddInt(Order, V);
      for J := 0 to G.N - 1 do
        if (G.W[V, J] = 1) and (Seen.Data[J] = 0) then
          begin
            Seen.Data[J] := 1;
            QueuePushInt(Q, J);
          end;
    end;
  Result := ArrayCountInt(Order);
end;

procedure InsertionSort(var A: TIntArray);
var
  I, J, Key: Integer;
begin
  for I := 1 to A.Count - 1 do
    begin
      Key := A.Data[I];
      J := I - 1;
      while (J >= 0) and (A.Data[J] > Key) do
        begin
          A.Data[J + 1] := A.Data[J];
          J := J - 1;
        end;
      A.Data[J + 1] := Key;
    end;
end;

procedure TopTwo(const A: TIntArray; var P: TIntPair);
var
  I, Best, Second, V: Integer;
begin
  Best := -1;
  Second := -1;
  for I := 0 to A.Count - 1 do
    begin
      V := A.Data[I];
      if V > Best then
        begin
          Second := Best;
          Best := V;
        end
      else if V > Second then
          Second := V;
    end;
  PairSetInt(P, Best, Second);
end;

function CountGreater(const A: TIntArray; Limit: Integer): Integer;
var
  I, N: Integer;
begin
  N := 0;
  for I := 0 to A.Count - 1 do
      if A.Data[I] > Limit then
          N := N + 1;
  Result := N;
end;

function SumEven(const A: TIntArray): Integer;
var
  I, Total: Integer;
begin
  Total := 0;
  for I := 0 to A.Count - 1 do
      if (A.Data[I] mod 2) = 0 then
          Total := Total + A.Data[I];
  Result := Total;
end;

end.
