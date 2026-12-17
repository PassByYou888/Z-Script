program _002_PascalScript_Editor;

{ Demo 002 - PascalScript Editor, Lazarus/FPC port.

  The window, the engine host and every handler live in
  _002_PascalScript_Editor_Frm; this file only boots the LCL application. }

{$mode objfpc}{$H+}

uses
  Interfaces, Forms, _002_PascalScript_Editor_Frm;

begin
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Initialize;
  Application.Title := 'PascalScript 002 - Script Editor';
  Application.CreateForm(T_002_PascalScript_Editor_Form, _002_PascalScript_Editor_Form);
  Application.Run;
end.
