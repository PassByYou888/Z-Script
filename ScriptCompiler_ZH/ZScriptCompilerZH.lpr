program ZScriptCompilerZH;

{ ZScriptCompilerZH —— ZScript Editor Tool 中文版独立模板：Lazarus + FPC 脚本编辑器工具入口。
  与英文版独立模板 ScriptCompiler/ 并列，本目录为纯中文界面模板。
  也可被其他 Lazarus + FPC 应用通过 ZScriptCompiler.Embed.TZScriptEditorTool 嵌入使用。
  编译（本目录）：lazbuild ZScriptCompilerZH.lpi
  构建产物：build\bin\laz\ZScriptCompilerZH.exe
  自测：ZScriptCompilerZH.exe --selftest }

{$mode objfpc}{$H+}
{$codepage utf8}

uses
  Interfaces, Forms,
  ZScriptCompiler.Main;

begin
  Application.Title := 'ZScript 编辑器工具（中文版）';
  Application.Initialize;
  Application.CreateForm(TZScriptCompilerForm, ZScriptCompilerForm);
  Application.Run;
end.