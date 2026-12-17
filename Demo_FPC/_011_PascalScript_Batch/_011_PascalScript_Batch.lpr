program _011_PascalScript_Batch;

{ Demo 011: audit a corpus of 200+ real scripts (load, syntax check, run) inside a
  TCompute worker, hosted by a Lazarus/FPC LCL form. }

{$mode objfpc}{$H+}

uses
  Interfaces, Forms, _011_PascalScript_Batch_Frm;

begin
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Initialize;
  Application.Title := 'PascalScript 011 - Script Corpus Audit';
  Application.CreateForm(T_011_PascalScript_Batch_Form, _011_PascalScript_Batch_Form);
  Application.Run;
end.
