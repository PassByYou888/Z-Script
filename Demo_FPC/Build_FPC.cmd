@echo off
rem ---------------------------------------------------------------------------
rem  PascalScript demo suite - FPC / Lazarus build entry point
rem
rem  Usage
rem    Build_FPC.cmd                 build every demo, one after another
rem    Build_FPC.cmd _001_...        build a single demo directory
rem
rem  Both modes pass -B on purpose. lazbuild's incremental check only looks at
rem  source/ppu timestamps, so a change that lives purely in the .lfm (a layout
rem  fix or a published property) would otherwise be compiled into nothing and
rem  the old exe would be launched while the source looks fixed. A forced build
rem  costs a few seconds per demo and removes that whole class of false result.
rem
rem  No absolute path is hard coded except through these two roots, so the tree
rem  can be copied anywhere:
rem    ZROOT   root of the Z libraries           (default X:\)
rem    LAZARUS Lazarus install directory        (default C:\lazarus)
rem
rem  Why the flat mirror exists: fpc 3.2.2 refuses a drive root as a unit or
rem  include directory ("Path "X:\" not found", also for UNC roots), and the
rem  root of X:\ holds Z.Core.pas, Z.Define.inc and the other flat Z units.
rem  A junction cannot point at an SMB volume and a symlink needs a privilege
rem  this session does not have, so the root units are mirrored into ZFLAT and
rem  refreshed (only newer files, /XO) before every build. The mirror can never
rem  shadow the library with old code because it is refreshed first.
rem
rem  Sub directories of ZROOT are used live and need no mirror: ScriptEngine and
rem  ObjectData are passed straight to the compiler.
rem
rem  Every .lpi carries only relative output paths:
rem    objects -> ..\Temp\lib\<demo>
rem    exe     -> ..\Binary\<demo>.exe
rem ---------------------------------------------------------------------------
setlocal enabledelayedexpansion

if "%ZROOT%"=="" set "ZROOT=X:\"
if "%LAZARUS%"=="" set "LAZARUS=C:\lazarus"
if "%ZFLAT%"=="" set "ZFLAT=C:\zcorelib_flat"
set "LAZBUILD=%LAZARUS%\lazbuild.exe"
set "HERE=%~dp0"

if not exist "%LAZBUILD%" (
  echo [build] lazbuild not found: %LAZBUILD%
  exit /b 2
)

if not exist "%ZFLAT%" mkdir "%ZFLAT%"
rem robocopy refuses a trailing backslash on the source ("X:\" is read as an
rem escaped quote by the shell), so the source is reduced to "X:" for the copy.
set "ZSRC=%ZROOT%"
if "%ZSRC:~-1%"=="\" set "ZSRC=%ZSRC:~0,-1%"
echo [mirror] %ZSRC% -> %ZFLAT%
robocopy "%ZSRC%" "%ZFLAT%" *.pas *.inc *.obj *.o /XO /LEV:1 /NJH /NJS /NFL /NDL >nul
if %ERRORLEVEL% GEQ 8 (
  echo [mirror] failed, robocopy exit %ERRORLEVEL%
  exit /b 3
)

set "UNITOPT=--opt=-Fu%ZFLAT% --opt=-Fi%ZFLAT% --opt=-Fu%ZROOT%ScriptEngine --opt=-Fi%ZROOT%ScriptEngine --opt=-Fu%ZROOT%ObjectData"

if "%~1"=="" (
  set "LIST=_001_PascalScript_Hello _002_PascalScript_Editor _003_PascalScript_HostBridge _004_PascalScript_Debugger _005_PascalScript_Units _006_PascalScript_Backends _007_PascalScript_Library _008_PascalScript_Threading _009_PascalScript_Watch _010_PascalScript_Symbols _011_PascalScript_Batch _012_PascalScript_Syntax _013_PascalScript_UnitStore _014_PascalScript_Bytecode _015_PascalScript_UnitGraph _016_PascalScript_OneLiner _017_PascalScript_Native _018_PascalScript_HotReload"
) else (
  set "LIST=%~1"
)
set "REBUILD=-B"

set /a FAILED=0

for %%D in (!LIST!) do (
  if not exist "%HERE%%%D\%%D.lpi" (
    echo [skip] %HERE%%%D\%%D.lpi not found
    set /a FAILED+=1
  ) else (
    echo [build] %%D
    pushd "%HERE%%%D"
    "%LAZBUILD%" !REBUILD! !UNITOPT! "%%D.lpi"
    if errorlevel 1 (
      echo [fail] %%D
      set /a FAILED+=1
    ) else (
      echo [ok]   %%D
    )
    popd
  )
)

echo.
if !FAILED! EQU 0 (
  echo [done] all demos built, exe in %HERE%Binary
  exit /b 0
) else (
  echo [done] !FAILED! demo^(s^) failed
  exit /b 1
)
