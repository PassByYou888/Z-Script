# ZScript Editor Tool 界面设计说明

本文记录 ZScript Editor Tool（Z-Script 仓库 `ScriptCompiler_ZH/`，母体开发目录 `ScriptEngine/Tools/ScriptCompiler_ZH`，中文版独立模板；英文版独立模板位于 `ScriptCompiler/`）的界面结构、设计依据、主题 token、嵌入方式和验收方法，方便宿主应用接入或继续扩展。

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
- 嵌入宿主验证：运行 `EmbedHostZH.exe`：点顶部「语法检查」应在右侧显示「语法检查：通过」；点「运行脚本」应在右侧显示「宿主收到运行完成：成功，用时 N ms」；下方嵌入编辑器可正常拖 Splitter 和输入。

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

浅色主题 · 嵌入宿主界面（`EmbedHostZH.exe`，编辑器完整填满 `PanelHost`，底部状态栏可见）：

![嵌入宿主](images/01-embed-host.png)

宿主点击「语法检查」后，结果标签显示「语法检查：通过」，编辑器底部显示「语法检查：通过 · 0 处问题」：

![嵌入宿主语法检查](images/02-embed-syntax.png)

宿主点击「运行脚本」后，`OnRunFinished` 回传「宿主收到运行完成：成功，用时 2 ms」：

![嵌入宿主运行完成](images/03-embed-run.png)

深色主题 · 状态栏修复后（`ZScriptCompilerZH.exe`，状态、光标位置与编码信息清晰可读）：

![深色主题状态栏](images/04-dark-statusbar.png)

自测报告见 `selftest-report.txt`。

## 已知限制

- 单缓冲区：跨单元符号只提示“声明位于单元 X 第 N 行”，不自动打开另一个文件。
- 语法检查使用引擎独立解析器，不携带宿主类型表；默认示例因此不直接声明宿主类型变量，宿主类仍可被运行时调用与全局搜索发现。
- 嵌入窗体的尺寸同步使用 80 ms 定时器（LCL `TCustomForm` 嵌入不自动响应宿主缩放），宿主拖动缩放时最多延迟约 80 ms 跟上。
- 搜索/结构/调试等辅助面板为工具级实现，接入宿主应用时可替换为富交互组件，但浮层、主题、设置持久化和引擎 API 调用方式可直接复用。
## IntelliSense 稳定性修复（2026-12-29）

- **安全释放顺序**：关闭成员补全浮层时先隐藏 `PanelCompletion`，把 `ListBoxComp.Items.Objects[i]` 置 nil 后清空列表并复位 `ItemIndex`，最后才 `FreeAndNil(FCompletion)`；避免清空/owner-draw 期间访问已释放的 `TZPSMemberInfo`。
- **鼠标点击时机**：`ListBoxComp.ClickOnSelChange := False`，鼠标改变选择时不立即触发 OnClick，只在鼠标抬起触发一次接受，避免按下即关闭浮层的焦点与捕获竞态；接受后焦点回到 SynEdit，可立刻继续输入点号。
- **UTF-8 光标列**：`EditorCharBeforeCaret` 用 `CharColToByteCol(lineText, SynEdit.CaretX) - 1` 取光标前字节，修复同一行前面有中文/全角字符时误读 `.`/`(`。
- **owner-draw 防护**：`ListBoxCompDrawItem` 同时判断 `Objects[Index] = nil` 与非 `TZPSMemberInfo`，空项按普通文本绘制。
- **回归覆盖**：`--selftest` 增加链式成员补全与括号回归（`P.` → 选 `Child` → `P.Child.` → `P.Child.(`、`P.Foo(` 签名、字段再点、前缀过滤）；真实窗口验证鼠标点击成员后立即打点可再次弹出下一级成员列表。
## 真实程序语法恢复与状态栏同步修复（2026-12-29）

- **解析器错误恢复**：正式程序出现未完成语句后，旧的 `FindDeclResync` 会跳回含空格的字符串字面量内部并永久循环；现改为单调前向扫描，用 `GetCommentEndPos`/`GetTextDeclEndPos` 整块跳过注释和字符串，仅匹配完整 ASCII 关键字。`GetWordEndPos` 返回字符串/注释完整末尾，`ParseUnitTail` 强制保证前向进展。这消除了正式脚本打点导致的界面冻结。
- **状态栏清理**：owner-draw 状态栏必须由每次语法检查结果显式刷新，不能只在手动 F6 跳转分支更新。`RunSyntaxCheck(False)` 的通过分支现在始终调用 `SetStatus`，非跳转的错误分支也会刷新文字；自动语法检查恢复通过后，底部诊断摘要与状态栏不会再出现一个显示通过、一个残留旧错误的分裂状态。
- **真实 GUI 证据**：严格加载 383 行完整正式脚本；F6 跳到第 356 行第 3 列；第 355 行真实输入 `T.` 弹出 17/17 成员；输入前缀 `ins` 过滤为 `Insert`；回车接受显示签名提示；补完 `T.Insert(70);` 后语法通过且状态栏显示通过文案。
## 纯库语法检查与诊断定位体验（2026-12-29）

- **库/主程序分流不弹假错误**：纯 `unit` 库检查通过时保持原光标位置，不跳文首；主程序缺少主 `begin` 时报告 `program requires main begin block` 并把光标定位到 1 基错误行/列。此前 `external`/`forward` 被误当作“需要 begin 的方法实现”，导致用户看到“没有 begin”的假错误，本轮在解析器层修正，不是用 UI 隐藏诊断。
- **诊断位置仍遵循 1 基行列**：库语法错误（如 `unit_badbody`、`unit_ext_bad`、`unit_forward_bad`）返回具体行列并在 `F6` 时跳转；错误文本、诊断摘要与状态栏三处保持一致。
- **独立库的 `uses` 也能检查**：宿主/工具通过 `TZPSSyntaxCheck.OnGetFile` 把引擎单元解析回调传入独立解析器，用户在纯库中 `uses UVector;` 并声明 `TVector` 时不会误报 `var type invalidation`，编辑体验与把库包含在主程序中的检查结果一致。
## 成员补全浮层焦点保护与退格交互修复（2026-12-29）

- **补全列表不抢键盘焦点**：`ListBoxComp.TabStop := False`，并绑定 `OnEnter`：补全浮层可见且 `SynEdit` 未聚焦时立即 `SynEdit.SetFocus`。列表仍可用鼠标点击/拖动选择，鼠标抬起时正常接受成员，但不会让列表项出现焦点虚线框或吞掉编辑键。
- **退格/删除键不再被浮层吞掉**：`FormKeyDown` 先检查 `SynEdit.Focused`，必要时归还焦点；补全打开时仅放行 `VK_UP/VK_DOWN/VK_RETURN/VK_TAB/VK_ESCAPE` 给 `SynEditKeyDown`，其余编辑键直接进入 `SynEdit` 正常删除字符并刷新/关闭补全浮层。
- **Ctrl 组合键后的旧浮层状态**：`SynEditKeyUp` 不再在遇到 Ctrl/Alt 时直接退出；补全打开时遇到 Ctrl+Backspace / Ctrl+Delete 会按新光标位置重算补全，否则关闭补全；签名提示打开时同理重算或关闭，避免旧状态残留。
- **回归验收**：`--selftest` 的 `completion_focus_guard` 断言列表 `TabStop=False` 且 `ActiveControl` 为编辑器；真实窗口七场景交互矩阵全部通过（详见 README）。