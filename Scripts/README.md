# Scripts — 可直接运行的脚本库

## 数量

- 标准脚本 161 条（来自原 `StandardTest\scripts`）；
- 算法脚本 41 条（来自原 `AlgorithmAudit\scripts`）；
- 合计 202 条，全部放在本目录，文件名无冲突；
- `cases.txt` 是合并后的统一用例表，每行：

```text
脚本名<TAB>模式<TAB>期望输出<TAB>最大步数
```

模式：

- `output`：普通输出脚本；
- `run`：算法脚本；
- `error`：负向脚本，期望输出里出现指定错误文本。

注意：其中 35 条是故意报错的负向用例；“全部通过”表示结果符合预期，
不是 202 条都没有错误。

## 单条运行

```powershell
$root\Bin\RunScriptDelphi.exe `
  $root\Scripts\01_hello.zps
```

FPC：

```powershell
$root\Bin\RunScriptFPC.exe `
  $root\Scripts\aa01_bubble_sort.zps
```

FPC 专有语法用例在 `Scripts\FPC`，目前 40 条探针、38 条登记回归，覆盖 `for ... in`、`constref`、`absolute`、`bitpacked`、`Exit` 控制流与类型检查、默认参数、开放数组 `array of T` / `array of const`、开放数组 `var` 回写、数组构造器、类方法参数等；`Build\Cases-FPC.txt` 是它们的回归表，`Build\Test-All.ps1` 会在三个工具链与字节码后端上分别跑一遍。

第二个参数是最大步数，可省略：

```powershell
$root\Bin\RunScriptDelphi.exe `
  $root\Scripts\aa05_collatz.zps 2000000
```

## 批量运行 / 回归

```powershell
$root\Test-All.cmd
```

会分别跑 FPC / Lazarus / Delphi 的 215 条脚本，再跑 ShimGen、编辑器、HostDemo 冒烟；FPC 语法专项和字节码后端也包含在内。

