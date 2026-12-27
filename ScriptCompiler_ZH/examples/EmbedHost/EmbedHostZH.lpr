program EmbedHostZH;

{ ZScript Editor Tool 中文版嵌入宿主示例（Lazarus + FPC / LCL）。
  把 ZScriptCompiler.Embed.TZScriptEditorTool 挂载到 PanelHost，不弹出独立窗口。 }

{$mode objfpc}{$H+}
{$codepage utf8}

uses
  Interfaces, Forms,
  EmbedHost.Main;

begin
  Application.Title := 'ZScript Editor Tool 中文版嵌入宿主示例';
  Application.Initialize;
  Application.CreateForm(TEmbedHostForm, EmbedHostForm);
  Application.Run;
end.