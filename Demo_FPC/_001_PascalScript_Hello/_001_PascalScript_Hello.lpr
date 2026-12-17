program _001_PascalScript_Hello;

{ Demo 001 - PascalScript Hello Host, Lazarus/FPC port.

  The window and every handler live in _001_PascalScript_Hello_Frm; this file
  only boots the LCL application, exactly like the Delphi .dpr did. }

{$mode objfpc}{$H+}

uses
  Interfaces, Forms, _001_PascalScript_Hello_Frm;

begin
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Initialize;
  Application.Title := 'PascalScript 001 - Hello Host';
  Application.CreateForm(T_001_PascalScript_Hello_Form, _001_PascalScript_Hello_Form);
  Application.Run;
end.
