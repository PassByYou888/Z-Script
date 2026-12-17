program _003_PascalScript_HostBridge;

{ Demo 003 - PascalScript Host Bridge, Lazarus/FPC port.

  Three units make the demo: the host class
  (_003_PascalScript_HostBridge_Host), the hand written wrapper that exposes it
  to the script ABI (_003_PascalScript_HostBridge_Wrapper) and the form. This
  file only boots the LCL application. }

{$mode objfpc}{$H+}

uses
  Interfaces, Forms, _003_PascalScript_HostBridge_Frm;

begin
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Initialize;
  Application.Title := 'PascalScript 003 - Host Bridge';
  Application.CreateForm(T_003_PascalScript_HostBridge_Form, _003_PascalScript_HostBridge_Form);
  Application.Run;
end.
