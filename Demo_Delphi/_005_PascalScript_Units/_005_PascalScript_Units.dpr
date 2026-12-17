program _005_PascalScript_Units;

{$I ..\..\src\ZS.Define.inc}
uses
  Vcl.Forms,
  _005_PascalScript_Units_Frm in '_005_PascalScript_Units_Frm.pas' {T_005_PascalScript_Units_Form};

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(T_005_PascalScript_Units_Form, _005_PascalScript_Units_Form);
  Application.Run;
end.
