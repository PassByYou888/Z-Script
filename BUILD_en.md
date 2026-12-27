# Z-Script Build Guide

> Language: [中文构建文档](BUILD.md) | [中文 README](README.md) | [English README](README_en.md)

This document covers one thing only: **generate `.lpi` / `.dproj` from source, then build them**.

- There is **no `make.cmd` in the repository root anymore** — do not recreate it;
- Run every command below **line by line in Windows Command Prompt (`cmd.exe`)** (not PowerShell, not a `.bat` file);
- All compiler intermediates and executables go to `<temp>\Z-Script`, keeping the source tree clean.

---

## 0. The short version

| What you want | What you need | Core command |
|---|---|---|
| Generate or regenerate `.lpi` / `.dproj` | Z-PasMake (`pmmake.exe`) | `"%PM%" zscript.pms` |
| Build Lazarus/FPC projects | Lazarus 4.x + FPC 3.2.2 (tested: 4.8 / 3.2.2) | `lazbuild.exe <project>.lpi --bm=Release ...` |
| Build Delphi projects | Delphi 10.3+ (tested: Delphi 13 / 37.0) + MSBuild | `msbuild <project>.dproj /t:Build /p:Config=Release ...` |

`src/` is self-contained: the PascalScript engine, Z base library and `Z.Define.inc` all live inside the repository. **No additional Z library download and no global library search path setup are needed.**

---

## 1. Requirements at a glance

| Component | Purpose | Version requirement | Download |
|---|---|---|---|
| **Z-PasMake** (CLI `pmmake.exe`) | Generate `.lpi` / `.dproj` from `zscript.pms` | Prefer the `v1.1` prebuilt package (Windows x64, built with Lazarus 4.8 + FPC 3.2.2) | Project: <https://github.com/PassByYou888/Z-PasMake> ｜ Prebuilt package: <https://github.com/PassByYou888/Z-PasMake/releases/tag/v1.1> ｜ All releases: <https://github.com/PassByYou888/Z-PasMake/releases> |
| **Lazarus + FPC** | Build `.lpi` (LCL / SynEdit GUI and FPC console samples) | Lazarus 4.x + FPC 3.2.2 (tested: Lazarus 4.8 + FPC 3.2.2) | Lazarus: <https://www.lazarus-ide.org/index.php?page=downloads> ｜ SourceForge: <https://sourceforge.net/projects/lazarus/files/> ｜ FPC: <https://www.freepascal.org/download.html> |
| **Delphi + MSBuild** | Build `.dproj` (VCL GUI and console samples) | Delphi 10.3+ (tested: Delphi 13 / compiler 37.0) | Delphi: <https://www.embarcadero.com/products/delphi> ｜ Build Tools: <https://visualstudio.microsoft.com/visual-cpp-build-tools/> ｜ VS downloads: <https://visualstudio.microsoft.com/downloads/> ｜ MSBuild docs: <https://learn.microsoft.com/visualstudio/msbuild/msbuild> |
| **Git** (optional) | Clone the repository or build Z-PasMake from source | Any recent version | <https://git-scm.com/download/win> |

> If you only use Lazarus or only use Delphi, the other toolchain can be skipped. Generating project files alone still requires `pmmake.exe`.

---

## 2. Where Z-PasMake (`pmmake.exe`) comes from

Z-PasMake is the project-file generator for Z-Script (project name `Z-PasMake`, CLI executable `pmmake.exe`, project description files `.pms`). It only reads `zscript.pms` and writes `.lpi` and `.dproj`.

There are two paths; **use the prebuilt package if possible**:

### 2.1 Recommended: use the prebuilt package

1. Open the prebuilt release page: <https://github.com/PassByYou888/Z-PasMake/releases/tag/v1.1> (all releases: <https://github.com/PassByYou888/Z-PasMake/releases>);
2. Download the Windows x64 archive from that page (`v1.1` provides `bin/pmmake.exe` CLI and `bin/pmmake_gui.exe` GUI builds);
3. Extract it to a fixed directory such as `<tools>\Z-PasMake` and verify:

```bat
dir <tools>\Z-PasMake\bin\pmmake.exe
```

4. Remember the path and reference it through a `PM` variable:

```bat
set PM=<tools>\Z-PasMake\bin\pmmake.exe
```

### 2.2 Optional: build Z-PasMake from source

First install Lazarus 4.8 + FPC 3.2.2 as described in section 3. The Z-PasMake repository has full `BUILD.md` / `BUILD_en.md`; the minimal flow is:

```bat
git clone https://github.com/PassByYou888/Z-PasMake.git <repos>\Z-PasMake
cd /d <repos>\Z-PasMake
if not exist <temp>\Z-PasMake\cli\units mkdir <temp>\Z-PasMake\cli\units
if not exist <temp>\Z-PasMake\gui\units mkdir <temp>\Z-PasMake\gui\units
if not exist <temp>\Z-PasMake\bin mkdir <temp>\Z-PasMake\bin
<Lazarus>\lazbuild.exe cli\pmmake.lpi --bm=Release --opt=-FUC:\Temp\Z-PasMake\cli\units --opt=-FEC:\Temp\Z-PasMake\bin
<Lazarus>\lazbuild.exe gui\pmmake_gui.lpi --bm=Release --opt=-FUC:\Temp\Z-PasMake\gui\units --opt=-FEC:\Temp\Z-PasMake\bin
set PM=<temp>\Z-PasMake\bin\pmmake.exe
```

> If you only need the CLI tool, omit the `gui\pmmake_gui.lpi` line. Do not create absolute paths inside Z-PasMake's source tree; its projects also use relative paths.

---

## 3. Installing Lazarus / FPC and Delphi / MSBuild

### 3.1 Lazarus + FPC

1. Download the Windows x64 installer from <https://www.lazarus-ide.org/index.php?page=downloads> (or <https://sourceforge.net/projects/lazarus/files/>) and install it; the default directory is `<Lazarus>`;
2. Install FPC 3.2.2 as well (the Windows Lazarus installer normally includes it; standalone download: <https://www.freepascal.org/download.html>);
3. **SynEdit ships with the standard Lazarus installation**; make sure it is present — the `ScriptEditor` and `ShimGen` `.lpi` projects require it;
4. Verify the version:

```bat
<Lazarus>\lazbuild.exe --version
```

If Lazarus is not in `<Lazarus>`, replace `<Lazarus>\lazbuild.exe` in the commands below with your actual path, or add it to PATH first:

```bat
set PATH=<workspace>
```

### 3.2 Delphi + MSBuild

1. Install Delphi from <https://www.embarcadero.com/products/delphi> (tested: Delphi 13 / compiler 37.0; the `37.0` folder varies by Delphi version);
2. If no usable `msbuild.exe` is available, install Visual Studio Build Tools: <https://visualstudio.microsoft.com/visual-cpp-build-tools/> or <https://visualstudio.microsoft.com/downloads/>;
3. Enter the Delphi environment and verify:

```bat
call "<ProgramFiles>\Embarcadero\Studio\37.0\bin\rsvars.bat"
where msbuild
msbuild -version
```

The `37.0` in `rsvars.bat` must match your Delphi installation directory; replace it if Delphi is installed elsewhere or at another version. See <https://learn.microsoft.com/visualstudio/msbuild/msbuild> for MSBuild syntax.

---

## 4. Dependencies

- **Self-contained `src/`**: core engine units, Z base library units, `Z.Define.inc` and the required `Z.MD5_32.obj` / `Z.MD5_64.obj` files are all in `src/`; every `.lpi` / `.dproj` references `src` with relative paths only;
- **No external Z library path**: do not add any Z library directory to the Delphi global Library Path or Lazarus global unit path, and do not put absolute paths into `.lpi` / `.dproj`;
- **Z-PasMake is only needed to generate project files**: if the `.lpi` / `.dproj` files already exist, you can build them directly; after changing `zscript.pms` or the project layout, rerun `pmmake zscript.pms`;
- **Build-time dependencies**:
  - Lazarus: LCL + SynEdit (bundled with Lazarus), FPC 3.2.2 RTL/units;
  - Delphi: VCL (bundled with Delphi), MSBuild;
- **Script runtime dependencies**: `.zps` scripts are loaded by the built host programs / script engine; `Scripts/` in this repository is sample data and is not part of project-file generation;
- **There is no `make.cmd` in the repository root**; use the commands in this document.

---

## 5. Generate `.lpi` and `.dproj` (line by line)

Open `cmd.exe` and run these lines one at a time:

```bat
cd /d <repos>\Z-Script
set PM=<tools>\Z-PasMake\bin\pmmake.exe
"%PM%" --doctor
"%PM%" zscript.pms --dry-run
"%PM%" zscript.pms
```

Notes:

- `--doctor`: checks whether the required toolchains can be found in the current environment;
- `--dry-run`: previews which project files would be generated/updated without writing anything; useful on the first run;
- `zscript.pms`: reads the repository's `zscript.pms` and generates all project files; a successful run prints:

```text
projects=46 dproj=21 lpi=25 failed=0 warnings=0
```

- If Lazarus / Delphi are not installed yet and you only want to generate project files, skip the toolchain check (if your `pmmake` version supports it):

```bat
"%PM%" zscript.pms --ignore-env
```

This writes **25 `.lpi` + 21 `.dproj`** files into the repository (Lazarus and Delphi versions of `ScriptEditor`, `ShimGen`, `ToolchainDemo`, four Lazarus/FPC projects for the English `ScriptCompiler` template and Chinese `ScriptCompiler_ZH` template with their `EmbedHost` examples, plus 18 `Demo_FPC` and 18 `Demo_Delphi` demo projects).

> **Project-file generation ends here; the rest is yours to run**: open the `.lpi` / `.dproj` files in Lazarus / Delphi and build there, or continue with the command-line builds in sections 6 and 7.

---

## 6. Prepare `<temp>` output directories (line by line)

Clear previous output and create isolated directories so intermediates never enter the source tree:

```bat
cd /d <repos>\Z-Script
if exist <temp>\Z-Script rmdir /s /q <temp>\Z-Script
mkdir <temp>\Z-Script\units\cli\toolchain
mkdir <temp>\Z-Script\units\gui\editor
mkdir <temp>\Z-Script\units\gui\scriptcompiler
mkdir <temp>\Z-Script\units\gui\embedhost
mkdir <temp>\Z-Script\units\gui\scriptcompiler_zh
mkdir <temp>\Z-Script\units\gui\embedhost_zh
mkdir <temp>\Z-Script\units\gui\shimgen
mkdir <temp>\Z-Script\units\demos\laz
mkdir <temp>\Z-Script\bin\laz\demos
mkdir <temp>\Z-Script\delphi\dcu\toolchain
mkdir <temp>\Z-Script\delphi\dcu\gui\editor
mkdir <temp>\Z-Script\delphi\dcu\gui\shimgen
mkdir <temp>\Z-Script\delphi\dcu\demos
mkdir <temp>\Z-Script\bin\delphi\demos
for /d %D in (Demo_FPC\_*) do if not exist <temp>\Z-Script\units\demos\laz\%~nD mkdir <temp>\Z-Script\units\demos\laz\%~nD
for /d %D in (Demo_Delphi\_*) do if not exist <temp>\Z-Script\delphi\dcu\demos\%~nD mkdir <temp>\Z-Script\delphi\dcu\demos\%~nD
```

> The `for` lines above use interactive `cmd.exe` syntax (`%D`, `%~nD`). If you save them into a `.bat` file, change them to `%%D` and `%%~nD`.

---

## 7. Build Lazarus/FPC projects (line by line)

```bat
cd /d <repos>\Z-Script
<Lazarus>\lazbuild.exe Demo_Dev\ToolchainDemo\ToolchainDemoLazarus.lpi --bm=Release --opt=-FUC:\Temp\Z-Script\units\cli\toolchain --opt=-FEC:\Temp\Z-Script\bin\laz
<Lazarus>\lazbuild.exe ScriptEditor\ZSynEditDemo.lpi --bm=Release --opt=-FUC:\Temp\Z-Script\units\gui\editor --opt=-FEC:\Temp\Z-Script\bin\laz
<Lazarus>\lazbuild.exe ScriptCompiler\ZScriptCompiler.lpi --bm=Release --opt=-FUC:\Temp\Z-Script\units\gui\scriptcompiler --opt=-FEC:\Temp\Z-Script\bin\laz
<Lazarus>\lazbuild.exe ScriptCompiler\examples\EmbedHost\EmbedHost.lpi --bm=Release --opt=-FUC:\Temp\Z-Script\units\gui\embedhost --opt=-FEC:\Temp\Z-Script\bin\laz
<Lazarus>\lazbuild.exe ScriptCompiler_ZH\ZScriptCompilerZH.lpi --bm=Release --opt=-FUC:\Temp\Z-Script\units\gui\scriptcompiler_zh --opt=-FEC:\Temp\Z-Script\bin\laz
<Lazarus>\lazbuild.exe ScriptCompiler_ZH\examples\EmbedHost\EmbedHostZH.lpi --bm=Release --opt=-FUC:\Temp\Z-Script\units\gui\embedhost_zh --opt=-FEC:\Temp\Z-Script\bin\laz
<Lazarus>\lazbuild.exe ShimGen\ShimGenLaz.lpi --bm=Release --opt=-FUC:\Temp\Z-Script\units\gui\shimgen --opt=-FEC:\Temp\Z-Script\bin\laz
for /d %D in (Demo_FPC\_*) do <Lazarus>\lazbuild.exe "%D\%~nD.lpi" --bm=Release --opt=-FUC:\Temp\Z-Script\units\demos\laz\%~nD --opt=-FEC:\Temp\Z-Script\bin\laz\demos
```

If `lazbuild.exe` is not under `<Lazarus>`, replace the path in each command with your actual path. Expected outputs:

- `<temp>\Z-Script\bin\laz\ToolchainDemoLazarus.exe`
- `<temp>\Z-Script\bin\laz\ZSynEditDemo.exe`
- `<temp>\Z-Script\bin\laz\ZScriptCompiler.exe` (English template)
- `<temp>\Z-Script\bin\laz\EmbedHost.exe` (English template example host)
- `<temp>\Z-Script\bin\laz\ZScriptCompilerZH.exe` (Chinese template)
- `<temp>\Z-Script\bin\laz\EmbedHostZH.exe` (Chinese template example host)
- `<temp>\Z-Script\bin\laz\ShimGenLaz.exe`
- 18 demo `.exe` files under `<temp>\Z-Script\bin\laz\demos\`

---

## 8. Build Delphi projects (line by line)

```bat
cd /d <repos>\Z-Script
call "<ProgramFiles>\Embarcadero\Studio\37.0\bin\rsvars.bat"
msbuild Demo_Dev\ToolchainDemo\ToolchainDemoDelphi.dproj /t:Build /p:Config=Release /p:Platform=Win64 /p:DCC_DcuOutput=<temp>\Z-Script\delphi\dcu\toolchain /p:DCC_ExeOutput=<temp>\Z-Script\bin\delphi /nologo /v:minimal
msbuild ScriptEditor\ZSynEditEditorDelphi.dproj /t:Build /p:Config=Release /p:Platform=Win64 /p:DCC_DcuOutput=<temp>\Z-Script\delphi\dcu\gui\editor /p:DCC_ExeOutput=<temp>\Z-Script\bin\delphi /nologo /v:minimal
msbuild ShimGen\ShimGenDelphi.dproj /t:Build /p:Config=Release /p:Platform=Win64 /p:DCC_DcuOutput=<temp>\Z-Script\delphi\dcu\gui\shimgen /p:DCC_ExeOutput=<temp>\Z-Script\bin\delphi /nologo /v:minimal
for /d %D in (Demo_Delphi\_*) do msbuild "%D\%~nD.dproj" /t:Build /p:Config=Release /p:Platform=Win64 /p:DCC_DcuOutput=<temp>\Z-Script\delphi\dcu\demos\%~nD /p:DCC_ExeOutput=<temp>\Z-Script\bin\delphi\demos /nologo /v:minimal
```

Expected outputs:

- `<temp>\Z-Script\bin\delphi\ToolchainDemoDelphi.exe`
- `<temp>\Z-Script\bin\delphi\ZSynEditEditorDelphi.exe`
- `<temp>\Z-Script\bin\delphi\ShimGenDelphi.exe`
- 18 demo `.exe` files under `<temp>\Z-Script\bin\delphi\demos\`

---

## 9. Check outputs and clean up

```bat
dir <temp>\Z-Script\bin\laz\*.exe
dir <temp>\Z-Script\bin\laz\demos\*.exe
dir <temp>\Z-Script\bin\delphi\*.exe
dir <temp>\Z-Script\bin\delphi\demos\*.exe
if exist build rmdir /s /q build
git status --short
```

- Each toolchain produces 1 `.exe` per tool and 18 demo `.exe` files in the demo output directory;
- `lazbuild` / `msbuild` may create a `build` directory in the repository root for `.compiled` / state files. Run `if exist build rmdir /s /q build` to keep the working tree limited to sources and project files;
- Every `.exe` and unit output stays under `<temp>\Z-Script` and never enters the repository.

---

## 10. Troubleshooting

**`'pmmake' is not recognized as an internal or external command`**

The `PM` path is missing or wrong. Verify where you extracted the release and rerun `set PM=...`; use `dir "%PM%"` to check.

**`Can't find unit Z.Core` / `Z.Define.inc` / `ZS.*.pas`**

Run build commands from the repository root and use `.lpi` / `.dproj` files generated from `zscript.pms`. These projects use relative paths into `src`; do not manually rewrite them to absolute paths, and do not copy a single project file elsewhere to build. Rerun `"%PM%" zscript.pms` and build again.

**`Invalid build mode "Release"` or SynEdit is missing**

The project files are stale or the Lazarus installation is incomplete. Rerun `"%PM%" zscript.pms`; Lazarus must be a full standard installation including LCL and the SynEdit package.

**`msbuild` not found**

The current `cmd.exe` is not in the Delphi environment, or MSBuild is not installed. Run `call "...\rsvars.bat"` first; if it still fails, install Visual Studio Build Tools (<https://visualstudio.microsoft.com/visual-cpp-build-tools/>), reopen the terminal and check with `where msbuild`.

**The `for /d` demo loop cannot find a project**

Run from the repository root (`cd /d <repos>\Z-Script`) and make sure you use `Demo_FPC\_*` / `Demo_Delphi\_*`; `Demo_FPC\Common` is not a project directory.

**Script suffix**

Scripts use the `.zps` suffix uniformly. If old docs or old help text mention `.script`, do not copy it — use `.zps` instead.
