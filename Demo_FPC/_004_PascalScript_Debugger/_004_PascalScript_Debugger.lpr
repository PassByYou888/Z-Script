program _004_PascalScript_Debugger;

{ Demo 004: PascalScript step debugger hosted by a Lazarus/FPC LCL form.
  The form unit owns the worker thread + debugger hand-shake; this program
  only boots the LCL application. }

{$mode objfpc}{$H+}

uses
  Interfaces, Forms, _004_PascalScript_Debugger_Frm;

begin
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Initialize;
  Application.Title := 'PascalScript 004 - Step Debugger';
  Application.CreateForm(T_004_PascalScript_Debugger_Form, _004_PascalScript_Debugger_Form);
  Application.Run;
end.
