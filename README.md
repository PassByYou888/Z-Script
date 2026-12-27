# Z-Script

> **Z 系开源项目导航**：本项目属于 Z 系开源生态。项目入口 [zpascal.net/platform.html](https://zpascal.net/platform.html) · 能力与下载总览 [zpascal.net](https://zpascal.net/) · 桌面工作台 [Z-Studio](https://zpascal.net/zstudio.html) · 开源主页 [GitHub @PassByYou888](https://github.com/PassByYou888) · 问题反馈 [Issues](https://github.com/PassByYou888/Z-Script/issues)

> 中文版：[README.md](README.md) | English version: [README_en.md](README_en.md)

> **开发理念：以人类为中心，借助 AI 的力量。** 老张的所有项目都坚持这一原则：离开 AI 之后，人类仍然可以胜任并接手现有的开发。例如，你现在使用一个仓库的代码继续开发，可以完全脱离 AI，依靠源码、文档和常规工程流程独立完成；AI 只是加速开发的力量，不是接手项目的门槛。

> 语言切换：[English README](README_en.md) ｜ [使用指南（中文）](USAGE.md) ｜ [Usage Guide (English)](USAGE_en.md) ｜ [构建文档（中文）](BUILD.md) ｜ [Build Guide (English)](BUILD_en.md)

**Z 库家族的 Pascal 脚本引擎：完整的 Pascal 语言实现，内置词法 / 语法 / 符号表 / 字节码 / 解释执行，附带脚本编辑器、包装器生成器和 300+ 可直接运行的脚本样例。MIT。**

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Scripts](https://img.shields.io/badge/scripts-326%20.zps-blue)]()
[![Toolchains](https://img.shields.io/badge/toolchains-Lazarus%204.x%20%2B%20FPC%203.2.2%20%7C%20Delphi%2010.3%2B-green)]()

---

## 你现在在哪

如果你第一次打开这个仓库，按下面顺序看几分钟即可：

1. **[这是什么](#这是什么)** — Z-Script 到底包含什么，能做什么
2. **[仓库结构](#仓库结构)** — 每个目录放的是什么
3. **[快速开始](#快速开始)** — 用 Z-PasMake（`pmmake`）生成 `.lpi` / `.dproj`
4. **[使用指南](USAGE.md)** — 分层阅读路径、核心概念、中间代码生成与按场景操作
5. **[构建文档](BUILD.md)** — 环境下载、依赖、安装和逐行编译命令
6. **[脚本样例](#脚本样例)** — `.zps` 脚本库和演示程序

---

## 这是什么

Z-Script 不是一个简单的表达式求值器，而是一套完整的 Object Pascal 脚本运行时：

- **完整语言实现**：词法分析、语法分析、AST、符号表、类型系统、树遍历解释器，以及可选的字节码后端；
- **单元与泛型**：脚本 `uses` 单元解析、单元别名、泛型实例化、宿主原生调用桥；
- **宿主集成**：注册宿主函数、宿主类/记录方法绑定、全局变量、输出截获、错误通道；
- **调试与工具**：调试器接口、符号索引、SynEdit 脚本编辑器、可嵌入的 ZScript Editor Tool、ShimGen 宿主包装器生成器；
- **大量样例**：`Scripts/` 与 `Demo_Dev/` 下共 **326 个 `.zps` 脚本**，覆盖语言特性、算法、错误用例、调试器和大型程序示例。

所有脚本统一使用 **`.zps`** 后缀。仓库只保存相对路径，不依赖任何机器上的绝对路径或外部 Z 库目录。

---

## 仓库结构

**`src/`**：引擎核心单元、Z 基础库单元、`Z.Define.inc` 以及必要的预编译对象文件。

**`ScriptEditor/`**：脚本 IDE：Lazarus（LCL + SynEdit）与 Delphi（VCL）双版本。

**`ScriptCompiler/`**：**ZScript Editor Tool 英文版独立模板**：Lazarus + FPC（LCL + SynEdit）可嵌入脚本编辑器/编译工具，默认英文并可切换中文，也可独立运行；支持成员补全、签名提示、悬停/跳转、语法检查与错误定位、断点调试、全局符号搜索、明暗主题与字体切换。**只有 Lazarus + FPC 版本，没有 Delphi / VCL 版本**；详见 [`ScriptCompiler/README.md`](ScriptCompiler/README.md)。

**`ScriptCompiler_ZH/`**：**ZScript Editor Tool 中文版独立模板**：与英文版并列的纯中文界面可嵌入脚本编辑器/编译工具，同样仅 Lazarus + FPC（LCL + SynEdit），独立工程入口 `ZScriptCompilerZH.lpr`、独立示例宿主 `EmbedHostZH.lpr`，可按宿主语言与英文版二选一集成；详见 [`ScriptCompiler_ZH/README.md`](ScriptCompiler_ZH/README.md)。

**`ShimGen/`**：宿主包装器生成器 GUI：Lazarus（LCL）与 Delphi（VCL）双版本。

**`Demo_Dev/`**：`ToolchainDemo` 控制台示例、`LanguageGuide`、`LargePrograms` 等脚本与演示源码。

**`Demo_FPC/`**：18 个 Lazarus/FPC GUI 演示工程。

**`Demo_Delphi/`**：18 个 Delphi/VCL GUI 演示工程。

**`Scripts/`**：299 个 `.zps` 脚本样例与 `cases.txt` 用例表。

**`zscript.pms`**：Z-PasMake 工程描述脚本：生成仓库内全部 `.lpi` 与 `.dproj`。

**`BUILD.md` / `BUILD_en.md`**：中文 / English 构建文档（环境、依赖、逐行命令）。

> 仓库根目录**不再提供 `make.cmd`**。工程文件生成与编译全部通过 `zscript.pms` 和构建文档中的命令行完成。

---

## 快速开始

仓库里的 `.lpi`（Lazarus/FPC）和 `.dproj`（Delphi）由 **Z-PasMake**（项目 `Z-PasMake`，命令行程序 `pmmake.exe`）根据 `zscript.pms` 生成。

完整环境安装、下载地址、依赖说明和逐行编译命令见 **[BUILD.md](BUILD.md)**。这里只给出最短的生成流程（在 `cmd.exe` 中逐行执行）：

```bat
cd /d <repos>\Z-Script
set PM=<tools>\Z-PasMake\bin\pmmake.exe
"%PM%" --doctor
"%PM%" zscript.pms --dry-run
"%PM%" zscript.pms
```

生成成功后输出类似：

```text
projects=46 dproj=21 lpi=25 failed=0 warnings=0
```

此时仓库中已写出 **25 个 `.lpi` + 21 个 `.dproj`**。工程文件生成到这里就完成了，接下来的编译由你选择：用 Lazarus / Delphi IDE 打开对应工程，或者继续执行 `BUILD.md` 中的 `lazbuild` / `msbuild` 逐行编译命令。

> 仓库本身不包含预编译的 `pmmake.exe`。请从 [Z-PasMake Releases](https://github.com/PassByYou888/Z-PasMake/releases/tag/v1.1) 下载 Windows x64 预编译包，或自行从源码编译。详见 [BUILD.md](BUILD.md)。

---

## 使用指南

使用脚本引擎的核心工作是**把 `.zps` 编译成中间代码（bytecode）再由宿主执行**。完整的分层使用文档在 [USAGE.md](USAGE.md)（英文：[USAGE_en.md](USAGE_en.md)），按主题入口：

- **核心：生成中间代码与最小宿主** → [docs/zh/01_core_bytecode.md](docs/zh/01_core_bytecode.md)（English: [docs/en/01_core_bytecode.md](docs/en/01_core_bytecode.md)）
- **宿主接入与工具** → [docs/zh/02_host_integration.md](docs/zh/02_host_integration.md)（English: [docs/en/02_host_integration.md](docs/en/02_host_integration.md)）
- **平台与 CPU 兼容（桌面/服务器/手机/物联网）** → [docs/zh/03_platform_and_cpu.md](docs/zh/03_platform_and_cpu.md)（English: [docs/en/03_platform_and_cpu.md](docs/en/03_platform_and_cpu.md)）
- **按使用场景引导** → [docs/zh/04_scenarios.md](docs/zh/04_scenarios.md)（English: [docs/en/04_scenarios.md](docs/en/04_scenarios.md)）

> 重要边界：当前中间代码只存在于宿主进程内存中，**没有磁盘字节码格式**；跨平台分发的是 `.zps` 源码 + 各平台宿主，由目标平台本地生成中间代码并执行。

---

## 脚本样例

- `Scripts/` 顶层和子目录包含 **299 个 `.zps`** 脚本，`cases.txt` 是统一回归用例表（215 行）；
- `Demo_Dev/ToolchainDemo/` 是带 `ToolchainDemo.zps` 的三工具链控制台示例；
- `Demo_Dev/LanguageGuide/` 与 `Demo_Dev/LargePrograms/` 覆盖语言特性、算法和大型程序设计；
- 脚本文件后缀统一为 `.zps`。旧 `.script` 后缀只出现在历史文档或 pmmake 构建脚本的示例中，**不要混用**。

---

## 更多文档

**[README_en.md](README_en.md)**：英文版 README。

**[USAGE.md](USAGE.md) / [USAGE_en.md](USAGE_en.md)**：中文 / 英文使用指南总览（分层阅读地图）。

**[docs/zh/01_core_bytecode.md](docs/zh/01_core_bytecode.md) / [docs/en/01_core_bytecode.md](docs/en/01_core_bytecode.md)**：核心：生成中间代码与最小宿主（中文 / 英文）。

**[docs/zh/02_host_integration.md](docs/zh/02_host_integration.md) / [docs/en/02_host_integration.md](docs/en/02_host_integration.md)**：宿主接入、ShimGen、多单元、线程、工具（中文 / 英文）。

**[docs/zh/03_platform_and_cpu.md](docs/zh/03_platform_and_cpu.md) / [docs/en/03_platform_and_cpu.md](docs/en/03_platform_and_cpu.md)**：平台与 CPU 兼容、已验证矩阵、移植清单（中文 / 英文）。

**[docs/zh/04_scenarios.md](docs/zh/04_scenarios.md) / [docs/en/04_scenarios.md](docs/en/04_scenarios.md)**：按使用场景引导（中文 / 英文）。

**[BUILD.md](BUILD.md)**：中文构建文档：环境下载、安装、依赖、生成 `.lpi`/`.dproj` 与编译命令。

**[BUILD_en.md](BUILD_en.md)**：英文版构建指南。

**[ScriptEditor/README.md](ScriptEditor/README.md)**：脚本 IDE 的界面与命令行用法。

**[ScriptCompiler/README.md](ScriptCompiler/README.md)**：ZScript Editor Tool 英文版独立模板（可嵌入脚本编辑器/编译器，仅 Lazarus + FPC）用法。

**[ScriptCompiler_ZH/README.md](ScriptCompiler_ZH/README.md)**：ZScript Editor Tool 中文版独立模板（可嵌入脚本编辑器/编译器，仅 Lazarus + FPC）用法。

**[ShimGen/README.md](ShimGen/README.md)**：宿主包装器生成器用法。

**[Demo_Dev/ToolchainDemo/README.md](Demo_Dev/ToolchainDemo/README.md)**：ToolchainDemo 示例说明。

---

## 项目状态与边界

- 已验证工具链：Windows 10/11 x64（Lazarus/FPC 与 Delphi）；Linux x86_64 的 FPC CLI/引擎已通过回归验证；手机（Android/iOS）、物联网/嵌入式、macOS 及其他 CPU 属于源码可移植范围，发布前需按 [移植清单](docs/zh/03_platform_and_cpu.md#6-移植-新平台验证清单) 在目标平台实测；
- `ScriptCompiler/` 与 `ScriptCompiler_ZH/`（ZScript Editor Tool 英文版/中文版两个独立模板）均仅提供 Lazarus + FPC（LCL + SynEdit）版本，没有 Delphi / VCL 版本；`ScriptEditor/` 与 `ShimGen/` 仍提供 Lazarus 与 Delphi 双版本；
- 引擎核心为纯 Pascal、不生成目标机器码，但中间代码 `TZPSBytecodeProgram` 目前只存在于内存，没有磁盘字节码格式，不能跨进程/跨平台拷贝；
- 仓库交付的是源码与工程生成脚本，不包含第三方编译器的预编译包；
- 引擎支持树遍历和字节码两种执行后端，两者在少量高级语义上可能存在差异（以实际运行结果为准）；
- 脚本样例用于展示调用方式与回归用例，不是完整的生产应用框架。

---

## 版权与授权协议

本仓库的脚本引擎源码、工具、脚本样例与文档由老张（PassByYou888）编写，按根目录 [`LICENSE`](LICENSE) 的 **MIT License** 发布（Copyright (c) 2026 老张）；再分发时保留版权声明与许可声明及下述第三方归属。

`src/` 中包含以下第三方组件或历史来源，其版权与许可仍归各自权利人：`ZS.Delphi.JsonDataObjects.pas`（JsonDataObjects，MIT，Copyright (c) 2015-2016 Andreas Hausladen）；`ZS.MD5.pas` 及汇编（Peter Sawatzki / Maxim Masiutin 的公开工作，MPL-2.0 或 LGPL-3.0-or-later 双许可）；`ZS.AES.pas`（历史来源注释：EldoS / Alexander Ionov）与 `ZS.Int128.pas`（历史来源注释：eStreamSoftware/delphi-int128）；Blowfish 实现（mbed TLS 移植，Apache-2.0，ARM Limited）；Serpent 实现（官方参考实现移植，上游未附明确许可文本，列为残余风险）；Snappy 算法实现（Google Snappy，BSD-3-Clause）。这些组件不因根目录 MIT 声明而改变原许可；再分发前请核对并保留相应文本与归属声明。

本仓库按“现状”提供，不附带专利或权利无瑕疵担保。

---

## 依赖说明

- **`src/` 自包含**：PascalScript 引擎、Z 基础库、`Z.Define.inc` 全部在 `src/` 内，不需要额外下载 Z 库，也不需要配置全局 Delphi/Lazarus 搜索路径。
- **Lazarus/FPC**：用于生成/编译 `.lpi`；需要 Lazarus 4.x + FPC 3.2.2（实测 Lazarus 4.8 / FPC 3.2.2），SynEdit 随 Lazarus 标准安装提供。
- **Delphi + MSBuild**：用于生成/编译 `.dproj`；需要 Delphi 10.3+（实测 Delphi 13 / 编译器 37.0）以及可用的 `MSBuild.exe`。
- **Z-PasMake（`pmmake.exe`）**：只在生成或重新生成 `.lpi` / `.dproj` 时需要；预编译包下载地址和自行编译步骤都在 [BUILD.md](BUILD.md)。

---

## 技术体系构成

按项目源码文件归类：

- 脚本引擎与 Pascal VM 体系（S08）
- 基础库体系（S01）

---

## 代码量统计

- 代码行（非空、非注释）：210,864 行
- 物理行：257,423 行
- 代码文件：319 个
- 语言构成：Pascal 210,685 行（99.9%）；Shell/Bat/PS 179 行（0.1%）
- 统计口径：代码行为非空且非注释行，不统计二进制、窗体与工程描述文件。

---

## AI 重生成成本假设估算

> 说明：本仓库代码不一定是全部由 AI 生成，很多可能由人工编写；以下仅为“如果本项目全部代码由 AI 从零重新生成”的假设性估算，不代表实际发生费用。价格按 2026 年 12 月 API 标价（1 美元 ≈ 7.1 元人民币）；假设白天工作（不使用 DeepSeek 夜间空闲折扣），按统计学估算，平均每个项目会失败 3 次以上；这里按 3 次失败保守计算（1 次成功 + 3 次失败重试，共 4 次尝试），每轮尝试按源码 token 的输入 5 倍、输出 2 倍计算，不含缓存与 Batch 折扣。
>
> 所有项目都不是凭空造出来的，而是在反反复复的失败、跌倒与重试中不断尝试做出来的，这也是 AI 智能体开发项目的常态。在智能体与 AI 时代普及之前，作者经常推翻自己的设计与架构；每一次推翻都是一次进步，每一次推翻也都是从头再来。大家可以从 ZServer4D，以及从 ZNet 到 ZNetV2 等项目的演进中看到这种蛛丝马迹。

- 源码规模：约 2,426,068 tokens（按 3.34 字符/token 抽样换算）
- 假设 token 消耗：输入约 48,521,360 tokens、输出约 19,408,544 tokens
- DeepSeek（deepseek-v4-pro 白天价）：约 ¥961（$135）
- Claude（Claude Sonnet 5.5/5.6）：约 ¥2,067（$291）
- GPT（GPT-6.2 Sol）：约 ¥2,067（$291）

---

## 授权与法律风险自评清单

> 本清单为工程自评，不构成法律意见，也不构成权利无瑕疵担保；使用或分发前请阅读根 `LICENSE`、`THIRD_PARTY_NOTICES.md` 与 `LICENSES/`。

- **根许可**：MIT（见根目录 `LICENSE`）；第三方组件（如有）保留其原许可。
- **源码再分发**：保留根 `LICENSE`、版权声明、源文件头归属与第三方许可提示；修改第三方文件须保留原声明并注明修改。
- **二进制与模型分发**：随包附带本仓库的许可与第三方声明；若 Release 附件包含第三方库/模型，按上游要求附带其许可全文与归属。
- **商业/闭源分发**：可保留版权与许可声明后使用原创部分；如包含 GPL/LGPL/专有第三方文件，须先逐项核对其义务并替换或取得授权。
- **专利与标准**：如涉及编解码、算法、模型或行业标准，仓库许可不授予专利许可，商业分发前自行做 FTO/专利评估。
- **无担保**：软件按“现状”提供，不附带适销性、特定用途适用性或不侵权担保，使用风险自担。
- **结论**：如不能接受上述任一残余风险，请先替换相关组件、取得授权或停止使用/分发。

## 关于作者

**老张（QQ: 600585）** — 独立开发者（PassByYou888），长期维护 Z 系开源项目。项目与反馈：<https://github.com/PassByYou888>。
