unit ZSynEditDemoMain;

{ ScriptEditor - the IDE front end of the PascalScript engine.

  Layout (built partly in code so the form file stays small):
    toolbar      open/save, run, step into/over/out, pause, stop, run to cursor
    editor       TSynEdit with Delphi-like Pascal colours, breakpoint gutter,
                 execution line highlight
    right pane   declaration search (functions, classes, prototypes) + the
                 paused-state inspector (call stack, locals, globals, fields)
    bottom pane  run log fed by Z.Status and the script's own output

  Threading: the script runs on a worker thread because a paused debugger
  blocks the interpreter thread by design (TZPSDebugger.WaitForHost). While it
  is blocked the UI can still read the frame, so the timer paints the current
  line and the inspector. Messages from the worker are queued and drained by
  the timer - no Z.Status hook is ever called off the main thread.

  Breakpoint identity: breakpoint lines are stored here, not in the debugger,
  because every Load() re-creates the interpreter and its debugger. They are
  re-applied right after Load. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls, ExtCtrls,
  Types, LCLType, SynEdit, SynEditMarks, SynHighlighterPas, SynEditTypes, SyncObjs,
  ZS.Core, ZS.PascalStrings, ZS.Status, ZS.ListEngine,
  ZS.PascalScript.Native, ZS.PascalScript.Engine, ZS.PascalScript.IntelliSense,
  ZS.PascalScript.Debugger, ZS.PascalScript.Generics,
  Z.PascalScript.ZSynEditDemoHostWrapper,
  ScriptSymbolIndex;

type
  { One execution of the current script. Kept as its own class because the
    engine must be entered from exactly one thread and the UI only polls. }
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

  TZSynEditDemoForm = class(TForm)
    BtnOpen: TButton;
    BtnSave: TButton;
    BtnRun: TButton;
    OpenDialog: TOpenDialog;
    SaveDialog: TSaveDialog;
    LblHint: TLabel;
    MemoLog: TMemo;
    PanelTop: TPanel;
    SplitterLog: TSplitter;
    SynEdit: TSynEdit;
    SynPasSyn: TSynPasSyn;
    TimerStatus: TTimer;
    BtnStepInto: TButton;
    BtnStepOver: TButton;
    BtnStepOut: TButton;
    BtnPause: TButton;
    BtnStop: TButton;
    BtnRunToCursor: TButton;
    PanelRight: TPanel;
    EditQuery: TEdit;
    ListSymbols: TListBox;
    MemoDebug: TMemo;
    LstCompletion: TListBox;
    PnlSignature: TPanel;
    LblSignature: TLabel;
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure BtnOpenClick(Sender: TObject);
    procedure BtnSaveClick(Sender: TObject);
    procedure BtnRunClick(Sender: TObject);
    procedure TimerStatusTimer(Sender: TObject);
  private
    FEngine: TZPascalScriptEngine;
    FDebugger: TZPSDebugger;
    FRunner: TScriptRunner;
    FLogLines: TPascalStringList;
    FOutQueue: TPascalStringList;
    FOutLock: TCriticalSection;
    FOldStatusThreadID: Boolean;
    FBreakLines: array of Integer;
    FSelfTest: Boolean;
    FSelfTestStage: Integer;
    FSelfTestStageAt: TDateTime;
    FSelfTestPauses: Integer;
    FSelfTestRunOK: Boolean;
    FSelfTestReport: TPascalStringList;
    FOneShot: Boolean;
    FOneShotFile: string;
    FOneShotBreakLine: Integer;
    FTempBpLine: Integer;
    FPausedShown: Boolean;
    FCurrentFile: string;

    FIndex: TScriptSymbolIndex;
    FIndexHits: TCore_ObjectList;
    FIndexDirty: Boolean;

    { IntelliSense popup state. The completion object owns the member info
      referenced by the list box items, so it lives until the popup closes. }
    FCompletion: TZPSMemberCompletion;
    FSignatureOpen: Boolean;
    FSuppressKeyUp: Boolean;
    procedure SynEditKeyDown(Sender: TObject; var Key: Word;
      Shift: TShiftState);
    procedure SynEditKeyUp(Sender: TObject; var Key: Word;
      Shift: TShiftState);
    procedure SynEditMouseDown(Sender: TObject; Button: TMouseButton;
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
    procedure RunIntelliSenseSelfTest;

    function ReadUnitText(const AUnitName, AFileName: string;
      AText: TPascalStringList): Boolean;
    function ResolveUnitName(const AUnitName: string;
      out AFileName: string): Boolean;
    procedure ConfigureUnitPaths(const AFile: string);
    procedure PreloadGenericUnits(const ASource: string);
    function MapExpandedLine(const AOriginal, AExpanded: string;
      ALine: Integer): Integer;

    procedure BuildIdeControls;
    procedure ConfigureEditorColors;
    procedure InstallStatusHook;
    procedure UninstallStatusHook;
    procedure StatusHook(Text_: SystemString; const ID: Integer);
    procedure AppendLog(const Text_: SystemString; const ID: Integer);
    procedure AppendLogBlock(const AText: string);
    procedure AppendDebug(const AText: string);
    procedure EngineOutput(const S: string);
    function StatusHost(AInstance: TObject; const AArgs: TZPSArgs): TZPSValue;
    procedure LoadDefaultScript;
    procedure RunCurrentScript;
    procedure StartDebugRun(ARunToLine: Integer);
    procedure FinishRun;
    procedure UpdateRunState;
    function IsRunning: Boolean;

    procedure HandlePause(Sender: TObject; AReason: TZPSDebugPauseReason);
    procedure ShowPausedState;
    procedure DumpStack;
    procedure DumpVariables(const ATitle: string;
      AVars: TZPSDebugVariableList);
    procedure DumpInspector;

    procedure GutterClick(Sender: TObject; X, Y, ALine: Integer;
      AMark: TSynEditMark);
    function IsBreakLine(ALine: Integer): Boolean;
    procedure ToggleBreakLine(ALine: Integer);
    function BreakLineIndex(ALine: Integer): Integer;
    procedure SpecialLineColors(Sender: TObject; Line: Integer;
      var Special: Boolean; var FG, BG: TColor);

    procedure BtnStepIntoClick(Sender: TObject);
    procedure BtnStepOverClick(Sender: TObject);
    procedure BtnStepOutClick(Sender: TObject);
    procedure BtnPauseClick(Sender: TObject);
    procedure BtnStopClick(Sender: TObject);
    procedure BtnRunToCursorClick(Sender: TObject);
    procedure EditQueryChange(Sender: TObject);
    procedure ListSymbolsDblClick(Sender: TObject);
    procedure SelfTestTick;
    procedure WriteSelfTestReport;
    procedure RefreshSymbolList;
    procedure SymbolIndexChanged(Sender: TObject);
    procedure JumpToCaretLineSet(ALine: Integer);
  public
    procedure ExecuteScript(const ASource: SystemString);
    { Called by the worker thread: records the result and asks the timer to
      finish. Touches no VCL control. }
    procedure NoteRunFinished(ASucceeded: Boolean; AElapsedMs: Int64);
  end;

var
  ZSynEditDemoForm: TZSynEditDemoForm;

implementation

{$R *.lfm}

const
  CMaxLogLines = 4000;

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
  FSucceeded := TZSynEditDemoForm(FForm).FEngine.Run('Run');
  FElapsedMs := Round((Now - started) * 86400000);
  TZSynEditDemoForm(FForm).NoteRunFinished(FSucceeded, FElapsedMs);
end;

procedure TZSynEditDemoForm.BuildIdeControls;
begin
  { All IDE controls are streamed from ZSynEditDemoMain.lfm. Only event
    handlers and alignment hooks are attached here. }
  { TSynEdit 在句柄尚未创建时设置 Align/Gutter 会抛 OS Code 6；先建句柄再布局。 }
  SynEdit.HandleNeeded;
  SynEdit.Align := alClient;
  SplitterLog.Visible := False;
  MemoLog.Align := alBottom;
  MemoLog.Height := 190;
  BtnStepInto.OnClick := @BtnStepIntoClick;
  BtnStepOver.OnClick := @BtnStepOverClick;
  BtnStepOut.OnClick := @BtnStepOutClick;
  BtnPause.OnClick := @BtnPauseClick;
  BtnStop.OnClick := @BtnStopClick;
  BtnRunToCursor.OnClick := @BtnRunToCursorClick;
  EditQuery.OnChange := @EditQueryChange;
  ListSymbols.OnDblClick := @ListSymbolsDblClick;
  SynEdit.OnGutterClick := @GutterClick;
  SynEdit.OnSpecialLineColors := @SpecialLineColors;
  SynEdit.OnKeyDown := @SynEditKeyDown;
  SynEdit.OnKeyUp := @SynEditKeyUp;
  SynEdit.OnMouseDown := @SynEditMouseDown;
  LstCompletion.OnMouseDown := @LstCompletionMouseDown;
  LstCompletion.OnDblClick := @LstCompletionDblClick;
  SynEdit.Gutter.Visible := True;
end;

procedure TZSynEditDemoForm.ConfigureEditorColors;
begin
  { Delphi's classic Pascal palette: white background, bold navy keywords,
    green comments, blue strings, maroon numbers. Both SynEdit attribute
    objects use TFont, so setting colour/background is enough. }
  SynEdit.Color := clWhite;
  SynEdit.Font.Color := clBlack;
  SynEdit.Font.Name := 'Consolas';
  SynEdit.Font.Height := -14;

  { 当前 LCL 4.8 环境下 TSynPasSyn.Create 会抛 OS Code 6（无效句柄），
    因此高亮器不在 .lfm 中实例化；若运行环境可正常创建，则启用配色。 }
  if SynPasSyn <> nil then
    begin
      SynPasSyn.Enabled := True;
      SynPasSyn.CommentAttri.Foreground := clGreen;
      SynPasSyn.CommentAttri.Style := [fsItalic];
      SynPasSyn.KeyAttri.Foreground := clNavy;
      SynPasSyn.KeyAttri.Style := [fsBold];
      SynPasSyn.IdentifierAttri.Foreground := clBlack;
      SynPasSyn.IdentifierAttri.Style := [];
      SynPasSyn.NumberAttri.Foreground := clMaroon;
      SynPasSyn.StringAttri.Foreground := clBlue;
      SynPasSyn.SymbolAttri.Foreground := clNavy;
      SynPasSyn.AsmAttri.Foreground := clOlive;
    end;
end;

procedure TZSynEditDemoForm.FormCreate(Sender: TObject);
begin
  FLogLines := TPascalStringList.Create;
  FOutQueue := TPascalStringList.Create;
  FOutLock := TCriticalSection.Create;
  FRunner := nil;
  FDebugger := nil;
  FPausedShown := False;
  FTempBpLine := 0;
  SetLength(FBreakLines, 0);

  FIndex := TScriptSymbolIndex.Create;
  { Borrowed view of the index: must not free the symbols it points at. }
  FIndexHits := TCore_ObjectList.Create(False);
  FIndexDirty := True;

  { --selftest drives the debugger without a human: break, step over twice,
    continue, dump the inspector to tst\log and close. --run <script> only
    loads the file and runs it once; it is the headless check for long demos. }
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
  FSelfTestStage := 0;
  FSelfTestStageAt := Now;
  FSelfTestPauses := 0;
  FSelfTestRunOK := False;
  FSelfTestReport := TPascalStringList.Create;

  FOldStatusThreadID := StatusThreadID;
  StatusThreadID := False;
  InstallStatusHook;

  FEngine := TZPascalScriptEngine.Create;
  FEngine.StrictUnitResolution := True;
  FEngine.OnReadUnitText := @ReadUnitText;
  FEngine.RegisterHostModule(@RegisterGeneratedHost);
  FEngine.OnOutput := @EngineOutput;
  FEngine.RegisterFunction('Status', [zvString], zvVoid, @StatusHost);

  BuildIdeControls;
  ConfigureEditorColors;
  LoadDefaultScript;
  if FOneShotFile <> '' then
    begin
      FCurrentFile := FOneShotFile;
      SynEdit.Lines.LoadFromFile(FOneShotFile);
      DoStatus('Loaded for headless run: ' + FOneShotFile);
    end;
  SynEdit.OnChange := @SymbolIndexChanged;

  TimerStatus.Enabled := True;
  DoStatus('ScriptEditor ready');
  DoStatus('F9 runs on a worker thread; breakpoints pause it for inspection.');
  UpdateRunState;
  RefreshSymbolList;
end;

procedure TZSynEditDemoForm.FormDestroy(Sender: TObject);
begin
  if TimerStatus <> nil then
      TimerStatus.Enabled := False;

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
  FDebugger := nil;
  DisposeObject(FEngine);
  FEngine := nil;
  DisposeObject(FIndexHits);
  DisposeObject(FIndex);
  DisposeObject(FLogLines);
  DisposeObject(FOutQueue);
  DisposeObject(FSelfTestReport);
  if FOutLock <> nil then
      FreeAndNil(FOutLock);
end;

procedure TZSynEditDemoForm.InstallStatusHook;
begin
  AddDoStatusHookM(Self, @StatusHook);
end;

procedure TZSynEditDemoForm.UninstallStatusHook;
begin
  DeleteDoStatusHook(Self);
end;

procedure TZSynEditDemoForm.StatusHook(Text_: SystemString; const ID: Integer);
begin
  { May be called from the worker thread (engine status) or from the main
    thread. Everything goes through the locked queue. }
  AppendLog(Text_, ID);
end;

procedure TZSynEditDemoForm.AppendLog(const Text_: SystemString;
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

procedure TZSynEditDemoForm.AppendLogBlock(const AText: string);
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
      begin
        if block[i] = '' then
            Continue;
        AppendLog(block[i], 0);
      end;
  finally
    DisposeObject(block);
  end;
end;

procedure TZSynEditDemoForm.AppendDebug(const AText: string);
begin
  { During --selftest the inspector text goes into the report instead of the
    memo, because the dump runs on the worker thread at the pause point. }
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

procedure TZSynEditDemoForm.EngineOutput(const S: string);
begin
  AppendLog(S, 0);
end;

function TZSynEditDemoForm.StatusHost(AInstance: TObject;
  const AArgs: TZPSArgs): TZPSValue;
begin
  AppendLog(ZPSArgStr(AArgs, 0), 0);
  Result := ZPSVoid;
end;

procedure TZSynEditDemoForm.LoadDefaultScript;
var
  script: TPascalStringList;
begin
  script := TPascalStringList.Create;
  try
    script.Add('unit ZSynEditDemoScript;');
    script.Add('');
    script.Add('interface');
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
    script.Add('  Result := AValue + 1;');
    script.Add('end;');
    script.Add('');
    script.Add('procedure TCounter.Bump(ADelta: Integer);');
    script.Add('begin');
    script.Add('  Value := Value + ADelta;');
    script.Add('end;');
    script.Add('');
    script.Add('procedure Run;');
    script.Add('var');
    script.Add('  C: TCounter;');
    script.Add('  I: Integer;');
    script.Add('begin');
    script.Add('  Status(''ScriptEditor demo started'');');
    script.Add('  Total := 0;');
    script.Add('  for I := 1 to 3 do');
    script.Add('  begin');
    script.Add('    Total := Total + AddOne(I);');
    script.Add('    Status(''Total='' + IntToStr(Total));');
    script.Add('  end;');
    script.Add('');
    script.Add('  C := TCounter.Create;');
    script.Add('  C.Value := 10;');
    script.Add('  C.Bump(5);');
    script.Add('  Status(''C.Value='' + IntToStr(C.Value));');
    script.Add('');
    script.Add('  H := TDemoHost.Create(5);');
    script.Add('  Status(''H.Value='' + IntToStr(H.Value));');
    script.Add('  Status(''H.Describe='' + H.Describe);');
    script.Add('  H.Free;');
    script.Add('  C.Free;');
    script.Add('');
    script.Add('  Status(''ScriptEditor demo finished'');');
    script.Add('end;');
    script.Add('');
    script.Add('end.');
    script.AssignTo(SynEdit.Lines);
  finally
    DisposeObject(script);
  end;
end;

procedure TZSynEditDemoForm.BtnOpenClick(Sender: TObject);
begin
  if OpenDialog.Execute then
    begin
      SynEdit.Lines.LoadFromFile(OpenDialog.FileName);
      FCurrentFile := OpenDialog.FileName;
      ConfigureUnitPaths(FCurrentFile);
      DoStatus('Opened ' + FCurrentFile);
    end;
end;

procedure TZSynEditDemoForm.BtnSaveClick(Sender: TObject);
begin
  if SaveDialog.Execute then
    begin
      SynEdit.Lines.SaveToFile(SaveDialog.FileName);
      FCurrentFile := SaveDialog.FileName;
      ConfigureUnitPaths(FCurrentFile);
      DoStatus('Saved ' + FCurrentFile);
    end;
end;

function TZSynEditDemoForm.IsRunning: Boolean;
begin
  Result := FRunner <> nil;
end;

procedure TZSynEditDemoForm.UpdateRunState;
begin
  BtnRun.Enabled := not IsRunning;
  BtnRunToCursor.Enabled := not IsRunning;
  BtnPause.Enabled := IsRunning and (FDebugger <> nil) and
    (not FDebugger.Paused);
  BtnStop.Enabled := IsRunning;
  BtnStepInto.Enabled := IsRunning and (FDebugger <> nil) and FDebugger.Paused;
  BtnStepOver.Enabled := BtnStepInto.Enabled;
  BtnStepOut.Enabled := BtnStepInto.Enabled;
  if IsRunning then
      SynEdit.ReadOnly := True
  else
      SynEdit.ReadOnly := False;
end;

procedure TZSynEditDemoForm.RunCurrentScript;
begin
  StartDebugRun(-1);
end;

procedure TZSynEditDemoForm.BtnRunClick(Sender: TObject);
begin
  RunCurrentScript;
end;

procedure TZSynEditDemoForm.BtnRunToCursorClick(Sender: TObject);
begin
  { A "run to caret" that would never stop if the caret sits on a line the
    program does not reach is worse than no feature, so it is implemented as a
    temporary breakpoint that is removed when it is hit. }
  StartDebugRun(SynEdit.CaretY);
end;

function TZSynEditDemoForm.ResolveUnitName(const AUnitName: string;
  out AFileName: string): Boolean;
begin
  Result := FEngine.ResolveUnitFile(AUnitName, AFileName);
end;

procedure TZSynEditDemoForm.ConfigureUnitPaths(const AFile: string);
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

function TZSynEditDemoForm.ReadUnitText(const AUnitName, AFileName: string;
  AText: TPascalStringList): Boolean;
begin
  Result := False;
  if not FileExists(AFileName) then
      Exit;
  try
    AText.LoadFromFile(AFileName);
    { Generic units must be expanded exactly like the CLI loader does, otherwise
      the parser sees TBox<T> and friends in the interface section. }
    AText.Text := ExpandGenerics(AText.Text);
    Result := True;
  except
    Result := False;
  end;
end;

procedure TZSynEditDemoForm.PreloadGenericUnits(const ASource: string);
begin
  GenericsReset;
  PreloadGenericRoutines(ASource, @ResolveUnitName);
end;

function TZSynEditDemoForm.MapExpandedLine(const AOriginal,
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
          { Prefer the closest following copy; generic concrete clones often
            repeat the same statement earlier than the original body. }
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

procedure TZSynEditDemoForm.StartDebugRun(ARunToLine: Integer);
var
  src, expandedSrc: string;
  i, mapped: Integer;
begin
  if IsRunning then
      Exit;
  src := SynEdit.Lines.Text;
  DoStatus('--- Run requested ---');

  ConfigureUnitPaths(FCurrentFile);
  PreloadGenericUnits(src);
  expandedSrc := ExpandGenerics(src);

  if not FEngine.Load(expandedSrc) then
    begin
      AppendLog('Load failed: ' + FEngine.LastError, 1);
      if FOneShot then
        begin
          FSelfTestReport.Add('load failed: ' + FEngine.LastError);
          FSelfTestStage := 2;
          WriteSelfTestReport;
          Close;
        end;
      Exit;
    end;

  { Load rebuilt the interpreter, so the old debugger is gone and every
    breakpoint has to be re-armed on the new one. }
  FDebugger := FEngine.Debugger;
  FDebugger.WaitForHost := True;
  FDebugger.WaitTimeoutMs := 0;
  FDebugger.OnPause := @HandlePause;
  { Generic expansion inserts concrete declarations, so editor line numbers no
    longer match the parsed source. Map every breakpoint back to its statement
    text before arming it. }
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

  FRunner := TScriptRunner.Create(Self);
  FRunner.Start;
  UpdateRunState;
  DoStatus('Script started on a worker thread');
  if ARunToLine > 0 then
      AppendLog(Format('Temporary breakpoint at line %d', [ARunToLine]), 0);
end;

procedure TZSynEditDemoForm.NoteRunFinished(ASucceeded: Boolean;
  AElapsedMs: Int64);
begin
  { Called from the worker thread: only stores fields, the timer does the UI. }
  FSelfTestRunOK := ASucceeded;
  if ASucceeded then
      AppendLog(Format('Run completed in %d ms', [AElapsedMs]), 0)
  else
      AppendLog('Run failed: ' + FEngine.LastError, 1);
end;

procedure TZSynEditDemoForm.FinishRun;
begin
  if FRunner = nil then
      Exit;
  FRunner.WaitFor;
  FreeAndNil(FRunner);
  { The debugger belongs to the engine; drop our reference so UpdateRunState
    does not read a stale state, but do not free it - Load/Free owns it. }
  if (FDebugger <> nil) and (not FDebugger.Paused) then
      FDebugger.ClearFinished;
  FPausedShown := False;
  UpdateRunState;
  SynEdit.Invalidate;
end;

procedure TZSynEditDemoForm.HandlePause(Sender: TObject;
  AReason: TZPSDebugPauseReason);
begin
  { Runs on the worker thread, inside the pause. In interactive mode it only
    records; the timer paints the UI. In selftest mode the step actions are
    issued right here, which is race-free: the debugger is paused inside
    this call, so StepOver/Continue always take effect. }
  if not FSelfTest then
      Exit;
  Inc(FSelfTestPauses);
  AppendDebug(Format('=== selftest pause #%d reason=%d line=%d ===',
    [FSelfTestPauses, Ord(AReason), FDebugger.CurrentLine]));
  DumpInspector;
  if FSelfTestPauses = 1 then
      FDebugger.StepOver
  else
  if FSelfTestPauses >= 2 then
      FDebugger.Continue; 
end;

procedure TZSynEditDemoForm.ShowPausedState;
var
  line: Integer;
begin
  if FDebugger = nil then
      Exit;
  line := FDebugger.CurrentLine;
  if line > 0 then
    begin
      SynEdit.CaretY := line;
      SynEdit.CaretX := FDebugger.CurrentPos;
      JumpToCaretLineSet(line);
    end;
  MemoDebug.Lines.Add(Format('=== paused at line %d (reason %d) ===',
    [line, Ord(FDebugger.PauseReason)]));
  { The "run to caret" breakpoint has done its job once it is reached; leaving
    it armed would stop every later run at the same place. }
  if (FTempBpLine > 0) and (FTempBpLine = line) then
    begin
      FDebugger.RemoveBreakpointLine(FTempBpLine);
      FTempBpLine := 0;
    end;
  DumpInspector;
  SynEdit.Invalidate;
  UpdateRunState;
  DoStatus(Format('Paused at line %d', [line]));
end;

procedure TZSynEditDemoForm.DumpInspector;
begin
  DumpStack;
  DumpVariables('locals', FDebugger.GetLocals);
  DumpVariables('globals', FDebugger.GetGlobals);
  DumpVariables('fields', FDebugger.GetFields);
end;

procedure TZSynEditDemoForm.DumpStack;
var
  frames: TZPSDebugFrameInfoList;
  i: Integer;
  f: TZPSDebugFrameInfo;
  frameUnit, frameMethod, selfText: string;
begin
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
        { TPascalString is a record, not a string variant, so it cannot go
          straight into Format's array of const. }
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

procedure TZSynEditDemoForm.DumpVariables(const ATitle: string;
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

procedure TZSynEditDemoForm.BtnStepIntoClick(Sender: TObject);
begin
  if (FDebugger <> nil) and FDebugger.Paused then
    begin
      FPausedShown := False;
      MemoDebug.Lines.Add('--- step into ---');
      FDebugger.StepInto;
      UpdateRunState;
    end;
end;

procedure TZSynEditDemoForm.BtnStepOverClick(Sender: TObject);
begin
  if (FDebugger <> nil) and FDebugger.Paused then
    begin
      FPausedShown := False;
      MemoDebug.Lines.Add('--- step over ---');
      FDebugger.StepOver;
      UpdateRunState;
    end;
end;

procedure TZSynEditDemoForm.BtnStepOutClick(Sender: TObject);
begin
  if (FDebugger <> nil) and FDebugger.Paused then
    begin
      FPausedShown := False;
      MemoDebug.Lines.Add('--- step out ---');
      FDebugger.StepOut;
      UpdateRunState;
    end;
end;

procedure TZSynEditDemoForm.BtnPauseClick(Sender: TObject);
begin
  if (FDebugger <> nil) and not FDebugger.Paused then
    begin
      FDebugger.RequestPause;
      DoStatus('Pause requested');
    end;
end;

procedure TZSynEditDemoForm.BtnStopClick(Sender: TObject);
begin
  if FDebugger = nil then
      Exit;
  FDebugger.Stop;
  DoStatus('Stop requested');
  UpdateRunState;
end;

procedure TZSynEditDemoForm.GutterClick(Sender: TObject; X, Y, ALine: Integer;
  AMark: TSynEditMark);
begin
  { SynEdit resolves the clicked line itself, so no pixel math belongs here.
    Only the marks column toggles breakpoints; the other gutter parts keep
    their default behaviour. }
  if ALine < 1 then
      Exit;
  ToggleBreakLine(ALine);
  SynEdit.Invalidate;
end;

function TZSynEditDemoForm.BreakLineIndex(ALine: Integer): Integer;
var
  i: Integer;
begin
  Result := -1;
  for i := 0 to High(FBreakLines) do
    if FBreakLines[i] = ALine then
      begin
        Result := i;
        Exit;
      end;
end;

function TZSynEditDemoForm.IsBreakLine(ALine: Integer): Boolean;
begin
  Result := BreakLineIndex(ALine) >= 0;
end;

procedure TZSynEditDemoForm.ToggleBreakLine(ALine: Integer);
var
  idx, i: Integer;
begin
  idx := BreakLineIndex(ALine);
  if idx >= 0 then
    begin
      for i := idx to High(FBreakLines) - 1 do
          FBreakLines[i] := FBreakLines[i + 1];
      SetLength(FBreakLines, Length(FBreakLines) - 1);
      AppendLog(Format('breakpoint removed at line %d', [ALine]), 0);
    end
  else
    begin
      SetLength(FBreakLines, Length(FBreakLines) + 1);
      FBreakLines[High(FBreakLines)] := ALine;
      AppendLog(Format('breakpoint set at line %d', [ALine]), 0);
    end;
  if IsRunning and (FDebugger <> nil) then
    begin
      { A breakpoint added mid-run must reach the live debugger as well. }
      if idx >= 0 then
          FDebugger.RemoveBreakpointLine(ALine)
      else
          FDebugger.AddBreakpointLine(ALine);
    end;
end;

procedure TZSynEditDemoForm.SpecialLineColors(Sender: TObject; Line: Integer;
  var Special: Boolean; var FG, BG: TColor);
begin
  Special := False;
  if IsBreakLine(Line) then
    begin
      Special := True;
      FG := clBlack;
      BG := TColor($00C0C0FF); { light red, as set by RGB(255,192,192) }
    end;
  if (FDebugger <> nil) and FDebugger.Paused and
    (FDebugger.CurrentLine = Line) then
    begin
      Special := True;
      FG := clBlack;
      BG := TColor($0080FFFF); { light yellow, the execution line }
    end;
end;

procedure TZSynEditDemoForm.SymbolIndexChanged(Sender: TObject);
begin
  { Rebuilding on every keystroke would fight the editor for the CPU; the
    search pane rebuilds lazily when it is next used. }
  FIndexDirty := True;
end;

procedure TZSynEditDemoForm.JumpToCaretLineSet(ALine: Integer);
begin
  if (ALine >= 1) and (ALine <= SynEdit.Lines.Count) then
    begin
      SynEdit.CaretY := ALine;
      SynEdit.CaretX := 1;
    end;
end;

procedure TZSynEditDemoForm.EditQueryChange(Sender: TObject);
begin
  RefreshSymbolList;
end;

procedure TZSynEditDemoForm.RefreshSymbolList;
var
  i: Integer;
  sym: TScriptSymbol;
begin
  if (FIndex = nil) or (ListSymbols = nil) then
      Exit;
  if FIndexDirty then
    begin
      FIndex.Rebuild(SynEdit.Lines.Text);
      FIndexDirty := False;
    end;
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
end;

procedure TZSynEditDemoForm.ListSymbolsDblClick(Sender: TObject);
var
  sym: TScriptSymbol;
begin
  if ListSymbols.ItemIndex < 0 then
      Exit;
  sym := TScriptSymbol(ListSymbols.Items.Objects[ListSymbols.ItemIndex]);
  if sym = nil then
      Exit;
  JumpToCaretLineSet(sym.Line);
  SynEdit.SetFocus;
  AppendDebug(Format('prototype (line %d): %s', [sym.Line, sym.Prototype]));
end;

{ -----------------------------------------------------------------------------
  IntelliSense: dot member completion and paren signature help
  ----------------------------------------------------------------------------- }

function IntelliSenseIsIdentChar(C: Char): Boolean;
begin
  Result := C in ['A'..'Z', 'a'..'z', '0'..'9', '_'];
end;

function IntelliSenseIsModifierKey(Key: Word): Boolean;
begin
  Result := Key in [16, 17, 18, 160, 161, 162, 163, 164, 165];
end;

function IntelliSenseMatchesPrefix(const AName, APrefix: string): Boolean;
begin
  Result := (APrefix = '') or
    ((Length(AName) >= Length(APrefix)) and
     SameText(Copy(AName, 1, Length(APrefix)), APrefix));
end;

function IntelliSenseKindText(AKind: TZPSMemberKind): string;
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

function IntelliSenseMemberText(AMember: TZPSMemberInfo): string;
var
  prefix, detail: string;
begin
  prefix := '[' + IntelliSenseKindText(AMember.Kind) + '] ';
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

function IntelliSenseSignatureCaption(ASig: TZPSSignatureHelp): string;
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
          Result := Result + LineEnding + lineText
      else
          Result := lineText;
      Inc(lineNo);
    end;
end;

function TZSynEditDemoForm.CaretLineColumn(out ALine,
  AColumn: Integer): Boolean;
begin
  ALine := SynEdit.CaretY;
  AColumn := SynEdit.CaretX;
  Result := (ALine >= 1) and (ALine <= SynEdit.Lines.Count) and (AColumn >= 1);
end;

function TZSynEditDemoForm.EditorCharBeforeCaret(out ACh: Char): Boolean;
var
  lineText: string;
  col: Integer;
begin
  ACh := #0;
  Result := False;
  if (SynEdit.CaretY < 1) or (SynEdit.CaretY > SynEdit.Lines.Count) then
      Exit;
  lineText := SynEdit.Lines[SynEdit.CaretY - 1];
  col := SynEdit.CaretX - 1;
  if (col >= 1) and (col <= Length(lineText)) then
    begin
      ACh := lineText[col];
      Result := True;
    end;
end;

procedure TZSynEditDemoForm.CloseMemberCompletion;
begin
  if FCompletion <> nil then
      FreeAndNil(FCompletion);
  if LstCompletion <> nil then
    begin
      LstCompletion.Items.Clear;
      LstCompletion.Visible := False;
    end;
end;

procedure TZSynEditDemoForm.CloseSignatureHelp;
begin
  FSignatureOpen := False;
  if PnlSignature <> nil then
    begin
      PnlSignature.Visible := False;
      if LblSignature <> nil then
          LblSignature.Caption := '';
    end;
end;

procedure TZSynEditDemoForm.UpdateMemberCompletionAtCaret;
var
  comp: TZPSMemberCompletion;
  member: TZPSMemberInfo;
  i, visibleRows: Integer;
  screenPt, clientPt: TPoint;
begin
  if (FEngine = nil) or (SynEdit = nil) then
    begin
      CloseMemberCompletion;
      Exit;
    end;
  comp := FEngine.GetMemberCompletion(SynEdit.Lines.Text, SynEdit.CaretY,
    SynEdit.CaretX);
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
        if IntelliSenseMatchesPrefix(member.Name, comp.Prefix) then
            LstCompletion.Items.AddObject(IntelliSenseMemberText(member),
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
  screenPt := SynEdit.ClientToScreen(Point(SynEdit.CaretXPix,
    SynEdit.CaretYPix + SynEdit.LineHeight + 2));
  clientPt := ScreenToClient(screenPt);
  if clientPt.X + LstCompletion.Width > ClientWidth then
      clientPt.X := ClientWidth - LstCompletion.Width - 4;
  if clientPt.X < 0 then
      clientPt.X := 0;
  if clientPt.Y + LstCompletion.Height > ClientHeight then
      clientPt.Y := clientPt.Y - SynEdit.LineHeight - LstCompletion.Height - 4;
  if clientPt.Y < 0 then
      clientPt.Y := 0;
  LstCompletion.Left := clientPt.X;
  LstCompletion.Top := clientPt.Y;
  LstCompletion.Visible := True;
  LstCompletion.BringToFront;
end;

procedure TZSynEditDemoForm.UpdateSignatureAtCaret;
var
  sig: TZPSSignatureHelp;
  captionText: string;
  lineCount, i, popupWidth, popupHeight: Integer;
  screenPt, clientPt: TPoint;
begin
  if (FEngine = nil) or (SynEdit = nil) then
    begin
      CloseSignatureHelp;
      Exit;
    end;
  sig := FEngine.GetSignatureHelp(SynEdit.Lines.Text, SynEdit.CaretY,
    SynEdit.CaretX);
  try
    if (sig = nil) or (sig.Signatures.Count = 0) then
      begin
        CloseSignatureHelp;
        Exit;
      end;
    captionText := IntelliSenseSignatureCaption(sig);
    lineCount := 1;
    for i := 1 to Length(captionText) do
      if captionText[i] = #10 then
          Inc(lineCount);
    popupWidth := 640;
    popupHeight := lineCount * 18 + 12;
    if popupHeight < 34 then
        popupHeight := 34;
    LblSignature.Caption := captionText;
    LblSignature.Left := 6;
    LblSignature.Top := 6;
    LblSignature.Width := popupWidth - 12;
    LblSignature.Height := popupHeight - 12;
    LblSignature.WordWrap := False;
    PnlSignature.Width := popupWidth;
    PnlSignature.Height := popupHeight;
    PnlSignature.ClientWidth := popupWidth;
    PnlSignature.ClientHeight := popupHeight;
    screenPt := SynEdit.ClientToScreen(Point(SynEdit.CaretXPix,
      SynEdit.CaretYPix + SynEdit.LineHeight + 2));
    clientPt := ScreenToClient(screenPt);
    if clientPt.X + popupWidth > ClientWidth then
        clientPt.X := ClientWidth - popupWidth - 4;
    if clientPt.X < 0 then
        clientPt.X := 0;
    if clientPt.Y + popupHeight > ClientHeight then
        clientPt.Y := clientPt.Y - SynEdit.LineHeight - popupHeight - 4;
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

procedure TZSynEditDemoForm.MoveCompletionSelection(ADelta: Integer);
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

procedure TZSynEditDemoForm.AcceptCompletion;
var
  member: TZPSMemberInfo;
  prefixLen: Integer;
begin
  if (FCompletion = nil) or (LstCompletion = nil) or
    (LstCompletion.ItemIndex < 0) then
      Exit;
  member := TZPSMemberInfo(LstCompletion.Items.Objects[
    LstCompletion.ItemIndex]);
  if member = nil then
      Exit;
  prefixLen := Length(FCompletion.Prefix);
  if prefixLen > 0 then
    begin
      SynEdit.BlockBegin := Point(SynEdit.CaretX - prefixLen,
        SynEdit.CaretY);
      SynEdit.BlockEnd := Point(SynEdit.CaretX, SynEdit.CaretY);
    end;
  SynEdit.SelText := member.Name;
  CloseMemberCompletion;
  SynEdit.SetFocus;
end;

procedure TZSynEditDemoForm.LstCompletionMouseDown(Sender: TObject;
  Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  idx: Integer;
begin
  if Button <> mbLeft then
      Exit;
  idx := LstCompletion.ItemAtPos(Point(X, Y), True);
  if idx >= 0 then
    begin
      LstCompletion.ItemIndex := idx;
      AcceptCompletion;
    end;
end;

procedure TZSynEditDemoForm.LstCompletionDblClick(Sender: TObject);
begin
  AcceptCompletion;
end;

procedure TZSynEditDemoForm.SynEditMouseDown(Sender: TObject;
  Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  CloseMemberCompletion;
  CloseSignatureHelp;
end;

procedure TZSynEditDemoForm.SynEditKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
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

procedure TZSynEditDemoForm.SynEditKeyUp(Sender: TObject; var Key: Word;
  Shift: TShiftState);
var
  ch: Char;
  hasCh: Boolean;
begin
  if FSuppressKeyUp then
    begin
      FSuppressKeyUp := False;
      Exit;
    end;
  if IntelliSenseIsModifierKey(Key) then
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
        (hasCh and IntelliSenseIsIdentChar(ch)) then
          UpdateMemberCompletionAtCaret
      else
          CloseMemberCompletion;
      Exit;
    end;
  if FSignatureOpen then
      UpdateSignatureAtCaret;
end;

procedure TZSynEditDemoForm.RunIntelliSenseSelfTest;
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
  oldX, oldY, i, addIndex, memberCount: Integer;
  hasAdd, accepted, sigOK, sigParam2: Boolean;
  member: TZPSMemberInfo;
begin
  if (FSelfTestReport = nil) or (FEngine = nil) then
      Exit;
  oldText := SynEdit.Lines.Text;
  oldX := SynEdit.CaretX;
  oldY := SynEdit.CaretY;
  try
    SynEdit.Lines.Text := Sample;
    SynEdit.CaretY := 15;
    SynEdit.CaretX := 5; { caret right after "  C." }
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
        accepted := Trim(SynEdit.Lines[14]) = 'C.Add';
      end
    else
        CloseMemberCompletion;
    SynEdit.Lines[14] := '  C.Add(';
    SynEdit.CaretY := 15;
    SynEdit.CaretX := Length('  C.Add(') + 1;
    UpdateSignatureAtCaret;
    sigOK := PnlSignature.Visible and
      (Pos('Add', LblSignature.Caption) > 0);
    SynEdit.Lines[14] := '  C.Add(1, ';
    SynEdit.CaretY := 15;
    SynEdit.CaretX := Length('  C.Add(1, ') + 1;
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
    SynEdit.Lines.Text := oldText;
    SynEdit.CaretY := oldY;
    SynEdit.CaretX := oldX;
    FIndexDirty := True;
  end;
end;

procedure TZSynEditDemoForm.TimerStatusTimer(Sender: TObject);
var
  drained: TPascalStringList;
begin
  CheckDoStatus();

  { Drain the worker queue on the main thread. The copy happens under the
    lock; the memo update happens outside it so a slow repaint never blocks the
    worker. }
  if FOutQueue <> nil then
    begin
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
      if drained <> nil then
        begin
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
          FLogLines.AssignTo(MemoLog.Lines);
          MemoLog.SelStart := Length(MemoLog.Text);
        end;
    end;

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

procedure TZSynEditDemoForm.SelfTestTick;
var
  i, bpLine: Integer;
begin
  case FSelfTestStage of
    0:
      begin
        if FOneShot then
          begin
            if FOneShotFile = '' then
              begin
                FSelfTestReport.Add('run: missing script file');
                FSelfTestStage := 2;
                WriteSelfTestReport;
                Exit;
              end;
            FSelfTestStage := 1;
            FSelfTestStageAt := Now;
            StartDebugRun(FOneShotBreakLine);
            Exit;
          end;
        bpLine := 0;
        for i := 0 to SynEdit.Lines.Count - 1 do
          if Pos('Total := Total + AddOne', SynEdit.Lines[i]) > 0 then
            begin
              bpLine := i + 1;
              Break;
            end;
        if bpLine = 0 then
          begin
            FSelfTestReport.Add('selftest: breakpoint line not found');
            FSelfTestStage := 2;
            WriteSelfTestReport;
            Exit;
          end;
        ToggleBreakLine(bpLine);
        FSelfTestStage := 1;
        FSelfTestStageAt := Now;
        StartDebugRun(-1);
      end;
    1:
      begin
        if (Now - FSelfTestStageAt) * 86400 > 120 then
          begin
            { A run that never finishes means the pause/resume handshake broke;
              report it instead of hanging the harness. }
            FSelfTestReport.Add(Format('watchdog: still running after %.1f s, ' +
              'pauses=%d', [(Now - FSelfTestStageAt) * 86400, FSelfTestPauses]));
            if FDebugger <> nil then
                FDebugger.Stop;
            FSelfTestStage := 2;
            WriteSelfTestReport;
            Exit;
          end;
        if not IsRunning then
          begin
            FSelfTestStage := 2;
            WriteSelfTestReport;
          end;
      end;
  end;
end;
procedure TZSynEditDemoForm.WriteSelfTestReport;
var
  report, dir: string;
  i: Integer;
  sym: TScriptSymbol;
  symFound: TCore_ObjectList;
begin
  { The executable lives in tst\bin, so its sibling tst\log holds the report. }
  dir := IncludeTrailingPathDelimiter(ExtractFileDir(ExtractFileDir(
    ExcludeTrailingPathDelimiter(ExpandFileName(ParamStr(0)))))) + 'log';
  ForceDirectories(dir);
  report := dir + PathDelim + 'editor-selftest-' +
    FormatDateTime('yyyymmdd-hhnnss', Now) + '.txt';

  FSelfTestReport.Add('scripteditor selftest');
  FSelfTestReport.Add(Format('args=%d arg1=%s', [ParamCount, ParamStr(1)]));
  if FOneShot then
      FSelfTestReport.Add(Format('mode=run file=%s bp=%d',
        [FOneShotFile, FOneShotBreakLine]));
  FSelfTestReport.Add('breakpoints=' + IntToStr(Length(FBreakLines)));
  FSelfTestReport.Add('run_succeeded=' + BoolToStr(FSelfTestRunOK, True));
  FSelfTestReport.Add('symbols=' + IntToStr(FIndex.Count));
  FSelfTestReport.Add(Format('editor lines=%d top=%d caretY=%d vis=%s l=%d t=%d w=%d h=%d',
    [SynEdit.Lines.Count, SynEdit.TopLine, SynEdit.CaretY,
     BoolToStr(SynEdit.Visible, True), SynEdit.Left, SynEdit.Top,
     SynEdit.Width, SynEdit.Height]));

  { Exercise the symbol search exactly as the UI does. }
  symFound := TCore_ObjectList.Create(False);
  try
    FIndex.Find('TCounter', symFound);
    FSelfTestReport.Add('search "TCounter" hits=' + IntToStr(symFound.Count));
    for i := 0 to symFound.Count - 1 do
      begin
        sym := symFound[i] as TScriptSymbol;
        FSelfTestReport.Add(Format('  [%d] %s %s', [sym.Line,
          ScriptSymbolKindName(sym.Kind), sym.FullName]));
      end;
  finally
    DisposeObject(symFound);
  end;

  try
    RunIntelliSenseSelfTest;
  except
    on E: Exception do
      FSelfTestReport.Add('intellisense_error=' + E.ClassName + ': ' +
        E.Message);
  end;

  FSelfTestReport.AddStrings(MemoDebug.Lines);
  { The worker may have queued its last lines after the timer drained the
    queue; pull them in before writing so a one-shot report is complete. }
  if (FOutQueue <> nil) and (FOutLock <> nil) then
    begin
      FOutLock.Acquire;
      try
        while FOutQueue.Count > 0 do
          begin
            FLogLines.Add(FOutQueue[0]);
            FOutQueue.Delete(0);
          end;
      finally
        FOutLock.Release;
      end;
    end;
  if FLogLines <> nil then
      FSelfTestReport.AddStrings(FLogLines);
  FSelfTestReport.SaveToFile(report);
  AppendLog('selftest report: ' + report, 0);
  TimerStatus.Enabled := False;
  Close;
end;

procedure TZSynEditDemoForm.ExecuteScript(const ASource: SystemString);
begin
  SynEdit.Lines.Text := ASource;
  StartDebugRun(-1);
end;


initialization
  RegisterClasses([TEdit, TListBox, TMemo]);

end.
