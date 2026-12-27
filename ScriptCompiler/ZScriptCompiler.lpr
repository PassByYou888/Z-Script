program ZScriptCompiler;

{ ZScriptCompiler —— ZScript Editor Tool：Lazarus + FPC 脚本编辑器工具独立入口。
  也可被其他 Lazarus + FPC 应用通过 ZScriptCompiler.Embed.TZScriptEditorTool 嵌入使用。
  编译（本目录）：lazbuild ZScriptCompiler.lpi
  也可以直接双击编译产物：..\build\bin\laz\ZScriptCompiler.exe
  自测：ZScriptCompiler.exe --selftest }

{$mode objfpc}{$H+}
{$codepage utf8}

uses
  Interfaces, Forms,
  ZScriptCompiler.Main;

begin
  Application.Title := 'ZScript Editor Tool';
  Application.Initialize;
  Application.CreateForm(TZScriptCompilerForm, ZScriptCompilerForm);
  Application.Run;
end.