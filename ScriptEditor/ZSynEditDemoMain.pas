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
  ZS.PascalScript.Native, ZS.PascalScript.Engine, ZS.PascalScript.Debugger,
  ZS.PascalScript.Generics,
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
    FIndex: TScriptSymbolIndex;
    FIndexHits: TCore_ObjectList;
    FIndexDirty: Boolean;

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
  { Toolbar: the transport buttons live next to Run so a paused session can be
    driven without menus. }
  BtnStepInto := TButton.Create(Self);
  BtnStepInto.Parent := PanelTop;
  BtnStepInto.Left := 272;
  BtnStepInto.Top := 8;
  BtnStepInto.Width := 88;
  BtnStepInto.Height := 28;
  BtnStepInto.Caption := 'Step Into';
  BtnStepInto.Enabled := False;
  BtnStepInto.OnClick := @BtnStepIntoClick;
  BtnStepInto.Hint := 'F7';

  BtnStepOver := TButton.Create(Self);
  BtnStepOver.Parent := PanelTop;
  BtnStepOver.Left := 366;
  BtnStepOver.Top := 8;
  BtnStepOver.Width := 88;
  BtnStepOver.Height := 28;
  BtnStepOver.Caption := 'Step Over';
  BtnStepOver.Enabled := False;
  BtnStepOver.OnClick := @BtnStepOverClick;
  BtnStepOver.Hint := 'F8';

  BtnStepOut := TButton.Create(Self);
  BtnStepOut.Parent := PanelTop;
  BtnStepOut.Left := 460;
  BtnStepOut.Top := 8;
  BtnStepOut.Width := 88;
  BtnStepOut.Height := 28;
  BtnStepOut.Caption := 'Step Out';
  BtnStepOut.Enabled := False;
  BtnStepOut.OnClick := @BtnStepOutClick;
  BtnStepOut.Hint := 'Shift+F11';

  BtnPause := TButton.Create(Self);
  BtnPause.Parent := PanelTop;
  BtnPause.Left := 554;
  BtnPause.Top := 8;
  BtnPause.Width := 70;
  BtnPause.Height := 28;
  BtnPause.Caption := 'Pause';
  BtnPause.Enabled := False;
  BtnPause.OnClick := @BtnPauseClick;

  BtnStop := TButton.Create(Self);
  BtnStop.Parent := PanelTop;
  BtnStop.Left := 630;
  BtnStop.Top := 8;
  BtnStop.Width := 70;
  BtnStop.Height := 28;
  BtnStop.Caption := 'Stop';
  BtnStop.Enabled := False;
  BtnStop.OnClick := @BtnStopClick;

  BtnRunToCursor := TButton.Create(Self);
  BtnRunToCursor.Parent := PanelTop;
  BtnRunToCursor.Left := 706;
  BtnRunToCursor.Top := 8;
  BtnRunToCursor.Width := 110;
  BtnRunToCursor.Height := 28;
  BtnRunToCursor.Caption := 'Run To Caret';
  BtnRunToCursor.Enabled := False;
  BtnRunToCursor.OnClick := @BtnRunToCursorClick;

  LblHint.Left := 830;
  LblHint.Width := 240;
  LblHint.Caption := 'F9 run, F7 step into, F8 step over, click the gutter for a breakpoint';

  { Right pane: declaration search on top, inspector at the bottom. }
  PanelRight := TPanel.Create(Self);
  PanelRight.Parent := Self;
  PanelRight.Align := alRight;
  PanelRight.Width := 340;
  PanelRight.BevelOuter := bvNone;
  PanelRight.Caption := '';

  EditQuery := TEdit.Create(Self);
  EditQuery.Parent := PanelRight;
  EditQuery.Left := 6;
  EditQuery.Top := 6;
  EditQuery.Width := 328;
  EditQuery.Height := 25;
  EditQuery.Anchors := [akLeft, akTop, akRight];
  EditQuery.TextHint := 'Find function / class / prototype';
  EditQuery.OnChange := @EditQueryChange;

  ListSymbols := TListBox.Create(Self);
  ListSymbols.Parent := PanelRight;
  ListSymbols.Left := 6;
  ListSymbols.Top := 36;
  ListSymbols.Width := 328;
  ListSymbols.Height := 300;
  ListSymbols.Anchors := [akLeft, akTop, akRight, akBottom];
  ListSymbols.ItemHeight := 18;
  ListSymbols.OnDblClick := @ListSymbolsDblClick;

  MemoDebug := TMemo.Create(Self);
  MemoDebug.Parent := PanelRight;
  MemoDebug.Left := 0;
  MemoDebug.Align := alBottom;
  MemoDebug.Height := 280;
  MemoDebug.ReadOnly := True;
  MemoDebug.ScrollBars := ssBoth;
  MemoDebug.WordWrap := False;
  MemoDebug.Font.Name := 'Consolas';
  MemoDebug.Font.Height := -12;

  SynEdit.Align := alClient;
  SynEdit.OnGutterClick := @GutterClick;
  SynEdit.OnSpecialLineColors := @SpecialLineColors;
  SynEdit.Gutter.Visible := True;
  { Both MemoLog and its splitter are alBottom in the .lfm, but re-aligning
    them from code reorders the bottom stack and can shrink the memo to one
    line. Keep the splitter hidden and give the memo an explicit height: the
    layout is then fully determined by the two numbers below. }
  SplitterLog.Visible := False;
  MemoLog.Align := alBottom;
  MemoLog.Height := 190;
end;

procedure TZSynEditDemoForm.ConfigureEditorColors;
begin
  { Delphi's classic Pascal palette: white background, bold navy keywords,
    green comments, blue strings, maroon numbers. Both SynEdit attribute
    objects use TFont, so setting colour/background is enough. }
  { The .lfm ships with the highlighter disabled; colours only take effect
    once it is enabled. }
  SynPasSyn.Enabled := True;
  SynEdit.Color := clWhite;
  SynEdit.Font.Color := clBlack;
  SynEdit.Font.Name := 'Consolas';
  SynEdit.Font.Height := -14;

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

end.
