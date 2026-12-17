# 核心：生成中间代码与最小宿主

> 语言切换：[English](../en/01_core_bytecode.md) ｜ [使用指南](../../USAGE.md) ｜ [中文 README](../../README.md) ｜ [构建文档](../../BUILD.md)

这是整个使用指南的**核心篇**。只读完这一篇，你就能写出一个宿主程序：加载 `.zps`、生成中间代码、查看中间代码清单、执行并拿回输出。

---

## 1. 先明确“生成中间代码”在 Z-Script 里指什么

Z-Script 有两种执行后端：

1. **树遍历后端 `ebTreeWalk`**（默认）：解释器直接遍历脚本的 AST 执行；
2. **字节码后端 `ebBytecode`**：先把 AST 编译成栈式中间代码 `TZPSBytecodeProgram`，再由 `TZPSVirtualMachine` 执行。

`CompileBytecode` 就是“生成中间代码”的入口。核心流程只有五步：

```text
CheckSyntax（静态检查）
    ↓
Load（解析脚本、解析 uses、建立符号与作用域）
    ↓
CompileBytecode（生成中间代码 BytecodeProgram + VM）
    ↓
BytecodeProgram.Dump / InstructionCount（可选：检查中间代码）
    ↓
Run（执行入口方法，读取 OutputText / LastError）
```

> 注意：`CompileBytecode` 生成的是**内存中的对象**，不是 `.exe`，也不是可保存的 `.zbc` 文件。它的生命周期绑定在当前 `TZPascalScriptEngine` 实例和本次 `Load` 上；重新 `Load` 后必须重新生成。详见第 5 节。

---

## 2. 最小脚本

文件：`hello.zps`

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

- `unit Hello;`：脚本也是一个 Pascal 单元；
- `interface` / `implementation`：可以声明变量、过程、函数、类、记录、泛型等；
- `procedure Run;`：约定入口；宿主调用 `Engine.Run('Run')`；
- 也可以没有 `Run`：引擎会尝试合成的顶层主块或 `initialization` / `finalization`（详见第 4 节）。

---

## 3. 完整宿主示例（已实测）

下面是一个不依赖 GUI 的最小控制台宿主，演示了宿主全局变量、宿主函数、静态检查、加载、生成中间代码、查看统计、执行和读取结果。

> 编译方式：把仓库的 `src` 目录加入宿主工程搜索路径（**相对路径**，如 `..\Z-Script\src`），用 Lazarus/FPC 或 Delphi 编译。本示例用 FPC 3.2.2（`-Mdelphi -Fu..\src`）实测编译运行通过，输出为 `codes=1 instructions=11`、`answer=41`、`Answer=41`。

```pascal
program ZScriptCompileDemo;

{$IFDEF FPC}
  {$MODE DELPHI}
  {$H+}
{$ENDIF}

uses
  SysUtils, Variants,
  ZS.Core, ZS.PascalScript.Engine, ZS.PascalScript.Native,
  ZS.PascalScript.Bytecode;

type
  THostApi = class
  public
    function Add(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
  end;

function THostApi.Add(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
begin
  Result := ZPSInt(ZPSArgInt(AArgs, 0) + ZPSArgInt(AArgs, 1));
end;

const
  ScriptText =
    'unit CompileDemo;' + LineEnding +
    'interface' + LineEnding +
    'var' + LineEnding +
    '  Seed: Integer;' + LineEnding +
    '  Answer: Integer;' + LineEnding +
    'procedure Run;' + LineEnding +
    'implementation' + LineEnding +
    'procedure Run;' + LineEnding +
    'begin' + LineEnding +
    '  Answer := HostAdd(Seed, 21);' + LineEnding +
    '  WriteLn(''answer='' + IntToStr(Answer));' + LineEnding +
    'end;' + LineEnding +
    'end.';

var
  Engine: TZPascalScriptEngine;
  Api: THostApi;
  Report: string;

begin
  Api := THostApi.Create;
  try
    Engine := TZPascalScriptEngine.Create;
    try
      { 1. Expose host values/functions before Load. }
      Engine.SetGlobal('Seed', 20);
      Engine.RegisterFunction('HostAdd', [zvInteger, zvInteger], zvInteger, Api.Add);

      { 2. Static preflight: does not change the loaded script. }
      if not Engine.CheckSyntax(ScriptText, Report) then
        begin
          WriteLn('SYNTAX_ERROR=' + Report);
          Halt(1);
        end;

      { 3. Parse and resolve the script. }
      Engine.ExecutionBackend := ebBytecode;
      if not Engine.Load(ScriptText) then
        begin
          WriteLn('LOAD_ERROR=' + Engine.LastError);
          Halt(2);
        end;

      { 4. Generate the intermediate code explicitly. }
      if not Engine.CompileBytecode then
        begin
          WriteLn('BYTECODE_ERROR=' + Engine.LastError);
          Halt(3);
        end;

      WriteLn('codes=', Engine.BytecodeProgram.Count,
              ' instructions=', Engine.BytecodeProgram.InstructionCount);

      { 5. Execute the generated intermediate code. }
      if not Engine.Run('Run') then
        begin
          WriteLn('RUN_ERROR=' + Engine.LastError);
          Halt(4);
        end;

      Write(Engine.OutputText);
      WriteLn('Answer=', VarToStr(Engine.GetGlobal('Answer')));
    finally
      Engine.Free;
    end;
  finally
    Api.Free;
  end;
end.
```

运行输出：

```text
codes=1 instructions=11
answer=41
Answer=41
```

---

## 4. 每一步做什么、错了怎么办

### CheckSyntax：先给用户完整错误列表

```pascal
if not Engine.CheckSyntax(Source, Report) then
  ...
```

- 使用独立的解析器做静态检查，**不会破坏当前已经加载的脚本**；
- 成功返回 `True`，`Report` 为空；失败返回 `False`，`Report` 带行列信息，例如：`line 7, col 8: expression expected:;`；
- 只检查语法，不解析外部 `uses` 文件；多文件脚本的缺失仍会在 `Load` 阶段报错；
- 适合编辑器保存前检查、上传脚本的初步筛选。

### Load：解析并建立运行环境

```pascal
if not Engine.Load(Source) then
  WriteLn(Engine.LastError);
```

- 解析脚本，处理 `uses`、符号表、宿主注册、待应用全局变量；
- **破坏性操作**：会先执行旧脚本的 `finalization`（如果已初始化），释放旧的 VM / 中间代码 / 解释器 / 调试器，再装载新脚本；
- 成功后旧的 `BytecodeProgram` 和 `VM` 已经不存在，需要重新 `CompileBytecode`；
- 失败时 `LastError` 给出原因；如果是 `uses` 解析失败，还可以查看 `LastUnitError`、`LastResolvedUnitFile`；
- 默认 `StrictUnitResolution = False`（容忍未解析的 `uses`）；多文件部署建议打开 `StrictUnitResolution := True`。

### CompileBytecode：生成本文的主角

```pascal
Engine.ExecutionBackend := ebBytecode;
if not Engine.Load(Source) then ...
if not Engine.CompileBytecode then
  WriteLn(Engine.LastError);
```

- 必须在 `Load` 成功之后调用；未加载时返回 `False`，`LastError` 为 `script is not loaded`；
- 成功后：
  - `Engine.BytecodeProgram` 为 `TZPSBytecodeProgram`（包含每个方法的 `TZPSVMCode`）；
  - `Engine.VM` 为 `TZPSVirtualMachine`；
  - 失败时 `LastError` 以 `bytecode compile failed:` 开头；
- 可以重复调用：每次重新编译当前 AST 并重建 VM；
- **重要**：`ExecutionBackend = ebBytecode` 时，直接调用 `Engine.Run` 也会在 VM 为空时自动调用 `CompileBytecode`。生产代码建议仍然像示例那样**显式调用**，这样可以把“编译失败”和“运行失败”分开定位。

### 查看中间代码：Count / InstructionCount / Dump

```pascal
WriteLn('codes=', Engine.BytecodeProgram.Count,
        ' instructions=', Engine.BytecodeProgram.InstructionCount);
WriteLn(Engine.BytecodeProgram.Dump);
```

示例输出（节选，具体行号与脚本排版有关）：

```text
bytecode program codes=1 instructions=11
code Run instructions=11
  0 load  Seed
  1 push.i 21
  2 call  HostAdd/2
  ...
```

用途：

- **诊断**：确认脚本确实被翻译成了中间代码，检查操作码序列；
- **回归**：在 CI 里断言 `Count > 0`、`InstructionCount > 0`，或对比改动前后的 Dump；
- **性能分析**：统计每个方法编译出的指令数（`Demo_FPC/_014_PascalScript_Bytecode` 是现成的图形化检查器）。

`Dump` 是给人看的文本，**不能**反序列化回 `BytecodeProgram`。

### Run：执行入口

```pascal
if not Engine.Run('Run') then
  WriteLn(Engine.LastError);
Write(Engine.OutputText);
```

- 默认入口名 `Run`；如果脚本没有 `Run`，引擎会依次尝试合成主块 / `initialization` 块；只有 `initialization` / `finalization` 的脚本也能运行；
- 同一份 `Load` 生命周期内，`initialization` 最多执行一次，`finalization` 在卸载/重新 Load 时执行一次；
- 返回 `True` 要求方法执行成功且 `LastError` 为空；
- 输出：`Engine.OutputText` 收集所有 `Write/WriteLn`；需要流式拿输出时设置 `OnOutput` 回调（见下）；
- 脚本写回的全局变量用 `Engine.GetGlobal('名字')` 读取。

实时输出示例：

```pascal
procedure TMyHost.ScriptOutput(Sender: TObject; const S: string);
begin
  // 把 S 安全地转到 UI 线程后追加到日志
end;

Engine.OnOutput := ScriptOutput;
```

> 字节码后端的 `OnOutput` 同样通过解释器输出通道工作；回调发生在执行线程上，不要在回调里直接操作 UI 控件。

### 生命周期：Unload、重新 Load、Execute

```pascal
Engine.Unload;                      // 执行 finalization，释放当前解释器 / VM / 中间代码
Engine.Load(NewSource);             // 重新加载（会再次清理旧状态）
Engine.Execute(NewSource, 'Run');   // 便捷写法：Load + Run；不暴露显式 CompileBytecode 步骤
```

需要显式拿到 `CompileBytecode` 结果时，不要用 `Execute`，按本节五步写。

---

## 5. 中间代码的真实边界

这一节非常重要，避免把“生成中间代码”误解成“生成可携带的字节码文件”。

| 问题 | 当前事实 |
|---|---|
| 中间代码是什么 | `TZPSBytecodeProgram`，由 `TZPSVMCode` 和 `TZPSVMInstruction` 组成，操作码是固定的 Pascal 枚举（如 `vopLoadName`、`vopPushInt`、`vopCallName`、`vopJump` 等） |
| 是否能保存到磁盘 | **不能**。没有保存/加载 API，没有 `.zbc`/`.zbin` 格式 |
| 是否能跨进程/跨 CPU 拷贝 | **不能**。`TZPSBytecodeProgram` 持有当前解析器 AST 的指针（`Expr`、`Stmt`），和当前引擎实例绑定 |
| `Dump` 能否重新加载 | **不能**。它只是可读的文本清单 |
| 为什么还值得“先生成中间代码” | 它把脚本固定成明确的指令序列，便于验证、统计、检查；执行阶段由 VM 按指令运行，不依赖操作系统的可执行代码生成能力 |
| 跨平台怎么分发 | 分发 `.zps` 源码 + 各平台宿主；目标平台宿主加载 `.zps` 后在本进程调用 `CompileBytecode` |

此外，字节码编译器采用**混合执行**策略：核心表达式与控制流转成操作码，编译期覆盖不了的复杂语句会发出 `vopExecStmt` / `vopEvalExpr` 之类的回退指令，交给树遍历解释器执行。因此：

- 看到 `Dump` 里有 `exec` / `eval` 指令不一定是错误；
- 字节码后端与树遍历后端必须做输出对比，不能假设所有脚本性能都线性提升；
- 调试器（断点/单步/变量查看）目前围绕树遍历执行路径工作；需要调试时使用默认 `ebTreeWalk`。

### 双后端怎么选

| 场景 | 建议 |
|---|---|
| 首次接入、调用脚本、需要调试器 | 先用默认 `ebTreeWalk`，语义最稳 |
| 确认稳定、想尝试栈式 VM 执行 | 设 `ExecutionBackend := ebBytecode`，显式 `CompileBytecode`，逐条跑回归对比 |
| 需要查看/统计中间代码 | 用 `ebBytecode` + `BytecodeProgram.Dump` / `InstructionCount` |
| 需要中途取消或防死循环 | 两个后端都支持 `Engine.Interpreter.AbortRequested := True` 与 `MaxSteps`，但计数口径不同，按后端校准 |

---

## 6. 常见错误与排查

| 现象 | 原因 | 处理 |
|---|---|---|
| `CompileBytecode` 返回 `False`，`LastError = script is not loaded` | 还没 `Load` 或 `Load` 失败 | 先检查 `Load` 的返回值与 `LastError` |
| `Load` 返回 `False`，含 `parse failed:` | 语法错误 | 先跑 `CheckSyntax` 看完整行列报告 |
| `Load` 返回 `False`，`LastUnitError` 非空 | `uses` 找不到单元 | 检查 `AddUnitSearchPath` / `AddUnitAlias`，或先关闭 `StrictUnitResolution` 排查 |
| 重新 `Load` 后 `BytecodeProgram = nil` | `Load` 重建了引擎状态 | 重新调用 `CompileBytecode` |
| `Run` 失败但 `LastError` 为空 | 脚本没有可执行入口或返回值为空 | 确认脚本有 `Run` / 顶层语句 / `initialization`，再看 `LastError` |
| 双后端输出不一致 | 字节码是混合路径，某些语义有差异 | 以树遍历为基准定位脚本，反馈问题；生产前做双后端对比 |
| 多线程偶发崩溃/状态串扰 | 跨线程共享一个 `TZPascalScriptEngine` | 每个线程独立创建引擎，见 [宿主接入与工具](02_host_integration.md) |

---

## 7. 下一步

- 接入宿主函数/宿主类、多文件脚本、线程与调试器 → [宿主接入与工具](02_host_integration.md)
- 了解 Linux / Windows / 手机 / 物联网 / CPU 兼容边界 → [平台与 CPU 兼容](03_platform_and_cpu.md)
- 按场景照着做 → [按使用场景引导](04_scenarios.md)
- 编译仓库自带工具与 Demo → [构建文档](../../BUILD.md)