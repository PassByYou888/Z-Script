program EmbedHost;

{ ZScript Editor Tool 嵌入宿主示例。
  演示宿主仅创建自己的窗体，编辑器通过 ZScriptCompiler.Embed.TZScriptEditorTool
  挂载到 PanelHost，不弹出独立窗口。 }

{$mode objfpc}{$H+}
{$codepage utf8}

uses
  Interfaces, Forms,
  EmbedHost.Main;

begin
  Application.Title := 'ZScript Editor Tool 嵌入宿主示例';
  Application.Initialize;
  Application.CreateForm(TEmbedHostForm, EmbedHostForm);
  Application.Run;
end.