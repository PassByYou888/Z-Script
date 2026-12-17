program _013_PascalScript_UnitStore;

{$I ..\..\src\ZS.Define.inc}
uses
  Vcl.Forms,
  _013_PascalScript_UnitStore_Frm in '_013_PascalScript_UnitStore_Frm.pas' {T_013_PascalScript_UnitStore_Form};

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(T_013_PascalScript_UnitStore_Form, _013_PascalScript_UnitStore_Form);
  Application.Run;
end.
