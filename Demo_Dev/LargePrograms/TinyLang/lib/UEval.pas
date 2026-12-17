unit UEval;
{ Tree walking evaluator for TinyLang. It executes the flat AST produced by
  UParser and records every print statement in a TOutput buffer. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UAst, UEnv, UOut;

type
  TEval = record
    Env: TEnv;
    Output: TOutput;
    Steps: Integer;
    ErrorText: string;
  end;

procedure EvalInit(var E: TEval);
function EvalProgram(var E: TEval; const T: TAst; Root: Integer): Int64;
function EvalNode(var E: TEval; const T: TAst; Node: Integer): Int64;
function EvalSteps(const E: TEval): Integer;
function EvalErrorText(const E: TEval): string;

implementation

procedure EvalInit(var E: TEval);
begin
  EnvClear(E.Env);
  OutClear(E.Output);
  E.Steps := 0;
  E.ErrorText := '';
end;

function ApplyOp(Op: Integer; A, B: Int64): Int64;
begin
  if Op = 3 then
      Result := A + B
  else if Op = 4 then
      Result := A - B
  else if Op = 5 then
      Result := A * B
  else if Op = 6 then
    begin
      if B = 0 then
          Result := 0
      else
          Result := A div B;
    end
  else if Op = 9 then
    begin
      if A = B then Result := 1 else Result := 0;
    end
  else if Op = 16 then
    begin
      if A < B then Result := 1 else Result := 0;
    end
  else if Op = 17 then
    begin
      if A > B then Result := 1 else Result := 0;
    end
  else
      Result := 0;
end;

function EvalNode(var E: TEval; const T: TAst; Node: Integer): Int64;
var
  Kind, Child, CondValue: Integer;
  Left, Right: Int64;
begin
  Result := 0;
  if Node < 0 then
      Exit;
  E.Steps := E.Steps + 1;
  if E.Steps > 200000 then
    begin
      E.ErrorText := 'step limit exceeded';
      Exit;
    end;
  Kind := T.Kinds[Node];
  if Kind = 1 then
    begin
      Result := T.Values[Node];
      Exit;
    end;
  if Kind = 2 then
    begin
      Result := EnvGet(E.Env, T.Names[Node]);
      Exit;
    end;
  if Kind = 3 then
    begin
      Left := EvalNode(E, T, T.A[Node]);
      Right := EvalNode(E, T, T.B[Node]);
      Result := ApplyOp(T.Values[Node], Left, Right);
      Exit;
    end;
  if Kind = 4 then
    begin
      Result := EvalNode(E, T, T.B[Node]);
      EnvSet(E.Env, T.Names[Node], Result);
      Exit;
    end;
  if Kind = 5 then
    begin
      Result := EvalNode(E, T, T.B[Node]);
      OutAppend(E.Output, IntToStr(Result));
      Exit;
    end;
  if Kind = 6 then
    begin
      CondValue := EvalNode(E, T, T.A[Node]);
      if CondValue <> 0 then
          Result := EvalNode(E, T, T.B[Node])
      else
          Result := EvalNode(E, T, T.C[Node]);
      Exit;
    end;
  if Kind = 7 then
    begin
      while EvalNode(E, T, T.A[Node]) <> 0 do
        begin
          EvalNode(E, T, T.B[Node]);
          if E.ErrorText <> '' then
              Exit;
        end;
      Result := 0;
      Exit;
    end;
  if (Kind = 8) or (Kind = 9) then
    begin
      Child := T.A[Node];
      while Child >= 0 do
        begin
          Result := EvalNode(E, T, Child);
          if E.ErrorText <> '' then
              Exit;
          Child := AstNext(T, Child);
        end;
      Exit;
    end;
  E.ErrorText := 'unknown node kind: ' + IntToStr(Kind);
end;

function EvalProgram(var E: TEval; const T: TAst; Root: Integer): Int64;
begin
  Result := EvalNode(E, T, Root);
end;

function EvalSteps(const E: TEval): Integer;
begin
  Result := E.Steps;
end;

function EvalErrorText(const E: TEval): string;
begin
  Result := E.ErrorText;
end;

end.
