program _014_PascalScript_Bytecode;

{ Demo 014: inspect what the engine compiles the script into, then run the same
  script on the tree walker and on the stack VM and compare the results. }

{$mode objfpc}{$H+}

uses
  Interfaces, Forms, _014_PascalScript_Bytecode_Frm;

begin
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Initialize;
  Application.Title := 'PascalScript 014 - Bytecode Inspector';
  Application.CreateForm(T_014_PascalScript_Bytecode_Form, _014_PascalScript_Bytecode_Form);
  Application.Run;
end.