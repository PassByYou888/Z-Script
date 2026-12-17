program _015_PascalScript_UnitGraph;

{$I ..\..\src\ZS.Define.inc}
uses
  Vcl.Forms,
  _015_PascalScript_UnitGraph_Frm in '_015_PascalScript_UnitGraph_Frm.pas' {T_015_PascalScript_UnitGraph_Form};

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(T_015_PascalScript_UnitGraph_Form, _015_PascalScript_UnitGraph_Form);
  Application.Run;
end.
