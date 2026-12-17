program _008_PascalScript_Threading;

{ Demo 008: long script running in a TCompute worker with cooperative cancel,
  hosted by a Lazarus/FPC LCL form. }

{$mode objfpc}{$H+}

uses
  Interfaces, Forms, _008_PascalScript_Threading_Frm;

begin
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Initialize;
  Application.Title := 'PascalScript 008 - Threaded Run and Cancel';
  Application.CreateForm(T_008_PascalScript_Threading_Form, _008_PascalScript_Threading_Form);
  Application.Run;
end.
