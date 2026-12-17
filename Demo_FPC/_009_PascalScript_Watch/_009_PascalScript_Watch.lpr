program _009_PascalScript_Watch;

{ Demo 009: watch window - evaluate expressions and rewrite variables while the
  script is paused on a breakpoint, hosted by a Lazarus/FPC LCL form. }

{$mode objfpc}{$H+}

uses
  Interfaces, Forms, _009_PascalScript_Watch_Frm;

begin
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Initialize;
  Application.Title := 'PascalScript 009 - Watch and Evaluate';
  Application.CreateForm(T_009_PascalScript_Watch_Form, _009_PascalScript_Watch_Form);
  Application.Run;
end.
