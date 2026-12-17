program _006_PascalScript_Backends;

{ Demo 006: PascalScript execution backends (tree-walk vs bytecode) hosted by a
  Lazarus/FPC LCL form. }

{$mode objfpc}{$H+}

uses
  Interfaces, Forms, _006_PascalScript_Backends_Frm;

begin
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Initialize;
  Application.Title := 'PascalScript 006 - Execution Backends';
  Application.CreateForm(T_006_PascalScript_Backends_Form, _006_PascalScript_Backends_Form);
  Application.Run;
end.
