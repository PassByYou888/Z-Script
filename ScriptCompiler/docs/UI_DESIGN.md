# ZScript Editor Tool 界面设计说明

本文记录 ZScript Editor Tool 英文版独立模板（Z-Script 仓库 `ScriptCompiler/`，母体开发目录 `ScriptEngine/Tools/ScriptCompiler`）的界面结构、设计依据、主题 token、嵌入方式和验收方法；中文版是另一套独立模板 `ScriptCompiler_ZH/`（母体 `ScriptEngine/Tools/ScriptCompiler_ZH`），两者分目录、分工程、分可执行文件独立发布。

## 定位

ZScript Editor Tool 是 Lazarus + FPC 的 **可嵌入脚本编辑器工具**，用于开发者在自己的 Lazarus + FPC 项目中集成 ZScript 引擎、但宿主项目还没有脚本编译器/编辑器界面时，直接把完整编辑器嵌入宿主面板；同时保留独立运行/调试能力。界面按 Delphi IDE 与 Lazarus IDE 的代码编辑器工作流组织：编辑器区域保持最高注意力权重，补全、签名、悬停浮层靠近光标出现，右侧与底部面板承担搜索、结构、调试和诊断；右侧/底部均支持拖动 Splitter 调整空间。

**平台边界**：当前只有 **Lazarus + FPC（LCL + SynEdit）** 版本，**没有 Delphi / VCL 版本**；Delphi 应用不能直接引用本工具。

## 设计依据

开发过程中按项目既有的 LCL UI 规范逐项核对：控件积累与主题系统、深浅色设计、中文字体与界面排版、搜索与空态、UI 反模式与失败案例、菜单工具栏与右键菜单设计；同时对照既有 LCL SynEdit 脚本编辑器实现、`TSynFreePascalSyn` 高亮创建方式，以及补全/签名浮层的既有样式实践。

具体经验已沉淀在项目 UI 知识库中（窗口布局、主题 token、ClearType 字体平滑、OwnerDraw 状态栏、嵌入宿主约束与焦点时序等）；本文保留与工具源码一起公开发布的界面实现说明。

## 窗体与布局（全部来自 `ZScriptCompiler.Main.lfm`）

主窗体自上而下分为五层：

1. **品牌 / 主工具栏**
   - 左侧品牌：`ZScript Editor Tool`（强调色）+ `Lazarus · FPC 编辑器工具`（次要色）。
   - 右侧动作按钮：`打开`、`保存`、`▶ 运行 F9`（主按钮高亮）、`暂停 F4`、`停止`、`步入 F7`、`步过 F8`、`步出 ⇧F11`、`运行到光标`、`语法检查 F6`、`← 返回`。
   - 调试按钮在运行前禁用，运行后按状态启用。
2. **快捷提示 + 格式栏**
   - 左侧一行快捷键说明：`F9 运行 · F5 继续 · F7 步入 · F8 步过 · ⇧F11 步出 · F6 语法检查 · Ctrl+F9 断点 · Ctrl+Click 跳转 · Alt+Left 返回`。
   - 右侧三个下拉：`主题`（浅色/深色）、`字体`（Consolas / Cascadia Mono / Cascadia Code / JetBrains Mono / Lucida Console / Courier New / Microsoft YaHei UI，可追加）、`字号`（10–18，默认 12）。
3. **主工作区**
   - 左侧编辑区：`PanelEditorHost` + 编辑器标题条（文件名、`PascalScript · UTF-8 · 悬停看声明 · Ctrl+Click 跳转`）+ `SynEdit`。默认字体 Consolas 12pt，强制 ClearType 绘制，带行号 gutter、代码折叠槽、右边界线、当前行高亮。
   - 右侧栏（约 362px），左侧由 `SplitterRight`（7px 宽竖向拖条）与编辑区分隔，Tab 三页：
     - **全局搜索**：搜索框 +「清空」+ 搜索范围说明/命中统计（`LabelSearchSummary` 自动换行）+ owner-draw 结果列表（kind 徽章 + 标题 + 详情，文本按右边界裁剪并以 `...` 省略，双击跳转）。
     - **结构**：当前脚本单元/类/方法/全局变量大纲。
     - **调试**：当前调试状态、调用栈、局部变量、全局变量与字段摘要。
4. **底部输出区**
   - 与主工作区之间是 `SplitterBottom`（6px 高横向拖条），可上下拖动调整输出区高度。
   - Tab 两页：**输出**（脚本 `WriteLn` 日志与运行信息）、**语法诊断**（顶部摘要 + 诊断列表，双击定位）。
5. **状态栏**
   - 左侧状态文本、中间 `Ln X, Col Y`、右侧 `UTF-8 · LCL + FPC`。三个面板均设为 `psOwnerDraw`，由 `StatusBarDrawPanel` 使用当前色板绘制背景与文字，确保深色主题下状态栏文字可见。

6. **浮层（顶层面板，不占布局）**
   - `PanelCompletion`：成员补全。头部显示 `成员补全 · 接收者 : 类型`，右侧 `N / M 项`；列表每项有 `F`/`M`/`P`/`C` 等 kind 徽章、成员名、签名、继承/静态标签；底部操作提示。
   - `PanelSignature`：函数签名提示。标题 `签名提示 · 调用名 (序号/总数)`，自定义 `PaintBoxSig` 画出完整签名并高亮当前参数，底部显示 `参数 i/n：... · 方法 · 声明类 · 第 N 行`。
   - `PanelHover`：悬停声明提示。标题 `[method] 类型.方法`，三行正文：签名、位置/继承/静态/重载标记、Ctrl+Click 提示。

### 嵌入宿主示例（`examples/EmbedHost`）

`EmbedHost` 用 `.lfm` 定义宿主界面：顶部 `PanelTop` 放标题、`语法检查`、`运行脚本`、结果标签 `LabelRunResult`；下方 `PanelHost` 是空白容器，`FormCreate` 中通过 `TZScriptEditorTool.Attach(PanelHost)` 挂入整个 ZScript Editor Tool。宿主只负责外壳和调用公开 API，不复制编辑器 UI。

## 具体点击路径

- 体验 `.` 成员补全：启动后默认示例脚本已加载；在 `C` 后输入 `.`，出现 5 项（`Value`、`Bump`、`Add`、`BaseValue 继承`、`Describe 继承`）。
- 体验 `(` 签名提示：输入 `C.Add(`，出现签名并高亮 `A: Integer`；输入 `, ` 后高亮切到 `B: Integer`。
- 体验悬停提示：鼠标停在 `C.Describe` 的 `Describe` 上，出现 `[method] TBaseCounter.Describe`。
- 体验跳转/返回：按住 `Ctrl` 单击 `C.Add` 跳到第 22 行；点顶部「← 返回」或 `Alt+Left` 回到原位置。
- 体验运行：点顶部「▶ 运行 F9」或按 `F9`，底部「输出」显示示例脚本运行日志。
- 体验断点调试：点击左侧行号栏或按 `Ctrl+F9` 设置断点，点「▶ 运行 F9」；暂停后使用「步入 F7 / 步过 F8 / 步出 ⇧F11 / 运行到光标 / 暂停 F4」；右侧「调试」页查看调用栈与变量。
- 体验语法检查：点顶部「语法检查 F6」；底部切到「语法诊断」显示「语法检查：通过 · 0 处问题」；写入错误后再次检查（或直接按 F9），自动跳到第一处错误，诊断项显示 1 基行列并可双击定位。
- 体验全局搜索：右侧「全局搜索」框输入 `TDemoHost`，展示宿主类、构造、方法、属性及宿主类标记；输入 `Length` 可查内置函数；输入 `TCounter` 可查当前脚本符号；结果过长时在右边界内以 `...` 截断。
- 调整面板大小：拖动编辑器与右侧栏之间的竖向 Splitter，或工作区与底部输出之间的横向 Splitter。
- 切换主题：顶部「主题」下拉选「深色」/「浅色」，立即切换并写入配置。
- 切换字体字号：顶部「字体」「字号」下拉，立即应用到编辑器和输出区并写入配置。
- 嵌入宿主验证：运行 `EmbedHost.exe`：点顶部「语法检查」应在右侧显示「语法检查：通过」；点「运行脚本」应在右侧显示「宿主收到运行完成：成功，用时 N ms」；下方嵌入编辑器可正常拖 Splitter 和输入。

## 主题与颜色 token

所有颜色集中在 `ZScriptCompiler.Theme.pas`，主窗体不散落裸色值。`C(R,G,B)` 手动转换为 LCL 的 `$00BBGGRR`，不依赖 Windows 单元。

| Token | 浅色 | 深色 |
| --- | --- | --- |
| `Bg` | `#F3F5F9` | `#0B1120` |
| `Surface` | `#FFFFFF` | `#111A2E` |
| `Surface2` | `#F8FAFC` | `#17233C` |
| `Surface3` | `#EEF2F7` | `#1E2C48` |
| `Border` | `#CBD5E1` | `#334155` |
| `BorderSoft` | `#E2E8F0` | `#24324A` |
| `Text` | `#0F172A` | `#F1F5F9` |
| `Text2` | `#334155` | `#CBD5E1` |
| `Muted` | `#64748B` | `#94A3B8` |
| `Accent` | `#2563EB` | `#818CF8` |
| `AccentSoft` | `#DBEAFE` | `#1E2A4F` |
| `EditorBg` | `#FFFFFF` | `#111A2E` |
| `EditorText` | `#0F172A` | `#E2E8F0` |
| `EditorGutterBg` | `#F1F5F9` | `#0B1120` |
| `EditorGutterText` | `#64748B` | `#64748B` |
| `SynComment` | `#0F7B0F` | `#6A9955` |
| `SynKeyword` | `#000080` | `#C586C0` |
| `SynString` | `#1D4ED8` | `#CE9178` |
| `SynNumber` | `#7C3AED` | `#B5CEA8` |
| `SynDirective` | `#0E7490` | `#4EC9B0` |

### LCL 4.8 / SynEdit / ClearType 兼容处理

- `TSynGutter` 在该 LCL 版本没有可用的 `Font` 属性，工具不直接写 gutter 字体，行号字体跟随编辑器绘制。
- `TSynGutter.Color` 的 setter 不通知子部件重绘，导致深色主题下行号区仍为系统灰色 `clBtnFace`。`ApplyEditorTheme` 对 `Gutter.LineNumberPart.MarkupInfo.Background/Foreground` 以及其余 `Gutter.Parts[i].MarkupInfo.Background` 逐项赋值，修复行号区与折叠槽的深色背景。
- 字体毛糙/无 Windows 平滑问题：新增 `ApplyClearTypeRecursive` 与 `SetCanvasFont`，统一把窗口及子控件字体/画布字体的 `Quality` 设为 `fqClearType`（自测 `theme_font ... clear_type=True/True/True`）；主题/字体切换后重新应用。
- 全局搜索文字越界：`RefreshSearch` 缩短空态/无结果提示并把 `LabelSearchSummary` 设为自动换行；`ListSearchDrawItem` 计算右边界，使用 `FitTextToWidth` / `DrawClippedText`（Clipping + `EndEllipsis`）绘制标题与详情，徽章位置也受右边界约束。
- Splitter：`ZScriptCompiler.Main.lfm` 增加 `SplitterRight`（`Align=alRight`，7px）与 `SplitterBottom`（`Align=alBottom`，6px）；`PanelEditorHost`、`PanelBottom` 与 `PanelRight` 保留合理最小约束，供用户真实拖动调整空间。
- 嵌入窗体尺寸：`TCustomForm` 挂到宿主 `TWinControl` 时 LCL 的 `Align=alClient` 不可靠，且设计器 `Constraints.MinWidth/MinHeight` 会阻止缩到宿主大小。`TZScriptEditorTool.Attach` 保存并清零最小约束，内部 80 ms 定时器同步 `SetBounds(0, 0, Host.ClientWidth, Host.ClientHeight)`；`Detach` 恢复原边框/图标/约束。
- 嵌入焦点：宿主 `FormCreate` 期间不能 `SetFocus`（LCL 会抛 `Can not focus`）；`TZScriptEditorTool.FocusEditor` 仅在 `FForm.Showing and FForm.CanFocus` 时聚焦，示例宿主在 `FormShow` 中调用。
- 状态栏字体不可见：Windows 原生 `msctls_statusbar32` 不消费 `TStatusBar.Font.Color`，深色主题下文字仍按系统黑色绘制；`StatusBar` 三个面板在 `.lfm` 中设为 `psOwnerDraw` 并绑定 `OnDrawPanel = StatusBarDrawPanel`，以 `FPalette.Surface2` 填充背景、`FPalette.Text2` 绘制文字，同时切换主题后调用 `StatusBar.Invalidate`。自测新增 `statusbar_owner_draw=True` 断言。

## 控件清单（窗体文件）

- `TZScriptCompilerForm`（可 `Align=alClient` 嵌入宿主）
  - `PanelTop`：品牌、完整动作按钮组。
  - `PanelFormat`：快捷键提示、主题/字体/字号下拉。
  - `PanelWorkspace`：左侧 `PanelEditorHost` + `SynEdit`；右侧 `SplitterRight` + `PageRight`（`TabSearch` 全局搜索 / `TabOutline` 结构 / `TabDebug` 调试）。
  - `SplitterBottom`：工作区与底部的横向拖动条。
  - `PanelBottom`：`PageBottom`（`TabOutput` 输出 / `TabDiagnostics` 语法诊断）。
  - `StatusBar`：状态、光标位置、编码/框架；三面板 owner-draw，跟随明暗主题绘制。
  - 浮层：`PanelCompletion`（`ListBoxComp` owner-draw）、`PanelSignature`（`PaintBoxSig`）、`PanelHover`（`MemoHover`）。
- `TEmbedHostForm`（`examples/EmbedHost/EmbedHost.Main.lfm`）：`PanelTop`（`LabelHostTitle`、`BtnSyntax`、`BtnRun`、`LabelRunResult`）+ `PanelHost`（嵌入容器）。
- 所有布局控件与事件（`OnCreate`、`OnShow`、`OnKeyDown`、`OnKeyUp`、`OnMouseMove` 等）全部绑定在 `.lfm` 中，没有在主单元里动态创建主布局控件；嵌入包装只创建 `TZScriptCompilerForm` 实例并挂到宿主。

## 验收截图

浅色主题 · 嵌入宿主界面（`EmbedHost.exe`，编辑器完整填满 `PanelHost`，底部状态栏可见）：

![嵌入宿主](images/01-embed-host.png)

宿主点击「语法检查」后，结果标签显示「语法检查：通过」，编辑器底部显示「语法检查：通过 · 0 处问题」：

![嵌入宿主语法检查](images/02-embed-syntax.png)

宿主点击「运行脚本」后，`OnRunFinished` 回传「宿主收到运行完成：成功，用时 2 ms」：

![嵌入宿主运行完成](images/03-embed-run.png)

深色主题 · 状态栏修复后（`ZScriptCompiler.exe`，状态、光标位置与编码信息清晰可读）：

![深色主题状态栏](images/04-dark-statusbar.png)

英文版 · 浅色主题 + 全局搜索（单窗口客户区截图，`05-en-light-search.png`）：

![English light theme and global search](images/05-en-light-search.png)

英文版 · 深色主题（单窗口客户区截图，`06-en-dark-theme.png`）：

![English dark theme](images/06-en-dark-theme.png)

自测报告见 `selftest-report.txt`。

## 英文版布局与本地化设计（2026-12-28）

上一次交付为中文界面。本次按“英文文案更长、不得越界”的要求，对 `.lfm` 与 `.pas` 同时做布局和文案适配，结论如下：

- **双语文案策略**：主界面默认英文（`GEditorEnglish = True`，`FEnglish` 从 `Editor.Language` 读取，缺省 `en`）；`UiT(中文, English)` 统一处理所有动态文案。`ApplyLanguage` 负责静态控件与浮层初始文案，切语言时同时刷新语法检查、结构、搜索、运行状态、断点状态与窗口标题，避免残留上一种语言的结果。
- **工具栏宽度预算**：英文按钮按 `Caption` 实际长度重新排布，11 个按钮终点 x=1164，窗体最小宽度 1180；保留 16px 右侧余量。第二行重排为 `Language(772/62 + Combo 838/88)`、`Theme(940/42 + Combo 986/70)`、`Font(1068/34 + Combo 1106/140)`、`Size(1258/32 + Combo 1294/54)`，快捷键提示 `Width=720` 并保持 `akRight` 锚定。
- **右侧 362px 面板**：英文 `Search script and environment`、`Scope: script, loaded units, built-in and host symbols.` 与双语摘要 `5 result(s) · script/unit 5 · built-in 0 · host 0 · double-click to jump` 分两行显示；`LabelSearchScope`/`LabelSearchSummary` 高度 36px，`ListSearch` 从 Top=152 开始保留 376px 高度，`LabelDebugHelp` 高 64px、`MemoDebug` Top=136 高 392px。
- **搜索列表细节**：徽章宽度从 64px 放宽到 72px 以容纳 `Method / Property / Host / Built-in` 等英文徽章；标题与详情分别按 `FitTextToWidth` / `DrawClippedText` 裁剪并省略，绘制不越过列表右边界。
- **三个浮层**：成员补全宽 600px，签名提示宽 660px，声明悬停 500×124px（`MemoHover` 482×82）；英文标题如 `Signature · C.Add  (1/1)`、`Members · C : TCounter` 与参数提示均有足够宽度。
- **LCL 助记符陷阱**：`TLabel.Caption` 中裸 `&` 会被当作助记符，在界面上只显示下划线并吞掉字符（曾把 `Search script & environment` 显示成 `Search script _environment`，`Debug & Trace` 显示成 `Debug _Trace`）。英文标题不要使用裸 `&`，改为 `Search script and environment`、`Debug and Trace`；如确需显示 `&` 必须写 `&&` 或设置 `ShowAccelChar=False`。
- **下拉框本地化**：`ComboTheme` 原先在 `FormCreate` 里写死 `浅色/深色`，英文界面会暴露中文；`ApplyLanguage` 在 `FLoadingUI` 保护下重建为 `Light/Dark` 或 `浅色/深色`，并按 `FDarkTheme` 恢复 `ItemIndex`，避免触发主题切换重入。
- **平台字体**：英文界面仍使用 `Microsoft YaHei UI` 作为界面字体、`Consolas` 作为默认编辑器等宽字体；ClearType 递归设置不变，避免英文小字号发虚。
- **验收方式**：英文版通过标准导出/重写/编译流水线后，运行 `--selftest` 校验布局/补全/签名/悬停/跳转/搜索/语法检查/诊断行列/主题字体/调试/运行时报错定位；再启动英文版用单窗口 `PrintWindow` 截取客户区，人工检查亮色/暗色两套界面确认按钮、标签、搜索列表、状态栏均无文字越界。

## 已知限制

- 单缓冲区：跨单元符号只提示“声明位于单元 X 第 N 行”，不自动打开另一个文件。
- 语法检查使用引擎独立解析器，不携带宿主类型表；默认示例因此不直接声明宿主类型变量，宿主类仍可被运行时调用与全局搜索发现。
- 嵌入窗体的尺寸同步使用 80 ms 定时器（LCL `TCustomForm` 嵌入不自动响应宿主缩放），宿主拖动缩放时最多延迟约 80 ms 跟上。
- 搜索/结构/调试等辅助面板为工具级实现，接入宿主应用时可替换为富交互组件，但浮层、主题、设置持久化和引擎 API 调用方式可直接复用。
## IntelliSense stability fix (2026-12-29)

- **Safe release order**: when closing the member completion popup, hide `PanelCompletion` first, clear each `ListBoxComp.Items.Objects[i]` to nil, clear the list and reset `ItemIndex`, then free `FCompletion` last. This prevents owner-draw or list clearing from touching freed `TZPSMemberInfo` objects.
- **Mouse accept timing**: set `ListBoxComp.ClickOnSelChange := False` so accepting a member happens on mouse-up as a single OnClick instead of during selection change on mouse-down, avoiding focus/capture races. Focus returns to SynEdit and the next dot opens the next member list immediately.
- **UTF-8 caret column**: `EditorCharBeforeCaret` now converts `SynEdit.CaretX` with `CharColToByteCol(lineText, SynEdit.CaretX) - 1` before reading the character before the caret, so `.` and `(` after Chinese/full-width characters are detected correctly.
- **Owner-draw guard**: `ListBoxCompDrawItem` checks both `Objects[Index] = nil` and non-`TZPSMemberInfo` entries and draws such rows as plain text.
- **Regression coverage**: the Chinese template's `--selftest` adds chained completion checks (`P.` → select `Child` → `P.Child.` → `P.Child.(`, `P.Foo(` signature help, field chaining, prefix filtering) and passes; the English template and both PascalScriptStudio templates rebuild in Release and pass their existing selftests. Real-window testing on the Chinese debug build confirms clicking a member and typing another dot opens the next member list without crashing.
## Real-program parser recovery and status bar sync (2026-12-29)

- **Parser error recovery**: after an incomplete statement in a formal script, `FindDeclResync` used to jump back into a string literal containing spaces and loop forever; it is now a monotonic forward scanner that skips comments and string literals via `GetCommentEndPos` / `GetTextDeclEndPos` and matches only complete ASCII keywords. `GetWordEndPos` returns the full end of a string/comment token, and `ParseUnitTail` guarantees forward progress. This removed the GUI freeze users saw when typing `.` in real scripts.
- **Status bar cleanup**: owner-drawn status panels must be explicitly refreshed by every lint result, not only by the manual F6 jump path. `RunSyntaxCheck(False)` now always calls `SetStatus` on the clean branch and also refreshes the non-clean, non-jump branch; the diagnostic panel summary and the status bar can no longer disagree after an auto-lint recovers to clean.
- **Real GUI evidence**: full formal script (383 lines) loaded with exact clipboard sentinel verification; F6 jumped to line 356 column 3; typing `T.` on line 355 showed the 17/17 member list; prefix `ins` filtered to `Insert`; accepting showed the signature popup; completing `T.Insert(70);` passed syntax checking and the status bar showed the passing message.
## Library syntax checking and diagnostic navigation UX (2026-12-29)

- **Library/program split avoids false errors**: a clean `unit` library check leaves the caret where it is instead of jumping to the top; a `program` missing its main `begin` reports `program requires main begin block` and moves the caret to the 1-based error line/column. The old `external`/`forward` false “missing begin” came from the parser treating body-less declarations as method implementations needing a body; the fix is in the parser, not by hiding diagnostics in the UI.
- **Diagnostics keep 1-based positions**: library syntax errors (`unit_badbody`, `unit_ext_bad`, `unit_forward_bad`) return concrete line/column values and `F6` jumps there; diagnostic list, summary label and status bar stay consistent.
- **`uses` works in standalone library checks**: the host/tool passes the engine unit resolver into the standalone parser through `TZPSSyntaxCheck.OnGetFile`; a library that does `uses UVector;` and declares `TVector` no longer gets a false `var type invalidation`, matching the result when the library is included from a main program.
## Member popup focus guard and Backspace interaction fix (2026-12-29)

- **Popup list never steals keyboard focus**: set `ListBoxComp.TabStop := False` and bind `OnEnter` so that when the popup is visible and `SynEdit` is not focused, focus is returned immediately with `SynEdit.SetFocus`. Mouse click/drag selection and mouse-up acceptance still work, but list rows no longer show a focus rectangle and editing keys are no longer swallowed.
- **Backspace/Delete reach the editor**: `FormKeyDown` checks `SynEdit.Focused` first and restores focus if needed; while completion is open it forwards only `VK_UP/VK_DOWN/VK_RETURN/VK_TAB/VK_ESCAPE` to `SynEditKeyDown`, so other editing keys edit the text normally and refresh or close the popup.
- **Ctrl-chord stale popup state**: `SynEditKeyUp` no longer exits immediately on Ctrl/Alt. With completion open, Ctrl+Backspace / Ctrl+Delete recomputes completion at the new caret position and other modified keys close it; signature help is similarly re-evaluated or closed.
- **Regression acceptance**: the `--selftest` `completion_focus_guard` assertion checks `TabStop=False` and that `ActiveControl` is the editor; the real-window seven-scenario matrix passed (see README).