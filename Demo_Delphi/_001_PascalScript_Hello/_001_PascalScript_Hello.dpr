program _001_PascalScript_Hello;

{$I ..\..\src\ZS.Define.inc}
uses
  Vcl.Forms,
  _001_PascalScript_Hello_Frm in '_001_PascalScript_Hello_Frm.pas' {T_001_PascalScript_Hello_Form};

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(T_001_PascalScript_Hello_Form, _001_PascalScript_Hello_Form);
  Application.Run;
end.
