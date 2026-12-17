program _012_PascalScript_Syntax;

{$I ..\..\src\ZS.Define.inc}
uses
  Vcl.Forms,
  _012_PascalScript_Syntax_Frm in '_012_PascalScript_Syntax_Frm.pas' {T_012_PascalScript_Syntax_Form};

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(T_012_PascalScript_Syntax_Form, _012_PascalScript_Syntax_Form);
  Application.Run;
end.
