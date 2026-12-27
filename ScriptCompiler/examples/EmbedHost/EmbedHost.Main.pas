unit EmbedHost.Main;

{ 最小宿主示例：演示其他 Lazarus + FPC 桌面应用如何把
  ZScript Editor Tool（ZScriptCompiler.Embed.TZScriptEditorTool）嵌入到自己的
  TWinControl 中，并通过公开 API 调用语法检查 / 运行 / 主题字体与运行完成事件。

  该示例只负责宿主框架，不复制编辑器的任何 UI 实现。 }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, ExtCtrls,
  ZScriptCompiler.Embed, ZScriptCompiler.Main;

type
  TEmbedHostForm = class(TForm)
    PanelTop: TPanel;
    LabelHostTitle: TLabel;
    BtnSyntax: TButton;
    BtnRun: TButton;
    LabelRunResult: TLabel;
    PanelHost: TPanel;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure BtnSyntaxClick(Sender: TObject);
    procedure BtnRunClick(Sender: TObject);
  private
    FTool: TZScriptEditorTool;
    procedure HandleRunFinished(Sender: TObject; ASucceeded: Boolean;
      AElapsedMs: Int64; const AErrorMessage: string);
  public
    property Tool: TZScriptEditorTool read FTool;
  end;

var
  EmbedHostForm: TEmbedHostForm;

implementation

{$R *.lfm}

procedure TEmbedHostForm.FormCreate(Sender: TObject);
begin
  FTool := TZScriptEditorTool.Create(Self);
  FTool.OnRunFinished := @HandleRunFinished;
  FTool.Attach(PanelHost);
  LabelRunResult.Caption := '就绪：ZScript Editor Tool 已嵌入宿主面板（可拖动 Splitter）';
end;

procedure TEmbedHostForm.FormShow(Sender: TObject);
begin
  // 宿主窗口完成显示后再把焦点交给嵌入编辑器。
  if FTool <> nil then
      FTool.FocusEditor;
end;

procedure TEmbedHostForm.FormDestroy(Sender: TObject);
begin
  if FTool <> nil then
  begin
    FTool.OnRunFinished := nil;
    FTool.Free;
    FTool := nil;
  end;
end;

procedure TEmbedHostForm.BtnSyntaxClick(Sender: TObject);
begin
  if FTool = nil then
      Exit;
  if FTool.CheckSyntax then
      LabelRunResult.Caption := '语法检查：通过'
  else if FTool.DiagnosticCount > 0 then
      LabelRunResult.Caption := Format('语法错误：第 %d 行第 %d 列 · %s',
        [FTool.GetDiagnosticLine(0), FTool.GetDiagnosticColumn(0),
        FTool.GetDiagnosticMessage(0)])
  else
      LabelRunResult.Caption := '语法检查：存在错误';
end;

procedure TEmbedHostForm.BtnRunClick(Sender: TObject);
begin
  if FTool = nil then
      Exit;
  LabelRunResult.Caption := '脚本运行中…';
  FTool.RunScript;
end;

procedure TEmbedHostForm.HandleRunFinished(Sender: TObject;
  ASucceeded: Boolean; AElapsedMs: Int64; const AErrorMessage: string);
begin
  if ASucceeded then
      LabelRunResult.Caption := Format('宿主收到运行完成：成功，用时 %d ms', [AElapsedMs])
  else
      LabelRunResult.Caption := '宿主收到运行失败：' + AErrorMessage;
end;

end.