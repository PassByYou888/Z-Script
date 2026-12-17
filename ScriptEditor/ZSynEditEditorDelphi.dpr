program ZSynEditEditorDelphi;

{ Script IDE, Delphi/VCL build. Same feature set as the Lazarus build minus
  anything that would need SynEdit: the editor is a TRichEdit with a separate
  line-number gutter, breakpoints and single stepping drive the real debugger,
  and the symbol search pane is shared with the Lazarus build. }

{$DEFINE FPC_DELPHI_MODE}
{$I ..\src\ZS.Define.inc}

uses
  Vcl.Forms,
  ZSynEditEditorDelphiMain in 'ZSynEditEditorDelphiMain.pas' {ZSynEditEditorForm},
  ScriptSymbolIndex in 'ScriptSymbolIndex.pas';

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(TZSynEditEditorForm, ZSynEditEditorForm);
  Application.Run;
end.
