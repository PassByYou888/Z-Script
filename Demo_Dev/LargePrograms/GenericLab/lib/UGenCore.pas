{ UGenCore: the generic container library for GenericLab.
  Every generic is a record template expanded at load time by the script
  engine: TBox<T>, TPair<A,B>, TStack<T>, TQueue<T>, TArray<T>. Concrete
  aliases below are the only types other units import, so each unit sees a
  normal record type with no template syntax left. }

unit UGenCore;

{$I ..\..\..\..\src\ZS.Define.inc}
interface

type
  generic TBox<T> = record
    Value: T;
    Used: Integer;
  end;

  generic TPair<A, B> = record
    Key: A;
    Value2: B;
    Used: Integer;
  end;

  generic TStack<T> = record
    Data: array[0..31] of T;
    Top: Integer;
  end;

  generic TQueue<T> = record
    Data: array[0..31] of T;
    Head: Integer;
    Tail: Integer;
    Count: Integer;
  end;

  generic TArray<T> = record
    Data: array[0..31] of T;
    Count: Integer;
  end;

  TIntBox = specialize TBox<Integer>;
  TStrBox = specialize TBox<string>;
  TIntPair = specialize TPair<Integer, Integer>;
  TStrIntPair = specialize TPair<string, Integer>;
  TIntStack = specialize TStack<Integer>;
  TStrStack = specialize TStack<string>;
  TIntQueue = specialize TQueue<Integer>;
  TStrQueue = specialize TQueue<string>;
  TIntArray = specialize TArray<Integer>;
  TStrArray = specialize TArray<string>;

procedure BoxSetInt(var B: TIntBox; V: Integer);
function BoxGetInt(const B: TIntBox): Integer;
function BoxUsedInt(const B: TIntBox): Integer;
procedure BoxSetStr(var B: TStrBox; const V: string);
function BoxGetStr(const B: TStrBox): string;

procedure PairSetInt(var P: TIntPair; A, B: Integer);
function PairKeyInt(const P: TIntPair): Integer;
function PairValInt(const P: TIntPair): Integer;
procedure PairSetStrInt(var P: TStrIntPair; const K: string; V: Integer);
function PairKeyStr(const P: TStrIntPair): string;
function PairValStr(const P: TStrIntPair): Integer;

procedure StackInitInt(var S: TIntStack);
procedure StackPushInt(var S: TIntStack; V: Integer);
function StackPopInt(var S: TIntStack): Integer;
function StackDepthInt(const S: TIntStack): Integer;
procedure StackInitStr(var S: TStrStack);
procedure StackPushStr(var S: TStrStack; const V: string);
function StackPopStr(var S: TStrStack): string;
function StackDepthStr(const S: TStrStack): Integer;

procedure QueueInitInt(var Q: TIntQueue);
procedure QueuePushInt(var Q: TIntQueue; V: Integer);
function QueuePopInt(var Q: TIntQueue): Integer;
function QueueCountInt(const Q: TIntQueue): Integer;
procedure QueueInitStr(var Q: TStrQueue);
procedure QueuePushStr(var Q: TStrQueue; const V: string);
function QueuePopStr(var Q: TStrQueue): string;
function QueueCountStr(const Q: TStrQueue): Integer;

procedure ArrayInitInt(var A: TIntArray);
procedure ArrayAddInt(var A: TIntArray; V: Integer);
function ArrayGetInt(const A: TIntArray; At: Integer): Integer;
function ArrayCountInt(const A: TIntArray): Integer;
function ArraySumInt(const A: TIntArray): Integer;
procedure ArrayInitStr(var A: TStrArray);
procedure ArrayAddStr(var A: TStrArray; const V: string);
function ArrayGetStr(const A: TStrArray; At: Integer): string;
function ArrayCountStr(const A: TStrArray): Integer;

implementation

procedure BoxSetInt(var B: TIntBox; V: Integer);
begin
  B.Value := V;
  B.Used := 1;
end;

function BoxGetInt(const B: TIntBox): Integer;
begin
  Result := B.Value;
end;

function BoxUsedInt(const B: TIntBox): Integer;
begin
  Result := B.Used;
end;

procedure BoxSetStr(var B: TStrBox; const V: string);
begin
  B.Value := V;
  B.Used := 1;
end;

function BoxGetStr(const B: TStrBox): string;
begin
  Result := B.Value;
end;

procedure PairSetInt(var P: TIntPair; A, B: Integer);
begin
  P.Key := A;
  P.Value2 := B;
  P.Used := 1;
end;

function PairKeyInt(const P: TIntPair): Integer;
begin
  Result := P.Key;
end;

function PairValInt(const P: TIntPair): Integer;
begin
  Result := P.Value2;
end;

procedure PairSetStrInt(var P: TStrIntPair; const K: string; V: Integer);
begin
  P.Key := K;
  P.Value2 := V;
  P.Used := 1;
end;

function PairKeyStr(const P: TStrIntPair): string;
begin
  Result := P.Key;
end;

function PairValStr(const P: TStrIntPair): Integer;
begin
  Result := P.Value2;
end;

procedure StackInitInt(var S: TIntStack);
begin
  S.Top := 0;
end;

procedure StackPushInt(var S: TIntStack; V: Integer);
begin
  if S.Top < 32 then
    begin
      S.Data[S.Top] := V;
      S.Top := S.Top + 1;
    end;
end;

function StackPopInt(var S: TIntStack): Integer;
begin
  if S.Top > 0 then
    begin
      S.Top := S.Top - 1;
      Result := S.Data[S.Top];
    end
  else
      Result := -1;
end;

function StackDepthInt(const S: TIntStack): Integer;
begin
  Result := S.Top;
end;

procedure StackInitStr(var S: TStrStack);
begin
  S.Top := 0;
end;

procedure StackPushStr(var S: TStrStack; const V: string);
begin
  if S.Top < 32 then
    begin
      S.Data[S.Top] := V;
      S.Top := S.Top + 1;
    end;
end;

function StackPopStr(var S: TStrStack): string;
begin
  if S.Top > 0 then
    begin
      S.Top := S.Top - 1;
      Result := S.Data[S.Top];
    end
  else
      Result := '';
end;

function StackDepthStr(const S: TStrStack): Integer;
begin
  Result := S.Top;
end;

procedure QueueInitInt(var Q: TIntQueue);
begin
  Q.Head := 0;
  Q.Tail := 0;
  Q.Count := 0;
end;

procedure QueuePushInt(var Q: TIntQueue; V: Integer);
begin
  if Q.Count < 32 then
    begin
      Q.Data[Q.Tail] := V;
      Q.Tail := (Q.Tail + 1) mod 32;
      Q.Count := Q.Count + 1;
    end;
end;

function QueuePopInt(var Q: TIntQueue): Integer;
begin
  if Q.Count > 0 then
    begin
      Result := Q.Data[Q.Head];
      Q.Head := (Q.Head + 1) mod 32;
      Q.Count := Q.Count - 1;
    end
  else
      Result := -1;
end;

function QueueCountInt(const Q: TIntQueue): Integer;
begin
  Result := Q.Count;
end;

procedure QueueInitStr(var Q: TStrQueue);
begin
  Q.Head := 0;
  Q.Tail := 0;
  Q.Count := 0;
end;

procedure QueuePushStr(var Q: TStrQueue; const V: string);
begin
  if Q.Count < 32 then
    begin
      Q.Data[Q.Tail] := V;
      Q.Tail := (Q.Tail + 1) mod 32;
      Q.Count := Q.Count + 1;
    end;
end;

function QueuePopStr(var Q: TStrQueue): string;
begin
  if Q.Count > 0 then
    begin
      Result := Q.Data[Q.Head];
      Q.Head := (Q.Head + 1) mod 32;
      Q.Count := Q.Count - 1;
    end
  else
      Result := '';
end;

function QueueCountStr(const Q: TStrQueue): Integer;
begin
  Result := Q.Count;
end;

procedure ArrayInitInt(var A: TIntArray);
begin
  A.Count := 0;
end;

procedure ArrayAddInt(var A: TIntArray; V: Integer);
begin
  if A.Count < 32 then
    begin
      A.Data[A.Count] := V;
      A.Count := A.Count + 1;
    end;
end;

function ArrayGetInt(const A: TIntArray; At: Integer): Integer;
begin
  Result := A.Data[At];
end;

function ArrayCountInt(const A: TIntArray): Integer;
begin
  Result := A.Count;
end;

function ArraySumInt(const A: TIntArray): Integer;
var
  I, Total: Integer;
begin
  Total := 0;
  for I := 0 to A.Count - 1 do
      Total := Total + A.Data[I];
  Result := Total;
end;

procedure ArrayInitStr(var A: TStrArray);
begin
  A.Count := 0;
end;

procedure ArrayAddStr(var A: TStrArray; const V: string);
begin
  if A.Count < 32 then
    begin
      A.Data[A.Count] := V;
      A.Count := A.Count + 1;
    end;
end;

function ArrayGetStr(const A: TStrArray; At: Integer): string;
begin
  Result := A.Data[At];
end;

function ArrayCountStr(const A: TStrArray): Integer;
begin
  Result := A.Count;
end;

end.
