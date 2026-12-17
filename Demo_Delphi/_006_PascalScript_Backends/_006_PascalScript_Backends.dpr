program _006_PascalScript_Backends;

{$I ..\..\src\ZS.Define.inc}
uses
  Vcl.Forms,
  _006_PascalScript_Backends_Frm in '_006_PascalScript_Backends_Frm.pas' {T_006_PascalScript_Backends_Form};

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(T_006_PascalScript_Backends_Form, _006_PascalScript_Backends_Form);
  Application.Run;
end.
