# Host Integration and Tools

> Language: [中文](../zh/02_host_integration.md) ｜ [Usage Guide](../../USAGE_en.md) ｜ [Core article](01_core_bytecode.md) ｜ [Build Guide](../../BUILD_en.md)

The [core article](01_core_bytecode.md) covers generating and running intermediate code. This article covers exposing real host capabilities to scripts and how the repository's tools fit in.

---

## 1. Channels between host and script

| Channel | Direction | API | Use |
|---|---|---|---|
| Globals | Host ↔ Script | `SetGlobal` / `GetGlobal` | Inputs, configuration, result hand-back |
| Host functions | Script → Host | `RegisterFunction` | Simple stateless functions / service object calls |
| Host classes/records/enums | Script → Host | `ShimGen` wrapper + `RegisterHostModule` | Expose Pascal class methods and properties |
| Built-in host | Script → Host | Registered automatically by the engine | Basic objects such as `TObject`, `TStringList`, `TStringBuilder` |
| Output | Script → Host | `OnOutput` / `OutputText` | Live logs and complete output after a run |
| Errors | Script → Host | `LastError` / `LastUnitError` | Load, compile and run diagnostics |
| Debugger | Host ↔ Script | `Engine.Debugger` | Breakpoints, stepping, frames, variables (tree-walk backend) |

### Globals

```pascal
Engine.SetGlobal('Seed', 20);       // before Load: queued and applied during Load
if not Engine.Load(Source) then ... // load the script
Engine.SetGlobal('TimeoutMs', 5000); // after Load: written directly to the current global scope

if not Engine.Run('Run') then ...
Result := Engine.GetGlobal('Answer'); // read a value written by the script
```

- `SetGlobal` before `Load` queues the value and applies it when the interpreter is created;
- `SetGlobal` after `Load` writes to the current interpreter's global scope;
- `GetGlobal` returns a `Variant`, or `Null` when the name does not exist;
- Expose only the values you need; do not dump unrestricted host state into globals.

### Host functions

All host functions are object methods with this signature (from `ZS.PascalScript.Native`):

```pascal
TZPSHostCall = function(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue of object;
```

See the complete minimal example in [Core section 3](01_core_bytecode.md#3-complete-host-sample-tested). Core steps:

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

// Register before Load
Engine.RegisterFunction('HostAdd', [zvInteger, zvInteger], zvInteger, Api.Add);
```

- Argument/return kinds: `zvVoid`, `zvInteger`, `zvFloat`, `zvBoolean`, `zvString`, `zvObject`, `zvVariant`;
- Helpers: `ZPSArgInt`, `ZPSArgFloat`, `ZPSArgBool`, `ZPSArgStr`, `ZPSArgObj`; constructors: `ZPSInt`, `ZPSFloat`, `ZPSBool`, `ZPSStr`, `ZPSObj`, `ZPSVariant`, `ZPSVoid`;
- Same-name functions with different arities form an overload set;
- Register before `Load`; `Load` checks that every handler is assigned;
- `AInstance` is used for host class methods; top-level host functions can pass `nil` or ignore it.

---

## 2. Host classes: generating wrappers with ShimGen

For scripts calling host classes, use the bundled **ShimGen** to generate a wrapper instead of hand-writing registration code.

### Workflow

1. Define the class to expose in a host Pascal unit (public members, constructor, methods, properties);
2. Start `ShimGen` (Lazarus or Delphi GUI), select the host source/classes;
3. It generates an ordinary Pascal wrapper unit such as `Z.PascalScript.YourHostWrapper.pas`, containing:
   - a `TGeneratedHost` handler class;
   - `RegisterGeneratedHost(ARegistry: TZPSHostRegistry)`;
   - `ZPSRegisterHostModule(@RegisterGeneratedHost)` in `initialization`;
4. Add the wrapper unit to the host project's `uses` (**it must be compiled into the host**, not loaded as a runtime plugin);
5. Register the module after creating the engine:

```pascal
uses
  ZS.PascalScript.Engine,
  Z.PascalScript.YourHostWrapper;

...

Engine := TZPascalScriptEngine.Create;
// The wrapper unit already registers a global module in initialization.
// Calling this explicitly is clearer; the engine deduplicates by proc address.
Engine.RegisterHostModule(@RegisterGeneratedHost);
```

6. Rebuild the host; scripts can now call `H := TYourHost.Create(...)` and use its public methods/properties.

Complete loop in the repository:

- `ScriptEditor/ZSynEditDemoHost.pas`: host class definition;
- `ScriptEditor/Z.PascalScript.ZSynEditDemoHostWrapper.pas`: ShimGen-generated wrapper;
- `ScriptEditor/README.md`: script example calling the host class;
- `Demo_FPC/_017_PascalScript_Native/`: host native types and calls.

### Boundaries

- Wrappers are ordinary Pascal source and **must be recompiled with the host for each platform**; a Windows-built wrapper cannot be loaded directly on Linux/mobile;
- Only public members are exposed; constructors, class methods and properties get corresponding registrations;
- Generated wrappers set `HostOnlySymbols`, so script symbols are constrained to the registry; do not expect scripts to see all host source symbols directly;
- Define host object ownership clearly: objects created by scripts should be freed by scripts or managed by the host to avoid dangling references;
- For finer control (record methods, class method replacement), `AttachClassMethod` / `AttachRecordMethod` exist, but prefer standard ShimGen wrappers.

---

## 3. Multi-unit scripts and file search

### Search order

The `uses` resolution order in `TZPascalScriptEngine` (per source comments):

1. A unit already cached in the active parse tree;
2. `OnResolveUnit` callback (returning `True` means handled);
3. `UnitAliases` (`Name=FileName`);
4. `UnitSearchPaths` + `UnitExtensions`;
5. When `UnitSearchPaths` is empty, fall back to the current directory.

Default extensions are `.pas` and `.pp`. Script entry files always use `.zps`; if units referenced by `uses` are also `.zps`, explicitly add that extension or use an alias.

```pascal
Engine.AddUnitSearchPath('scripts');             // relative to host working dir; avoid absolute paths
Engine.AddUnitSearchPath('scripts\lib');
Engine.UnitExtensions.Add('.zps');               // if library units are also .zps
Engine.AddUnitAlias('UGenCore', 'UGenCore.pas'); // exact file mapping
Engine.StrictUnitResolution := True;             // any unresolved uses fails Load
if not Engine.Load(Source) then
  WriteLn('unit error: ', Engine.LastUnitError);
```

### Callbacks and generics

- `OnResolveUnit`: custom unit location (e.g. database / virtual file system);
- `OnReadUnitText` / `OnReadUnitStream`: intercept file reading for scripts packaged in resources or encrypted archives;
- Large multi-unit/generic sample: `Demo_Dev/LargePrograms/GenericLab/` (driver `.zps` + `lib/*.pas` library units). The editor and CLI tools expand/preload generics before loading; see `ConfigureUnitPaths`, `ReadUnitText`, `PreloadGenericUnits` in `ScriptEditor/ZSynEditDemoMain.pas`.

> For cross-platform deployment, use relative paths or paths computed by the host from the runtime directory; never write development-machine absolute paths into scripts or code.

---

## 4. Threads and cancellation

One core rule: **one `TZPascalScriptEngine` (and its `TRTInterpreter`, `TZPSVirtualMachine`, `TZPSDebugger`) belongs to one thread; never share it across threads.**

### Simple parallelism: built-in threading facade

`ZS.PascalScript.Thread` provides:

- `TZPSScriptThread`: a worker thread that creates its own engine, loads `Source` and runs `Method`;
- `TZPSParallelRunner`: creates multiple independent script threads and joins them with `WaitAll`.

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

- Each thread has isolated globals and interpreter state;
- Read `OutputText` / `LastError` after the thread finishes (`WaitAll`);
- Suitable for short, waitable batch tasks; it is not a shared thread pool.

### Cancellable long tasks: host-managed worker

For long or potentially looping scripts, do not run on the UI thread:

1. In a worker thread (prefer Z's `TCompute`, see `Demo_FPC/_008_PascalScript_Threading`), create a **dedicated** engine;
2. `Load` / `CompileBytecode` / `Run` inside the worker;
3. To stop, set `Engine.Interpreter.AbortRequested := True` from another thread (the interpreter polls at statement/instruction boundaries);
4. Wait for the worker to finish and collect `OutputText` / `LastError`;
5. Note: `TZPSScriptThread.Terminate` / `TZPSParallelRunner.TerminateAll` only set a thread termination flag and wait; they do not actively abort the interpreter. Use the `AbortRequested` approach to really stop a running script.

### Resource limits

- `Engine.Interpreter.MaxSteps`: triggers a limit after a number of execution steps to stop endless loops (default `0` = unlimited);
- `Engine.Interpreter.MaxCallDepth`: call-depth limit, default `200`;
- Timing: after a successful `Load`, before `Run`, set `Engine.Interpreter.MaxSteps := ...`;
- Tree-walk and VM count differently (one VM statement can be multiple instructions), so calibrate separately for both backends;
- Timeout can also be implemented by a host watchdog thread setting `AbortRequested`, suitable for server/mobile background tasks.

---

## 5. Debugger

`Engine.Debugger` is a lazily created facade (`TZPSDebugger`), mainly for the **tree-walk backend**:

- Breakpoints: `AddBreakpointLine` / `AddBreakpointPos` / `ToggleBreakpointLine` / `ClearBreakpoints`;
- Pause/continue: `WaitForHost := True` with `OnPause`, then `Continue` / `StepInto` / `StepOver` / `StepOut` / `RequestPause`;
- Inspection: `GetCallStack`, `GetLocals`, `GetGlobals`, `GetFields`, `EvaluateText`;
- Important: `Load` rebuilds the interpreter and releases the old debugger; after reload, fetch `Engine.Debugger` again and re-arm breakpoints (handled by `ScriptEditor`);
- Never share one debugger across threads;
- For debugging, keep default `ebTreeWalk`; to inspect intermediate code, use the Dump viewer in `Demo_FPC/_014_PascalScript_Bytecode`.

Full GUI examples: `ScriptEditor/` (Lazarus/SynEdit and Delphi/VCL) and `Demo_FPC/_004_PascalScript_Debugger/`, `_009_PascalScript_Watch/`.

---

## Tools and samples

| Tool/sample | Purpose | Entry |
|---|---|---|
| `ScriptEditor/` | Script IDE: open/save `.zps`, run, stop, breakpoints, stepping, variables, symbol search | `.lpi` / `.dproj`, see `ScriptEditor/README.md` |
| `ScriptCompiler/` | ZScript Editor Tool: embeddable Lazarus+FPC script editor/compiler for host apps (completion, signature help, jump, syntax check, debugging, global search); LCL+SynEdit only, no Delphi version | `.lpi`, see `ScriptCompiler/README.md` |
| `ShimGen/` | Host wrapper generator GUI producing standard Pascal wrappers | `.lpi` / `.dproj`, see `ShimGen/README.md` |
| `Demo_Dev/ToolchainDemo/` | Shared console host built with FPC/Lazarus/Delphi | README and `ToolchainDemo.zps` |
| `Demo_FPC/_006_PascalScript_Backends/` | Both backends: output/timing comparison | Lazarus project |
| `Demo_FPC/_008_PascalScript_Threading/` | `TCompute` worker + `AbortRequested` cancellation | Lazarus project |
| `Demo_FPC/_014_PascalScript_Bytecode/` | Bytecode compile, Dump, backend comparison | Lazarus project |
| `Demo_FPC/_011_PascalScript_Batch/` | Batch script processing sample | Lazarus project |
| `Demo_FPC/_017_PascalScript_Native/` | Host native types/functions/wrapper sample | Lazarus project |
| `Demo_Dev/LanguageGuide/` | 7 language feature scripts | `.zps` files |
| `Scripts/` | 299 `.zps` samples + `cases.txt` | Text scripts |

---

## Security and host boundaries

- Scripts only see the host functions, classes and globals you register; do not expose dangerous objects (arbitrary file deletion, process execution) to untrusted scripts;
- For untrusted scripts: cap `MaxSteps` and `MaxCallDepth`, run in a worker with timeout abort, limit input size, disable or wrap file/network host functions;
- Script `WriteLn` returns through `OnOutput` / `OutputText`; the host owns log redaction and display;
- Do not hand internal host paths or credentials to scripts via globals;
- On mobile/embedded, a bad script must not drag down the main UI or watchdog; isolate with host-level timeouts and error handling.

---

## Next steps

- Platform/CPU compatibility and mobile/IoT notes → [Platform and CPU compatibility](03_platform_and_cpu.md)
- Step-by-step recipes → [Scenario-based guides](04_scenarios.md)
- Back to the core compile pipeline → [Core article](01_core_bytecode.md)