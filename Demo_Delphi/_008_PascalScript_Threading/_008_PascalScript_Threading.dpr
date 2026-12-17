program _008_PascalScript_Threading;

{$I ..\..\src\ZS.Define.inc}
uses
  Vcl.Forms,
  _008_PascalScript_Threading_Frm in '_008_PascalScript_Threading_Frm.pas' {T_008_PascalScript_Threading_Form};

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(T_008_PascalScript_Threading_Form, _008_PascalScript_Threading_Form);
  Application.Run;
end.
