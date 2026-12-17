@echo off
rem ===========================================================================
rem Z-Script build driver (Windows command prompt).
rem
rem   make.cmd [all ^| cli ^| gui ^| delphi ^| demos ^| gen ^| clean]
rem
rem   all     build the Lazarus/FPC CLI and GUI projects (default)
rem   cli     build the console demo: ToolchainDemo (Lazarus/FPC)
rem   gui     build the GUI tools: ScriptEditor, ShimGen (Lazarus/LCL)
rem   delphi  build all Delphi projects (console + VCL GUI)
rem   demos   build the 18 Lazarus demos and the 18 Delphi demos
rem   gen     regenerate every .lpi / .dproj from zscript.pms via pmmake
rem   clean   delete ZSCRIPT_OUT (default C:\Temp\Z-Script)
rem
rem All compiler intermediates and executables are written below ZSCRIPT_OUT
rem (default C:\Temp\Z-Script), so the source tree stays clean.  Every path
rem used by this script is relative to the repository root (%~dp0); only the
rem external tools and the output root can be overridden from the environment:
rem
rem   ZSCRIPT_OUT     output root            (default C:\Temp\Z-Script)
rem   LAZBUILD        path to lazbuild.exe   (default: found on PATH, else C:\lazarus\lazbuild.exe)
rem   DELPHI_BDS      Delphi Studio folder   (default C:\Program Files (x86)\Embarcadero\Studio\37.0)
rem   MSBUILD_EXE     path to MSBuild.exe    (default: found on PATH, else VS2022)
rem   PMMAKE_EXE      path to pmmake.exe     (only needed by the "gen" target)
rem
rem The generated project files carry a Release build mode, so --bm=Release is
rem used; the -FU / -FE options only redirect the output directories and never
rem change what is compiled.
rem ===========================================================================
setlocal EnableExtensions

set "ROOT=%~dp0"
if not defined ZSCRIPT_OUT set "ZSCRIPT_OUT=C:\Temp\Z-Script"

set "TARGET=%~1"
if "%TARGET%"=="" set "TARGET=all"

if /i "%TARGET%"=="clean" goto :clean
if /i "%TARGET%"=="gen" goto :gen
if /i "%TARGET%"=="cli" goto :cli
if /i "%TARGET%"=="gui" goto :gui
if /i "%TARGET%"=="delphi" goto :delphi
if /i "%TARGET%"=="demos" goto :demos
if /i "%TARGET%"=="all" goto :all
echo error: unknown target "%TARGET%"
echo usage: make.cmd [all ^| cli ^| gui ^| delphi ^| demos ^| gen ^| clean]
exit /b 2

:all
call :build_cli || exit /b 1
call :build_gui || exit /b 1
echo.
echo Build finished: CLI and GUI are in "%ZSCRIPT_OUT%\bin".
exit /b 0

:cli
call :build_cli || exit /b 1
exit /b 0

:gui
call :build_gui || exit /b 1
exit /b 0

:delphi
call :build_delphi || exit /b 1
exit /b 0

:demos
call :build_demos || exit /b 1
exit /b 0

:gen
if defined PMMAKE_EXE goto :gen_run
for %%I in (pmmake.exe) do set "PMMAKE_EXE=%%~$PATH:I"
:gen_run
if not defined PMMAKE_EXE (
  echo error: pmmake.exe not found - add it to PATH or set PMMAKE_EXE
  exit /b 1
)
pushd "%ROOT%"
"%PMMAKE_EXE%" zscript.pms
set "RC=%ERRORLEVEL%"
popd
exit /b %RC%

:clean
if exist "%ZSCRIPT_OUT%" rmdir /s /q "%ZSCRIPT_OUT%"
call :clean_scratch
echo Cleaned "%ZSCRIPT_OUT%".
exit /b 0

rem ---------------------------------------------------------------------------
rem :build_cli - Lazarus/FPC console projects
rem ---------------------------------------------------------------------------
:build_cli
call :find_lazbuild || exit /b 1
call :clean_scratch
if not exist "%ZSCRIPT_OUT%\units\cli\toolchain" mkdir "%ZSCRIPT_OUT%\units\cli\toolchain"
if not exist "%ZSCRIPT_OUT%\bin\laz" mkdir "%ZSCRIPT_OUT%\bin\laz"
echo [cli] lazbuild Demo_Dev\ToolchainDemo\ToolchainDemoLazarus.lpi (Release)
"%LAZBUILD%" "%ROOT%Demo_Dev\ToolchainDemo\ToolchainDemoLazarus.lpi" --bm=Release "--opt=-FU%ZSCRIPT_OUT%\units\cli\toolchain" "--opt=-FE%ZSCRIPT_OUT%\bin\laz"
if errorlevel 1 (
  call :clean_scratch
  echo error: ToolchainDemo Lazarus build failed
  exit /b 1
)
call :clean_scratch
exit /b 0

rem ---------------------------------------------------------------------------
rem :build_gui - Lazarus/LCL GUI projects
rem ---------------------------------------------------------------------------
:build_gui
call :find_lazbuild || exit /b 1
call :clean_scratch
if not exist "%ZSCRIPT_OUT%\units\gui\editor" mkdir "%ZSCRIPT_OUT%\units\gui\editor"
if not exist "%ZSCRIPT_OUT%\units\gui\shimgen" mkdir "%ZSCRIPT_OUT%\units\gui\shimgen"
if not exist "%ZSCRIPT_OUT%\bin\laz" mkdir "%ZSCRIPT_OUT%\bin\laz"
echo [gui] lazbuild ScriptEditor\ZSynEditDemo.lpi (Release)
"%LAZBUILD%" "%ROOT%ScriptEditor\ZSynEditDemo.lpi" --bm=Release "--opt=-FU%ZSCRIPT_OUT%\units\gui\editor" "--opt=-FE%ZSCRIPT_OUT%\bin\laz"
if errorlevel 1 (
  call :clean_scratch
  echo error: ScriptEditor Lazarus build failed
  exit /b 1
)
echo [gui] lazbuild ShimGen\ShimGenLaz.lpi (Release)
"%LAZBUILD%" "%ROOT%ShimGen\ShimGenLaz.lpi" --bm=Release "--opt=-FU%ZSCRIPT_OUT%\units\gui\shimgen" "--opt=-FE%ZSCRIPT_OUT%\bin\laz"
if errorlevel 1 (
  call :clean_scratch
  echo error: ShimGen Lazarus build failed
  exit /b 1
)
call :clean_scratch
exit /b 0

rem ---------------------------------------------------------------------------
rem :build_delphi - Delphi (Win64) console and VCL GUI projects
rem ---------------------------------------------------------------------------
:build_delphi
call :find_delphi_tools || exit /b 1
call "%DELPHI_BDS%\bin\rsvars.bat" >nul
if not exist "%ZSCRIPT_OUT%\bin\delphi" mkdir "%ZSCRIPT_OUT%\bin\delphi"
call :msbuild_one "Demo_Dev\ToolchainDemo\ToolchainDemoDelphi.dproj" toolchain || exit /b 1
call :msbuild_one "ScriptEditor\ZSynEditEditorDelphi.dproj" editor || exit /b 1
call :msbuild_one "ShimGen\ShimGenDelphi.dproj" shimgen || exit /b 1
exit /b 0

rem ---------------------------------------------------------------------------
rem :build_demos - every Lazarus demo then every Delphi demo
rem ---------------------------------------------------------------------------
:build_demos
call :find_lazbuild || exit /b 1
if not exist "%ZSCRIPT_OUT%\bin\laz\demos" mkdir "%ZSCRIPT_OUT%\bin\laz\demos"
for %%D in (_001_PascalScript_Hello _002_PascalScript_Editor _003_PascalScript_HostBridge _004_PascalScript_Debugger _005_PascalScript_Units _006_PascalScript_Backends _007_PascalScript_Library _008_PascalScript_Threading _009_PascalScript_Watch _010_PascalScript_Symbols _011_PascalScript_Batch _012_PascalScript_Syntax _013_PascalScript_UnitStore _014_PascalScript_Bytecode _015_PascalScript_UnitGraph _016_PascalScript_OneLiner _017_PascalScript_Native _018_PascalScript_HotReload) do (
  if not exist "%ZSCRIPT_OUT%\units\demos\laz\%%D" mkdir "%ZSCRIPT_OUT%\units\demos\laz\%%D"
  echo [demos/laz] %%D
  "%LAZBUILD%" "%ROOT%Demo_FPC\%%D\%%D.lpi" --bm=Release "--opt=-FU%ZSCRIPT_OUT%\units\demos\laz\%%D" "--opt=-FE%ZSCRIPT_OUT%\bin\laz\demos"
  if errorlevel 1 goto :demo_laz_fail
)
call :clean_scratch
call :find_delphi_tools || exit /b 1
call "%DELPHI_BDS%\bin\rsvars.bat" >nul
if not exist "%ZSCRIPT_OUT%\bin\delphi\demos" mkdir "%ZSCRIPT_OUT%\bin\delphi\demos"
for %%D in (_001_PascalScript_Hello _002_PascalScript_Editor _003_PascalScript_HostBridge _004_PascalScript_Debugger _005_PascalScript_Units _006_PascalScript_Backends _007_PascalScript_Library _008_PascalScript_Threading _009_PascalScript_Watch _010_PascalScript_Symbols _011_PascalScript_Batch _012_PascalScript_Syntax _013_PascalScript_UnitStore _014_PascalScript_Bytecode _015_PascalScript_UnitGraph _016_PascalScript_OneLiner _017_PascalScript_Native _018_PascalScript_HotReload) do (
  echo [demos/delphi] %%D
  call :msbuild_demo "Demo_Delphi\%%D\%%D.dproj" "%%D" || exit /b 1
)
exit /b 0

:demo_laz_fail
call :clean_scratch
echo error: Lazarus demo build failed
exit /b 1

rem ---------------------------------------------------------------------------
rem :clean_scratch - remove the .compiled state files lazbuild writes next to
rem the UnitOutputDirectory declared in the .lpi (the real .ppu/.o/.exe files
rem are already redirected to ZSCRIPT_OUT by -FU / -FE).
rem ---------------------------------------------------------------------------
:clean_scratch
if exist "%ROOT%build" rmdir /s /q "%ROOT%build" >nul 2>&1
exit /b 0

rem ---------------------------------------------------------------------------
rem :msbuild_one <relative dproj> <short name>
rem ---------------------------------------------------------------------------
:msbuild_one
set "PROJ=%~1"
set "NAME=%~2"
if not exist "%ZSCRIPT_OUT%\delphi\dcu\%NAME%" mkdir "%ZSCRIPT_OUT%\delphi\dcu\%NAME%"
echo [delphi] msbuild %PROJ% (Release, Win64)
"%MSBUILD_EXE%" "%ROOT%%PROJ%" /t:Build /p:Config=Release /p:Platform=Win64 ^
  /p:DCC_DcuOutput="%ZSCRIPT_OUT%\delphi\dcu\%NAME%" /p:DCC_ExeOutput="%ZSCRIPT_OUT%\bin\delphi" ^
  /nologo /v:minimal
if errorlevel 1 (
  echo error: Delphi build failed: %PROJ%
  exit /b 1
)
exit /b 0

rem ---------------------------------------------------------------------------
rem :msbuild_demo <relative dproj> <short name>
rem ---------------------------------------------------------------------------
:msbuild_demo
set "PROJ=%~1"
set "NAME=%~2"
if not exist "%ZSCRIPT_OUT%\delphi\dcu\demos\%NAME%" mkdir "%ZSCRIPT_OUT%\delphi\dcu\demos\%NAME%"
echo [demos/delphi] msbuild %PROJ% (Release, Win64)
"%MSBUILD_EXE%" "%ROOT%%PROJ%" /t:Build /p:Config=Release /p:Platform=Win64 ^
  /p:DCC_DcuOutput="%ZSCRIPT_OUT%\delphi\dcu\demos\%NAME%" /p:DCC_ExeOutput="%ZSCRIPT_OUT%\bin\delphi\demos" ^
  /nologo /v:minimal
if errorlevel 1 (
  echo error: Delphi demo build failed: %PROJ%
  exit /b 1
)
exit /b 0

rem ---------------------------------------------------------------------------
rem helper lookups
rem ---------------------------------------------------------------------------
:find_lazbuild
if defined LAZBUILD exit /b 0
for %%I in (lazbuild.exe) do set "LAZBUILD=%%~$PATH:I"
if not defined LAZBUILD if exist "C:\lazarus\lazbuild.exe" set "LAZBUILD=C:\lazarus\lazbuild.exe"
if not defined LAZBUILD (
  echo error: lazbuild.exe not found - add it to PATH or set LAZBUILD
  exit /b 1
)
exit /b 0

:find_delphi_tools
if not defined DELPHI_BDS set "DELPHI_BDS=C:\Program Files (x86)\Embarcadero\Studio\37.0"
if not exist "%DELPHI_BDS%\bin\rsvars.bat" (
  echo error: rsvars.bat not found under "%DELPHI_BDS%" - set DELPHI_BDS
  exit /b 1
)
if not defined MSBUILD_EXE call :find_msbuild
if not defined MSBUILD_EXE (
  echo error: MSBuild.exe not found - set MSBUILD_EXE
  exit /b 1
)
exit /b 0

:find_msbuild
for %%I in (msbuild.exe) do set "MSBUILD_EXE=%%~$PATH:I"
if defined MSBUILD_EXE exit /b 0
for %%E in (BuildTools Professional Enterprise Community) do (
  if not defined MSBUILD_EXE if exist "C:\Program Files\Microsoft Visual Studio\2022\%%E\MSBuild\Current\Bin\MSBuild.exe" (
    set "MSBUILD_EXE=C:\Program Files\Microsoft Visual Studio\2022\%%E\MSBuild\Current\Bin\MSBuild.exe"
  )
)
exit /b 0