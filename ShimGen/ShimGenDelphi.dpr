program ShimGenDelphi;

{ Delphi/VCL entry point for ShimGen.

  Build:
    msbuild ShimGenDelphi.dproj /p:Config=Release /p:Platform=Win32
  or the repository script:
    Build\Build-All.ps1

  Every output (exe, dcu, crash log) stays inside the repository's tst tree so
  a build never dirties the source folder. }

{$DEFINE FPC_DELPHI_MODE}
{$I ..\src\ZS.Define.inc}

uses
  System.SysUtils, System.IOUtils, Vcl.Forms,
  ShimGenCore in 'ShimGenCore.pas',
  ShimGenDelphiMain in 'ShimGenDelphiMain.pas',
  ShimGenBatchDelphiForm in 'ShimGenBatchDelphiForm.pas' {ShimGenBatchDelphiForm},
  ShimGenUiProbe in 'ShimGenUiProbe.pas';

procedure LogException(E: Exception);
begin
  { A crash during form creation would otherwise leave no trace at all; the
    file lands next to the executable, which lives in tst\bin. }
  TFile.WriteAllText(ExtractFilePath(ParamStr(0)) + 'ShimGenDelphi_error.txt',
    E.ClassName + ': ' + E.Message + sLineBreak + E.StackTrace);
end;

begin
  ShimGenBootTrace('program start');
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  try
    Application.CreateForm(TShimGenDelphiForm, ShimGenDelphiForm);
  except
    on E: Exception do
      begin
        LogException(E);
        raise;
      end;
  end;
  ShimGenBootTrace('main form created');
  Application.Run;
  ShimGenBootTrace('message loop finished');
end.
