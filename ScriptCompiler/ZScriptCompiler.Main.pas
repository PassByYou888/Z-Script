unit ZScriptCompiler.Main;

{ ZScriptCompiler —— ZScript Editor Tool：可独立运行、也可被其他 Lazarus + FPC
  应用嵌入引用的脚本编辑器工具。

  设计目标：
  - 界面全部由 ZScriptCompiler.Main.lfm 流式加载，不在代码里拼主布局；
  - 主窗体可直接嵌入宿主的 TWinControl（见 ZScriptCompiler.Embed.TZScriptEditorTool）；
  - 以 Z.PascalScript 引擎的公开 API 驱动 IDE 能力：
      GetMemberCompletion  点号成员补全（类静态/实例、继承、record）
      GetSignatureHelp     左括号签名提示与活动参数
      FindDeclaration      悬停声明提示、Ctrl+Click 跳转
      SearchSymbols        当前脚本与已加载单元 / 宿主函数搜索
      CreateSyntaxCheck    语法检查与精确行列
      Debugger             断点、单步、继续、调用栈与变量检查
  - 浅色 / 深色主题与编辑器字体在运行时切换，并持久化到用户配置目录。 }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, ExtCtrls,
  ComCtrls, Types, LCLType, LazUTF8, SynEdit, SynEditMarks, SynEditTypes,
  SynHighlighterPas, SyncObjs, IniFiles,
  ZS.Core, ZS.PascalStrings, ZS.Status, ZS.ListEngine,
  ZS.PascalScript.Native, ZS.PascalScript.Engine, ZS.PascalScript.IntelliSense,
  ZS.PascalScript.Debugger, ZS.PascalScript.Generics, ZS.PascalScript.Parsing,
  ZS.PascalScript.SyntaxCheck,
  ZScriptCompiler.Theme, ZScriptCompiler.HostWrapper, ScriptSymbolIndex;

type
  { 单次脚本执行。解释器只能在一个线程进入，UI 只轮询状态。 }
  TScriptRunner = class(TThread)
  private
    FForm: TObject;
    FSucceeded: Boolean;
    FElapsedMs: Int64;
  protected
    procedure Execute; override;
  public
    constructor Create(AForm: TObject);
    property Succeeded: Boolean read FSucceeded;
    property ElapsedMs: Int64 read FElapsedMs;
  end;

  { 全局搜索列表的一行数据。Line/Col 为引擎的字节列与 1 基行号。 }
  TScriptSearchEntry = class
  public
    Title: string;
    Detail: string;
    Badge: string;
    Line: Integer;
    Col: Integer;
    OwnerUnit: string;
    constructor Create(const ATitle, ADetail, ABadge: string;
      ALine, ACol: Integer; const AUnitName: string);
  end;

  { 语法诊断列表的一行数据。 }
  TDiagEntry = class
  public
    Line: Integer;
    Column: Integer;
    MessageText: string;
    Fatal: Boolean;
    constructor Create(ALine, AColumn: Integer; const AMessage: string;
      AFatal: Boolean);
  end;

  TZScriptRunFinishedEvent = procedure(Sender: TObject; ASucceeded: Boolean;
    AElapsedMs: Int64; const AErrorMessage: string) of object;

  TZScriptCompilerForm = class(TForm)
    PanelTop: TPanel;
    LabelBrand: TLabel;
    LabelBrandSub: TLabel;
    BtnOpen: TButton;
    BtnSave: TButton;
    BtnRun: TButton;
    BtnPause: TButton;
    BtnStop: TButton;
    BtnStepInto: TButton;
    BtnStepOver: TButton;
    BtnStepOut: TButton;
    BtnRunToCursor: TButton;
    BtnSyntaxCheck: TButton;
    BtnBack: TButton;
    PanelFormat: TPanel;
    LabelShortcutHint: TLabel;
    LabelLanguage: TLabel;
    ComboLanguage: TComboBox;
    LabelTheme: TLabel;
    ComboTheme: TComboBox;
    LabelFont: TLabel;
    ComboFont: TComboBox;
    LabelFontSize: TLabel;
    ComboFontSize: TComboBox;
    StatusBar: TStatusBar;
    PanelWorkspace: TPanel;
    PanelBottom: TPanel;
    SplitterBottom: TSplitter;
    PageBottom: TPageControl;
    TabOutput: TTabSheet;
    PanelOutputBg: TPanel;
    MemoOutput: TMemo;
    TabDiagnostics: TTabSheet;
    PanelDiagBg: TPanel;
    PanelDiagHeader: TPanel;
    LabelDiagSummary: TLabel;
    ListDiagnostics: TListBox;
    PanelRight: TPanel;
    SplitterRight: TSplitter;
    PageRight: TPageControl;
    TabSearch: TTabSheet;
    PanelSearchBg: TPanel;
    LabelSearchCaption: TLabel;
    EditSymbolSearch: TEdit;
    BtnClearSearch: TButton;
    LabelSearchScope: TLabel;
    LabelSearchSummary: TLabel;
    ListSearch: TListBox;
    TabOutline: TTabSheet;
    PanelOutlineBg: TPanel;
    LabelOutlineCaption: TLabel;
    ListOutline: TListBox;
    TabDebug: TTabSheet;
    PanelDebugBg: TPanel;
    LabelDebugTitle: TLabel;
    LabelDebugState: TLabel;
    LabelDebugHelp: TLabel;
    MemoDebug: TMemo;
    PanelEditorHost: TPanel;
    PanelEditorHeader: TPanel;
    LabelEditorTitle: TLabel;
    LabelEditorMeta: TLabel;
    SynEdit: TSynEdit;
    PanelCompletion: TPanel;
    PanelCompHeader: TPanel;
    LabelCompTitle: TLabel;
    LabelCompCount: TLabel;
    ListBoxComp: TListBox;
    PanelCompFooter: TPanel;
    LabelCompFooter: TLabel;
    PanelSignature: TPanel;
    LabelSigTitle: TLabel;
    PaintBoxSig: TPaintBox;
    LabelSigDetail: TLabel;
    PanelHover: TPanel;
    LabelHoverTitle: TLabel;
    MemoHover: TMemo;
    OpenDialog: TOpenDialog;
    SaveDialog: TSaveDialog;
    TimerStatus: TTimer;
    TimerLint: TTimer;
    TimerSearch: TTimer;
    TimerHover: TTimer;
    TimerJump: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure BtnOpenClick(Sender: TObject);
    procedure BtnSaveClick(Sender: TObject);
    procedure BtnRunClick(Sender: TObject);
    procedure BtnPauseClick(Sender: TObject);
    procedure BtnStopClick(Sender: TObject);
    procedure BtnStepIntoClick(Sender: TObject);
    procedure BtnStepOverClick(Sender: TObject);
    procedure BtnStepOutClick(Sender: TObject);
    procedure BtnRunToCursorClick(Sender: TObject);
    procedure BtnSyntaxCheckClick(Sender: TObject);
    procedure BtnBackClick(Sender: TObject);
    procedure ComboLanguageChange(Sender: TObject);
    procedure ComboThemeChange(Sender: TObject);
    procedure ComboFontChange(Sender: TObject);
    procedure ComboFontSizeChange(Sender: TObject);
    procedure EditSymbolSearchChange(Sender: TObject);
    procedure BtnClearSearchClick(Sender: TObject);
    procedure ListSearchDblClick(Sender: TObject);
    procedure ListSearchDrawItem(Control: TWinControl; Index: Integer;
      ARect: TRect; State: TOwnerDrawState);
    procedure ListOutlineDblClick(Sender: TObject);
    procedure PageRightChange(Sender: TObject);
    procedure ListDiagnosticsDblClick(Sender: TObject);
    procedure SynEditChange(Sender: TObject);
    procedure SynEditKeyDown(Sender: TObject; var Key: Word;
      Shift: TShiftState);
    procedure SynEditKeyUp(Sender: TObject; var Key: Word;
      Shift: TShiftState);
    procedure SynEditMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure SynEditMouseMove(Sender: TObject; Shift: TShiftState;
      X, Y: Integer);
    procedure SynEditMouseLeave(Sender: TObject);
    procedure SynEditGutterClick(Sender: TObject; X, Y, ALine: Integer;
      AMark: TSynEditMark);
    procedure SynEditSpecialLineColors(Sender: TObject; Line: Integer;
      var Special: Boolean; var FG, BG: TColor);
    procedure SynEditStatusChange(Sender: TObject; Changes: TSynStatusChanges);
    procedure TimerStatusTimer(Sender: TObject);
    procedure TimerLintTimer(Sender: TObject);
    procedure TimerSearchTimer(Sender: TObject);
    procedure TimerHoverTimer(Sender: TObject);
    procedure TimerJumpTimer(Sender: TObject);
    procedure ListBoxCompDrawItem(Control: TWinControl; Index: Integer;
      ARect: TRect; State: TOwnerDrawState);
    procedure ListBoxCompDblClick(Sender: TObject);
    procedure PaintBoxSigPaint(Sender: TObject);
    procedure SplitterPaint(Sender: TObject);
    procedure StatusBarDrawPanel(AStatusBar: TStatusBar; Panel: TStatusPanel;
      const Rect: TRect);
  private
    FEngine: TZPascalScriptEngine;
    FHighlighter: TSynFreePascalSyn;
    FDebugger: TZPSDebugger;
    FRunner: TScriptRunner;
    { 本次运行使用的原始源码与泛型展开源码，用于把引擎返回的展开后行号
      映射回编辑器中的真实行号。 }
    FLastRunSrc: string;
    FLastRunExpandedSrc: string;
    FOutQueue: TPascalStringList;
    FLogLines: TPascalStringList;
    FOutLock: TCriticalSection;
    FOldStatusThreadID: Boolean;
    FClosing: Boolean;
    FPausedShown: Boolean;
    FTempBpLine: Integer;
    FBreakLines: array of Integer;

    { 主题 / 字体 / 文件状态 }
    FPalette: TCompilerPalette;
    FDarkTheme: Boolean;
    FEnglish: Boolean;
    FFontName: string;
    FFontSizePt: Integer;
    FLoadingUI: Boolean;
    FCurrentFile: string;
    FFileDirty: Boolean;

    { 符号索引 / 搜索 / 诊断 }
    FSymbolIndex: TScriptSymbolIndex;
    FIndexDirty: Boolean;
    FSearchEntries: TList;
    FDiagEntries: TList;

    { 成员补全与签名 }
    FCompletion: TZPSMemberCompletion;
    FCompPrefixLen: Integer;
    FSuppressKeyUp: Boolean;
    FSigOpen: Boolean;
    FSigSignature: string;
    FSigTitle: string;
    FSigDetail: string;
    FSigActiveParam: Integer;
    FSigParamText: string;

    { 声明悬停 / 跳转返回栈 }
    FHoverX: Integer;
    FHoverY: Integer;
    FBackLines: array of Integer;
    FBackCols: array of Integer;
    FPendingJumpLine: Integer;
    FPendingJumpCol: Integer;
    FPendingJumpStatus: string;
    FPendingJumpIsError: Boolean;

    { 自测模式 }
    FSelfTest: Boolean;
    FSelfTestStage: Integer;
    FSelfTestStageAt: TDateTime;
    FSelfTestPauses: Integer;
    FSelfTestRunOK: Boolean;
    FSelfTestReport: TStringList;
    FSelfTestOutputStart: Integer;

    { 宿主嵌入状态与最近一次运行结果 }
    FOnRunFinished: TZScriptRunFinishedEvent;
    FLastRunSucceeded: Boolean;
    FLastRunElapsedMs: Int64;
    FLastRunErrorMessage: string;

    function SettingsFileName: string;
    procedure LoadSettings;
    procedure SaveSettings;
    procedure ApplyVisualSettings(ADark: Boolean; const AFontName: string;
      AFontPt: Integer; ASave: Boolean);
    procedure ApplyTheme(const P: TCompilerPalette);
    procedure ApplyFont(const AFontName: string; AFontPt: Integer);
    procedure SetStatus(const AText: string; AError: Boolean = False);
    procedure ApplyLanguage;
    procedure UpdateCursorStatus;
    procedure UpdateWindowTitle;
    procedure LoadDefaultScript;
    procedure ConfigureUnitPaths(const AFile: string);
    function ResolveUnitName(const AUnitName: string;
      out AFileName: string): Boolean;
    function ReadUnitText(const AUnitName, AFileName: string;
      AText: TPascalStringList): Boolean;
    procedure PreloadGenericUnits(const ASource: string);
    function MapExpandedLine(const AOriginal, AExpanded: string;
      ALine: Integer): Integer;

    procedure InstallStatusHook;
    procedure UninstallStatusHook;
    procedure StatusHook(Text_: SystemString; const ID: Integer);
    procedure AppendLog(const Text_: SystemString; const ID: Integer);
    procedure AppendRawLog(const AText: string);
    procedure EngineOutput(const S: string);
    function StatusHost(AInstance: TObject;
      const AArgs: TZPSArgs): TZPSValue;
    procedure RefreshLogMemo;

    function CurrentSource: string;
    function CurrentUnitName: string;
    function CaretLineColumn(out ALine, AColumn: Integer): Boolean;
    function EditorCharBeforeCaret(out ACh: Char): Boolean;
    function ByteColAt(ALine, ACharCol: Integer): Integer;
    function CharColAt(ALine, AByteCol: Integer): Integer;
    procedure JumpToLineColumn(ALine, ACharCol: Integer;
      ARecordHistory: Boolean = False);
    procedure ApplyPendingJump;
    procedure PushBackHistory;
    function TryResolveDeclaration(ALine, AByteCol: Integer;
      out ATargetLine, ATargetCol: Integer; out AInfo: string): Boolean;
    procedure JumpToDeclarationAt(ALine, AByteCol: Integer;
      AFromMouse: Boolean = False);
    procedure BackToPrevious;

    { IntelliSense：成员补全 / 签名 }
    procedure CloseMemberCompletion;
    procedure CloseSignatureHelp;
    procedure UpdateMemberCompletionAtCaret;
    procedure UpdateSignatureAtCaret;
    procedure MoveCompletionSelection(ADelta: Integer);
    procedure AcceptCompletion;
    procedure ListBoxCompEnter(Sender: TObject);
procedure ListBoxCompClick(Sender: TObject);
    procedure TriggerIntelliSenseAtCaret;

    { 声明悬停 }
    procedure HideHover;
    procedure ShowHoverAtPoint(X, Y: Integer);
    procedure ShowHoverFor(ALine, AByteCol, AX, AY: Integer);

    { 语法检查 / 结构 / 全局搜索 }
    procedure ClearDiagEntries;
    function RunSyntaxCheck(AJumpToFirst: Boolean;
      ASwitchOnClean: Boolean = True): Boolean;
    procedure RefreshOutline;
    procedure ClearSearchEntries;
    procedure AddSearchEntry(const ATitle, ADetail, ABadge: string;
      ALine, ACol: Integer; const AUnitName: string;
      ASeen: TStringList);
    procedure AddSearchPlaceholder(const AText: string);
    procedure RefreshSearch;
    procedure AddBuiltinSearch(const AQuery: string; ASeen: TStringList;
      var AEnvCount: Integer);
    procedure AddHostSearch(const AQuery: string; ASeen: TStringList;
      var AHostCount: Integer);
    function BuildHostMethodSignature(AInfo: TZPSHostMethodInfo): string;
    function PendingSearchEntry: TScriptSearchEntry;

    { 调试运行 }
    function IsRunning: Boolean;
    procedure UpdateRunState;
    procedure RunCurrentScript;
    procedure StartDebugRun(ARunToLine: Integer);
    procedure FinishRun;
    procedure HandlePause(Sender: TObject; AReason: TZPSDebugPauseReason);
    procedure ShowPausedState;
    procedure DumpStack;
    procedure DumpVariables(const ATitle: string;
      AVars: TZPSDebugVariableList);
    procedure DumpInspector;
    procedure AppendDebug(const AText: string);
    function IsBreakLine(ALine: Integer): Boolean;
    function BreakLineIndex(ALine: Integer): Integer;
    procedure ToggleBreakLine(ALine: Integer);
    procedure UpdateBreakpointStatus;

    { 自测 }
    procedure SelfTestTick;
    procedure RunSelfTestChecks;
    procedure WriteSelfTestReport;
  public
    { 供独立入口与嵌入式宿主共用的程序化 API。 }
    procedure NoteRunFinished(ASucceeded: Boolean; AElapsedMs: Int64);
    function LoadScriptFile(const AFileName: string): Boolean;
    function SaveScriptFile(const AFileName: string): Boolean;
    function SetScriptText(const AText: string; const AFileName: string = ''): Boolean;
    function GetScriptText: string;
    function CheckSyntax: Boolean;
    procedure RunScript;
    procedure FocusEditor;
    procedure SetDarkTheme(AValue: Boolean);
    procedure SetEnglish(AValue: Boolean);
    procedure SetEditorFont(const AFontName: string; AFontSizePt: Integer);
    function GetDarkTheme: Boolean;
    function GetEnglish: Boolean;
    function GetEditorFontName: string;
    function GetEditorFontSizePt: Integer;
    function DiagnosticCount: Integer;
    function GetDiagnosticLine(AIndex: Integer): Integer;
    function GetDiagnosticColumn(AIndex: Integer): Integer;
    function GetDiagnosticMessage(AIndex: Integer): string;
    property CurrentFileName: string read FCurrentFile;
    property IsRunningScript: Boolean read IsRunning;
    property LastRunSucceeded: Boolean read FLastRunSucceeded;
    property LastRunElapsedMs: Int64 read FLastRunElapsedMs;
    property LastRunErrorMessage: string read FLastRunErrorMessage;
    property OnRunFinished: TZScriptRunFinishedEvent read FOnRunFinished
      write FOnRunFinished;
  end;

var
  ZScriptCompilerForm: TZScriptCompilerForm;

implementation

{$R *.lfm}

const
  CMaxLogLines = 4000;
  CMaxSearchResults = 300;
  CMaxBackHistory = 64;

  CBuiltinNames: array[0..27] of string = (
    'WriteLn', 'Length', 'Copy', 'Pos', 'IntToStr', 'StrToInt',
    'StrToFloat', 'FloatToStr', 'Format', 'Inc', 'Dec', 'SetLength',
    'High', 'Low', 'Ord', 'Chr', 'Round', 'Trunc', 'Abs', 'Sqr',
    'Sqrt', 'Trim', 'UpperCase', 'LowerCase', 'SameText', 'FreeAndNil',
    'VarToStr', 'StrToVar');
  CBuiltinSigs: array[0..27] of string = (
    'procedure WriteLn(const AValues: array of Variant)',
    'function Length(const AValue: Variant): Integer',
    'function Copy(const S: string; Index, Count: Integer): string',
    'function Pos(const Substr, S: string): Integer',
    'function IntToStr(Value: Int64): string',
    'function StrToInt(const S: string): Int64',
    'function StrToFloat(const S: string): Double',
    'function FloatToStr(Value: Double): string',
    'function Format(const Format: string; const AValues: array of Variant): string',
    'procedure Inc(var Value: Integer; Delta: Integer = 1)',
    'procedure Dec(var Value: Integer; Delta: Integer = 1)',
    'procedure SetLength(var AValue; ALength: Integer)',
    'function High(AValue: Variant): Integer',
    'function Low(AValue: Variant): Integer',
    'function Ord(Value: Variant): Integer',
    'function Chr(Value: Integer): Char',
    'function Round(Value: Double): Int64',
    'function Trunc(Value: Double): Int64',
    'function Abs(Value: Variant): Variant',
    'function Sqr(Value: Double): Double',
    'function Sqrt(Value: Double): Double',
    'function Trim(const S: string): string',
    'function UpperCase(const S: string): string',
    'function LowerCase(const S: string): string',
    'function SameText(const S1, S2: string): Boolean',
    'procedure FreeAndNil(var AObject)',
    'function VarToStr(const Value: Variant): string',
    'function StrToVar(const S: string): Variant');

  CDefaultScript =
    'unit ZScriptEditorSample;' + LineEnding +
    '' + LineEnding +
    'interface' + LineEnding +
    '' + LineEnding +
    'type' + LineEnding +
    '  TTask = record' + LineEnding +
    '    Title: string;' + LineEnding +
    '    Priority: Integer;' + LineEnding +
    '  end;' + LineEnding +
    '' + LineEnding +
    '  TBaseCounter = class' + LineEnding +
    '  public' + LineEnding +
    '    BaseValue: Integer;' + LineEnding +
    '    constructor Create(AValue: Integer);' + LineEnding +
    '    function Describe: string;' + LineEnding +
    '  end;' + LineEnding +
    '' + LineEnding +
    '  TCounter = class(TBaseCounter)' + LineEnding +
    '  public' + LineEnding +
    '    Value: Integer;' + LineEnding +
    '    procedure Bump(ADelta: Integer);' + LineEnding +
    '    function Add(A, B: Integer): Integer;' + LineEnding +
    '    class function Twice(A: Integer): Integer;' + LineEnding +
    '  end;' + LineEnding +
    '' + LineEnding +
    'var' + LineEnding +
    '  Total: Integer;' + LineEnding +
    '' + LineEnding +
    'procedure Run;' + LineEnding +
    '' + LineEnding +
    'implementation' + LineEnding +
    '' + LineEnding +
    'constructor TBaseCounter.Create(AValue: Integer);' + LineEnding +
    'begin' + LineEnding +
    '  BaseValue := AValue;' + LineEnding +
    'end;' + LineEnding +
    '' + LineEnding +
    'function TBaseCounter.Describe: string;' + LineEnding +
    'begin' + LineEnding +
    '  Result := ''base='' + IntToStr(BaseValue);' + LineEnding +
    'end;' + LineEnding +
    '' + LineEnding +
    'procedure TCounter.Bump(ADelta: Integer);' + LineEnding +
    'begin' + LineEnding +
    '  Value := Value + ADelta;' + LineEnding +
    'end;' + LineEnding +
    '' + LineEnding +
    'function TCounter.Add(A, B: Integer): Integer;' + LineEnding +
    'begin' + LineEnding +
    '  Result := A + B;' + LineEnding +
    'end;' + LineEnding +
    '' + LineEnding +
    'class function TCounter.Twice(A: Integer): Integer;' + LineEnding +
    'begin' + LineEnding +
    '  Result := A * 2;' + LineEnding +
    'end;' + LineEnding +
    '' + LineEnding +
    'procedure Run;' + LineEnding +
    'var' + LineEnding +
    '  C: TCounter;' + LineEnding +
    '  I: Integer;' + LineEnding +
    '  Task: TTask;' + LineEnding +
    'begin' + LineEnding +
    '  C := TCounter.Create(0);' + LineEnding +
    '  C.Value := 10;' + LineEnding +
    '  Total := 0;' + LineEnding +
    '' + LineEnding +
    '  for I := 1 to 3 do' + LineEnding +
    '  begin' + LineEnding +
    '    C.Bump(I);' + LineEnding +
    '    Total := Total + C.Value;' + LineEnding +
    '  end;' + LineEnding +
    '' + LineEnding +
    '  Task.Title := ''script-template'';' + LineEnding +
    '  Task.Priority := 2;' + LineEnding +
    '' + LineEnding +
    '  WriteLn(''Twice(6)='' + IntToStr(TCounter.Twice(6)));' + LineEnding +
    '  WriteLn(''C.Add(1,2)='' + IntToStr(C.Add(1, 2)));' + LineEnding +
    '  WriteLn(''C.Describe='' + C.Describe);' + LineEnding +
    '  WriteLn(''Total='' + IntToStr(Total));' + LineEnding +
    '  WriteLn(''Task='' + Task.Title + ''/'' + IntToStr(Task.Priority));' + LineEnding +
    '' + LineEnding +
    '  C.Free;' + LineEnding +
    'end;' + LineEnding +
    '' + LineEnding +
    'end.';

{ -----------------------------------------------------------------------------
  界面语言（默认英文，可切换中文）
  ----------------------------------------------------------------------------- }

var
  GEditorEnglish: Boolean = True;

function UiT(const AZh, AEn: string): string; inline;
begin
  if GEditorEnglish then
      Result := AEn
  else
      Result := AZh;
end;

{ -----------------------------------------------------------------------------
  基础类型
  ----------------------------------------------------------------------------- }

constructor TScriptRunner.Create(AForm: TObject);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FForm := AForm;
  FSucceeded := False;
  FElapsedMs := 0;
end;

procedure TScriptRunner.Execute;
var
  started: TDateTime;
begin
  started := Now;
  FSucceeded := TZScriptCompilerForm(FForm).FEngine.Run('Run');
  FElapsedMs := Round((Now - started) * 86400000);
  TZScriptCompilerForm(FForm).NoteRunFinished(FSucceeded, FElapsedMs);
end;

constructor TScriptSearchEntry.Create(const ATitle, ADetail, ABadge: string;
  ALine, ACol: Integer; const AUnitName: string);
begin
  inherited Create;
  Title := ATitle;
  Detail := ADetail;
  Badge := ABadge;
  Line := ALine;
  Col := ACol;
  OwnerUnit := AUnitName;
end;

constructor TDiagEntry.Create(ALine, AColumn: Integer; const AMessage: string;
  AFatal: Boolean);
begin
  inherited Create;
  Line := ALine;
  Column := AColumn;
  MessageText := AMessage;
  Fatal := AFatal;
end;

{ -----------------------------------------------------------------------------
  通用小工具
  ----------------------------------------------------------------------------- }

function IsIdentChar(C: Char): Boolean;
begin
  Result := C in ['A'..'Z', 'a'..'z', '0'..'9', '_'];
end;

function IsModifierKey(Key: Word): Boolean;
begin
  Result := Key in [16, 17, 18, 160, 161, 162, 163, 164, 165];
end;

function MatchesPrefix(const AName, APrefix: string): Boolean;
begin
  Result := (APrefix = '') or
    ((Length(AName) >= Length(APrefix)) and
     SameText(Copy(AName, 1, Length(APrefix)), APrefix));
end;

function ContainsTextLoose(const AText, AQuery: string): Boolean;
begin
  Result := (AQuery = '') or
    (Pos(LowerCase(AQuery), LowerCase(AText)) > 0);
end;

procedure ApplyClearTypeRecursive(AControl: TControl);
var
  i: Integer;
begin
  if AControl = nil then
      Exit;
  { SynEdit 默认把字体质量设为 fqNonAntialiased，且各控件多为 ParentFont=False；
    统一显式指定 ClearType，避免编辑器与面板文字出现锯齿。 }
  AControl.Font.Quality := fqClearType;
  if AControl is TWinControl then
    for i := 0 to TWinControl(AControl).ControlCount - 1 do
        ApplyClearTypeRecursive(TWinControl(AControl).Controls[i]);
end;

procedure SetCanvasFont(ACanvas: TCanvas; const AName: string; AHeight: Integer;
  AStyle: TFontStyles; AColor: TColor);
begin
  ACanvas.Font.Name := AName;
  ACanvas.Font.Height := AHeight;
  ACanvas.Font.Style := AStyle;
  ACanvas.Font.Color := AColor;
  ACanvas.Font.Quality := fqClearType;
end;

function FitTextToWidth(ACanvas: TCanvas; const AText: string;
  AMaxWidth: Integer): string;
var
  s: string;
  n: Integer;
begin
  Result := AText;
  if (AText = '') or (AMaxWidth <= 0) then
      Exit;
  if ACanvas.TextWidth(AText) <= AMaxWidth then
      Exit;
  if ACanvas.TextWidth('...') > AMaxWidth then
  begin
    Result := '';
    Exit;
  end;
  s := AText;
  n := UTF8Length(s);
  while (n > 0) and (ACanvas.TextWidth(UTF8Copy(s, 1, n) + '...') > AMaxWidth) do
      Dec(n);
  Result := UTF8Copy(s, 1, n) + '...';
end;

procedure DrawClippedText(ACanvas: TCanvas; const ARect: TRect;
  const AText: string; AEndEllipsis: Boolean = True;
  AWordWrap: Boolean = False);
var
  st: TTextStyle;
begin
  if (ACanvas = nil) or (AText = '') or
     (ARect.Right <= ARect.Left) or (ARect.Bottom <= ARect.Top) then
      Exit;
  st := ACanvas.TextStyle;
  st.Alignment := taLeftJustify;
  st.Layout := tlTop;
  st.SingleLine := not AWordWrap;
  st.Clipping := True;
  st.ExpandTabs := True;
  st.ShowPrefix := False;
  st.WordBreak := AWordWrap;
  st.Opaque := False;
  st.SystemFont := False;
  st.RightToLeft := False;
  st.EndEllipsis := AEndEllipsis and (not AWordWrap);
  ACanvas.TextRect(ARect, ARect.Left, ARect.Top, AText, st);
end;

function MemberKindName(AKind: TZPSMemberKind): string;
begin
  case AKind of
    zmkField: Result := UiT('字段', 'field');
    zmkProperty: Result := UiT('属性', 'property');
    zmkMethod: Result := UiT('方法', 'method');
    zmkConstructor: Result := UiT('构造', 'constructor');
    zmkDestructor: Result := UiT('析构', 'destructor');
    zmkType: Result := UiT('类型', 'type');
    zmkConst: Result := UiT('常量', 'const');
  else
    Result := UiT('成员', 'member');
  end;
end;

function MemberKindBadge(AKind: TZPSMemberKind): string;
begin
  case AKind of
    zmkField: Result := 'F';
    zmkProperty: Result := 'P';
    zmkMethod: Result := 'M';
    zmkConstructor: Result := 'C';
    zmkDestructor: Result := 'D';
    zmkType: Result := 'T';
    zmkConst: Result := 'K';
  else
    Result := '·';
  end;
end;

function SymbolKindBadge(AKind: TZPSSymbolKind): string;
begin
  case AKind of
    zskProcedure: Result := UiT('过程', 'Proc');
    zskFunction: Result := UiT('函数', 'Func');
    zskMethod: Result := UiT('方法', 'Method');
    zskConstructor: Result := UiT('构造', 'Ctor');
    zskDestructor: Result := UiT('析构', 'Dtor');
    zskProperty: Result := UiT('属性', 'Prop');
    zskField: Result := UiT('字段', 'Field');
    zskVariable: Result := UiT('变量', 'Var');
    zskParameter: Result := UiT('参数', 'Param');
    zskLocal: Result := UiT('局部', 'Local');
    zskConstant: Result := UiT('常量', 'Const');
    zskType: Result := UiT('类型', 'Type');
    zskClass: Result := UiT('类', 'Class');
    zskRecord: Result := UiT('记录', 'Record');
    zskEnum: Result := UiT('枚举', 'Enum');
    zskUnit: Result := UiT('单元', 'Unit');
  else
    Result := UiT('符号', 'Symbol');
  end;
end;

function ValueKindName(AKind: TZPSValueKind): string;
begin
  case AKind of
    zvVoid: Result := 'void';
    zvInteger: Result := 'Integer';
    zvFloat: Result := 'Double';
    zvBoolean: Result := 'Boolean';
    zvString: Result := 'string';
    zvObject: Result := 'TObject';
    zvVariant: Result := 'Variant';
  else
    Result := 'Variant';
  end;
end;

function BadgeColorFor(const P: TCompilerPalette; const ABadge: string): TColor;
begin
  if (ABadge = '类') or (ABadge = '类型') or (ABadge = '记录') or
     (ABadge = '枚举') or (ABadge = 'Class') or (ABadge = 'Type') or
     (ABadge = 'Record') or (ABadge = 'Enum') or (ABadge = 'T') then
    Result := P.Info
  else if (ABadge = '函数') or (ABadge = '过程') or (ABadge = '方法') or
          (ABadge = 'Func') or (ABadge = 'Proc') or (ABadge = 'Method') or
          (ABadge = 'M') then
    Result := P.Accent
  else if (ABadge = '构造') or (ABadge = 'C') or (ABadge = '宿主类') or
          (ABadge = 'Ctor') or (ABadge = 'Host') then
    Result := P.Success
  else if (ABadge = '属性') or (ABadge = 'P') or (ABadge = '字段') or
          (ABadge = 'F') or (ABadge = 'Prop') or (ABadge = 'Field') or
          (ABadge = 'Property') then
    Result := P.Warning
  else
    Result := P.Muted;
end;

function CharColToByteCol(const ALine: string; ACharCol: Integer): Integer;
var
  i, chars: Integer;
  b: Byte;
begin
  if ACharCol <= 1 then
    Exit(1);
  i := 1;
  chars := 1;
  while (i <= Length(ALine)) and (chars < ACharCol) do
  begin
    b := Ord(ALine[i]);
    if (b and $80) = 0 then
      Inc(i)
    else if (b and $E0) = $C0 then
      Inc(i, 2)
    else if (b and $F0) = $E0 then
      Inc(i, 3)
    else
      Inc(i, 4);
    Inc(chars);
  end;
  if i < 1 then
    i := 1;
  if i > Length(ALine) + 1 then
    i := Length(ALine) + 1;
  Result := i;
end;

function ByteColToCharCol(const ALine: string; AByteCol: Integer): Integer;
var
  i, chars: Integer;
  b: Byte;
begin
  if AByteCol <= 1 then
    Exit(1);
  i := 1;
  chars := 1;
  while (i < AByteCol) and (i <= Length(ALine)) do
  begin
    b := Ord(ALine[i]);
    if (b and $80) = 0 then
      Inc(i)
    else if (b and $E0) = $C0 then
      Inc(i, 2)
    else if (b and $F0) = $E0 then
      Inc(i, 3)
    else
      Inc(i, 4);
    Inc(chars);
  end;
  Result := chars;
  if Result < 1 then
      Result := 1;
end;

procedure LineColAtBytePos(const ASrc: string; APos: Integer;
  out ALine, ACol: Integer);
{ 与引擎 ZPS_Text_Pos_To_Line_Col 相同的 UTF-8 字节偏移换算，供工具对
  0 行/0 列的旧诊断做兜底修复。 }
var
  i, limit: Integer;
  ch: Char;
begin
  ALine := 1;
  ACol := 1;
  if ASrc = '' then
      Exit;
  limit := APos;
  if limit < 1 then
      limit := 1;
  if limit > Length(ASrc) then
      limit := Length(ASrc);
  for i := 1 to limit - 1 do
  begin
    ch := ASrc[i];
    if ch = #10 then
    begin
      Inc(ALine);
      ACol := 1;
    end
    else if ch <> #13 then
        Inc(ACol);
  end;
end;

function ExtractUnitName(const ASource: string): string;
var
  lines: TStringList;
  i: Integer;
  s, low: string;
begin
  Result := '';
  lines := TStringList.Create;
  try
    lines.Text := ASource;
    for i := 0 to lines.Count - 1 do
    begin
      s := Trim(lines[i]);
      if s = '' then
          Continue;
      if (Copy(s, 1, 2) = '//') or (Copy(s, 1, 1) = '{') then
          Continue;
      low := LowerCase(s);
      if Copy(low, 1, 5) = 'unit ' then
        begin
          Result := Trim(Copy(s, 6, MaxInt));
          if Pos(';', Result) > 0 then
            Result := Trim(Copy(Result, 1, Pos(';', Result) - 1));
          Exit;
        end;
      if Copy(low, 1, 8) = 'program ' then
        begin
          Result := Trim(Copy(s, 9, MaxInt));
          if Pos(';', Result) > 0 then
            Result := Trim(Copy(Result, 1, Pos(';', Result) - 1));
          Exit;
        end;
      Break;
    end;
  finally
    lines.Free;
  end;
end;

{ -----------------------------------------------------------------------------
  窗体创建 / 设置 / 主题
  ----------------------------------------------------------------------------- }

function TZScriptCompilerForm.SettingsFileName: string;
begin
  Result := IncludeTrailingPathDelimiter(GetAppConfigDir(False)) +
    'ZScriptCompiler.ini';
end;

procedure TZScriptCompilerForm.LoadSettings;
var
  ini: TIniFile;
  lang: string;
begin
  FDarkTheme := False;
  FEnglish := True;
  FFontName := 'Consolas';
  FFontSizePt := 12;
  try
    ForceDirectories(GetAppConfigDir(False));
    ini := TIniFile.Create(SettingsFileName);
    try
      FDarkTheme := ini.ReadBool('Editor', 'DarkTheme', False);
      FFontName := ini.ReadString('Editor', 'FontName', 'Consolas');
      FFontSizePt := ini.ReadInteger('Editor', 'FontSizePt', 12);
      lang := ini.ReadString('Editor', 'Language', 'en');
      FEnglish := not SameText(lang, 'zh');
    finally
      ini.Free;
    end;
  except
    { 设置文件不可写时使用默认值，不影响工具启动。 }
  end;
  if Trim(FFontName) = '' then
      FFontName := 'Consolas';
  if (FFontSizePt < 9) or (FFontSizePt > 24) then
      FFontSizePt := 12;
end;

procedure TZScriptCompilerForm.SaveSettings;
var
  ini: TIniFile;
begin
  try
    ForceDirectories(GetAppConfigDir(False));
    ini := TIniFile.Create(SettingsFileName);
    try
      ini.WriteBool('Editor', 'DarkTheme', FDarkTheme);
      ini.WriteString('Editor', 'FontName', FFontName);
      ini.WriteInteger('Editor', 'FontSizePt', FFontSizePt);
      if FEnglish then
          ini.WriteString('Editor', 'Language', 'en')
      else
          ini.WriteString('Editor', 'Language', 'zh');
    finally
      ini.Free;
    end;
  except
    { 持久化失败不影响当前会话。 }
  end;
end;

procedure TZScriptCompilerForm.ApplyLanguage;
var
  oldLoadingUI: Boolean;
begin
  GEditorEnglish := FEnglish;
  if ComboLanguage <> nil then
  begin
    if FEnglish then
        ComboLanguage.ItemIndex := 0
    else
        ComboLanguage.ItemIndex := 1;
  end;
  if ComboTheme <> nil then
  begin
    oldLoadingUI := FLoadingUI;
    FLoadingUI := True;
    try
      ComboTheme.Items.BeginUpdate;
      try
        ComboTheme.Items.Clear;
        ComboTheme.Items.Add(UiT('浅色', 'Light'));
        ComboTheme.Items.Add(UiT('深色', 'Dark'));
        ComboTheme.ItemIndex := Ord(FDarkTheme);
      finally
        ComboTheme.Items.EndUpdate;
      end;
    finally
      FLoadingUI := oldLoadingUI;
    end;
  end;

  LabelBrand.Caption := 'ZScript Editor Tool';
  LabelBrandSub.Caption := UiT('Lazarus · FPC 编辑器工具',
    'Lazarus · FPC Editor Tool');
  BtnOpen.Caption := UiT('打开', 'Open');
  BtnSave.Caption := UiT('保存', 'Save');
  BtnRun.Caption := UiT('▶ 运行 F9', '▶ Run F9');
  BtnPause.Caption := UiT('暂停 F4', 'Pause F4');
  BtnStop.Caption := UiT('停止', 'Stop');
  BtnStepInto.Caption := UiT('步入 F7', 'Step Into F7');
  BtnStepOver.Caption := UiT('步过 F8', 'Step Over F8');
  BtnStepOut.Caption := UiT('步出 ⇧F11', 'Step Out ⇧F11');
  BtnRunToCursor.Caption := UiT('运行到光标', 'Run to Cursor');
  BtnSyntaxCheck.Caption := UiT('语法检查 F6', 'Syntax Check F6');
  BtnBack.Caption := UiT('← 返回', '← Back');
  LabelShortcutHint.Caption := UiT(
    'F9 运行 · F6 语法检查 · F7/F8 单步 · Ctrl+F9 断点 · Ctrl+Click 跳转声明',
    'F9 Run · F6 Syntax · F7/F8 Step · Ctrl+F9 Breakpoint · Ctrl+Click Declaration');
  LabelLanguage.Caption := UiT('语言', 'Language');
  LabelTheme.Caption := UiT('主题', 'Theme');
  LabelFont.Caption := UiT('字体', 'Font');
  LabelFontSize.Caption := UiT('字号', 'Size');

  TabOutput.Caption := UiT('输出', 'Output');
  TabDiagnostics.Caption := UiT('语法诊断', 'Diagnostics');
  TabSearch.Caption := UiT('全局搜索', 'Global Search');
  TabOutline.Caption := UiT('结构', 'Outline');
  TabDebug.Caption := UiT('调试', 'Debug');

  if FDiagEntries.Count = 0 then
      LabelDiagSummary.Caption := UiT('尚未检查', 'Not checked');
  LabelSearchCaption.Caption := UiT('搜索当前脚本与脚本环境',
    'Search script and environment');
  BtnClearSearch.Caption := UiT('清空', 'Clear');
  LabelSearchScope.Caption := UiT(
    '范围：脚本声明、已加载单元、引擎内置函数、宿主函数与类。',
    'Scope: script, loaded units, built-in and host symbols.');
  LabelSearchSummary.Caption := UiT('输入关键字开始搜索',
    'Type a keyword to search');
  LabelOutlineCaption.Caption := UiT('当前脚本结构（双击跳转到声明）',
    'Script outline (double-click to jump)');
  LabelDebugTitle.Caption := UiT('调试与跟踪', 'Debug and Trace');
  LabelDebugState.Caption := UiT('状态：未运行', 'Status: idle');
  LabelDebugHelp.Caption := UiT(
    'F9 运行并在断点/异常处暂停；暂停后可用 F7 步入、F8 步过、⇧F11 步出、F5 继续。点击行号槽或 Ctrl+F9 切换断点。',
    'F9 runs and pauses on breakpoints or errors. While paused: F7 Step Into, F8 Step Over, Shift+F11 Step Out, F5 Continue. Click the gutter or press Ctrl+F9 to toggle a breakpoint.');
  LabelEditorMeta.Caption := UiT(
    'PascalScript · UTF-8 · 悬停看声明 · Ctrl+Click 跳转',
    'PascalScript · UTF-8 · Hover declaration · Ctrl+Click jump');

  LabelCompTitle.Caption := UiT('成员补全', 'Members');
  LabelCompCount.Caption := UiT('0 项', '0 items');
  LabelCompFooter.Caption := UiT(
    'Enter / Tab 插入 · ↑↓ 选择 · Esc 关闭 · 继续输入过滤',
    'Enter / Tab insert · ↑↓ select · Esc close · type to filter');
  LabelSigTitle.Caption := UiT('签名提示', 'Signature Help');
  LabelSigDetail.Caption := UiT('参数', 'Parameters');
  LabelHoverTitle.Caption := UiT('声明提示', 'Declaration');

  OpenDialog.Title := UiT('打开脚本', 'Open Script');
  SaveDialog.Title := UiT('保存脚本', 'Save Script');
end;

procedure TZScriptCompilerForm.ApplyVisualSettings(ADark: Boolean;
  const AFontName: string; AFontPt: Integer; ASave: Boolean);
begin
  FDarkTheme := ADark;
  FFontName := AFontName;
  FFontSizePt := AFontPt;
  FPalette := GetCompilerPalette(FDarkTheme);
  FLoadingUI := True;
  try
    if ComboTheme <> nil then
      ComboTheme.ItemIndex := Ord(FDarkTheme);
    if ComboFont <> nil then
    begin
      if ComboFont.Items.IndexOf(FFontName) < 0 then
          ComboFont.Items.Add(FFontName);
      ComboFont.ItemIndex := ComboFont.Items.IndexOf(FFontName);
    end;
    if ComboFontSize <> nil then
    begin
      if ComboFontSize.Items.IndexOf(IntToStr(FFontSizePt)) < 0 then
          ComboFontSize.Items.Add(IntToStr(FFontSizePt));
      ComboFontSize.ItemIndex := ComboFontSize.Items.IndexOf(IntToStr(FFontSizePt));
    end;
  finally
    FLoadingUI := False;
  end;

  ApplyTheme(FPalette);
  ApplyFont(FFontName, FFontSizePt);
  if ASave then
      SaveSettings;
end;

procedure TZScriptCompilerForm.ApplyTheme(const P: TCompilerPalette);
var
  i: Integer;
begin
  Color := P.Bg;
  PanelTop.Color := P.Surface;
  PanelFormat.Color := P.Surface2;
  PanelWorkspace.Color := P.Bg;
  PanelBottom.Color := P.Surface;
  PanelRight.Color := P.Surface;
  PanelEditorHost.Color := P.Surface;
  PanelEditorHeader.Color := P.Surface2;
  PanelDiagHeader.Color := P.Surface2;
  PanelOutputBg.Color := P.Surface;
  PanelDiagBg.Color := P.Surface;
  PanelSearchBg.Color := P.Surface;
  PanelOutlineBg.Color := P.Surface;
  PanelDebugBg.Color := P.Surface;
  PanelCompletion.Color := P.Surface;
  PanelCompHeader.Color := P.Surface2;
  PanelCompFooter.Color := P.Surface2;
  PanelSignature.Color := P.Surface;
  PanelHover.Color := P.Surface;

  StatusBar.Color := P.Surface2;
  StatusBar.Font.Color := P.Text2;
  StatusBar.Invalidate;

  LabelBrand.Font.Color := P.Accent;
  LabelBrandSub.Font.Color := P.Muted;
  LabelShortcutHint.Font.Color := P.Muted;
  LabelEditorMeta.Font.Color := P.Muted;
  LabelSearchScope.Font.Color := P.Muted;
  LabelSearchSummary.Font.Color := P.Muted;
  LabelCompFooter.Font.Color := P.Muted;
  LabelCompCount.Font.Color := P.Muted;
  LabelSigDetail.Font.Color := P.Muted;
  LabelDebugHelp.Font.Color := P.Muted;
  LabelLanguage.Font.Color := P.Text2;
  LabelTheme.Font.Color := P.Text2;
  LabelFont.Font.Color := P.Text2;
  LabelFontSize.Font.Color := P.Text2;
  LabelEditorTitle.Font.Color := P.Text;
  LabelSearchCaption.Font.Color := P.Text;
  LabelOutlineCaption.Font.Color := P.Text;
  LabelDebugTitle.Font.Color := P.Text;
  LabelDebugState.Font.Color := P.Text;
  LabelCompTitle.Font.Color := P.Text;
  LabelSigTitle.Font.Color := P.Text;
  LabelHoverTitle.Font.Color := P.Text;
  LabelDiagSummary.Font.Color := P.Text2;
  LabelHoverTitle.Color := P.Surface;
  MemoHover.Color := P.Surface;
  MemoHover.Font.Color := P.Text2;

  StyleButton(BtnOpen, P, False);
  StyleButton(BtnSave, P, False);
  StyleButton(BtnRun, P, True);
  StyleButton(BtnPause, P, False);
  StyleButton(BtnStop, P, False);
  StyleButton(BtnStepInto, P, False);
  StyleButton(BtnStepOver, P, False);
  StyleButton(BtnStepOut, P, False);
  StyleButton(BtnRunToCursor, P, False);
  StyleButton(BtnSyntaxCheck, P, False);
  StyleButton(BtnBack, P, False);
  StyleButton(BtnClearSearch, P, False);

  StyleEditControl(EditSymbolSearch, P);
  StyleListBox(ListSearch, P);
  StyleListBox(ListOutline, P);
  StyleListBox(ListDiagnostics, P);
  StyleListBox(ListBoxComp, P);
  StyleEditControl(MemoOutput, P);
  StyleEditControl(MemoDebug, P);
  StyleEditControl(MemoHover, P);

  ComboLanguage.Color := P.Surface;
  ComboLanguage.Font.Color := P.Text;
  ComboTheme.Color := P.Surface;
  ComboTheme.Font.Color := P.Text;
  ComboFont.Color := P.Surface;
  ComboFont.Font.Color := P.Text;
  ComboFontSize.Color := P.Surface;
  ComboFontSize.Font.Color := P.Text;

  ApplyEditorTheme(SynEdit, FHighlighter, P);
  if SplitterRight <> nil then
      SplitterRight.Invalidate;
  if SplitterBottom <> nil then
      SplitterBottom.Invalidate;

  { 重绘 owner-draw 列表与签名面板。 }
  if ListBoxComp <> nil then
      ListBoxComp.Invalidate;
  if ListSearch <> nil then
      ListSearch.Invalidate;
  if PaintBoxSig <> nil then
      PaintBoxSig.Invalidate;
  for i := 0 to PanelRight.ControlCount - 1 do
    if PanelRight.Controls[i] is TWinControl then
        TWinControl(PanelRight.Controls[i]).Invalidate;
  Invalidate;
end;

procedure TZScriptCompilerForm.ApplyFont(const AFontName: string;
  AFontPt: Integer);
var
  px: Integer;
begin
  px := -Round(AFontPt * 96 / 72);
  if px > -10 then
      px := -10;
  SynEdit.Font.Name := AFontName;
  SynEdit.Font.Height := px;
  SynEdit.Font.Pitch := fpFixed;
  { 必须显式设置：否则 SynEdit 会沿用默认 fqNonAntialiased，文字出现锯齿。 }
  SynEdit.Font.Quality := fqClearType;
  MemoOutput.Font.Name := AFontName;
  MemoOutput.Font.Height := px - 2;
  MemoOutput.Font.Quality := fqClearType;
  MemoDebug.Font.Name := AFontName;
  MemoDebug.Font.Height := px - 2;
  MemoDebug.Font.Quality := fqClearType;
  MemoHover.Font.Quality := fqClearType;
  PaintBoxSig.Font.Quality := fqClearType;
  PaintBoxSig.Invalidate;
end;

procedure TZScriptCompilerForm.SplitterPaint(Sender: TObject);
var
  sp: TSplitter;
  cv: TCanvas;
  cx, cy, i: Integer;
begin
  if not (Sender is TSplitter) then
      Exit;
  sp := TSplitter(Sender);
  cv := sp.Canvas;
  { 自绘可见的拖动条：主题边框色作底，中间三个高对比抓手点。 }
  cv.Brush.Style := bsSolid;
  cv.Brush.Color := FPalette.Border;
  cv.FillRect(sp.ClientRect);
  cv.Brush.Color := FPalette.Text2;
  cx := sp.ClientWidth div 2;
  cy := sp.ClientHeight div 2;
  if sp.Align in [alLeft, alRight] then
  begin
    for i := -1 to 1 do
        cv.FillRect(Rect(cx - 1, cy + i * 6 - 1, cx + 1, cy + i * 6 + 1));
  end
  else
  begin
    for i := -1 to 1 do
        cv.FillRect(Rect(cx + i * 6 - 1, cy - 1, cx + i * 6 + 1, cy + 1));
  end;
end;

procedure TZScriptCompilerForm.StatusBarDrawPanel(AStatusBar: TStatusBar;
  Panel: TStatusPanel; const Rect: TRect);
var
  cv: TCanvas;
  st: TTextStyle;
  r: TRect;
begin
  if (AStatusBar = nil) or (Panel = nil) then
      Exit;
  cv := AStatusBar.Canvas;
  if cv = nil then
      Exit;
  { Windows 原生 msctls_statusbar32 不消费 TStatusBar.Font.Color，主题切换后
    文字仍按系统黑色绘制，深色背景上几乎不可见。三个面板统一改为 owner-draw，
    用当前语义色板自行绘制背景、分隔线和文字，保证明暗主题都有足够对比度。 }
  cv.Brush.Style := bsSolid;
  cv.Brush.Color := FPalette.Surface2;
  cv.FillRect(Rect);
  cv.Pen.Style := psSolid;
  cv.Pen.Color := FPalette.BorderSoft;
  cv.MoveTo(Rect.Left, Rect.Top);
  cv.LineTo(Rect.Right, Rect.Top);
  SetCanvasFont(cv, AStatusBar.Font.Name, AStatusBar.Font.Height,
    AStatusBar.Font.Style, FPalette.Text2);
  r := Rect;
  Inc(r.Left, 10);
  Dec(r.Right, 8);
  st := cv.TextStyle;
  st.Alignment := taLeftJustify;
  st.Layout := tlCenter;
  st.SingleLine := True;
  st.Clipping := True;
  st.ExpandTabs := False;
  st.ShowPrefix := False;
  st.WordBreak := False;
  st.Opaque := False;
  st.SystemFont := False;
  st.RightToLeft := False;
  st.EndEllipsis := True;
  cv.TextRect(r, r.Left, r.Top, Panel.Text, st);
end;

procedure TZScriptCompilerForm.SetStatus(const AText: string;
  AError: Boolean);
begin
  if StatusBar = nil then
      Exit;
  if StatusBar.Panels.Count > 0 then
  begin
    StatusBar.Panels[0].Text := AText;
    if AError then
        StatusBar.Panels[0].Text := UiT('错误：', 'Error: ') + AText;
  end;
end;

procedure TZScriptCompilerForm.UpdateCursorStatus;
begin
  if (StatusBar = nil) or (StatusBar.Panels.Count < 3) then
      Exit;
  StatusBar.Panels[1].Text := Format('Ln %d, Col %d', [SynEdit.CaretY, SynEdit.CaretX]);
end;

procedure TZScriptCompilerForm.UpdateWindowTitle;
var
  fname: string;
  mark: string;
begin
  if FCurrentFile <> '' then
      fname := ExtractFileName(FCurrentFile)
  else
      fname := 'ZScriptEditorSample.zps';
  if FFileDirty then
      mark := ' *'
  else
      mark := '';
  Caption := fname + mark + UiT(' · ZScript Editor Tool（Lazarus + FPC）',
    ' · ZScript Editor Tool (Lazarus + FPC)');
  LabelEditorTitle.Caption := fname + mark;
end;

procedure TZScriptCompilerForm.FormCreate(Sender: TObject);
begin
  FClosing := False;
  FOnRunFinished := nil;
  FLastRunSucceeded := False;
  FLastRunElapsedMs := 0;
  FLastRunErrorMessage := '';
  FLoadingUI := True;
  FEngine := nil;
  FHighlighter := nil;
  FDebugger := nil;
  FRunner := nil;
  FCompletion := nil;
  FSigOpen := False;
  FSuppressKeyUp := False;
  FPausedShown := False;
  FTempBpLine := 0;
  SetLength(FBreakLines, 0);
  SetLength(FBackLines, 0);
  SetLength(FBackCols, 0);
  FPendingJumpLine := 0;
  FPendingJumpCol := 1;
  FHoverX := 0;
  FHoverY := 0;

  FOutQueue := TPascalStringList.Create;
  FLogLines := TPascalStringList.Create;
  FOutLock := TCriticalSection.Create;
  FSymbolIndex := TScriptSymbolIndex.Create;
  FIndexDirty := True;
  FSearchEntries := TList.Create;
  FDiagEntries := TList.Create;

  FSelfTest := SameText(ParamStr(1), '--selftest');
  FSelfTestStage := 0;
  FSelfTestStageAt := Now;
  FSelfTestPauses := 0;
  FSelfTestRunOK := False;
  FSelfTestOutputStart := 0;
  FSelfTestReport := TStringList.Create;

  FOldStatusThreadID := StatusThreadID;
  StatusThreadID := False;
  InstallStatusHook;

  FEngine := TZPascalScriptEngine.Create;
  FEngine.StrictUnitResolution := True;
  FEngine.OnReadUnitText := @ReadUnitText;
  FEngine.RegisterHostModule(@RegisterGeneratedHost);
  FEngine.OnOutput := @EngineOutput;
  FEngine.RegisterFunction('Status', [zvString], zvVoid, @StatusHost);

  LoadSettings;

  { 先创建窗口句柄，再挂高亮器，避免 LCL 4.8 个别版本在无句柄时创建
    TSynFreePascalSyn 抛 OS Code 6。 }
  SynEdit.HandleNeeded;
  FHighlighter := TSynFreePascalSyn.Create(Self);
  SynEdit.Highlighter := FHighlighter;
  SynEdit.Gutter.Visible := True;
  SynEdit.Gutter.Width := 48;
  SynEdit.Gutter.AutoSize := True;
  SynEdit.Options := SynEdit.Options + [eoAutoIndent, eoTabsToSpaces,
    eoBracketHighlight, eoPersistentCaret];
  SynEdit.TabWidth := 2;
  SynEdit.RightEdge := 100;
  ListBoxComp.ClickOnSelChange := False;
  ListBoxComp.TabStop := False;
  ListBoxComp.OnEnter := @ListBoxCompEnter;
  ListBoxComp.OnClick := @ListBoxCompClick;
  ComboLanguage.Items.Clear;
  ComboLanguage.Items.Add('English');
  ComboLanguage.Items.Add('中文');
  ComboTheme.Items.Clear;
  ComboTheme.Items.Add('浅色');
  ComboTheme.Items.Add('深色');
  ComboFont.Items.Clear;
  ComboFont.Items.Add('Consolas');
  ComboFont.Items.Add('Cascadia Mono');
  ComboFont.Items.Add('Cascadia Code');
  ComboFont.Items.Add('JetBrains Mono');
  ComboFont.Items.Add('Lucida Console');
  ComboFont.Items.Add('Courier New');
  ComboFont.Items.Add('Microsoft YaHei UI');
  ComboFontSize.Items.Clear;
  ComboFontSize.Items.Add('10');
  ComboFontSize.Items.Add('11');
  ComboFontSize.Items.Add('12');
  ComboFontSize.Items.Add('13');
  ComboFontSize.Items.Add('14');
  ComboFontSize.Items.Add('16');
  ComboFontSize.Items.Add('18');
  FPalette := GetCompilerPalette(FDarkTheme);
  GEditorEnglish := FEnglish;
  ApplyLanguage;
  FLoadingUI := False;

  ApplyClearTypeRecursive(Self);
  ApplyVisualSettings(FDarkTheme, FFontName, FFontSizePt, False);
  LoadDefaultScript;
  RunSyntaxCheck(False);
  RefreshOutline;
  RefreshSearch;
  UpdateCursorStatus;
  UpdateWindowTitle;
  UpdateRunState;
  UpdateBreakpointStatus;
  SetStatus(UiT('就绪 · 示例脚本已加载，按 F9 运行或输入点号体验补全',
    'Ready · sample script loaded. Press F9 to run or type a dot for completion.'));
  TimerStatus.Enabled := True;
end;

procedure TZScriptCompilerForm.FormDestroy(Sender: TObject);
begin
  FClosing := True;
  if TimerStatus <> nil then
      TimerStatus.Enabled := False;
  if TimerLint <> nil then
      TimerLint.Enabled := False;
  if TimerSearch <> nil then
      TimerSearch.Enabled := False;
  if TimerHover <> nil then
      TimerHover.Enabled := False;
  if TimerJump <> nil then
      TimerJump.Enabled := False;

  if FRunner <> nil then
  begin
    if FDebugger <> nil then
        FDebugger.Stop;
    FRunner.WaitFor;
    FreeAndNil(FRunner);
  end;

  UninstallStatusHook;
  StatusThreadID := FOldStatusThreadID;

  CloseMemberCompletion;
  CloseSignatureHelp;
  ClearSearchEntries;
  ClearDiagEntries;
  FreeAndNil(FSearchEntries);
  FreeAndNil(FDiagEntries);

  FDebugger := nil;
  if FEngine <> nil then
      DisposeObject(FEngine);
  FEngine := nil;
  if FSymbolIndex <> nil then
      DisposeObject(FSymbolIndex);
  FSymbolIndex := nil;
  if FOutQueue <> nil then
      DisposeObject(FOutQueue);
  FOutQueue := nil;
  if FLogLines <> nil then
      DisposeObject(FLogLines);
  FLogLines := nil;
  if FSelfTestReport <> nil then
      FreeAndNil(FSelfTestReport);
  if FOutLock <> nil then
      FreeAndNil(FOutLock);
end;

procedure TZScriptCompilerForm.FormShow(Sender: TObject);
begin
  SynEdit.SetFocus;
  UpdateCursorStatus;
end;

procedure TZScriptCompilerForm.FormKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  { 补全列表打开时，编辑区始终持有键盘焦点；导航键先交给
    SynEditKeyDown 处理，退格/删除等编辑键正常落到 SynEdit。 }
  if (FCompletion <> nil) and PanelCompletion.Visible then
  begin
    if (SynEdit <> nil) and (not SynEdit.Focused) then
        SynEdit.SetFocus;
    if Key in [VK_UP, VK_DOWN, VK_RETURN, VK_TAB, VK_ESCAPE] then
        Exit;
  end;

  if (Key = VK_F9) and (Shift = []) then
    begin
      RunCurrentScript;
      Key := 0;
      Exit;
    end;
  if (Key = VK_F5) and (Shift = []) then
    begin
      if (FDebugger <> nil) and FDebugger.Paused then
          BtnRunClick(nil);
      Key := 0;
      Exit;
    end;
  if (Key = VK_F7) and (Shift = []) then
    begin
      if BtnStepInto.Enabled then BtnStepIntoClick(nil);
      Key := 0;
      Exit;
    end;
  if (Key = VK_F8) and (Shift = []) then
    begin
      if BtnStepOver.Enabled then BtnStepOverClick(nil);
      Key := 0;
      Exit;
    end;
  if (Key = VK_F11) and (Shift = [ssShift]) then
    begin
      if BtnStepOut.Enabled then BtnStepOutClick(nil);
      Key := 0;
      Exit;
    end;
  if (Key = VK_F4) and (Shift = []) then
    begin
      if BtnPause.Enabled then BtnPauseClick(nil);
      Key := 0;
      Exit;
    end;
  if (Key = VK_F6) and (Shift = []) then
    begin
      BtnSyntaxCheckClick(nil);
      Key := 0;
      Exit;
    end;
  if (Key = VK_F9) and (Shift = [ssCtrl]) then
    begin
      ToggleBreakLine(SynEdit.CaretY);
      SynEdit.Invalidate;
      Key := 0;
      Exit;
    end;
  if (Key = VK_LEFT) and (Shift = [ssAlt]) then
    begin
      BackToPrevious;
      Key := 0;
      Exit;
    end;
  if (Key = VK_SPACE) and (Shift = [ssCtrl]) then
    begin
      TriggerIntelliSenseAtCaret;
      Key := 0;
      Exit;
    end;
  if (Key = VK_SPACE) and (Shift = [ssCtrl, ssShift]) then
    begin
      UpdateSignatureAtCaret;
      Key := 0;
      Exit;
    end;

  { 编辑区快捷键在 SynEditKeyDown 中处理；这里只负责全局命令。 }
end;

{ -----------------------------------------------------------------------------
  状态钩子 / 日志
  ----------------------------------------------------------------------------- }

procedure TZScriptCompilerForm.InstallStatusHook;
begin
  AddDoStatusHookM(Self, @StatusHook);
end;

procedure TZScriptCompilerForm.UninstallStatusHook;
begin
  DeleteDoStatusHook(Self);
end;

procedure TZScriptCompilerForm.StatusHook(Text_: SystemString;
  const ID: Integer);
begin
  { 可能来自工作线程，统一入队列由 TimerStatus 在主线程消费。 }
  AppendLog(Text_, ID);
end;

procedure TZScriptCompilerForm.AppendLog(const Text_: SystemString;
  const ID: Integer);
var
  lineText: string;
begin
  if FOutQueue = nil then
      Exit;
  lineText := FormatDateTime('hh:nn:ss', Now) + ' ';
  if ID <> 0 then
      lineText := lineText + Format('[%d] ', [ID]);
  lineText := lineText + Text_;
  FOutLock.Acquire;
  try
    FOutQueue.Add(lineText);
  finally
    FOutLock.Release;
  end;
end;

procedure TZScriptCompilerForm.AppendRawLog(const AText: string);
begin
  if AText = '' then
      Exit;
  FOutLock.Acquire;
  try
    FOutQueue.Add(AText);
  finally
    FOutLock.Release;
  end;
end;

procedure TZScriptCompilerForm.EngineOutput(const S: string);
begin
  AppendLog(S, 0);
end;

function TZScriptCompilerForm.StatusHost(AInstance: TObject;
  const AArgs: TZPSArgs): TZPSValue;
begin
  AppendLog(ZPSArgStr(AArgs, 0), 0);
  Result := ZPSVoid;
end;

procedure TZScriptCompilerForm.RefreshLogMemo;
var
  drained: TPascalStringList;
begin
  if (FOutQueue = nil) or (FOutLock = nil) then
      Exit;
  drained := nil;
  FOutLock.Acquire;
  try
    if FOutQueue.Count > 0 then
    begin
      drained := TPascalStringList.Create;
      while FOutQueue.Count > 0 do
      begin
        drained.Add(FOutQueue[0]);
        FOutQueue.Delete(0);
      end;
    end;
  finally
    FOutLock.Release;
  end;
  if drained = nil then
      Exit;
  try
    while drained.Count > 0 do
    begin
      FLogLines.Add(drained[0]);
      drained.Delete(0);
    end;
  finally
    DisposeObject(drained);
  end;
  while FLogLines.Count > CMaxLogLines do
      FLogLines.Delete(0);
  FLogLines.AssignTo(MemoOutput.Lines);
  MemoOutput.SelStart := Length(MemoOutput.Text);
end;

procedure TZScriptCompilerForm.AppendDebug(const AText: string);
begin
  if MemoDebug <> nil then
  begin
    MemoDebug.Lines.Add(AText);
    MemoDebug.SelStart := Length(MemoDebug.Text);
  end;
end;

{ -----------------------------------------------------------------------------
  脚本加载 / 单元路径
  ----------------------------------------------------------------------------- }

procedure TZScriptCompilerForm.LoadDefaultScript;
begin
  FLoadingUI := True;
  try
    SynEdit.Lines.Text := CDefaultScript;
    FCurrentFile := '';
    FFileDirty := False;
  finally
    FLoadingUI := False;
  end;
  ConfigureUnitPaths(FCurrentFile);
  UpdateWindowTitle;
  FIndexDirty := True;
end;

function TZScriptCompilerForm.ResolveUnitName(const AUnitName: string;
  out AFileName: string): Boolean;
begin
  Result := FEngine.ResolveUnitFile(AUnitName, AFileName);
end;

function TZScriptCompilerForm.ReadUnitText(const AUnitName, AFileName: string;
  AText: TPascalStringList): Boolean;
begin
  Result := False;
  if not FileExists(AFileName) then
      Exit;
  try
    AText.LoadFromFile(AFileName);
    AText.Text := ExpandGenerics(AText.Text);
    Result := True;
  except
    Result := False;
  end;
end;

procedure TZScriptCompilerForm.ConfigureUnitPaths(const AFile: string);
var
  dir, parentDir: string;
begin
  FEngine.ClearUnitSearchPaths;
  if Trim(AFile) = '' then
      Exit;
  dir := ExtractFilePath(ExpandFileName(AFile));
  if dir = '' then
      Exit;
  FEngine.AddUnitSearchPath(dir);
  FEngine.AddUnitSearchPath(IncludeTrailingPathDelimiter(dir) + 'lib');
  parentDir := ExtractFileDir(ExcludeTrailingPathDelimiter(dir));
  if parentDir <> '' then
      FEngine.AddUnitSearchPath(IncludeTrailingPathDelimiter(parentDir) + 'lib');
end;

procedure TZScriptCompilerForm.PreloadGenericUnits(const ASource: string);
begin
  GenericsReset;
  PreloadGenericRoutines(ASource, @ResolveUnitName);
end;

function TZScriptCompilerForm.MapExpandedLine(const AOriginal,
  AExpanded: string; ALine: Integer): Integer;
var
  original, expanded: TStringList;
  i, best, bestDelta, delta: Integer;
  target: string;
begin
  Result := ALine;
  if ALine < 1 then
      Exit;
  original := TStringList.Create;
  expanded := TStringList.Create;
  try
    original.Text := AOriginal;
    expanded.Text := AExpanded;
    if ALine > original.Count then
        Exit;
    target := Trim(original[ALine - 1]);
    if target = '' then
        Exit;
    best := 0;
    bestDelta := MaxInt;
    for i := 0 to expanded.Count - 1 do
      if Trim(expanded[i]) = target then
      begin
        delta := Abs((i + 1) - ALine);
        if (delta < bestDelta) or
           ((delta = bestDelta) and (i + 1 >= ALine)) then
        begin
          best := i + 1;
          bestDelta := delta;
        end;
      end;
    if best > 0 then
        Result := best;
  finally
    original.Free;
    expanded.Free;
  end;
end;

{ -----------------------------------------------------------------------------
  文件操作
  ----------------------------------------------------------------------------- }

function TZScriptCompilerForm.LoadScriptFile(const AFileName: string): Boolean;
begin
  Result := False;
  if IsRunning then
      Exit;
  try
    SynEdit.Lines.LoadFromFile(AFileName);
    FCurrentFile := ExpandFileName(AFileName);
    FFileDirty := False;
    ConfigureUnitPaths(FCurrentFile);
    FIndexDirty := True;
    UpdateWindowTitle;
    RunSyntaxCheck(False);
    RefreshOutline;
    RefreshSearch;
    SetStatus(UiT('已打开 ', 'Opened ') + FCurrentFile);
    Result := True;
  except
    on E: Exception do
        SetStatus(UiT('打开失败：', 'Open failed: ') + E.Message, True);
  end;
end;

function TZScriptCompilerForm.SaveScriptFile(const AFileName: string): Boolean;
begin
  Result := False;
  if IsRunning then
      Exit;
  try
    SynEdit.Lines.SaveToFile(AFileName);
    FCurrentFile := ExpandFileName(AFileName);
    FFileDirty := False;
    ConfigureUnitPaths(FCurrentFile);
    UpdateWindowTitle;
    SetStatus(UiT('已保存 ', 'Saved ') + FCurrentFile);
    Result := True;
  except
    on E: Exception do
        SetStatus(UiT('保存失败：', 'Save failed: ') + E.Message, True);
  end;
end;

function TZScriptCompilerForm.CheckSyntax: Boolean;
begin
  Result := RunSyntaxCheck(True);
end;

procedure TZScriptCompilerForm.RunScript;
begin
  RunCurrentScript;
end;

function TZScriptCompilerForm.SetScriptText(const AText: string;
  const AFileName: string): Boolean;
begin
  Result := False;
  if IsRunning then
      Exit;
  FLoadingUI := True;
  try
    SynEdit.Lines.Text := AText;
  finally
    FLoadingUI := False;
  end;
  if Trim(AFileName) <> '' then
      FCurrentFile := ExpandFileName(AFileName)
  else
      FCurrentFile := '';
  FFileDirty := False;
  FIndexDirty := True;
  ConfigureUnitPaths(FCurrentFile);
  UpdateWindowTitle;
  RunSyntaxCheck(False);
  RefreshOutline;
  RefreshSearch;
  SetStatus(UiT('已由宿主设置脚本内容', 'Script content set by host'));
  Result := True;
end;

function TZScriptCompilerForm.GetScriptText: string;
begin
  if SynEdit <> nil then
      Result := SynEdit.Lines.Text
  else
      Result := '';
end;

procedure TZScriptCompilerForm.FocusEditor;
begin
  if SynEdit <> nil then
      SynEdit.SetFocus;
end;

procedure TZScriptCompilerForm.SetDarkTheme(AValue: Boolean);
begin
  if AValue = FDarkTheme then
      Exit;
  ApplyVisualSettings(AValue, FFontName, FFontSizePt, True);
end;

procedure TZScriptCompilerForm.SetEnglish(AValue: Boolean);
begin
  if FEnglish = AValue then
  begin
    GEditorEnglish := AValue;
    Exit;
  end;
  FEnglish := AValue;
  GEditorEnglish := AValue;
  SaveSettings;
  ApplyLanguage;
  RunSyntaxCheck(False);
  RefreshOutline;
  RefreshSearch;
  UpdateRunState;
  UpdateBreakpointStatus;
  UpdateWindowTitle;
  SetStatus(UiT('界面语言已切换为英文', 'UI language switched to English'));
end;

function TZScriptCompilerForm.GetEnglish: Boolean;
begin
  Result := FEnglish;
end;

procedure TZScriptCompilerForm.SetEditorFont(const AFontName: string;
  AFontSizePt: Integer);
begin
  if Trim(AFontName) = '' then
      Exit;
  ApplyVisualSettings(FDarkTheme, AFontName, AFontSizePt, True);
end;

function TZScriptCompilerForm.GetDarkTheme: Boolean;
begin
  Result := FDarkTheme;
end;

function TZScriptCompilerForm.GetEditorFontName: string;
begin
  Result := FFontName;
end;

function TZScriptCompilerForm.GetEditorFontSizePt: Integer;
begin
  Result := FFontSizePt;
end;

function TZScriptCompilerForm.DiagnosticCount: Integer;
begin
  if FDiagEntries <> nil then
      Result := FDiagEntries.Count
  else
      Result := 0;
end;

function TZScriptCompilerForm.GetDiagnosticLine(AIndex: Integer): Integer;
begin
  Result := 0;
  if (FDiagEntries <> nil) and (AIndex >= 0) and
     (AIndex < FDiagEntries.Count) then
      Result := TDiagEntry(FDiagEntries[AIndex]).Line;
end;

function TZScriptCompilerForm.GetDiagnosticColumn(AIndex: Integer): Integer;
var
  entry: TDiagEntry;
begin
  Result := 0;
  if (FDiagEntries = nil) or (AIndex < 0) or
     (AIndex >= FDiagEntries.Count) then
      Exit;
  entry := TDiagEntry(FDiagEntries[AIndex]);
  if entry.Line > 0 then
      Result := CharColAt(entry.Line, entry.Column)
  else
      Result := entry.Column;
end;

function TZScriptCompilerForm.GetDiagnosticMessage(AIndex: Integer): string;
begin
  Result := '';
  if (FDiagEntries <> nil) and (AIndex >= 0) and
     (AIndex < FDiagEntries.Count) then
      Result := TDiagEntry(FDiagEntries[AIndex]).MessageText;
end;

procedure TZScriptCompilerForm.BtnOpenClick(Sender: TObject);
begin
  if IsRunning then
      Exit;
  OpenDialog.FileName := FCurrentFile;
  if not OpenDialog.Execute then
      Exit;
  if LoadScriptFile(OpenDialog.FileName) then
      SynEdit.SetFocus;
end;

procedure TZScriptCompilerForm.BtnSaveClick(Sender: TObject);
begin
  if IsRunning then
      Exit;
  if FCurrentFile <> '' then
      SaveDialog.FileName := FCurrentFile;
  if not SaveDialog.Execute then
      Exit;
  SaveScriptFile(SaveDialog.FileName);
end;

procedure TZScriptCompilerForm.SynEditChange(Sender: TObject);
begin
  if FLoadingUI then
      Exit;
  FFileDirty := True;
  FIndexDirty := True;
  UpdateWindowTitle;
  if TimerLint <> nil then
  begin
    TimerLint.Enabled := False;
    TimerLint.Enabled := True;
  end;
end;

procedure TZScriptCompilerForm.TimerLintTimer(Sender: TObject);
begin
  TimerLint.Enabled := False;
  if FClosing or FLoadingUI then
      Exit;
  RunSyntaxCheck(False);
  if (PageRight.ActivePage = TabOutline) or FIndexDirty then
      RefreshOutline;
end;

{ -----------------------------------------------------------------------------
  编辑器辅助
  ----------------------------------------------------------------------------- }

function TZScriptCompilerForm.CurrentSource: string;
begin
  Result := SynEdit.Lines.Text;
end;

function TZScriptCompilerForm.CurrentUnitName: string;
begin
  Result := ExtractUnitName(SynEdit.Lines.Text);
end;

function TZScriptCompilerForm.CaretLineColumn(out ALine,
  AColumn: Integer): Boolean;
begin
  ALine := SynEdit.CaretY;
  AColumn := SynEdit.CaretX;
  Result := (ALine >= 1) and (ALine <= SynEdit.Lines.Count) and (AColumn >= 1);
end;

function TZScriptCompilerForm.EditorCharBeforeCaret(out ACh: Char): Boolean;
var
  lineText: string;
  bytePos: Integer;
begin
  ACh := #0;
  Result := False;
  if (SynEdit.CaretY < 1) or (SynEdit.CaretY > SynEdit.Lines.Count) then
      Exit;
  lineText := SynEdit.Lines[SynEdit.CaretY - 1];
  { CaretX 按 UTF-8 字符计；转成字节位置后再取光标前一个 ASCII 字符，
    避免同一行前面有中文/全角字符时误读成别的字节。 }
  bytePos := CharColToByteCol(lineText, SynEdit.CaretX) - 1;
  if (bytePos >= 1) and (bytePos <= Length(lineText)) then
  begin
    ACh := lineText[bytePos];
    Result := True;
  end;
end;
function TZScriptCompilerForm.ByteColAt(ALine, ACharCol: Integer): Integer;
begin
  if (ALine < 1) or (ALine > SynEdit.Lines.Count) then
      Exit(1);
  Result := CharColToByteCol(SynEdit.Lines[ALine - 1], ACharCol);
end;

function TZScriptCompilerForm.CharColAt(ALine, AByteCol: Integer): Integer;
begin
  if (ALine < 1) or (ALine > SynEdit.Lines.Count) then
      Exit(1);
  Result := ByteColToCharCol(SynEdit.Lines[ALine - 1], AByteCol);
end;

procedure TZScriptCompilerForm.SynEditStatusChange(Sender: TObject;
  Changes: TSynStatusChanges);
begin
  UpdateCursorStatus;
end;

procedure TZScriptCompilerForm.JumpToLineColumn(ALine, ACharCol: Integer;
  ARecordHistory: Boolean);
var
  lineText: string;
begin
  if (ALine < 1) or (ALine > SynEdit.Lines.Count) then
      Exit;
  if ARecordHistory then
      PushBackHistory;
  lineText := SynEdit.Lines[ALine - 1];
  if ACharCol < 1 then
      ACharCol := 1;
  if ACharCol > Length(lineText) + 1 then
      ACharCol := Length(lineText) + 1;
  SynEdit.CaretY := ALine;
  SynEdit.CaretX := ACharCol;
  SynEdit.EnsureCursorPosVisible;
  SynEdit.SetFocus;
  UpdateCursorStatus;
end;

procedure TZScriptCompilerForm.PushBackHistory;
var
  n: Integer;
begin
  n := Length(FBackLines);
  if n >= CMaxBackHistory then
  begin
    Move(FBackLines[1], FBackLines[0], (n - 1) * SizeOf(Integer));
    Move(FBackCols[1], FBackCols[0], (n - 1) * SizeOf(Integer));
    Dec(n);
  end
  else
      SetLength(FBackLines, n + 1);
  if Length(FBackCols) < n + 1 then
      SetLength(FBackCols, n + 1);
  FBackLines[n] := SynEdit.CaretY;
  FBackCols[n] := SynEdit.CaretX;
end;

procedure TZScriptCompilerForm.BackToPrevious;
var
  n: Integer;
  line, col: Integer;
begin
  n := Length(FBackLines);
  if n = 0 then
  begin
    SetStatus(UiT('没有更早的跳转位置', 'No earlier jump position'));
    Exit;
  end;
  line := FBackLines[n - 1];
  col := FBackCols[n - 1];
  SetLength(FBackLines, n - 1);
  if Length(FBackCols) >= n then
      SetLength(FBackCols, n - 1);
  JumpToLineColumn(line, col, False);
  SetStatus(Format(UiT('已返回第 %d 行第 %d 列', 'Returned to line %d, column %d'),
    [line, col]));
end;

procedure TZScriptCompilerForm.BtnBackClick(Sender: TObject);
begin
  BackToPrevious;
end;

procedure TZScriptCompilerForm.ApplyPendingJump;
begin
  if (FPendingJumpLine < 1) or (FPendingJumpLine > SynEdit.Lines.Count) then
      Exit;
  SynEdit.CaretY := FPendingJumpLine;
  SynEdit.CaretX := FPendingJumpCol;
  SynEdit.EnsureCursorPosVisible;
  SynEdit.SetFocus;
  UpdateCursorStatus;
  SetStatus(FPendingJumpStatus, FPendingJumpIsError);
end;

procedure TZScriptCompilerForm.TimerJumpTimer(Sender: TObject);
begin
  TimerJump.Enabled := False;
  ApplyPendingJump;
end;

function TZScriptCompilerForm.TryResolveDeclaration(ALine, AByteCol: Integer;
  out ATargetLine, ATargetCol: Integer; out AInfo: string): Boolean;
var
  res: TZPSFindDeclarationResult;
  sym: TZPSSymbolInfo;
  srcUnit: string;
begin
  Result := False;
  ATargetLine := 0;
  ATargetCol := 1;
  AInfo := '';
  if (FEngine = nil) or (ALine < 1) or (ALine > SynEdit.Lines.Count) then
      Exit;
  res := FEngine.FindDeclaration(SynEdit.Lines.Text, ALine, AByteCol);
  if res = nil then
      Exit;
  try
    if (not res.Found) or (res.Symbol = nil) then
    begin
      if res.Diagnostic <> '' then
          AInfo := res.Diagnostic;
      Exit;
    end;
    sym := res.Symbol;
    srcUnit := sym.UnitName;
    AInfo := Format('[%s] %s', [sym.KindName, sym.QualifiedName]);
    if sym.Signature <> '' then
        AInfo := AInfo + '  ' + sym.Signature;
    if (sym.Line > 0) and
       ((srcUnit = '') or SameText(srcUnit, CurrentUnitName)) then
    begin
      ATargetLine := sym.Line;
      ATargetCol := ByteColToCharCol(SynEdit.Lines[ATargetLine - 1], sym.Column);
      Result := True;
    end
    else if sym.Line > 0 then
    begin
      ATargetLine := sym.Line;
      ATargetCol := sym.Column;
      AInfo := Format(UiT('%s · 声明位于单元 %s 第 %d 行（当前为单缓冲区，未自动切换单元）',
        '%s · declaration in unit %s line %d (single buffer; unit not switched)'),
        [AInfo, srcUnit, sym.Line]);
    end
    else
        AInfo := AInfo + UiT(' · 宿主 / 内置符号（无脚本源码位置）',
          ' · host / built-in symbol (no script source location)');
  finally
    res.Free;
  end;
end;

procedure TZScriptCompilerForm.JumpToDeclarationAt(ALine, AByteCol: Integer;
  AFromMouse: Boolean);
var
  targetLine, targetCol: Integer;
  info: string;
  samePos: Boolean;
begin
  HideHover;
  if TryResolveDeclaration(ALine, AByteCol, targetLine, targetCol, info) then
  begin
    samePos := (targetLine = SynEdit.CaretY) and (targetCol = SynEdit.CaretX);
    if (not samePos) and AFromMouse then
        PushBackHistory;
    FPendingJumpLine := targetLine;
    FPendingJumpCol := targetCol;
    FPendingJumpStatus := UiT('已跳转到声明：', 'Jumped to declaration: ') + info;
    FPendingJumpIsError := False;
    TimerJump.Enabled := False;
    TimerJump.Enabled := True;
  end
  else
      SetStatus(UiT('未跳转：', 'Not jumped: ') + info, False);
end;

{ -----------------------------------------------------------------------------
  IntelliSense：成员补全 / 签名提示
  ----------------------------------------------------------------------------- }

function SignatureFallbackText(AMember: TZPSMemberInfo): string;
var
  detail: string;
begin
  detail := AMember.Signature;
  if detail = '' then
  begin
    case AMember.Kind of
      zmkField, zmkProperty:
        detail := AMember.Name + ': ' + AMember.TypeName;
      zmkConst:
        detail := AMember.Name + (': ' + AMember.TypeName);
      zmkType:
        detail := AMember.Name;
    else
        detail := AMember.Name;
    end;
  end;
  Result := detail;
end;

procedure TZScriptCompilerForm.CloseMemberCompletion;
var
  i: Integer;
begin
  { 安全释放顺序：先隐藏浮层，再解除列表项对补全成员对象的引用并清空列表，
    最后才释放 FCompletion，避免 owner-draw/清空期间访问已释放的
    TZPSMemberInfo（选中成员后再输入点号/括号时出现崩溃或异常）。 }
  if PanelCompletion <> nil then
      PanelCompletion.Visible := False;
  if ListBoxComp <> nil then
  begin
    ListBoxComp.Items.BeginUpdate;
    try
      for i := 0 to ListBoxComp.Items.Count - 1 do
          ListBoxComp.Items.Objects[i] := nil;
      ListBoxComp.Items.Clear;
      ListBoxComp.ItemIndex := -1;
    finally
      ListBoxComp.Items.EndUpdate;
    end;
  end;
  if FCompletion <> nil then
      FreeAndNil(FCompletion);
  FCompPrefixLen := 0;
end;
procedure TZScriptCompilerForm.CloseSignatureHelp;
begin
  FSigOpen := False;
  FSigSignature := '';
  FSigTitle := '';
  FSigDetail := '';
  FSigActiveParam := -1;
  FSigParamText := '';
  if PanelSignature <> nil then
  begin
    PanelSignature.Visible := False;
    LabelSigTitle.Caption := '';
    LabelSigDetail.Caption := '';
    PaintBoxSig.Invalidate;
  end;
end;

procedure TZScriptCompilerForm.UpdateMemberCompletionAtCaret;
var
  comp: TZPSMemberCompletion;
  member: TZPSMemberInfo;
  i, visibleRows, byteCol, popupWidth, popupHeight: Integer;
  screenPt, clientPt: TPoint;
  foundCount: Integer;
  title: string;
begin
  if (FEngine = nil) or (SynEdit = nil) or
     (SynEdit.CaretY < 1) or (SynEdit.CaretY > SynEdit.Lines.Count) then
  begin
    CloseMemberCompletion;
    Exit;
  end;
  byteCol := ByteColAt(SynEdit.CaretY, SynEdit.CaretX);
  comp := FEngine.GetMemberCompletion(SynEdit.Lines.Text, SynEdit.CaretY, byteCol);
  if comp = nil then
  begin
    CloseMemberCompletion;
    Exit;
  end;

  CloseMemberCompletion;
  FCompletion := comp;
  FCompPrefixLen := Length(comp.Prefix);
  ListBoxComp.Items.BeginUpdate;
  try
    ListBoxComp.Items.Clear;
    foundCount := 0;
    for i := 0 to comp.Members.Count - 1 do
    begin
      member := comp.Members[i];
      if MatchesPrefix(member.Name, comp.Prefix) then
      begin
        ListBoxComp.Items.AddObject(member.Name, member);
        Inc(foundCount);
      end;
    end;
  finally
    ListBoxComp.Items.EndUpdate;
  end;

  if ListBoxComp.Items.Count = 0 then
  begin
    CloseMemberCompletion;
    Exit;
  end;

  title := UiT('成员补全', 'Members');
  if comp.ReceiverExpr <> '' then
      title := UiT('成员补全 · ', 'Members · ') + comp.ReceiverExpr;
  if comp.ReceiverType <> '' then
      title := title + ' : ' + comp.ReceiverType;
  LabelCompTitle.Caption := title;
  LabelCompCount.Caption := Format(UiT('%d / %d 项', '%d / %d items'),
    [foundCount, comp.Members.Count]);

  ListBoxComp.ItemIndex := 0;
  visibleRows := ListBoxComp.Items.Count;
  if visibleRows > 9 then
      visibleRows := 9;
  popupWidth := 600;
  popupHeight := 34 + visibleRows * ListBoxComp.ItemHeight + 30 + 2;
  PanelCompletion.Width := popupWidth;
  PanelCompletion.Height := popupHeight;

  screenPt := SynEdit.ClientToScreen(Point(SynEdit.CaretXPix,
    SynEdit.CaretYPix + SynEdit.LineHeight + 2));
  clientPt := ScreenToClient(screenPt);
  if clientPt.X + popupWidth > ClientWidth then
      clientPt.X := ClientWidth - popupWidth - 6;
  if clientPt.X < 6 then
      clientPt.X := 6;
  if clientPt.Y + popupHeight > ClientHeight then
      clientPt.Y := clientPt.Y - SynEdit.LineHeight - popupHeight - 4;
  if clientPt.Y < 6 then
      clientPt.Y := 6;
  PanelCompletion.Left := clientPt.X;
  PanelCompletion.Top := clientPt.Y;
  PanelCompletion.Visible := True;
  PanelCompletion.BringToFront;
  HideHover;
end;

procedure TZScriptCompilerForm.UpdateSignatureAtCaret;
var
  sig: TZPSSignatureHelp;
  i, activeSig, activeParam, byteCol, popupWidth, popupHeight: Integer;
  info: TZPSSignatureInfo;
  screenPt, clientPt: TPoint;
  callName, declText, kindText: string;
begin
  if (FEngine = nil) or (SynEdit = nil) or
     (SynEdit.CaretY < 1) or (SynEdit.CaretY > SynEdit.Lines.Count) then
  begin
    CloseSignatureHelp;
    Exit;
  end;
  byteCol := ByteColAt(SynEdit.CaretY, SynEdit.CaretX);
  sig := FEngine.GetSignatureHelp(SynEdit.Lines.Text, SynEdit.CaretY, byteCol);
  try
    if (sig = nil) or (sig.Signatures = nil) or (sig.Signatures.Count = 0) then
    begin
      CloseSignatureHelp;
      Exit;
    end;
    activeSig := sig.ActiveSignature;
    if (activeSig < 0) or (activeSig >= sig.Signatures.Count) then
        activeSig := 0;
    activeParam := sig.ActiveParameter;
    info := sig.Signatures[activeSig];

    callName := sig.QualifiedCallName;
    if callName = '' then
        callName := sig.CallName;
    if info.SignatureText <> '' then
        FSigSignature := info.SignatureText
    else
        FSigSignature := info.QualifiedName;
    FSigTitle := Format(UiT('签名提示 · %s  (%d/%d)', 'Signature · %s  (%d/%d)'),
      [callName, activeSig + 1, sig.Signatures.Count]);
    FSigActiveParam := activeParam;

    kindText := MemberKindName(info.Kind);
    declText := info.DeclaringType;
    if declText <> '' then
        declText := ' · ' + declText
    else
        declText := '';
    if info.Line > 0 then
        declText := declText + Format(UiT(' · 第 %d 行', ' · line %d'), [info.Line]);

    FSigParamText := '';
    if (info.Params <> nil) and (info.Params.Count > 0) then
    begin
      if (activeParam >= 0) and (activeParam < info.Params.Count) then
      begin
        FSigParamText := info.Params[activeParam].DisplayText;
        FSigDetail := Format(UiT('参数 %d/%d：%s · %s%s',
          'Param %d/%d: %s · %s%s'), [activeParam + 1,
          info.Params.Count, FSigParamText, kindText, declText]);
      end
      else
          FSigDetail := Format(UiT('共 %d 个参数 · %s%s', '%d parameters · %s%s'),
            [info.Params.Count, kindText, declText]);
    end
    else
        FSigDetail := UiT('无参数 · ', 'No parameters · ') + kindText + declText;

    LabelSigTitle.Caption := FSigTitle;
    LabelSigDetail.Caption := FSigDetail;
    popupWidth := 660;
    popupHeight := 104;
    PanelSignature.Width := popupWidth;
    PanelSignature.Height := popupHeight;
    PanelSignature.ClientWidth := popupWidth;
    PanelSignature.ClientHeight := popupHeight;
    PaintBoxSig.Invalidate;

    screenPt := SynEdit.ClientToScreen(Point(SynEdit.CaretXPix,
      SynEdit.CaretYPix + SynEdit.LineHeight + 2));
    clientPt := ScreenToClient(screenPt);
    if clientPt.X + popupWidth > ClientWidth then
        clientPt.X := ClientWidth - popupWidth - 6;
    if clientPt.X < 6 then
        clientPt.X := 6;
    if clientPt.Y + popupHeight > ClientHeight then
        clientPt.Y := clientPt.Y - SynEdit.LineHeight - popupHeight - 4;
    if clientPt.Y < 6 then
        clientPt.Y := 6;
    PanelSignature.Left := clientPt.X;
    PanelSignature.Top := clientPt.Y;
    PanelSignature.Visible := True;
    PanelSignature.BringToFront;
    FSigOpen := True;
    HideHover;
  finally
    sig.Free;
  end;
end;

procedure TZScriptCompilerForm.MoveCompletionSelection(ADelta: Integer);
var
  idx: Integer;
begin
  if (ListBoxComp = nil) or (not PanelCompletion.Visible) or
     (ListBoxComp.Items.Count = 0) then
      Exit;
  idx := ListBoxComp.ItemIndex;
  if idx < 0 then
      idx := 0;
  idx := (idx + ADelta) mod ListBoxComp.Items.Count;
  if idx < 0 then
      idx := idx + ListBoxComp.Items.Count;
  ListBoxComp.ItemIndex := idx;
  ListBoxComp.TopIndex := idx;
end;

procedure TZScriptCompilerForm.AcceptCompletion;
var
  member: TZPSMemberInfo;
  memberName: string;
  memberKind: TZPSMemberKind;
  prefixLen, lineIdx: Integer;
  needParen, hasParen: Boolean;
  lineText: string;
begin
  if (FCompletion = nil) or (ListBoxComp = nil) or
     (ListBoxComp.ItemIndex < 0) or
     (ListBoxComp.ItemIndex >= ListBoxComp.Items.Count) then
      Exit;
  member := TZPSMemberInfo(ListBoxComp.Items.Objects[ListBoxComp.ItemIndex]);
  if member = nil then
      Exit;
  memberName := member.Name;
  memberKind := member.Kind;
  prefixLen := FCompPrefixLen;
  if prefixLen > 0 then
  begin
    SynEdit.BlockBegin := Point(SynEdit.CaretX - prefixLen, SynEdit.CaretY);
    SynEdit.BlockEnd := Point(SynEdit.CaretX, SynEdit.CaretY);
  end;
  SynEdit.SelText := memberName;
  CloseMemberCompletion;
  SynEdit.SetFocus;

  needParen := memberKind in [zmkMethod, zmkConstructor];
  if needParen then
  begin
    lineIdx := SynEdit.CaretY - 1;
    hasParen := False;
    if (lineIdx >= 0) and (lineIdx < SynEdit.Lines.Count) then
    begin
      lineText := SynEdit.Lines[lineIdx];
      if (SynEdit.CaretX >= 1) and (SynEdit.CaretX <= Length(lineText)) and
         (lineText[SynEdit.CaretX] = '(') then
          hasParen := True;
    end;
    if not hasParen then
        SynEdit.SelText := '(';
    UpdateSignatureAtCaret;
  end;
end;

procedure TZScriptCompilerForm.ListBoxCompEnter(Sender: TObject);
begin
  { 成员补全列表只作为拾取列表，不保留键盘焦点；鼠标拖动/点选后立即
    将焦点还给编辑器，避免随后退格或继续输入过滤字符落到列表而失效。 }
  if (FCompletion <> nil) and PanelCompletion.Visible and (SynEdit <> nil) and
     (not SynEdit.Focused) then
      SynEdit.SetFocus;
end;

procedure TZScriptCompilerForm.ListBoxCompClick(Sender: TObject);
var
  idx: Integer;
begin
  if (ListBoxComp = nil) or (not PanelCompletion.Visible) then
      Exit;
  idx := ListBoxComp.ItemIndex;
  if idx >= 0 then
      AcceptCompletion;
end;

procedure TZScriptCompilerForm.ListBoxCompDblClick(Sender: TObject);
begin
  AcceptCompletion;
end;

procedure TZScriptCompilerForm.TriggerIntelliSenseAtCaret;
begin
  CloseSignatureHelp;
  UpdateMemberCompletionAtCaret;
end;

procedure TZScriptCompilerForm.SynEditKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  FSuppressKeyUp := False;
  if (FCompletion <> nil) and PanelCompletion.Visible then
  begin
    case Key of
      VK_ESCAPE:
        begin
          CloseMemberCompletion;
          FSuppressKeyUp := True;
          Key := 0;
          Exit;
        end;
      VK_RETURN, VK_TAB:
        begin
          AcceptCompletion;
          FSuppressKeyUp := True;
          Key := 0;
          Exit;
        end;
      VK_UP:
        begin
          MoveCompletionSelection(-1);
          FSuppressKeyUp := True;
          Key := 0;
          Exit;
        end;
      VK_DOWN:
        begin
          MoveCompletionSelection(1);
          FSuppressKeyUp := True;
          Key := 0;
          Exit;
        end;
      VK_LEFT, VK_RIGHT, VK_HOME, VK_END, VK_PRIOR, VK_NEXT:
        begin
          CloseMemberCompletion;
          CloseSignatureHelp;
        end;
    end;
  end;
  if (Key = VK_ESCAPE) and FSigOpen then
  begin
    CloseSignatureHelp;
    FSuppressKeyUp := True;
    Key := 0;
  end;
  if Key = VK_ESCAPE then
      HideHover;
end;

procedure TZScriptCompilerForm.SynEditKeyUp(Sender: TObject; var Key: Word;
  Shift: TShiftState);
var
  ch: Char;
  hasCh: Boolean;
begin
  HideHover;
  if FSuppressKeyUp then
  begin
    FSuppressKeyUp := False;
    Exit;
  end;
  if IsModifierKey(Key) then
      Exit;
  if (ssCtrl in Shift) or (ssAlt in Shift) then
  begin
    { Ctrl+Backspace/Ctrl+Delete 也会修改文本，补全/签名浮层需要同步刷新；
      其它带 Ctrl/Alt 的快捷键不保持旧浮层。 }
    if (FCompletion <> nil) and PanelCompletion.Visible then
    begin
      if (Key in [VK_BACK, VK_DELETE]) and (not (ssAlt in Shift)) then
          UpdateMemberCompletionAtCaret
      else
          CloseMemberCompletion;
    end;
    if FSigOpen then
    begin
      if (Key in [VK_BACK, VK_DELETE]) and (not (ssAlt in Shift)) then
          UpdateSignatureAtCaret
      else
          CloseSignatureHelp;
    end;
    Exit;
  end;
  hasCh := EditorCharBeforeCaret(ch);

  if hasCh and (ch = '.') then
  begin
    CloseSignatureHelp;
    UpdateMemberCompletionAtCaret;
    Exit;
  end;
  if hasCh and (ch = '(') then
  begin
    CloseMemberCompletion;
    UpdateSignatureAtCaret;
    Exit;
  end;

  if (FCompletion <> nil) and PanelCompletion.Visible then
  begin
    if (Key = VK_BACK) or (Key = VK_DELETE) or
       (hasCh and IsIdentChar(ch)) then
        UpdateMemberCompletionAtCaret
    else
        CloseMemberCompletion;
    Exit;
  end;

  if FSigOpen then
  begin
    if (Key = VK_BACK) or (Key = VK_DELETE) or
       (hasCh and (ch in [',', ')', ';', '.', ' ', #9])) or
       (hasCh and IsIdentChar(ch)) then
        UpdateSignatureAtCaret
    else
        CloseSignatureHelp;
  end;
end;

procedure TZScriptCompilerForm.SynEditMouseDown(Sender: TObject;
  Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  pt: TPoint;
  byteCol: Integer;
begin
  HideHover;
  TimerHover.Enabled := False;
  if Button = mbLeft then
  begin
    if ssCtrl in Shift then
    begin
      pt := SynEdit.PixelsToRowColumn(Point(X, Y));
      if (pt.Y >= 1) and (pt.Y <= SynEdit.Lines.Count) and (pt.X >= 1) then
      begin
        byteCol := ByteColAt(pt.Y, pt.X);
        CloseMemberCompletion;
        CloseSignatureHelp;
        JumpToDeclarationAt(pt.Y, byteCol, True);
        Exit;
      end;
    end;
  end;
  CloseMemberCompletion;
  CloseSignatureHelp;
end;

procedure TZScriptCompilerForm.SynEditMouseMove(Sender: TObject;
  Shift: TShiftState; X, Y: Integer);
begin
  if (FCompletion <> nil) and PanelCompletion.Visible then
      Exit;
  FHoverX := X;
  FHoverY := Y;
  TimerHover.Enabled := False;
  TimerHover.Enabled := True;
end;

procedure TZScriptCompilerForm.SynEditMouseLeave(Sender: TObject);
begin
  TimerHover.Enabled := False;
  HideHover;
end;

procedure TZScriptCompilerForm.TimerHoverTimer(Sender: TObject);
begin
  TimerHover.Enabled := False;
  if FClosing or (FCompletion <> nil) and PanelCompletion.Visible then
      Exit;
  ShowHoverAtPoint(FHoverX, FHoverY);
end;

procedure TZScriptCompilerForm.HideHover;
begin
  if PanelHover <> nil then
      PanelHover.Visible := False;
end;

procedure TZScriptCompilerForm.ShowHoverAtPoint(X, Y: Integer);
var
  pt: TPoint;
  byteCol: Integer;
begin
  HideHover;
  if (FEngine = nil) or (SynEdit = nil) then
      Exit;
  pt := SynEdit.PixelsToRowColumn(Point(X, Y));
  if (pt.Y < 1) or (pt.Y > SynEdit.Lines.Count) or (pt.X < 1) then
      Exit;
  byteCol := ByteColAt(pt.Y, pt.X);
  ShowHoverFor(pt.Y, byteCol, X, Y);
end;

procedure TZScriptCompilerForm.ShowHoverFor(ALine, AByteCol, AX, AY: Integer);
var
  res: TZPSFindDeclarationResult;
  sym: TZPSSymbolInfo;
  line1, line2, line3, loc, flags: string;
  screenPt, clientPt: TPoint;
  hoverWidth, hoverHeight: Integer;
begin
  HideHover;
  if (FEngine = nil) or (ALine < 1) or (ALine > SynEdit.Lines.Count) then
      Exit;
  try
    res := FEngine.FindDeclaration(SynEdit.Lines.Text, ALine, AByteCol);
    if res = nil then
        Exit;
    try
      if (not res.Found) or (res.Symbol = nil) then
          Exit;
      sym := res.Symbol;
      LabelHoverTitle.Caption := Format('[%s] %s', [sym.KindName,
        sym.QualifiedName]);
      line1 := sym.Signature;
      if line1 = '' then
          line1 := sym.DisplayText;
      if line1 = '' then
          line1 := sym.Name;
      loc := '';
      if sym.UnitName <> '' then
          loc := UiT('单元 ', 'Unit ') + sym.UnitName;
      if sym.Line > 0 then
      begin
        if loc <> '' then
            loc := loc + ' · ';
        loc := loc + Format(UiT('第 %d 行第 %d 列', 'line %d, col %d'),
          [sym.Line, sym.Column]);
      end
      else if loc = '' then
          loc := UiT('宿主 / 引擎内置符号', 'Host / engine built-in symbol');
      flags := '';
      if sym.IsInherited then
          flags := flags + UiT('继承成员  ', 'inherited  ');
      if sym.IsClassMember or sym.IsStatic then
          flags := flags + UiT('静态 / 类成员  ', 'static / class member  ');
      if sym.IsLocal then
          flags := flags + UiT('局部声明  ', 'local declaration  ');
      if sym.IsOverload then
          flags := flags + UiT('重载  ', 'overload  ');
      if flags <> '' then
          loc := loc + ' · ' + Trim(flags);
      line2 := loc;
      line3 := UiT('Ctrl+Click 跳转到声明；提示由 FindDeclaration 生成。',
        'Ctrl+Click to go to declaration; generated by FindDeclaration.');

      MemoHover.Lines.BeginUpdate;
      try
        MemoHover.Lines.Clear;
        MemoHover.Lines.Add(line1);
        MemoHover.Lines.Add(line2);
        MemoHover.Lines.Add(line3);
      finally
        MemoHover.Lines.EndUpdate;
      end;
      hoverWidth := 500;
      hoverHeight := 124;
      PanelHover.Width := hoverWidth;
      PanelHover.Height := hoverHeight;
      PanelHover.ClientWidth := hoverWidth;
      PanelHover.ClientHeight := hoverHeight;
      MemoHover.Height := 82;
      screenPt := SynEdit.ClientToScreen(Point(AX, AY));
      clientPt := ScreenToClient(screenPt);
      Inc(clientPt.X, 16);
      Inc(clientPt.Y, 18);
      if clientPt.X + hoverWidth > ClientWidth - 6 then
          clientPt.X := ClientWidth - hoverWidth - 6;
      if clientPt.X < 6 then
          clientPt.X := 6;
      if clientPt.Y + hoverHeight > ClientHeight - 6 then
          clientPt.Y := clientPt.Y - hoverHeight - 24;
      if clientPt.Y < 6 then
          clientPt.Y := 6;
      PanelHover.Left := clientPt.X;
      PanelHover.Top := clientPt.Y;
      PanelHover.Visible := True;
      PanelHover.BringToFront;
    finally
      res.Free;
    end;
  except
    HideHover;
  end;
end;

procedure TZScriptCompilerForm.PaintBoxSigPaint(Sender: TObject);
var
  cv: TCanvas;
  highlightStart, highlightLen, posIdx, i: Integer;
  paramName, fullText, before, activeParam, afterText: string;
  x, y, availW: Integer;
  r: TRect;
begin
  cv := PaintBoxSig.Canvas;
  cv.Brush.Style := bsSolid;
  cv.Brush.Color := FPalette.Surface;
  cv.FillRect(PaintBoxSig.ClientRect);
  if FSigSignature = '' then
      Exit;

  SetCanvasFont(cv, 'Consolas', -16, [], FPalette.Text);
  { 按实际像素宽度截断并加省略号，避免长签名越出面板右边界。 }
  availW := PaintBoxSig.ClientWidth - 12;
  if availW < 24 then
      availW := 24;
  fullText := FitTextToWidth(cv, FSigSignature, availW);
  highlightStart := 0;
  highlightLen := 0;

  if FSigParamText <> '' then
  begin
    posIdx := Pos(LowerCase(FSigParamText), LowerCase(fullText));
    if posIdx = 0 then
    begin
      paramName := FSigParamText;
      i := Pos(':', paramName);
      if i > 0 then
          paramName := Trim(Copy(paramName, 1, i - 1));
      if paramName <> '' then
          posIdx := Pos(LowerCase(paramName), LowerCase(fullText));
      if posIdx > 0 then
      begin
        highlightStart := posIdx;
        highlightLen := Length(paramName);
      end;
    end
    else
    begin
      highlightStart := posIdx;
      highlightLen := Length(FSigParamText);
    end;
  end;

  x := 6;
  y := (PaintBoxSig.ClientHeight - cv.TextHeight('Ag')) div 2;
  if y < 2 then
      y := 2;
  r := Rect(2, 0, PaintBoxSig.ClientWidth - 2, PaintBoxSig.ClientHeight);

  if highlightStart > 0 then
  begin
    before := Copy(fullText, 1, highlightStart - 1);
    activeParam := Copy(fullText, highlightStart, highlightLen);
    afterText := Copy(fullText, highlightStart + highlightLen, MaxInt);
    cv.Font.Color := FPalette.Text;
    DrawClippedText(cv, Rect(x, y, r.Right, r.Bottom), before, False);
    x := x + cv.TextWidth(before);
    cv.Brush.Color := FPalette.AccentSoft;
    cv.FillRect(Rect(x - 2, y - 2, x + cv.TextWidth(activeParam) + 2,
      y + cv.TextHeight('Ag') + 2));
    cv.Font.Color := FPalette.Accent;
    cv.Font.Style := [fsBold];
    DrawClippedText(cv, Rect(x, y, r.Right, r.Bottom), activeParam, False);
    x := x + cv.TextWidth(activeParam);
    cv.Font.Style := [];
    cv.Font.Color := FPalette.Text;
    DrawClippedText(cv, Rect(x, y, r.Right, r.Bottom), afterText, False);
  end
  else
  begin
    cv.Font.Color := FPalette.Accent;
    DrawClippedText(cv, Rect(x, y, r.Right, r.Bottom), fullText, False);
  end;
  cv.Font.Style := [];
end;

{ -----------------------------------------------------------------------------
  语法检查 / 结构 / 全局搜索
  ----------------------------------------------------------------------------- }

procedure TZScriptCompilerForm.ClearDiagEntries;
var
  i: Integer;
begin
  if FDiagEntries <> nil then
  begin
    for i := 0 to FDiagEntries.Count - 1 do
        TObject(FDiagEntries[i]).Free;
    FDiagEntries.Clear;
  end;
  if ListDiagnostics <> nil then
      ListDiagnostics.Items.Clear;
end;

function TZScriptCompilerForm.RunSyntaxCheck(AJumpToFirst: Boolean;
  ASwitchOnClean: Boolean): Boolean;
var
  check: TZPSSyntaxCheck;
  issue: TZPSSyntaxIssue;
  entry: TDiagEntry;
  i, firstLine, firstCol, lineNo, colNo, displayCol: Integer;
  summary, msg, src: string;
  clean: Boolean;
begin
  Result := False;
  if (FEngine = nil) or (SynEdit = nil) then
      Exit;
  ClearDiagEntries;
  firstLine := 0;
  firstCol := 1;
  src := SynEdit.Lines.Text;
  try
    check := FEngine.CreateSyntaxCheck(src);
    if check = nil then
        Exit;
    try
      clean := check.Check;
      Result := clean;
      if clean then
      begin
        summary := UiT('语法检查：通过 · 0 处问题',
          'Syntax check: passed · 0 issues');
        LabelDiagSummary.Caption := summary;
        LabelDiagSummary.Font.Color := FPalette.Success;
        SetStatus(UiT('语法检查通过，没有发现语法错误',
          'Syntax check passed; no syntax errors found'));
        if AJumpToFirst and ASwitchOnClean then
            PageBottom.ActivePage := TabDiagnostics;
        Exit;
      end;

      ListDiagnostics.Items.BeginUpdate;
      try
        for i := 0 to check.IssueCount - 1 do
        begin
          issue := check.Issue[i];
          msg := issue.MessageText;
          lineNo := issue.Line;
          colNo := issue.Column;
          { 防御旧版引擎或极端容错路径返回的 0 行/0 列诊断：优先按
            字节偏移反算真实行列，拿不到偏移才退到 1:1，绝不显示 0:0。 }
          if (lineNo < 1) or (colNo < 1) then
          begin
            if issue.Position > 0 then
                LineColAtBytePos(src, issue.Position, lineNo, colNo)
            else
            begin
              lineNo := 1;
              colNo := 1;
            end;
          end;
          if lineNo < 1 then
              lineNo := 1;
          if colNo < 1 then
              colNo := 1;
          if (SynEdit.Lines.Count > 0) and (lineNo > SynEdit.Lines.Count) then
              lineNo := SynEdit.Lines.Count;
          entry := TDiagEntry.Create(lineNo, colNo, msg, issue.Fatal);
          FDiagEntries.Add(entry);
          if firstLine = 0 then
          begin
            firstLine := lineNo;
            firstCol := colNo;
          end;
          displayCol := CharColAt(lineNo, colNo);
          if issue.Fatal then
              msg := UiT('致命 · ', 'Fatal · ') + msg;
          ListDiagnostics.Items.AddObject(Format(UiT('第 %d 行，第 %d 列  ·  %s',
            'Line %d, Col %d  ·  %s'),
            [lineNo, displayCol, msg]), entry);
        end;
      finally
        ListDiagnostics.Items.EndUpdate;
      end;
      summary := Format(UiT('语法检查：%d 处问题 · 双击定位',
        'Syntax check: %d issue(s) · double-click to locate'), [check.IssueCount]);
      LabelDiagSummary.Caption := summary;
      LabelDiagSummary.Font.Color := FPalette.Danger;
      if AJumpToFirst then
      begin
        PageBottom.ActivePage := TabDiagnostics;
        if firstLine > 0 then
        begin
          displayCol := CharColAt(firstLine, firstCol);
          JumpToLineColumn(firstLine, displayCol);
          SetStatus(Format(UiT('语法检查发现 %d 处问题，已定位到第 %d 行第 %d 列',
            'Syntax check found %d issue(s); located at line %d, column %d'),
            [check.IssueCount, firstLine, displayCol]), True);
        end
        else
            SetStatus(Format(UiT('语法检查发现 %d 处问题',
              'Syntax check found %d issue(s)'), [check.IssueCount]), True);
      end
      else
          SetStatus(Format(UiT('语法检查发现 %d 处问题',
            'Syntax check found %d issue(s)'), [check.IssueCount]), True);
    finally
      DisposeObject(check);
    end;
  except
    on E: Exception do
    begin
      Result := False;
      summary := UiT('语法检查异常：', 'Syntax check error: ') + E.Message;
      LabelDiagSummary.Caption := summary;
      LabelDiagSummary.Font.Color := FPalette.Danger;
      SetStatus(summary, True);
    end;
  end;
end;

procedure TZScriptCompilerForm.ListDiagnosticsDblClick(Sender: TObject);
var
  idx: Integer;
  entry: TDiagEntry;
begin
  idx := ListDiagnostics.ItemIndex;
  if (idx < 0) or (idx >= FDiagEntries.Count) then
      Exit;
  entry := TDiagEntry(FDiagEntries[idx]);
  if entry.Line > 0 then
      JumpToLineColumn(entry.Line, CharColAt(entry.Line, entry.Column));
end;

procedure TZScriptCompilerForm.RefreshOutline;
var
  i: Integer;
  sym: TScriptSymbol;
begin
  if (FSymbolIndex = nil) or (ListOutline = nil) then
      Exit;
  FSymbolIndex.Rebuild(SynEdit.Lines.Text);
  FIndexDirty := False;
  ListOutline.Items.BeginUpdate;
  try
    ListOutline.Items.Clear;
    for i := 0 to FSymbolIndex.Count - 1 do
    begin
      sym := FSymbolIndex.GetSymbol(i);
      ListOutline.Items.AddObject(Format('%4d  [%s] %s', [sym.Line,
        ScriptSymbolKindName(sym.Kind), sym.FullName]), sym);
    end;
    if ListOutline.Items.Count = 0 then
        ListOutline.Items.Add(UiT('当前脚本没有可索引的声明',
          'No indexable declarations in this script'));
  finally
    ListOutline.Items.EndUpdate;
  end;
end;

procedure TZScriptCompilerForm.ListOutlineDblClick(Sender: TObject);
var
  sym: TScriptSymbol;
begin
  if ListOutline.ItemIndex < 0 then
      Exit;
  sym := TScriptSymbol(ListOutline.Items.Objects[ListOutline.ItemIndex]);
  if sym = nil then
      Exit;
  JumpToLineColumn(sym.Line, 1);
  SetStatus(Format(UiT('已跳转到第 %d 行：%s', 'Jumped to line %d: %s'),
    [sym.Line, sym.FullName]));
end;

procedure TZScriptCompilerForm.ClearSearchEntries;
var
  i: Integer;
begin
  if FSearchEntries <> nil then
  begin
    for i := 0 to FSearchEntries.Count - 1 do
        TObject(FSearchEntries[i]).Free;
    FSearchEntries.Clear;
  end;
  if ListSearch <> nil then
      ListSearch.Items.Clear;
end;

function TZScriptCompilerForm.PendingSearchEntry: TScriptSearchEntry;
begin
  Result := nil;
  if (ListSearch = nil) or (ListSearch.ItemIndex < 0) or
     (ListSearch.ItemIndex >= ListSearch.Items.Count) then
      Exit;
  if ListSearch.Items.Objects[ListSearch.ItemIndex] is TScriptSearchEntry then
      Result := TScriptSearchEntry(ListSearch.Items.Objects[
        ListSearch.ItemIndex]);
end;

procedure TZScriptCompilerForm.AddSearchEntry(const ATitle, ADetail,
  ABadge: string; ALine, ACol: Integer; const AUnitName: string;
  ASeen: TStringList);
var
  key: string;
  entry: TScriptSearchEntry;
begin
  key := LowerCase(ABadge + '|' + AUnitName + '|' + ATitle + '|' +
    IntToStr(ALine) + '|' + IntToStr(ACol));
  if ASeen.IndexOf(key) >= 0 then
      Exit;
  ASeen.Add(key);
  entry := TScriptSearchEntry.Create(ATitle, ADetail, ABadge, ALine, ACol,
    AUnitName);
  FSearchEntries.Add(entry);
  ListSearch.Items.AddObject(ATitle, entry);
end;

procedure TZScriptCompilerForm.AddSearchPlaceholder(const AText: string);
begin
  ListSearch.Items.AddObject(AText, nil);
end;

procedure TZScriptCompilerForm.AddBuiltinSearch(const AQuery: string;
  ASeen: TStringList; var AEnvCount: Integer);
var
  i: Integer;
begin
  for i := Low(CBuiltinNames) to High(CBuiltinNames) do
  begin
    if ContainsTextLoose(CBuiltinNames[i], AQuery) or
       ContainsTextLoose(CBuiltinSigs[i], AQuery) then
    begin
      AddSearchEntry(CBuiltinNames[i], CBuiltinSigs[i] +
        UiT(' · 引擎内置', ' · engine built-in'),
        UiT('内置', 'Built-in'), 0, 0, '', ASeen);
      Inc(AEnvCount);
    end;
  end;
end;

function TZScriptCompilerForm.BuildHostMethodSignature(
  AInfo: TZPSHostMethodInfo): string;
var
  i: Integer;
  params: string;
begin
  params := '';
  if AInfo.ParamNames <> nil then
    for i := 0 to High(AInfo.ParamNames) do
    begin
      if params <> '' then
          params := params + '; ';
      if i <= High(AInfo.ParamKinds) then
          params := params + AInfo.ParamNames[i] + ': ' +
            ValueKindName(AInfo.ParamKinds[i])
      else
          params := params + AInfo.ParamNames[i];
    end;
  if AInfo.IsConstructor then
      Result := 'constructor ' + AInfo.Name + '(' + params + ')'
  else if AInfo.IsClassMethod or AInfo.IsStatic then
      Result := 'class function ' + AInfo.Name + '(' + params + '): ' +
        ValueKindName(AInfo.ReturnKind)
  else if AInfo.ReturnKind = zvVoid then
      Result := 'procedure ' + AInfo.Name + '(' + params + ')'
  else
      Result := 'function ' + AInfo.Name + '(' + params + '): ' +
        ValueKindName(AInfo.ReturnKind);
end;

procedure TZScriptCompilerForm.AddHostSearch(const AQuery: string;
  ASeen: TStringList; var AHostCount: Integer);
var
  reg: TZPSHostRegistry;
  i, j: Integer;
  cls: TZPSHostClassInfo;
  meth: TZPSHostMethodInfo;
  prop: TZPSHostPropertyInfo;
  glob: TZPSHostGlobalInfo;
  en: TZPSHostEnumInfo;
  member: TZPSHostEnumMemberInfo;
  q, title, detail: string;
begin
  reg := FEngine.HostRegistry;
  if reg = nil then
      Exit;
  q := LowerCase(Trim(AQuery));

  for i := 0 to reg.Classes.Count - 1 do
  begin
    cls := TZPSHostClassInfo(reg.Classes[i]);
    if ContainsTextLoose(cls.Name, AQuery) then
    begin
      detail := 'class ' + cls.Name;
      if cls.BaseName <> '' then
          detail := detail + '(' + cls.BaseName + ')';
      detail := detail + UiT(' · 宿主类', ' · host class');
      AddSearchEntry(cls.Name, detail, UiT('宿主类', 'Host'), 0, 0, '', ASeen);
      Inc(AHostCount);
    end;
    for j := 0 to cls.Methods.Count - 1 do
    begin
      meth := TZPSHostMethodInfo(cls.Methods[j]);
      title := cls.Name + '.' + meth.Name;
      if ContainsTextLoose(title, AQuery) or ContainsTextLoose(meth.Name, AQuery) then
      begin
        AddSearchEntry(title, BuildHostMethodSignature(meth) +
          UiT(' · 宿主方法', ' · host method'),
          UiT('方法', 'Method'), 0, 0, '', ASeen);
        Inc(AHostCount);
      end;
    end;
    for j := 0 to cls.Properties.Count - 1 do
    begin
      prop := TZPSHostPropertyInfo(cls.Properties[j]);
      title := cls.Name + '.' + prop.Name;
      if ContainsTextLoose(title, AQuery) or ContainsTextLoose(prop.Name, AQuery) then
      begin
        detail := 'property ' + prop.Name + ': ' + ValueKindName(prop.ValueKind) +
          UiT(' · 宿主属性', ' · host property');
        AddSearchEntry(title, detail, UiT('属性', 'Property'), 0, 0, '', ASeen);
        Inc(AHostCount);
      end;
    end;
  end;

  for i := 0 to reg.Functions.Count - 1 do
  begin
    meth := TZPSHostMethodInfo(reg.Functions[i]);
    if ContainsTextLoose(meth.Name, AQuery) then
    begin
      AddSearchEntry(meth.Name, BuildHostMethodSignature(meth) +
        UiT(' · 宿主函数', ' · host function'),
        UiT('函数', 'Func'), 0, 0, '', ASeen);
      Inc(AHostCount);
    end;
  end;

  for i := 0 to reg.Globals.Count - 1 do
  begin
    glob := TZPSHostGlobalInfo(reg.Globals[i]);
    if ContainsTextLoose(glob.Name, AQuery) then
    begin
      detail := 'global ' + glob.Name;
      if glob.IsConstant then
          detail := detail + UiT(' · 宿主常量', ' · host constant')
      else
          detail := detail + UiT(' · 宿主变量', ' · host variable');
      AddSearchEntry(glob.Name, detail, UiT('变量', 'Var'), 0, 0, '', ASeen);
      Inc(AHostCount);
    end;
  end;

  for i := 0 to reg.Enums.Count - 1 do
  begin
    en := TZPSHostEnumInfo(reg.Enums[i]);
    if ContainsTextLoose(en.Name, AQuery) then
    begin
      AddSearchEntry(en.Name, 'type ' + en.Name + ' = (...) · ' +
        UiT('宿主枚举', 'host enum'), UiT('枚举', 'Enum'), 0, 0, '', ASeen);
      Inc(AHostCount);
    end;
    for j := 0 to en.Members.Count - 1 do
    begin
      member := TZPSHostEnumMemberInfo(en.Members[j]);
      title := en.Name + '.' + member.Name;
      if ContainsTextLoose(title, AQuery) or ContainsTextLoose(member.Name, AQuery) then
      begin
        detail := Format(UiT('%s.%s = %d · 宿主枚举项',
          '%s.%s = %d · host enum member'), [en.Name, member.Name, member.Value]);
        AddSearchEntry(title, detail, UiT('枚举', 'Enum'), 0, 0, '', ASeen);
        Inc(AHostCount);
      end;
    end;
  end;
  if q = '' then ;
end;

procedure TZScriptCompilerForm.RefreshSearch;
var
  query: string;
  res: TZPSSymbolSearchResult;
  sym: TZPSSymbolInfo;
  i, scriptCount, envCount, hostCount, total: Integer;
  seen: TStringList;
  detail, loc, flags: string;
  entry: TScriptSearchEntry;
  summary: string;
  truncated: Boolean;
begin
  if (FEngine = nil) or (ListSearch = nil) then
      Exit;
  ClearSearchEntries;
  query := Trim(EditSymbolSearch.Text);
  if query = '' then
  begin
    LabelSearchSummary.Caption := UiT(
      '输入关键字搜索，如 Add、TCounter、TDemoHost',
      'Type a keyword, e.g. Add, TCounter, TDemoHost');
    AddSearchPlaceholder(UiT(
      '输入函数、类或成员名开始搜索；范围包括当前脚本、已加载单元、引擎内置函数与宿主函数/类。',
      'Start typing to search script, units, built-ins, and host symbols.'));
    ListSearch.Invalidate;
    Exit;
  end;

  seen := TStringList.Create;
  seen.Sorted := True;
  truncated := False;
  try
    scriptCount := 0;
    envCount := 0;
    hostCount := 0;

    res := FEngine.SearchSymbols(SynEdit.Lines.Text, query, CMaxSearchResults);
    if res <> nil then
    begin
      try
        truncated := res.Truncated;
        for i := 0 to res.Symbols.Count - 1 do
        begin
          sym := res.Symbols[i];
          detail := sym.Signature;
          if detail = '' then
              detail := sym.DisplayText;
          if detail = '' then
              detail := sym.Name;
          if sym.TypeName <> '' then
              detail := detail + ' : ' + sym.TypeName;
          loc := '';
          if sym.UnitName <> '' then
              loc := loc + sym.UnitName + ' · ';
          if sym.Line > 0 then
              loc := loc + Format(UiT('第 %d 行', 'line %d'), [sym.Line])
          else
              loc := loc + UiT('脚本符号', 'script symbol');
          flags := '';
          if sym.IsInherited then
              flags := flags + UiT('继承 ', 'inherited ');
          if sym.IsClassMember or sym.IsStatic then
              flags := flags + UiT('静态 ', 'static ');
          if sym.IsLocal then
              flags := flags + UiT('局部 ', 'local ');
          if flags <> '' then
              loc := loc + ' · ' + Trim(flags);
          detail := detail + ' · ' + loc;
          AddSearchEntry(sym.QualifiedName, detail,
            SymbolKindBadge(sym.Kind), sym.Line, sym.Column, sym.UnitName, seen);
          Inc(scriptCount);
        end;
        summary := '';
        if truncated then
            summary := UiT('（结果较多，仅显示前 300 条）',
              '(many results; showing first 300)');
      finally
        res.Free;
      end;
    end;

    AddBuiltinSearch(query, seen, envCount);
    AddHostSearch(query, seen, hostCount);

    total := FSearchEntries.Count;
    if total = 0 then
    begin
      LabelSearchSummary.Caption := Format(UiT(
        '未找到“%s”相关符号 · 可放宽关键字或检查拼写',
        'No symbols found for "%s" · try a broader keyword or check spelling'),
        [query]);
      AddSearchPlaceholder(Format(UiT(
        '没有找到与“%s”匹配的声明。请换一个函数名、类名或成员名。',
        'No declarations matched "%s". Try another name.'),
        [query]));
    end
    else
    begin
      summary := Format(UiT('共 %d 条 · 脚本/单元 %d · 内置 %d · 宿主 %d',
        '%d result(s) · script/unit %d · built-in %d · host %d'),
        [total, scriptCount, envCount, hostCount]);
      if truncated then
          summary := summary + UiT('（已截断）', ' (truncated)');
      LabelSearchSummary.Caption := summary + UiT(' · 双击跳转',
        ' · double-click to jump');
    end;
    ListSearch.Invalidate;
  finally
    seen.Free;
  end;
  if (ListSearch.ItemIndex < 0) and (ListSearch.Items.Count > 0) and
     (FSearchEntries.Count > 0) then
      ListSearch.ItemIndex := 0;
end;

procedure TZScriptCompilerForm.EditSymbolSearchChange(Sender: TObject);
begin
  HideHover;
  if FLoadingUI then
      Exit;
  TimerSearch.Enabled := False;
  TimerSearch.Enabled := True;
end;

procedure TZScriptCompilerForm.TimerSearchTimer(Sender: TObject);
begin
  TimerSearch.Enabled := False;
  RefreshSearch;
end;

procedure TZScriptCompilerForm.BtnClearSearchClick(Sender: TObject);
begin
  EditSymbolSearch.Text := '';
  RefreshSearch;
  EditSymbolSearch.SetFocus;
end;

procedure TZScriptCompilerForm.ListSearchDblClick(Sender: TObject);
var
  entry: TScriptSearchEntry;
begin
  entry := PendingSearchEntry;
  if entry = nil then
      Exit;
  if (entry.Line > 0) and
     ((entry.OwnerUnit = '') or SameText(entry.OwnerUnit, CurrentUnitName)) then
  begin
    JumpToLineColumn(entry.Line, CharColAt(entry.Line, entry.Col), True);
    SetStatus(Format(UiT('已跳转：%s · 第 %d 行', 'Jumped to %s · line %d'),
      [entry.Title, entry.Line]));
  end
  else if entry.Line > 0 then
      SetStatus(Format(UiT('%s 位于单元 %s 第 %d 行（当前为单缓冲区）',
        '%s is in unit %s line %d (single buffer)'),
        [entry.Title, entry.OwnerUnit, entry.Line]))
  else
      SetStatus(Format(UiT('环境符号：%s · %s', 'Environment symbol: %s · %s'),
        [entry.Title, entry.Detail]));
end;

procedure TZScriptCompilerForm.ListSearchDrawItem(Control: TWinControl;
  Index: Integer; ARect: TRect; State: TOwnerDrawState);
var
  lb: TListBox;
  cv: TCanvas;
  entry: TScriptSearchEntry;
  rTitle, rBadge, rDetail: TRect;
  badgeColor: TColor;
  badgeText: string;
  bw, rightEdge: Integer;
  placeholder: string;
begin
  lb := Control as TListBox;
  cv := lb.Canvas;
  cv.Brush.Style := bsSolid;
  if odSelected in State then
      cv.Brush.Color := FPalette.Selection
  else
      cv.Brush.Color := FPalette.Surface;
  cv.FillRect(ARect);
  if (Index < 0) or (Index >= lb.Items.Count) then
      Exit;

  { 所有绘制都限制在列表客户区内，文字超宽时用原生省略号截断。 }
  rightEdge := ARect.Right - 8;
  if rightEdge > lb.ClientWidth - 2 then
      rightEdge := lb.ClientWidth - 2;
  if rightEdge <= ARect.Left + 16 then
      Exit;

  if not (lb.Items.Objects[Index] is TScriptSearchEntry) then
  begin
    placeholder := lb.Items[Index];
    SetCanvasFont(cv, 'Microsoft YaHei UI', -13, [], FPalette.Muted);
    rTitle := Rect(ARect.Left + 12, ARect.Top + 6, rightEdge,
      ARect.Bottom - 6);
    DrawClippedText(cv, rTitle, placeholder, False, True);
    Exit;
  end;

  entry := TScriptSearchEntry(lb.Items.Objects[Index]);
  badgeText := entry.Badge;
  badgeColor := BadgeColorFor(FPalette, badgeText);
  { 先设好徽章字体再测宽，避免沿用上一行的字体导致宽度失准。 }
  SetCanvasFont(cv, 'Microsoft YaHei UI', -12, [fsBold], badgeColor);
  bw := cv.TextWidth(badgeText) + 14;
  if bw < 36 then
      bw := 36;
  if bw > 72 then
      bw := 72;
  if rightEdge - bw < ARect.Left + 36 then
      bw := rightEdge - ARect.Left - 36;
  rBadge := Rect(rightEdge - bw, ARect.Top + 12, rightEdge,
    ARect.Top + 32);
  cv.Brush.Color := FPalette.Surface2;
  cv.FillRect(rBadge);
  if cv.TextWidth(badgeText) <= rBadge.Width - 4 then
  begin
    cv.Font.Color := badgeColor;
    cv.TextOut(rBadge.Left + (rBadge.Width - cv.TextWidth(badgeText)) div 2,
      rBadge.Top + (rBadge.Height - cv.TextHeight(badgeText)) div 2,
      badgeText);
  end
  else
      DrawClippedText(cv,
        Rect(rBadge.Left + 2, rBadge.Top + 3, rBadge.Right - 2, rBadge.Bottom - 2),
        badgeText, True, False);

  SetCanvasFont(cv, 'Microsoft YaHei UI', -14, [fsBold], FPalette.Text);
  rTitle := Rect(ARect.Left + 12, ARect.Top + 4, rightEdge - bw - 8,
    ARect.Top + 25);
  DrawClippedText(cv, rTitle, entry.Title);

  SetCanvasFont(cv, 'Microsoft YaHei UI', -12, [], FPalette.Muted);
  rDetail := Rect(ARect.Left + 12, ARect.Top + 25, rightEdge - bw - 8,
    ARect.Bottom - 3);
  DrawClippedText(cv, rDetail, entry.Detail);

  cv.Brush.Color := FPalette.BorderSoft;
  cv.FillRect(Rect(ARect.Left + 10, ARect.Bottom - 1, rightEdge - 2,
    ARect.Bottom));
end;

procedure TZScriptCompilerForm.PageRightChange(Sender: TObject);
begin
  if PageRight.ActivePage = TabOutline then
      RefreshOutline;
end;

procedure TZScriptCompilerForm.ListBoxCompDrawItem(Control: TWinControl;
  Index: Integer; ARect: TRect; State: TOwnerDrawState);
var
  lb: TListBox;
  cv: TCanvas;
  member: TZPSMemberInfo;
  rBadge: TRect;
  badge: string;
  badgeColor: TColor;
  nameText, detailText: string;
  rightEdge, nameLeft, nameW, xRight: Integer;
begin
  lb := Control as TListBox;
  cv := lb.Canvas;
  cv.Brush.Style := bsSolid;
  if odSelected in State then
      cv.Brush.Color := FPalette.Selection
  else
      cv.Brush.Color := FPalette.Surface;
  cv.FillRect(ARect);
  if (Index < 0) or (Index >= lb.Items.Count) then
      Exit;
  rightEdge := ARect.Right - 8;
  if rightEdge > lb.ClientWidth - 2 then
      rightEdge := lb.ClientWidth - 2;
  if rightEdge <= ARect.Left + 16 then
      Exit;
  if (lb.Items.Objects[Index] = nil) or
     (not (lb.Items.Objects[Index] is TZPSMemberInfo)) then
  begin
    SetCanvasFont(cv, 'Microsoft YaHei UI', -13, [], FPalette.Text);
    DrawClippedText(cv, Rect(ARect.Left + 10, ARect.Top + 5, rightEdge,
      ARect.Bottom - 2), lb.Items[Index]);
    Exit;
  end;

  member := TZPSMemberInfo(lb.Items.Objects[Index]);
  badge := MemberKindBadge(member.Kind);
  badgeColor := BadgeColorFor(FPalette, badge);
  rBadge := Rect(ARect.Left + 8, ARect.Top + 5, ARect.Left + 30,
    ARect.Top + 23);
  cv.Brush.Color := FPalette.Surface2;
  cv.FillRect(rBadge);
  SetCanvasFont(cv, 'Consolas', -14, [fsBold], badgeColor);
  if cv.TextWidth(badge) <= rBadge.Width - 4 then
      cv.TextOut(rBadge.Left + (rBadge.Width - cv.TextWidth(badge)) div 2,
        rBadge.Top + (rBadge.Height - cv.TextHeight(badge)) div 2, badge);

  nameText := member.Name;
  detailText := SignatureFallbackText(member);
  if Pos(LowerCase(nameText), LowerCase(detailText)) = 1 then
      detailText := Trim(Copy(detailText, Length(nameText) + 1, MaxInt))
  else
      detailText := '';
  if detailText <> '' then
  begin
    if (Length(detailText) > 0) and (detailText[1] = '(') then
        detailText := UiT('参数', 'Params ') + detailText;
  end;
  if member.IsInherited then
      detailText := UiT('继承 · ', 'Inherited · ') + detailText;
  if member.IsClassMember or member.IsStatic then
      detailText := UiT('静态 · ', 'Static · ') + detailText;

  nameLeft := ARect.Left + 38;
  SetCanvasFont(cv, 'Microsoft YaHei UI', -14, [fsBold], FPalette.Text);
  nameW := cv.TextWidth(nameText);
  if detailText <> '' then
  begin
    xRight := nameLeft + nameW + 12;
    if xRight + 24 <= rightEdge then
    begin
      DrawClippedText(cv, Rect(nameLeft, ARect.Top + 4, xRight - 8,
        ARect.Bottom - 2), nameText);
      SetCanvasFont(cv, 'Microsoft YaHei UI', -12, [], FPalette.Muted);
      DrawClippedText(cv, Rect(xRight, ARect.Top + 7, rightEdge,
        ARect.Bottom - 2), detailText);
    end
    else
        DrawClippedText(cv, Rect(nameLeft, ARect.Top + 4, rightEdge,
          ARect.Bottom - 2), nameText);
  end
  else
      DrawClippedText(cv, Rect(nameLeft, ARect.Top + 4, rightEdge,
        ARect.Bottom - 2), nameText);
  cv.Font.Style := [];
end;

{ -----------------------------------------------------------------------------
  调试器：运行 / 暂停 / 单步 / 检查
  ----------------------------------------------------------------------------- }

function TZScriptCompilerForm.IsRunning: Boolean;
begin
  Result := FRunner <> nil;
end;

procedure TZScriptCompilerForm.UpdateRunState;
var
  paused: Boolean;
begin
  paused := (FDebugger <> nil) and FDebugger.Paused;
  if BtnRun <> nil then
      BtnRun.Enabled := not IsRunning;
  if BtnRunToCursor <> nil then
      BtnRunToCursor.Enabled := not IsRunning;
  if BtnPause <> nil then
      BtnPause.Enabled := IsRunning and (FDebugger <> nil) and not paused;
  if BtnStop <> nil then
      BtnStop.Enabled := IsRunning;
  if BtnStepInto <> nil then
      BtnStepInto.Enabled := IsRunning and (FDebugger <> nil) and paused;
  if BtnStepOver <> nil then
      BtnStepOver.Enabled := BtnStepInto.Enabled;
  if BtnStepOut <> nil then
      BtnStepOut.Enabled := BtnStepInto.Enabled;
  if SynEdit <> nil then
  begin
    if IsRunning then
        SynEdit.ReadOnly := True
    else
        SynEdit.ReadOnly := False;
  end;
  if LabelDebugState <> nil then
  begin
    if (FDebugger <> nil) and FDebugger.Paused then
        LabelDebugState.Caption := Format(UiT('状态：已暂停 · 第 %d 行',
          'Status: paused · line %d'), [FDebugger.CurrentLine])
    else if IsRunning then
        LabelDebugState.Caption := UiT('状态：运行中', 'Status: running')
    else
        LabelDebugState.Caption := UiT('状态：未运行', 'Status: idle');
  end;
end;

procedure TZScriptCompilerForm.RunCurrentScript;
begin
  if IsRunning then
  begin
    if (FDebugger <> nil) and FDebugger.Paused then
        FDebugger.Continue;
    Exit;
  end;
  StartDebugRun(-1);
end;

procedure TZScriptCompilerForm.BtnRunClick(Sender: TObject);
begin
  RunCurrentScript;
end;

procedure TZScriptCompilerForm.BtnRunToCursorClick(Sender: TObject);
begin
  if IsRunning then
      Exit;
  StartDebugRun(SynEdit.CaretY);
end;

procedure TZScriptCompilerForm.StartDebugRun(ARunToLine: Integer);
var
  src, expandedSrc: string;
  i, mapped, mappedLine, mappedCol: Integer;
begin
  if IsRunning then
      Exit;
  src := SynEdit.Lines.Text;

  { 运行前先做语法检查。有错就直接把光标跳到第一处错误并停在编辑器里，
    与 Delphi/Lazarus 的“运行前编译并定位错误”一致。 }
  if not RunSyntaxCheck(True, False) then
  begin
    AppendRawLog(UiT('--- 开始运行 ---', '--- Run started ---'));
    AppendLog(UiT('运行前语法检查未通过，已定位到错误位置',
      'Pre-run syntax check failed; cursor moved to the error'), 1);
    AppendDebug('pre-run syntax check failed');
    SetStatus(UiT('语法检查未通过，已定位到错误位置',
      'Syntax check failed; cursor moved to the error'), True);
    Exit;
  end;

  AppendRawLog(UiT('--- 开始运行 ---', '--- Run started ---'));

  ConfigureUnitPaths(FCurrentFile);
  PreloadGenericUnits(src);
  expandedSrc := ExpandGenerics(src);
  FLastRunSrc := src;
  FLastRunExpandedSrc := expandedSrc;

  if not FEngine.Load(expandedSrc) then
  begin
    AppendLog(UiT('加载失败：', 'Load failed: ') + FEngine.LastErrorMessage, 1);
    ClearDiagEntries;
    mappedLine := FEngine.LastErrorLine;
    mappedCol := FEngine.LastErrorColumn;
    if (mappedLine <= 0) and (FEngine.LastErrorPosition > 0) then
        LineColAtBytePos(expandedSrc, FEngine.LastErrorPosition,
          mappedLine, mappedCol);
    if mappedLine > 0 then
        mappedLine := MapExpandedLine(expandedSrc, src, mappedLine);
    if (mappedLine > 0) and (SynEdit.Lines.Count > 0) and
       (mappedLine > SynEdit.Lines.Count) then
        mappedLine := SynEdit.Lines.Count;
    if mappedCol < 1 then
        mappedCol := 1;
    if (mappedLine > 0) and (mappedLine <= SynEdit.Lines.Count) then
    begin
      FDiagEntries.Add(TDiagEntry.Create(mappedLine, mappedCol,
        FEngine.LastErrorMessage, True));
      ListDiagnostics.Items.AddObject(Format(UiT('第 %d 行，第 %d 列  ·  加载失败：%s',
        'Line %d, Col %d  ·  Load failed: %s'),
        [mappedLine, CharColAt(mappedLine, mappedCol),
        FEngine.LastErrorMessage]), TObject(FDiagEntries[0]));
      LabelDiagSummary.Caption := Format(UiT('加载失败：第 %d 行第 %d 列 · %s',
        'Load failed: line %d, col %d · %s'),
        [mappedLine, CharColAt(mappedLine, mappedCol),
        FEngine.LastErrorMessage]);
      LabelDiagSummary.Font.Color := FPalette.Danger;
      PageBottom.ActivePage := TabDiagnostics;
      JumpToLineColumn(mappedLine,
        CharColAt(mappedLine, mappedCol));
    end
    else
    begin
      LabelDiagSummary.Caption := UiT('加载失败：', 'Load failed: ') +
        FEngine.LastErrorMessage;
      LabelDiagSummary.Font.Color := FPalette.Danger;
      PageBottom.ActivePage := TabDiagnostics;
    end;
    SetStatus(UiT('加载失败：', 'Load failed: ') + FEngine.LastErrorMessage, True);
    AppendDebug('load failed: ' + FEngine.LastErrorMessage);
    Exit;
  end;

  FDebugger := FEngine.Debugger;
  FDebugger.WaitForHost := True;
  FDebugger.WaitTimeoutMs := 0;
  FDebugger.OnPause := @HandlePause;

  for i := 0 to High(FBreakLines) do
  begin
    mapped := MapExpandedLine(src, expandedSrc, FBreakLines[i]);
    FDebugger.AddBreakpointLine(mapped);
  end;
  if ARunToLine > 0 then
  begin
    mapped := MapExpandedLine(src, expandedSrc, ARunToLine);
    FDebugger.AddBreakpointLine(mapped);
    FTempBpLine := mapped;
  end
  else
      FTempBpLine := 0;

  FPausedShown := False;
  MemoDebug.Clear;
  AppendDebug(UiT('=== 开始新会话 ===', '=== New debug session ==='));
  AppendDebug(Format(UiT('断点数：%d · 运行到光标：%d',
    'Breakpoints: %d · Run-to-cursor: %d'),
    [Length(FBreakLines), ARunToLine]));

  FRunner := TScriptRunner.Create(Self);
  FRunner.Start;
  UpdateRunState;
  LabelDebugState.Caption := UiT('状态：运行中', 'Status: running');
  SetStatus(UiT(
    '脚本已启动（F4 暂停 · F7 步入 · F8 步过 · ⇧F11 步出 · F5 继续）',
    'Script started (F4 Pause · F7 Step Into · F8 Step Over · Shift+F11 Step Out · F5 Continue)'));
  if ARunToLine > 0 then
      AppendLog(Format(UiT('已在第 %d 行设置临时断点',
        'Temporary breakpoint set at line %d'), [ARunToLine]), 0);
end;

procedure TZScriptCompilerForm.NoteRunFinished(ASucceeded: Boolean;
  AElapsedMs: Int64);
begin
  FSelfTestRunOK := ASucceeded;
  FLastRunSucceeded := ASucceeded;
  FLastRunElapsedMs := AElapsedMs;
  if ASucceeded then
      AppendLog(Format(UiT('运行完成，用时 %d ms', 'Run finished in %d ms'),
        [AElapsedMs]), 0)
  else
      AppendLog(UiT('运行失败：', 'Run failed: ') + FEngine.LastErrorMessage, 1);
end;

procedure TZScriptCompilerForm.FinishRun;
var
  errLine, errCol, displayCol: Integer;
  diag: TDiagEntry;
begin
  if FRunner = nil then
      Exit;
  FRunner.WaitFor;
  FreeAndNil(FRunner);
  if (FDebugger <> nil) and (not FDebugger.Paused) then
      FDebugger.ClearFinished;
  FPausedShown := False;
  UpdateRunState;
  SynEdit.Invalidate;
  if FEngine <> nil then
    if FEngine.LastErrorMessage <> '' then
    begin
      SetStatus(UiT('运行结束：', 'Run ended: ') + FEngine.LastErrorMessage, True);
      { 运行时错误若带位置，映射回编辑器原始行号并跳到出错语句。 }
      errLine := FEngine.LastErrorLine;
      errCol := FEngine.LastErrorColumn;
      if (errLine > 0) and (FLastRunExpandedSrc <> '') then
          errLine := MapExpandedLine(FLastRunExpandedSrc, FLastRunSrc, errLine);
      if (errLine > 0) and (SynEdit.Lines.Count > 0) and
         (errLine > SynEdit.Lines.Count) then
          errLine := SynEdit.Lines.Count;
      if errCol < 1 then
          errCol := 1;
      if (errLine > 0) and (errLine <= SynEdit.Lines.Count) then
      begin
        ClearDiagEntries;
        diag := TDiagEntry.Create(errLine, errCol,
          FEngine.LastErrorMessage, True);
        FDiagEntries.Add(diag);
        displayCol := CharColAt(errLine, errCol);
        ListDiagnostics.Items.AddObject(Format(UiT('第 %d 行，第 %d 列  ·  运行失败：%s',
          'Line %d, Col %d  ·  Runtime failed: %s'),
          [errLine, displayCol, FEngine.LastErrorMessage]), diag);
        LabelDiagSummary.Caption := Format(UiT('运行失败：第 %d 行第 %d 列 · %s',
          'Runtime failed: line %d, col %d · %s'),
          [errLine, displayCol, FEngine.LastErrorMessage]);
        LabelDiagSummary.Font.Color := FPalette.Danger;
        PageBottom.ActivePage := TabDiagnostics;
        JumpToLineColumn(errLine, displayCol);
      end
      else
          AppendDebug('runtime error has no line/column location');
    end
    else
        SetStatus(UiT('运行完成', 'Run completed'));
  if FEngine <> nil then
      FLastRunErrorMessage := FEngine.LastErrorMessage
  else
      FLastRunErrorMessage := '';
  if (FOnRunFinished <> nil) and (not FClosing) then
      FOnRunFinished(Self, FLastRunSucceeded, FLastRunElapsedMs,
        FLastRunErrorMessage);
end;

procedure TZScriptCompilerForm.HandlePause(Sender: TObject;
  AReason: TZPSDebugPauseReason);
begin
  { 工作线程在暂停点内回调。普通模式只标记，由 TimerStatus 绘制 UI；
    自测模式直接在暂停点内发单步/继续，避免与 UI 线程竞态。 }
  if not FSelfTest then
      Exit;
  Inc(FSelfTestPauses);
  if FDebugger <> nil then
  begin
    AppendLog(Format(UiT('自测暂停 #%d · 第 %d 行 · 原因 %d',
      'Self-test pause #%d · line %d · reason %d'), [FSelfTestPauses,
      FDebugger.CurrentLine, Ord(AReason)]), 0);
    if FSelfTestPauses = 1 then
    begin
      { 去掉自测断点再单步，避免 for 循环把断点重复命中，报告里只保留
        一次断点暂停和一次单步暂停。 }
      FDebugger.RemoveBreakpointLine(FDebugger.CurrentLine);
      FDebugger.StepOver;
    end
    else
        FDebugger.Continue;
  end;
end;

procedure TZScriptCompilerForm.ShowPausedState;
var
  line: Integer;
  reasonText: string;
begin
  if FDebugger = nil then
      Exit;
  line := FDebugger.CurrentLine;
  if line > 0 then
  begin
    SynEdit.CaretY := line;
    SynEdit.CaretX := Length(SynEdit.Lines[line - 1]) -
      Length(TrimLeft(SynEdit.Lines[line - 1])) + 1;
    SynEdit.EnsureCursorPosVisible;
  end;
  case FDebugger.PauseReason of
    dprBreakpoint: reasonText := UiT('断点', 'breakpoint');
    dprStep: reasonText := UiT('单步', 'step');
    dprPauseRequest: reasonText := UiT('手动暂停', 'pause requested');
  else
    reasonText := UiT('暂停', 'pause');
  end;
  AppendDebug(Format(UiT('=== 暂停于第 %d 行（%s）===',
    '=== Paused at line %d (%s) ==='), [line, reasonText]));
  if (FTempBpLine > 0) and (FTempBpLine = line) then
  begin
    FDebugger.RemoveBreakpointLine(FTempBpLine);
    FTempBpLine := 0;
  end;
  DumpInspector;
  SynEdit.Invalidate;
  UpdateRunState;
  UpdateCursorStatus;
  SetStatus(Format(UiT('已暂停于第 %d 行（%s）· F7 步入 / F8 步过 / F5 继续',
    'Paused at line %d (%s) · F7 Step Into / F8 Step Over / F5 Continue'),
    [line, reasonText]));
end;

procedure TZScriptCompilerForm.DumpStack;
var
  frames: TZPSDebugFrameInfoList;
  i: Integer;
  f: TZPSDebugFrameInfo;
  frameUnit, frameMethod, selfText: string;
begin
  if FDebugger = nil then
      Exit;
  frames := FDebugger.GetCallStack;
  if frames = nil then
      Exit;
  try
    AppendDebug(UiT('调用栈：', 'Call stack:'));
    if frames.Count = 0 then
        AppendDebug(UiT('  <空>', '  <empty>'));
    for i := 0 to frames.Count - 1 do
    begin
      f := frames[i] as TZPSDebugFrameInfo;
      frameUnit := f.UnitName;
      frameMethod := f.MethodName;
      selfText := f.SelfText;
      AppendDebug(Format(UiT('  #%d %s.%s  第 %d 行  Self=%s',
        '  #%d %s.%s  line %d  Self=%s'),
        [f.Depth, frameUnit, frameMethod, f.Line, selfText]));
    end;
  finally
    DisposeObject(frames);
  end;
end;

procedure TZScriptCompilerForm.DumpVariables(const ATitle: string;
  AVars: TZPSDebugVariableList);
var
  i: Integer;
  v: TZPSDebugVariable;
  varName, varType, varOwner, varValue: string;
begin
  if AVars = nil then
      Exit;
  try
    AppendDebug(ATitle + ':');
    if AVars.Count = 0 then
        AppendDebug(UiT('  <无>', '  <none>'));
    for i := 0 to AVars.Count - 1 do
    begin
      v := AVars[i] as TZPSDebugVariable;
      varName := v.Name;
      varType := v.TypeName;
      varOwner := v.OwnerName;
      varValue := v.ValueText;
      if varOwner <> '' then
          AppendDebug(Format('  %s.%s : %s = %s', [varOwner, varName,
            varType, varValue]))
      else
          AppendDebug(Format('  %s : %s = %s', [varName, varType, varValue]));
    end;
  finally
    DisposeObject(AVars);
  end;
end;

procedure TZScriptCompilerForm.DumpInspector;
begin
  DumpStack;
  DumpVariables(UiT('局部变量', 'Locals'), FDebugger.GetLocals);
  DumpVariables(UiT('全局变量', 'Globals'), FDebugger.GetGlobals);
  DumpVariables(UiT('对象字段', 'Object fields'), FDebugger.GetFields);
end;

procedure TZScriptCompilerForm.BtnStepIntoClick(Sender: TObject);
begin
  if (FDebugger <> nil) and FDebugger.Paused then
  begin
    FPausedShown := False;
    AppendDebug(UiT('--- 步入 F7 ---', '--- Step Into F7 ---'));
    FDebugger.StepInto;
    UpdateRunState;
  end;
end;

procedure TZScriptCompilerForm.BtnStepOverClick(Sender: TObject);
begin
  if (FDebugger <> nil) and FDebugger.Paused then
  begin
    FPausedShown := False;
    AppendDebug(UiT('--- 步过 F8 ---', '--- Step Over F8 ---'));
    FDebugger.StepOver;
    UpdateRunState;
  end;
end;

procedure TZScriptCompilerForm.BtnStepOutClick(Sender: TObject);
begin
  if (FDebugger <> nil) and FDebugger.Paused then
  begin
    FPausedShown := False;
    AppendDebug(UiT('--- 步出 ⇧F11 ---', '--- Step Out Shift+F11 ---'));
    FDebugger.StepOut;
    UpdateRunState;
  end;
end;

procedure TZScriptCompilerForm.BtnPauseClick(Sender: TObject);
begin
  if (FDebugger <> nil) and not FDebugger.Paused then
  begin
    FDebugger.RequestPause;
    SetStatus(UiT('已请求暂停', 'Pause requested'));
  end;
end;

procedure TZScriptCompilerForm.BtnStopClick(Sender: TObject);
begin
  if FDebugger = nil then
      Exit;
  FDebugger.Stop;
  SetStatus(UiT('已请求停止', 'Stop requested'));
  UpdateRunState;
end;

procedure TZScriptCompilerForm.SynEditGutterClick(Sender: TObject; X, Y,
  ALine: Integer; AMark: TSynEditMark);
begin
  if ALine < 1 then
      Exit;
  ToggleBreakLine(ALine);
  SynEdit.Invalidate;
end;

function TZScriptCompilerForm.BreakLineIndex(ALine: Integer): Integer;
var
  i: Integer;
begin
  Result := -1;
  for i := 0 to High(FBreakLines) do
    if FBreakLines[i] = ALine then
      Exit(i);
end;

function TZScriptCompilerForm.IsBreakLine(ALine: Integer): Boolean;
begin
  Result := BreakLineIndex(ALine) >= 0;
end;

procedure TZScriptCompilerForm.ToggleBreakLine(ALine: Integer);
var
  idx, i: Integer;
begin
  if ALine < 1 then
      Exit;
  idx := BreakLineIndex(ALine);
  if idx >= 0 then
  begin
    for i := idx to High(FBreakLines) - 1 do
        FBreakLines[i] := FBreakLines[i + 1];
    SetLength(FBreakLines, Length(FBreakLines) - 1);
    AppendLog(Format(UiT('已移除断点：第 %d 行', 'Breakpoint removed: line %d'),
      [ALine]), 0);
  end
  else
  begin
    SetLength(FBreakLines, Length(FBreakLines) + 1);
    FBreakLines[High(FBreakLines)] := ALine;
    AppendLog(Format(UiT('已设置断点：第 %d 行', 'Breakpoint set: line %d'),
      [ALine]), 0);
  end;
  if IsRunning and (FDebugger <> nil) then
  begin
    if idx >= 0 then
        FDebugger.RemoveBreakpointLine(ALine)
    else
        FDebugger.AddBreakpointLine(ALine);
  end;
  UpdateBreakpointStatus;
end;

procedure TZScriptCompilerForm.UpdateBreakpointStatus;
begin
  if StatusBar = nil then
      Exit;
  if Length(FBreakLines) = 0 then
      StatusBar.Panels[2].Text := UiT('断点 0 · UTF-8 · LCL + FPC',
        'Breakpoints 0 · UTF-8 · LCL + FPC')
  else
      StatusBar.Panels[2].Text := Format(UiT('断点 %d · UTF-8 · LCL + FPC',
        'Breakpoints %d · UTF-8 · LCL + FPC'), [Length(FBreakLines)]);
end;

procedure TZScriptCompilerForm.SynEditSpecialLineColors(Sender: TObject;
  Line: Integer; var Special: Boolean; var FG, BG: TColor);
begin
  Special := False;
  if IsBreakLine(Line) then
  begin
    Special := True;
    FG := FPalette.Text;
    BG := FPalette.DangerSoft;
  end;
  if (FDebugger <> nil) and FDebugger.Paused and
     (FDebugger.CurrentLine = Line) then
  begin
    Special := True;
    FG := FPalette.Text;
    BG := FPalette.WarningSoft;
  end;
end;

{ -----------------------------------------------------------------------------
  主题 / 字体切换事件
  ----------------------------------------------------------------------------- }

procedure TZScriptCompilerForm.ComboLanguageChange(Sender: TObject);
begin
  if FLoadingUI or (ComboLanguage.ItemIndex < 0) then
      Exit;
  if (ComboLanguage.ItemIndex = 0) = FEnglish then
      Exit;
  FEnglish := ComboLanguage.ItemIndex = 0;
  GEditorEnglish := FEnglish;
  SaveSettings;
  ApplyLanguage;
  RunSyntaxCheck(False);
  RefreshOutline;
  RefreshSearch;
  UpdateRunState;
  UpdateBreakpointStatus;
  UpdateWindowTitle;
  SetStatus(UiT('界面语言已切换为英文', 'UI language switched to English'));
end;

procedure TZScriptCompilerForm.ComboThemeChange(Sender: TObject);
var
  dark: Boolean;
begin
  if FLoadingUI then
      Exit;
  dark := ComboTheme.ItemIndex = 1;
  if dark = FDarkTheme then
      Exit;
  ApplyVisualSettings(dark, FFontName, FFontSizePt, True);
  if dark then
      SetStatus(UiT('已切换到深色主题', 'Switched to Dark theme'))
  else
      SetStatus(UiT('已切换到浅色主题', 'Switched to Light theme'));
end;

procedure TZScriptCompilerForm.ComboFontChange(Sender: TObject);
var
  newFont: string;
begin
  if FLoadingUI or (ComboFont.ItemIndex < 0) then
      Exit;
  newFont := ComboFont.Items[ComboFont.ItemIndex];
  if SameText(newFont, FFontName) then
      Exit;
  ApplyVisualSettings(FDarkTheme, newFont, FFontSizePt, True);
  SetStatus(UiT('编辑器字体已切换为 ', 'Editor font switched to ') + FFontName);
end;

procedure TZScriptCompilerForm.ComboFontSizeChange(Sender: TObject);
var
  newSize: Integer;
begin
  if FLoadingUI or (ComboFontSize.ItemIndex < 0) then
      Exit;
  newSize := StrToIntDef(ComboFontSize.Items[ComboFontSize.ItemIndex],
    FFontSizePt);
  if newSize = FFontSizePt then
      Exit;
  ApplyVisualSettings(FDarkTheme, FFontName, newSize, True);
  SetStatus(Format(UiT('编辑器字号已切换为 %d pt',
    'Editor font size switched to %d pt'), [FFontSizePt]));
end;

procedure TZScriptCompilerForm.BtnSyntaxCheckClick(Sender: TObject);
begin
  RunSyntaxCheck(True);
end;

{ -----------------------------------------------------------------------------
  主定时器：日志 / 暂停 UI / 运行结束 / 自测
  ----------------------------------------------------------------------------- }

procedure TZScriptCompilerForm.TimerStatusTimer(Sender: TObject);
begin
  CheckDoStatus();
  RefreshLogMemo;

  if (FDebugger <> nil) and FDebugger.Paused and (not FPausedShown) then
  begin
    FPausedShown := True;
    ShowPausedState;
  end
  else if (FDebugger <> nil) and (not FDebugger.Paused) and FPausedShown then
      FPausedShown := False;

  if (FRunner <> nil) and FRunner.Finished then
      FinishRun;

  if FSelfTest then
      SelfTestTick;
end;

{ -----------------------------------------------------------------------------
  自测：--selftest，无人工点击验证主要 IDE 能力并将报告写到 exe 同目录
  ----------------------------------------------------------------------------- }

procedure TZScriptCompilerForm.RunSelfTestChecks;
var
  line, col, foundLine, targetLine, targetCol, i: Integer;
  ok: Boolean;
  info, oldText: string;
  oldY, oldX: Integer;
  entry: TScriptSearchEntry;
  diagEntry: TDiagEntry;
  hasClass, hasBuiltin, found: Boolean;
  oldColor: TColor;
  statusOwnerDraw: Boolean;
begin
  FSelfTestReport.Add('=== ZScriptEditorTool selftest ===');
  FSelfTestReport.Add('editor_lines=' + IntToStr(SynEdit.Lines.Count));

  { 0. 可拖动分隔条与主布局：右侧/底部必须有可见 splitter，并带自绘抓手。 }
  ok := (SplitterRight <> nil) and (SplitterBottom <> nil) and
    SplitterRight.Visible and SplitterBottom.Visible and
    (SplitterRight.Align = alRight) and (SplitterBottom.Align = alBottom) and
    (SplitterRight.Width >= 6) and (SplitterBottom.Height >= 6) and
    Assigned(SplitterRight.OnPaint) and Assigned(SplitterBottom.OnPaint);
  FSelfTestReport.Add(Format('layout splitters_ok=%s right=%dx%d bottom=%dx%d editor=%dx%d right_panel=%dx%d bottom_panel=%dx%d shortcut_anchor_right=%s',
    [BoolToStr(ok, True), SplitterRight.Width, SplitterRight.Height,
    SplitterBottom.Width, SplitterBottom.Height,
    PanelEditorHost.Width, PanelEditorHost.Height,
    PanelRight.Width, PanelRight.Height,
    PanelBottom.Width, PanelBottom.Height,
    BoolToStr(akRight in LabelShortcutHint.Anchors, True)]));

  { 1. 点号成员补全：在 C.Bump 的 C. 后触发，应列出继承/本类成员。 }
  line := 0;
  for i := 0 to SynEdit.Lines.Count - 1 do
    if Pos('C.Bump(', SynEdit.Lines[i]) > 0 then
    begin
      line := i + 1;
      Break;
    end;
  if line > 0 then
  begin
    SynEdit.CaretY := line;
    SynEdit.CaretX := Pos('C.', SynEdit.Lines[line - 1]) + 2;
    UpdateMemberCompletionAtCaret;
    ok := PanelCompletion.Visible and (ListBoxComp.Items.Count >= 3);
    hasClass := False;
    for i := 0 to ListBoxComp.Items.Count - 1 do
      if (ListBoxComp.Items.Objects[i] is TZPSMemberInfo) and
         SameText(TZPSMemberInfo(ListBoxComp.Items.Objects[i]).Name, 'Bump') then
          hasClass := True;
    FSelfTestReport.Add(Format('completion visible=%s count=%d has_Bump=%s',
      [BoolToStr(PanelCompletion.Visible, True), ListBoxComp.Items.Count,
      BoolToStr(hasClass, True)]));
    { 补全列表不得保留键盘焦点；模拟鼠标让列表获得焦点后应自动回到编辑器，
      这样退格、删除与继续输入过滤字符始终落到 SynEdit。 }
    ListBoxComp.SetFocus;
    FSelfTestReport.Add(Format('completion_focus_guard tabstop_off=%s active_is_editor=%s',
      [BoolToStr(not ListBoxComp.TabStop, True),
      BoolToStr(ActiveControl = SynEdit, True)]));
    CloseMemberCompletion;
  end
  else
      FSelfTestReport.Add('completion: line C.Bump not found');

  { 2. 左括号签名提示：必须定位在代码里的 C.Add( 之后，不能落在字符串字面量里。 }
  line := 0;
  col := 0;
  for i := 0 to SynEdit.Lines.Count - 1 do
    if Pos('C.Add(1, 2)', SynEdit.Lines[i]) > 0 then
    begin
      line := i + 1;
      col := Pos('C.Add(1, 2)', SynEdit.Lines[i]);
      Break;
    end;
  if line > 0 then
  begin
    SynEdit.CaretY := line;
    SynEdit.CaretX := col + Length('C.Add(');
    UpdateSignatureAtCaret;
    FSelfTestReport.Add(Format('signature visible=%s title=%s active_param=%d',
      [BoolToStr(PanelSignature.Visible, True), LabelSigTitle.Caption,
      FSigActiveParam + 1]));
    CloseSignatureHelp;
  end
  else
      FSelfTestReport.Add('signature: line C.Add not found');

  { 3. 悬停声明提示（不依赖真实鼠标移动）：取表达式末尾的 C.Describe。 }
  line := 0;
  col := 0;
  for i := 0 to SynEdit.Lines.Count - 1 do
    if Pos('+ C.Describe', SynEdit.Lines[i]) > 0 then
    begin
      line := i + 1;
      col := Pos('+ C.Describe', SynEdit.Lines[i]) + 4;
      Break;
    end;
  if line > 0 then
  begin
    ShowHoverFor(line, CharColToByteCol(SynEdit.Lines[line - 1], col), 80, 80);
    FSelfTestReport.Add(Format('hover visible=%s title=%s',
      [BoolToStr(PanelHover.Visible, True), LabelHoverTitle.Caption]));
    HideHover;
  end
  else
      FSelfTestReport.Add('hover: C.Describe not found');

  { 4. 声明定位（Ctrl+Click / 双击搜索共用核心）。 }
  line := 0;
  for i := 0 to SynEdit.Lines.Count - 1 do
    if Pos('WriteLn(''C.Add(1,2)='' + IntToStr(C.Add(1, 2))', SynEdit.Lines[i]) > 0 then
    begin
      line := i + 1;
      Break;
    end;
  if line = 0 then
    for i := 0 to SynEdit.Lines.Count - 1 do
      if Pos('C.Add(1, 2)', SynEdit.Lines[i]) > 0 then
      begin
        line := i + 1;
        Break;
      end;
  if line > 0 then
  begin
    col := Pos('C.Add(1, 2)', SynEdit.Lines[line - 1]) + 2;
    ok := TryResolveDeclaration(line,
      CharColToByteCol(SynEdit.Lines[line - 1], col), targetLine, targetCol,
      info);
    if ok then
    begin
      SynEdit.CaretY := targetLine;
      SynEdit.CaretX := targetCol;
    end;
    FSelfTestReport.Add(Format('find_declaration ok=%s line=%d col=%d info=%s',
      [BoolToStr(ok, True), targetLine, targetCol, info]));
    SynEdit.CaretY := 1;
    SynEdit.CaretX := 1;
  end
  else
      FSelfTestReport.Add('declaration: C.Add line not found');

  { 5. 全局搜索：脚本符号 + 内置函数 + 宿主类。 }
  EditSymbolSearch.Text := 'TCounter';
  RefreshSearch;
  found := False;
  for i := 0 to ListSearch.Items.Count - 1 do
    if ListSearch.Items.Objects[i] is TScriptSearchEntry then
    begin
      entry := TScriptSearchEntry(ListSearch.Items.Objects[i]);
      if Pos('TCounter', entry.Title) > 0 then
          found := True;
    end;
  FSelfTestReport.Add(Format('search_script query=TCounter hits=%d found=%s',
    [ListSearch.Items.Count, BoolToStr(found, True)]));

  EditSymbolSearch.Text := 'Length';
  RefreshSearch;
  hasBuiltin := False;
  for i := 0 to ListSearch.Items.Count - 1 do
    if ListSearch.Items.Objects[i] is TScriptSearchEntry then
    begin
      entry := TScriptSearchEntry(ListSearch.Items.Objects[i]);
      if (entry.Badge = UiT('内置', 'Built-in')) and SameText(entry.Title, 'Length') then
          hasBuiltin := True;
    end;
  FSelfTestReport.Add('search_builtin query=Length found=' +
    BoolToStr(hasBuiltin, True));

  EditSymbolSearch.Text := 'TDemoHost';
  RefreshSearch;
  hasClass := False;
  for i := 0 to ListSearch.Items.Count - 1 do
    if ListSearch.Items.Objects[i] is TScriptSearchEntry then
    begin
      entry := TScriptSearchEntry(ListSearch.Items.Objects[i]);
      if (entry.Badge = UiT('宿主类', 'Host')) or (Pos('TDemoHost', entry.Title) > 0) then
          hasClass := True;
    end;
  FSelfTestReport.Add('search_host query=TDemoHost found=' +
    BoolToStr(hasClass, True));
  EditSymbolSearch.Text := '';
  RefreshSearch;

  RefreshOutline;
  FSelfTestReport.Add(Format('outline items=%d', [ListOutline.Items.Count]));

  { 6. 语法诊断：正常脚本 0 问题，注入错误后应得到精确行列并把光标跳过去。 }
  ok := RunSyntaxCheck(False);
  FSelfTestReport.Add(Format('syntax_clean issues=%d clean=%s summary=%s',
    [ListDiagnostics.Items.Count, BoolToStr(ok, True), LabelDiagSummary.Caption]));
  if ListDiagnostics.Items.Count > 0 then
      FSelfTestReport.Add('syntax_clean_first=' + ListDiagnostics.Items[0]);
  oldText := SynEdit.Lines.Text;
  oldY := SynEdit.CaretY;
  oldX := SynEdit.CaretX;
  try
    SynEdit.Lines.Text := 'unit Bad;' + LineEnding + 'interface' + LineEnding +
      'implementation' + LineEnding + 'procedure Run;' + LineEnding +
      'begin' + LineEnding + '  if then' + LineEnding + 'end;' + LineEnding +
      'end.';
    SynEdit.CaretY := 1;
    SynEdit.CaretX := 1;
    ok := RunSyntaxCheck(True);
    if FDiagEntries.Count > 0 then
    begin
      diagEntry := TDiagEntry(FDiagEntries[0]);
      FSelfTestReport.Add(Format('syntax_error clean=%s issues=%d first_line=%d first_col=%d caret_line=%d caret_col=%d details=%s',
        [BoolToStr(ok, True), FDiagEntries.Count, diagEntry.Line,
        diagEntry.Column, SynEdit.CaretY, SynEdit.CaretX,
        diagEntry.MessageText]));
    end
    else
        FSelfTestReport.Add('syntax_error issues=0 (unexpected)');

    { 6b. 无偏移声明错误回归：过去会报 0 行 0 列，现在必须落到真实行列。 }
    SynEdit.Lines.Text := 'unit Bad;' + LineEnding + 'interface' + LineEnding +
      'implementation' + LineEnding + 'procedur Run;' + LineEnding +
      'begin' + LineEnding + 'end;' + LineEnding + 'end.';
    SynEdit.CaretY := 1;
    SynEdit.CaretX := 1;
    ok := RunSyntaxCheck(True);
    if FDiagEntries.Count > 0 then
    begin
      diagEntry := TDiagEntry(FDiagEntries[0]);
      FSelfTestReport.Add(Format('syntax_nooffset clean=%s issues=%d first_line=%d first_col=%d caret_line=%d caret_col=%d details=%s',
        [BoolToStr(ok, True), FDiagEntries.Count, diagEntry.Line,
        diagEntry.Column, SynEdit.CaretY, SynEdit.CaretX,
        diagEntry.MessageText]));
    end
    else
        FSelfTestReport.Add('syntax_nooffset issues=0 (unexpected)');

    { 6b2. 纯函数库（unit）语法检查：库中常见的 external 声明、forward
      声明和同类型多字段 X, Y: Integer 不得被误判成缺少 begin；只有主程序
      才强制要求主 begin 块。 }
    SynEdit.Lines.Text :=
      'unit DemoLib;' + LineEnding +
      'interface' + LineEnding +
      'type' + LineEnding +
      '  TPoint = class' + LineEnding +
      '  public' + LineEnding +
      '    X, Y: Integer;' + LineEnding +
      '    procedure Reset;' + LineEnding +
      '  end;' + LineEnding +
      'function Add(A, B: Integer): Integer; stdcall;' + LineEnding +
      'procedure ResetPoint(P: TPoint); forward;' + LineEnding +
      'implementation' + LineEnding +
      'procedure TPoint.Reset;' + LineEnding +
      'begin' + LineEnding +
      '  X := 0; Y := 0;' + LineEnding +
      'end;' + LineEnding +
      'function Add(A, B: Integer): Integer; stdcall; external ''demo.dll'' name ''Add'';' + LineEnding +
      'procedure ResetPoint(P: TPoint);' + LineEnding +
      'begin' + LineEnding +
      '  P.Reset;' + LineEnding +
      'end;' + LineEnding +
      'end.';
    SynEdit.CaretY := 1;
    SynEdit.CaretX := 1;
    ok := RunSyntaxCheck(True);
    FSelfTestReport.Add(Format('syntax_library clean=%s issues=%d caret_line=%d caret_col=%d',
      [BoolToStr(ok, True), FDiagEntries.Count, SynEdit.CaretY, SynEdit.CaretX]));

    SynEdit.Lines.Text :=
      'program NoMain;' + LineEnding +
      'procedure Helper;' + LineEnding +
      'begin' + LineEnding +
      'end;' + LineEnding +
      'end.';
    SynEdit.CaretY := 1;
    SynEdit.CaretX := 1;
    ok := RunSyntaxCheck(True);
    if FDiagEntries.Count > 0 then
    begin
      diagEntry := TDiagEntry(FDiagEntries[0]);
      FSelfTestReport.Add(Format('syntax_program_nobegin clean=%s issues=%d first_line=%d caret_line=%d caret_col=%d details=%s',
        [BoolToStr(ok, True), FDiagEntries.Count, diagEntry.Line,
        SynEdit.CaretY, SynEdit.CaretX, diagEntry.MessageText]));
    end
    else
        FSelfTestReport.Add('syntax_program_nobegin issues=0 (unexpected)');
    { 6c. 运行前语法门禁：错误脚本不得启动运行，光标直接跳到错误行。 }
    SynEdit.Lines.Text := 'unit Bad;' + LineEnding + 'interface' + LineEnding +
      'implementation' + LineEnding + 'procedure Run;' + LineEnding +
      'begin' + LineEnding + '  if then' + LineEnding + 'end;' + LineEnding +
      'end.';
    SynEdit.CaretY := 1;
    SynEdit.CaretX := 1;
    StartDebugRun(-1);
    FSelfTestReport.Add(Format('pre_run_syntax running=%s issues=%d caret_line=%d caret_col=%d',
      [BoolToStr(IsRunning, True), FDiagEntries.Count, SynEdit.CaretY,
      SynEdit.CaretX]));
  finally
    FLoadingUI := True;
    try
      SynEdit.Lines.Text := oldText;
      SynEdit.CaretY := oldY;
      SynEdit.CaretX := oldX;
    finally
      FLoadingUI := False;
    end;
    RunSyntaxCheck(False);
    RefreshOutline;
  end;

  { 7. 明暗主题与字体切换。先固定到浅色基线，避免用户已保存深色设置时
    “颜色是否变化”检测误判。 }
  ApplyVisualSettings(False, 'Consolas', 12, False);
  oldColor := SynEdit.Color;
  ApplyVisualSettings(True, 'Courier New', 14, False);
  statusOwnerDraw := (StatusBar <> nil) and Assigned(StatusBar.OnDrawPanel) and
    (StatusBar.Panels.Count >= 3) and
    (StatusBar.Panels[0].Style = psOwnerDraw) and
    (StatusBar.Panels[1].Style = psOwnerDraw) and
    (StatusBar.Panels[2].Style = psOwnerDraw) and
    (StatusBar.Color = FPalette.Surface2) and
    (FPalette.Text2 <> FPalette.Surface2);
  ok := (SynEdit.Color <> oldColor) and SameText(SynEdit.Font.Name, 'Courier New')
    and (SynEdit.Font.Height <= -18)
    and (SynEdit.Font.Quality = fqClearType)
    and (MemoOutput.Font.Quality = fqClearType)
    and (MemoDebug.Font.Quality = fqClearType)
    and statusOwnerDraw;
  FSelfTestReport.Add(Format('theme_font dark=%s color_changed=%s font=%s height=%d clear_type=%s/%s/%s statusbar_owner_draw=%s ok=%s',
    [BoolToStr(FDarkTheme, True), BoolToStr(SynEdit.Color <> oldColor, True),
    SynEdit.Font.Name, SynEdit.Font.Height,
    BoolToStr(SynEdit.Font.Quality = fqClearType, True),
    BoolToStr(MemoOutput.Font.Quality = fqClearType, True),
    BoolToStr(MemoDebug.Font.Quality = fqClearType, True),
    BoolToStr(statusOwnerDraw, True),
    BoolToStr(ok, True)]));
  ApplyVisualSettings(False, 'Consolas', 12, False);
  FSelfTestReport.Add(Format('theme_restore dark=%s font=%s height=%d',
    [BoolToStr(FDarkTheme, True), SynEdit.Font.Name, SynEdit.Font.Height]));
end;

procedure TZScriptCompilerForm.SelfTestTick;
var
  i, bpLine: Integer;
  diagEntry: TDiagEntry;
begin
  case FSelfTestStage of
    0:
      begin
        try
          RunSelfTestChecks;
        except
          on E: Exception do
              FSelfTestReport.Add('checks_exception=' + E.ClassName + ': ' + E.Message);
        end;
        bpLine := 0;
        for i := 0 to SynEdit.Lines.Count - 1 do
          if Pos('Total := Total + C.Value', SynEdit.Lines[i]) > 0 then
          begin
            bpLine := i + 1;
            Break;
          end;
        if bpLine = 0 then
        begin
          FSelfTestReport.Add('debug: breakpoint line not found');
          FSelfTestStage := 3;
          WriteSelfTestReport;
          Close;
          Exit;
        end;
        ToggleBreakLine(bpLine);
        FSelfTestStage := 1;
        FSelfTestStageAt := Now;
        StartDebugRun(-1);
      end;
    1:
      begin
        if (Now - FSelfTestStageAt) * 86400 > 60 then
        begin
          FSelfTestReport.Add(Format('debug: watchdog after 60s pauses=%d',
            [FSelfTestPauses]));
          if FDebugger <> nil then
              FDebugger.Stop;
          FSelfTestStage := 3;
          WriteSelfTestReport;
          Close;
          Exit;
        end;
        if not IsRunning then
        begin
          FSelfTestReport.Add(Format('debug pauses=%d run_ok=%s',
            [FSelfTestPauses, BoolToStr(FSelfTestRunOK, True)]));
          { 8. 运行时错误定位：语法检查通过但运行时除零失败，完成后应把
            光标跳到出错语句（第 8 行第 3 列附近）。 }
          SynEdit.Lines.Text := 'unit Bad;' + LineEnding + 'interface' +
            LineEnding + 'implementation' + LineEnding + 'procedure Run;' +
            LineEnding + 'var I: Integer;' + LineEnding + 'begin' +
            LineEnding + '  I := 1;' + LineEnding + '  I := I div 0;' +
            LineEnding + '  WriteLn(I);' + LineEnding + 'end;' + LineEnding +
            'end.';
          SynEdit.CaretY := 1;
          SynEdit.CaretX := 1;
          ClearDiagEntries;
          StartDebugRun(-1);
          FSelfTestStage := 2;
          FSelfTestStageAt := Now;
        end;
      end;
    2:
      begin
        if (Now - FSelfTestStageAt) * 86400 > 30 then
        begin
          FSelfTestReport.Add('runtime_error watchdog timeout');
          if FDebugger <> nil then
              FDebugger.Stop;
          FSelfTestStage := 3;
          WriteSelfTestReport;
          Close;
          Exit;
        end;
        if not IsRunning then
        begin
          if FDiagEntries.Count > 0 then
          begin
            diagEntry := TDiagEntry(FDiagEntries[0]);
            FSelfTestReport.Add(Format('runtime_error issues=%d line=%d col=%d caret_line=%d caret_col=%d details=%s',
              [FDiagEntries.Count, diagEntry.Line, diagEntry.Column,
              SynEdit.CaretY, SynEdit.CaretX, diagEntry.MessageText]));
          end
          else
              FSelfTestReport.Add('runtime_error issues=0 (unexpected)');
          FSelfTestStage := 3;
          WriteSelfTestReport;
          Close;
        end;
      end;
  end;
end;

procedure TZScriptCompilerForm.WriteSelfTestReport;
var
  reportFile: string;
begin
  reportFile := IncludeTrailingPathDelimiter(ExtractFilePath(
    ExpandFileName(ParamStr(0)))) + 'ZScriptCompiler_selftest.txt';
  try
    FSelfTestReport.SaveToFile(reportFile);
  except
  end;
end;

end.
