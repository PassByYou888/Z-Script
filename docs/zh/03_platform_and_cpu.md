# 平台与 CPU 兼容

> 语言切换：[English](../en/03_platform_and_cpu.md) ｜ [使用指南](../../USAGE.md) ｜ [核心篇](01_core_bytecode.md) ｜ [按场景指南](04_scenarios.md)

这一篇回答三个问题：

1. Z-Script 为什么能跨桌面、服务器、手机、物联网和不同 CPU？
2. 现在到底在哪些平台验证过？
3. 跨平台交付时，什么能拷走，什么必须在目标平台重新生成/编译？

---

## 1. 先给结论

| 层面 | 是否跨平台 / 跨 CPU | 说明 |
|---|---|---|
| `.zps` 脚本源码 | **是** | 纯文本 Pascal，不含 x86/ARM 机器码，不含绝对路径；同一份脚本可给不同平台宿主使用 |
| 引擎源码 `src/` | **是（源码级）** | 纯 Object Pascal + Z 基础库，FPC 与 Delphi 双编译；核心不依赖 LCL/VCL，不生成可执行机器码 |
| 中间代码 `TZPSBytecodeProgram` | **进程内、与本次加载绑定** | 由固定操作码组成，不含机器码；但**没有磁盘格式**，不能跨进程/跨平台直接拷贝 |
| 宿主程序 | **否，必须按目标编译** | 控制台 exe、服务、手机 App、固件都要用 FPC/Delphi 为目标的 OS + CPU 编译 |
| 宿主包装器（ShimGen 生成） | **源码可移植，需重编** | 包装器是 Pascal 单元，随宿主一起为目标平台编译；不能运行时跨平台加载 |
| GUI 工具（ScriptEditor / ShimGen GUI） | 桌面工具 | 依赖 LCL/VCL，不进入核心引擎；手机/物联网通常不带这两个 GUI |

一句话：**写一次脚本，在每个目标平台用同一份引擎源码编译宿主，在本地生成中间代码并执行。** 不是“一个 exe 或一个字节码文件拷到所有设备”。

---

## 2. 为什么架构上能兼容不同平台和 CPU

### 2.1 引擎不生成目标机器码

- Z-Script 是解释器 + 栈式 VM：AST/字节码都在运行时数据里，**没有 JIT，也不把脚本编译成本地可执行代码**；
- 字节码操作码是稳定的 Pascal 枚举（`vopPushInt`、`vopLoadName`、`vopCallName`、`vopJump` 等），不含 x86/ARM 指令，天然与 CPU 指令集无关；
- 目标平台只负责把你的**宿主程序**编译成该平台的原生代码；脚本语义由引擎保证。

### 2.2 源码只依赖 Pascal RTL 和 Z 基础库

- `src/ZS.PascalScript.*` 单元仅使用 `SysUtils`、`Classes`、`Variants`、`ZS.Core`、`ZS.PascalStrings` 等可移植单元；
- 宿主集成层 `ZS.PascalScript.Native` 明确标注 *no OS-specific code*，只用记录、枚举、`Variant` 和宿主 RDI 的 `TObject`；
- `ZS.Define.inc` 已经为 FPC / Delphi 以及 Windows / Linux / OSX / Android / iOS 等条件编译准备好分支，也处理 `LITTLE_ENDIAN` / `BIG_ENDIAN` 标记与 `CPUARM` / `CPU64BITS` 等差异；
- 核心引擎不依赖 LCL、VCL、SynEdit、FireMonkey；GUI 和编辑器是独立工具，不强制进入手机/嵌入式宿主；
- 所有单元搜索和工程配置使用相对路径，不假设开发机盘符或目录。

### 2.3 宿主负责平台能力

脚本本身不直接调用操作系统 API。文件、网络、串口、GPIO、数据库、界面、定时器都由宿主通过以下方式提供：

- `RegisterFunction`：宿主函数；
- `ShimGen` 包装器 + `RegisterHostModule`：宿主类/对象；
- `SetGlobal` / `GetGlobal`：配置和结果；
- `OnOutput`：日志/输出；
- 宿主自己的线程与超时机制。

因此同一套业务脚本可以复用在不同平台的宿主上，只要宿主提供一致的函数/类接口。

---

## 3. 已验证范围 vs 源码可移植范围

| 目标 | 验证状态 | 依据 / 注意 |
|---|---|---|
| **Windows x64** | **已验证** | FPC 3.2.2 / Lazarus 4.8 与 Delphi 13（编译器 37.0）编译全部工具与 Demo；宿主示例、字节码生成与运行已实测 |
| **Linux x86_64** | **已验证（CLI/引擎）** | 知识库《Linux 全面测试记录》：FPC 3.2.2 下导出 8 个 CLI 产物，215 条官方语料 + 26 条专项通过，7 个大型脚本、ShimGen、HostDemo、字节码后端冒烟通过；Linux GUI 未在无 LCL 环境构建 |
| **macOS** | 源码有条件分支，**本仓库未实测** | `ZS.Define.inc` 有 OSX 分支，但发布前需在 macOS 上按移植清单验证 |
| **Android / iOS 手机** | 架构可移植，**本仓库未实测** | `ZS.Define.inc` 有 Android/iOS 定义，核心无 GUI 依赖；需要通过 Delphi 或 FPC 的移动目标编译宿主 App，并验证线程/内存/存储/审核合规 |
| **物联网 / 嵌入式** | 架构可移植，**本仓库未实测** | 取决于目标 Pascal 编译器、RTOS/裸机运行时和裁剪后的 Z 基础库；需要评估 RAM/ROM、关闭不需要的宏与功能，见第 5 节 |
| **CPU 架构** | 取决于 FPC / Delphi 目标 + Z 基础库可编译性 | 引擎不写死 x86/ARM 指令；x86/x64/ARM/ARM64 等由目标编译器支持决定；**本仓库完整实测为 x86_64**；其他 CPU 按移植清单验证 |

> 不要把“源码层可移植”当成“已经在目标设备验证过”。在对外宣称某平台支持前，请在目标平台跑第 6 节清单并保留记录。

---

## 4. 跨平台分发正确姿势

### 4.1 分发内容

```text
同一个版本标签（建议记录 engine commit 或版本号）
├── 脚本：*.zps（以及被 uses 引用的库单元，例如 lib/*.pas）
├── 宿主源码 + 要编译的包装器（wrapper .pas）
└── 各目标平台分别构建：
     ├── Windows x64  → host_win64.exe
     ├── Linux x86_64 → host_linux64
     ├── Android      → App / 动态库（由目标工具链产生）
     └── IoT/嵌入式    → firmware（由目标工具链产生）
```

### 4.2 目标端运行流程

1. 宿主拿到 `.zps` 文本（打包进 App 资源、文件、网络/固件里都可以）；
2. 创建 `TZPascalScriptEngine`；
3. 注册目标平台可用的宿主函数/包装器、设置全局与资源限制；
4. `Load(Source)` → `CompileBytecode` → `Run('Run')`；
5. 读取 `OutputText` / `GetGlobal`，处理 `LastError`。

**不要在目标平台尝试“加载 Windows 上生成的字节码文件”**——当前版本没有这个文件格式。

### 4.3 不要分发/不要假设的内容

- 不要把 `TZPSBytecodeProgram` 或 `Dump` 文本当可执行文件分发；
- 不要把宿主 `.exe`/`.dll` 跨平台拷贝；
- 不要把 Windows 开发机的绝对路径、`.dproj`/`.lpi` 里的绝对路径带进发布包；
- 不要让手机/嵌入式宿主依赖 `ScriptEditor`、`ShimGen` GUI、LCL/VCL；
- 不要在脚本里硬编码盘符或 `\` 路径，文件访问交给宿主函数处理。

---

## 5. 手机与物联网的现实注意事项

### 5.1 手机（Android / iOS）

- 核心引擎可以被编进 App，脚本作为 App 资源/下载文本加载；
- 运行时**不要在主 UI 线程**执行长脚本：用后台线程/任务，一个线程一个引擎实例，必要时设置超时 abort（见 [宿主接入与工具](02_host_integration.md#4-线程与取消)）；
- iOS 不允许动态生成可执行机器码，Z-Script 是解释器/VM，不写可执行内存，但涉及下载脚本/热更新仍要遵守目标平台商店政策；
- 包装器必须编译进 App，不能运行时下载 `.pas` 再动态链接；
- 内存在手机上更敏感：限制脚本大小、`MaxSteps`、`MaxCallDepth`，并关注 Z 基础库的体积（`src` 包含完整 Z 基础库及一些默认宏，如字体/数据集定义，需要时在 `ZS.Define.inc` 中裁剪并在真机验证）。

### 5.2 物联网 / 嵌入式

- 先确认目标编译器、运行时和内存预算：引擎核心是纯 Pascal，但 `src` 打包了完整 Z 基础库（含 `Z.Core`、ZDB、压缩等），**不是裸机最小内核**；嵌入式移植需要裁剪不用的基础单元/宏并实测 RAM/ROM；
- 没有文件系统也可以运行：把 `.zps` 放在 Flash/只读区或网络缓冲区，读成字符串交给 `Load`；
- 不需要 GUI/编辑器/ShimGen；
- 通过少量宿主函数暴露设备能力（GPIO、传感器、通信）；不要把危险接口开放给不可信脚本；
- 用 `MaxSteps`、`MaxCallDepth`、看门狗/`AbortRequested` 防止脚本卡死；
- 单线程/无 RTOS/有 RTOS 的目标要注意 `TCompute`、线程和同步原语是否可用；没有线程支持的裸机目标应只运行单线程、短时脚本；
- 当前仓库没有内置嵌入式工程或实测记录，务必按第 6 节做目标验证。

---

## 6. 移植 / 新平台验证清单

在目标平台（macOS、Android、iOS、ARM Linux、嵌入式等）宣布支持前，逐项验证并记录结果：

1. **编译宿主**：目标编译器能编译 `src` + 你的宿主工程（相对路径，不依赖全局库路径）；
2. **最小脚本**：运行 `Scripts/01_hello.zps`（或最小内嵌脚本），输出 `Hello, PascalScript`；
3. **基础语言**：运行 `Scripts/02_basics.zps`、`Scripts/ab07_loop_flow.zps`，检查输出；
4. **双后端对比**：同一脚本分别 `ebTreeWalk` 和 `ebBytecode`，输出一致；记录 `BytecodeProgram.Count` / `InstructionCount`；
5. **中间代码**：`CompileBytecode` 返回 `True`，`Dump` 非空；重新 `Load` 后能再次 `CompileBytecode`；
6. **宿主函数/全局**：`SetGlobal`/`GetGlobal` 与一个自定义宿主函数往返正确；
7. **宿主类包装器**（如使用）：ShimGen 生成的包装器在目标平台编译并完成一次方法/属性调用；
8. **异常与错误**：语法错误在 `CheckSyntax` 有行列报告；运行时错误能通过 `LastError` 返回；
9. **线程与取消**：工作线程执行长脚本不卡 UI；`AbortRequested` 能在预期时间内停止；
10. **资源**：`MaxSteps`/`MaxCallDepth` 生效；长脚本 `Demo_Dev/LargePrograms/` 的内存与耗时可接受；
11. **文件与编码**：脚本读取使用宿主提供的相对路径/资源；源码与输出编码一致（UTF-8/ANSI 由宿主决定）；
12. **记录**：目标 OS/CPU、编译器版本、引擎版本、通过项与已知缺口，写进发布说明。

---

## 7. 已知缺口（必须如实告知）

1. **没有磁盘字节码序列化格式**：`TZPSBytecodeProgram` 是内存对象且持有 AST 指针；`Dump` 文本不能加载。若未来需要“一次编译、到处运行”的 `.zbc` 文件，需要在引擎中新增带版本号、端序、校验和与宿主依赖信息的正式序列化层——**当前未实现**。
2. **手机 / 物联网 / macOS / 非 x86_64 CPU 尚未在本仓库完整实测**：源码具备条件分支和可移植设计，但发布前必须按第 6 节在目标设备验证。
3. **双后端存在语义差异**：树遍历是基准；字节码是混合执行路径（复杂语句回退），数组/宿主 `var/out` 回写等边界需双后端对比。
4. **Z 基础库体积**：`src` 不是嵌入式最小运行时；手机/嵌入式需评估或裁剪。
5. **宿主接口需各平台实现**：桌面宿主里的文件、GUI、网络函数不会自动出现在手机/嵌入式宿主里；跨平台复用脚本时，宿主需提供同名/同语义的宿主函数或包装器。

---

## 下一步

- 具体怎么做 → [按使用场景引导](04_scenarios.md)
- 宿主接入细节（包装器、线程、调试器）→ [宿主接入与工具](02_host_integration.md)
- 回看核心编译流程 → [核心篇](01_core_bytecode.md)