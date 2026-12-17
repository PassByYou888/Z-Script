program _017_PascalScript_Native;

{$I ..\..\src\ZS.Define.inc}
uses
  Vcl.Forms,
  _017_PascalScript_Native_Frm in '_017_PascalScript_Native_Frm.pas' {T_017_PascalScript_Native_Form};

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(T_017_PascalScript_Native_Form, _017_PascalScript_Native_Form);
  Application.Run;
end.
