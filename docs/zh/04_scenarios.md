# 按使用场景引导

> 语言切换：[English](../en/04_scenarios.md) ｜ [使用指南](../../USAGE.md) ｜ [核心篇](01_core_bytecode.md) ｜ [平台与 CPU 兼容](03_platform_and_cpu.md)

这一篇不讲原理，按“你要做什么”给出可照着执行的步骤。每个场景都按同样的结构：**适用 → 步骤 → 关键 API/代码 → 验收 → 边界**。

> 公共前提：宿主工程把仓库 `src` 以相对路径加入搜索路径；所有脚本入口后缀使用 `.zps`；长任务放到工作线程；一个线程一个引擎实例。

## 场景目录

1. [桌面端工具 / IDE](#场景-1桌面端工具-ide)
2. [服务器端 / CLI / 后台服务](#场景-2服务器端-cli-后台服务)
3. [手机 App（Android / iOS）](#场景-3手机-appandroid-ios)
4. [物联网 / 嵌入式设备](#场景-4物联网-嵌入式设备)
5. [跨平台 / 多 CPU 分发](#场景-5跨平台-多-cpu-分发)
6. [脚本作者与自动化回归](#场景-6脚本作者与自动化回归)
7. [调试与问题诊断](#场景-7调试与问题诊断)
8. [宿主扩展（ShimGen 包装器接入）](#场景-8宿主扩展shimgen-包装器接入)

---

## 场景 1：桌面端工具 / IDE

**适用**：Windows / Linux / macOS 桌面软件、内部工具、编辑器插件，需要让用户编辑并运行 `.zps`。

### 步骤

1. 宿主工程引入 `ZS.Core`、`ZS.PascalScript.Engine`，需要看中间代码时再引入 `ZS.PascalScript.Bytecode`、`ZS.PascalScript.Native`；
2. 编辑界面用 `TStringList` / Memo / SynEdit 保存脚本文本；
3. 点击“运行”时：
   - 先在 UI 线程调用 `CheckSyntax(Source, Report)`，有错直接高亮，不启动工作线程；
   - 在工作线程里创建**独立**的 `TZPascalScriptEngine`；
   - `Load` → 需要时 `CompileBytecode` → `Run('Run')`；
   - 输出通过 `OnOutput` 收集，完成后把 `OutputText` / `LastError` / 全局结果投递回 UI 线程；
4. 如果宿主类要暴露给脚本：用 `ShimGen` 生成包装器，把它加入宿主工程 `uses` 并调用 `Engine.RegisterHostModule(@RegisterGeneratedHost)`；
5. 需要调试/断点时使用默认 `ebTreeWalk` + `Engine.Debugger`（参考 `ScriptEditor/`）；需要优化/查看中间代码时用 `ebBytecode` + `BytecodeProgram.Dump`；
6. 提供“停止”按钮时，在宿主侧持有工作线程的引擎指针，设置 `Engine.Interpreter.AbortRequested := True`，等待 worker 退出。

### 参考代码骨架

```pascal
// Worker 内（例如 TCompute；不要在主 UI 线程里 Run 长脚本）
FEngine := TZPascalScriptEngine.Create;
try
  FEngine.OnOutput := @ScriptOutput;          // 回调只投递消息，不直接碰 UI 控件
  FEngine.SetGlobal('ScriptFile', FileName); // 需要的话
  if not FEngine.Load(SourceText) then
    begin
      FResultError := FEngine.LastError;
      Exit;
    end;
  FEngine.ExecutionBackend := ebBytecode;
  if not FEngine.CompileBytecode then
    begin
      FResultError := FEngine.LastError;
      Exit;
    end;
  if not FEngine.Run('Run') then
    FResultError := FEngine.LastError;
  FFinalOutput := FEngine.OutputText;
finally
  FEngine.Free;
  FEngine := nil;
end;
```

### 验收

- 语法错误只出现在报告里，不崩溃、不残留旧脚本输出；
- “运行”“停止”连续操作不卡 UI；
- 重新加载脚本后旧调试器断点不串到新脚本（编辑器示例已处理）。

### 边界

- 桌面 GUI 库（LCL/VCL）只在宿主/工具层，不要把 GUI 依赖带进移动/嵌入式宿主；
- 调试器基于树遍历后端；字节码后端用于运行和 Dump 检查。

---

## 场景 2：服务器端 / CLI / 后台服务

**适用**：Linux/Windows 服务器的任务执行、规则脚本、批量语法检查/预编译检查、CLI 工具。

### 步骤

1. 服务器进程启动时加载引擎单元，准备脚本目录（相对可执行文件或配置目录）；
2. 每个任务创建独立引擎（或每 worker 线程一个引擎），**不要跨线程共享一个引擎**；
3. 对每个 `.zps` 依次执行：
   - `CheckSyntax(Source, Report)` — 快速筛掉语法错误；
   - `Load(Source)` — 解析 `uses`，多单元时提前 `AddUnitSearchPath` 并打开 `StrictUnitResolution`；
   - `CompileBytecode` — **核心**，生成中间代码并确认可执行；
   - 需要时运行 `Run('Run')`；
4. 批量并行可使用 `TZPSParallelRunner`（每个任务独立线程/独立引擎），或在已有线程池的 `TCompute` worker 里创建引擎；
5. 给不可信脚本设置资源限制：`Engine.Interpreter.MaxSteps`、`MaxCallDepth`，并准备超时 watchdog 设置 `AbortRequested`；
6. 记录结果：语言报告、`LastError`、`BytecodeProgram.Count` / `InstructionCount`、输出日志；
7. 服务退出/重新加载配置时统一 `Unload` / 释放引擎。

### 批量编译检查示例

```pascal
function CompileCheckScript(const ASource: string; out AReport: string): Boolean;
var
  Engine: TZPascalScriptEngine;
begin
  Result := False;
  AReport := '';
  Engine := TZPascalScriptEngine.Create;
  try
    Engine.ExecutionBackend := ebBytecode;
    if not Engine.CheckSyntax(ASource, AReport) then
      Exit;
    if not Engine.Load(ASource) then
      begin
        AReport := Engine.LastError;
        Exit;
      end;
    if not Engine.CompileBytecode then
      begin
        AReport := Engine.LastError;
        Exit;
      end;
    AReport := Format('codes=%d instructions=%d',
      [Engine.BytecodeProgram.Count, Engine.BytecodeProgram.InstructionCount]);
    Result := True;
  finally
    Engine.Free;
  end;
end;
```

### 验收

- 215 条以上脚本样例中语法错误可被 `CheckSyntax` 报告（仓库有 `Scripts/cases.txt` 可做回归基线）；
- `CompileBytecode` 失败能明确区分 `Load` 失败、`bytecode compile failed:`、`Run` 失败；
- 并发执行时各任务全局变量、输出、错误互不串扰；
- 超时任务能被 `AbortRequested` 停下，不会长期占满 worker。

### 边界

- **没有磁盘字节码缓存**：服务器端不能把 `BytecodeProgram` 存盘下次直接加载；每次进程重启/脚本变化都要从 `.zps` 重新 `Load` + `CompileBytecode`（可以缓存源文本或加载后的引擎实例）；
- 一个引擎实例不要跨请求复用并同时跑多个线程；
- 对外提供脚本执行能力时务必做沙箱/权限和资源限制，不要暴露危险宿主函数。

---

## 场景 3：手机 App（Android / iOS）

**适用**：把脚本引擎嵌入手机应用，用 `.zps` 做业务规则、配置化流程、插件式逻辑。

### 步骤

1. 用目标工具链（Delphi 移动目标或 FPC 移动目标）建立 App 宿主，把 `src` 加入工程相对搜索路径；
2. 把 `.zps` 脚本（以及被 `uses` 引用的库单元）作为 App 资源/下载文本打包；不要使用开发机绝对路径；
3. App 启动或首次使用时：
   - 在后台线程/任务中创建引擎；
   - 从资源/本地存储读成字符串；
   - `CheckSyntax` → `Load` → `CompileBytecode` → `Run`；
   - 需要把当前平台能力（定位、文件、网络、UI 通知）通过宿主函数/包装器暴露给脚本；
4. UI 交互只在主线程做；脚本执行结果通过消息队列/回调投递回主线程；
5. 退出页面/切后台时按产品需求取消长脚本（`AbortRequested`）并释放引擎。

### 验收

- 真机/模拟器能运行最小脚本（`Scripts/01_hello.zps`）并拿到输出；
- 宿主类包装器在移动目标编译通过并能完成一次方法/属性调用；
- 长脚本不阻塞 UI，可被取消；内存峰值可接受；
- App 审核政策允许所使用的脚本分发/更新方式。

### 边界

- **当前仓库没有手机工程和实测记录**：`ZS.Define.inc` 有 Android/iOS 条件分支，核心无 GUI 依赖，但仍需按 [移植清单](03_platform_and_cpu.md#6-移植-新平台验证清单) 在真机验证；
- 手机端不要携带 `ScriptEditor` / `ShimGen` GUI / LCL/VCL；
- 没有磁盘字节码格式：App 内分发 `.zps` 源码，在设备本地生成中间代码；
- iOS 不能执行动态生成的机器码；本引擎是解释器/VM，但下载脚本/动态逻辑仍需符合商店政策；
- 控制脚本数量和体积，关注 `src` 完整 Z 基础库的体积/内存，必要时裁剪宏与单元。

---

## 场景 4：物联网 / 嵌入式设备

**适用**：网关、工控设备、带屏/无屏终端、RTOS 或裸机环境，用 `.zps` 做设备逻辑、采集规则、简单自动化。

### 步骤

1. 评估目标：Pascal 编译器可用性、RAM/ROM、是否有文件系统/线程；
2. 从 `src` 中裁剪宿主真正需要的基础单元和 `ZS.Define.inc` 宏（例如关闭不需要的字体/数据集/网络/数据库支持），先用最小宿主跑通；
3. 宿主把脚本读成字符串（Flash 常量、只读区、通信缓冲区均可；不强制文件系统）；
4. 宿主通过少量 `RegisterFunction` 暴露设备能力（GPIO、传感器、通信、日志）；不要暴露危险的全功能宿主对象；
5. 在主循环或单任务里 `CheckSyntax` → `Load` → `CompileBytecode` → `Run`；脚本之间不共享引擎/全局；
6. 用 `MaxSteps`、`MaxCallDepth` 和看门狗控制脚本执行时间；无 `AbortRequested` 线程支持时确保脚本体量小、有确定步数上限；
7. 设备固件升级时把 `.zps` 和裁剪后的引擎一起验证。

### 验收

- 最小脚本在目标板正常输出；
- 控制流/数组/异常等基础脚本输出与桌面端一致；
- 长脚本/死循环被步数或看门狗限制；
- RAM/ROM 占用满足设备预算；
- 掉电/重启后脚本来源稳定，无绝对路径依赖。

### 边界

- **当前仓库没有嵌入式工程和实测记录**；`src` 是完整 Z 基础库，不是裸机最小内核，裁剪和移植是实际工作量；
- 没有磁盘字节码格式：脚本以 `.zps` 源码/文本形式存放在设备中，启动或更新时本地生成中间代码；
- 线程/文件/时间等基础库能力在裸机/RTOS 上可能不完整，需按目标实现或避开；
- 无 GUI、无编辑器：设备端只嵌入核心引擎。

---

## 场景 5：跨平台 / 多 CPU 分发

**适用**：同一套脚本要发布到 Windows、Linux、macOS、Android、iOS、ARM 设备等多个目标。

### 推荐流水线

```text
一份受版本控制的输入：
  engine 源码（固定 tag/commit）
  脚本集合（.zps + 被 uses 的库单元）
  宿主源码 + 包装器
  平台适配层（各平台的宿主函数、路径、UI/服务入口）

对每个目标 (OS + CPU + 编译器)：
  编译宿主  →  运行移植清单  →  产物发布
```

### 步骤

1. 把“与平台无关的业务脚本”和“平台相关的宿主函数/包装器”分开存放；
2. 固定引擎版本和脚本版本（建议发布包里记录 commit/tag）；
3. 每个目标分别用 FPC/Delphi 编译宿主（使用相对路径；不要把开发机的 `.dproj`/`.lpi` 绝对路径带出去）；
4. 每个目标运行 [移植清单](03_platform_and_cpu.md#6-移植-新平台验证清单)：最小脚本、基础语言、双后端对比、中间代码统计、宿主函数/包装器、线程/取消、资源限制；
5. 同步发布脚本和宿主：脚本中不要依赖某个平台独有的宿主符号，除非该宿主在所有目标都提供同名实现；
6. 记录每个目标的通过项与未测项，再对外宣称支持。

### 验收

- 各目标运行同一批脚本输出一致（文本/编码约定统一）；
- 宿主函数缺失时能在 `Load`/`Run` 阶段给出明确错误，而不是静默返回空值；
- 没有跨目标拷贝宿主二进制或 `BytecodeProgram` 的行为。

### 边界

- 再次强调：**当前分发的是 `.zps` 源码 + 各平台宿主**，不是可拷贝的字节码文件；
- CPU 架构支持取决于目标 Pascal 编译器和 Z 基础库；本仓库完整实测为 x86_64（Windows/Linux）；
- 不同 CPU 的整数宽度/浮点/端序差异需在宿主数据协议中明确处理；引擎内部有端序/位数条件编译支持，但业务 I/O 需自行验证。

---

## 场景 6：脚本作者与自动化回归

**适用**：编写 `.zps` 脚本、维护脚本库、做语法/双后端回归。

### 步骤

1. 新建 `.zps` 文件，按标准 Pascal unit 结构编写，入口 `procedure Run;`；
2. 初学先看 `Demo_Dev/LanguageGuide/` 的 7 个专题，再看 `Scripts/` 的 299 个样例与 `cases.txt`；
3. 在本地用编辑器（`ScriptEditor/`）或命令行宿主运行：
   - 点击/调用前先 `CheckSyntax` 看行列错误；
   - 用 `ebTreeWalk` 跑通，再切 `ebBytecode` 对比输出；
   - 查看 `Demo_FPC/_014_PascalScript_Bytecode/` 的 Dump 了解中间代码；
4. 回归：
   - 为每个脚本记录期望输出（参考 `Scripts/cases.txt` 的 `名称<TAB>output<TAB>期望` 格式）；
   - 在 CI/批处理中逐个 `CheckSyntax` → `Load` → `CompileBytecode` → `Run`；
   - 至少对关键脚本对比树遍历与字节码输出；不一致时以树遍历为基准定位；
5. 脚本坚持只用约定好的宿主接口，避免依赖某个平台独有的全局变量或函数。

### 验收

- 所有 `.zps` 通过 `CheckSyntax`；
- 树遍历与字节码在目标脚本集上输出一致或有已知差异记录；
- 多单元脚本（如 `GenericLab`）通过 `Load`；
- 回归失败能定位到脚本名、行/列或 `LastError`。

### 边界

- 脚本后缀统一 `.zps`，不要使用旧 `.script`；
- 脚本的 `uses` 库单元按引擎默认扩展 `.pas`/`.pp`；若用 `.zps` 作为库单元，宿主必须添加 `.UnitExtensions.Add('.zps')` 或别名；
- 字节码后端是混合路径，不能保证所有复杂语句都有独立 VM 指令；需要确认的语义请做双后端对比。

---

## 场景 7：调试与问题诊断

**适用**：脚本结果不对、加载失败、双后端不一致、性能/卡死问题。

### 排查顺序

1. **语法问题**：`Engine.CheckSyntax(Source, Report)`，直接看行列报告；
2. **加载/单元问题**：检查 `Load` 返回值、`Engine.LastError`、`Engine.LastUnitError`、`Engine.LastResolvedUnitFile`；多单元时临时设 `StrictUnitResolution := True` 定位缺失单元；
3. **中间代码问题**：确认 `ExecutionBackend := ebBytecode` 后已 `CompileBytecode`；检查 `Engine.BytecodeProgram` 非空、`Count` / `InstructionCount`，打印 `Dump`（可参考 `Demo_FPC/_014_PascalScript_Bytecode`）；
4. **运行问题**：
   - `Engine.Run` 返回 `False` 看 `Engine.LastError`；
   - 检查 `Engine.OutputText` / `OnOutput` 的输出顺序；
   - 用 `GetGlobal` 检查脚本写回值；
5. **语义差异**：同一脚本分别跑 `ebTreeWalk` 和 `ebBytecode`，对比输出和校验和（参考 `Demo_FPC/_006_PascalScript_Backends`）；
6. **卡死/慢脚本**：
   - 检查是否在 UI 主线程运行；
   - 设置 `Engine.Interpreter.MaxSteps` / `MaxCallDepth`，或 watchdog 设置 `AbortRequested`；
   - 用指令/语句计数判断是死循环还是宿主函数阻塞；
7. **调试器**：
   - 切回 `ebTreeWalk`；
   - 通过 `Engine.Debugger` 设断点/单步/查看栈帧变量，或直接用 `ScriptEditor/`；
   - 每次 `Load` 后重新获取 `Engine.Debugger` 并重设断点。

### 常用检查清单

| 现象 | 首先检查 |
|---|---|
| `Load` 失败 | `LastError` 是否有 `parse failed:`；`LastUnitError` 是否缺单元 |
| `CompileBytecode` 失败 | 是否已成功 `Load`；`LastError` 是否 `script is not loaded` / `bytecode compile failed:` |
| `Run` 返回 `False` | `LastError`；入口方法是否存在；是否在正确后端 |
| 输出为空 | 脚本是否真的写到 `Write/WriteLn`；是否设置了 `OutputText`/`OnOutput` |
| 双后端不一致 | 脚本是否用到宿主数组 `var/out` 等边界；以树遍历为基准记录 |
| 线程崩溃/串扰 | 是否跨线程共享了引擎/解释器/调试器 |
| 手机/IoT 崩溃 | 是否在主线程跑长脚本、内存/栈是否超限、目标平台是否完成移植验证 |

### 边界

- 中间代码 Dump 只是诊断工具，不能回载；
- 调试器不能跨线程共享，也不要在字节码后端上期待完整单步；
- 若遇到已知范围外的语义差异，保留最小复现脚本和后端输出，按问题反馈处理。

---

## 场景 8：宿主扩展（ShimGen 包装器接入）

**适用**：需要让脚本调用已有的 Pascal 类（例如业务服务、设备接口、编辑器宿主类）。

### 步骤

1. 在宿主单元中定义要暴露的类，public 方法与属性清晰；
2. 打开 `ShimGen`（或调用 `ZS.PascalScript.ShimGenCodeTool` / `WrapperGen` 代码接口）生成包装器；
3. 把生成的 wrapper 单元加入宿主工程 `uses`；
4. 宿主中注册：

```pascal
Engine := TZPascalScriptEngine.Create;
try
  Engine.RegisterHostModule(@RegisterGeneratedHost);
  if not Engine.Load(Source) then ...
  if not Engine.Run('Run') then ...
finally
  Engine.Free;
end;
```

5. 如果脚本只在目标平台才调用某个宿主类，确保该平台的宿主也编译了同名包装器；不要把桌面端的包装器文件直接当运行时插件拷到手机/IoT；
6. 按 [场景 6](#场景-6脚本作者与自动化回归) 做脚本调用回归，按 [移植清单](03_platform_and_cpu.md#6-移植-新平台验证清单) 在目标平台验证包装器。

### 验收

- 脚本可以 `Create` 宿主类、调用 public 方法、读写属性；
- 脚本 `Free` 后宿主无泄漏/悬空；
- 目标平台重新编译后回归通过；
- 未公开的内部成员在脚本中不可见。

### 边界

- 包装器是静态编译的 Pascal 单元，不支持运行时动态加载/热插拔（需要重新编译宿主）；
- 只暴露 public 成员，构造/类方法/属性的注册由生成器负责；
- 宿主对象生命周期和线程亲和性由宿主负责：不要在脚本工作线程里直接操作属于 UI 线程的对象。

---

## 下一步

- 回看核心链路 → [核心篇](01_core_bytecode.md)
- 查看宿主/线程/工具细节 → [宿主接入与工具](02_host_integration.md)
- 平台/CPU 限制与移植清单 → [平台与 CPU 兼容](03_platform_and_cpu.md)
- 构建仓库工具 → [构建文档](../../BUILD.md)