program _016_PascalScript_OneLiner;

{ Demo 016: run one line of PascalScript either on a throwaway engine or injected
  into a paused debug session. }

{$mode objfpc}{$H+}

uses
  Interfaces, Forms, _016_PascalScript_OneLiner_Frm;

begin
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Initialize;
  Application.Title := 'PascalScript 016 - One-Liner Console';
  Application.CreateForm(T_016_PascalScript_OneLiner_Form, _016_PascalScript_OneLiner_Form);
  Application.Run;
end.