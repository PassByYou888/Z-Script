# ToolchainDemo - one script, three toolchains

This demo is the smallest console program that compiles and runs with **FPC,
Lazarus and Delphi** from one shared source tree. It also exercises the host
bridge in both directions:

```text
host  -> engine.SetGlobal('DemoSeed', 21)
script -> reads DemoSeed, computes DemoResult
host  <- engine.GetGlobal('DemoResult') = 42
```

The script is loaded from `ToolchainDemo.zps` when the program starts in
this directory; the same source is embedded as a fallback so the demo still
works when launched from an IDE with another working directory.

## Files

```text
ToolchainDemoCore.pas        shared unit: engine setup, script loading, output
ToolchainDemoFPC.pas         Free Pascal entry point
ToolchainDemoLazarus.lpr     Lazarus entry point
ToolchainDemoDelphi.dpr      Delphi entry point
ToolchainDemo.lpi            Lazarus project
ToolchainDemo.zps         script used by all three programs
```

## Build

From the repository root:

```powershell
pwsh -NoProfile -File Build\Build-All.ps1
```

Or build one backend directly:

```powershell
# FPC
fpc -B -Mdelphi -Fu..\.. -Fu..\..\Vendor\zroot -Fu..\..\Vendor\ObjectData `
  -Fu. -o..\..\Bin\ToolchainDemoFPC.exe ToolchainDemoFPC.pas

# Lazarus
lazbuild --build-all ToolchainDemo.lpi

# Delphi
dcc32 -Q -NSSystem;Winapi;System.Win;Data;Xml;Vcl `
  -I..\..;..\..\Vendor\zroot;..\..\Vendor\ObjectData -U..\..;..\..\Vendor\zroot;..\..\Vendor\ObjectData `
  -NU..\..\tst\build\delphi_units -E..\..\Bin ToolchainDemoDelphi.dpr
```

The build products live in `Bin`, not in this directory:

```text
Bin\ToolchainDemoFPC.exe
Bin\ToolchainDemoLaz.exe
Bin\ToolchainDemoDelphi.exe
```

## Run

Start from this directory so `ToolchainDemo.zps` is picked up:

```powershell
cd $root\Demos\ToolchainDemo
& ..\..\Bin\ToolchainDemoFPC.exe
& ..\..\Bin\ToolchainDemoLaz.exe
& ..\..\Bin\ToolchainDemoDelphi.exe
```

Expected output (the first line changes per backend):

```text
TOOLCHAIN=FPC
seed=21
sum=15
RESULT=42
STATUS=OK
```

Lazarus prints `TOOLCHAIN=Lazarus`, Delphi prints `TOOLCHAIN=Delphi`; the
remaining lines are identical. `Build\Test-All.ps1` checks this contract for
all three products.

## Notes

- The demo deliberately does **not** use a generated wrapper. It shows the
  direct `TZPascalScriptEngine` global bridge. Generated wrappers are produced
  by ShimGen and consumed by the ScriptEditor demo projects.
- `ToolchainDemoCore` is plain Delphi-mode Pascal and avoids LCL/VCL, so the
  same unit is usable in a console build under all three compilers.
