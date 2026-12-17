program _012_PascalScript_Syntax;

{ Demo 012: syntax bench - idle-driven CheckSyntax, an issues list with caret
  jumps, and a worker-backed Run, hosted by a Lazarus/FPC LCL form. }

{$mode objfpc}{$H+}

uses
  Interfaces, Forms, _012_PascalScript_Syntax_Frm;

begin
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Initialize;
  Application.Title := 'PascalScript 012 - Syntax Bench';
  Application.CreateForm(T_012_PascalScript_Syntax_Form, _012_PascalScript_Syntax_Form);
  Application.Run;
end.
