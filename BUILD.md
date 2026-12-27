# Z-Script 构建文档

> 语言切换：[English Build Guide](BUILD_en.md) ｜ [中文 README](README.md) ｜ [English README](README_en.md)

本文只讲一件事：**从源码生成 `.lpi` / `.dproj`，然后把它们编译出来**。

- 仓库根目录**不再提供 `make.cmd`**，也不要再创建它；
- 以下命令全部在 **Windows 命令提示符 `cmd.exe`** 中逐行执行（不是 PowerShell 脚本，也不是 `.bat`）；
- 所有编译中间文件和可执行文件统一输出到 `<temp>\Z-Script`，源码树保持干净。

---

## 0. 先看结论

| 你想做什么 | 需要什么 | 核心命令 |
|---|---|---|
| 生成或重新生成 `.lpi` / `.dproj` | Z-PasMake（`pmmake.exe`） | `"%PM%" zscript.pms` |
| 编译 Lazarus/FPC 工程 | Lazarus 4.x + FPC 3.2.2（实测 4.8 / 3.2.2） | `lazbuild.exe <project>.lpi --bm=Release ...` |
| 编译 Delphi 工程 | Delphi 10.3+（实测 Delphi 13 / 37.0）+ MSBuild | `msbuild <project>.dproj /t:Build /p:Config=Release ...` |

`src/` 目录是自包含的：PascalScript 引擎、Z 基础库、`Z.Define.inc` 都在仓库内部。**不需要额外下载 Z 库，不需要配置全局库搜索路径。**

---

## 1. 环境要求总表

| 组件 | 用途 | 版本要求 | 下载地址 |
|---|---|---|---|
| **Z-PasMake**（命令行 `pmmake.exe`） | 按 `zscript.pms` 生成 `.lpi` / `.dproj` | 优先用 `v1.1` 预编译包（Windows x64，Lazarus 4.8 + FPC 3.2.2 编译） | 项目：<https://github.com/PassByYou888/Z-PasMake> ｜ 预编译包：<https://github.com/PassByYou888/Z-PasMake/releases/tag/v1.1> ｜ 全部版本：<https://github.com/PassByYou888/Z-PasMake/releases> |
| **Lazarus + FPC** | 编译 `.lpi`（LCL / SynEdit 界面和 FPC 控制台示例） | Lazarus 4.x + FPC 3.2.2（实测 Lazarus 4.8 + FPC 3.2.2） | Lazarus：<https://www.lazarus-ide.org/index.php?page=downloads> ｜ SourceForge：<https://sourceforge.net/projects/lazarus/files/> ｜ FPC：<https://www.freepascal.org/download.html> |
| **Delphi + MSBuild** | 编译 `.dproj`（VCL 界面和控制台示例） | Delphi 10.3+（实测 Delphi 13 / 编译器 37.0） | Delphi：<https://www.embarcadero.com/products/delphi> ｜ Build Tools：<https://visualstudio.microsoft.com/visual-cpp-build-tools/> ｜ VS 下载：<https://visualstudio.microsoft.com/downloads/> ｜ MSBuild 文档：<https://learn.microsoft.com/visualstudio/msbuild/msbuild> |
| **Git**（可选） | 克隆仓库或自行编译 Z-PasMake 源码 | 任意较新版本 | <https://git-scm.com/download/win> |

> 只用 Lazarus 或只用 Delphi 时，另一个工具链可以不安装；但只生成工程文件时，至少需要 `pmmake.exe`。

---

## 2. Z-PasMake（`pmmake.exe`）从哪里来

Z-PasMake 是 Z-Script 的工程文件生成工具（项目名 `Z-PasMake`，命令行程序 `pmmake.exe`，仓库描述文件 `.pms`）。它只负责读取 `zscript.pms` 并写出 `.lpi` 和 `.dproj`。

有两条路，**推荐第一条（预编译包）**：

### 2.1 推荐：使用预编译包

1. 打开预编译发布页：<https://github.com/PassByYou888/Z-PasMake/releases/tag/v1.1>（全部版本：<https://github.com/PassByYou888/Z-PasMake/releases>）；
2. 下载页面中的 Windows x64 压缩包（`v1.1` 说明中提供 `bin/pmmake.exe` 命令行版和 `bin/pmmake_gui.exe` GUI 版）；
3. 解压到一个固定目录，例如 `<tools>\Z-PasMake`，确认文件存在：

```bat
dir <tools>\Z-PasMake\bin\pmmake.exe
```

4. 记住路径，后面用 `PM` 变量引用：

```bat
set PM=<tools>\Z-PasMake\bin\pmmake.exe
```

### 2.2 可选：自行从源码编译 Z-PasMake

需要先按第 3 节安装好 Lazarus 4.8 + FPC 3.2.2。Z-PasMake 源码仓库里有完整的 `BUILD.md` / `BUILD_en.md`，最简流程如下：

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

> 只需要命令行工具时，可以省略 `gui\pmmake_gui.lpi` 那一行。不要在 Z-PasMake 源码目录里生成绝对路径的工程配置；它的工程同样使用相对路径。

---

## 3. 安装 Lazarus / FPC 与 Delphi / MSBuild

### 3.1 Lazarus + FPC

1. 从 <https://www.lazarus-ide.org/index.php?page=downloads> 下载 Windows x64 安装包（也可从 <https://sourceforge.net/projects/lazarus/files/> 下载）并安装，默认目录 `<Lazarus>`；
2. 同时安装 FPC 3.2.2（Lazarus Windows 安装包通常已包含，独立下载见 <https://www.freepascal.org/download.html>）；
3. **SynEdit 随 Lazarus 标准安装提供**，不要缺装；`ScriptEditor` 和 `ShimGen` 的 `.lpi` 需要它；
4. 验证版本：

```bat
<Lazarus>\lazbuild.exe --version
```

如果 Lazarus 不在 `<Lazarus>`，把下面命令中的 `<Lazarus>\lazbuild.exe` 换成你的实际路径，或者先加入 PATH：

```bat
set PATH=<workspace>
```

### 3.2 Delphi + MSBuild

1. 从 <https://www.embarcadero.com/products/delphi> 安装 Delphi（实测 Delphi 13 / 编译器 37.0，路径号 `37.0` 随版本变化）；
2. 如果系统里没有可用的 `msbuild.exe`，安装 Visual Studio Build Tools：<https://visualstudio.microsoft.com/visual-cpp-build-tools/>（开发人员工具页面）或 <https://visualstudio.microsoft.com/downloads/>；
3. 进入 Delphi 环境并验证：

```bat
call "<ProgramFiles>\Embarcadero\Studio\37.0\bin\rsvars.bat"
where msbuild
msbuild -version
```

`rsvars.bat` 的 `37.0` 要与你的 Delphi 版本目录一致；如果装在别的位置，替换该路径即可。`msbuild /?` 的语法说明见 <https://learn.microsoft.com/visualstudio/msbuild/msbuild>。

---

## 4. 依赖说明

- **`src/` 自包含**：引擎核心单元、Z 基础库单元、`Z.Define.inc` 以及必须的 `Z.MD5_32.obj` / `Z.MD5_64.obj` 都在 `src/` 中；所有 `.lpi` / `.dproj` 只用相对路径引用 `src`；
- **不需要外部 Z 库路径**：不要给 Delphi 全局 Library Path 或 Lazarus 全局单元路径添加任何 Z 库目录，也不要往 `.lpi` / `.dproj` 里写绝对路径；
- **Z-PasMake 只在生成工程文件时需要**：如果 `.lpi` / `.dproj` 已经存在，可以跳过生成直接编译；修改 `zscript.pms` 或升级项目结构后必须重新执行 `pmmake zscript.pms`；
- **编译期依赖**：
  - Lazarus：LCL + SynEdit（Lazarus 自带），FPC 3.2.2 RTL/单元；
  - Delphi：VCL（Delphi 自带），MSBuild；
- **脚本运行依赖**：`.zps` 脚本由编译出的宿主程序 / 脚本引擎加载，仓库的 `Scripts/` 是示例数据，不会参与编译工程生成；
- **仓库根目录没有 `make.cmd`**，所有步骤以本文命令为准。

---

## 5. 生成 `.lpi` 和 `.dproj`（逐行执行）

打开 `cmd.exe`，逐行执行：

```bat
cd /d <repos>\Z-Script
set PM=<tools>\Z-PasMake\bin\pmmake.exe
"%PM%" --doctor
"%PM%" zscript.pms --dry-run
"%PM%" zscript.pms
```

说明：

- `--doctor`：检查当前环境能否找到所需工具链；
- `--dry-run`：只预览将要生成/更新的工程文件，不落盘；第一次操作可以先看一遍；
- `zscript.pms`：读取仓库根目录的 `zscript.pms`，生成全部工程文件；成功时输出中应包含：

```text
projects=46 dproj=21 lpi=25 failed=0 warnings=0
```

- 如果机器上暂时没有安装 Lazarus / Delphi，只想先生成工程文件，可先跳过工具链检查（若你的 `pmmake` 版本支持）：

```bat
"%PM%" zscript.pms --ignore-env
```

这会在仓库中写出 **25 个 `.lpi` + 21 个 `.dproj`**（`ScriptEditor`、`ShimGen`、`ToolchainDemo` 的 Lazarus/Delphi 双版本，`ScriptCompiler`（英文版模板）与 `ScriptCompiler_ZH`（中文版模板）各自配套 `EmbedHost` 的四个 Lazarus/FPC 工程，以及 18 个 `Demo_FPC` + 18 个 `Demo_Delphi` 演示工程）。

> **到这里工程文件生成工作就结束了，后续由你操作**：可以用 Lazarus / Delphi IDE 打开对应 `.lpi` / `.dproj` 直接编译，也可以继续执行下面第 6、7 节的命令行编译。

---

## 6. 准备 `<temp>` 输出目录（逐行执行）

先清空旧输出并创建独立目录，避免中间文件混入源码树：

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

> 以上 `for` 行是交互式 `cmd.exe` 写法（`%D`、`%~nD`）。如果你把它保存成 `.bat` 文件，必须改成 `%%D`、`%%~nD`。

---

## 7. 编译 Lazarus/FPC 工程（逐行执行）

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

如果 `lazbuild.exe` 不在 `<Lazarus>`，把每条命令里的路径换成实际路径。预期产物：

- `<temp>\Z-Script\bin\laz\ToolchainDemoLazarus.exe`
- `<temp>\Z-Script\bin\laz\ZSynEditDemo.exe`
- `<temp>\Z-Script\bin\laz\ZScriptCompiler.exe`（英文版模板）
- `<temp>\Z-Script\bin\laz\EmbedHost.exe`（英文版模板示例宿主）
- `<temp>\Z-Script\bin\laz\ZScriptCompilerZH.exe`（中文版模板）
- `<temp>\Z-Script\bin\laz\EmbedHostZH.exe`（中文版模板示例宿主）
- `<temp>\Z-Script\bin\laz\ShimGenLaz.exe`
- `<temp>\Z-Script\bin\laz\demos\` 下 18 个演示 `.exe`

---

## 8. 编译 Delphi 工程（逐行执行）

```bat
cd /d <repos>\Z-Script
call "<ProgramFiles>\Embarcadero\Studio\37.0\bin\rsvars.bat"
msbuild Demo_Dev\ToolchainDemo\ToolchainDemoDelphi.dproj /t:Build /p:Config=Release /p:Platform=Win64 /p:DCC_DcuOutput=<temp>\Z-Script\delphi\dcu\toolchain /p:DCC_ExeOutput=<temp>\Z-Script\bin\delphi /nologo /v:minimal
msbuild ScriptEditor\ZSynEditEditorDelphi.dproj /t:Build /p:Config=Release /p:Platform=Win64 /p:DCC_DcuOutput=<temp>\Z-Script\delphi\dcu\gui\editor /p:DCC_ExeOutput=<temp>\Z-Script\bin\delphi /nologo /v:minimal
msbuild ShimGen\ShimGenDelphi.dproj /t:Build /p:Config=Release /p:Platform=Win64 /p:DCC_DcuOutput=<temp>\Z-Script\delphi\dcu\gui\shimgen /p:DCC_ExeOutput=<temp>\Z-Script\bin\delphi /nologo /v:minimal
for /d %D in (Demo_Delphi\_*) do msbuild "%D\%~nD.dproj" /t:Build /p:Config=Release /p:Platform=Win64 /p:DCC_DcuOutput=<temp>\Z-Script\delphi\dcu\demos\%~nD /p:DCC_ExeOutput=<temp>\Z-Script\bin\delphi\demos /nologo /v:minimal
```

预期产物：

- `<temp>\Z-Script\bin\delphi\ToolchainDemoDelphi.exe`
- `<temp>\Z-Script\bin\delphi\ZSynEditEditorDelphi.exe`
- `<temp>\Z-Script\bin\delphi\ShimGenDelphi.exe`
- `<temp>\Z-Script\bin\delphi\demos\` 下 18 个演示 `.exe`

---

## 9. 检查产物与清理

```bat
dir <temp>\Z-Script\bin\laz\*.exe
dir <temp>\Z-Script\bin\laz\demos\*.exe
dir <temp>\Z-Script\bin\delphi\*.exe
dir <temp>\Z-Script\bin\delphi\demos\*.exe
if exist build rmdir /s /q build
git status --short
```

- 前三个工具各 1 个 `.exe`，演示程序目录各有 18 个 `.exe`；
- `lazbuild` / `msbuild` 可能在仓库根生成 `build` 目录保存 `.compiled` / 状态文件，执行 `if exist build rmdir /s /q build` 清理，保证工作树只留下源码与工程文件；
- 所有 `.exe` 和单元输出都在 `<temp>\Z-Script`，不进入仓库。

---

## 10. 常见问题

**`'pmmake' 不是内部或外部命令`**

说明 `PM` 路径不存在或没有设置。确认下载解压位置并重新执行 `set PM=...`，必要时用 `dir "%PM%"` 检查。

**`Can't find unit Z.Core` / `Z.Define.inc` / 找不到 `ZS.*.pas`**

必须从仓库根目录运行构建命令，并使用由 `zscript.pms` 生成的 `.lpi` / `.dproj`。这些工程文件使用相对路径 `src`；不要手工改成绝对路径，也不要只拷单个工程文件出去编译。重新执行 `"%PM%" zscript.pms` 生成后再编译。

**`Invalid build mode "Release"` 或 SynEdit 找不到**

说明工程不是最新生成结果，或 Lazarus 安装不完整。先重新执行 `"%PM%" zscript.pms`；Lazarus 需要完整标准安装（含 LCL 与 SynEdit 包）。

**`msbuild` 找不到**

当前 `cmd.exe` 没有进入 Delphi 环境，或系统未安装 MSBuild。先执行 `call "...\rsvars.bat"`；仍不可用则安装 Visual Studio Build Tools（<https://visualstudio.microsoft.com/visual-cpp-build-tools/>），重新打开终端后执行 `where msbuild` 检查。

**`for /d` 编译演示工程时抱怨找不到工程**

必须 `cd /d <repos>\Z-Script` 在仓库根目录执行，并确保使用的是 `Demo_FPC\_*` / `Demo_Delphi\_*`；`Demo_FPC\Common` 不是工程目录。

**脚本后缀问题**

脚本统一使用 `.zps` 后缀；如果遇到旧文档或旧帮助里的 `.script`，不要照抄，改用 `.zps`。
