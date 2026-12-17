program _005_PascalScript_Units;

{ Demo 005: PascalScript unit system hosted by a Lazarus/FPC LCL form.
  Unit files are created next to the exe and resolved through UnitAliases. }

{$mode objfpc}{$H+}

uses
  Interfaces, Forms, _005_PascalScript_Units_Frm;

begin
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Initialize;
  Application.Title := 'PascalScript 005 - Unit System';
  Application.CreateForm(T_005_PascalScript_Units_Form, _005_PascalScript_Units_Form);
  Application.Run;
end.
