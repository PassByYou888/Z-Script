program _007_PascalScript_Library;

{$I ..\..\src\ZS.Define.inc}
uses
  Vcl.Forms,
  _007_PascalScript_Library_Frm in '_007_PascalScript_Library_Frm.pas' {T_007_PascalScript_Library_Form};

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(T_007_PascalScript_Library_Form, _007_PascalScript_Library_Form);
  Application.Run;
end.
