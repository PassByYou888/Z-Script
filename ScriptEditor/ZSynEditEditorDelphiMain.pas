unit ZSynEditEditorDelphiMain;

{ -----------------------------------------------------------------------------
  Unit: ZSynEditEditorDelphiMain
  Layer: tool (Delphi/VCL build of the script IDE)
  Purpose: a small but real IDE for Z.PascalScript scripts: a plain memo editor
           with breakpoints, step control, live locals/globals/fields and call
           stack while paused, and a symbol search pane.

  Why this unit exists: the Lazarus build has SynEdit, the Delphi build does
  not (there is no SynEdit package installed here). Everything that needs
  SynEdit is therefore replaced, not dropped:
    - line numbers  -> a read-only gutter memo scrolled in lock step with the
                       editor (EM_GETFIRSTVISIBLELINE + EM_LINESCROLL);
    - breakpoints   -> marker column in the gutter plus a real debugger
                       breakpoint on the same line.
  No syntax colouring on purpose: owners asked for a plain text memo, so the
  editor keeps one black monospace font and spends its complexity on debugging.

  Threading model (must not be changed casually): the debugger pauses the
  interpreter thread by design (TZPSDebugger.WaitForHost spins while dsPaused),
  so the script runs on TScriptRunner and the UI polls state from a timer. The
  pause callback fires on the worker thread; only the selftest issues step
  commands from inside it, because that is the single moment the debugger is
  definitely in dsPaused and the command cannot be lost.

  Breakpoint identity: lines are stored in FBreakLines, not in the debugger,
  because every Load() re-creates the interpreter and with it the debugger.
  They are re-armed right after each successful Load.
  ----------------------------------------------------------------------------- }

{$DEFINE FPC_DELPHI_MODE}
{$I ..\src\ZS.Define.inc}

interface

uses
  Winapi.Windows, Winapi.Messages,
  System.SysUtils, System.Classes, System.Types, System.UITypes, System.SyncObjs,
  System.Generics.Collections,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls, Vcl.ExtCtrls,
  Vcl.ComCtrls,
  ZS.Core, ZS.Status, ZS.PascalStrings, ZS.UPascalStrings, ZS.ListEngine,
  ZS.PascalScript.Native, ZS.PascalScript.Engine, ZS.PascalScript.IntelliSense,
  ZS.PascalScript.Debugger, ZS.PascalScript.Generics,
  ScriptSymbolIndex,
  Z.PascalScript.ZSynEditDemoHostWrapper;

type
  TZSynEditEditorForm = class;

  { Runs one script. The engine is owned by the form; the thread only calls
    Run and reports the outcome back through the form's thread-safe fields. }
  TScriptRunner = class(TThread)
  private
    FForm: TZSynEditEditorForm;
    FEngine: TZPascalScriptEngine;
  public
    Succeeded: Boolean;
    ElapsedMs: Int64;
    constructor Create(AForm: TZSynEditEditorForm; AEngine: TZPascalScriptEngine);
    procedure Execute; override;
  end;

  TZSynEditEditorForm = class(TForm)
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
  private
    { engine and debugging state }
    FEngine: TZPascalScriptEngine;
    FDebugger: TZPSDebugger;
    FRunner: TScriptRunner;
    FBreakLines: TList<Integer>;
    FTempBpLine: Integer;
    FPausedShown: Boolean;
    FRunSucceeded: Boolean;
    FRunFinished: Boolean;
    FCurrentFile: string;

    { editor widgets }
    PanelTop: TPanel;
    PanelEditor: TPanel;
    PanelRight: TPanel;
    PanelBottom: TPanel;
    SplitterRight: TSplitter;
    MemoGutter: TMemo;
    RichScript: TRichEdit;
    LblState: TLabel;
    BtnOpen: TButton;
    BtnSave: TButton;
    BtnRun: TButton;
    BtnStepInto: TButton;
    BtnStepOver: TButton;
    BtnStepOut: TButton;
    BtnPause: TButton;
    BtnContinue: TButton;
    BtnStop: TButton;
    BtnRunToCaret: TButton;
    BtnToggleBp: TButton;
    PageBottom: TPageControl;
    SheetDebug: TTabSheet;
    SheetOutput: TTabSheet;
    MemoDebug: TMemo;
    MemoLog: TMemo;
    EditQuery: TEdit;
    ListSymbols: TListBox;
    LblQuery: TLabel;
    LstCompletion: TListBox;
    PnlSignature: TPanel;
    LblSignature: TLabel;
    OpenDialog: TOpenDialog;
    SaveDialog: TSaveDialog;
    UiTimer: TTimer;
    Watchdog: TTimer;

    { IntelliSense popup state. The completion object owns the member objects
      referenced by the list box until the popup closes. }
    FCompletion: TZPSMemberCompletion;
    FSignatureOpen: Boolean;
    FSuppressKeyUp: Boolean;

    { symbol index }
    FIndex: TScriptSymbolIndex;
    FIndexHits: TCore_ObjectList;
    FIndexDirty: Boolean;

    { log queue: the engine's status hook and the script's output can fire on
      the worker thread, so lines are queued under a lock and drained by the UI }
    FOutQueue: TPascalStringList;
    FOutLock: TCriticalSection;

    { gutter scroll cache }
    FGutterSig: string;
    { A RichEdit ignores EM_SCROLLCARET while it is not yet shown, so the first
      visible row of a freshly loaded buffer is fixed up on the first UI tick. }
    FInitialScrolled: Boolean;

    { automation: --selftest drives the debugger, --shot only takes a picture }
    FSelfTest: Boolean;
    FSelfTestPauses: Integer;
    FSelfTestReport: TPascalStringList;
    FSelfTestDone: Boolean;
    FShotMode: Boolean;
    FShotAt: TDateTime;
    FOneShot: Boolean;
    FOneShotFile: string;
    FOneShotBreakLine: Integer;

    procedure RichScriptKeyDown(Sender: TObject; var Key: Word;
      Shift: TShiftState);
    procedure RichScriptKeyUp(Sender: TObject; var Key: Word;
      Shift: TShiftState);
    procedure RichScriptMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure LstCompletionMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure LstCompletionDblClick(Sender: TObject);
    function CaretLineColumn(out ALine, AColumn: Integer): Boolean;
    function EditorCharBeforeCaret(out ACh: Char): Boolean;
    procedure CloseMemberCompletion;
    procedure CloseSignatureHelp;
    procedure UpdateMemberCompletionAtCaret;
    procedure UpdateSignatureAtCaret;
    procedure MoveCompletionSelection(ADelta: Integer);
    procedure AcceptCompletion;
    procedure SelectEditorLineCol(ALine, AColumn: Integer);
    function PopupCaretPoint: TPoint;
    procedure RunIntelliSenseSelfTest;

    function ReadUnitText(const AUnitName, AFileName: string;
      AText: TPascalStringList): Boolean;
    function ResolveUnitName(const AUnitName: string;
      out AFileName: string): Boolean;
    procedure ConfigureUnitPaths(const AFile: string);
    procedure PreloadGenericUnits(const ASource: string);
    function MapExpandedLine(const AOriginal, AExpanded: string;
      ALine: Integer): Integer;

    procedure BuildUi;
    procedure BuildToolbar;
    procedure BuildEditorArea;
    procedure BuildRightPane;
    procedure BuildBottomPane;
    procedure LoadDefaultScript;

    procedure AppendLog(const AText: string; const AID: Integer);
    procedure AppendLogBlock(const AText: string);
    procedure AppendDebug(const AText: string);
    procedure DrainLog;
    procedure StatusHook(Text_: SystemString; const ID: Integer);
    procedure EngineOutput(const S: string);

    procedure StartDebugRun(ARunToLine: Integer);
    procedure FinishRun;
    procedure UpdateRunState;
    function IsRunning: Boolean;
    procedure NoteRunFinished(ASucceeded: Boolean; AElapsedMs: Int64);
    procedure NoteRunException(const AText: string; AElapsedMs: Int64);
    procedure HandlePause(Sender: TObject; AReason: TZPSDebugPauseReason);
    procedure ShowPausedState;
    procedure DumpInspector;
    procedure DumpStack;
    procedure DumpVariables(const ATitle: string; AVars: TZPSDebugVariableList);

    procedure StepInto;
    procedure StepOver;
    procedure StepOut;
    procedure ContinueRun;
    procedure PauseRun;
    procedure StopRun;

    procedure ToggleBreakpointAtCaret;
    function BreakpointIndex(ALine: Integer): Integer;
    procedure RemoveBreakpoint(ALine: Integer);

    procedure RefreshGutter;
    { TRichEdit.Lines.Text joins lines with a bare CR, not CRLF. The script parser
      counts lines by CR/LF pairs, so the text handed to Load must be rebuilt with
      real CRLF endings or every reported line number drifts. }
    function EditorSource: string;
    function EditorLineHeight: Integer;

    procedure MarkDirty(Sender: TObject);

    procedure RebuildSymbolsIfNeeded;
    procedure EditQueryChange(Sender: TObject);
    procedure ListSymbolsDblClick(Sender: TObject);
    procedure JumpToLine(ALine: Integer);

    procedure BtnOpenClick(Sender: TObject);
    procedure BtnSaveClick(Sender: TObject);
    procedure BtnRunClick(Sender: TObject);
    procedure BtnStepIntoClick(Sender: TObject);
    procedure BtnStepOverClick(Sender: TObject);
    procedure BtnStepOutClick(Sender: TObject);
    procedure BtnPauseClick(Sender: TObject);
    procedure BtnContinueClick(Sender: TObject);
    procedure BtnStopClick(Sender: TObject);
    procedure BtnRunToCaretClick(Sender: TObject);
    procedure BtnToggleBpClick(Sender: TObject);
    procedure UiTimerTick(Sender: TObject);

    procedure PrepareSelfTest;
    procedure WriteSelfTestReport;
    procedure CaptureWindow(const AFileName: string);
    procedure WriteLayoutReport;
    { Selftest watchdog: reports run state every two seconds so a hang leaves
      evidence (state, current line) instead of an empty trace. }
    procedure WatchdogTick(Sender: TObject);
    function LogDir: string;
    { Append-only diagnostic trace. Only active in --selftest, so an interactive
      session never writes to disk. This exists because a headless run that dies
      before producing its report would otherwise leave no evidence at all. }
    procedure Trace(const AText: string);
  public
    procedure ExecuteScript(const ASource: string);
    property ScriptEngine: TZPascalScriptEngine read FEngine;
  end;

var
  ZSynEditEditorForm: TZSynEditEditorForm;

implementation

{$R *.dfm}

const
  CMaxLogLines = 4000;
  CCurrentLineBg = TColor($00C0FFFF);  { pale yellow marker in the gutter }
  CBreakpointBg = TColor($00C0C0FF);   { pale red }

{ -----------------------------------------------------------------------------
  runner
  ----------------------------------------------------------------------------- }

constructor TScriptRunner.Create(AForm: TZSynEditEditorForm;
  AEngine: TZPascalScriptEngine);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FForm := AForm;
  FEngine := AEngine;
  Succeeded := False;
  ElapsedMs := 0;
end;

procedure TScriptRunner.Execute;
var
  started: TDateTime;
begin
  started := Now;
  { An exception escaping Execute would kill the thread silently: the UI would
    wait for a run result that never arrives. Catching it here turns a crash
    into a reported failure. }
  try
    Succeeded := FEngine.Run('Run');
  except
    on E: Exception do
      begin
        Succeeded := False;
        ElapsedMs := Round((Now - started) * 86400000);
        FForm.NoteRunException(E.ClassName + ': ' + E.Message, ElapsedMs);
        Exit;
      end;
  end;
  ElapsedMs := Round((Now - started) * 86400000);
  FForm.NoteRunFinished(Succeeded, ElapsedMs);
end;

{ -----------------------------------------------------------------------------
  construction
  ----------------------------------------------------------------------------- }

procedure TZSynEditEditorForm.FormCreate(Sender: TObject);
begin
  FEngine := nil;
  FDebugger := nil;
  FRunner := nil;
  FBreakLines := TList<Integer>.Create;
  FTempBpLine := 0;
  FPausedShown := False;
  FRunFinished := False;
  FRunSucceeded := False;
  FGutterSig := '';
  FInitialScrolled := False;

  FOneShotFile := '';
  FOneShotBreakLine := 0;
  if SameText(ParamStr(1), '--run') then
    begin
      FOneShot := True;
      if (ParamCount >= 2) and FileExists(ParamStr(2)) then
          FOneShotFile := ExpandFileName(ParamStr(2));
      if (ParamCount >= 4) and SameText(ParamStr(3), '--bp') then
          FOneShotBreakLine := StrToIntDef(ParamStr(4), 0);
    end
  else
      FOneShot := False;
  FSelfTest := FOneShot or SameText(ParamStr(1), '--selftest');
  FShotMode := SameText(ParamStr(1), '--shot');
  FSelfTestPauses := 0;
  FSelfTestDone := False;
  FShotAt := 0;

  FOutLock := TCriticalSection.Create;
  FOutQueue := TPascalStringList.Create;
  FIndex := TScriptSymbolIndex.Create;
  { The hit list borrows symbol objects owned by the index, so it must not
    free them. }
  FIndexHits := TCore_ObjectList.Create(False);
  FIndexDirty := True;
  if FSelfTest then
      FSelfTestReport := TPascalStringList.Create
  else
      FSelfTestReport := nil;

  BuildUi;
  LoadDefaultScript;
  if FOneShotFile <> '' then
    begin
      FCurrentFile := FOneShotFile;
      RichScript.Lines.LoadFromFile(FOneShotFile);
      AppendLog('Loaded for headless run: ' + FOneShotFile, 0);
    end;
  { The buffer is filled programmatically, so the caret sits at the end and the
    view would open on the last lines. Reset it and fill the symbol pane now. }
  RichScript.SelStart := 0;
  RichScript.SelLength := 0;
  RichScript.Perform(EM_LINESCROLL, 0, -RichScript.Lines.Count);
  EditQueryChange(nil);

  FEngine := TZPascalScriptEngine.Create;
  FEngine.StrictUnitResolution := True;
  FEngine.OnReadUnitText := ReadUnitText;
  FEngine.RegisterHostModule(@RegisterGeneratedHost);
  FEngine.OnOutput := EngineOutput;
  AddDoStatusHookM(Self, StatusHook);

  AppendLog('Script IDE ready. F9 run, F7 step into, F8 step over, ' +
    'Shift+F11 step out, F5 continue, Ctrl+F9 toggle breakpoint.', 0);

  if FSelfTest then
      PrepareSelfTest
  else
      FShotAt := Now;
  Trace('form ready, selftest=' + BoolToStr(FSelfTest, True));
end;

procedure TZSynEditEditorForm.FormDestroy(Sender: TObject);
begin
  DeleteDoStatusHook(Self);
  if FRunner <> nil then
    begin
      if FDebugger <> nil then
          FDebugger.Stop;
      FRunner.WaitFor;
      FreeAndNil(FRunner);
    end;
  CloseMemberCompletion;
  CloseSignatureHelp;
  if FEngine <> nil then
      FreeAndNil(FEngine);
  FDebugger := nil;
  DisposeObject(FIndexHits);
  DisposeObject(FIndex);
  DisposeObject(FOutQueue);
  if FSelfTestReport <> nil then
      DisposeObject(FSelfTestReport);
  FreeAndNil(FOutLock);
  FBreakLines.Free;
end;

procedure TZSynEditEditorForm.FormKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  { Transport keys match the Delphi/Lazarus IDE, so the muscle memory from
    those tools keeps working here. }
  if (Key = VK_F9) and (Shift = []) then
      BtnRunClick(nil)
  else if (Key = VK_F7) and (Shift = []) then
      StepInto
  else if (Key = VK_F8) and (Shift = []) then
      StepOver
  else if (Key = VK_F5) and (Shift = []) then
      ContinueRun
  else if (Key = VK_F11) and (ssShift in Shift) then
      StepOut
  else if (Key = VK_F9) and (ssCtrl in Shift) then
      ToggleBreakpointAtCaret
  else
      Exit;
  Key := 0;
end;

procedure TZSynEditEditorForm.BuildUi;
begin
  Caption := 'ZPascalScript IDE (Delphi build)';
  Width := 1180;
  Height := 780;
  Position := poScreenCenter;
  KeyPreview := True;
  Font.Name := 'Segoe UI';
  Font.Size := 9;

  BuildToolbar;

  PanelBottom := TPanel.Create(Self);
  PanelBottom.Parent := Self;
  PanelBottom.Align := alBottom;
  PanelBottom.Height := 200;
  PanelBottom.BevelOuter := bvNone;
  BuildBottomPane;

  SplitterRight := TSplitter.Create(Self);
  SplitterRight.Parent := Self;
  SplitterRight.Align := alRight;
  SplitterRight.Width := 5;

  PanelRight := TPanel.Create(Self);
  PanelRight.Parent := Self;
  PanelRight.Align := alRight;
  PanelRight.Width := 330;
  PanelRight.BevelOuter := bvNone;
  BuildRightPane;

  PanelEditor := TPanel.Create(Self);
  PanelEditor.Parent := Self;
  PanelEditor.Align := alClient;
  PanelEditor.BevelOuter := bvNone;
  BuildEditorArea;

  UiTimer := TTimer.Create(Self);
  UiTimer.Interval := 120;
  UiTimer.OnTimer := UiTimerTick;
  UiTimer.Enabled := True;
end;

procedure TZSynEditEditorForm.BuildToolbar;
var
  x: Integer;

  function AddButton(const ACaption: string; AWidth: Integer;
    AHandler: TNotifyEvent): TButton;
  begin
    Result := TButton.Create(Self);
    Result.Parent := PanelTop;
    Result.Left := x;
    Result.Top := 10;
    Result.Width := AWidth;
    Result.Height := 28;
    Result.Caption := ACaption;
    Result.OnClick := AHandler;
    Inc(x, AWidth + 6);
  end;

begin
  PanelTop := TPanel.Create(Self);
  PanelTop.Parent := Self;
  PanelTop.Align := alTop;
  PanelTop.Height := 48;
  PanelTop.BevelOuter := bvNone;

  x := 8;
  BtnOpen := AddButton('Open', 60, BtnOpenClick);
  BtnSave := AddButton('Save', 60, BtnSaveClick);
  BtnRun := AddButton('Run', 60, BtnRunClick);
  BtnStepInto := AddButton('Step Into', 78, BtnStepIntoClick);
  BtnStepOver := AddButton('Step Over', 78, BtnStepOverClick);
  BtnStepOut := AddButton('Step Out', 78, BtnStepOutClick);
  BtnPause := AddButton('Pause', 60, BtnPauseClick);
  BtnContinue := AddButton('Continue', 70, BtnContinueClick);
  BtnStop := AddButton('Stop', 60, BtnStopClick);
  BtnRunToCaret := AddButton('Run To Caret', 92, BtnRunToCaretClick);
  BtnToggleBp := AddButton('Toggle BP', 78, BtnToggleBpClick);

  BtnStepInto.Hint := 'F7';
  BtnStepOver.Hint := 'F8';
  BtnStepOut.Hint := 'Shift+F11';
  BtnContinue.Hint := 'F5';
  BtnToggleBp.Hint := 'Ctrl+F9';

  LblState := TLabel.Create(Self);
  LblState.Parent := PanelTop;
  LblState.Left := x + 12;
  LblState.Top := 16;
  LblState.Caption := 'idle';
  LblState.Font.Color := clGrayText;
end;

procedure TZSynEditEditorForm.BuildEditorArea;
begin
  { The gutter is a second memo with the very same font metrics; it is scrolled
    by line deltas so the numbers stay glued to their source lines without
    touching the editor's own scroll state. }
  MemoGutter := TMemo.Create(Self);
  MemoGutter.Parent := PanelEditor;
  MemoGutter.Align := alLeft;
  MemoGutter.Width := 56;
  MemoGutter.BorderStyle := bsNone;
  MemoGutter.ReadOnly := True;
  MemoGutter.TabStop := False;
  MemoGutter.ScrollBars := ssNone;
  MemoGutter.Font.Name := 'Consolas';
  MemoGutter.Font.Size := 10;
  MemoGutter.Color := TColor($00F5F5F5);
  MemoGutter.WordWrap := False;

  RichScript := TRichEdit.Create(Self);
  RichScript.Parent := PanelEditor;
  RichScript.Align := alClient;
  RichScript.BorderStyle := bsNone;
  RichScript.ScrollBars := ssBoth;
  RichScript.WordWrap := False;
  RichScript.Font.Name := 'Consolas';
  RichScript.Font.Size := 10;
  RichScript.Font.Color := clBlack;
  RichScript.Color := clWhite;
  RichScript.PlainText := True;
  RichScript.OnChange := MarkDirty;
  RichScript.OnKeyDown := RichScriptKeyDown;
  RichScript.OnKeyUp := RichScriptKeyUp;
  RichScript.OnMouseDown := RichScriptMouseDown;

  LstCompletion := TListBox.Create(Self);
  LstCompletion.Parent := Self;
  LstCompletion.Width := 470;
  LstCompletion.Height := 180;
  LstCompletion.ItemHeight := 18;
  LstCompletion.IntegralHeight := False;
  LstCompletion.Font.Name := 'Consolas';
  LstCompletion.Font.Size := 9;
  LstCompletion.TabStop := False;
  LstCompletion.Visible := False;
  LstCompletion.OnMouseDown := LstCompletionMouseDown;
  LstCompletion.OnDblClick := LstCompletionDblClick;

  PnlSignature := TPanel.Create(Self);
  PnlSignature.Parent := Self;
  PnlSignature.Width := 640;
  PnlSignature.Height := 46;
  PnlSignature.BevelOuter := bvLowered;
  PnlSignature.Color := clWindow;
  PnlSignature.ParentBackground := False;
  PnlSignature.Visible := False;
  LblSignature := TLabel.Create(Self);
  LblSignature.Parent := PnlSignature;
  LblSignature.Left := 6;
  LblSignature.Top := 6;
  LblSignature.Width := 628;
  LblSignature.Height := 34;
  LblSignature.AutoSize := False;
  LblSignature.WordWrap := False;
  LblSignature.Font.Name := 'Consolas';
  LblSignature.Font.Size := 10;
  LblSignature.Caption := '';
end;

procedure TZSynEditEditorForm.BuildRightPane;
begin
  LblQuery := TLabel.Create(Self);
  LblQuery.Parent := PanelRight;
  LblQuery.Align := alTop;
  LblQuery.Height := 20;
  LblQuery.Caption := 'Find function / class / prototype';
  LblQuery.Layout := tlCenter;

  EditQuery := TEdit.Create(Self);
  EditQuery.Parent := PanelRight;
  EditQuery.Align := alTop;
  EditQuery.Height := 26;
  EditQuery.Margins.Left := 6;
  EditQuery.Margins.Right := 6;
  EditQuery.OnChange := EditQueryChange;
  EditQuery.TextHint := 'type a name or a parameter type...';

  ListSymbols := TListBox.Create(Self);
  ListSymbols.Parent := PanelRight;
  ListSymbols.Align := alClient;
  ListSymbols.ItemHeight := 18;
  ListSymbols.Font.Name := 'Consolas';
  ListSymbols.Font.Size := 9;
  ListSymbols.OnDblClick := ListSymbolsDblClick;
end;

procedure TZSynEditEditorForm.BuildBottomPane;
var
  sheet: TTabSheet;
begin
  PageBottom := TPageControl.Create(Self);
  PageBottom.Parent := PanelBottom;
  PageBottom.Align := alClient;

  SheetDebug := TTabSheet.Create(Self);
  SheetDebug.PageControl := PageBottom;
  SheetDebug.Caption := 'Debug (stack, locals, globals)';

  MemoDebug := TMemo.Create(Self);
  MemoDebug.Parent := SheetDebug;
  MemoDebug.Align := alClient;
  MemoDebug.BorderStyle := bsNone;
  MemoDebug.ReadOnly := True;
  MemoDebug.ScrollBars := ssBoth;
  MemoDebug.WordWrap := False;
  MemoDebug.Font.Name := 'Consolas';
  MemoDebug.Font.Size := 9;

  SheetOutput := TTabSheet.Create(Self);
  SheetOutput.PageControl := PageBottom;
  SheetOutput.Caption := 'Output / log';

  MemoLog := TMemo.Create(Self);
  MemoLog.Parent := SheetOutput;
  MemoLog.Align := alClient;
  MemoLog.BorderStyle := bsNone;
  MemoLog.ReadOnly := True;
  MemoLog.ScrollBars := ssBoth;
  MemoLog.WordWrap := False;
  MemoLog.Font.Name := 'Consolas';
  MemoLog.Font.Size := 9;
end;

procedure TZSynEditEditorForm.LoadDefaultScript;
var
  script: TPascalStringList;
  iIdx: Integer;
begin
  { The demo script is deliberately small but exercises everything the IDE
    must show: a nested call, a class member, a unit global, and a loop that
    hits the same breakpoint more than once. }
  script := TPascalStringList.Create;
  try
    script.Add('unit ZSynEditDelphiScript;');
    script.Add('');
    script.Add('interface');
    script.Add('');
    script.Add('  { The IDE demo keeps every editor feature in view: a class, a');
    script.Add('    unit global, a nested call and a loop over one breakpoint. }');
    script.Add('');
    script.Add('var');
    script.Add('  H: TDemoHost;');
    script.Add('  Total: Integer;');
    script.Add('');
    script.Add('function AddOne(AValue: Integer): Integer;');
    script.Add('');
    script.Add('type');
    script.Add('  TCounter = class');
    script.Add('  public');
    script.Add('    Value: Integer;');
    script.Add('    procedure Bump(ADelta: Integer);');
    script.Add('  end;');
    script.Add('');
    script.Add('implementation');
    script.Add('');
    script.Add('function AddOne(AValue: Integer): Integer;');
    script.Add('begin');
    script.Add('  Result := AValue + 1; // keep the body trivial');
    script.Add('end;');
    script.Add('');
    script.Add('procedure TCounter.Bump(ADelta: Integer);');
    script.Add('begin');
    script.Add('  Value := Value + ADelta;');
    script.Add('end;');
    script.Add('');
    script.Add('procedure Run;');
    script.Add('var');
    script.Add('  I: Integer;');
    script.Add('  C: TCounter;');
    script.Add('begin');
    script.Add('  H := TDemoHost.Create(5);');
    script.Add('  C := TCounter.Create;');
    script.Add('  H.Name := ''demo host'';');
    script.Add('  for I := 1 to 3 do');
    script.Add('  begin');
    script.Add('    C.Bump(AddOne(I));');
    script.Add('    Total := Total + C.Value;');
    script.Add('  end;');
    script.Add('  WriteLn(''Total='' + IntToStr(Total));');
    script.Add('  WriteLn(''H.Describe='' + H.Describe);');
    script.Add('  C.Free;');
    script.Add('  H.Free;');
    script.Add('end;');
    script.Add('');
    script.Add('end.');
    RichScript.Lines.Clear;
    for iIdx := 0 to script.Count - 1 do
        RichScript.Lines.Add(script[iIdx]);
  finally
    DisposeObject(script);
  end;
  FIndexDirty := True;
end;

{ -----------------------------------------------------------------------------
  logging
  ----------------------------------------------------------------------------- }

procedure TZSynEditEditorForm.AppendLog(const AText: string; const AID: Integer);
var
  lineText: string;
begin
  if FOutQueue = nil then
      Exit;
  lineText := FormatDateTime('hh:nn:ss', Now) + ' ';
  if AID <> 0 then
      lineText := lineText + Format('[%d] ', [AID]);
  lineText := lineText + AText;
  FOutLock.Acquire;
  try
    FOutQueue.Add(lineText);
  finally
    FOutLock.Release;
  end;
end;

procedure TZSynEditEditorForm.AppendLogBlock(const AText: string);
var
  block: TPascalStringList;
  i: Integer;
begin
  if AText = '' then
      Exit;
  block := TPascalStringList.Create;
  try
    block.AsText := AText;
    for i := 0 to block.Count - 1 do
      if block[i] <> '' then
          AppendLog(block[i], 0);
  finally
    DisposeObject(block);
  end;
end;

procedure TZSynEditEditorForm.AppendDebug(const AText: string);
begin
  { In selftest the inspector text is produced on the worker thread at the
    pause point, so it goes into the report buffer instead of a VCL control. }
  if FSelfTest then
    begin
      if FSelfTestReport <> nil then
          FSelfTestReport.Add(AText);
      Exit;
    end;
  if MemoDebug = nil then
      Exit;
  MemoDebug.Lines.Add(AText);
end;

procedure TZSynEditEditorForm.DrainLog;
var
  batch: TPascalStringList;
  i: Integer;
begin
  if (FOutQueue = nil) or (MemoLog = nil) then
      Exit;
  batch := TPascalStringList.Create;
  try
    FOutLock.Acquire;
    try
      batch.AsText := FOutQueue.AsText;
      FOutQueue.Clear;
    finally
      FOutLock.Release;
    end;
    if batch.Count = 0 then
        Exit;
    MemoLog.Lines.BeginUpdate;
    try
      for i := 0 to batch.Count - 1 do
          MemoLog.Lines.Add(batch[i]);
      while MemoLog.Lines.Count > CMaxLogLines do
          MemoLog.Lines.Delete(0);
    finally
      MemoLog.Lines.EndUpdate;
    end;
  finally
    DisposeObject(batch);
  end;
end;

procedure TZSynEditEditorForm.StatusHook(Text_: SystemString; const ID: Integer);
begin
  { Called from whichever thread produced the status; the queue makes it safe. }
  AppendLog(Text_, ID);
end;

procedure TZSynEditEditorForm.EngineOutput(const S: string);
begin
  AppendLog(S, 0);
end;

{ -----------------------------------------------------------------------------
  run / debug control
  ----------------------------------------------------------------------------- }

function TZSynEditEditorForm.IsRunning: Boolean;
begin
  Result := FRunner <> nil;
end;

procedure TZSynEditEditorForm.UpdateRunState;
var
  paused: Boolean;
begin
  paused := (FDebugger <> nil) and FDebugger.Paused;
  BtnRun.Enabled := not IsRunning;
  BtnRunToCaret.Enabled := not IsRunning;
  BtnPause.Enabled := IsRunning and (FDebugger <> nil) and (not paused);
  BtnContinue.Enabled := paused;
  BtnStepInto.Enabled := paused;
  BtnStepOver.Enabled := paused;
  BtnStepOut.Enabled := paused;
  BtnStop.Enabled := IsRunning;
  RichScript.ReadOnly := IsRunning;
  if IsRunning then
    begin
      if paused then
          LblState.Caption := 'paused'
      else
          LblState.Caption := 'running';
      LblState.Font.Color := clMaroon;
    end
  else
    begin
      LblState.Caption := 'idle';
      LblState.Font.Color := clGrayText;
    end;
end;

function TZSynEditEditorForm.ResolveUnitName(const AUnitName: string;
  out AFileName: string): Boolean;
begin
  Result := FEngine.ResolveUnitFile(AUnitName, AFileName);
end;

procedure TZSynEditEditorForm.ConfigureUnitPaths(const AFile: string);
var
  Dir, ParentDir: string;
begin
  FEngine.ClearUnitSearchPaths;
  if Trim(AFile) = '' then
      Exit;
  Dir := ExtractFilePath(ExpandFileName(AFile));
  if Dir = '' then
      Exit;
  FEngine.AddUnitSearchPath(Dir);
  FEngine.AddUnitSearchPath(IncludeTrailingPathDelimiter(Dir) + 'lib');
  ParentDir := ExtractFileDir(ExcludeTrailingPathDelimiter(Dir));
  if ParentDir <> '' then
      FEngine.AddUnitSearchPath(IncludeTrailingPathDelimiter(ParentDir) + 'lib');
end;

function TZSynEditEditorForm.ReadUnitText(const AUnitName, AFileName: string;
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

procedure TZSynEditEditorForm.PreloadGenericUnits(const ASource: string);
begin
  GenericsReset;
  PreloadGenericRoutines(ASource, ResolveUnitName);
end;

function TZSynEditEditorForm.MapExpandedLine(const AOriginal,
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

procedure TZSynEditEditorForm.StartDebugRun(ARunToLine: Integer);
var
  src, expandedSrc: string;
  i: Integer;
  bp, mapped: Integer;
begin
  if IsRunning then
      Exit;
  src := EditorSource;
  AppendLog('--- Run requested ---', 0);

  ConfigureUnitPaths(FCurrentFile);
  PreloadGenericUnits(src);
  expandedSrc := ExpandGenerics(src);

  if not FEngine.Load(expandedSrc) then
    begin
      AppendLog('Load failed: ' + FEngine.LastError, 1);
      Trace('load failed: ' + FEngine.LastError);
      { A headless run that cannot even load would idle forever waiting for a
        run that never starts, so it reports and closes instead of hanging. }
      if FSelfTest then
        begin
          FSelfTestReport.Add('load failed: ' + FEngine.LastError);
          WriteSelfTestReport;
          Close;
        end;
      Exit;
    end;
  Trace('load ok');

  { Load rebuilt the interpreter, therefore the debugger object changed and the
    breakpoints have to be re-armed on the new instance. }
  FDebugger := FEngine.Debugger;
  if FDebugger <> nil then
    begin
      FDebugger.WaitForHost := True;
      FDebugger.WaitTimeoutMs := 0;
      FDebugger.OnPause := HandlePause;
      for i := 0 to FBreakLines.Count - 1 do
        begin
          bp := FBreakLines[i];
          mapped := MapExpandedLine(src, expandedSrc, bp);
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
    end;

  { Diagnostic: a breakpoint whose Pos is -1 never matches, which happens when
    the debugger was created without source text. Report it instead of silently
    running through the breakpoint. }
  if (FDebugger <> nil) and (FDebugger.BreakpointCount > 0) then
      Trace(Format('armed bps=%d src_len=%d same_interp=%s',
        [FDebugger.BreakpointCount, Length(FDebugger.SourceText.Text),
         BoolToStr(FDebugger.Interpreter = FEngine.Interpreter, True)]));

  FPausedShown := False;
  FRunFinished := False;
  FRunSucceeded := False;
  MemoDebug.Clear;

  FRunner := TScriptRunner.Create(Self, FEngine);
  FRunner.Start;
  Trace('runner started');
  UpdateRunState;
  AppendLog('Script started on a worker thread', 0);
  if ARunToLine > 0 then
      AppendLog(Format('Temporary breakpoint at line %d', [ARunToLine]), 0);
end;

procedure TZSynEditEditorForm.NoteRunFinished(ASucceeded: Boolean;
  AElapsedMs: Int64);
begin
  { Called from the worker thread: only plain fields are touched here. }
  FRunSucceeded := ASucceeded;
  FRunFinished := True;
  Trace(Format('run finished ok=%s ms=%d', [BoolToStr(ASucceeded, True), AElapsedMs]));
  if ASucceeded then
      AppendLog(Format('Run completed in %d ms', [AElapsedMs]), 0)
  else
      AppendLog('Run failed: ' + FEngine.LastError, 1);
end;

procedure TZSynEditEditorForm.NoteRunException(const AText: string;
  AElapsedMs: Int64);
begin
  { Worker thread: report through the queue, then let the timer settle the
    session exactly as it does for a normal failure. }
  FRunSucceeded := False;
  FRunFinished := True;
  FDebugger := nil;
  AppendLog('Run raised ' + AText, 1);
  Trace('run exception ' + AText);
end;

procedure TZSynEditEditorForm.FinishRun;
begin
  if FRunner = nil then
      Exit;
  FRunner.WaitFor;
  FreeAndNil(FRunner);
  { The debugger belongs to the engine: drop the reference without freeing it,
    and only reset it when the run really ended. }
  if (FDebugger <> nil) and (not FDebugger.Paused) then
      FDebugger.ClearFinished;
  FPausedShown := False;
  UpdateRunState;
end;

procedure TZSynEditEditorForm.HandlePause(Sender: TObject;
  AReason: TZPSDebugPauseReason);
begin
  { Worker thread, inside the pause. Interactive mode only records the fact;
    the timer paints and dumps from the main thread. Selftest issues the step
    right here: the debugger is guaranteed to be in dsPaused, so the command
    cannot be lost by a state race. }
  if not FSelfTest then
      Exit;
  Inc(FSelfTestPauses);
  Trace(Format('pause #%d reason=%d line=%d', [FSelfTestPauses, Ord(AReason), FDebugger.CurrentLine]));
  AppendDebug(Format('=== selftest pause #%d reason=%d line=%d ===',
    [FSelfTestPauses, Ord(AReason), FDebugger.CurrentLine]));
  DumpInspector;
  if FSelfTestPauses = 1 then
      FDebugger.StepOver
  else if FSelfTestPauses >= 2 then
      FDebugger.Continue;
end;

procedure TZSynEditEditorForm.ShowPausedState;
var
  line: Integer;
begin
  if FDebugger = nil then
      Exit;
  line := FDebugger.CurrentLine;
  if line > 0 then
      JumpToLine(line);
  MemoDebug.Lines.Add(Format('=== paused at line %d (reason %d) ===',
    [line, Ord(FDebugger.PauseReason)]));
  if (FTempBpLine > 0) and (FTempBpLine = line) then
    begin
      FDebugger.RemoveBreakpointLine(FTempBpLine);
      RemoveBreakpoint(FTempBpLine);
      FTempBpLine := 0;
    end;
  DumpInspector;
  UpdateRunState;
  if SheetDebug <> nil then
      PageBottom.ActivePage := SheetDebug;
  AppendLog(Format('Paused at line %d', [line]), 0);
end;

procedure TZSynEditEditorForm.DumpInspector;
begin
  DumpStack;
  DumpVariables('locals', FDebugger.GetLocals);
  DumpVariables('globals', FDebugger.GetGlobals);
  DumpVariables('fields', FDebugger.GetFields);
end;

procedure TZSynEditEditorForm.DumpStack;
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
    AppendDebug('call stack:');
    if frames.Count = 0 then
        AppendDebug('  <empty>');
    for i := 0 to frames.Count - 1 do
      begin
        f := frames[i] as TZPSDebugFrameInfo;
        { TPascalString is a record, so it cannot be passed straight into
          Format's array of const. }
        frameUnit := f.UnitName;
        frameMethod := f.MethodName;
        selfText := f.SelfText;
        AppendDebug(Format('  #%d %s.%s  line %d  self=%s',
          [f.Depth, frameUnit, frameMethod, f.Line, selfText]));
      end;
  finally
    DisposeObject(frames);
  end;
end;

procedure TZSynEditEditorForm.DumpVariables(const ATitle: string;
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
        AppendDebug('  <none>');
    for i := 0 to AVars.Count - 1 do
      begin
        v := AVars[i] as TZPSDebugVariable;
        varName := v.Name;
        varType := v.TypeName;
        varOwner := v.OwnerName;
        varValue := v.ValueText;
        if varOwner <> '' then
            AppendDebug(Format('  %s.%s : %s = %s',
              [varOwner, varName, varType, varValue]))
        else
            AppendDebug(Format('  %s : %s = %s',
              [varName, varType, varValue]));
      end;
  finally
    DisposeObject(AVars);
  end;
end;

procedure TZSynEditEditorForm.StepInto;
begin
  if (FDebugger <> nil) and FDebugger.Paused then
    begin
      FPausedShown := False;
      MemoDebug.Lines.Add('--- step into ---');
      FDebugger.StepInto;
      UpdateRunState;
    end;
end;

procedure TZSynEditEditorForm.StepOver;
begin
  if (FDebugger <> nil) and FDebugger.Paused then
    begin
      FPausedShown := False;
      MemoDebug.Lines.Add('--- step over ---');
      FDebugger.StepOver;
      UpdateRunState;
    end;
end;

procedure TZSynEditEditorForm.StepOut;
begin
  if (FDebugger <> nil) and FDebugger.Paused then
    begin
      FPausedShown := False;
      MemoDebug.Lines.Add('--- step out ---');
      FDebugger.StepOut;
      UpdateRunState;
    end;
end;

procedure TZSynEditEditorForm.ContinueRun;
begin
  if (FDebugger <> nil) and FDebugger.Paused then
    begin
      FPausedShown := False;
      MemoDebug.Lines.Add('--- continue ---');
      FDebugger.Continue;
      UpdateRunState;
    end;
end;

procedure TZSynEditEditorForm.PauseRun;
begin
  { PauseExecution raises the pause at the next statement; it must not be
    called when the debugger is not attached yet. }
  if (FDebugger <> nil) and IsRunning and (not FDebugger.Paused) then
    begin
      AppendLog('Pause requested', 0);
      FDebugger.RequestPause;
    end;
end;

procedure TZSynEditEditorForm.StopRun;
begin
  if (FDebugger <> nil) and IsRunning then
    begin
      AppendLog('Stop requested', 0);
      FDebugger.Stop;
    end;
end;

{ -----------------------------------------------------------------------------
  breakpoints
  ----------------------------------------------------------------------------- }

function TZSynEditEditorForm.BreakpointIndex(ALine: Integer): Integer;
begin
  Result := FBreakLines.IndexOf(ALine);
end;

procedure TZSynEditEditorForm.RemoveBreakpoint(ALine: Integer);
var
  idx: Integer;
begin
  idx := BreakpointIndex(ALine);
  if idx >= 0 then
      FBreakLines.Delete(idx);
  if FDebugger <> nil then
      FDebugger.RemoveBreakpointLine(ALine);
  FGutterSig := '';
end;

procedure TZSynEditEditorForm.ToggleBreakpointAtCaret;
var
  line: Integer;
begin
  line := RichScript.CaretPos.Y + 1;
  if line <= 0 then
      Exit;
  if BreakpointIndex(line) >= 0 then
    begin
      RemoveBreakpoint(line);
      AppendLog(Format('Breakpoint removed at line %d', [line]), 0);
    end
  else
    begin
      FBreakLines.Add(line);
      if FDebugger <> nil then
          FDebugger.AddBreakpointLine(line);
      AppendLog(Format('Breakpoint set at line %d', [line]), 0);
    end;
  FGutterSig := '';
  RefreshGutter;
end;

{ -----------------------------------------------------------------------------
  gutter: line numbers, breakpoint markers, current-line marker
  ----------------------------------------------------------------------------- }

function TZSynEditEditorForm.EditorSource: string;
var
  i: Integer;
  sb: TStringBuilder;
begin
  sb := TStringBuilder.Create;
  try
    for i := 0 to RichScript.Lines.Count - 1 do
      begin
        sb.Append(RichScript.Lines[i]);
        sb.Append(#13#10);
      end;
    Result := sb.ToString;
  finally
    sb.Free;
  end;
end;

function TZSynEditEditorForm.EditorLineHeight: Integer;
begin
  Result := -RichScript.Font.Height;
  if Result <= 0 then
      Result := 16;
end;

procedure TZSynEditEditorForm.RefreshGutter;
var
  count, i, current, first, visible, last, bpCount: Integer;
  mark, sig: string;
  sb: TStringBuilder;
begin
  if (MemoGutter = nil) or (RichScript = nil) then
      Exit;
  count := RichScript.Lines.Count;
  current := 0;
  if (FDebugger <> nil) and FDebugger.Paused then
      current := FDebugger.CurrentLine;
  bpCount := FBreakLines.Count;

  { Only the visible window is rendered, and only when something that
    affects it changed: the gutter must not flicker while the script runs. }
  first := RichScript.Perform(EM_GETFIRSTVISIBLELINE, 0, 0);
  if first < 0 then
      first := 0;
  visible := (RichScript.ClientHeight div EditorLineHeight) + 2;
  sig := Format('%d|%d|%d|%d|%d', [count, first, visible, current, bpCount]);
  if sig = FGutterSig then
      Exit;
  FGutterSig := sig;

  last := first + visible - 1;
  if last > count - 1 then
      last := count - 1;
  sb := TStringBuilder.Create;
  try
    { Blank lines keep the first rendered number on the editor's first
      visible row, so the gutter needs no scroll synchronisation at all. }
    for i := 0 to first - 1 do
        sb.AppendLine('');
    for i := first to last do
      begin
        if i + 1 = current then
            mark := '>'
        else if BreakpointIndex(i + 1) >= 0 then
            mark := '*'
        else
            mark := ' ';
        sb.Append(mark);
        sb.Append(Format('%4d', [i + 1]));
        sb.AppendLine;
      end;
    MemoGutter.Lines.Text := sb.ToString;
  finally
    sb.Free;
  end;
end;

procedure TZSynEditEditorForm.MarkDirty(Sender: TObject);
begin
  FIndexDirty := True;
  FGutterSig := '';
end;

{ -----------------------------------------------------------------------------
  IntelliSense: dot member completion and paren signature help
  ----------------------------------------------------------------------------- }

function DelphiIntelliSenseIsIdentChar(C: Char): Boolean;
begin
  Result := C in ['A'..'Z', 'a'..'z', '0'..'9', '_'];
end;

function DelphiIntelliSenseIsModifierKey(Key: Word): Boolean;
begin
  Result := Key in [16, 17, 18, 160, 161, 162, 163, 164, 165];
end;

function DelphiIntelliSenseMatchesPrefix(const AName, APrefix: string): Boolean;
begin
  Result := (APrefix = '') or
    ((Length(AName) >= Length(APrefix)) and
     SameText(Copy(AName, 1, Length(APrefix)), APrefix));
end;

function DelphiIntelliSenseKindText(AKind: TZPSMemberKind): string;
begin
  case AKind of
    zmkField: Result := 'field';
    zmkProperty: Result := 'property';
    zmkMethod: Result := 'method';
    zmkConstructor: Result := 'constructor';
    zmkDestructor: Result := 'destructor';
    zmkType: Result := 'type';
    zmkConst: Result := 'const';
  else
    Result := 'member';
  end;
end;

function DelphiIntelliSenseMemberText(AMember: TZPSMemberInfo): string;
var
  prefix, detail: string;
begin
  prefix := '[' + DelphiIntelliSenseKindText(AMember.Kind) + '] ';
  if AMember.IsInherited then
      prefix := prefix + 'inherited ';
  if AMember.IsClassMember or AMember.IsStatic then
      prefix := prefix + 'static ';
  detail := AMember.Signature;
  if detail = '' then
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
  Result := prefix + detail;
end;

function DelphiIntelliSenseSignatureCaption(ASig: TZPSSignatureHelp): string;
var
  i, activeSig, activeParam, lineNo: Integer;
  info: TZPSSignatureInfo;
  lineText: string;
begin
  Result := '';
  if (ASig = nil) or (ASig.Signatures = nil) or
    (ASig.Signatures.Count = 0) then
      Exit;
  activeSig := ASig.ActiveSignature;
  if (activeSig < 0) or (activeSig >= ASig.Signatures.Count) then
      activeSig := 0;
  activeParam := ASig.ActiveParameter;
  lineNo := 0;
  for i := 0 to ASig.Signatures.Count - 1 do
    begin
      info := ASig.Signatures[i];
      if i = activeSig then
          lineText := '> '
      else
          lineText := '  ';
      if info.SignatureText <> '' then
          lineText := lineText + info.SignatureText
      else
          lineText := lineText + info.QualifiedName;
      if ASig.Signatures.Count > 1 then
          lineText := lineText + Format('  (%d/%d)', [i + 1,
            ASig.Signatures.Count]);
      if (i = activeSig) and (activeParam >= 0) and
        (info.Params <> nil) and (activeParam < info.Params.Count) then
          lineText := lineText + Format('   <-- param %d: %s',
            [activeParam + 1, info.Params[activeParam].DisplayText]);
      if lineNo > 0 then
          Result := Result + #13#10 + lineText
      else
          Result := lineText;
      Inc(lineNo);
    end;
end;

function TZSynEditEditorForm.CaretLineColumn(out ALine,
  AColumn: Integer): Boolean;
var
  p: TPoint;
begin
  p := RichScript.CaretPos;
  ALine := p.Y + 1;
  AColumn := p.X + 1;
  Result := (RichScript <> nil) and (ALine >= 1) and
    (ALine <= RichScript.Lines.Count) and (AColumn >= 1);
end;

function TZSynEditEditorForm.EditorCharBeforeCaret(out ACh: Char): Boolean;
var
  lineText: string;
  lineNo, col: Integer;
begin
  ACh := #0;
  Result := False;
  if RichScript = nil then
      Exit;
  lineNo := RichScript.CaretPos.Y + 1;
  if (lineNo < 1) or (lineNo > RichScript.Lines.Count) then
      Exit;
  lineText := RichScript.Lines[lineNo - 1];
  col := RichScript.CaretPos.X;
  if (col >= 1) and (col <= Length(lineText)) then
    begin
      ACh := lineText[col];
      Result := True;
    end;
end;

procedure TZSynEditEditorForm.CloseMemberCompletion;
begin
  if FCompletion <> nil then
      FreeAndNil(FCompletion);
  if LstCompletion <> nil then
    begin
      LstCompletion.Items.Clear;
      LstCompletion.Visible := False;
    end;
end;

procedure TZSynEditEditorForm.CloseSignatureHelp;
begin
  FSignatureOpen := False;
  if PnlSignature <> nil then
    begin
      PnlSignature.Visible := False;
      if LblSignature <> nil then
          LblSignature.Caption := '';
    end;
end;

function TZSynEditEditorForm.PopupCaretPoint: TPoint;
var
  xy, x, y: Integer;
  lineNo: Integer;
begin
  if RichScript = nil then
    begin
      Result := Point(4, 4);
      Exit;
    end;
  xy := Integer(RichScript.Perform(EM_POSFROMCHAR, RichScript.SelStart, 0));
  x := xy and $FFFF;
  y := (xy shr 16) and $FFFF;
  if (xy = -1) or (x < 0) or (y < 0) then
    begin
      x := 4;
      lineNo := RichScript.CaretPos.Y;
      y := lineNo * EditorLineHeight;
    end;
  Result := RichScript.ClientToScreen(Point(x,
    y + EditorLineHeight + 2));
  Result := Self.ScreenToClient(Result);
end;

procedure TZSynEditEditorForm.UpdateMemberCompletionAtCaret;
var
  comp: TZPSMemberCompletion;
  member: TZPSMemberInfo;
  i, visibleRows, line, col: Integer;
  clientPt: TPoint;
begin
  if (FEngine = nil) or (RichScript = nil) then
    begin
      CloseMemberCompletion;
      Exit;
    end;
  if not CaretLineColumn(line, col) then
    begin
      CloseMemberCompletion;
      Exit;
    end;
  comp := FEngine.GetMemberCompletion(EditorSource, line, col);
  if comp = nil then
    begin
      CloseMemberCompletion;
      Exit;
    end;
  CloseMemberCompletion;
  FCompletion := comp;
  LstCompletion.Items.BeginUpdate;
  try
    LstCompletion.Items.Clear;
    for i := 0 to comp.Members.Count - 1 do
      begin
        member := comp.Members[i];
        if DelphiIntelliSenseMatchesPrefix(member.Name, comp.Prefix) then
            LstCompletion.Items.AddObject(DelphiIntelliSenseMemberText(member),
              member);
      end;
  finally
    LstCompletion.Items.EndUpdate;
  end;
  if LstCompletion.Items.Count = 0 then
    begin
      CloseMemberCompletion;
      Exit;
    end;
  LstCompletion.ItemIndex := 0;
  LstCompletion.Width := 470;
  visibleRows := LstCompletion.Items.Count;
  if visibleRows > 10 then
      visibleRows := 10;
  LstCompletion.Height := visibleRows * LstCompletion.ItemHeight + 6;
  clientPt := PopupCaretPoint;
  if clientPt.X + LstCompletion.Width > ClientWidth then
      clientPt.X := ClientWidth - LstCompletion.Width - 4;
  if clientPt.X < 0 then
      clientPt.X := 0;
  if clientPt.Y + LstCompletion.Height > ClientHeight then
      clientPt.Y := clientPt.Y - EditorLineHeight - LstCompletion.Height - 4;
  if clientPt.Y < 0 then
      clientPt.Y := 0;
  LstCompletion.Left := clientPt.X;
  LstCompletion.Top := clientPt.Y;
  LstCompletion.Visible := True;
  LstCompletion.BringToFront;
end;

procedure TZSynEditEditorForm.UpdateSignatureAtCaret;
var
  sig: TZPSSignatureHelp;
  caption: string;
  lineCount, i, line, col, popupWidth, popupHeight: Integer;
  clientPt: TPoint;
begin
  if (FEngine = nil) or (RichScript = nil) then
    begin
      CloseSignatureHelp;
      Exit;
    end;
  if not CaretLineColumn(line, col) then
    begin
      CloseSignatureHelp;
      Exit;
    end;
  sig := FEngine.GetSignatureHelp(EditorSource, line, col);
  try
    if (sig = nil) or (sig.Signatures.Count = 0) then
      begin
        CloseSignatureHelp;
        Exit;
      end;
    caption := DelphiIntelliSenseSignatureCaption(sig);
    lineCount := 1;
    for i := 1 to Length(caption) do
      if caption[i] = #10 then
          Inc(lineCount);
    popupWidth := 640;
    popupHeight := lineCount * 18 + 12;
    if popupHeight < 34 then
        popupHeight := 34;
    LblSignature.Caption := caption;
    LblSignature.Left := 6;
    LblSignature.Top := 6;
    LblSignature.Width := popupWidth - 12;
    LblSignature.Height := popupHeight - 12;
    LblSignature.WordWrap := False;
    PnlSignature.Width := popupWidth;
    PnlSignature.Height := popupHeight;
    clientPt := PopupCaretPoint;
    if clientPt.X + popupWidth > ClientWidth then
        clientPt.X := ClientWidth - popupWidth - 4;
    if clientPt.X < 0 then
        clientPt.X := 0;
    if clientPt.Y + popupHeight > ClientHeight then
        clientPt.Y := clientPt.Y - EditorLineHeight - popupHeight - 4;
    if clientPt.Y < 0 then
        clientPt.Y := 0;
    PnlSignature.Left := clientPt.X;
    PnlSignature.Top := clientPt.Y;
    PnlSignature.Visible := True;
    PnlSignature.BringToFront;
    FSignatureOpen := True;
  finally
    sig.Free;
  end;
end;

procedure TZSynEditEditorForm.MoveCompletionSelection(ADelta: Integer);
var
  idx: Integer;
begin
  if (LstCompletion = nil) or (not LstCompletion.Visible) or
    (LstCompletion.Items.Count = 0) then
      Exit;
  idx := LstCompletion.ItemIndex;
  if idx < 0 then
      idx := 0;
  idx := (idx + ADelta) mod LstCompletion.Items.Count;
  if idx < 0 then
      idx := idx + LstCompletion.Items.Count;
  LstCompletion.ItemIndex := idx;
  LstCompletion.TopIndex := idx;
end;

procedure TZSynEditEditorForm.AcceptCompletion;
var
  member: TZPSMemberInfo;
  prefixLen, startPos: Integer;
begin
  if (FCompletion = nil) or (LstCompletion = nil) or
    (LstCompletion.ItemIndex < 0) then
      Exit;
  member := TZPSMemberInfo(LstCompletion.Items.Objects[
    LstCompletion.ItemIndex]);
  if member = nil then
      Exit;
  prefixLen := Length(FCompletion.Prefix);
  startPos := RichScript.SelStart - prefixLen;
  if startPos < 0 then
      startPos := 0;
  RichScript.SelStart := startPos;
  RichScript.SelLength := prefixLen;
  RichScript.SelText := member.Name;
  CloseMemberCompletion;
  RichScript.SetFocus;
end;

procedure TZSynEditEditorForm.LstCompletionMouseDown(Sender: TObject;
  Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  idx: Integer;
begin
  if Button <> mbLeft then
      Exit;
  idx := LstCompletion.TopIndex + (Y div LstCompletion.ItemHeight);
  if (idx < 0) or (idx >= LstCompletion.Items.Count) then
      Exit;
  LstCompletion.ItemIndex := idx;
  AcceptCompletion;
end;

procedure TZSynEditEditorForm.LstCompletionDblClick(Sender: TObject);
begin
  AcceptCompletion;
end;

procedure TZSynEditEditorForm.RichScriptMouseDown(Sender: TObject;
  Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  CloseMemberCompletion;
  CloseSignatureHelp;
end;

procedure TZSynEditEditorForm.RichScriptKeyDown(Sender: TObject;
  var Key: Word; Shift: TShiftState);
begin
  FSuppressKeyUp := False;
  if (FCompletion <> nil) and LstCompletion.Visible then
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
  if (Key = VK_ESCAPE) and FSignatureOpen then
    begin
      CloseSignatureHelp;
      FSuppressKeyUp := True;
      Key := 0;
    end;
end;

procedure TZSynEditEditorForm.RichScriptKeyUp(Sender: TObject;
  var Key: Word; Shift: TShiftState);
var
  ch: Char;
  hasCh: Boolean;
begin
  if FSuppressKeyUp then
    begin
      FSuppressKeyUp := False;
      Exit;
    end;
  if DelphiIntelliSenseIsModifierKey(Key) then
      Exit;
  if (ssCtrl in Shift) or (ssAlt in Shift) then
      Exit;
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
  if (FCompletion <> nil) and LstCompletion.Visible then
    begin
      if (Key = VK_BACK) or (Key = VK_DELETE) or
        (hasCh and DelphiIntelliSenseIsIdentChar(ch)) then
          UpdateMemberCompletionAtCaret
      else
          CloseMemberCompletion;
      Exit;
    end;
  if FSignatureOpen then
      UpdateSignatureAtCaret;
end;

procedure TZSynEditEditorForm.SelectEditorLineCol(ALine, AColumn: Integer);
var
  lineStart: Integer;
begin
  if (ALine < 1) or (ALine > RichScript.Lines.Count) then
      Exit;
  lineStart := RichScript.Perform(EM_LINEINDEX, ALine - 1, 0);
  RichScript.SelStart := lineStart + (AColumn - 1);
  RichScript.SelLength := 0;
  RichScript.Perform(EM_SCROLLCARET, 0, 0);
end;

procedure TZSynEditEditorForm.RunIntelliSenseSelfTest;
const
  Sample =
    'unit SelfTest;' + #10 +
    'interface' + #10 +
    'type' + #10 +
    '  TCounter = class' + #10 +
    '  public' + #10 +
    '    Value: Integer;' + #10 +
    '    procedure Bump(ADelta: Integer);' + #10 +
    '    function Add(A, B: Integer): Integer;' + #10 +
    '  end;' + #10 +
    'var' + #10 +
    '  C: TCounter;' + #10 +
    'implementation' + #10 +
    'procedure Run;' + #10 +
    'begin' + #10 +
    '  C.' + #10 +
    'end;';
var
  oldText: string;
  oldSelStart, oldLine, oldCol: Integer;
  i, addIndex, memberCount: Integer;
  hasAdd, accepted, sigOK, sigParam2: Boolean;
  member: TZPSMemberInfo;
begin
  if (FSelfTestReport = nil) or (FEngine = nil) then
      Exit;
  oldText := EditorSource;
  oldSelStart := RichScript.SelStart;
  oldLine := RichScript.CaretPos.Y + 1;
  oldCol := RichScript.CaretPos.X + 1;
  try
    RichScript.Lines.Text := StringReplace(Sample, #10, #13#10,
      [rfReplaceAll]);
    SelectEditorLineCol(15, 5); { caret right after "  C." }
    UpdateMemberCompletionAtCaret;
    memberCount := LstCompletion.Items.Count;
    hasAdd := False;
    addIndex := -1;
    for i := 0 to LstCompletion.Items.Count - 1 do
      begin
        member := TZPSMemberInfo(LstCompletion.Items.Objects[i]);
        if (member <> nil) and SameText(member.Name, 'Add') then
          begin
            hasAdd := True;
            addIndex := i;
            Break;
          end;
      end;
    accepted := False;
    if hasAdd then
      begin
        LstCompletion.ItemIndex := addIndex;
        AcceptCompletion;
        accepted := Trim(RichScript.Lines[14]) = 'C.Add';
      end
    else
        CloseMemberCompletion;
    RichScript.Lines[14] := '  C.Add(';
    SelectEditorLineCol(15, Length('  C.Add(') + 1);
    UpdateSignatureAtCaret;
    sigOK := PnlSignature.Visible and
      (Pos('Add', LblSignature.Caption) > 0);
    RichScript.Lines[14] := '  C.Add(1, ';
    SelectEditorLineCol(15, Length('  C.Add(1, ') + 1);
    UpdateSignatureAtCaret;
    sigParam2 := PnlSignature.Visible and
      (Pos('param 2', LblSignature.Caption) > 0);
    FSelfTestReport.Add(Format('intellisense_members=%d has_Add=%s', [
      memberCount, BoolToStr(hasAdd, True)]));
    FSelfTestReport.Add('intellisense_accept=' + BoolToStr(accepted, True));
    FSelfTestReport.Add('intellisense_signature=' + BoolToStr(sigOK, True));
    FSelfTestReport.Add('intellisense_active_param2=' +
      BoolToStr(sigParam2, True));
  finally
    CloseMemberCompletion;
    CloseSignatureHelp;
    RichScript.Lines.Text := oldText;
    RichScript.SelStart := oldSelStart;
    RichScript.SelLength := 0;
    RichScript.Perform(EM_SCROLLCARET, 0, 0);
    FIndexDirty := True;
  end;
end;

{ -----------------------------------------------------------------------------
  symbol search
  ----------------------------------------------------------------------------- }

procedure TZSynEditEditorForm.RebuildSymbolsIfNeeded;
begin
  if not FIndexDirty then
      Exit;
  FIndex.Rebuild(RichScript.Lines.Text);
  FIndexDirty := False;
end;

procedure TZSynEditEditorForm.EditQueryChange(Sender: TObject);
var
  i: Integer;
  sym: TScriptSymbol;
  hits: Integer;
begin
  if (FIndex = nil) or (ListSymbols = nil) then
      Exit;
  RebuildSymbolsIfNeeded;
  FIndex.Find(EditQuery.Text, FIndexHits);
  ListSymbols.Items.BeginUpdate;
  try
    ListSymbols.Items.Clear;
    for i := 0 to FIndexHits.Count - 1 do
      begin
        sym := FIndexHits[i] as TScriptSymbol;
        ListSymbols.Items.AddObject(Format('[%d] %s  %s',
          [sym.Line, ScriptSymbolKindName(sym.Kind), sym.FullName]), sym);
      end;
  finally
    ListSymbols.Items.EndUpdate;
  end;
  hits := FIndexHits.Count;
  if FSelfTest and (FSelfTestReport <> nil) then
      FSelfTestReport.Add(Format('search "%s" hits=%d', [EditQuery.Text, hits]));
end;

procedure TZSynEditEditorForm.ListSymbolsDblClick(Sender: TObject);
var
  sym: TScriptSymbol;
begin
  if ListSymbols.ItemIndex < 0 then
      Exit;
  sym := TScriptSymbol(ListSymbols.Items.Objects[ListSymbols.ItemIndex]);
  if sym <> nil then
      JumpToLine(sym.Line);
end;

procedure TZSynEditEditorForm.JumpToLine(ALine: Integer);
var
  firstPos, lineLen: Integer;
begin
  if (ALine <= 0) or (ALine > RichScript.Lines.Count) then
      Exit;
  firstPos := RichScript.Perform(EM_LINEINDEX, ALine - 1, 0);
  lineLen := RichScript.Perform(EM_LINELENGTH, firstPos, 0);
  RichScript.SelStart := firstPos;
  RichScript.SelLength := lineLen;
  RichScript.SetFocus;
  RichScript.Perform(EM_SCROLLCARET, 0, 0);
  FGutterSig := '';
  RefreshGutter;
end;

{ -----------------------------------------------------------------------------
  button handlers
  ----------------------------------------------------------------------------- }

procedure TZSynEditEditorForm.BtnOpenClick(Sender: TObject);
begin
  if IsRunning then
      Exit;
  if OpenDialog.Execute then
    begin
      RichScript.Lines.LoadFromFile(OpenDialog.FileName);
      FCurrentFile := OpenDialog.FileName;
      ConfigureUnitPaths(FCurrentFile);
      FIndexDirty := True;
      FBreakLines.Clear;
      if FDebugger <> nil then
          FDebugger.ClearBreakpoints;
      FGutterSig := '';
      RefreshGutter;
    end;
end;

procedure TZSynEditEditorForm.BtnSaveClick(Sender: TObject);
begin
  if SaveDialog.Execute then
    begin
      RichScript.Lines.SaveToFile(SaveDialog.FileName);
      FCurrentFile := SaveDialog.FileName;
      ConfigureUnitPaths(FCurrentFile);
    end;
end;

procedure TZSynEditEditorForm.BtnRunClick(Sender: TObject);
begin
  StartDebugRun(-1);
end;

procedure TZSynEditEditorForm.BtnStepIntoClick(Sender: TObject);
begin
  StepInto;
end;

procedure TZSynEditEditorForm.BtnStepOverClick(Sender: TObject);
begin
  StepOver;
end;

procedure TZSynEditEditorForm.BtnStepOutClick(Sender: TObject);
begin
  StepOut;
end;

procedure TZSynEditEditorForm.BtnPauseClick(Sender: TObject);
begin
  PauseRun;
end;

procedure TZSynEditEditorForm.BtnContinueClick(Sender: TObject);
begin
  ContinueRun;
end;

procedure TZSynEditEditorForm.BtnStopClick(Sender: TObject);
begin
  StopRun;
end;

procedure TZSynEditEditorForm.BtnRunToCaretClick(Sender: TObject);
begin
  { Run-to-caret is a temporary breakpoint, removed as soon as it is hit; a
    permanent one would stop every later run at the same place. }
  StartDebugRun(RichScript.CaretPos.Y + 1);
end;

procedure TZSynEditEditorForm.BtnToggleBpClick(Sender: TObject);
begin
  ToggleBreakpointAtCaret;
end;

procedure TZSynEditEditorForm.UiTimerTick(Sender: TObject);
{ Single UI pump: log drain, gutter, pause rendering, automation. }
var
  stillFramed: Boolean;
begin
  DrainLog;

  if (not FInitialScrolled) and Visible and (RichScript.Lines.Count > 0) then
    begin
      FInitialScrolled := True;
      RichScript.SelStart := 0;
      RichScript.SelLength := 0;
      { EM_SCROLLCARET only brings the caret into view when it is off screen;
        with the caret already at line 1 it leaves the view where it was. }
      RichScript.Perform(EM_LINESCROLL, 0, -RichScript.Lines.Count);
      FGutterSig := '';
    end;

  RefreshGutter;

  { Order matters: a finished run still has FRunner set until FinishRun, so
    testing IsRunning first would keep the session open forever. }
  if FRunFinished then
    begin
      FinishRun;
      if FSelfTest and (not FSelfTestDone) then
        begin
          FSelfTestDone := True;
          WriteSelfTestReport;
          Close;
        end;
    end
  else if IsRunning then
    begin
      if FDebugger <> nil then
        begin
          if FDebugger.Paused and (not FPausedShown) then
            begin
              FPausedShown := True;
              ShowPausedState;
            end
          else if (not FDebugger.Paused) and FPausedShown then
              FPausedShown := False;
        end;
    end;

  if FShotMode and (not FSelfTest) then
    begin
      stillFramed := (Now - FShotAt) * 86400000 > 1200;
      if stillFramed then
        begin
          FShotMode := False;
          CaptureWindow(LogDir + 'editor-delphi-ide.png');
          Close;
        end;
    end;
end;

{ -----------------------------------------------------------------------------
  automation: selftest and screenshot
  ----------------------------------------------------------------------------- }

procedure TZSynEditEditorForm.Trace(const AText: string);
var
  tf: TextFile;
begin
  if not FSelfTest then
      Exit;
  AssignFile(tf, LogDir + 'editor-delphi-trace.txt');
  try
    if FileExists(LogDir + 'editor-delphi-trace.txt') then
        Append(tf)
    else
        Rewrite(tf);
    WriteLn(tf, FormatDateTime('hh:nn:ss.zzz', Now) + ' ' + AText);
    CloseFile(tf);
  except
    { Tracing must never be the reason a run fails. }
  end;
end;

function TZSynEditEditorForm.LogDir: string;
begin
  { The binaries live in <repo>\tst\bin, so the log directory is a sibling of
    bin. Relative paths only; never an absolute path baked into the tool. }
  Result := ExpandFileName(ExtractFilePath(ParamStr(0)) + '..\log\');
  ForceDirectories(Result);
end;

procedure TZSynEditEditorForm.PrepareSelfTest;
var
  i, bpLine: Integer;
begin
  Trace('prepare selftest');
  if FOneShot then
    begin
      if FOneShotFile = '' then
        begin
          FSelfTestReport.Add('run: missing script file');
          WriteSelfTestReport;
          Close;
          Exit;
        end;
      FSelfTestReport.Add(Format('mode=run file=%s bp=%d',
        [FOneShotFile, FOneShotBreakLine]));
      Watchdog := TTimer.Create(Self);
      Watchdog.Interval := 2000;
      Watchdog.OnTimer := WatchdogTick;
      Watchdog.Enabled := True;
      StartDebugRun(FOneShotBreakLine);
      Exit;
    end;

  bpLine := 0;
  for i := 0 to RichScript.Lines.Count - 1 do
      if Pos('Total := Total + C.Value', RichScript.Lines[i]) > 0 then
        begin
          bpLine := i + 1;
          Break;
        end;
  if bpLine = 0 then
    begin
      FSelfTestReport.Add('selftest setup failed: breakpoint line not found');
      WriteSelfTestReport;
      Close;
      Exit;
    end;
  FBreakLines.Add(bpLine);
  FSelfTestReport.Add(Format('breakpoint line=%d', [bpLine]));
  Watchdog := TTimer.Create(Self);
  Watchdog.Interval := 2000;
  Watchdog.OnTimer := WatchdogTick;
  Watchdog.Enabled := True;
  StartDebugRun(-1);
end;

procedure TZSynEditEditorForm.WatchdogTick(Sender: TObject);
var
  stateText: string;
begin
  stateText := 'none';
  if FDebugger <> nil then
      stateText := Format('state=%d paused=%s line=%d',
        [Ord(FDebugger.State), BoolToStr(FDebugger.Paused, True),
         FDebugger.CurrentLine]);
  Trace(Format('watchdog running=%s finished=%s debugger=%s',
    [BoolToStr(IsRunning, True), BoolToStr(FRunFinished, True), stateText]));
end;

procedure TZSynEditEditorForm.WriteSelfTestReport;
var
  text: string;
  i: Integer;
  hits: TCore_ObjectList;
  sym: TScriptSymbol;
begin
  if FSelfTestReport = nil then
      Exit;
  Trace('writing report');
  FSelfTestReport.Add(Format('run_succeeded=%s', [BoolToStr(FRunSucceeded, True)]));
  FSelfTestReport.Add(Format('pauses=%d', [FSelfTestPauses]));
  { The worker may queue its last output after the UI timer's last drain. }
  DrainLog;
  if MemoLog <> nil then
      FSelfTestReport.AddStrings(MemoLog.Lines);

  { Symbol index and search are exercised here as well: an IDE that lists
    nothing is not an IDE. }
  RebuildSymbolsIfNeeded;
  FSelfTestReport.Add(Format('symbols=%d', [FIndex.Count]));
  hits := TCore_ObjectList.Create(False);
  try
    FIndex.Find('TCounter', hits);
    FSelfTestReport.Add(Format('search "TCounter" hits=%d', [hits.Count]));
    for i := 0 to hits.Count - 1 do
      begin
        sym := hits[i] as TScriptSymbol;
        FSelfTestReport.Add(Format('  [%d] %s %s', [sym.Line,
          ScriptSymbolKindName(sym.Kind), sym.FullName]));
      end;
  finally
    DisposeObject(hits);
  end;

  try
    RunIntelliSenseSelfTest;
  except
    on E: Exception do
      FSelfTestReport.Add('intellisense_error=' + E.ClassName + ': ' +
        E.Message);
  end;

  text := FSelfTestReport.AsText;
  FSelfTestReport.AsText := text;
  FSelfTestReport.SaveToFile(LogDir + 'editor-delphi-selftest-' +
    FormatDateTime('yyyymmdd-hhnnss', Now) + '.txt');
  Trace('report saved');
end;

function RectText(const R: TRect): string;
begin
  Result := Format('%d,%d %dx%d', [R.Left, R.Top, R.Right - R.Left, R.Bottom - R.Top]);
end;

procedure TZSynEditEditorForm.WriteLayoutReport;
var
  info: TStringList;
  i: Integer;
  at: Integer;
begin
  { Layout evidence next to the picture: coordinates are what a reviewer cannot
    read off a screenshot, and a collapsed editor shows up here first. }
  info := TStringList.Create;
  try
    info.Add(Format('client=%d x %d', [ClientWidth, ClientHeight]));
    info.Add(Format('top=%d editor=%s gutter=%s right=%d bottom=%d',
      [PanelTop.Height, RectText(RichScript.BoundsRect),
       RectText(MemoGutter.BoundsRect), PanelRight.Width, PanelBottom.Height]));
    info.Add(Format('editor lines=%d first_visible=%d caret_line=%d visible=%s',
      [RichScript.Lines.Count,
       RichScript.Perform(EM_GETFIRSTVISIBLELINE, 0, 0),
       RichScript.CaretPos.Y + 1, BoolToStr(RichScript.Visible, True)]));
    info.Add(Format('gutter lines=%d breakpoints=%d',
      [MemoGutter.Lines.Count, FBreakLines.Count]));
    for i := 0 to MemoGutter.Lines.Count - 1 do
      if i < 4 then
          info.Add('  gutter[' + IntToStr(i) + ']="' + MemoGutter.Lines[i] + '"');
    info.Add(Format('symbol list items=%d query="%s"',
      [ListSymbols.Items.Count, EditQuery.Text]));
    info.Add(Format('debug memo lines=%d log memo lines=%d',
      [MemoDebug.Lines.Count, MemoLog.Lines.Count]));
    info.SaveToFile(LogDir + 'editor-delphi-layout.txt');
  finally
    info.Free;
  end;
end;

procedure TZSynEditEditorForm.CaptureWindow(const AFileName: string);
var
  bmp: TBitmap;
  dc: HDC;
begin
  { Screenshots are taken by the program itself so verification never needs a
    human at the keyboard. }
  bmp := TBitmap.Create;
  try
    bmp.Width := Width;
    bmp.Height := Height;
    dc := GetDC(0);
    try
      BitBlt(bmp.Canvas.Handle, 0, 0, Width, Height, dc, Left, Top, SRCCOPY);
    finally
      ReleaseDC(0, dc);
    end;
    bmp.SaveToFile(AFileName);
    WriteLayoutReport;
  finally
    bmp.Free;
  end;
end;

procedure TZSynEditEditorForm.ExecuteScript(const ASource: string);
var
  src: string;
begin
  { Public hook kept for the host: load and run without touching the editor
    buffer, used by automated checks that want a one-shot execution. }
  if IsRunning then
      Exit;
  ConfigureUnitPaths(FCurrentFile);
  PreloadGenericUnits(ASource);
  src := ExpandGenerics(ASource);
  if not FEngine.Load(src) then
    begin
      AppendLog('Load failed: ' + FEngine.LastError, 1);
      Exit;
    end;
  if FEngine.Run('Run') then
      AppendLog('Run completed', 0)
  else
      AppendLog('Run failed: ' + FEngine.LastError, 1);
end;

end.
