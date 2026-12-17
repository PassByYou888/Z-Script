program _010_PascalScript_Symbols;

{ Demo 010: browse the symbol database the parser built for a three unit script,
  hosted by a Lazarus/FPC LCL form. }

{$mode objfpc}{$H+}

uses
  Interfaces, Forms, _010_PascalScript_Symbols_Frm;

begin
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Initialize;
  Application.Title := 'PascalScript 010 - Symbol Browser';
  Application.CreateForm(T_010_PascalScript_Symbols_Form, _010_PascalScript_Symbols_Form);
  Application.Run;
end.
