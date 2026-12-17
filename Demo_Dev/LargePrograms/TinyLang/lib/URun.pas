unit URun;
{ One call front end: parse a source string, evaluate it and hand back the AST,
  environment, output and diagnostics. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UAst, ULexer, UEnv, UOut, UParser, UEval;

function RunSource(const Src: string; var Ast: TAst; var Env: TEnv;
  var OutBuf: TOutput; var Steps: Integer; var ErrorText: string): Boolean;

implementation

function RunSource(const Src: string; var Ast: TAst; var Env: TEnv;
  var OutBuf: TOutput; var Steps: Integer; var ErrorText: string): Boolean;
var
  P: TParser;
  L: TLexer;
  E: TEval;
  Root: Integer;
begin
  Result := False;
  ErrorText := '';
  Steps := 0;
  ParserInit(P);
  Root := ParserRun(P, L, Ast, Src);
  if Root < 0 then
    begin
      ErrorText := ParserErrorText(P);
      Exit;
    end;
  EvalInit(E);
  EvalProgram(E, Ast, Root);
  Env := E.Env;
  OutBuf := E.Output;
  Steps := E.Steps;
  if EvalErrorText(E) <> '' then
    begin
      ErrorText := EvalErrorText(E);
      Exit;
    end;
  Result := True;
end;

end.
