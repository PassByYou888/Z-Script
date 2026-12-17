unit UStats;
{ Structural statistics over the flat AST. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UAst;

function AstNodeCount(const T: TAst): Integer;
function CountKind(const T: TAst; Kind: Integer): Integer;
function CountStatements(const T: TAst): Integer;
function AstMaxDepth(const T: TAst; Node: Integer): Integer;
function CountVariables(const T: TAst): Integer;
function CountConstants(const T: TAst): Integer;

implementation

function AstNodeCount(const T: TAst): Integer;
begin
  Result := T.Count;
end;

function CountKind(const T: TAst; Kind: Integer): Integer;
var
  I, Acc: Integer;
begin
  Acc := 0;
  for I := 0 to T.Count - 1 do
      if T.Kinds[I] = Kind then
          Acc := Acc + 1;
  Result := Acc;
end;

function CountStatements(const T: TAst): Integer;
begin
  Result := CountKind(T, 4) + CountKind(T, 5) + CountKind(T, 6) + CountKind(T, 7);
end;

function AstMaxDepth(const T: TAst; Node: Integer): Integer;
var
  A, B, C: Integer;
begin
  if Node < 0 then
    begin
      Result := 0;
      Exit;
    end;
  Result := 1;
  if T.Kinds[Node] = 3 then
    begin
      A := AstMaxDepth(T, T.A[Node]);
      B := AstMaxDepth(T, T.B[Node]);
      if A > B then
          Result := Result + A
      else
          Result := Result + B;
      Exit;
    end;
  if (T.Kinds[Node] = 4) or (T.Kinds[Node] = 5) then
    begin
      Result := Result + AstMaxDepth(T, T.B[Node]);
      Exit;
    end;
  if T.Kinds[Node] = 6 then
    begin
      A := AstMaxDepth(T, T.A[Node]);
      B := AstMaxDepth(T, T.B[Node]);
      C := AstMaxDepth(T, T.C[Node]);
      if B > A then A := B;
      if C > A then A := C;
      Result := Result + A;
      Exit;
    end;
  if T.Kinds[Node] = 7 then
    begin
      A := AstMaxDepth(T, T.A[Node]);
      B := AstMaxDepth(T, T.B[Node]);
      if A > B then
          Result := Result + A
      else
          Result := Result + B;
      Exit;
    end;
  if (T.Kinds[Node] = 8) or (T.Kinds[Node] = 9) then
    begin
      A := 0;
      B := T.A[Node];
      while B >= 0 do
        begin
          C := AstMaxDepth(T, B);
          if C > A then
              A := C;
          B := AstNext(T, B);
        end;
      Result := Result + A;
    end;
end;

function CountVariables(const T: TAst): Integer;
begin
  Result := CountKind(T, 2);
end;

function CountConstants(const T: TAst): Integer;
begin
  Result := CountKind(T, 1);
end;

end.
