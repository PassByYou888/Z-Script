# 宿主接入与工具

> 语言切换：[English](../en/02_host_integration.md) ｜ [使用指南](../../USAGE.md) ｜ [核心篇](01_core_bytecode.md) ｜ [构建文档](../../BUILD.md)

[核心篇](01_core_bytecode.md) 解决了“怎么生成并运行中间代码”。这一篇解决“怎么把真实宿主能力交给脚本，以及仓库里的工具怎么配合”。

---

## 1. 宿主和脚本之间有什么通道

| 通道 | 方向 | API | 用途 |
|---|---|---|---|
| 全局变量 | 宿主 ↔ 脚本 | `SetGlobal` / `GetGlobal` | 输入参数、配置、结果回传 |
| 宿主函数 | 脚本 → 宿主 | `RegisterFunction` | 简单无状态/带服务对象的函数调用 |
| 宿主类/记录/枚举 | 脚本 → 宿主 | `ShimGen` 生成包装器 + `RegisterHostModule` | 把 Pascal 类的方法和属性暴露给脚本 |
| 内建宿主 | 脚本 → 宿主 | 引擎自动注册 | `TObject`、`TStringList`、`TStringBuilder` 等基础对象 |
| 输出 | 脚本 → 宿主 | `OnOutput` / `OutputText` | 实时日志与运行结束后的完整输出 |
| 错误 | 脚本 → 宿主 | `LastError` / `LastUnitError` | 加载、编译、运行阶段诊断 |
| 调试 | 宿主 ↔ 脚本 | `Engine.Debugger` | 断点、单步、栈帧、变量查看（树遍历后端） |

### 全局变量

```pascal
Engine.SetGlobal('Seed', 20);       // Load 前调用会排队，Load 时批量应用
if not Engine.Load(Source) then ... // 加载脚本
Engine.SetGlobal('TimeoutMs', 5000); // Load 后调用会直接写入当前全局作用域

if not Engine.Run('Run') then ...
Result := Engine.GetGlobal('Answer'); // 读取脚本写回的值
```

- `Load` 前 `SetGlobal` 的值会保存在待应用队列里，`Load` 时写入脚本全局作用域；
- `Load` 后 `SetGlobal` 直接写入当前解释器全局作用域；
- `GetGlobal` 返回 `Variant`，不存在时返回 `Null`；
- 只把需要的数据放进全局变量，不要把整个宿主状态无控制地暴露出去。

### 宿主函数

宿主函数统一是对象方法，签名如下（来自 `ZS.PascalScript.Native`）：

```pascal
TZPSHostCall = function(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue of object;
```

完整最小例子见 [核心篇第 3 节](01_core_bytecode.md#3-完整宿主示例已实测)，核心步骤：

```pascal
type
  THostApi = class
  public
    function Add(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
  end;

function THostApi.Add(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
begin
  Result := ZPSInt(ZPSArgInt(AArgs, 0) + ZPSArgInt(AArgs, 1));
end;

// 在 Load 之前注册
Engine.RegisterFunction('HostAdd', [zvInteger, zvInteger], zvInteger, Api.Add);
```

- 参数/返回值种类：`zvVoid`、`zvInteger`、`zvFloat`、`zvBoolean`、`zvString`、`zvObject`、`zvVariant`；
- 取值工具：`ZPSArgInt`、`ZPSArgFloat`、`ZPSArgBool`、`ZPSArgStr`、`ZPSArgObj`；返回值构造：`ZPSInt`、`ZPSFloat`、`ZPSBool`、`ZPSStr`、`ZPSObj`、`ZPSVariant`、`ZPSVoid`；
- 同名函数按参数个数构成重载集合；
- 函数注册建议在 `Load` 前完成；`Load` 时会检查 handler 是否为空；
- `AInstance` 用于宿主类方法；顶层宿主函数通常传 `nil` 或忽略它。

---

## 2. 宿主类：用 ShimGen 生成包装器

脚本调用宿主类时，推荐用仓库自带的 **ShimGen** 生成包装器，而不是手写一长串注册代码。

### 工作流程

1. 在宿主 Pascal 单元里写好要暴露的类（public 成员、构造函数、方法、属性）；
2. 启动 `ShimGen`（Lazarus 或 Delphi GUI），选择宿主源码/类；
3. 生成一个普通的 Pascal 包装器单元，例如 `Z.PascalScript.YourHostWrapper.pas`，其中包含：
   - `TGeneratedHost` 处理类；
   - `RegisterGeneratedHost(ARegistry: TZPSHostRegistry)`；
   - `initialization` 中自动 `ZPSRegisterHostModule(@RegisterGeneratedHost)`；
4. 把这个包装器单元放进宿主工程 `uses`（**必须编译进宿主**，不是运行时插件）；
5. 宿主创建引擎后注册模块：

```pascal
uses
  ZS.PascalScript.Engine,
  Z.PascalScript.YourHostWrapper;

...

Engine := TZPascalScriptEngine.Create;
// 包装器单元初始化时已登记全局模块；显式调用可读性更好，
// 引擎内部会按过程地址去重，不会重复注册。
Engine.RegisterHostModule(@RegisterGeneratedHost);
```

6. 重新编译宿主；脚本里就可以直接 `H := TYourHost.Create(...)` 并调用其 public 方法/属性。

仓库里的完整闭环：

- `ScriptEditor/ZSynEditDemoHost.pas`：宿主类定义；
- `ScriptEditor/Z.PascalScript.ZSynEditDemoHostWrapper.pas`：ShimGen 生成的包装器；
- `ScriptEditor/README.md`：编辑器里调用宿主类的脚本示例；
- `Demo_FPC/_017_PascalScript_Native/`：宿主原生类型与调用示例。

### 边界

- 包装器是普通 Pascal 源码，**跨平台时必须随宿主重新编译**；不能把 Windows 编译好的包装器拿到 Linux/手机直接加载；
- 只暴露 public 成员；构造函数、类方法、属性都有对应的注册项；
- 包装器中会设置 `HostOnlySymbols`，让脚本符号严格受注册表控制；不要在脚本里期待直接访问宿主的全部源码符号；
- 宿主对象生命周期要明确：脚本 `Create` 的对象由脚本 `Free`，或由宿主统一托管，避免悬空引用；
- 需要更细粒度控制（记录方法、类方法替换）时可用 `AttachClassMethod` / `AttachRecordMethod`，但优先让 ShimGen 生成标准包装器。

---

## 3. 多单元脚本与文件搜索

### 搜索顺序

`TZPascalScriptEngine` 解析 `uses` 的顺序（源码注释约定）：

1. 当前解析树中已缓存的单元；
2. `OnResolveUnit` 回调（返回 `True` 表示已处理）；
3. `UnitAliases`（`Name=FileName`）；
4. `UnitSearchPaths` + `UnitExtensions`；
5. `UnitSearchPaths` 为空时，回退到当前目录。

默认扩展名是 `.pas`、`.pp`。脚本入口文件统一使用 `.zps`；如果被 `uses` 的库单元也是 `.zps`，需要显式扩展搜索后缀或建立别名。

```pascal
Engine.AddUnitSearchPath('scripts');             // 相对宿主工作目录；避免绝对路径
Engine.AddUnitSearchPath('scripts\lib');
Engine.UnitExtensions.Add('.zps');               // 若库单元也是 .zps
Engine.AddUnitAlias('UGenCore', 'UGenCore.pas'); // 精确指定文件
Engine.StrictUnitResolution := True;             // 任何未解析 uses 都让 Load 失败
if not Engine.Load(Source) then
  WriteLn('unit error: ', Engine.LastUnitError);
```

### 回调与泛型

- `OnResolveUnit`：自定义单元定位逻辑（比如从数据库/虚拟文件系统读取）；
- `OnReadUnitText` / `OnReadUnitStream`：拦截文件读取，适合把脚本库打包进资源或加密包；
- 大型多单元/泛型示例在 `Demo_Dev/LargePrograms/GenericLab/`（驱动 `.zps` + `lib/*.pas` 库单元）；编辑器和命令行工具会在加载前做泛型展开/预加载，参考 `ScriptEditor/ZSynEditDemoMain.pas` 中 `ConfigureUnitPaths`、`ReadUnitText`、`PreloadGenericUnits`。

> 跨平台部署时，搜索路径使用相对路径或宿主根据运行目录计算出的路径，不要把开发机的绝对路径写进脚本或代码。

---

## 4. 线程与取消

核心约束只有一条：**一个 `TZPascalScriptEngine`（以及它内部的 `TRTInterpreter`、`TZPSVirtualMachine`、`TZPSDebugger`）属于单线程，绝不要在多个线程中共享。**

### 简单并行：内置线程门面

`ZS.PascalScript.Thread` 提供：

- `TZPSScriptThread`：工作线程内部自己创建引擎，加载 `Source` 并执行 `Method`；
- `TZPSParallelRunner`：创建多个独立脚本线程并统一 `WaitAll`。

```pascal
var
  Runner: TZPSParallelRunner;
  i: Integer;
begin
  Runner := TZPSParallelRunner.Create;
  try
    for i := 1 to 4 do
      Runner.Spawn(SourceText, 'Run');
    Runner.WaitAll;
    for i := 0 to Runner.Count - 1 do
      WriteLn(Runner.Threads[i].RunResult,
              Trim(Runner.Threads[i].OutputText),
              Runner.Threads[i].LastError);
  finally
    Runner.Free;
  end;
end;
```

- 每个线程有独立的全局变量和作用域，互不污染；
- `OutputText` / `LastError` 在线程结束后读取（`WaitAll` 之后）；
- 它适合“短时、可等待完成”的批量任务；不是共享线程池。

### 可取消的长任务：宿主自己管 worker

对可能死循环或很长的脚本，不要让 UI 线程直接 `Run`：

1. 在工作线程（推荐 Z 系的 `TCompute`，见 `Demo_FPC/_008_PascalScript_Threading`）里创建**独立引擎**；
2. 在工作线程里 `Load` / `CompileBytecode` / `Run`；
3. 需要停止时，在其他线程把 `Engine.Interpreter.AbortRequested := True`（解释器会在语句/指令边界轮询）；
4. 主线程等待 worker 结束并取回 `OutputText` / `LastError`；
5. 注意：`TZPSScriptThread.Terminate` / `TZPSParallelRunner.TerminateAll` 只是线程终止标志加等待，不会主动把解释器置为 abort；需要真正中止脚本时使用上面的 `AbortRequested` 方案。

### 资源限制

- `Engine.Interpreter.MaxSteps`：每执行一定步数后触发限制，防止死循环（默认 `0` 不限制）；
- `Engine.Interpreter.MaxCallDepth`：调用栈深度限制，默认 `200`；
- 设置时机：`Load` 成功后、`Run` 之前设置 `Engine.Interpreter.MaxSteps := ...`；
- 树遍历与 VM 的步数计数口径不同（VM 一条语句可能对应多条指令），双后端部署时要分别校准；
- 超时还可以由宿主用 watchdog 线程设置 `AbortRequested` 实现，适合服务器/手机后台任务。

---

## 5. 调试器

`Engine.Debugger` 是懒创建的门面（`TZPSDebugger`），主要用于**树遍历后端**：

- 断点：`AddBreakpointLine` / `AddBreakpointPos` / `ToggleBreakpointLine` / `ClearBreakpoints`；
- 暂停/继续：`WaitForHost := True` 配合 `OnPause`，在宿主事件里调用 `Continue` / `StepInto` / `StepOver` / `StepOut` / `RequestPause`；
- 查看：`GetCallStack`、`GetLocals`、`GetGlobals`、`GetFields`、`EvaluateText`；
- 重要：`Load` 会重建解释器并自动释放旧调试器；重新加载后必须重新取 `Engine.Debugger` 并重设断点（编辑器 `ScriptEditor` 已处理这一流程）；
- 同一个调试器不能跨线程共享；
- 调试时建议保持默认 `ebTreeWalk`；需要检查中间代码时使用 `Demo_FPC/_014_PascalScript_Bytecode` 的 Dump 查看器。

完整图形化示例见 `ScriptEditor/`（Lazarus/SynEdit 和 Delphi/VCL 两个版本）以及 `Demo_FPC/_004_PascalScript_Debugger/`、`_009_PascalScript_Watch/`。

---

## 工具链与示例

| 工具/样例 | 用途 | 入口 |
|---|---|---|
| `ScriptEditor/` | 脚本 IDE：打开/保存 `.zps`、运行、停止、断点、单步、变量、符号搜索 | `.lpi` / `.dproj`，说明见 `ScriptEditor/README.md` |
| `ScriptCompiler/` | ZScript Editor Tool：可嵌入宿主项目的 Lazarus+FPC 脚本编辑器/编译器，支持补全、签名、跳转、语法检查、调试与全局搜索；仅 LCL+SynEdit，无 Delphi 版本 | `.lpi`，说明见 `ScriptCompiler/README.md` |
| `ShimGen/` | 宿主包装器生成器（GUI），生成标准 Pascal wrapper | `.lpi` / `.dproj`，说明见 `ShimGen/README.md` |
| `Demo_Dev/ToolchainDemo/` | 同一份源码分别用 FPC/Lazarus/Delphi 构建的控制台宿主 | README 与 `ToolchainDemo.zps` |
| `Demo_FPC/_006_PascalScript_Backends/` | 双后端输出/耗时对比 | Lazarus 工程 |
| `Demo_FPC/_008_PascalScript_Threading/` | `TCompute` 工作线程 + `AbortRequested` 取消 | Lazarus 工程 |
| `Demo_FPC/_014_PascalScript_Bytecode/` | 字节码编译、Dump、双后端对比 | Lazarus 工程 |
| `Demo_FPC/_011_PascalScript_Batch/` | 批量脚本处理示例 | Lazarus 工程 |
| `Demo_FPC/_017_PascalScript_Native/` | 宿主原生类型/函数/包装器示例 | Lazarus 工程 |
| `Demo_Dev/LanguageGuide/` | 7 篇语言特性脚本 | `.zps` 文件 |
| `Scripts/` | 299 个 `.zps` 样例 + `cases.txt` | 文本脚本 |

---

## 安全与宿主边界

- 脚本只能看到你注册的宿主函数、宿主类和全局变量；不要为了省事把危险对象（任意文件删除、进程执行）直接暴露给不可信脚本；
- 对不可信脚本：限制 `MaxSteps`、`MaxCallDepth`、使用工作线程 + 超时 abort、限制输入大小、禁用或封装文件/网络宿主函数；
- 脚本里的 `WriteLn` 通过 `OnOutput`/`OutputText` 回到宿主，宿主负责日志脱敏和展示；
- 不要把宿主内部路径、凭据通过全局变量交给脚本；
- 手机/嵌入式环境尤其注意：一个脚本出问题不能拖垮主 UI 或看门狗，需要宿主层隔离和超时。

---

## 下一步

- 平台与 CPU 兼容范围、手机/物联网注意事项 → [平台与 CPU 兼容](03_platform_and_cpu.md)
- 按场景一步步操作 → [按使用场景引导](04_scenarios.md)
- 回到核心编译链路 → [核心篇](01_core_bytecode.md)