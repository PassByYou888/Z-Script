program _004_PascalScript_Debugger;

{$I ..\..\src\ZS.Define.inc}
uses
  Vcl.Forms,
  _004_PascalScript_Debugger_Frm in '_004_PascalScript_Debugger_Frm.pas' {T_004_PascalScript_Debugger_Form};

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(T_004_PascalScript_Debugger_Form, _004_PascalScript_Debugger_Form);
  Application.Run;
end.
