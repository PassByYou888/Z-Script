program ShimGenLaz;

{ Lazarus/FPC entry point for ShimGen.

  Build:
    lazbuild ShimGenLaz.lpi
  The generator itself lives in ShimGenCore.pas; the form only collects input,
  watches the worker thread and shows the preview and the log. All build
  artifacts go to the repository's tst tree, never next to the sources. }

{$mode objfpc}{$H+}
{$codepage utf8}

uses
  SysUtils, Interfaces, Forms,
  ZS.Core, ShimGenCore, ShimGenLazMain;

begin
  ShimGenBootTrace('program start');
  Application.Title := 'ZPascalScript_Shim_gen';
  Application.Initialize;
  ShimGenBootTrace('application initialized');
  Application.CreateForm(TShimGenLazForm, ShimGenLazForm);
  ShimGenBootTrace('main form created');
  Application.Run;
  ShimGenBootTrace('message loop finished');
end.
