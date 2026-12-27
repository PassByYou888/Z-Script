# Z-Script 使用指南

> 语言切换：[English Usage Guide](USAGE_en.md) ｜ [中文 README](README.md) ｜ [构建文档](BUILD.md) ｜ [English Build Guide](BUILD_en.md)

**一句话：Z-Script 把 `.zps` 脚本编译成中间代码（bytecode），再交给目标平台宿主程序里的虚拟机 / 解释器执行。核心工作是生成中间代码；平台、CPU、手机、物联网、桌面、服务器的差异由宿主和 Pascal 编译器负责适配。**

---

## 先看懂这张图

```mermaid
flowchart LR
    subgraph H["宿主程序（按目标 OS / CPU 编译）"]
        L["Load（解析 / uses 解析）"]
        VM["Run / VM 执行"]
        OUT["输出 / LastError"]
    end
    SRC[".zps 源码"] -->|CheckSyntax| L
    L -->|CompileBytecode| BC["中间代码 BytecodeProgram"]
    BC --> VM
    HOST["宿主函数 / 宿主类 / 全局变量 / ShimGen 包装器"] --> VM
    VM --> OUT
```

- **`.zps` 脚本**：纯文本 Pascal 脚本，不包含 x86/ARM 机器码，也不绑定某个操作系统；
- **宿主程序**：你自己的 Pascal 程序（控制台、服务、App、固件），用 FPC/Lazarus 或 Delphi 编译到目标平台；
- **中间代码**：`CompileBytecode` 在宿主进程内生成，由固定操作码组成，由 `TZPSVirtualMachine` 执行；
- **后面的使用**：脚本作者自由写 `.zps`，宿主开发者自由暴露宿主能力；跨平台时不需要改脚本语义。

> **最重要的边界**：当前版本的中间代码只存在于内存里，没有磁盘 `.zbc` 格式，也不能把一个平台生成的 `BytecodeProgram` 拷到另一个平台加载。跨平台分发的是 **`.zps` 源码 + 各平台宿主**，由每个平台在本地生成中间代码并执行。详见 [平台与 CPU 兼容](docs/zh/03_platform_and_cpu.md)。

---

## 按层次阅读

| 层次 | 文档 | 你会得到什么 | 适合谁 |
|---|---|---|---|
| 0 入口 | 本页 + [README](README.md) + [BUILD](BUILD.md) | 全景图、概念、仓库结构、构建环境 | 所有人 |
| 1 核心 | [生成中间代码（核心）](docs/zh/01_core_bytecode.md) | 最小 `.zps`、完整宿主示例、`CheckSyntax → Load → CompileBytecode → Run`、`Dump`、错误处理 | 第一次接入的开发者 |
| 2 进阶 | [宿主接入与工具](docs/zh/02_host_integration.md) | 全局变量、宿主函数、宿主类与 ShimGen 包装器、多单元脚本、线程、调试器、脚本编辑器 | 宿主开发者、工具作者 |
| 3 部署 | [平台与 CPU 兼容](docs/zh/03_platform_and_cpu.md) | 为什么能跨平台/跨 CPU、已验证矩阵、手机/物联网/服务器边界、移植检查清单 | 架构师、部署负责人 |
| 场景 | [按使用场景引导](docs/zh/04_scenarios.md) | 桌面工具、服务器、手机 App、物联网、跨平台分发、脚本回归、调试诊断的操作步骤 | 想直接照着做的人 |

英文文档对应：[USAGE_en.md](USAGE_en.md)、[docs/en/01_core_bytecode.md](docs/en/01_core_bytecode.md)、[docs/en/02_host_integration.md](docs/en/02_host_integration.md)、[docs/en/03_platform_and_cpu.md](docs/en/03_platform_and_cpu.md)、[docs/en/04_scenarios.md](docs/en/04_scenarios.md)。

### 按角色选读

- **脚本作者**：先读 [核心](docs/zh/01_core_bytecode.md) 的脚本部分 → [语言样例与工具](docs/zh/02_host_integration.md#工具链与示例) → [脚本作者场景](docs/zh/04_scenarios.md#场景-6脚本作者与自动化回归)
- **宿主开发者**：直接读 [核心](docs/zh/01_core_bytecode.md) → [宿主接入与工具](docs/zh/02_host_integration.md) → [调试/诊断场景](docs/zh/04_scenarios.md#场景-7调试与问题诊断)
- **桌面 / 服务器 / 手机 / 物联网负责人**：读 [平台与 CPU 兼容](docs/zh/03_platform_and_cpu.md) → 对应 [场景](docs/zh/04_scenarios.md)
- **引擎维护者**：读本页“三条边界” → [平台与 CPU 兼容](docs/zh/03_platform_and_cpu.md) → 仓库 `src/` 与 `ScriptEditor/`、`ShimGen/`

### 按场景直达

- [桌面端工具 / IDE](docs/zh/04_scenarios.md#场景-1桌面端工具-ide)
- [服务器端 / CLI / 后台服务](docs/zh/04_scenarios.md#场景-2服务器端-cli-后台服务)
- [手机 App（Android / iOS）](docs/zh/04_scenarios.md#场景-3手机-appandroid-ios)
- [物联网 / 嵌入式设备](docs/zh/04_scenarios.md#场景-4物联网-嵌入式设备)
- [跨平台 / 多 CPU 分发](docs/zh/04_scenarios.md#场景-5跨平台-多-cpu-分发)
- [脚本作者与自动化回归](docs/zh/04_scenarios.md#场景-6脚本作者与自动化回归)
- [调试与问题诊断](docs/zh/04_scenarios.md#场景-7调试与问题诊断)
- [宿主扩展（ShimGen 包装器接入）](docs/zh/04_scenarios.md#场景-8宿主扩展shimgen-包装器接入)

---

## 5 分钟跑通核心

### 1. 写一个最小脚本 `hello.zps`

```pascal
unit Hello;

interface

procedure Run;

implementation

procedure Run;
begin
  WriteLn('Hello, PascalScript');
end;

end.
```

规则很简单：脚本是一个 Pascal unit，入口通常是 `procedure Run;`；也可以用 `initialization` / `finalization` 或顶层语句（引擎会合成入口，`Run('Run')` 会自动寻找 `Run`、合成主块或初始化块）。仓库里的 299 个样例都在 `Scripts/`，语言入门在 `Demo_Dev/LanguageGuide/`。

### 2. 在宿主里生成中间代码并执行

宿主使用仓库的 `src/` 单元（把 `src` 以**相对路径**加入你的宿主工程搜索路径，例如 `..\Z-Script\src`）；核心调用顺序是：

```pascal
Engine.ExecutionBackend := ebBytecode;   // 选择字节码后端
Engine.SetGlobal('Seed', 20);            // 宿主给脚本的输入（可选）
Engine.RegisterFunction(...);            // 宿主函数（可选）
Engine.CheckSyntax(Source, Report);      // 静态检查，不改当前已加载脚本
Engine.Load(Source);                     // 解析脚本与 uses
Engine.CompileBytecode;                  // 生成中间代码（核心步骤）
WriteLn(Engine.BytecodeProgram.Dump);    // 可选：查看中间代码清单
Engine.Run('Run');                       // 在 VM 上执行
Write(Engine.OutputText);                // 读取脚本输出
```

完整的可编译示例（含 `HostAdd` 宿主函数、全局变量、错误处理）在 **[核心文档](docs/zh/01_core_bytecode.md)**，已用 FPC 3.2.2 实测通过；生成的 `BytecodeProgram` 可用 `Count`、`InstructionCount` 和 `Dump` 检查。

### 3. 接入你自己的宿主能力

- 简单值/函数：`SetGlobal`、`RegisterFunction`；
- 宿主类/记录：用 `ShimGen` 生成包装器 Pascal 单元，编译进宿主，再 `RegisterHostModule`；
- 多文件脚本：`AddUnitSearchPath`、`AddUnitAlias`，需要严格时报错时打开 `StrictUnitResolution`；
- 后台执行：一个线程一个 `TZPascalScriptEngine`，不要跨线程共享解释器。

### 4. 部署到目标平台

把同一份 `.zps` 和同一份宿主源码，用目标平台的 FPC 或 Delphi 重新编译成宿主程序；在目标宿主里加载 `.zps`、生成中间代码、执行。平台/CPU 兼容性说明、已验证范围与实际限制见 [平台与 CPU 兼容](docs/zh/03_platform_and_cpu.md)，具体落地步骤见 [按使用场景引导](docs/zh/04_scenarios.md)。

---

## 关键概念（人话版）

| 概念 | 含义 | 关键边界 |
|---|---|---|
| `.zps` | 脚本入口文件，纯文本 Pascal | 统一用 `.zps`，不要使用旧 `.script` 后缀 |
| 宿主（Host） | 嵌入引擎的 Pascal 程序，按目标 OS/CPU 编译 | 平台能力、文件/网络/GUI/线程由宿主提供 |
| 中间代码 / Bytecode | `CompileBytecode` 生成的栈式指令序列（`TZPSBytecodeProgram`） | 仅内存对象，**无磁盘格式**；`Dump` 只能用于查看 |
| 树遍历后端 `ebTreeWalk` | 默认后端，直接遍历 AST | 语义基准；调试器和单步基于它 |
| 字节码后端 `ebBytecode` | 把核心语句/表达式编译成操作码，由 `TZPSVirtualMachine` 执行 | 可选优化路径；复杂语句会回退到树遍历；需对比验证 |
| ShimGen / 包装器 | 把宿主 Pascal 类生成注册代码和 wrapper 单元 | 必须编译进宿主，不能运行时动态加载 |
| 线程 | 每个 `TZPascalScriptEngine` / `TRTInterpreter` 属于单线程 | 不要跨线程共享；用 `AbortRequested` 协作取消 |

---

## 三条必须知道的边界

1. **中间代码目前不可持久化**：`TZPSBytecodeProgram` 持有 AST 指针，没有保存/加载 API，也没有 `.zbc`/`.zbin` 文件格式；`Dump` 出来的文本不能重新加载。跨平台分发请分发 `.zps` 源码，在目标平台本地生成中间代码。
2. **跨平台/跨 CPU 是“源码可移植 + 目标平台重编译宿主”，不是“一个二进制拷所有设备”**：引擎是纯 Pascal，适合 FPC/Delphi 支持的目标；本仓库完整实测过的只有 Windows x64（FPC/Lazarus、Delphi）和 Linux x86_64（FPC CLI/脚本/字节码）；手机、物联网、其他 CPU 需要按目标工具链实测。
3. **双后端语义以树遍历为基准**：字节码后端是较新的可选执行路径，部分复杂语句回退执行；大量宿主数组 `var/out` 回写等边界可能存在差异。生产使用前请对关键脚本做双后端输出对比，并按后端校准 `MaxSteps`。

---

## 工具与样例地图

| 位置 | 用途 |
|---|---|
| `Scripts/` | 299 个 `.zps` 样例与 `cases.txt` 回归用例表 |
| `Demo_Dev/LanguageGuide/` | 7 篇语言特性脚本（变量、函数、控制流、数组、类、异常、线程） |
| `Demo_Dev/LargePrograms/` | 7 个大型程序示例（算法、数据结构、泛型、图导航、聊天机器人、TinyLang 等） |
| `Demo_Dev/ToolchainDemo/` | 一份共享源码的 FPC/Lazarus/Delphi 控制台示例 |
| `Demo_FPC/_006_PascalScript_Backends/` | 同脚本双后端输出与耗时对比 |
| `Demo_FPC/_008_PascalScript_Threading/` | 工作线程运行脚本与合作式取消 |
| `Demo_FPC/_014_PascalScript_Bytecode/` | 字节码检查器：编译、查看 Dump、对比双后端 |
| `ScriptEditor/` | Lazarus/SynEdit 与 Delphi/VCL 脚本 IDE（运行、断点、步进、符号搜索） |
| `ScriptCompiler/` | ZScript Editor Tool 英文版独立模板：Lazarus+FPC 可嵌入脚本编辑器/编译器（仅 LCL+SynEdit，无 Delphi 版本） |
| `ScriptCompiler_ZH/` | ZScript Editor Tool 中文版独立模板：Lazarus+FPC 可嵌入脚本编辑器/编译器（仅 LCL+SynEdit，无 Delphi 版本） |
| `ShimGen/` | 宿主包装器生成器 GUI（Lazarus 与 Delphi） |

---

## 完整文档地图

| 文档 | 内容 |
|---|---|
| [README.md](README.md) / [README_en.md](README_en.md) | 项目总览与仓库结构 |
| [BUILD.md](BUILD.md) / [BUILD_en.md](BUILD_en.md) | 环境下载、依赖、生成 `.lpi`/`.dproj`、逐行编译命令 |
| [docs/zh/01_core_bytecode.md](docs/zh/01_core_bytecode.md) | 核心：生成中间代码与最小宿主 |
| [docs/zh/02_host_integration.md](docs/zh/02_host_integration.md) | 宿主接入、ShimGen、多单元、线程、工具 |
| [docs/zh/03_platform_and_cpu.md](docs/zh/03_platform_and_cpu.md) | 平台与 CPU 兼容模型、矩阵、边界、移植清单 |
| [docs/zh/04_scenarios.md](docs/zh/04_scenarios.md) | 按使用场景引导的操作指南 |
| [ScriptEditor/README.md](ScriptEditor/README.md) | 脚本 IDE 用法 |
| [ScriptCompiler/README.md](ScriptCompiler/README.md) | ZScript Editor Tool 英文版独立模板用法（仅 Lazarus+FPC） |
| [ScriptCompiler_ZH/README.md](ScriptCompiler_ZH/README.md) | ZScript Editor Tool 中文版独立模板用法（仅 Lazarus+FPC） |
| [ShimGen/README.md](ShimGen/README.md) | 包装器生成器用法 |
| [Demo_Dev/ToolchainDemo/README.md](Demo_Dev/ToolchainDemo/README.md) | 三工具链示例说明 |
