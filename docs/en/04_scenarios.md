# Scenario-Based Guides

> Language: [中文](../zh/04_scenarios.md) ｜ [Usage Guide](../../USAGE_en.md) ｜ [Core article](01_core_bytecode.md) ｜ [Platform and CPU compatibility](03_platform_and_cpu.md)

This article skips theory and gives steps for "what you want to do". Every scenario follows the same structure: **When to use → Steps → Key APIs/code → Acceptance → Boundaries**.

> Common prerequisites: the host project adds `src` with a relative path; script entry files use `.zps`; long tasks run on worker threads; one engine instance per thread.

## Scenario index

1. [Desktop tools / IDE](#scenario-1-desktop-tools-ide)
2. [Server / CLI / background service](#scenario-2-server-cli-background-service)
3. [Mobile apps (Android / iOS)](#scenario-3-mobile-apps-android-ios)
4. [IoT / embedded devices](#scenario-4-iot-embedded-devices)
5. [Cross-platform / multi-CPU distribution](#scenario-5-cross-platform-multi-cpu-distribution)
6. [Script author and automated regression](#scenario-6-script-author-and-automated-regression)
7. [Debugging and troubleshooting](#scenario-7-debugging-and-troubleshooting)
8. [Host extension (ShimGen wrapper integration)](#scenario-8-host-extension-shimgen-wrapper-integration)

---

## Scenario 1: Desktop tools / IDE

**When to use**: Windows / Linux / macOS desktop apps, internal tools, editor plugins where users edit and run `.zps` scripts.

### Steps

1. Add `ZS.Core`, `ZS.PascalScript.Engine` to the host; add `ZS.PascalScript.Bytecode`, `ZS.PascalScript.Native` when inspecting intermediate code;
2. Keep script text in `TStringList` / Memo / SynEdit;
3. On "Run":
   - Call `CheckSyntax(Source, Report)` on the UI thread first; highlight errors without starting a worker;
   - In a worker thread create a **dedicated** `TZPascalScriptEngine`;
   - `Load` → `CompileBytecode` when needed → `Run('Run')`;
   - Collect output via `OnOutput`; marshal `OutputText` / `LastError` / globals back to the UI thread;
4. To expose host classes: generate a wrapper with `ShimGen`, add it to the host `uses`, and call `Engine.RegisterHostModule(@RegisterGeneratedHost)`;
5. For debugging/breakpoints use default `ebTreeWalk` + `Engine.Debugger` (see `ScriptEditor/`); for optimization/Dump inspection use `ebBytecode` + `BytecodeProgram.Dump`;
6. For a "Stop" button, keep a pointer to the worker's engine and set `Engine.Interpreter.AbortRequested := True`; wait for the worker to exit.

### Reference skeleton

```pascal
// Inside a worker (e.g. TCompute; do not Run long scripts on the UI thread)
FEngine := TZPascalScriptEngine.Create;
try
  FEngine.OnOutput := @ScriptOutput;          // callback only posts messages; no UI control access
  FEngine.SetGlobal('ScriptFile', FileName); // if needed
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

### Acceptance

- Syntax errors only appear in the report; no crash, no stale output from the old script;
- Repeated Run/Stop does not freeze the UI;
- After reloading a script, old debugger breakpoints do not leak into the new script (handled by `ScriptEditor`).

### Boundaries

- Desktop GUI libraries (LCL/VCL) stay in the host/tool layer; do not bring GUI dependencies into mobile/embedded hosts;
- The debugger is based on the tree-walk backend; use bytecode for execution and Dump inspection.

---

## Scenario 2: Server / CLI / background service

**When to use**: Linux/Windows server task execution, rule scripts, batch syntax/precompile checks, CLI tools.

### Steps

1. Load engine units at service startup; prepare a script directory (relative to executable or configured directory);
2. Create one engine per task (or per worker thread) — **never share an engine across threads**;
3. For each `.zps`:
   - `CheckSyntax(Source, Report)` — filter syntax errors quickly;
   - `Load(Source)` — resolve `uses`; set `AddUnitSearchPath` and enable `StrictUnitResolution` for multi-unit cases;
   - `CompileBytecode` — **the core step**: generate intermediate code and verify it compiles;
   - `Run('Run')` if execution is needed;
4. For parallel batches use `TZPSParallelRunner` (independent thread + independent engine per task), or create an engine inside an existing `TCompute` worker pool;
5. Set limits for untrusted scripts: `Engine.Interpreter.MaxSteps`, `MaxCallDepth`, plus a timeout watchdog setting `AbortRequested`;
6. Record results: syntax report, `LastError`, `BytecodeProgram.Count` / `InstructionCount`, output logs;
7. On shutdown/config reload, `Unload` / free engines consistently.

### Batch compile-check example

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

### Acceptance

- Syntax errors in 200+ sample scripts are reported by `CheckSyntax` (the repo's `Scripts/cases.txt` provides a regression baseline);
- Failures clearly distinguish `Load` failure, `bytecode compile failed:`, and `Run` failure;
- Concurrent execution keeps globals, output and errors isolated per task;
- Timed-out tasks stop via `AbortRequested` without permanently occupying workers.

### Boundaries

- **No on-disk bytecode cache**: a server cannot store `BytecodeProgram` and load it next startup; after a process restart or script change, `Load` + `CompileBytecode` from `.zps` again (you may cache source text or a loaded engine instance);
- Do not share one engine across threads/requests running concurrently;
- When offering script execution to others, enforce sandboxing/permissions and resource limits; never expose dangerous host functions.

---

## Scenario 3: Mobile apps (Android / iOS)

**When to use**: Embedding the engine in mobile apps for business rules, configurable flows or plug-in logic.

### Steps

1. Create the app host with the target toolchain (Delphi mobile target or FPC mobile target), adding `src` with a relative path;
2. Bundle `.zps` scripts (and library units referenced by `uses`) as app resources/downloaded text; no development-machine absolute paths;
3. At app startup or first use:
   - Create the engine in a background thread/task;
   - Read script text from resource/local storage;
   - `CheckSyntax` → `Load` → `CompileBytecode` → `Run`;
   - Expose current platform capabilities (location, files, network, notifications) via host functions/wrappers;
4. Keep UI interaction on the main thread; post script results back via message queue/callback;
5. On page exit/backgrounding, cancel long scripts if required (`AbortRequested`) and release the engine.

### Acceptance

- Minimum script runs on real device/simulator (`Scripts/01_hello.zps`) and produces output;
- Host-class wrapper builds for the mobile target and completes a method/property call;
- Long scripts do not block the UI and can be cancelled; memory peak is acceptable;
- App review policy allows the chosen script distribution/update method.

### Boundaries

- **This repo has no mobile project or test record**: `ZS.Define.inc` has Android/iOS conditional branches and the core has no GUI dependency, but real-device validation against the [porting checklist](03_platform_and_cpu.md#6-porting-new-platform-validation-checklist) is required;
- Do not ship `ScriptEditor` / `ShimGen` GUI / LCL/VCL on mobile;
- No on-disk bytecode format: distribute `.zps` source in the app and generate intermediate code on device;
- iOS cannot execute dynamically generated machine code; this engine is an interpreter/VM, but downloading scripts/dynamic logic must still comply with store policy;
- Limit script count/size and watch the full `src` Z base library footprint/memory; trim macros and units if necessary.

---

## Scenario 4: IoT / embedded devices

**When to use**: gateways, industrial controllers, screen/non-screen terminals, RTOS or bare-metal environments using `.zps` for device logic, acquisition rules and simple automation.

### Steps

1. Assess target: Pascal compiler availability, RAM/ROM, whether a file system/threads exist;
2. Trim `src` and `ZS.Define.inc` macros to what the host actually needs (e.g. disable unneeded font/dataset/network/database support); bring up a minimal host first;
3. The host reads scripts into a string (Flash constants, read-only memory, communication buffers; no file system required);
4. Expose a small set of device functions via `RegisterFunction` (GPIO, sensors, communication, logs); do not expose dangerous full host objects;
5. In the main loop or single task run `CheckSyntax` → `Load` → `CompileBytecode` → `Run`; do not share engines/globals across scripts;
6. Use `MaxSteps`, `MaxCallDepth` and a watchdog to bound execution; without `AbortRequested` thread support keep scripts small and step-bounded;
7. On firmware upgrade validate both `.zps` and the trimmed engine together.

### Acceptance

- Minimum script outputs correctly on the target board;
- Control flow / arrays / exceptions produce the same output as desktop;
- Long-running/looping scripts are bounded by step limits or watchdog;
- RAM/ROM fits the device budget;
- After power loss/reboot the script source is stable with no absolute path dependency.

### Boundaries

- **This repo has no embedded project or test record**; `src` is the full Z base library, not a bare-metal minimal kernel — trimming and porting is real work;
- No on-disk bytecode format: store scripts as `.zps` source/text on device and generate intermediate code locally at startup/update;
- Base library features such as threads/files/time may be incomplete on bare-metal/RTOS; implement or avoid accordingly;
- No GUI or editor: embed only the core engine on device.

---

## Scenario 5: Cross-platform / multi-CPU distribution

**When to use**: one script set shipping to Windows, Linux, macOS, Android, iOS, ARM devices and other targets.

### Recommended pipeline

```text
Version-controlled inputs:
  engine source (pinned tag/commit)
  scripts (.zps + library units referenced by uses)
  host source + wrappers
  platform adaptation layer (host functions, paths, UI/service entry)

For each target (OS + CPU + compiler):
  build host  →  run porting checklist  →  publish artifacts
```

### Steps

1. Separate "platform-neutral business scripts" from "platform-specific host functions/wrappers";
2. Pin engine and script versions (record commit/tag in release packages);
3. Build the host for each target with FPC/Delphi (relative paths; do not leak development-machine absolute paths from `.dproj`/`.lpi`);
4. Run the [porting checklist](03_platform_and_cpu.md#6-porting-new-platform-validation-checklist) on every target: minimal script, basic language, backend comparison, intermediate-code stats, host function/wrapper, threading/cancellation, resource limits;
5. Release scripts and host together: scripts should not depend on host symbols that exist on only one target unless all targets provide the same implementation;
6. Record passed and untested items per target before claiming support.

### Acceptance

- The same script set produces consistent output on all targets (with agreed text/encoding conventions);
- Missing host functions fail with clear errors during `Load`/`Run` rather than silently returning empty values;
- No copying host binaries or `BytecodeProgram` across targets.

### Boundaries

- Again: **what ships is `.zps` source + a host per platform**, not a copyable bytecode file;
- CPU architecture coverage depends on the target Pascal compiler and Z base library; this repo's full verification is x86_64 (Windows/Linux);
- Handle integer width / floating point / endianness differences in host data protocols explicitly; the engine has conditional compilation for endianness/bitness, but application I/O must be verified.

---

## Scenario 6: Script author and automated regression

**When to use**: writing `.zps` scripts, maintaining the script library, running syntax and dual-backend regression.

### Steps

1. Create a `.zps` file using the standard Pascal unit structure with `procedure Run;`;
2. Start with the 7 topics in `Demo_Dev/LanguageGuide/`, then the 299 samples and `cases.txt` in `Scripts/`;
3. Run locally with the editor (`ScriptEditor/`) or a CLI host:
   - call `CheckSyntax` first for line/column errors;
   - make it pass with `ebTreeWalk`, then compare output with `ebBytecode`;
   - inspect intermediate code with `Demo_FPC/_014_PascalScript_Bytecode/`;
4. Regression:
   - record expected output per script (see `Scripts/cases.txt` format `name<TAB>output<TAB>expected`);
   - in CI/batch, run `CheckSyntax` → `Load` → `CompileBytecode` → `Run` for each script;
   - compare tree-walk and bytecode output for key scripts at minimum; if they differ, use tree-walk as baseline to isolate;
5. Use only agreed host interfaces; avoid depending on platform-specific globals/functions.

### Acceptance

- All `.zps` scripts pass `CheckSyntax`;
- Tree-walk and bytecode produce identical output on the target set or have documented known differences;
- Multi-unit scripts (such as `GenericLab`) pass `Load`;
- Regression failures identify script name, line/column or `LastError`.

### Boundaries

- Script suffix is uniformly `.zps`; do not use old `.script`;
- Units referenced by `uses` default to `.pas`/`.pp`; if library units are `.zps`, the host must call `UnitExtensions.Add('.zps')` or use aliases;
- The bytecode backend is hybrid; complex statements may not have dedicated VM instructions — compare both backends for semantics you care about.

---

## Scenario 7: Debugging and troubleshooting

**When to use**: wrong script results, load failures, backend mismatch, performance/hang issues.

### Investigation order

1. **Syntax**: `Engine.CheckSyntax(Source, Report)` — read the line/column report;
2. **Load/units**: check `Load` result, `Engine.LastError`, `Engine.LastUnitError`, `Engine.LastResolvedUnitFile`; temporarily set `StrictUnitResolution := True` to locate missing units;
3. **Intermediate code**: confirm `ExecutionBackend := ebBytecode` and `CompileBytecode`; check `Engine.BytecodeProgram` is non-nil, `Count` / `InstructionCount`, print `Dump` (see `Demo_FPC/_014_PascalScript_Bytecode/`);
4. **Run**:
   - if `Engine.Run` returns `False`, inspect `Engine.LastError`;
   - check `Engine.OutputText` / `OnOutput` ordering;
   - use `GetGlobal` to inspect values written by the script;
5. **Semantic differences**: run the same script on `ebTreeWalk` and `ebBytecode`, compare output and checksum (see `Demo_FPC/_006_PascalScript_Backends/`);
6. **Hangs/slow scripts**:
   - check whether it runs on the UI main thread;
   - set `Engine.Interpreter.MaxSteps` / `MaxCallDepth`, or use a watchdog to set `AbortRequested`;
   - use instruction/statement counts to distinguish an infinite loop from a blocking host function;
7. **Debugger**:
   - switch back to `ebTreeWalk`;
   - set breakpoints/step/inspect frames via `Engine.Debugger`, or use `ScriptEditor/`;
   - after each `Load`, fetch `Engine.Debugger` again and re-arm breakpoints.

### Quick checklist

| Symptom | Check first |
|---|---|
| `Load` fails | Does `LastError` contain `parse failed:`? Does `LastUnitError` name a missing unit? |
| `CompileBytecode` fails | Was `Load` successful? Is `LastError` `script is not loaded` / `bytecode compile failed:`? |
| `Run` returns `False` | `LastError`; does the entry method exist; correct backend selected? |
| Output empty | Did the script call `Write/WriteLn`; is `OutputText`/`OnOutput` wired? |
| Backends disagree | Host arrays `var/out` or other edge cases; record with tree-walk baseline |
| Thread crash/bleed | Is an engine/interpreter/debugger shared across threads? |
| Mobile/IoT crash | Long script on UI thread, memory/stack limits, target porting validation completed? |

### Boundaries

- Intermediate-code Dump is a diagnostic tool only; it cannot be reloaded;
- The debugger must not be shared across threads, and full stepping should not be expected on the bytecode backend;
- For unexplained semantic differences, keep a minimal repro script and both backend outputs and report the issue.

---

## Scenario 8: Host extension (ShimGen wrapper integration)

**When to use**: scripts need to call existing Pascal classes (business services, device interfaces, editor host classes).

### Steps

1. Define the class to expose in a host unit with clear public methods/properties;
2. Open `ShimGen` (or call the `ZS.PascalScript.ShimGenCodeTool` / `WrapperGen` code API) to generate a wrapper;
3. Add the generated wrapper unit to the host project's `uses`;
4. Register in the host:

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

5. If only a target platform calls a host class, ensure that platform's host also compiles the same wrapper; do not copy a desktop wrapper file as a runtime plug-in to mobile/IoT;
6. Run script-call regression per [Scenario 6](#scenario-6-script-author-and-automated-regression) and validate the wrapper on target with the [porting checklist](03_platform_and_cpu.md#6-porting-new-platform-validation-checklist).

### Acceptance

- Scripts can `Create` the host class, call public methods and read/write properties;
- After script `Free`, the host has no leaks/dangling references;
- Target builds pass regression;
- Unexposed internal members are invisible to scripts.

### Boundaries

- Wrappers are statically compiled Pascal units; no runtime dynamic loading/hot plug-in (host must be rebuilt);
- Only public members are exposed; constructors/class methods/properties are registered by the generator;
- Host object lifetime and thread affinity belong to the host: do not let a script worker thread directly operate on UI-thread objects.

---

## Next steps

- Back to the core flow → [Core article](01_core_bytecode.md)
- Host/thread/tool details → [Host integration and tools](02_host_integration.md)
- Platform/CPU limits and porting checklist → [Platform and CPU compatibility](03_platform_and_cpu.md)
- Build repository tools → [Build Guide](../../BUILD_en.md)