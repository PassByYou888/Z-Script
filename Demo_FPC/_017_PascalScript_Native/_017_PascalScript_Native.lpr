program _017_PascalScript_Native;

{ Demo 017: register host functions by name with tagged value kinds and call them
  from the script without any declaration. }

{$mode objfpc}{$H+}

uses
  Interfaces, Forms, _017_PascalScript_Native_Frm;

begin
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Initialize;
  Application.Title := 'PascalScript 017 - Native Bridge';
  Application.CreateForm(T_017_PascalScript_Native_Form, _017_PascalScript_Native_Form);
  Application.Run;
end.