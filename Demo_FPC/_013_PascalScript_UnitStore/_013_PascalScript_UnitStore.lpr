program _013_PascalScript_UnitStore;

{ Demo 013: serve script units from memory through OnResolveUnit/OnReadUnitText,
  prove no unit file is touched, and probe the strict resolver, hosted by a
  Lazarus/FPC LCL form. }

{$mode objfpc}{$H+}

uses
  Interfaces, Forms, _013_PascalScript_UnitStore_Frm;

begin
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Initialize;
  Application.Title := 'PascalScript 013 - Unit Store';
  Application.CreateForm(T_013_PascalScript_UnitStore_Form, _013_PascalScript_UnitStore_Form);
  Application.Run;
end.