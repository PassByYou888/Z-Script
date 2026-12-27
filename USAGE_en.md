# Z-Script Usage Guide

> Language: [中文使用指南](USAGE.md) ｜ [English README](README_en.md) ｜ [Build Guide](BUILD_en.md) ｜ [中文构建文档](BUILD.md)

**In one sentence: Z-Script compiles a `.zps` script into intermediate code (bytecode), then executes it in the VM / interpreter inside a host program built for the target platform. Generating the intermediate code is the core job; desktop, server, mobile, IoT and CPU differences are handled by the host and the Pascal compiler.**

---

## Start with this picture

```mermaid
flowchart LR
    subgraph H["Host program (compiled for target OS / CPU)"]
        L["Load (parse / resolve uses)"]
        VM["Run / VM execute"]
        OUT["output / LastError"]
    end
    SRC[".zps source"] -->|CheckSyntax| L
    L -->|CompileBytecode| BC["intermediate code BytecodeProgram"]
    BC --> VM
    HOST["host functions / host classes / globals / ShimGen wrappers"] --> VM
    VM --> OUT
```

- **`.zps` script**: plain-text Pascal source, with no x86/ARM machine code and no binding to a specific OS;
- **Host program**: your own Pascal program (console tool, service, mobile app, firmware) compiled for the target with FPC/Lazarus or Delphi;
- **Intermediate code**: generated in-process by `CompileBytecode` as fixed opcodes and executed by `TZPSVirtualMachine`;
- **Everything after that**: script authors write `.zps` freely; host developers expose host capabilities freely; cross-platform deployment does not change script semantics.

> **Most important boundary**: in the current version the intermediate code lives in memory only. There is no on-disk `.zbc` format, and a `BytecodeProgram` generated on one platform cannot be copied to and loaded on another. What you distribute across platforms is **`.zps` source + a host per platform**; each target generates its intermediate code locally and runs it. See [Platform and CPU compatibility](docs/en/03_platform_and_cpu.md).

---

## Read by layer

| Layer | Document | What you get | Audience |
|---|---|---|---|
| 0 Entry | This page + [README](README_en.md) + [BUILD](BUILD_en.md) | Big picture, concepts, repository layout, build requirements | Everyone |
| 1 Core | [Generate intermediate code (core)](docs/en/01_core_bytecode.md) | Minimal `.zps`, complete host sample, `CheckSyntax → Load → CompileBytecode → Run`, `Dump`, error handling | First-time embedders |
| 2 Advanced | [Host integration and tools](docs/en/02_host_integration.md) | Globals, host functions, host classes and ShimGen wrappers, multi-unit scripts, threads, debugger, script editor | Host and tool developers |
| 3 Deploy | [Platform and CPU compatibility](docs/en/03_platform_and_cpu.md) | Why it is portable, verified matrix, mobile/IoT/server boundaries, porting checklist | Architects, release owners |
| Scenarios | [Scenario-based guides](docs/en/04_scenarios.md) | Step-by-step playbooks for desktop tools, servers, mobile apps, IoT, cross-platform distribution, script regression, debugging | People who want to follow a recipe |

Chinese versions: [USAGE.md](USAGE.md), [docs/zh/01_core_bytecode.md](docs/zh/01_core_bytecode.md), [docs/zh/02_host_integration.md](docs/zh/02_host_integration.md), [docs/zh/03_platform_and_cpu.md](docs/zh/03_platform_and_cpu.md), [docs/zh/04_scenarios.md](docs/zh/04_scenarios.md).

### Read by role

- **Script author**: start with the script parts of [Core](docs/en/01_core_bytecode.md) → [Tools and samples](docs/en/02_host_integration.md#tools-and-samples) → [Scenario 6](docs/en/04_scenarios.md#scenario-6-script-author-and-automated-regression)
- **Host developer**: [Core](docs/en/01_core_bytecode.md) → [Host integration and tools](docs/en/02_host_integration.md) → [Debugging scenario](docs/en/04_scenarios.md#scenario-7-debugging-and-troubleshooting)
- **Desktop / server / mobile / IoT owner**: [Platform and CPU compatibility](docs/en/03_platform_and_cpu.md) → the matching [scenario](docs/en/04_scenarios.md)
- **Engine maintainer**: "Three boundaries" below → [Platform and CPU compatibility](docs/en/03_platform_and_cpu.md) → `src/`, `ScriptEditor/`, `ShimGen/`

### Jump straight to a scenario

- [Desktop tools / IDE](docs/en/04_scenarios.md#scenario-1-desktop-tools-ide)
- [Server / CLI / background service](docs/en/04_scenarios.md#scenario-2-server-cli-background-service)
- [Mobile apps (Android / iOS)](docs/en/04_scenarios.md#scenario-3-mobile-apps-android-ios)
- [IoT / embedded devices](docs/en/04_scenarios.md#scenario-4-iot-embedded-devices)
- [Cross-platform / multi-CPU distribution](docs/en/04_scenarios.md#scenario-5-cross-platform-multi-cpu-distribution)
- [Script author and automated regression](docs/en/04_scenarios.md#scenario-6-script-author-and-automated-regression)
- [Debugging and troubleshooting](docs/en/04_scenarios.md#scenario-7-debugging-and-troubleshooting)
- [Host extension (ShimGen wrapper integration)](docs/en/04_scenarios.md#scenario-8-host-extension-shimgen-wrapper-integration)

---

## Get the core workflow running in 5 minutes

### 1. Write a minimal script `hello.zps`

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

The rule is simple: a script is a Pascal unit, and the entry point is usually `procedure Run;`. It may also use `initialization` / `finalization` or top-level statements (the engine synthesizes an entry; `Run('Run')` looks for `Run`, the synthetic main block, or an init block automatically). The 299 samples live in `Scripts/`; the language tour is in `Demo_Dev/LanguageGuide/`.

### 2. Generate intermediate code and execute it from a host

The host uses the repository's `src/` units (add `src` to your host project with a **relative path**, e.g. `..\Z-Script\src`). The core call order is:

```pascal
Engine.ExecutionBackend := ebBytecode;   // choose the bytecode backend
Engine.SetGlobal('Seed', 20);            // host input for the script (optional)
Engine.RegisterFunction(...);            // host function (optional)
Engine.CheckSyntax(Source, Report);      // static check; does not touch the loaded script
Engine.Load(Source);                     // parse the script and resolve uses
Engine.CompileBytecode;                  // generate intermediate code (the core step)
WriteLn(Engine.BytecodeProgram.Dump);    // optional: inspect the intermediate code listing
Engine.Run('Run');                       // execute on the VM
Write(Engine.OutputText);                // read script output
```

The complete compilable sample (with a `HostAdd` host function, a global, and error handling) is in the **[Core document](docs/en/01_core_bytecode.md)** and was compiled and run with FPC 3.2.2. The generated `BytecodeProgram` can be inspected with `Count`, `InstructionCount` and `Dump`.

### 3. Expose your own host capabilities

- Simple values/functions: `SetGlobal`, `RegisterFunction`;
- Host classes/records: generate a wrapper Pascal unit with `ShimGen`, compile it into the host, then call `RegisterHostModule`;
- Multi-file scripts: `AddUnitSearchPath`, `AddUnitAlias`, and enable `StrictUnitResolution` when unresolved units must fail the load;
- Background execution: one `TZPascalScriptEngine` per thread; never share an interpreter across threads.

### 4. Deploy to the target platform

Compile the same `.zps` set and the same host source with FPC or Delphi for the target platform; in the target host load `.zps`, generate intermediate code, and run. See [Platform and CPU compatibility](docs/en/03_platform_and_cpu.md) for the compatibility model, verified scope and real limits, and [Scenario guides](docs/en/04_scenarios.md) for concrete recipes.

---

## Key concepts in plain language

| Concept | Meaning | Important boundary |
|---|---|---|
| `.zps` | Plain-text Pascal script entry file | Always use `.zps`; do not use the old `.script` suffix |
| Host | The Pascal program that embeds the engine, built for the target OS/CPU | Platform features (files, network, GUI, threads) are provided by the host |
| Intermediate code / bytecode | Stack instruction stream produced by `CompileBytecode` (`TZPSBytecodeProgram`) | In-memory object only, **no disk format**; `Dump` is for inspection only |
| Tree-walk backend `ebTreeWalk` | Default backend; walks the AST directly | Semantic baseline; debugger and stepping are built on it |
| Bytecode backend `ebBytecode` | Compiles core statements/expressions to opcodes executed by `TZPSVirtualMachine` | Optional optimized path; complex statements fall back to tree-walk; compare results |
| ShimGen / wrapper | Generates registration code and a wrapper unit for host Pascal classes | Must be compiled into the host; cannot be loaded dynamically at runtime |
| Threading | Each `TZPascalScriptEngine` / `TRTInterpreter` belongs to one thread | Never share across threads; cancel cooperatively with `AbortRequested` |

---

## Three boundaries you must know

1. **Intermediate code is not persistent today**: `TZPSBytecodeProgram` holds AST pointers, has no save/load API, and there is no `.zbc`/`.zbin` file format. `Dump` output is text and cannot be reloaded. For cross-platform distribution, ship `.zps` source and generate intermediate code locally on each target.
2. **Cross-platform / cross-CPU means "portable source + host rebuilt for each target", not "one binary for all devices"**: the engine is pure Pascal and fits targets supported by FPC/Delphi. This repository has fully verified Windows x64 (FPC/Lazarus, Delphi) and Linux x86_64 (FPC CLI/scripts/bytecode). Mobile, IoT and other CPUs must be validated with the target toolchain.
3. **Tree-walk is the semantic baseline for the two backends**: the bytecode backend is a newer optional path, and complex statements fall back to execution by the tree walker. Edge cases such as large host arrays with `var/out` write-back can differ. Before production use, compare outputs of both backends on important scripts and calibrate `MaxSteps` per backend.

---

## Tools and sample map

| Location | Purpose |
|---|---|
| `Scripts/` | 299 `.zps` samples and the `cases.txt` regression table |
| `Demo_Dev/LanguageGuide/` | 7 language feature scripts (variables, functions, control flow, arrays, classes, exceptions, threads) |
| `Demo_Dev/LargePrograms/` | 7 large-program samples (algorithms, data structures, generics, graph navigation, chat bot, TinyLang, etc.) |
| `Demo_Dev/ToolchainDemo/` | Shared console sample for FPC / Lazarus / Delphi |
| `Demo_FPC/_006_PascalScript_Backends/` | Same script on both backends: output and timing comparison |
| `Demo_FPC/_008_PascalScript_Threading/` | Worker-thread execution and cooperative cancellation |
| `Demo_FPC/_014_PascalScript_Bytecode/` | Bytecode inspector: compile, view Dump, compare both backends |
| `ScriptEditor/` | Lazarus/SynEdit and Delphi/VCL script IDE (run, breakpoints, stepping, symbol search) |
| `ScriptCompiler/` | ZScript Editor Tool English independent template: embeddable Lazarus+FPC script editor/compiler (LCL+SynEdit only, no Delphi version) |
| `ScriptCompiler_ZH/` | ZScript Editor Tool Chinese independent template: embeddable Lazarus+FPC script editor/compiler (LCL+SynEdit only, no Delphi version) |
| `ShimGen/` | Host wrapper generator GUI (Lazarus and Delphi) |

---

## Complete document map

| Document | Contents |
|---|---|
| [README.md](README.md) / [README_en.md](README_en.md) | Project overview and repository layout |
| [BUILD.md](BUILD.md) / [BUILD_en.md](BUILD_en.md) | Environment downloads, dependencies, `.lpi`/`.dproj` generation, line-by-line build commands |
| [docs/en/01_core_bytecode.md](docs/en/01_core_bytecode.md) | Core: generating intermediate code and the minimal host |
| [docs/en/02_host_integration.md](docs/en/02_host_integration.md) | Host integration, ShimGen, multi-unit scripts, threads, tools |
| [docs/en/03_platform_and_cpu.md](docs/en/03_platform_and_cpu.md) | Platform/CPU compatibility model, matrix, boundaries, porting checklist |
| [docs/en/04_scenarios.md](docs/en/04_scenarios.md) | Scenario-based step-by-step guides |
| [ScriptEditor/README.md](ScriptEditor/README.md) | Script IDE usage |
| [ScriptCompiler/README.md](ScriptCompiler/README.md) | ZScript Editor Tool English independent template usage (Lazarus+FPC only) |
| [ScriptCompiler_ZH/README.md](ScriptCompiler_ZH/README.md) | ZScript Editor Tool Chinese independent template usage (Lazarus+FPC only) |
| [ShimGen/README.md](ShimGen/README.md) | Wrapper generator usage |
| [Demo_Dev/ToolchainDemo/README.md](Demo_Dev/ToolchainDemo/README.md) | Three-toolchain sample notes |
