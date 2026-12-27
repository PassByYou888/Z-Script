# Z-Script 平台、编译器与兼容性统一规范

> 适用项目：`Z-Script`（GitHub：`PassByYou888/Z-Script`）
> 规范版本：Z 系 GitHub 开源项目《平台与编译器兼容性统一规范》v1.0（2026-12-21）
> 整理基线：`main` 分支提交 `539eb62`（整理前 HEAD）；证据来自仓库 README、`docs/`、`THIRD_PARTY_NOTICES.md` 与本次文件扫描。

## 1. 规范摘要

- 项目定位：Object Pascal 脚本引擎、IDE 与宿主包装器生成器（PascalScript 体系）
- 实现语言：Object Pascal（Delphi 与 FPC Delphi 模式）；Lazarus LCL / Delphi VCL 界面
- 已验证平台与编译器：见第 3 节（只列仓库有记录者）。
- 源码设计或可移植目标：2 条，见第 4 节。
- 明确不支持或未实测：2 条，见第 4 节。
- 统一结论：Windows 10/11 x64 双工具链全量通过；Linux x86_64 FPC CLI/引擎回归通过；macOS、移动端与其他 CPU 未验证。

## 2. 兼容性分级图例

- L1 运行级验证：已在目标 OS/CPU 上编译并实际运行测试、演示或自测通过。
- L2 编译级验证：已在目标 OS/CPU 上编译链接通过，但未运行或仅少量运行。
- L3 源码可用、未记录实测：源码或构建脚本面向该目标，但仓库内没有可核实的构建/运行记录；对外不宣称已支持。
- L4 明确不支持/不适用：编译期拒绝、文档明确不支持或不在项目职责范围。

## 3. 已验证环境

- Windows 10/11 x64：FPC 3.2.2 / Lazarus 4.8 与 Delphi 13（编译器 37.0）编译全部工具与 Demo；宿主示例、字节码生成与运行已实测。
- Linux x86_64：FPC 3.2.2 下导出 8 个 CLI 产物，215 条官方语料 + 26 条专项通过，7 个大型脚本、ShimGen、HostDemo、字节码后端冒烟通过；Linux GUI 未构建。
- 工程：仓库写出 25 个 `.lpi` + 21 个 `.dproj`，由 `zscript.pms` 统一生成；其中 `ScriptCompiler/`（英文版独立模板）与 `ScriptCompiler_ZH/`（中文版独立模板）仅提供 Lazarus + FPC 版本，没有 Delphi / VCL 版本。

## 4. 源码设计目标、未验证平台与不支持项

源码设计或可移植目标：

- `ZS.Define.inc` 已为 FPC / Delphi 以及 Windows / Linux / OSX / Android / iOS 准备条件分支，并处理大小端、CPUARM、CPU64BITS 等差异。
- 引擎为纯 Object Pascal，不写死 x86/ARM 指令；宿主程序需按目标 OS + CPU 重新编译。

未验证或明确不支持：

- macOS、Android、iOS、嵌入式与非 x86_64 CPU：源码有条件分支，但本仓库未实测。
- Linux GUI：未在无 LCL 环境构建，仅验证 CLI/引擎。

## 5. 编译器、语言模式与构建链

- Lazarus 4.x + FPC 3.2.2（实测 4.8）；Delphi 10.3+（实测 Delphi 13 / 编译器 37.0）+ MSBuild。
- IDE 需要 SynEdit（Lazarus 标准安装提供）；Delphi VCL 版使用系统 VCL。
- `.lpi` 与 `.dproj` 由 Z-PasMake（pmmake）根据 `zscript.pms` 生成。

## 6. 运行时与外部依赖

- 纯 Pascal 引擎；Windows 构建需 MSBuild 或 lazbuild；Linux CLI 需 FPC 3.2.2。
- 宿主程序由目标平台 FPC / Delphi 编译；无外部脚本运行时 DLL。

## 7. 兼容性边界与已知限制

- 完整实测仅 x86_64（Windows x64 全量，Linux x86_64 限 CLI/引擎）。
- 各平台需分别编译宿主；当前版本没有跨平台字节码文件格式，不要在目标平台加载 Windows 生成的字节码文件。

## 8. 构建与验证入口

- 仓库自带 `.lpi` / `.dproj`；Windows 用 Lazarus 4.8 或 Delphi 13 打开工程构建。
- 重新生成工程：下载 Z-PasMake 的 pmmake.exe（Windows x64），执行 `pmmake zscript.pms`，再用 lazbuild 或 msbuild 编译。
- Linux CLI：用 FPC 3.2.2 按 `docs/zh/03_platform_and_cpu.md` 的移植清单构建。

## 9. 复核记录与维护规则

- 本文件整理日期：2026-12-21；整理前基线提交：`539eb62`。
- 本次整理只新增说明文档，不改动源码、工程文件或构建脚本，不把 L2/L3 结论升级为运行级验证。
- 若在目标平台完成真实运行验证，请补充：OS 与版本、CPU 架构、编译器与版本、构建命令、运行或自测结果、日期，再把相应目标从 L2/L3 上调。
- 新增目标平台、编译器版本或条件编译分支时，须同步更新本文件与 README；若只记录理论可移植性，必须明确标注 L3 而非“已支持”。
