program _014_PascalScript_Bytecode;

{$I ..\..\src\ZS.Define.inc}
uses
  Vcl.Forms,
  _014_PascalScript_Bytecode_Frm in '_014_PascalScript_Bytecode_Frm.pas' {T_014_PascalScript_Bytecode_Form};

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(T_014_PascalScript_Bytecode_Form, _014_PascalScript_Bytecode_Form);
  Application.Run;
end.
