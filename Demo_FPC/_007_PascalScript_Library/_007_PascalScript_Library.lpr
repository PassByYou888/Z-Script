program _007_PascalScript_Library;

{ Demo 007: replays the real ScriptEngine script corpus against recorded output
  expectations. Case data comes from the json file next to the exe. }

{$mode objfpc}{$H+}

uses
  Interfaces, Forms, _007_PascalScript_Library_Frm;

begin
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Initialize;
  Application.Title := 'PascalScript 007 - Script Library';
  Application.CreateForm(T_007_PascalScript_Library_Form, _007_PascalScript_Library_Form);
  Application.Run;
end.
