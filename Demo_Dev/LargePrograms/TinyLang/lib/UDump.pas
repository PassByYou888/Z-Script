unit UDump;
{ Flat, single-line AST renderer used by the driver for a structural report. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UAst, ULexer, UStr;

function DumpNode(const T: TAst; Node, Level: Integer): string;
function DumpProgram(const T: TAst; Root: Integer): string;
function NodeKindName(Kind: Integer): string;

implementation

function NodeKindName(Kind: Integer): string;
begin
  if Kind = 1 then Result := 'num'
  else if Kind = 2 then Result := 'var'
  else if Kind = 3 then Result := 'op'
  else if Kind = 4 then Result := 'assign'
  else if Kind = 5 then Result := 'print'
  else if Kind = 6 then Result := 'if'
  else if Kind = 7 then Result := 'while'
  else if Kind = 8 then Result := 'block'
  else if Kind = 9 then Result := 'program'
  else Result := '?';
end;

function IndentText(Level: Integer): string;
begin
  Result := RepeatStr('.', Level * 2);
end;

function DumpNode(const T: TAst; Node, Level: Integer): string;
var
  Head, ChildText: string;
  Child: Integer;
begin
  Result := '';
  if Node < 0 then
    begin
      Result := IndentText(Level) + '(none)';
      Exit;
    end;
  Head := IndentText(Level) + NodeKindName(T.Kinds[Node]);
  if T.Kinds[Node] = 1 then
      Head := Head + '(' + IntToStr(T.Values[Node]) + ')'
  else if T.Kinds[Node] = 2 then
      Head := Head + '(' + T.Names[Node] + ')'
  else if T.Kinds[Node] = 3 then
      Head := Head + '[' + LexTokenName(T.Values[Node]) + ']'
  else if T.Kinds[Node] = 4 then
      Head := Head + '(' + T.Names[Node] + ')='
  else if T.Kinds[Node] = 5 then
      Head := Head + '=';
  Result := Head;
  if T.Kinds[Node] = 3 then
    begin
      Result := Result + ' ' + DumpNode(T, T.A[Node], Level + 1);
      Result := Result + ' ' + DumpNode(T, T.B[Node], Level + 1);
      Exit;
    end;
  if T.Kinds[Node] = 4 then
    begin
      Result := Result + ' ' + DumpNode(T, T.B[Node], Level + 1);
      Exit;
    end;
  if T.Kinds[Node] = 5 then
    begin
      Result := Result + ' ' + DumpNode(T, T.B[Node], Level + 1);
      Exit;
    end;
  if T.Kinds[Node] = 6 then
    begin
      Result := Result + ' cond:' + DumpNode(T, T.A[Node], Level + 1);
      Result := Result + ' then:' + DumpNode(T, T.B[Node], Level + 1);
      Result := Result + ' else:' + DumpNode(T, T.C[Node], Level + 1);
      Exit;
    end;
  if T.Kinds[Node] = 7 then
    begin
      Result := Result + ' cond:' + DumpNode(T, T.A[Node], Level + 1);
      Result := Result + ' body:' + DumpNode(T, T.B[Node], Level + 1);
      Exit;
    end;
  if (T.Kinds[Node] = 8) or (T.Kinds[Node] = 9) then
    begin
      Child := T.A[Node];
      while Child >= 0 do
        begin
          Result := Result + ' ' + DumpNode(T, Child, Level + 1);
          Child := AstNext(T, Child);
        end;
    end;
end;

function DumpProgram(const T: TAst; Root: Integer): string;
begin
  Result := DumpNode(T, Root, 0);
end;

end.
