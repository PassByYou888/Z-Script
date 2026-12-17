program _015_PascalScript_UnitGraph;

{ Demo 015: build the unit dependency graph from the symbol database, render the
  uses tree, the edge list and a cycle check. }

{$mode objfpc}{$H+}

uses
  Interfaces, Forms, _015_PascalScript_UnitGraph_Frm;

begin
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Initialize;
  Application.Title := 'PascalScript 015 - Unit Graph';
  Application.CreateForm(T_015_PascalScript_UnitGraph_Form, _015_PascalScript_UnitGraph_Form);
  Application.Run;
end.