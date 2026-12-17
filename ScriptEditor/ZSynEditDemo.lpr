program ZSynEditDemo;

{ 标准 Lazarus 工程入口。
  编译命令（在本目录执行）：lazbuild ZSynEditDemo.lpi
  或从仓库根统一构建：Build-All.cmd
  运行后会出现 SynEdit 编辑器、Run 按钮和日志 Memo。 }

{$mode objfpc}{$H+}
{$codepage utf8}

uses
  Interfaces, Forms,
  ZSynEditDemoMain;

begin
  Application.Title:='';
  Application.Initialize;
  Application.CreateForm(TZSynEditDemoForm, ZSynEditDemoForm);
  Application.Run;
end.
