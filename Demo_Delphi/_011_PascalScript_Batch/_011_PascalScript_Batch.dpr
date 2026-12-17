program _011_PascalScript_Batch;

{$I ..\..\src\ZS.Define.inc}
uses
  Vcl.Forms,
  _011_PascalScript_Batch_Frm in '_011_PascalScript_Batch_Frm.pas' {T_011_PascalScript_Batch_Form};

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(T_011_PascalScript_Batch_Form, _011_PascalScript_Batch_Form);
  Application.Run;
end.
