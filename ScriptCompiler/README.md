# ZScript Editor Tool（ZScriptCompiler）· 英文版独立模板 · Lazarus + FPC 可嵌入脚本编辑器工具

**已完成**：本工程是 Lazarus + FPC 的 **ZScript Editor Tool 英文版独立模板**，在 Z-Script 开源仓库中位于 `ScriptCompiler/`（母体开发目录 `ScriptEngine/Tools/ScriptCompiler`）。它与中文版独立模板 `ScriptCompiler_ZH/` 并列，两套模板各自拥有独立的源码、工程、文档与构建产物，可按宿主界面语言二选一集成。它既可独立运行脚本编辑器/编译器，也可通过 `ZScriptCompiler.Embed.TZScriptEditorTool` 嵌入其他 Lazarus + FPC 桌面应用。主界面全部采用 `.lfm` 窗体设计文件与 `.pas` 成对实现，没有在代码里直接拼接主布局。**默认英文界面**，可通过顶部 `Language` 下拉切换为中文；嵌入宿主也可设置 `TZScriptEditorTool.English`。

## 与中文版模板的关系

- 英文版（本目录 `ScriptCompiler/`）：默认英文界面，并保留顶部 `Language` 下拉切换中文，适合英文宿主或英文发布界面。
- 中文版（`ScriptCompiler_ZH/`）：固定中文界面的独立模板，适合中文宿主或直接作为中文脚本编辑器模板，工程入口为 `ZScriptCompilerZH.lpr`。
- 两者互不依赖，分别编译、分别发布；本文档只描述英文版模板。

## 这个工具是干什么的

面向**已经或准备在自己的 Lazarus + FPC 项目里集成 ZScript（PascalScript）引擎、但项目里还没有脚本编译器/编辑器界面**的开发者。宿主应用只需引用 `ZScriptCompiler.Embed` 并把编辑器挂到自己的面板中，就能直接获得类似 Delphi / Lazarus IDE 的脚本编辑体验：`.` 成员补全、`(` 函数签名提示、悬停声明、`Ctrl+Click` 跳转、语法检查与错误定位、断点/单步调试、全局符号搜索，以及明暗主题和字体切换；不需要自己从零实现脚本编辑器 UI。

工具本身不重新实现脚本引擎：补全、签名、跳转、符号搜索、语法检查与调试均调用现有 ZScript 引擎公开 API，本工具负责把结果呈现为可嵌入的编译器/编辑器界面。

> **平台边界（重要）**：当前**只有 Lazarus + FPC（LCL + SynEdit）版本，没有 Delphi / VCL 版本**。Delphi 项目不能直接引用本工具；如需 Delphi 版本，需要另建独立的 VCL 界面工程。

## 定位与两种使用方式

1. **独立工具**：直接运行 `ZScriptCompiler.exe`，用于编辑、语法检查、调试、运行 PascalScript 脚本。
2. **可嵌入组件**：其他 Lazarus + FPC 应用引用 `ZScriptCompiler.Embed` 单元，在自己的面板中创建并 `Attach` 编辑器；示例见 `examples\EmbedHost`。

核心能力：

- 输入 `.` 弹出成员补全（类、继承成员、静态/类成员、record 字段）。
- 输入 `(` 弹出函数签名提示，并高亮当前参数、显示参数序号与声明位置。
- 鼠标悬停显示符号声明、类型、继承/静态/重载标记。
- `Ctrl+Click` / 双击搜索结果跳转到声明，`Alt+Left` 返回跳转前位置。
- 断点、暂停、继续、步入、步过、步出、运行到光标和调试变量/调用栈查看。
- 语法检查与可双击定位的诊断列表；错误使用 1 基行列并自动把光标跳到错误位置，运行前也会先做同样检查，运行时报错同样尽量定位。
- 全局符号搜索：当前脚本声明、已加载单元、引擎内置函数、宿主函数/类/成员；结果列表按右边界裁剪并以省略号截断。
- 浅色 / 深色主题切换；状态栏三面板 owner-draw 绘制，深色下文字保持浅色高对比；等宽字体与字号切换，并持久化到本机配置。
- 默认英文界面，可在 `Language` 下拉切换 `English / 中文`；按钮、标签、浮层、搜索徽章与调试提示均随界面语言切换，设置同样持久化到本机配置。
- Windows ClearType 字体平滑；右侧、底部面板均带可真实拖动的 Splitter。
- 内置 `--selftest` 自测入口，无需手工点击即可验证主要能力。
- 嵌入包装提供公开脚本 API、诊断 API、运行完成事件 `OnRunFinished`，并自动适配宿主面板尺寸。

## 英文界面与双语切换（2026-12-28）

上一次交付为中文界面；本次改为**默认英文、可随时切回中文**的双语版本，重点处理英文文案更长带来的排版问题：

- 第一行工具栏 11 个按钮使用英文标签并重新分配宽度（`Open / Save / Run F9 / Pause F4 / Stop / Step Into F7 / Step Over F8 / Step Out ⇧F11 / Run to Cursor / Syntax Check F6 / ← Back`），按钮终点 x=1164，小于窗体最小宽度 1180。
- 第二行增加 `Language` 下拉（`English / 中文`），重排 `Theme / Font / Size` 标签与下拉框；快捷键提示缩短为 `F9 Run · F6 Syntax · F7/F8 Step · Ctrl+F9 Breakpoint · Ctrl+Click Declaration`。
- 右侧 Global Search / Outline / Debug 三个页签、搜索范围与摘要、调试帮助、编辑器元信息均按英文长度调整高度/宽度并保留换行；搜索列表徽章最大宽度放宽到 72px，详情文字仍按右边界省略截断。
- 成员补全浮层宽 600px，签名提示浮层宽 660px，声明悬停浮层 500×124px，英文标题与参数提示不再挤压或越界。
- 所有动态文案（运行/语法检查/调试状态、搜索结果计数与徽章、补全详情、签名提示、悬停声明）统一走 `UiT(中文, English)`；LCL 标签中的 `&` 会当助记符显示下划线，因此英文标题不使用裸 `&`（改为 `Search script and environment`、`Debug and Trace`）。
- 主题下拉项随语言切换为 `Light / Dark` 与 `浅色 / 深色`，索引保持不变；`Editor.Language` 持久化为 `en/zh`，默认 `en`。
- 嵌入组件 `TZScriptEditorTool` 新增公开属性 `English: Boolean`，宿主可显式指定界面语言。

英文版实测（标准 CodeBuilder 导出 → pmmake → PascalUnitRewriteTool → pmmake → Lazarus 编译 → `--selftest`）：`layout splitters_ok=True shortcut_anchor_right=True`，补全/签名/悬停/跳转/搜索/语法检查/诊断定位/主题字体/调试/运行时报错定位全部通过；英文实机截图见下方验收截图。

## 文件结构

- `ZScriptCompiler.lpr`：独立工具与自测入口。
- `ZScriptCompiler.lpi`：Lazarus 工程（LCL + SynEdit），由 `zscript.pms` 生成。
- `ZScriptCompiler.Main.lfm`：主窗体设计：工具栏、编辑器、右侧三页、底部输出/诊断、Splitter、补全/签名/悬停浮层。
- `ZScriptCompiler.Main.pas`：主逻辑：补全、签名、悬停、跳转、搜索、语法检查、调试、主题、嵌入公开 API、自测。
- `ZScriptCompiler.Embed.pas`：嵌入包装 `TZScriptEditorTool`（Attach/Detach/公开 API/OnRunFinished/尺寸同步）。
- `ZScriptCompiler.Theme.pas`：浅色/深色语义色板、编辑器高亮与控件样式。
- `ZScriptCompiler.Host.pas`：示例宿主类 `TDemoHost`。
- `ZScriptCompiler.HostWrapper.pas`：把 `TDemoHost` 注册给脚本引擎。
- `ScriptSymbolIndex.pas`：脚本结构大纲索引。
- `examples/EmbedHost/`：最小嵌入宿主示例（`.lpr/.lpi/.pas/.lfm`）。
- `docs/UI_DESIGN.md`：界面结构、设计依据、点击路径、主题 token。
- `docs/images/`：实机验收截图（单窗口 `PrintWindow` 截取）。
- `docs/selftest-report.txt`：最后一次 `--selftest` 报告。

## 嵌入其他宿主应用

在宿主工程中引入 `ZScriptCompiler.Embed.pas`（以及主编辑器单元），`uses` 加入 `ZScriptCompiler.Embed`：

```pascal
uses
  Classes, Forms, ZScriptCompiler.Embed;

type
  TMainForm = class(TForm)
    PanelHost: TPanel;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
  private
    FEditor: TZScriptEditorTool;
    procedure HandleRunFinished(Sender: TObject; ASucceeded: Boolean;
      AElapsedMs: Int64; const AErrorMessage: string);
  end;

procedure TMainForm.FormCreate(Sender: TObject);
begin
  FEditor := TZScriptEditorTool.Create(Self);
  FEditor.Attach(PanelHost);
  FEditor.OnRunFinished := @HandleRunFinished;
end;

procedure TMainForm.FormShow(Sender: TObject);
begin
  // 在宿主显示后再聚焦编辑器；宿主未显示时 FocusEditor 会安全跳过。
  FEditor.FocusEditor;
end;

procedure TMainForm.HandleRunFinished(Sender: TObject; ASucceeded: Boolean;
  AElapsedMs: Int64; const AErrorMessage: string);
begin
  // 接收运行完成事件：成功/用时/错误消息
end;
```

嵌入行为说明：

- `Attach(AHost)` 把内部 `TZScriptCompilerForm` 设为 `BorderStyle=bsNone`、挂到 `AHost`，并临时保存原边框、边框图标和最小尺寸约束；嵌入期间最小约束清零，避免小尺寸宿主被强制撑大。
- 内部定时器每 80 ms 检查并同步一次 `FForm.SetBounds(0, 0, FHost.ClientWidth, FHost.ClientHeight)`，宿主窗口缩放后编辑器自动跟随，不依赖 LCL 嵌入窗体的 `Align=alClient`。
- `Detach` 恢复独立窗体边框/图标/约束，并停止同步定时器；宿主销毁与 `Notification` 删除保护可避免悬空指针。
- 宿主 `FormCreate` 阶段不要直接 `SetFocus`（LCL 会抛 `Can not focus`）；在 `FormShow` 或宿主显示后调用 `FocusEditor`。

### 公开 API 摘要

- `Attach(AHost)` / `Detach`：嵌入到任意 `TWinControl` / 解除嵌入并恢复独立状态。
- `FocusEditor`：宿主已显示时聚焦到 `SynEdit`；未显示时安全跳过。
- `LoadScriptFile` / `SaveScriptFile`：读取/保存脚本文件。
- `LoadScriptText` / `ScriptText`：以文本加载/读取脚本。
- `CheckSyntax`：执行语法检查，返回是否通过。
- `DiagnosticCount` / `GetDiagnosticLine/Column/Message`：读取诊断条目（1 基行列）。
- `RunScript` / `IsRunning`：启动脚本运行 / 查询是否运行中。
- `OnRunFinished`：宿主事件 `(Sender, ASucceeded, AElapsedMs, AErrorMessage)`。
- `LastRunSucceeded` / `LastRunElapsedMs` / `LastRunErrorMessage`：最近一次运行结果。
- `DarkTheme` / `EditorFontName` / `EditorFontSizePt`：主题、编辑器字体与字号。
- `Form` / `HostControl` / `CurrentFileName`：访问内部编辑器窗体、宿主面板与当前文件名。

## 具体点击路径与快捷键

主窗口启动后默认加载示例脚本 `ZScriptEditorSample.zps`（未保存到磁盘，可另存）。

- 打开脚本：顶部工具栏「打开」。
- 保存脚本：顶部工具栏「保存」。
- 运行脚本：顶部工具栏「▶ 运行 F9」或按 `F9`；运行前自动做语法检查，有错直接跳到错误位置。
- 暂停 / 继续：顶部工具栏「暂停 F4」或按 `F4`；继续按 `F5`。
- 单步调试：「步入 F7」/ `F7`、「步过 F8」/ `F8`、「步出 ⇧F11」/ `Shift+F11`。
- 运行到光标：光标放到目标行，点顶部「运行到光标」。
- 断点：编辑器左侧行号栏点击，或按 `Ctrl+F9`。
- 语法检查：顶部「语法检查 F6」或按 `F6`；发现错误自动跳到第一处错误，底部「语法诊断」显示行列且可双击定位。
- 成员补全：在变量或类名后输入 `.`；`↑/↓` 选择，`Enter`/`Tab` 插入，`Esc` 关闭。
- 函数签名提示：在调用后输入 `(`；继续输入 `,` 后高亮会切到下一参数，`Esc` 关闭。
- 悬停提示：鼠标停在符号上；`Esc` 关闭。
- 跳转到声明：按住 `Ctrl` 单击符号；或双击「全局搜索」中的结果。
- 返回跳转前位置：顶部「← 返回」或 `Alt+Left`。
- 全局搜索：右侧「全局搜索」页搜索框输入关键字（如 `TDemoHost`、`Length`、`TCounter`）。
- 结构大纲：右侧「结构」页。
- 调试面板：右侧「调试」页。
- 调整右侧面板宽度：拖动编辑器与右侧页之间的竖向 Splitter。
- 调整底部面板高度：拖动工作区与底部输出/诊断页之间的横向 Splitter。
- 切换主题：顶部右侧「主题」下拉框：`浅色` / `深色`。
- 切换字体 / 字号：顶部右侧「字体」「字号」下拉框。
- 清除搜索关键字：搜索框右侧「清空」。

嵌入宿主示例 `EmbedHost.exe` 的顶部还有宿主自己的操作区：

- 点击「语法检查」：调用 `TZScriptEditorTool.CheckSyntax`，结果标签显示「语法检查：通过」或错误行列。
- 点击「运行脚本」：调用 `TZScriptEditorTool.RunScript`，完成后通过 `OnRunFinished` 更新为「宿主收到运行完成：成功，用时 N ms」。
- 下方 `PanelHost` 内为完整嵌入的 ZScript Editor Tool，可继续拖动其右侧/底部 Splitter。

## 构建方式

环境要求：**仅支持 Lazarus + FPC**（已在 Lazarus 4.x / FPC 3.2.2 / LCL 4.x / Win64 上验证），使用 LCL 与 SynEdit 包；**当前没有 Delphi / VCL 版本**。

在 Z-Script 仓库中，先在仓库根目录用 Z-PasMake 生成工程，再编译两个 Lazarus 工程：

```powershell
pmmake zscript.pms
lazbuild ScriptCompiler\ZScriptCompiler.lpi
lazbuild ScriptCompiler\examples\EmbedHost\EmbedHost.lpi
```

`zscript.pms` 会把输出写到仓库根目录的 `build/bin/laz/` 与 `build/units/`：

- 独立工具：`build/bin/laz/ZScriptCompiler.exe`
- 示例宿主：`build/bin/laz/EmbedHost.exe`
- 单元输出：`build/units/scriptcompiler_laz`、`build/units/embedhost_laz`

母体开发目录中的 `.lpi` 已包含相对搜索路径；如果开发环境的依赖根目录与工程相对路径不同，可在命令行追加 `-Fu` / `-Fi` 搜索路径，不要改工程文件。源码中的 `{$I Z.Define.inc}` 由工程的 include 搜索路径解析；导出到仓库时由标准发布工艺归一化为 `..\src\ZS.Define.inc`。

## 自测

```powershell
# 建议先把 exe 复制到本地目录再运行，避免直接通过网络共享启动 GUI 触发系统安全确认
Copy-Item build\bin\laz\ZScriptCompiler.exe "$env:TEMP\ZScriptCompiler.exe" -Force
& "$env:TEMP\ZScriptCompiler.exe" --selftest
Get-Content "$env:TEMP\ZScriptCompiler_selftest.txt"
```

说明：`--selftest` 会把报告写到 exe 同目录的 `ZScriptCompiler_selftest.txt`；运行后可将该报告同步回 `docs\selftest-report.txt`。

自测检查项：

1. 布局与 Splitter：右侧 7px Splitter、底部 6px Splitter、编辑器/右侧/底部面板尺寸与快捷键提示锚点。
2. `.` 成员补全（`C.` 应列出 `Value`、`Bump`、`Add`、`BaseValue`、`Describe`，含继承成员）。
3. `(` 签名提示（`C.Add(` 应出现 `function Add(A: Integer; B: Integer): Integer`，活动参数为第 1 个）。
4. 悬停提示（`C.Describe` 应解析到 `TBaseCounter.Describe`）。
5. 声明跳转（`C.Add(1, 2)` 应跳到第 22 行）。
6. 全局搜索：脚本符号 `TCounter`、内置函数 `Length`、宿主类 `TDemoHost`。
7. 语法检查：正常脚本 0 问题；注入 `if then` 错误后报告 1 处问题并定位到第 7 行第 1 列；注入 `procedur Run;`（无偏移声明错误回归）定位到第 4 行第 1 列，不再出现 0 行 0 列。
8. 运行前语法门禁：错误脚本按运行不会启动，直接跳转到错误行。
9. 运行时错误定位：语法检查通过后运行 `I := I div 0`，结束后定位到第 8 行第 3 列并显示 `division by zero`。
10. 浅色/深色主题与字体字号切换（含 `clear_type=True/True/True`、`statusbar_owner_draw=True` 校验）。
11. 断点 + 单步调试：一次断点暂停 + 一次单步暂停，脚本运行成功。

最近一次报告见 `docs\selftest-report.txt`，关键结果：

```text
editor_lines=86
layout splitters_ok=True right=7x564 bottom=1380x6 editor=1011x564 right_panel=362x564 bottom_panel=1380x200 shortcut_anchor_right=True
completion visible=True count=5 has_Bump=True
signature visible=True title=签名提示 · C.Add  (1/1) active_param=1
hover visible=True title=[method] TBaseCounter.Describe
find_declaration ok=True line=22 col=14 info=[method] TCounter.Add  function Add(A: Integer; B: Integer): Integer
search_script query=TCounter hits=5 found=True
search_builtin query=Length found=True
search_host query=TDemoHost found=True
outline items=13
syntax_clean issues=0 clean=True summary=语法检查：通过 · 0 处问题
syntax_error clean=False issues=1 first_line=7 first_col=1 caret_line=7 caret_col=1 details="then" expected
syntax_nooffset clean=False issues=1 first_line=4 first_col=1 caret_line=4 caret_col=1 details=dont identify :procedur
pre_run_syntax running=False issues=1 caret_line=7 caret_col=1
theme_font dark=True color_changed=True font=Courier New height=-19 clear_type=True/True/True statusbar_owner_draw=True ok=True
theme_restore dark=False font=Consolas height=-16
debug pauses=2 run_ok=True
runtime_error issues=1 line=8 col=3 caret_line=8 caret_col=3 details=division by zero
```

### 嵌入宿主实机验证（2026-12-27）

- `EmbedHost.exe` 正常启动并显示嵌入后的完整编辑器，无 `TCustomForm.SetFocus ... Can not focus` 异常。
- 宿主窗口 1216x799 时，`PanelHost` 为 1200x718，嵌入编辑器窗体同步为 1200x718，底部状态栏完整可见。
- 用 Win32 `MoveWindow` 把宿主改为 1000x700 后，`PanelHost` 与嵌入编辑器均自动变为 984x619。
- 拖动右侧 Splitter：`PanelEditorHost` 宽度从 831 变为 735；拖动底部 Splitter：编辑器高度从 402 变为 450、底部面板从 200 变为 152。
- 点击宿主「语法检查」：结果标签显示「语法检查：通过」。
- 点击宿主「运行脚本」：结果标签显示「宿主收到运行完成：成功，用时 2 ms」。
- 关闭宿主窗口后进程正常退出，无崩溃或弹窗。

## 引擎 API 对接关系

工具只调用现有脚本引擎公开 API，未在内部重新实现补全/签名/解析：

- `TZPascalScriptEngine.GetMemberCompletion(Source, Line, ByteCol)`：`.` 成员补全。
- `TZPascalScriptEngine.GetSignatureHelp(Source, Line, ByteCol)`：`(` 函数签名提示。
- `TZPascalScriptEngine.FindDeclaration(Source, Line, ByteCol)`：悬停、`Ctrl+Click`、搜索结果跳转。
- `TZPascalScriptEngine.SearchSymbols(Source, Query)`：全局搜索中的脚本符号。
- `TZPascalScriptEngine.CreateSyntaxCheck(Source)`：语法检查。
- `HostRegistry`：全局搜索中的宿主类/函数/属性/枚举。
- `TZPascalScriptEngine.Debugger` / `TZPSDebugger`：断点、单步、调用栈、局部与全局变量。

具体接口说明见仓库内 `src/` 单元接口及 `USAGE.md` 文档。

## 真实程序语法恢复与状态栏同步修复（2026-12-29）

- **正式程序语法错误后不再卡死**：修复引擎错误恢复扫描 `FindDeclResync`（改为单调前向扫描，跳过注释/字符串字面量），并让 `GetWordEndPos` 将字符串/注释作为不可拆分的完整 token；`ParseUnitTail` 增加强制前向进展保护。真实复杂脚本（多方法、record/class、`with`、含空格字符串、中文注释）在未完成输入状态下按 `.` 不再冻结界面。
- **状态栏与诊断结果保持同步**：自动语法检查恢复通过时始终更新状态栏（中英文按当前界面语言显示，英文为“Syntax check passed; no syntax errors found”）；非跳转模式发现问题时也刷新状态文字，不再残留上一次 `F6` 的错误消息。
- **真实 GUI 回归**：完整正式脚本加载 → `F6` 定位错误至第 356 行第 3 列 → 第 355 行输入 `T.` 弹出 17/17 成员 → 输入 `ins` 过滤 `Insert` → 回车接受并弹出 `procedure Insert(AKey: Integer)` 签名 → 补完 `T.Insert(70);` 后语法通过且状态栏显示通过。
- **已知能力边界**：数组字段（如 `T.Nodes.`）的下一级成员补全尚未实现，不会崩溃，但不会列出数组元素成员。

## 已知限制

0. **平台版本**：当前仅提供 Lazarus + FPC（LCL + SynEdit）版本，**没有 Delphi / VCL 版本**；Delphi 项目不能直接嵌入或编译本工具。
1. **单缓冲区**：跨单元声明跳转只显示“声明位于单元 X 第 N 行”，不会自动打开/切换另一个编辑页；可按需要扩展成多文档。
2. **语法检查与宿主类型**：`CreateSyntaxCheck` 使用独立解析器，不携带 `HostRegistry` 的宿主类型信息；脚本源码里直接声明宿主类型变量会被报 `var type invalidation`。因此默认示例脚本只使用 record 与本地类，宿主类 `TDemoHost` 仍会在运行时可用并可在全局搜索中查到。
3. **空壳脚本/声明区错误**：语法检查对声明区错误采用致命报告；方法体内错误可恢复到多条诊断。诊断行号/列号为 1 基，来自引擎 `TZPSSyntaxIssue`（无偏移诊断现由解析器当前 token 位置兜底）；工具同时防御 0 行 0 列旧诊断。运行时错误已支持映射回原始编辑器行并跳转，但无源码位置的错误（例如无位置信息的脚本异常）只显示消息不伪造行列。
4. **编辑器高亮器与状态栏**：使用 Lazarus 自带 `TSynFreePascalSyn`；LCL 4.8 下 `TSynGutter` 的字体属性不可用，且 `Gutter.Color` 不触发子部件重绘，工具通过逐部件设置 `MarkupInfo.Background/Foreground` 修复深色主题行号区配色。Windows 原生 `msctls_statusbar32` 不消费 `TStatusBar.Font.Color`，状态栏三面板统一设为 `psOwnerDraw`，由 `StatusBarDrawPanel` 按当前语义色板绘制背景、分隔线和文字，避免深色主题下状态栏文字不可见。
5. **嵌入窗体的尺寸同步**：LCL 的 `TCustomForm` 作为子窗体时 `Align=alClient` 不会可靠地自动跟随宿主面板，且窗体设计的 `Constraints.MinWidth/MinHeight` 会阻挡缩小。嵌入包装在 `Attach` 时保存并清零最小约束，用 80 ms 定时器显式同步 `SetBounds`；`Detach` 时恢复原独立窗体样式与约束。
6. **配置持久化**：主题、字体、字号与界面语言保存在 `GetAppConfigDir(False)\ZScriptCompiler.ini`（由 LCL 映射到当前用户的应用配置目录）；语言键为 `Editor.Language`，默认 `en`。

## 验收截图

英文版默认界面 · 浅色主题 + 全局搜索 `TCounter`（按钮/语言栏/搜索徽章与详情均无越界）：

![English light theme and global search](docs/images/05-en-light-search.png)

英文版 · 深色主题（Language/Theme 显示英文、全局搜索保持清晰、状态栏文字可读）：

![English dark theme](docs/images/06-en-dark-theme.png)

浅色主题 · 嵌入宿主（完整编辑器嵌在 `PanelHost` 中，底部状态栏完整可见；宿主示例界面为中文）：

![嵌入宿主](docs/images/01-embed-host.png)

宿主点击「语法检查」后，结果标签显示「语法检查：通过」：

![嵌入宿主语法检查](docs/images/02-embed-syntax.png)

宿主点击「运行脚本」后，`OnRunFinished` 回传「宿主收到运行完成：成功，用时 2 ms」：

![嵌入宿主运行完成](docs/images/03-embed-run.png)

深色主题 · 状态栏修复后（状态栏文字清晰可读）：

![深色主题状态栏](docs/images/04-dark-statusbar.png)
## Standalone library syntax-check fix (2026-12-29)

- **Classify the source form first**: a `unit` library is parsed and checked as a library unit and does not require a `program` entry point or main `begin`; a `program` still requires its main `begin` block and reports `program requires main begin block` at the corresponding line when missing.
- **Body-less declarations no longer look like a missing `begin`**: `external 'demo.dll' name 'Add';`, `forward;`, `abstract;` and class method implementations carrying these directives are treated as body-less declarations instead of reporting `method body expected`; multi-name class fields such as `X, Y: Integer;` are also supported.
- **Standalone `uses` resolution for libraries**: `TZPSSyntaxCheck` now exposes `OnGetFile`, and `CreateSyntaxCheck` wires it to `HandleGetFile`, so checking a library unit can read dependent units through the engine search path / `OnReadUnitText` instead of misreporting cross-unit types as invalid.
- **Verification**: a repro library (`uses UVector` + multi-field class + `forward` + `external`) passes real GUI `F6` with “Syntax check passed · 0 issues”; `--selftest` adds `syntax_library` and `syntax_program_nobegin`; 78 of 84 bundled sample libraries pass, while the 6 GenericLab libraries use `generic`/`specialize` syntax that standalone syntax checking does not yet expand (documented known limit).
## Completion popup focus guard and Backspace fix (2026-12-29)

- **Symptom**: after typing a dot to open the member completion popup, clicking or dragging on the popup list without accepting a member left the list focused; pressing Backspace then did nothing, the dot remained, and the popup stayed open. The list was a keyboard tab stop and stole focus from `SynEdit`.
- **Focus guard**: the popup list is now a pick-only list with `ListBoxComp.TabStop := False`; `ListBoxComp.OnEnter` immediately returns focus to `SynEdit` if the list is ever focused, while mouse click/drag selection and mouse-up accept behavior are preserved.
- **Editing-key fallback**: when completion is open, `FormKeyDown` first checks `SynEdit.Focused` and restores focus if needed, forwards only Up/Down/Enter/Tab/Esc to the existing navigation logic, and lets Backspace/Delete reach `SynEdit` instead of swallowing them. `SynEditKeyUp` now re-evaluates or closes completion and signature popups after Ctrl/Alt key chords, so Ctrl+Backspace / Ctrl+Delete cannot leave stale popup state.
- **Verification**: `--selftest` adds `completion_focus_guard tabstop_off=True active_is_editor=True`; a real-window seven-scenario interaction matrix passed: pure keyboard Backspace, click/drag list then Backspace, mouse-click accept, Esc then Backspace, filter then two Backspaces, arrow keys plus Enter accept, and `P.Foo(` signature popup then Backspace.