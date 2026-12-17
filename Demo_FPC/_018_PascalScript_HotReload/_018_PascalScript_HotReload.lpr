program _018_PascalScript_HotReload;

{ Demo 018: watch a script file next to the exe and reload it whenever its
  timestamp changes, without restarting the host. }

{$mode objfpc}{$H+}

uses
  Interfaces, Forms, _018_PascalScript_HotReload_Frm;

begin
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Initialize;
  Application.Title := 'PascalScript 018 - Hot Reload';
  Application.CreateForm(T_018_PascalScript_HotReload_Form, _018_PascalScript_HotReload_Form);
  Application.Run;
end.