program _009_PascalScript_Watch;

{$I ..\..\src\ZS.Define.inc}
uses
  Vcl.Forms,
  _009_PascalScript_Watch_Frm in '_009_PascalScript_Watch_Frm.pas' {T_009_PascalScript_Watch_Form};

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(T_009_PascalScript_Watch_Form, _009_PascalScript_Watch_Form);
  Application.Run;
end.
