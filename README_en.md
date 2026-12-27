# Z-Script

> **Z-series open-source navigation**: this project is part of the Z-series open-source ecosystem. Project entry [zpascal.net/platform.html](https://zpascal.net/platform.html) · Capability and download overview [zpascal.net](https://zpascal.net/) · Desktop workbench [Z-Studio](https://zpascal.net/zstudio.html) · GitHub [@PassByYou888](https://github.com/PassByYou888) · Feedback [Issues](https://github.com/PassByYou888/Z-Script/issues)

> Chinese version: [README.md](README.md) | English version: [README_en.md](README_en.md)

> **Development philosophy: human-centered, AI-assisted.** All of Lao Zhang's projects follow this principle: without AI, people can still competently take over and continue the existing development. For example, you can take a repository's code and carry on development completely independently of AI, relying on the source code, documentation and standard engineering workflows; AI is a force that accelerates development, not a barrier to taking over a project.

> Language: [Chinese README](README.md) | [Usage Guide (Chinese)](USAGE.md) | [English Usage Guide](USAGE_en.md) | [Build Guide (Chinese)](BUILD.md) | [English Build Guide](BUILD_en.md)

**The Pascal script engine of the Z library family: a complete Pascal language implementation with lexer, parser, symbol table, bytecode backend and interpreter, plus a script IDE, a host-wrapper generator and 300+ runnable script samples. MIT.**

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Scripts](https://img.shields.io/badge/scripts-326%20.zps-blue)]()
[![Toolchains](https://img.shields.io/badge/toolchains-Lazarus%204.x%20%2B%20FPC%203.2.2%20%7C%20Delphi%2010.3%2B-green)]()

---

## Where you are now

If this is your first time opening the repository, read in this order:

1. **[What this is](#what-this-is)** — what Z-Script contains and what it can do
2. **[Repository layout](#repository-layout)** — what each directory contains
3. **[Quick start](#quick-start)** — generate `.lpi` / `.dproj` with Z-PasMake (`pmmake`)
4. **[Usage Guide](USAGE_en.md)** — layered reading path, core concepts, intermediate-code generation and scenario playbooks
5. **[Build guide](BUILD_en.md)** — environment downloads, dependencies, installation and line-by-line build commands
6. **[Script samples](#script-samples)** — the `.zps` script library and demo programs

---

## What this is

Z-Script is not a simple expression evaluator; it is a complete Object Pascal scripting runtime:

- **Full language implementation**: lexer, parser, AST, symbol table, type system, tree-walk interpreter and an optional bytecode backend;
- **Units and generics**: script `uses` resolution, unit aliases, generic instantiation and native host-call bridges;
- **Host integration**: registered host functions, host class/record method bindings, global variables, output capture and an error channel;
- **Debugging and tools**: debugger interface, symbol index, SynEdit script editor, embeddable ZScript Editor Tool and the ShimGen host-wrapper generator;
- **Large sample corpus**: **326 `.zps` scripts** under `Scripts/` and `Demo_Dev/`, covering language features, algorithms, negative error cases, the debugger and large-program examples.

All scripts use the **`.zps`** suffix. The repository stores relative paths only and does not depend on any absolute path or external Z library directory on the machine.

---

## Repository layout

**`src/`**: Contents: Core engine units, Z base library units, `Z.Define.inc`, and required prebuilt object files.

**`ScriptEditor/`**: Contents: Script IDE for Lazarus (LCL + SynEdit) and Delphi (VCL).

**`ScriptCompiler/`**: Contents: **ZScript Editor Tool (English independent template)**, an embeddable Lazarus + FPC (LCL + SynEdit) script editor/compiler tool that defaults to English and can switch to Chinese; it can also run standalone and supports member completion, signature help, hover/jump-to-declaration, syntax checking with error locations, breakpoint debugging, global symbol search, light/dark themes and font switching. **Lazarus + FPC only; no Delphi / VCL version**; see [`ScriptCompiler/README.md`](ScriptCompiler/README.md).

**`ScriptCompiler_ZH/`**: Contents: **ZScript Editor Tool (Chinese independent template)**, a standalone Chinese-UI sibling of the English template for Lazarus + FPC (LCL + SynEdit) only, with its own `ZScriptCompilerZH.lpr` entry and `EmbedHostZH.lpr` example host; choose either template based on the host UI language. See [`ScriptCompiler_ZH/README.md`](ScriptCompiler_ZH/README.md).

**`ShimGen/`**: Contents: Host-wrapper generator GUI for Lazarus (LCL) and Delphi (VCL).

**`Demo_Dev/`**: Contents: `ToolchainDemo` console sample, `LanguageGuide`, `LargePrograms` scripts and demo sources.

**`Demo_FPC/`**: Contents: 18 Lazarus/FPC GUI demo projects.

**`Demo_Delphi/`**: Contents: 18 Delphi/VCL GUI demo projects.

**`Scripts/`**: Contents: 299 `.zps` sample scripts and the `cases.txt` test-case table.

**`zscript.pms`**: Contents: Z-PasMake project description that generates every `.lpi` and `.dproj` in the repository.

**`BUILD.md` / `BUILD_en.md`**: Contents: Chinese / English build guide (environment, dependencies, line-by-line commands).

> There is **no `make.cmd` in the repository root anymore**. Project generation and compilation are done with `zscript.pms` and the commands documented in the build guide.

---

## Quick start

The repository's `.lpi` (Lazarus/FPC) and `.dproj` (Delphi) files are generated by **Z-PasMake** (project `Z-PasMake`, CLI executable `pmmake.exe`) from `zscript.pms`.

See **[BUILD_en.md](BUILD_en.md)** for full environment installation, download URLs, dependency notes and line-by-line build commands. The shortest generation flow (run line by line in `cmd.exe`) is:

```bat
cd /d <repos>\Z-Script
set PM=<tools>\Z-PasMake\bin\pmmake.exe
"%PM%" --doctor
"%PM%" zscript.pms --dry-run
"%PM%" zscript.pms
```

A successful run prints something like:

```text
projects=46 dproj=21 lpi=25 failed=0 warnings=0
```

At this point the repository contains **25 `.lpi` and 21 `.dproj` files**. Project generation ends here; compilation is up to you: open the projects in Lazarus / Delphi, or run the line-by-line `lazbuild` / `msbuild` commands in `BUILD_en.md`.

> This repository does not bundle a prebuilt `pmmake.exe`. Download the Windows x64 prebuilt package from [Z-PasMake Releases](https://github.com/PassByYou888/Z-PasMake/releases/tag/v1.1), or build Z-PasMake from source. See [BUILD_en.md](BUILD_en.md) for both paths.

---

## Usage Guide

The core job of using the script engine is **compiling `.zps` into intermediate code (bytecode) and executing it in a host**. The full layered guide is in [USAGE_en.md](USAGE_en.md) (Chinese: [USAGE.md](USAGE.md)); topic entry points:

- **Core: generating intermediate code and the minimal host** → [docs/en/01_core_bytecode.md](docs/en/01_core_bytecode.md) (Chinese: [docs/zh/01_core_bytecode.md](docs/zh/01_core_bytecode.md))
- **Host integration and tools** → [docs/en/02_host_integration.md](docs/en/02_host_integration.md) (Chinese: [docs/zh/02_host_integration.md](docs/zh/02_host_integration.md))
- **Platform and CPU compatibility (desktop/server/mobile/IoT)** → [docs/en/03_platform_and_cpu.md](docs/en/03_platform_and_cpu.md) (Chinese: [docs/zh/03_platform_and_cpu.md](docs/zh/03_platform_and_cpu.md))
- **Scenario-based guides** → [docs/en/04_scenarios.md](docs/en/04_scenarios.md) (Chinese: [docs/zh/04_scenarios.md](docs/zh/04_scenarios.md))

> Important boundary: intermediate code currently lives only in host process memory and has **no on-disk bytecode format**. Cross-platform distribution ships `.zps` source + a host per platform; each target generates and executes intermediate code locally.

---

## Script samples

- `Scripts/` contains **299 `.zps`** scripts at the top level and in subdirectories; `cases.txt` is the unified regression table (215 rows);
- `Demo_Dev/ToolchainDemo/` is the three-toolchain console sample using `ToolchainDemo.zps`;
- `Demo_Dev/LanguageGuide/` and `Demo_Dev/LargePrograms/` cover language features, algorithms and larger program design;
- The script suffix is uniformly `.zps`. The old `.script` suffix only appears in historical documents or pmmake build-script examples — do not mix them up.

---

## More documents

**[README.md](README.md)**: Contents: Chinese README.

**[USAGE.md](USAGE.md) / [USAGE_en.md](USAGE_en.md)**: Contents: Chinese / English usage guide overview (layered reading map).

**[docs/zh/01_core_bytecode.md](docs/zh/01_core_bytecode.md) / [docs/en/01_core_bytecode.md](docs/en/01_core_bytecode.md)**: Contents: Core: generating intermediate code and the minimal host (Chinese / English).

**[docs/zh/02_host_integration.md](docs/zh/02_host_integration.md) / [docs/en/02_host_integration.md](docs/en/02_host_integration.md)**: Contents: Host integration, ShimGen, multi-unit scripts, threads, tools (Chinese / English).

**[docs/zh/03_platform_and_cpu.md](docs/zh/03_platform_and_cpu.md) / [docs/en/03_platform_and_cpu.md](docs/en/03_platform_and_cpu.md)**: Contents: Platform/CPU compatibility, verified matrix, porting checklist (Chinese / English).

**[docs/zh/04_scenarios.md](docs/zh/04_scenarios.md) / [docs/en/04_scenarios.md](docs/en/04_scenarios.md)**: Contents: Scenario-based guides (Chinese / English).

**[BUILD_en.md](BUILD_en.md)**: Contents: English build guide: environment downloads, installation, dependencies, `.lpi`/`.dproj` generation and build commands.

**[BUILD.md](BUILD.md)**: Contents: Chinese build guide.

**[ScriptEditor/README.md](ScriptEditor/README.md)**: Contents: Script IDE UI and command-line usage.

**[ScriptCompiler/README.md](ScriptCompiler/README.md)**: Contents: ZScript Editor Tool English independent template (embeddable script editor/compiler, Lazarus + FPC only) usage.

**[ScriptCompiler_ZH/README.md](ScriptCompiler_ZH/README.md)**: Contents: ZScript Editor Tool Chinese independent template (embeddable script editor/compiler, Lazarus + FPC only) usage.

**[ShimGen/README.md](ShimGen/README.md)**: Contents: Host-wrapper generator usage.

**[Demo_Dev/ToolchainDemo/README.md](Demo_Dev/ToolchainDemo/README.md)**: Contents: ToolchainDemo sample notes.

---

## Project status and boundaries

- Verified toolchains: Windows 10/11 x64 (Lazarus/FPC and Delphi); Linux x86_64 FPC CLI/engine passed regression. Mobile (Android/iOS), IoT/embedded, macOS and other CPUs are source-portable and require on-target validation against the [porting checklist](docs/en/03_platform_and_cpu.md#6-porting-new-platform-validation-checklist) before release;
- `ScriptCompiler/` and `ScriptCompiler_ZH/` (English and Chinese independent ZScript Editor Tool templates) are available for Lazarus + FPC (LCL + SynEdit) only; there is no Delphi / VCL version. `ScriptEditor/` and `ShimGen/` still ship both Lazarus and Delphi builds;
- The core engine is pure Pascal and emits no target machine code, but intermediate code `TZPSBytecodeProgram` currently exists only in memory — there is no on-disk bytecode format and no cross-process/cross-platform copying;
- The repository delivers source code and project-generation scripts, not prebuilt third-party compilers;
- The engine supports tree-walk and bytecode execution backends; a few advanced semantics can differ between them (trust actual run results);
- The sample scripts demonstrate usage and regression cases; they are not a complete production application framework.

---

## Copyright and license

The script engine source, tools, sample scripts and documentation in this repository were written by Lao Zhang (PassByYou888) and are released under the **MIT License** in [`LICENSE`](LICENSE) (Copyright (c) 2026 Lao Zhang). Keep the copyright and license notices and the third-party attributions below when redistributing.

`src/` includes the following third-party or historically attributed components, whose copyrights and licenses remain with their owners: `ZS.Delphi.JsonDataObjects.pas` (JsonDataObjects, MIT, Copyright (c) 2015-2016 Andreas Hausladen); `ZS.MD5.pas` and its assembly (public work of Peter Sawatzki / Maxim Masiutin, MPL-2.0 or LGPL-3.0-or-later dual license); `ZS.AES.pas` (historical attribution: EldoS / Alexander Ionov) and `ZS.Int128.pas` (historical attribution: eStreamSoftware/delphi-int128); the Blowfish implementation (mbed TLS port, Apache-2.0, ARM Limited); the Serpent implementation (official reference port; no explicit upstream license text attached, residual risk); and the Snappy algorithm implementation (Google Snappy, BSD-3-Clause). These components are not relicensed by the root MIT notice; verify and retain the applicable texts and notices before redistribution.

This project is provided "as is", without patent or title warranties.

---

## Dependencies

- **Self-contained `src/`**: the PascalScript engine, Z base units and `Z.Define.inc` are all inside `src/`; no separate Z library download and no global Delphi/Lazarus search path setup are required.
- **Lazarus/FPC**: needed to generate/build `.lpi` projects; requires Lazarus 4.x + FPC 3.2.2 (tested with Lazarus 4.8 / FPC 3.2.2). SynEdit ships with the standard Lazarus installation.
- **Delphi + MSBuild**: needed to generate/build `.dproj` projects; requires Delphi 10.3+ (tested with Delphi 13 / compiler 37.0) and a working `MSBuild.exe`.
- **Z-PasMake (`pmmake.exe`)**: required only to generate or regenerate `.lpi` / `.dproj`; the prebuilt-package link and optional source-build steps are in [BUILD_en.md](BUILD_en.md).

---

## Technology Systems

Classified by source files:

- Script Engine & Pascal VM (S08)
- Core Library (S01)

---

## Code Statistics

- Code lines (non-empty, non-comment): 210,864
- Physical lines: 257,423
- Code files: 319
- Language breakdown: Pascal 210,685 (99.9%); Shell/Bat/PS 179 (0.1%)
- Counting rules: code lines are non-empty, non-comment lines; binaries and form/project descriptor files are excluded.

---

## Hypothetical AI Regeneration Cost Estimate

> Note: This repository was not necessarily written entirely by AI; much of the code may be human-written. The figures below are only a hypothetical budget for regenerating the entire codebase with AI from scratch, not actual expenses. Based on December 2026 API list prices (1 USD ≈ 7.1 CNY), assuming daytime work (no DeepSeek off-peak discount) and, based on statistical estimates, an average of 3 or more failed attempts per project; here we conservatively assume 3 failures (1 success + 3 failed retries = 4 attempts in total), with 5x source tokens for input and 2x for output per attempt, excluding caching and Batch discounts.
>
> No project is conjured out of thin air: every project is built through repeated failures, setbacks, and retries, which is the normal way an AI agent develops software. Before agents and the AI era became mainstream, the author also frequently overturned his own designs and architectures; each overturn was a step forward, and each overturn meant starting over from scratch. Traces of this evolution can be seen in projects such as ZServer4D and in the path from ZNet to ZNetV2.

- Source size: about 2,426,068 tokens (estimated at 3.34 characters/token)
- Estimated token consumption: about 48,521,360 input tokens, about 19,408,544 output tokens
- DeepSeek (deepseek-v4-pro daytime): about ¥961 ($135)
- Claude (Claude Sonnet 5.5/5.6): about ¥2,067 ($291)
- GPT (GPT-6.2 Sol): about ¥2,067 ($291)

---

## About the author

**Lao Zhang (QQ: 600585)** — independent developer (PassByYou888), maintaining the Z-family open-source projects. Projects and feedback: <https://github.com/PassByYou888>.
