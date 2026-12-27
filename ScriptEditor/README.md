# ScriptEditor - script IDE for both compilers

Two editors that share the same host class and the generated wrapper:

```text
ZSynEditDemoHost.pas
Z.PascalScript.ZSynEditDemoHostWrapper.pas
ScriptSymbolIndex.pas      symbol scanner used by both editors
```

## Products

```text
Bin\ZSynEditDemo.exe           Lazarus / FPC, TSynEdit + Pascal highlighter
Bin\ZSynEditEditorDelphi.exe   Delphi / VCL, plain monospace memo (no colouring)
```

## Features (both builds)

- Open a `.zps` file, Save the current buffer;
- Run the script on a worker thread, Stop it, and see `WriteLn` / `DoStatus`
  output plus errors in the log pane;
- Breakpoints toggled from the gutter or with `Ctrl+F9`, persistent across
  Load because they live in the form and are re-armed after each load;
- Step Into / Step Over / Step Out / Continue / Pause / Run To Caret;
- While paused: call stack, locals, globals and object fields in the debug
  pane; the current execution line is marked in the gutter;
- Symbol search: type a substring, get matching functions, procedures,
  methods, types and properties with their line numbers, double-click to jump.
- IntelliSense popups driven by the engine data API
  (`GetMemberCompletion` / `GetSignatureHelp`): typing `.` lists fields,
  properties and methods of the receiver with `static` / `inherited` markers
  (records, classes and chains such as `A.GetB().C.` are resolved by the
  engine); typing `(` shows the active overload and parameter prototype and
  tracks the argument under the caret. Up/Down moves the member list,
  Enter/Tab inserts the selected member, Esc or clicking the editor dismisses
  either popup. The list filters on the identifier typed after the dot.
- Multi-unit and generic scripts: opening a driver under `Demos\LargePrograms`
  automatically adds the script directory, its `lib` subdirectory and the
  parent `lib` to the unit search path, expands generic declarations in units
  and in the driver, and preloads cross-unit generic routines before `Load`.

Keys (Delphi build, same layout in Lazarus): `F9` run, `F7` step into,
`F8` step over, `Shift+F11` step out, `F5` continue, `Ctrl+F9` toggle breakpoint.

Breakpoints are line-based in the editor. `ExpandGenerics` can insert concrete
declarations above the original body, so the IDE maps each editor line to the
matching statement line in the expanded source before arming the debugger.

The Lazarus build draws Pascal tokens in Delphi-like colours; the Delphi build
deliberately keeps a plain memo, because there is no SynEdit package installed
for VCL here and a hand-rolled tokenizer is not worth the risk in a debugger UI.

## Default script

The demo buffer calls the real `TDemoHost` through the wrapper:

```pascal
H := TDemoHost.Create(5);
WriteLn('H.Value=' + IntToStr(H.Value));
WriteLn('H.Add(3,4)=' + IntToStr(H.Add(3, 4)));
H.Value := 9;
H.Name := 'closed-loop';
WriteLn('H.Describe=' + H.Describe);
WriteLn('H.Twice(6)=' + IntToStr(TDemoHost.Twice(6)));
H.Free;
```

Expected output:

```text
H.Value=5
H.Add(3,4)=7
H.Describe=closed-loop=9
H.Twice(6)=12
```

## Testing a freshly generated wrapper

1. generate the wrapper with `Tools\ShimGen`;
2. copy it into this directory;
3. add it to the `uses` clause of `ZSynEditDemoMain.pas` /
   `ZSynEditEditorDelphiMain.pas`;
4. rebuild;
5. write a script that calls the new host class and press Run.

Wrappers are compiled into the editor, never loaded at run time - that is the
static model of both compilers, not a limitation of the script engine.

## Build

Both projects are part of the repository build:

```powershell
pwsh -NoProfile -File Build\Build-All.ps1
```

Single project, if you need it in isolation:

```powershell
Set-Location $root\Tools\ScriptEditor
& lazbuild.exe --build-all ZSynEditDemo.lpi
```

The Delphi project has a standard `.dproj` (`ZSynEditEditorDelphi.dproj`) and is
built with `msbuild`; DCUs and the EXE both land under `tst`.

## Self test

Both editors can verify themselves without a human at the keyboard:

```powershell
& ..\..\Bin\ZSynEditDemo.exe --selftest
& ..\..\Bin\ZSynEditEditorDelphi.exe --selftest
& ..\..\Bin\ZSynEditEditorDelphi.exe --shot
```

Open and run a long multi-unit script headlessly; the optional `--bp` sets one
temporary breakpoint on that editor line and exercises the pause path:

```powershell
& ..\..\Bin\ZSynEditDemo.exe --run ..\..\Demos\LargePrograms\GenericLab\GenericLab.zps --bp 75
& ..\..\Bin\ZSynEditEditorDelphi.exe --run ..\..\Demos\LargePrograms\DataSuite\DataSuite.zps
```

Reports land in `log` next to `Bin`:

```text
editor-selftest-<time>.txt          Lazarus run: pauses, stack, locals, symbols,
                                    intellisense_members / _accept / _signature
editor-delphi-selftest-<time>.txt   Delphi run: same content
editor-delphi-ide.png               screenshot taken by the program itself
editor-delphi-layout.txt            control geometry behind that screenshot
```

The `intellisense_*` lines are produced by driving the real popup controls:
completing `C.` on a class variable, accepting `Add`, then checking signature
help for `C.Add(` and the second active parameter in `C.Add(1, `.

The selftest arms a breakpoint on the line that contains
`Total := Total + C.Value`, so inserting lines into the demo buffer does not
break it.
