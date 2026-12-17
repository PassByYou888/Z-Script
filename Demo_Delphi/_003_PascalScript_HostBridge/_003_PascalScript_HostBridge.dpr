program _003_PascalScript_HostBridge;

{$I ..\..\src\ZS.Define.inc}
uses
  Vcl.Forms,
  _003_PascalScript_HostBridge_Frm in '_003_PascalScript_HostBridge_Frm.pas' {T_003_PascalScript_HostBridge_Form},
  _003_PascalScript_HostBridge_Wrapper in '_003_PascalScript_HostBridge_Wrapper.pas',
  _003_PascalScript_HostBridge_Host in '_003_PascalScript_HostBridge_Host.pas';

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(T_003_PascalScript_HostBridge_Form, _003_PascalScript_HostBridge_Form);
  Application.Run;
end.
