{ ToolchainDemo: Free Pascal entry point. }

program ToolchainDemoFPC;

{$IFDEF UNIX}
{$DEFINE UseCThreads}
{$ENDIF}

{$IFDEF FPC}
{$MODE DELPHI}
{$ENDIF}
{$H+}
{$APPTYPE CONSOLE}

uses
  {$IFDEF UseCThreads}cthreads,{$ENDIF}
  SysUtils,
  ToolchainDemoCore;

begin
  Halt(RunToolchainDemo('FPC'));
end.
