program _016_PascalScript_OneLiner;

{$I ..\..\src\ZS.Define.inc}
uses
  Vcl.Forms,
  _016_PascalScript_OneLiner_Frm in '_016_PascalScript_OneLiner_Frm.pas' {T_016_PascalScript_OneLiner_Form};

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(T_016_PascalScript_OneLiner_Form, _016_PascalScript_OneLiner_Form);
  Application.Run;
end.
