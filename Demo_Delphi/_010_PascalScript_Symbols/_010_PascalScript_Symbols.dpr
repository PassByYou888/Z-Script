program _010_PascalScript_Symbols;

{$I ..\..\src\ZS.Define.inc}
uses
  Vcl.Forms,
  _010_PascalScript_Symbols_Frm in '_010_PascalScript_Symbols_Frm.pas' {T_010_PascalScript_Symbols_Form};

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(T_010_PascalScript_Symbols_Form, _010_PascalScript_Symbols_Form);
  Application.Run;
end.
