program _002_PascalScript_Editor;

{$I ..\..\src\ZS.Define.inc}
uses
  Vcl.Forms,
  _002_PascalScript_Editor_Frm in '_002_PascalScript_Editor_Frm.pas' {T_002_PascalScript_Editor_Form};

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(T_002_PascalScript_Editor_Form, _002_PascalScript_Editor_Form);
  Application.Run;
end.
