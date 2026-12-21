# ShimGen - host wrapper generator

ShimGen reads a Pascal host source (`Vcl.Forms.TForm`, a unit of your own, or
any class reachable through a source search path) and emits one wrapper unit
named `Z.PascalScript.<Name>Wrapper.pas`. That wrapper registers the host class
with `TZPascalScriptEngine`, so a script can call it without hand-written glue.
It is not a full RTTI exporter: it works on source text, not on DCU/PPU
binaries.

All output, logs, caches and builds stay inside the repository `tst` tree:

```
tst/bin                        executables
tst/build/shimgen              compiler intermediates (FPC and Delphi)
tst/tmp                        generated wrappers from tests and the GUI
tst/log                        job logs, selftest reports, screenshots
tst/cache/index                unit index cache (ZPS_INDEX_CACHE_DIR)
```

## Build

Lazarus / FPC (requires `lazbuild` on PATH):

```
lazbuild Tools\ShimGen\ShimGenLaz.lpi
```

Delphi (requires the Delphi environment, e.g. `rsvars.bat`):

```
msbuild Tools\ShimGen\ShimGenDelphi.dproj /p:Config=Release /p:Platform=Win32
```

Or build everything at once:

```
Build\Build-All.ps1
```

The `.lpi` and `.dproj` already point their unit and executable output into
`tst`, so neither compiler writes next to the sources.

## How to use the GUI

1. Start `tst\bin\ShimGenLaz.exe` or `tst\bin\ShimGenDelphi.exe`.
2. The form probes this machine on startup (see *Toolchain detection*), fills
   the toolchain list and sets the search path from the compiler family it was
   built with.
3. Either type a class name (`TForm`, `System.Classes.TList`, or a comma
   separated list) or pick a source file. Selecting a file switches to the file
   flow: `Base unit` is filled in and `Import classes` filters the emitted
   classes.
4. Press `Generate`. The import runs on one background thread; the log fills
   live, the phase label shows `index`, `load`, `collect`, `assemble`, `done`,
   and `Cancel` stops the job at the next phase boundary. A per-run log file is
   written under `tst\log`.
5. The generated unit appears in the preview pane and on disk at the
   `Output file` path (default `tst\tmp`).

`--selftest` runs the whole GUI path without a human: detect toolchains, import
`TDemoHost` through the worker thread, write
`tst\log\shimgen-gui-selftest-<time>.txt`, then close. Both front ends implement
it, so a build script can regression test the GUI headlessly.

### Front-end files

Each front end keeps its own designer file and no control is created in code:
`ShimGenLazMain.lfm` + `ShimGenLazMain.pas` for LCL (`SynEdit` preview) and
`ShimGenDelphiMain.dfm` + `ShimGenDelphiMain.pas` for VCL (`TMemo` preview).
The two files carry the same geometry, so a change in one has to be mirrored in
the other.

Two rules apply to these files:

- Body text stays at 12 pt (`Font.Height = -16`) or larger; the probe reports
  `min_visible_font_pt` and anything below 12 is a defect.
- A `.dfm` must not contain LCL-only properties. `ResizeAnchor` on a `TSplitter`
  makes the VCL streaming code raise `Property ResizeAnchor does not exist` in
  a modal dialog while the form loads, which looks like a freeze. The `.lfm`
  keeps `ResizeAnchor`, the `.dfm` does not.

Aligned panels stack in opposite order in the two widget sets: `alTop` children
are arranged by declaration order, so `PanelFields` is declared first in the
`.dfm` and last in the `.lfm` to land on top in both. Event handlers named in a
`.dfm` must be published, otherwise the streamer reports `Invalid property
value`; the `.lfm` accepts a private handler, the `.dfm` does not.

## Batch mode

`Batch...` on the main window opens a second form that analyses a **whole code
library at once** instead of one class:

1. `Source path(s)`: one folder or `.pas`/`.pp` file per entry, `;` separated.
   `Walk sub-folders` decides whether folders are scanned recursively.
2. `Library roots`: the system library roots used to resolve every `uses`
   clause, `;` separated (for this repository: `<core-lib>\;<core-lib>\ObjectData;<core-lib>\Render`).
   `Add root...` appends a folder.
3. `Output folder` receives one wrapper per unit, the Markdown report, its
   `.tsv` twin and the run log.
4. Optional: `Unit prefix` (default `Z.PascalScript.`), `Aggregate unit` (a unit
   that `uses` every generated wrapper), `Append compiler source roots` (adds
   the detected RTL/LCL roots as *runtime* roots), `Overwrite existing
   wrappers`.
5. `Analyze && generate` starts the worker thread; `Cancel` stops it at the next
   unit boundary.

The engine (`Z.PascalScript.ShimGenBatch.pas`) collects the inputs, reads the
real unit name out of each source, keeps the shallowest copy when two files
declare the same unit (the rest are reported as `duplicate`), builds **one**
unit index for the whole batch, then generates and writes every wrapper with
the same generator instance. Units are never re-indexed per file, which is what
made a per-file loop hopelessly slow.

The report contains a *System library match* table (how many units each root
resolved), an *Unresolved units* table, and one row per unit with its counters
(classes, methods, properties, routines, enums, globals, characters, elapsed
ms). A unit that resolved every dependency prints `unresolved=0` in the
summary line, so a build script can assert on it.

### Headless batch

Both front ends accept the same switches, so a build server can drive the GUI
path without a human:

```
ShimGenLaz.exe --batch-input=<files-or-folders>
               [--batch-roots=<; separated roots>]
               [--batch-out=<output folder>]
               [--batch-limit=<max units>]
               [--batch-prefix=<unit prefix>]
               [--batch-combine=<aggregate unit>]
               [--batch-report=<report file>]
```

The batch form writes three machine-readable breadcrumbs into the output
folder:

| file | content |
| --- | --- |
| `shimgen-batch-trace.txt` | timestamped breadcrumbs: form create, job start, finish |
| `shimgen-batch-status.txt` | `note=`, `summary=`, `report=`, `output_dir=`, `finished=1` |
| `shimgen-batch-<time>.md/.tsv` | the human and the machine report |

`report=` points at the report file that actually exists, including the
timestamped default name, so a script never has to guess it.

Set the environment variable `SHIMGEN_BOOT_TRACE=<file>` to get start-up
breadcrumbs from `ShimGenBootTrace` (program start, form create, message loop
end). This is the only way to see how far a GUI start-up got when it dies
before any window exists; it is off unless the variable is set.

### Generated wrappers are textual

The generator follows the declarations it can see in the source text; it does
not evaluate conditional compilation. Analysing a unit whose classes sit
behind `{$IFDEF ANDROID}` on Windows therefore produces a wrapper that
references a class this platform does not compile. Such units have to be
analysed on the matching platform, or excluded from the batch input.

### Unit scope names

Delphi stores its RTL and VCL as unit scopes (`System.SysUtils.pas`,
`Vcl.Forms.pas`, `Winapi.Windows.pas`) while source code still says `uses
SysUtils, Classes`. When the exact name is missing, the resolver retries the
same name behind the well-known prefixes (`System.`, `System.Win.`, `Winapi.`,
`Vcl.`, `Vcl.Imaging.`, `Data.`, `Data.Win.`, `FMX.`), so a Studio source tree
works as a search root next to an FPC one. Without this pass, a Delphi root
reports `SysUtils` and `Classes` as unresolved even though the files are there.

## Verifying the windows without a human

The two windows are the product, so `ShimGenUiProbe.pas` inspects them from
inside the process:

```
ShimGenLaz.exe     --ui-probe=<temp>\ui
ShimGenDelphi.exe  --ui-probe=<temp>\ui
```

It writes `ui-main.txt` / `ui-batch.txt` (control tree with class, path,
geometry, effective font in points, caption) plus `*-initial/-wide/-narrow.bmp`.
The window is widened by 260 and narrowed by 200 first, so a control that
ignores its anchors shows up as geometry that did not follow. A run with
`min_visible_font_pt=12` and a successful capture of both widths is the whole
acceptance test.

Captures are taken through four strategies, tried in order until one produces
pixels: `PrintWindow(full content)`, `PrintWindow(basic)`, `BitBlt` from the
window DC, `WM_PRINT`, and finally `PaintTo` into the bitmap. The order matters
in a session without a compositor: `PrintWindow` answers with a white sheet
there, `BitBlt` from the window DC still works, and `PaintTo` is the last resort
because it drops the non-client frame. The chosen strategy is recorded next to
each file name in the dump, and `SHIMGEN_UI_CAPTURE=blt` forces the BitBlt
channel when a `PrintWindow` artifact has to be told apart from a real painting
problem.

Reference output of the last verified run lives in `docs\ui\` (`laz-main.png`,
`laz-batch.png`, `delphi-main.png`, `delphi-batch.png`, the two narrow variants
and the control dumps).

## Toolchain detection

`ShimGenToolchain.pas` locates the compilers of this machine:

- **Delphi**: `HKCU\Software\Embarcadero\BDS\<version>`,
  `HKLM\SOFTWARE\Embarcadero\BDS\<version>` and the 32-bit view
  `HKLM\SOFTWARE\WOW6432Node\Embarcadero\BDS\<version>`; then a filesystem sweep
  of `%ProgramFiles(x86)%\Embarcadero\Studio\*\bin\dcc32.exe`. Several
  side-by-side versions are normal and the highest one is preferred.
- **Lazarus**: `LAZARUS_DIR` / `LAZARUS_ROOT`, `LAZARUS_EXE`, `lazbuild.exe` on
  `PATH`, Start Menu shortcuts (target resolved through `WScript.Shell`), then
  `%SystemDrive%\lazarus`, `%LOCALAPPDATA%\Programs\Lazarus`,
  `%ProgramFiles%\Lazarus` and `%ProgramFiles(x86)%\Lazarus`.
- **FPC**: a probe of `fpc.exe` next to the detected Lazarus, or on `PATH`.

Only directories that exist are put into `SourceRoots`, so a stale registry
entry cannot inject a missing path into the search list.

## Using the generated unit

1. Copy the wrapper into the host project, or point the project at `tst\tmp`.
2. Add the wrapper unit to the project `uses` clause.
3. Compile the host with the repository root and `Vendor\zroot` on the include
   path (`Z.Define.inc` lives at the repository root).
4. Run the script: the wrapper's initialization section registers the class, so
   a plain `TZPascalScriptEngine.Create` already knows it. An explicit
   `Engine.RegisterHostModule(@RegisterGeneratedHost);` also works.

## Batch mode: many files in one run

The batch window takes a **list** of inputs, not a single path. `Add files...`
opens a multi-select dialog (`*.pas;*.pp;*.inc`), `Add folder...` appends a
whole directory, and `Remove` / `Clear` edit the list again. The list is handed
to the engine as one `;`-separated `InputPaths` string, so selecting a dozen
units in Explorer and pressing *Analyze & generate* produces a dozen wrappers in
one pass. Headless equivalent:

```
ShimGenLaz.exe --batch-input="A.pas;B.pas;C.inc" --batch-roots="<core-lib>\Render;<core-lib>\ScriptEngine"
               --batch-out=out --batch-report=out\report.md
```

Rules for the input list:

- Explicitly listed files may be `.pas`, `.pp` or `.inc`; directory walks still
  only collect `.pas` / `.pp`.
- An `.inc` fragment has no `unit` header of its own, so it is wrapped through
  the unit that includes it. The host is looked up in the **same directory**
  only, by name-matching the arguments of `{$I ...}` / `{$INCLUDE ...}`.
  - exactly one host  -> the fragment is wrapped as that unit (`via` column:
    `include<-Host.pas`);
  - no host           -> `include-orphan`;
  - several hosts     -> `include-orphan`, with the note
    `included by N units in "<dir>"; select the host unit instead`.
  Cross-directory includes are not resolved on purpose: a wrong host would
  silently export the wrong type surface.
- When the same unit is both selected directly and reached through a selected
  `.inc`, the directly selected `.pas` wins and the fragment is reported as a
  duplicate of it.
- The report and the TSV export carry a `via` column (`unit` or
  `include<-Host.pas`), and the report header counts the fragments:
  `include fragments: N of M item(s)`.

## What a generated wrapper needs to compile

- The wrapper includes `Z.Define.inc` **by bare name**. Batch mode copies that
  header into the output folder, so the folder compiles as it is; a project that
  moves the wrappers elsewhere adds `-Fi<library root>` or copies the header
  along. The single-file GUI path does not copy it.
- Constants are emitted as the literal the host unit wrote
  (`MaxDouble = 1.7E+308` stays `1.7E+308`). The parser evaluates float constants
  through a Variant that can narrow them to Single, which used to turn that same
  constant into `+Inf` - not a Pascal literal, so the wrapper did not compile -
  and to lose digits on every other float. When a value cannot be written as a
  literal at all, the declaration is skipped and the reason lands in the
  diagnostics instead of a broken unit.
- A class whose parsed name is not a valid identifier (a generic left as
  `TMD5>`, for example) is skipped with `skip class with unusable name` rather
  than emitted as invalid code.
- A class declared inside a conditional directive block is skipped with
  `skip conditional declaration: <name>`. The parser reads every branch while
  the compiler sees one, so `TmaAAudioBackend` (inside IFDEF ANDROID) and
  `TmaALSABackend` (inside IFDEF LINUX) were emitted on Win64 and produced
  `Identifier not found`. The scan is deliberately conservative: a type whose
  declaration sits in any directive block is left out, because deciding which
  branch the current target takes is not something a text scanner can do
  safely. The report keeps saying which names were dropped.
- The wrapper repeats the host unit's own interface `uses` clause (only the
  units the index can resolve). A signature can name a type the host merely
  re-exported - `TmaAAudioBackend` arrives through the MiniAudio base unit - and
  without that list the emitted code stops at an undeclared identifier. Units
  referenced as `Unit.Type` in the generated bodies are appended the same way.
- Host types are qualified as `Unit.Type` **only** when two units in the closure
  export the same short name. A qualified name breaks as soon as a prefix of the
  owner is itself in the uses clause: `Z.MiniAudio.Backend.AAudio.TmaAAudioBackend`
  does not resolve once `Z.MiniAudio` is visible, because the compiler takes the
  prefix unit first and then looks for a member called `Backend`.
- **`fpc` vs `delphi-only`.** An item whose host unit's interface uses clause
  names a namespace FPC never ships (`System.SysUtils`, `Winapi.*`, `Vcl.*`,
  `FMX.*`, `DataSnap.*`, `WinRT.*`, `BDE.*`) is still generated - it is valid
  Delphi code - but it is marked `delphi-only` in the report and left out of the
  aggregate unit. Otherwise one such library makes the whole output folder
  unbuildable under `lazbuild`. The headless status line carries the same count
  as `delphi_only=`.

## Compiling this tool

Both front ends compile from `ScriptEngine\Tools\ShimGen` without any absolute
path on the command line:

```
lazbuild --build-all ShimGenLaz.lpi
msbuild ShimGenDelphi.dproj /p:Config=Release /p:Platform=Win32
```

Three traps that cost real time and are worth remembering:

- **`{$I}` is resolved relative to the source file and by `-Fi`, not by `-Fu`.**
  `-Fu` only searches units. `-FiX:\` and friends do not work when `<core-lib>` is an
  SMB share root, so every file under this folder includes the shared header as
  `{$I ..\..\..\Z.Define.inc}` while `Z.PascalScript.ShimGenBatch.pas` (one level
  higher) uses `{$I ..\Z.Define.inc}`. Do not move these files without fixing
  the include depth.
- **Every unit in `ScriptEngine` itself needs the same treatment.** A bare
  `{$I Z.Define.inc}` there only resolved while a stale `.ppu` was in place; the
  first clean rebuild failed with `Cannot open include file "Z.Define.inc"`. The
  15 units that still used the bare form were changed to `{$I ..\Z.Define.inc}`,
  which is source-relative and therefore independent of the working directory.
- **A brace comment that contains a dollar-brace sequence is a compiler
  directive to Delphi.** Writing the literal text of an include directive inside
  a `{ ... }` comment makes dcc32 try to include a file called `name` and fail
  with `F1026`. Describe such directives in words instead.

## Current limits

- Input is Pascal source (`.pas`, `.pp`, plus `.inc` through its host unit), not
  DCU/PPU.
- Only `public` and `published` members are emitted.
- `var` / `out` parameters, `array of`, `record` and `Pointer` arguments are
  rejected with a diagnostic instead of being silently skipped.
- Global variables are exported as an initial snapshot only; no write-back.
- A first-time class import walks the whole `uses` closure of the RTL/VCL and
  can take minutes. The unit index under `tst/cache/index` makes later runs
  faster, and the import never blocks the UI thread.
