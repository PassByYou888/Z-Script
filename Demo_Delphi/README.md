# PascalScript_Demo

GUI demos for the Z PascalScript engine (`<core-lib>\ScriptEngine`). The layout follows the
same conventions as `<demos>\ZAI_Demo`: one folder per demo, one `.dpr` + `.dproj` +
`_Frm.dfm` + `_Frm.pas` set per demo, all executables landing in `..\Binary`, all
intermediate files landing in `..\Temp`.

## Conventions used by every demo

- Folder: `_NNN_PascalScript_<Topic>`; every source file carries the `_NNN_` prefix so a
  file copied elsewhere still says which demo it belongs to.
- Form class: `T_NNN_PascalScript_<Topic>_Form`; the global instance has the same name in
  lower case. The UI lives in the `.dfm` only - no control is created in code.
- `.dproj`: `FrameworkType=VCL`, `DCC_DcuOutput=..\Temp\dcu\$(Platform)\$(Config)`,
  `DCC_ExeOutput=..\Binary`. No search paths are stored in the project file; the library
  roots are set once in the IDE options (`<core-lib>` and `<core-lib>\ScriptEngine` plus `<core-lib>\ObjectData`).
- Files read at start-up and written at exit stay next to the executable and are named
  `<exe name>_<purpose>.<ext>`, e.g. `_007_PascalScript_Library_cases.json`,
  `_008_PascalScript_Threading_run.log`, `_001_PascalScript_Hello_screen.png`. No demo
  contains an absolute path, so an `exe` plus its data file can be copied anywhere.
- Text is ASCII only, comments and status output are English, line endings are CRLF.
- Every form has `-autotest`: it runs the demo, checks the layout, writes the run log and
  a screenshot, then closes itself. Use it for unattended regression runs.

## Build

Open `PascalScript_Demo.groupproj` in the IDE and build the group, or from a command
prompt started with `rsvars.bat`:

```
msbuild PascalScript_Demo.groupproj /t:Build /p:Config=Release /p:Platform=Win64
```

A single demo builds the same way by naming its `.dproj`. When the command line has no
IDE global search path available, add it explicitly:

```
msbuild _00N_PascalScript_<Topic>\_00N_PascalScript_<Topic>.dproj /t:Build /p:Config=Release /p:Platform=Win64 /p:DCC_UnitSearchPath="<core-lib>\;<core-lib>\ScriptEngine;<core-lib>\ObjectData"
```

Run a demo unattended:

```
Binary\_00N_PascalScript_<Topic>.exe -autotest
```

## Demo list

| # | Folder | Shows |
|---|--------|-------|
| 001 | `_001_PascalScript_Hello` | Smallest possible host: load a script, run `Run`, collect `OnOutput`. |
| 002 | `_002_PascalScript_Editor` | Editable script with `CheckSyntax` before running, error text in the status bar. |
| 003 | `_003_PascalScript_HostBridge` | Host object exported to script through a hand-written wrapper unit and `Register_Calc_Host`. |
| 004 | `_004_PascalScript_Debugger` | Line breakpoints, single step, locals and call stack, driven from the GUI while the script runs in a `TCompute` worker. |
| 005 | `_005_PascalScript_Units` | Multiple script units resolved by `UnitAliases` with `StrictUnitResolution`; unit files are generated on first run. |
| 006 | `_006_PascalScript_Backends` | Same algorithm on the tree-walking interpreter and on the bytecode VM, timed with `TStopwatch`. |
| 007 | `_007_PascalScript_Library` | Data-driven test runner: cases from JSON (built from the engine's own `Scripts` folder) executed one by one. |
| 008 | `_008_PascalScript_Threading` | Long-running script inside `TCompute`, progress streamed to the UI, cooperative cancel through `Interpreter.AbortRequested`. |
| 009 | `_009_PascalScript_Watch` | Pause on a breakpoint, evaluate expressions with `EvaluateText`, rewrite a local with `SetVariableExpression`, then continue and watch the changed value reach the output. |
| 010 | `_010_PascalScript_Symbols` | Browse the `TZPSymbolDatabase` the engine builds at load time: units, unit graph, declaration tree, symbol details, and a name filter. |
| 011 | `_011_PascalScript_Batch` | Audit a corpus of 215 real scripts: every one is syntax-checked and run in its own engine, then listed with pass/fail, milliseconds and the error message. |
| 012 | `_012_PascalScript_Syntax` | Live syntax bench: type and the buffer is checked after 400 ms idle, issues land in a grid with line/column, a double click jumps the caret, and a clean buffer can be run. |
| 013 | `_013_PascalScript_UnitStore` | Units served entirely from host memory: `OnResolveUnit` maps a name to `mem://Name`, `OnReadUnitText` hands over the source, and no unit file exists on disk. Also shows what `StrictUnitResolution` reports for an unknown unit. |
| 014 | `_014_PascalScript_Bytecode` | Bytecode inspector: `CompileBytecode`, one code block per method with its instruction dump and opcode names, plus a tree-walk vs VM comparison where both outputs must match and `VM.ExecutedInstructions` is reported. |
| 015 | `_015_PascalScript_UnitGraph` | Dependency graph straight out of `TZPSymbolDatabase`: nested uses tree from the entry unit, an edge table with in/out degree, and a two-colour depth-first cycle check. |
| 016 | `_016_PascalScript_OneLiner` | One-line console in both situations a host needs: with no engine running the line is wrapped into a throwaway unit and executed on a fresh engine; with the session parked on a breakpoint the same line runs inside the paused instance, so `x := x + 10` changes the live local and `x * 2` returns the new value. |
| 017 | `_017_PascalScript_Native` | Native bridge: `RegisterFunction` with tagged value kinds, marshalling through `ZPSValue` / `ZPSArg*`, `SetGlobal` for values the script reads. The script calls the host functions without declaring them, because an unresolved call name is forwarded to the registry. |
| 018 | `_018_PascalScript_HotReload` | Hot reload: the script lives in a file next to the exe, a timer notices the new timestamp and reruns it in a brand new engine, and every revision is listed with bytes, milliseconds and verdict. Each reload starts from a clean engine, so a broken revision cannot poison the next one. |

## Engine behaviour worth knowing (found while writing these demos)

1. `TZPascalScriptEngine.Debugger` is created in the `dsFinished` state. Calling `StepInto`
   before `Run` is silently lost, because the first `deFrameEnter` resets the step mode.
   Call `ClearFinished` first, then `StepInto`, then `Run`.
2. `TCompute.RunM` delivers `OnDone` (and `PostM*`) through Z's synchronisation queue. A
   GUI thread that only calls `TCompute.ProgressPost` never executes `OnDone`; it has to
   pump `CheckThreadSync` (or `Check_System_Thread_Synchronize`) periodically.
3. Cancelling a run (`Interpreter.AbortRequested := True`) makes `Run` return either `True`
   or `False` depending on where the abort lands, and never fills `LastError`. Hosts must
   track their own "cancel requested" flag instead of trusting the return value.
4. `UnitAliases` values are expanded with `ExpandFileName`, so alias targets are resolved
   against the current directory - which is exactly what makes the demos portable.
5. `engine.OnOutput` takes a method pointer, not an anonymous method; every `WriteLn` from
   the script already carries `#13#10`, so output must be appended verbatim.
6. `Interpreter.MaxSteps` is the only guard against a runaway script: it is `0` (off) by
   default, and when it trips the failure is uncatchable, so no script can swallow it.
   Demo 011 sets it to 150000 statements, which is far above any real script in the corpus
   but turns an intentional `while 1 = 1 do` test into a normal failed row. Be aware the
   guard is per statement only: a script stuck inside one long host call is not covered.
7. `CheckSyntax` returns one string, but a single diagnostic may span several lines (it
   quotes the offending source) and carries a trailing ` (fatal)` marker. A consumer that
   splits the report per line therefore over-counts: the sample used by demo 012 is two
   diagnostics, not four. Parse header lines only and glue the rest to the row above.
8. `MaxSteps` is charged per **statement** on the tree walker but per **instruction** on the
   VM (`Z.PascalScript.Bytecode` increments `StepCount` inside the instruction loop). The
   VM runs roughly a dozen instructions per statement, so one shared budget trips far
   earlier on the bytecode backend: demo 014 needed 4 000 000 VM instructions where 150 000
   tree-walk statements were enough. A host that offers both backends must scale the budget
   per backend, otherwise "same script, same limit" fails only on the VM path.
9. Units do not have to exist as files. When `OnResolveUnit` returns `True` the engine stops
   looking at aliases and search paths and passes the returned name straight to
   `OnReadUnitText` / `OnReadUnitStream`; a pseudo path such as `mem://Name` is enough. With
   `StrictUnitResolution` on, an unhandled `uses` becomes a `Load` failure whose text comes
   from `LastUnitError` ("unit file not found: GhostUnit"), which is far more useful to a UI
   than a generic parse error.
10. `TZPSDebugger` can evaluate an expression (`Evaluate`, `EvaluateText`,
    `SetVariableExpression`) but has no way to run a *statement* while paused, which is what
    an inspector line needs for `x := x + 10`. The public parser route works:
    `TSyntaxParser.Create('begin ' + line + ' end', 1)` then `ParseBlock` (public) and
    `Interpreter.ExecuteStatement`. `ParseStatement` itself is `protected` and cannot be
    called from a host. Two traps come with it: a bare expression such as `x * 2` also parses
    as a statement and its value is silently dropped, so the host has to decide the form from
    the first token rather than from "did it parse"; and the injected statement carries
    synthetic positions starting at 1, so clear the breakpoints first or the pause can be
    re-entered from inside a host-side statement, which deadlocks the issuing thread.
11. A script can call a registered host function without declaring it. When the call target
    is not a builtin, a `with` member, a class method or a script method, the interpreter
    forwards the name to `Interpreter.HostCall`, which is the engine's `InvokeHostFunction`:
    it filters the registry by arity and then scores the argument kinds. Two consequences for
    hosts: registrations are never deduplicated, so same-name entries are an overload set and
    the most specific signature must be registered first (ties go to registration order); and
    a typo in a script function name is not a compile error, it silently resolves to "no
    handler" and yields `Null` at runtime.

## Engine fix applied while writing demo 010

`Z.PascalScript.SymbolDB.pas` built the declaration text of a method symbol as
`ADecl.Name.Text + BuildSignature(...)`, but `BuildSignature` already returns
`Name(params)`. Every method symbol therefore read `AddAdd(A:Integer;B:Integer)` while its
`Signature` read `Add(A:Integer;B:Integer)`. Both call sites (`AddMethodDecl`,
`AddClassMethod`) now pass `BuildSignature(...)` alone. Call-site census before the change:
only `Z.PascalScript.SymbolDB.pas` composes a `DeclText` for methods; every other writer
copies raw source text, and no file outside `<core-lib>\ScriptEngine` and `<core-lib>` reads `DeclText`.
Regression evidence: every project rebuilt against the patched unit and every
`-autotest` run stayed green (see demo 010 log, `signature` and `declaration text` now
identical).

Still open in the engine, not a typo: `TMethodDecl` has no `bPos/ePos`, so a method symbol
always reports `StartPos/EndPos = -1` and a UI cannot jump to the declaration.

## Host-side traps hit while writing these demos

- `TBitmap.SaveToFile` writes BMP bytes no matter what extension the name carries, so a file
  called `_screen.png` used to contain a 3.8 MB bitmap. Saving through `TPngImage` fixed it.
- A hand-written `.dfm` only runs a handler that is wired in the object header. A form whose
  `OnShow` is missing from the `.dfm` silently skips it, which looks like "the app does
  nothing on start-up".
- `TZPSDebugger.EvaluateText` / `SetVariableExpression` may be called from the host thread
  only while the worker is parked with `WaitForHost = True`; the pause callback must not
  return before the host has finished the inspection it wants to do.
- `GetFormImage` taken in the same timer tick that filled a `TMemo` produced a bitmap where
  that memo was still blank, although its `Lines` were already populated; the fix is to let a
  few message cycles and a `Repaint` happen first (demo 015 waits 400 ms). The run log reads
  the control text, so it looked correct while the picture did not - compare both or a blank
  pane can pass unnoticed.
- Executables that live on the SMB share carry the mark-of-the-web, so launching one through
  the shell (`start`, Explored double click) pops an "Open File - Security Warning" dialog
  that blocks any automation waiting on the window. `Unblock-File` clears it, and starting
  the exe through `ProcessStartInfo` with `UseShellExecute = $false` skips the shell
  entirely - which is why `-autotest` runs never showed the dialog.

## How the layout is verified

Every demo asserts its own layout twice (`layout ok`, then `after resize`) and writes the
numbers into `_run.log`. Beyond that, screenshots are checked two ways: the built-in
`_screen.png` is read back with an OCR pass to confirm the text is really on screen, and for
the interactive demos an already running window is resized through the normal `WM_SIZE` path
(`Temp\shot_existing.ps1`) and captured with `PrintWindow`, so Align behaviour is judged from
real window pixels at several sizes. That last step replaced mouse-driven dragging, which the
desktop takeover keeps blocking by pausing itself.

## Housekeeping

`Temp` holds only build and probe byproducts (`Temp\dcu`, scratch files) and is emptied
when the demo set is handed over. `Binary` holds the executables plus the files they read
and write at run time.
