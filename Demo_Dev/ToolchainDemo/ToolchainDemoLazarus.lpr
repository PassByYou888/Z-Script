{ ToolchainDemo: Lazarus entry point. }

program ToolchainDemoLazarus;

{$mode delphi}{$H+}

uses
  SysUtils,
  ToolchainDemoCore;

begin
  Halt(RunToolchainDemo('Lazarus'));
end.
