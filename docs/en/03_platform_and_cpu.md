# Platform and CPU Compatibility

> Language: [中文](../zh/03_platform_and_cpu.md) ｜ [Usage Guide](../../USAGE_en.md) ｜ [Core article](01_core_bytecode.md) ｜ [Scenario guides](04_scenarios.md)

This article answers three questions:

1. Why can Z-Script run on desktop, server, mobile, IoT and different CPUs?
2. Which platforms have actually been verified in this repository?
3. When shipping cross-platform, what can be copied and what must be generated/rebuilt on the target?

---

## 1. Conclusions first

| Layer | Cross-platform / cross-CPU? | Notes |
|---|---|---|
| `.zps` script source | **Yes** | Plain-text Pascal, no x86/ARM machine code, no absolute paths; the same script can be used by hosts on different platforms |
| Engine source `src/` | **Yes (source-level)** | Pure Object Pascal + Z base library, dual-compiled by FPC and Delphi; core has no LCL/VCL dependency and emits no machine code |
| Intermediate code `TZPSBytecodeProgram` | **In-process, bound to this load** | Fixed opcodes, no machine code; **no disk format**, cannot be copied across processes/platforms |
| Host program | **No, must be built per target** | Console exe, service, mobile app and firmware are compiled by FPC/Delphi for the target OS + CPU |
| Host wrappers (ShimGen output) | **Portable source, must be rebuilt** | Wrappers are Pascal units compiled into the host; no runtime cross-platform loading |
| GUI tools (`ScriptEditor` / `ShimGen` GUI) | Desktop tools | Depend on LCL/VCL and stay outside the core engine; mobile/IoT usually does not ship them |

In one sentence: **write the script once; on each target, build a host from the same engine source, generate intermediate code locally and run it.** It is not "one exe or one bytecode file copied to every device".

---

## 2. Why the architecture is portable across platforms and CPUs

### 2.1 The engine generates no target machine code

- Z-Script is an interpreter + stack VM: AST/bytecode are runtime data; there is **no JIT** and no compilation of scripts to native executables;
- Bytecode opcodes are stable Pascal enums (`vopPushInt`, `vopLoadName`, `vopCallName`, `vopJump`, etc.), containing no x86/ARM instructions and therefore independent of the CPU instruction set;
- The target platform only compiles your **host program** to native code; the engine provides script semantics.

### 2.2 Source depends only on the Pascal RTL and the Z base library

- `src/ZS.PascalScript.*` uses only portable units: `SysUtils`, `Classes`, `Variants`, `ZS.Core`, `ZS.PascalStrings`, etc.;
- The host ABI layer `ZS.PascalScript.Native` explicitly has *no OS-specific code*, using records, enums, `Variant` and the host RTTI `TObject`;
- `ZS.Define.inc` already has conditional branches for FPC / Delphi and Windows / Linux / OSX / Android / iOS, plus `LITTLE_ENDIAN` / `BIG_ENDIAN` flags and `CPUARM` / `CPU64BITS` handling;
- The core engine does not depend on LCL, VCL, SynEdit or FireMonkey; GUI/editor tools are separate and need not enter mobile/embedded hosts;
- Unit search and project configuration use relative paths and do not assume a development-machine drive or directory.

### 2.3 The host provides platform capabilities

Scripts do not call OS APIs directly. Files, network, serial ports, GPIO, databases, UI and timers are provided by the host via:

- `RegisterFunction`: host functions;
- `ShimGen` wrappers + `RegisterHostModule`: host classes/objects;
- `SetGlobal` / `GetGlobal`: configuration and results;
- `OnOutput`: logs/output;
- Host-owned threads and timeouts.

The same business script can therefore be reused across hosts on different platforms as long as the host exposes the same function/class interface.

---

## 3. Verified scope vs source-portable scope

| Target | Verification status | Basis / notes |
|---|---|---|
| **Windows x64** | **Verified** | FPC 3.2.2 / Lazarus 4.8 and Delphi 13 (compiler 37.0) build all tools and demos; host sample, bytecode generation and execution tested |
| **Linux x86_64** | **Verified (CLI/engine)** | Knowledge-base "Linux full test record": FPC 3.2.2 built 8 CLI artifacts; 215 official corpus + 26 extra cases passed; 7 large scripts, ShimGen, HostDemo and bytecode backend smoke passed; GUI not built in the no-LCL environment |
| **macOS** | Conditional branches exist, **not tested in this repo** | `ZS.Define.inc` has an OSX branch; validate on macOS with the checklist before release |
| **Android / iOS mobile** | Architecturally portable, **not tested in this repo** | `ZS.Define.inc` has Android/iOS defines; core has no GUI dependency; build the host app with Delphi or FPC mobile targets and validate threading/memory/storage/store compliance |
| **IoT / embedded** | Architecturally portable, **not tested in this repo** | Depends on the target Pascal compiler, RTOS/bare-metal runtime and trimmed Z base library; evaluate RAM/ROM and disable unneeded macros/features (see section 5) |
| **CPU architectures** | Depends on FPC / Delphi target and Z base library buildability | Engine has no hard-coded x86/ARM instructions; x86/x64/ARM/ARM64 etc. depend on the target compiler; **this repo's full verification is x86_64**; validate other CPUs with the checklist |

> Do not treat "source-level portable" as "verified on the target device". Before claiming a platform is supported, run the checklist in section 6 on the target and keep the record.

---

## 4. The right way to distribute cross-platform

### 4.1 What to ship

```text
Same version tag (record engine commit or version)
├── Scripts: *.zps (and library units referenced by uses, e.g. lib/*.pas)
├── Host source + wrappers to compile (wrapper .pas)
└── Build separately per target:
     ├── Windows x64  → host_win64.exe
     ├── Linux x86_64 → host_linux64
     ├── Android      → App / shared library (produced by target toolchain)
     └── IoT/embedded → firmware (produced by target toolchain)
```

### 4.2 Runtime flow on the target

1. The host obtains `.zps` text (bundled app resource, file, network/firmware buffer);
2. Create `TZPascalScriptEngine`;
3. Register target-appropriate host functions/wrappers, set globals and resource limits;
4. `Load(Source)` → `CompileBytecode` → `Run('Run')`;
5. Read `OutputText` / `GetGlobal`, handle `LastError`.

**Do not try to "load a bytecode file generated on Windows" on the target** — no such file format exists in the current version.

### 4.3 What not to ship / assume

- Do not ship `TZPSBytecodeProgram` or `Dump` text as an executable artifact;
- Do not copy host `.exe`/`.dll` across platforms;
- Do not ship development-machine absolute paths or absolute paths from `.dproj`/`.lpi` files;
- Do not make mobile/embedded hosts depend on `ScriptEditor`, `ShimGen` GUI, LCL/VCL;
- Do not hard-code drive letters or `\` paths in scripts; delegate file access to host functions.

---

## 5. Practical notes for mobile and IoT

### 5.1 Mobile (Android / iOS)

- The core engine can be compiled into the app; scripts load from app resources or downloaded text;
- **Do not run long scripts on the main UI thread**: use a background thread/task, one engine per thread, with timeout abort when needed (see [Host integration and tools](02_host_integration.md#4-threads-and-cancellation));
- iOS does not allow dynamically generated executable machine code. Z-Script is an interpreter/VM and writes no executable memory, but downloading scripts / hot updates must still comply with store policy;
- Wrappers must be compiled into the app; do not download `.pas` at runtime and link dynamically;
- Memory is tighter on mobile: cap script size, `MaxSteps`, `MaxCallDepth`, and watch the Z base library footprint (`src` includes the full Z base library and default macros such as font/dataset definitions; trim in `ZS.Define.inc` when needed and validate on device).

### 5.2 IoT / embedded

- First confirm the target compiler, runtime and memory budget: the core engine is pure Pascal, but `src` packs the full Z base library (`Z.Core`, ZDB, compression, etc.) — **not a bare-metal minimal kernel**. Embedded ports need trimming of unused base units/macros and real RAM/ROM measurement;
- No file system is required: put `.zps` in Flash/read-only memory or a network buffer, read it into a string and pass to `Load`;
- No GUI/editor/ShimGen needed;
- Expose a small set of host functions for device capabilities (GPIO, sensors, communication); do not expose dangerous interfaces to untrusted scripts;
- Use `MaxSteps`, `MaxCallDepth`, watchdog / `AbortRequested` to prevent script hangs;
- For single-threaded/no-RTOS/RTOS targets, check whether `TCompute`, threads and synchronization primitives are available; bare-metal targets without thread support should run only single-threaded, short scripts;
- This repo has no embedded project or test record; validate on target with section 6.

---

## 6. Porting / new-platform validation checklist

Before claiming support for a target (macOS, Android, iOS, ARM Linux, embedded, etc.), verify and record each item:

1. **Build the host**: target compiler builds `src` + your host project (relative paths, no global library path dependency);
2. **Minimal script**: run `Scripts/01_hello.zps` (or a minimal embedded script), output `Hello, PascalScript`;
3. **Basic language**: run `Scripts/02_basics.zps`, `Scripts/ab07_loop_flow.zps`, check output;
4. **Backend comparison**: run the same script with `ebTreeWalk` and `ebBytecode`; outputs match; record `BytecodeProgram.Count` / `InstructionCount`;
5. **Intermediate code**: `CompileBytecode` returns `True` and `Dump` is non-empty; after reload, `CompileBytecode` succeeds again;
6. **Host function/global**: `SetGlobal`/`GetGlobal` and one custom host function round-trip correctly;
7. **Host wrapper** (if used): ShimGen-generated wrapper builds on the target and completes one method/property call;
8. **Errors**: syntax errors produce line/column reports from `CheckSyntax`; runtime errors surface via `LastError`;
9. **Threads and cancellation**: a worker runs a long script without freezing the UI; `AbortRequested` stops it within the expected time;
10. **Resources**: `MaxSteps` / `MaxCallDepth` take effect; long scripts under `Demo_Dev/LargePrograms/` use acceptable memory/time;
11. **Files and encoding**: script loading uses host-provided relative paths/resources; source and output encoding are consistent (decided by host);
12. **Record**: target OS/CPU, compiler version, engine version, passed items and known gaps in release notes.

---

## 7. Known gaps (state them honestly)

1. **No on-disk bytecode serialization format**: `TZPSBytecodeProgram` is an in-memory object holding AST pointers; `Dump` text cannot be loaded. If "compile once, run anywhere" `.zbc` files are needed later, the engine needs a versioned, endian-aware, checksummed serialization layer with host-dependency metadata — **not implemented today**.
2. **Mobile / IoT / macOS / non-x86_64 CPUs are not fully tested in this repo**: source has conditional branches and portable design, but each target must be validated with section 6 before release.
3. **Semantic differences between the two backends**: tree-walk is the baseline; bytecode is a hybrid path (complex statements fall back). Array/host `var/out` write-back and other edge cases need backend comparison.
4. **Z base library size**: `src` is not a minimal embedded runtime; mobile/embedded must evaluate or trim it.
5. **Host interfaces are per-platform**: desktop host file/GUI/network functions do not automatically exist on mobile/embedded hosts; to reuse scripts across platforms, each host must provide the same host function/wrapper interface.

---

## Next steps

- Concrete recipes → [Scenario-based guides](04_scenarios.md)
- Host integration details (wrappers, threads, debugger) → [Host integration and tools](02_host_integration.md)
- Back to the core compile flow → [Core article](01_core_bytecode.md)