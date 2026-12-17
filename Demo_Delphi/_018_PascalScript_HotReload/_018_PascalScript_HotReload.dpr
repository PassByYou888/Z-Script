program _018_PascalScript_HotReload;

{$I ..\..\src\ZS.Define.inc}
uses
  Vcl.Forms,
  _018_PascalScript_HotReload_Frm in '_018_PascalScript_HotReload_Frm.pas' {T_018_PascalScript_HotReload_Form};

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(T_018_PascalScript_HotReload_Form, _018_PascalScript_HotReload_Form);
  Application.Run;
end.
