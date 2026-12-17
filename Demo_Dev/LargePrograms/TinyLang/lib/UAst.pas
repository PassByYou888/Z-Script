unit UAst;
{ Flat AST storage. Every node is an index into parallel arrays. Node kinds:
  1 number, 2 variable, 3 binary op, 4 assignment, 5 print, 6 if, 7 while,
  8 block, 9 program. A/B/C hold child indices or engine codes depending on
  the kind; Nexts chains sibling statements inside blocks and programs. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

type
  TAst = record
    Count: Integer;
    Kinds: array[0..255] of Integer;
    A: array[0..255] of Integer;
    B: array[0..255] of Integer;
    C: array[0..255] of Integer;
    Nexts: array[0..255] of Integer;
    Values: array[0..255] of Int64;
    Names: array[0..255] of string;
  end;

procedure AstClear(var T: TAst);
function AstNew(var T: TAst; Kind, Value: Integer): Integer;
procedure AstSetA(var T: TAst; Node, V: Integer);
procedure AstSetB(var T: TAst; Node, V: Integer);
procedure AstSetC(var T: TAst; Node, V: Integer);
procedure AstSetNext(var T: TAst; Node, V: Integer);
function AstNext(const T: TAst; Node: Integer): Integer;
procedure AstSetValue(var T: TAst; Node: Integer; V: Int64);
procedure AstSetName(var T: TAst; Node: Integer; const S: string);
function AstCount(const T: TAst): Integer;
function AstKind(const T: TAst; Node: Integer): Integer;

implementation

procedure AstClear(var T: TAst);
begin
  T.Count := 0;
end;

function AstNew(var T: TAst; Kind, Value: Integer): Integer;
begin
  Result := T.Count;
  T.Kinds[Result] := Kind;
  T.A[Result] := -1;
  T.B[Result] := -1;
  T.C[Result] := -1;
  T.Nexts[Result] := -1;
  T.Values[Result] := Value;
  T.Names[Result] := '';
  T.Count := T.Count + 1;
end;

procedure AstSetA(var T: TAst; Node, V: Integer);
begin
  T.A[Node] := V;
end;

procedure AstSetB(var T: TAst; Node, V: Integer);
begin
  T.B[Node] := V;
end;

procedure AstSetC(var T: TAst; Node, V: Integer);
begin
  T.C[Node] := V;
end;

procedure AstSetNext(var T: TAst; Node, V: Integer);
begin
  T.Nexts[Node] := V;
end;

function AstNext(const T: TAst; Node: Integer): Integer;
begin
  Result := T.Nexts[Node];
end;

procedure AstSetValue(var T: TAst; Node: Integer; V: Int64);
begin
  T.Values[Node] := V;
end;

procedure AstSetName(var T: TAst; Node: Integer; const S: string);
begin
  T.Names[Node] := S;
end;

function AstCount(const T: TAst): Integer;
begin
  Result := T.Count;
end;

function AstKind(const T: TAst; Node: Integer): Integer;
begin
  Result := T.Kinds[Node];
end;

end.
