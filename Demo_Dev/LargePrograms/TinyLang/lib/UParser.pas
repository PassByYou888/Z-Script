unit UParser;
{ Statement parser plus an iterative shunting-yard expression parser. The
  expression parser supports parentheses without any "forward" declaration,
  which this script runtime does not resolve. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses ULexer, UAst, UStr;

type
  TParser = record
    Errors: Integer;
    ErrorText: string;
  end;

procedure ParserInit(var P: TParser);
function ParserRun(var P: TParser; var L: TLexer; var A: TAst;
  const Src: string): Integer;
function ParserErrors(const P: TParser): Integer;
function ParserErrorText(const P: TParser): string;
procedure ParserError(var P: TParser; const Msg: string);

implementation

procedure ParserInit(var P: TParser);
begin
  P.Errors := 0;
  P.ErrorText := '';
end;

procedure ParserError(var P: TParser; const Msg: string);
begin
  P.Errors := P.Errors + 1;
  if P.ErrorText = '' then
      P.ErrorText := Msg
  else
      P.ErrorText := P.ErrorText + ' | ' + Msg;
end;

procedure Advance(var P: TParser; var L: TLexer);
begin
  LexNext(L);
  if LexErrorOf(L) <> '' then
      ParserError(P, LexErrorOf(L));
end;

procedure Expect(var P: TParser; var L: TLexer; Kind: Integer; const What: string);
begin
  if LexKindOf(L) = Kind then
      Advance(P, L)
  else
      ParserError(P, 'expected ' + What + ' but found ' + LexTokenName(LexKindOf(L)));
end;

procedure SkipSemi(var P: TParser; var L: TLexer);
begin
  if LexKindOf(L) = 15 then
      Advance(P, L);
end;

function OpPrec(Op: Integer): Integer;
begin
  if (Op = 3) or (Op = 4) then
      Result := 1
  else if (Op = 5) or (Op = 6) then
      Result := 2
  else if (Op = 9) or (Op = 16) or (Op = 17) then
      Result := 0
  else
      Result := -1;
end;

function ParseExpr(var P: TParser; var L: TLexer; var A: TAst): Integer;
var
  Nodes: array[0..63] of Integer;
  Ops: array[0..63] of Integer;
  NSp, OSp, Op, Op2, Lft, Rgt, Nd, Prec, Sym: Integer;
begin
  NSp := 0;
  OSp := 0;
  Result := -1;
  while True do
    begin
      Sym := LexKindOf(L);
      if Sym = 7 then
        begin
          Ops[OSp] := 7;
          OSp := OSp + 1;
          Advance(P, L);
          Continue;
        end;
      if Sym = 8 then
        begin
          while (OSp > 0) and (Ops[OSp - 1] <> 7) do
            begin
              Op2 := Ops[OSp - 1];
              OSp := OSp - 1;
              if NSp < 2 then
                begin
                  ParserError(P, 'malformed expression');
                  Exit;
                end;
              Rgt := Nodes[NSp - 1];
              Lft := Nodes[NSp - 2];
              NSp := NSp - 2;
              Nd := AstNew(A, 3, Op2);
              AstSetA(A, Nd, Lft);
              AstSetB(A, Nd, Rgt);
              Nodes[NSp] := Nd;
              NSp := NSp + 1;
            end;
          if OSp > 0 then
              OSp := OSp - 1;
          Advance(P, L);
          Continue;
        end;
      if (Sym = 1) or (Sym = 2) then
        begin
          if Sym = 1 then
            begin
              Nd := AstNew(A, 1, 0);
              AstSetValue(A, Nd, LexNumberOf(L));
            end
          else
            begin
              Nd := AstNew(A, 2, 0);
              AstSetName(A, Nd, LexIdentOf(L));
            end;
          Nodes[NSp] := Nd;
          NSp := NSp + 1;
          Advance(P, L);
          Continue;
        end;
      Prec := OpPrec(Sym);
      if Prec < 0 then
          Break;
      while (OSp > 0) and (Ops[OSp - 1] <> 7) do
        begin
          if OpPrec(Ops[OSp - 1]) < Prec then
              Break;
          Op2 := Ops[OSp - 1];
          OSp := OSp - 1;
          if NSp < 2 then
            begin
              ParserError(P, 'malformed expression');
              Exit;
            end;
          Rgt := Nodes[NSp - 1];
          Lft := Nodes[NSp - 2];
          NSp := NSp - 2;
          Nd := AstNew(A, 3, Op2);
          AstSetA(A, Nd, Lft);
          AstSetB(A, Nd, Rgt);
          Nodes[NSp] := Nd;
          NSp := NSp + 1;
        end;
      Ops[OSp] := Sym;
      OSp := OSp + 1;
      Advance(P, L);
    end;
  while OSp > 0 do
    begin
      Op := Ops[OSp - 1];
      OSp := OSp - 1;
      if Op = 7 then
        begin
          ParserError(P, 'unbalanced parenthesis');
          Exit;
        end;
      if NSp < 2 then
        begin
          ParserError(P, 'malformed expression');
          Exit;
        end;
      Rgt := Nodes[NSp - 1];
      Lft := Nodes[NSp - 2];
      NSp := NSp - 2;
      Nd := AstNew(A, 3, Op);
      AstSetA(A, Nd, Lft);
      AstSetB(A, Nd, Rgt);
      Nodes[NSp] := Nd;
      NSp := NSp + 1;
    end;
  if NSp = 0 then
      ParserError(P, 'expression expected but found ' + LexTokenName(LexKindOf(L)))
  else
      Result := Nodes[0];
end;

function ParseStmt(var P: TParser; var L: TLexer; var A: TAst): Integer;
var
  Node, Cond, ThenNode, ElseNode, Body, Stmt, First, Last, ExprNode: Integer;
  Name, Msg: string;
begin
  Result := -1;
  if LexKindOf(L) = 2 then
    begin
      Name := LexIdentOf(L);
      Advance(P, L);
      Expect(P, L, 9, '=');
      Node := AstNew(A, 4, 0);
      AstSetName(A, Node, Name);
      ExprNode := ParseExpr(P, L, A);
      AstSetB(A, Node, ExprNode);
      SkipSemi(P, L);
      Result := Node;
      Exit;
    end;
  if LexKindOf(L) = 10 then
    begin
      Advance(P, L);
      Node := AstNew(A, 5, 0);
      ExprNode := ParseExpr(P, L, A);
      AstSetB(A, Node, ExprNode);
      SkipSemi(P, L);
      Result := Node;
      Exit;
    end;
  if LexKindOf(L) = 11 then
    begin
      Advance(P, L);
      Cond := ParseExpr(P, L, A);
      Expect(P, L, 18, 'then');
      ThenNode := ParseStmt(P, L, A);
      ElseNode := -1;
      if LexKindOf(L) = 15 then
          Advance(P, L);
      if LexKindOf(L) = 19 then
        begin
          Advance(P, L);
          ElseNode := ParseStmt(P, L, A);
        end;
      Node := AstNew(A, 6, 0);
      AstSetA(A, Node, Cond);
      AstSetB(A, Node, ThenNode);
      AstSetC(A, Node, ElseNode);
      Result := Node;
      Exit;
    end;
  if LexKindOf(L) = 12 then
    begin
      Advance(P, L);
      Cond := ParseExpr(P, L, A);
      Expect(P, L, 20, 'do');
      Body := ParseStmt(P, L, A);
      Node := AstNew(A, 7, 0);
      AstSetA(A, Node, Cond);
      AstSetB(A, Node, Body);
      Result := Node;
      Exit;
    end;
  if LexKindOf(L) = 13 then
    begin
      Advance(P, L);
      Node := AstNew(A, 8, 0);
      First := -1;
      Last := -1;
      while (LexKindOf(L) <> 14) and (LexKindOf(L) <> 0) and (P.Errors = 0) do
        begin
          Stmt := ParseStmt(P, L, A);
          if Stmt >= 0 then
            begin
              if First < 0 then
                  First := Stmt
              else
                  AstSetNext(A, Last, Stmt);
              Last := Stmt;
            end;
        end;
      AstSetA(A, Node, First);
      Expect(P, L, 14, 'end');
      Result := Node;
      Exit;
    end;
  Msg := 'statement expected but found ' + LexTokenName(LexKindOf(L));
  ParserError(P, Msg);
end;

function ParserRun(var P: TParser; var L: TLexer; var A: TAst;
  const Src: string): Integer;
var
  ProgramNode, Stmt, First, Last: Integer;
begin
  ParserInit(P);
  AstClear(A);
  LexInit(L, Src);
  ProgramNode := AstNew(A, 9, 0);
  First := -1;
  Last := -1;
  while (LexKindOf(L) <> 0) and (P.Errors = 0) do
    begin
      Stmt := ParseStmt(P, L, A);
      if Stmt >= 0 then
        begin
          if First < 0 then
              First := Stmt
          else
              AstSetNext(A, Last, Stmt);
          Last := Stmt;
        end;
    end;
  AstSetA(A, ProgramNode, First);
  Result := ProgramNode;
  if P.Errors > 0 then
      Result := -1;
end;

function ParserErrors(const P: TParser): Integer;
begin
  Result := P.Errors;
end;

function ParserErrorText(const P: TParser): string;
begin
  Result := P.ErrorText;
end;

end.
