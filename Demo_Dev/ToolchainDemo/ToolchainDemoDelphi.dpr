{ ToolchainDemo: Delphi entry point. }

program ToolchainDemoDelphi;

{$APPTYPE CONSOLE}

{$I ..\..\src\ZS.Define.inc}
uses
  SysUtils,
  ToolchainDemoCore;

begin
  Halt(RunToolchainDemo('Delphi'));
end.
