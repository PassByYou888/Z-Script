# Core: Generating Intermediate Code and the Minimal Host

> Language: [中文](../zh/01_core_bytecode.md) ｜ [Usage Guide](../../USAGE_en.md) ｜ [English README](../../README_en.md) ｜ [Build Guide](../../BUILD_en.md)

This is the **core article** of the usage guide. Read just this one and you can build a host program that loads a `.zps` script, generates intermediate code, inspects the code listing, runs it, and collects output.

---

## 1. What "generating intermediate code" means in Z-Script

Z-Script has two execution backends:

1. **Tree-walk backend `ebTreeWalk`** (default): the interpreter walks the script AST directly;
2. **Bytecode backend `ebBytecode`**: first compiles the AST into a stack-style intermediate program `TZPSBytecodeProgram`, then executes it in `TZPSVirtualMachine`.

`CompileBytecode` is the entry point for "generating intermediate code". The core flow has five steps:

```text
CheckSyntax (static check)
    ↓
Load (parse script, resolve uses, build symbols and scopes)
    ↓
CompileBytecode (generate intermediate code BytecodeProgram + VM)
    ↓
BytecodeProgram.Dump / InstructionCount (optional: inspect the intermediate code)
    ↓
Run (execute the entry method, read OutputText / LastError)
```

> Note: `CompileBytecode` produces an **in-memory object**, not a `.exe` and not a saveable `.zbc` file. Its lifetime is bound to the current `TZPascalScriptEngine` instance and the current `Load`; after a new `Load` you must generate it again. See section 5.

---

## 2. Minimal script

File: `hello.zps`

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

- `unit Hello;`: a script is also a Pascal unit;
- `interface` / `implementation`: declare variables, procedures, functions, classes, records, generics, etc.;
- `procedure Run;`: the conventional entry point; the host calls `Engine.Run('Run')`;
- `Run` is optional: the engine also looks for a synthesized top-level main block or `initialization` / `finalization` (see section 4).

---

## 3. Complete host sample (tested)

The console host below demonstrates host globals, a host function, static checking, loading, intermediate-code generation, statistics, execution and result retrieval.

> Build: add the repository's `src` directory to your host project search path with a **relative path** (e.g. `..\Z-Script\src`) and build with Lazarus/FPC or Delphi. This sample was compiled and run with FPC 3.2.2 (`-Mdelphi -Fu..\src`); output was `codes=1 instructions=11`, `answer=41`, `Answer=41`.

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

Output:

```text
codes=1 instructions=11
answer=41
Answer=41
```

---

## 4. What each step does and how failures behave

### CheckSyntax: get the complete error list first

```pascal
if not Engine.CheckSyntax(Source, Report) then
  ...
```

- Uses an independent parser for static checking and **does not touch the currently loaded script**;
- Returns `True` with an empty `Report` on success; on failure returns `False` with line/column details, e.g. `line 7, col 8: expression expected:;`;
- Syntax only — it does not resolve external `uses` files; missing multi-file units are still reported by `Load`;
- Good for pre-save checks in an editor or initial filtering of uploaded scripts.

### Load: parse and build the runtime environment

```pascal
if not Engine.Load(Source) then
  WriteLn(Engine.LastError);
```

- Parses the script, resolves `uses`, symbol tables, host registrations, pending globals;
- **Destructive operation**: runs the old script's `finalization` (if initialized), releases the old VM / intermediate code / interpreter / debugger, then loads the new script;
- After a successful load the old `BytecodeProgram` and `VM` are gone; call `CompileBytecode` again;
- On failure `LastError` explains why; for `uses` failures also check `LastUnitError` and `LastResolvedUnitFile`;
- `StrictUnitResolution` defaults to `False` (tolerates unresolved `uses`); enable it for strict multi-file deployments.

### CompileBytecode: the main step

```pascal
Engine.ExecutionBackend := ebBytecode;
if not Engine.Load(Source) then ...
if not Engine.CompileBytecode then
  WriteLn(Engine.LastError);
```

- Must be called after a successful `Load`; before loading it returns `False` with `LastError = script is not loaded`;
- On success:
  - `Engine.BytecodeProgram` is a `TZPSBytecodeProgram` (with one `TZPSVMCode` per method);
  - `Engine.VM` is a `TZPSVirtualMachine`;
  - on failure `LastError` starts with `bytecode compile failed:`;
- Can be called repeatedly; each call recompiles the current AST and rebuilds the VM;
- **Important**: when `ExecutionBackend = ebBytecode`, calling `Engine.Run` directly also auto-calls `CompileBytecode` if the VM is nil. Production code should still call it **explicitly** as in the sample, so compile failures and runtime failures are separated.

### Inspect intermediate code: Count / InstructionCount / Dump

```pascal
WriteLn('codes=', Engine.BytecodeProgram.Count,
        ' instructions=', Engine.BytecodeProgram.InstructionCount);
WriteLn(Engine.BytecodeProgram.Dump);
```

Example output (excerpt; line positions depend on script layout):

```text
bytecode program codes=1 instructions=11
code Run instructions=11
  0 load  Seed
  1 push.i 21
  2 call  HostAdd/2
  ...
```

Uses:

- **Diagnostics**: confirm the script was actually translated into intermediate code and inspect the opcode stream;
- **Regression**: assert `Count > 0`, `InstructionCount > 0`, or compare Dump before/after changes in CI;
- **Performance analysis**: count compiled instructions per method (`Demo_FPC/_014_PascalScript_Bytecode` is a ready-made graphical inspector).

`Dump` is human-readable text and **cannot** be deserialized back into a `BytecodeProgram`.

### Run: execute the entry point

```pascal
if not Engine.Run('Run') then
  WriteLn(Engine.LastError);
Write(Engine.OutputText);
```

- Default entry name `Run`; if the script has no `Run`, the engine tries the synthetic main block / `initialization` block in order; scripts with only `initialization` / `finalization` also run;
- Within one `Load` lifetime, `initialization` runs at most once and `finalization` runs once on unload/reload;
- Returns `True` only when execution succeeded and `LastError` is empty;
- Output: `Engine.OutputText` collects all `Write/WriteLn`; use `OnOutput` for streaming output:

```pascal
procedure TMyHost.ScriptOutput(Sender: TObject; const S: string);
begin
  // Marshal S to the UI thread before appending to a log control.
end;

Engine.OnOutput := ScriptOutput;
```

> The bytecode backend also uses the interpreter output channel; the callback runs on the executing thread, so never touch UI controls directly inside it.

### Lifecycle: Unload, reload, Execute

```pascal
Engine.Unload;                      // run finalization; release interpreter / VM / intermediate code
Engine.Load(NewSource);             // reload (clears old state again)
Engine.Execute(NewSource, 'Run');   // convenience: Load + Run; does not expose explicit CompileBytecode
```

When you need the explicit `CompileBytecode` result/error, write the five steps above instead of `Execute`.

---

## 5. Real boundaries of intermediate code

This section prevents reading "generate intermediate code" as "generate a portable bytecode file".

| Question | Current fact |
|---|---|
| What is intermediate code? | `TZPSBytecodeProgram`, made of `TZPSVMCode` and `TZPSVMInstruction`; opcodes are fixed Pascal enums such as `vopLoadName`, `vopPushInt`, `vopCallName`, `vopJump` |
| Can it be saved to disk? | **No.** There is no save/load API and no `.zbc`/`.zbin` format |
| Can it be copied across processes/CPUs? | **No.** `TZPSBytecodeProgram` holds pointers into the current parser AST (`Expr`, `Stmt`) and is tied to this engine instance |
| Can `Dump` be reloaded? | **No.** It is only a readable text listing |
| Why generate it at all? | It fixes the script into an explicit instruction stream for validation, statistics and inspection; execution runs those instructions in the VM without needing OS-level executable code generation |
| How to distribute cross-platform? | Ship `.zps` source + a host per platform; the target host loads `.zps` and calls `CompileBytecode` locally |

The bytecode compiler is also a **hybrid execution** strategy: core expressions and control flow become opcodes, while complex statements not converted at compile time emit fallback instructions such as `vopExecStmt` / `vopEvalExpr` and are delegated to the tree-walking interpreter. Therefore:

- Seeing `exec` / `eval` instructions in `Dump` is not necessarily an error;
- Always compare the bytecode backend against tree-walk output; do not assume every script gets a linear speedup;
- The debugger (breakpoints/stepping/variables) currently works around the tree-walk execution path; use default `ebTreeWalk` when debugging.

### Choosing a backend

| Scenario | Recommendation |
|---|---|
| First integration, script calls, debugger needed | Start with default `ebTreeWalk`, the semantic baseline |
| Stable scripts, want to try the stack VM | Set `ExecutionBackend := ebBytecode`, call `CompileBytecode` explicitly, run regression comparisons |
| Need to inspect/count intermediate code | Use `ebBytecode` + `BytecodeProgram.Dump` / `InstructionCount` |
| Need cancellation or loop protection | Both backends support `Engine.Interpreter.AbortRequested := True` and `MaxSteps`, but counting differs — calibrate per backend |

---

## 6. Common errors and troubleshooting

| Symptom | Cause | Fix |
|---|---|---|
| `CompileBytecode` returns `False`, `LastError = script is not loaded` | `Load` not called or failed | Check `Load` result and `LastError` first |
| `Load` returns `False` with `parse failed:` | Syntax error | Run `CheckSyntax` first for the full line/column report |
| `Load` returns `False` with non-empty `LastUnitError` | `uses` could not find a unit | Check `AddUnitSearchPath` / `AddUnitAlias`, or turn off `StrictUnitResolution` while diagnosing |
| `BytecodeProgram = nil` after reloading | `Load` rebuilt engine state | Call `CompileBytecode` again |
| `Run` fails with empty `LastError` | No runnable entry point or empty result | Ensure the script has `Run` / top-level statements / `initialization`, then check `LastError` |
| Tree-walk and bytecode outputs differ | Bytecode is a hybrid path; some semantics differ | Treat tree-walk as baseline, reduce the script, report the issue; compare in CI before production |
| Random crashes/state bleed across threads | Sharing one `TZPascalScriptEngine` across threads | Create one independent engine per thread; see [Host integration and tools](02_host_integration.md) |

---

## 7. Next steps

- Host functions/classes, multi-unit scripts, threads and debugger → [Host integration and tools](02_host_integration.md)
- Linux / Windows / mobile / IoT / CPU compatibility boundaries → [Platform and CPU compatibility](03_platform_and_cpu.md)
- Step-by-step recipes → [Scenario-based guides](04_scenarios.md)
- Build bundled tools and demos → [Build Guide](../../BUILD_en.md)