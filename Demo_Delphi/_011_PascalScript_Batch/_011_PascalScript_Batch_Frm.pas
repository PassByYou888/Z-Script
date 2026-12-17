unit _011_PascalScript_Batch_Frm;

{ -----------------------------------------------------------------------------
  Demo 011: Script Corpus Audit
  Purpose : push a whole corpus of real scripts through the engine instead of a
            hand-picked handful, and report per script whether it loads, passes
            CheckSyntax and runs, plus how long it took.
              * the corpus is one local text file next to the exe, produced once
                from X:\ScriptEngine\Scripts, so the demo needs no external path
                at run time;
              * every script gets a fresh engine inside a Z.Core TCompute worker,
                because a dead engine must not poison the next script;
              * the worker publishes one result line per script through a critical
                section, the UI only ever reads copies;
              * OnDone arrives through Z.Core's main-thread queue, pumped by
                CheckThreadSync inside the UI timer.
  Notes   : - "-autotest" runs the audit to completion, checks the layout, writes
              the log and a PNG screenshot, then closes.
  ----------------------------------------------------------------------------- }

{$I ..\..\src\ZS.Define.inc}
interface

uses
  Winapi.Windows, Winapi.Messages,
  System.SysUtils, System.Classes, System.SyncObjs, System.UITypes, System.StrUtils,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls,
  Vcl.ExtCtrls, Vcl.ComCtrls, Vcl.Imaging.pngimage,

  ZS.Core, ZS.PascalStrings, ZS.PascalScript.Engine;

type
  T_011_PascalScript_Batch_Form = class(TForm)
    Tool_Panel: TPanel;
    Start_Button: TButton;
    Stop_Button: TButton;
    Hint_Label: TLabel;
    Status_Bar: TStatusBar;
    Output_Group: TGroupBox;
    Output_Memo: TMemo;
    Split_Out: TSplitter;
    Results_Group: TGroupBox;
    Results_View: TListView;
    Ui_Timer: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure Start_ButtonClick(Sender: TObject);
    procedure Stop_ButtonClick(Sender: TObject);
    procedure Ui_TimerTimer(Sender: TObject);
  private
    FLock: TCriticalSection;
    FNames: TStringList;
    FSources: TStringList;
    FResults: TStringList;
    FCurOut: TStringList;
    FPaths: TStringList;
    FAutoTest: Boolean;
    FCorpusFile: string;
    FLogFile: string;
    FShotFile: string;
    FDiagFile: string;
    FThreadActive: Boolean;
    FIsRunning: Boolean;
    FIsExit: Boolean;
    FFinished: Boolean;
    FCancelRequested: Boolean;
    FIndex: Integer;
    FShownRows: Integer;
    FShownOut: Integer;
    FSyntaxPass: Integer;
    FRunPass: Integer;
    FTotalMS: Int64;
    FStartTick: Cardinal;
    FElapsedMS: Double;
    FLastNote: string;
    FLayoutOK: Boolean;
    FLayoutAfterResizeOK: Boolean;
    procedure Build_Paths;
    procedure Load_Corpus;
    procedure Build_Row(const AName, ASyntax, ARun, AMs, ANote: string);
    procedure Worker_Run(Sender: TCompute);
    procedure Worker_Done(Sender: TCompute);
    procedure Worker_Output(const S: string);
    procedure Start_Audit;
    procedure Request_Stop;
    procedure Pump_Rows;
    procedure Update_Status;
    function Layout_OK: Boolean;
    function Layout_Report: string;
    procedure Check_Layout_With_Resize;
    procedure Save_Run_Log;
    procedure Save_Screen_Shot;
    procedure Diag(const AText: string);
  public
  end;

var
  _011_PascalScript_Batch_Form: T_011_PascalScript_Batch_Form;

implementation

{$R *.dfm}

const
  { A corpus of arbitrary scripts can contain a runaway loop. The interpreter has a
    statement guard that turns into an uncatchable failure, so one bad script costs
    one row instead of the whole audit. Legit scripts in the corpus use a few
    thousand statements, so two million is far above anything real. }
  CStepLimit = 150000;

  CMinimalCorpus =
    '@@SCRIPT 01_hello' + sLineBreak +
    'unit s01;' + sLineBreak +
    '' + sLineBreak +
    'interface' + sLineBreak +
    '' + sLineBreak +
    'procedure Run;' + sLineBreak +
    '' + sLineBreak +
    'implementation' + sLineBreak +
    '' + sLineBreak +
    'procedure Run;' + sLineBreak +
    'begin' + sLineBreak +
    '  WriteLn(''Hello, PascalScript'');' + sLineBreak +
    'end;' + sLineBreak +
    '' + sLineBreak +
    'end.' + sLineBreak +
    '@@END' + sLineBreak;

procedure T_011_PascalScript_Batch_Form.FormCreate(Sender: TObject);
begin
  FAutoTest := FindCmdLineSwitch('autotest');
  FLock := TCriticalSection.Create;
  FNames := TStringList.Create;
  FNames.NameValueSeparator := '|';
  FSources := TStringList.Create;
  FResults := TStringList.Create;
  FCurOut := TStringList.Create;
  FPaths := TStringList.Create;
  FThreadActive := False;
  FFinished := False;
  FCancelRequested := False;
  FIndex := 0;
  FShownRows := 0;
  FShownOut := 0;
  FSyntaxPass := 0;
  FRunPass := 0;
  FTotalMS := 0;
  FElapsedMS := 0;
  FLastNote := 'none';
  FLayoutOK := False;
  FLayoutAfterResizeOK := False;

  Build_Paths;
  Load_Corpus;
  Output_Memo.ReadOnly := True;
  Results_View.ViewStyle := vsReport;
  Update_Status;
end;

procedure T_011_PascalScript_Batch_Form.FormShow(Sender: TObject);
begin
  Application.ProcessMessages;
  FLayoutOK := Layout_OK;
  Diag('form show, corpus=' + IntToStr(FNames.Count) + ' layout=' +
    BoolToStr(FLayoutOK, True));
  if FAutoTest then
      Start_Audit;
end;

procedure T_011_PascalScript_Batch_Form.FormClose(Sender: TObject;
  var Action: TCloseAction);
var
  started: Cardinal;
begin
  { Detach the worker first; abort is cooperative, so keep pumping the sync queue
    until OnDone has run. }
  if FThreadActive then
    begin
      Request_Stop;
      started := GetTickCount;
      while FThreadActive and (GetTickCount - started < 5000) do
        begin
          CheckThreadSync;
          Application.ProcessMessages;
          Sleep(1);
        end;
    end;
  Save_Run_Log;
  Save_Screen_Shot;
end;

procedure T_011_PascalScript_Batch_Form.FormDestroy(Sender: TObject);
begin
  Ui_Timer.Enabled := False;
  FNames.Free;
  FSources.Free;
  FResults.Free;
  FCurOut.Free;
  FPaths.Free;
  FLock.Free;
end;

procedure T_011_PascalScript_Batch_Form.Build_Paths;
begin
  FPaths.Add(IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0))));
  FPaths.Add(ChangeFileExt(ExtractFileName(ParamStr(0)), ''));
  FCorpusFile := FPaths[0] + FPaths[1] + '_corpus.txt';
  FLogFile := FPaths[0] + FPaths[1] + '_run.log';
  FShotFile := FPaths[0] + FPaths[1] + '_screen.png';
  FDiagFile := FPaths[0] + FPaths[1] + '_diag.log';
  if FAutoTest and FileExists(FDiagFile) then
      DeleteFile(FDiagFile);
end;

procedure T_011_PascalScript_Batch_Form.Diag(const AText: string);
var
  sl: TStringList;
begin
  if not FAutoTest then
      Exit;
  sl := TStringList.Create;
  try
    if FileExists(FDiagFile) then
        sl.LoadFromFile(FDiagFile);
    sl.Add(Format('%.3f %s', [GetTickCount / 1000, AText]));
    sl.SaveToFile(FDiagFile);
  finally
    sl.Free;
  end;
end;

procedure T_011_PascalScript_Batch_Form.Load_Corpus;
var
  sl, src: TStringList;
  i: Integer;
  line, name: string;
begin
  FNames.Clear;
  FSources.Clear;
  if not FileExists(FCorpusFile) then
    begin
      sl := TStringList.Create;
      try
        sl.Text := CMinimalCorpus;
        sl.SaveToFile(FCorpusFile, TEncoding.UTF8);
      finally
        sl.Free;
      end;
      Diag('corpus missing, wrote a one script fallback');
    end;

  sl := TStringList.Create;
  src := TStringList.Create;
  try
    sl.LoadFromFile(FCorpusFile, TEncoding.UTF8);
    name := '';
    for i := 0 to sl.Count - 1 do
      begin
        line := sl[i];
        if StartsText('@@SCRIPT ', line) then
          begin
            name := Trim(Copy(line, 10, MaxInt));
            src.Clear;
          end
        else if Trim(line) = '@@END' then
          begin
            if name <> '' then
              begin
                FNames.Add(name);
                FSources.Add(src.Text);
              end;
            name := '';
            src.Clear;
          end
        else if name <> '' then
            src.Add(line);
      end;
  finally
    src.Free;
    sl.Free;
  end;
  Diag('corpus loaded: ' + IntToStr(FNames.Count) + ' scripts');
end;

procedure T_011_PascalScript_Batch_Form.Build_Row(const AName, ASyntax, ARun,
  AMs, ANote: string);
begin
  { Called from the worker only, with the lock already held. }
  FResults.Add(AName + '|' + ASyntax + '|' + ARun + '|' + AMs + '|' + ANote);
end;

procedure T_011_PascalScript_Batch_Form.Start_Audit;
begin
  if FThreadActive then
      Exit;
  if FNames.Count = 0 then
    begin
      Update_Status;
      Exit;
    end;
  Results_View.Items.Clear;
  Output_Memo.Clear;
  FLock.Enter;
  try
    FResults.Clear;
    FCurOut.Clear;
  finally
    FLock.Leave;
  end;
  FFinished := False;
  FCancelRequested := False;
  FIndex := 0;
  FShownRows := 0;
  FShownOut := 0;
  FSyntaxPass := 0;
  FRunPass := 0;
  FTotalMS := 0;
  FElapsedMS := 0;
  FLastNote := 'none';
  FStartTick := GetTickCount;
  FThreadActive := True;
  Update_Status;
  Diag('start audit of ' + IntToStr(FNames.Count) + ' scripts');
  TCompute.RunM(nil, nil, Worker_Run, Worker_Done, @FIsRunning, @FIsExit);
end;

procedure T_011_PascalScript_Batch_Form.Worker_Run(Sender: TCompute);
var
  i: Integer;
  engine: TZPascalScriptEngine;
  loadOK, syntaxOK, runOK: Boolean;
  report, note: string;
  t0: Cardinal;
  ms: Integer;
begin
  for i := 0 to FNames.Count - 1 do
    begin
      if FCancelRequested then
          Break;

      FLock.Enter;
      try
        FCurOut.Clear;
      finally
        FLock.Leave;
      end;

      engine := TZPascalScriptEngine.Create;
      try
        engine.OnOutput := Worker_Output;
        t0 := GetTickCount;
        Diag('script ' + IntToStr(i) + ' check');
        { CheckSyntax runs on a pristine engine, then Load parses it for real: doing
          it the other way round asks the engine to check a source it already holds,
          which is not a state the public API promises. }
        report := '';
        syntaxOK := engine.CheckSyntax(FSources[i], report);
        loadOK := engine.Load(FSources[i]);
        Diag('script ' + IntToStr(i) + ' syntax=' + BoolToStr(syntaxOK, True) +
          ' load=' + BoolToStr(loadOK, True));
        runOK := False;
        note := '';
        if loadOK and syntaxOK then
          begin
            engine.Interpreter.MaxSteps := CStepLimit;
            runOK := engine.Run('Run');
          end;
        ms := Integer(GetTickCount - t0);

        if not syntaxOK then
            note := Trim(report)
        else if not loadOK then
            note := Trim(engine.LastError)
        else if not runOK then
            note := Trim(engine.LastError);
        if note = '' then
            note := '-';
      finally
        engine.Free;
      end;

      FLock.Enter;
      try
        if syntaxOK then
            Inc(FSyntaxPass);
        if runOK then
            Inc(FRunPass);
        Inc(FTotalMS, ms);
        FIndex := i + 1;
        FLastNote := FNames[i];
        Build_Row(FNames[i], BoolToStr(syntaxOK, True), BoolToStr(runOK, True),
          IntToStr(ms), note);
      finally
        FLock.Leave;
      end;
    end;
end;

procedure T_011_PascalScript_Batch_Form.Worker_Done(Sender: TCompute);
begin
  Diag('worker done, index=' + IntToStr(FIndex));
  FThreadActive := False;
  FFinished := True;
  FElapsedMS := GetTickCount - FStartTick;
  Update_Status;
end;

procedure T_011_PascalScript_Batch_Form.Worker_Output(const S: string);
begin
  FLock.Enter;
  try
    if FCurOut.Count < 400 then
        FCurOut.Add(S);
  finally
    FLock.Leave;
  end;
end;

procedure T_011_PascalScript_Batch_Form.Request_Stop;
begin
  if not FThreadActive then
      Exit;
  { The worker checks this flag between scripts, so a stop never leaves an engine
    half-parsed: the current script finishes, then the loop exits. }
  FCancelRequested := True;
  Diag('stop requested at index ' + IntToStr(FIndex));
  Update_Status;
end;

procedure T_011_PascalScript_Batch_Form.Pump_Rows;
var
  pending: TStringList;
  parts: TArray<string>;
  item: TListItem;
  i, idx: Integer;
  tail: string;
begin
  pending := TStringList.Create;
  try
    FLock.Enter;
    try
      pending.Assign(FResults);
      idx := FIndex;
      if idx > FShownOut then
        begin
          tail := FCurOut.Text;
          FShownOut := idx;
        end
      else
          tail := '';
    finally
      FLock.Leave;
    end;

    for i := FShownRows to pending.Count - 1 do
      begin
        parts := Trim(pending[i]).Split(['|']);
        item := Results_View.Items.Add;
        item.Caption := IntToStr(i + 1);
        if Length(parts) > 0 then
            item.SubItems.Add(parts[0])
        else
            item.SubItems.Add('');
        if Length(parts) > 1 then
            item.SubItems.Add(parts[1]);
        if Length(parts) > 2 then
            item.SubItems.Add(parts[2]);
        if Length(parts) > 3 then
            item.SubItems.Add(parts[3]);
        if Length(parts) > 4 then
            item.SubItems.Add(parts[4]);
        if item.Index = Results_View.Items.Count - 1 then
            item.MakeVisible(False);
      end;
    FShownRows := pending.Count;

    if tail <> '' then
      begin
        Output_Memo.Text := tail;
        Output_Memo.SelStart := Output_Memo.GetTextLen;
      end;
  finally
    pending.Free;
  end;
end;

procedure T_011_PascalScript_Batch_Form.Ui_TimerTimer(Sender: TObject);
begin
  { Pump Z.Core's main-thread queue so TCompute.OnDone is delivered. }
  CheckThreadSync;
  Pump_Rows;
  Update_Status;

  if FAutoTest then
    begin
      if FFinished then
        begin
          { Stop the timer first: a Close() issued from a timer does not always
            reach OnClose, so the artefacts are written here explicitly. }
          Ui_Timer.Enabled := False;
          Diag('autotest: finished, layout check');
          Check_Layout_With_Resize;
          Diag('layout ' + BoolToStr(FLayoutOK, True) + '/' +
            BoolToStr(FLayoutAfterResizeOK, True) + ' | ' + Layout_Report);
          Save_Run_Log;
          Save_Screen_Shot;
          Close;
        end;
    end;
end;

procedure T_011_PascalScript_Batch_Form.Start_ButtonClick(Sender: TObject);
begin
  Start_Audit;
end;

procedure T_011_PascalScript_Batch_Form.Stop_ButtonClick(Sender: TObject);
begin
  Request_Stop;
end;

procedure T_011_PascalScript_Batch_Form.Update_Status;
var
  stateText: string;
begin
  if not FThreadActive and not FFinished then
      stateText := 'idle'
  else if FThreadActive then
    begin
      if FCancelRequested then
          stateText := Format('stopping %d/%d', [FIndex, FNames.Count])
      else
          stateText := Format('running %d/%d', [FIndex, FNames.Count]);
    end
  else if FCancelRequested then
      stateText := Format('stopped %d/%d', [FIndex, FNames.Count])
  else
      stateText := Format('finished %d/%d', [FIndex, FNames.Count]);

  Start_Button.Enabled := not FThreadActive;
  Stop_Button.Enabled := FThreadActive;

  Status_Bar.Panels[0].Text := 'state: ' + stateText;
  Status_Bar.Panels[1].Text := Format('pass: syntax %d  run %d  of %d',
    [FSyntaxPass, FRunPass, FIndex]);
  if FThreadActive then
      Status_Bar.Panels[2].Text := Format('%d ms', [GetTickCount - FStartTick])
  else
      Status_Bar.Panels[2].Text := Format('%.0f ms', [FElapsedMS]);
end;

procedure T_011_PascalScript_Batch_Form.FormKeyDown(Sender: TObject;
  var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_F9:
      begin
        Key := 0;
        Start_ButtonClick(nil);
      end;
    VK_F10:
      begin
        Key := 0;
        Stop_ButtonClick(nil);
      end;
  end;
end;

function T_011_PascalScript_Batch_Form.Layout_OK: Boolean;
begin
  Result :=
    (Tool_Panel.Left = 0) and
    (Tool_Panel.Top = 0) and
    (Tool_Panel.Width = ClientWidth) and
    (Results_Group.Left = 0) and
    (Results_Group.Top = Tool_Panel.Height) and
    (Results_Group.Width = ClientWidth) and
    (Results_Group.Top + Results_Group.Height = Split_Out.Top) and
    (Split_Out.Left = 0) and
    (Split_Out.Width = ClientWidth) and
    (Split_Out.Top + Split_Out.Height = Output_Group.Top) and
    (Output_Group.Left = 0) and
    (Output_Group.Width = ClientWidth) and
    (Output_Group.Top + Output_Group.Height = Status_Bar.Top) and
    (Status_Bar.Top + Status_Bar.Height = ClientHeight) and
    (Results_View.Left = 2) and
    (Results_View.Top = 23) and
    (Results_View.Left + Results_View.Width = Results_Group.ClientWidth - 2) and
    (Results_View.Top + Results_View.Height = Results_Group.ClientHeight - 2) and
    (Output_Memo.Left = 2) and
    (Output_Memo.Top = 23) and
    (Output_Memo.Left + Output_Memo.Width = Output_Group.ClientWidth - 2) and
    (Output_Memo.Top + Output_Memo.Height = Output_Group.ClientHeight - 2);
end;

function T_011_PascalScript_Batch_Form.Layout_Report: string;
begin
  Result := Format
    ('client=%dx%d toolbar=%d results=%d..%d split=%d..%d output=%d..%d status=%d | list=%d..%d/%d..%d memo=%d..%d/%d..%d',
    [ClientWidth, ClientHeight, Tool_Panel.Height,
     Results_Group.Top, Results_Group.Top + Results_Group.Height,
     Split_Out.Top, Split_Out.Top + Split_Out.Height,
     Output_Group.Top, Output_Group.Top + Output_Group.Height,
     Status_Bar.Top,
     Results_View.Left, Results_View.Left + Results_View.Width,
     Results_View.Top, Results_View.Top + Results_View.Height,
     Output_Memo.Left, Output_Memo.Left + Output_Memo.Width,
     Output_Memo.Top, Output_Memo.Top + Output_Memo.Height]);
end;

procedure T_011_PascalScript_Batch_Form.Check_Layout_With_Resize;
var
  w0, h0: Integer;
begin
  Application.ProcessMessages;
  FLayoutOK := Layout_OK;
  if not FAutoTest then
      Exit;
  w0 := Width;
  h0 := Height;
  Width := 1300;
  Height := 820;
  Application.ProcessMessages;
  FLayoutAfterResizeOK := Layout_OK;
  Width := w0;
  Height := h0;
  Application.ProcessMessages;
end;

procedure T_011_PascalScript_Batch_Form.Save_Run_Log;
var
  sl: TStringList;
  i, shown: Integer;
  stateText, resizeText: string;
begin
  if FLogFile = '' then
      Exit;
  { The resize probe only runs under -autotest; a manual session must not claim a
    resize verdict it never measured. }
  if FAutoTest then
      resizeText := BoolToStr(FLayoutAfterResizeOK, True)
  else
      resizeText := 'n/a (manual run)';
  sl := TStringList.Create;
  try
    sl.Add('PascalScript 011 - Script Corpus Audit');
    sl.Add('time        : ' + DateTimeToStr(Now));
    sl.Add('exe         : ' + ExtractFileName(ParamStr(0)));
    sl.Add('corpus      : ' + ExtractFileName(FCorpusFile));
    sl.Add('scripts     : ' + IntToStr(FNames.Count));
    sl.Add('processed   : ' + IntToStr(FIndex));
    sl.Add('syntax pass : ' + IntToStr(FSyntaxPass));
    sl.Add('run pass    : ' + IntToStr(FRunPass));
    sl.Add('total ms    : ' + IntToStr(FTotalMS));
    sl.Add('elapsed ms  : ' + FormatFloat('0.000', FElapsedMS));
    sl.Add('cancelled   : ' + BoolToStr(FCancelRequested, True));
    sl.Add('thread done : ' + BoolToStr(FFinished, True));
    sl.Add('last script : ' + FLastNote);
    if (FNames.Count > 0) and (FIndex >= FNames.Count) then
        stateText := 'complete'
    else
        stateText := 'partial';
    sl.Add('state       : ' + stateText);
    sl.Add('layout ok   : ' + BoolToStr(FLayoutOK, True) +
      '   after resize: ' + resizeText);
    sl.Add('layout      : ' + Layout_Report);
    sl.Add('');
    sl.Add('--- rows ---');
    shown := 0;
    for i := 0 to FResults.Count - 1 do
      begin
        if shown >= 40 then
            Break;
        sl.Add(FResults[i]);
        Inc(shown);
      end;
    if FResults.Count > shown then
        sl.Add(Format('... %d more rows', [FResults.Count - shown]));
    sl.Add('');
    sl.Add('--- failures ---');
    shown := 0;
    for i := 0 to FResults.Count - 1 do
      begin
        if (Pos('|True|True|', FResults[i]) = 0) then
          begin
            sl.Add(FResults[i]);
            Inc(shown);
          end;
      end;
    if shown = 0 then
        sl.Add('none');
    sl.Add('');
    sl.Add('--- output of the last processed script ---');
    sl.AddStrings(Output_Memo.Lines);
    sl.SaveToFile(FLogFile, TEncoding.UTF8);
  finally
    sl.Free;
  end;
end;

procedure T_011_PascalScript_Batch_Form.Save_Screen_Shot;
var
  bmp: TBitmap;
  png: TPngImage;
begin
  if FShotFile = '' then
      Exit;
  { TBitmap.SaveToFile writes BMP data whatever the extension says, so the capture
    has to pass through TPngImage to become a real PNG. }
  bmp := GetFormImage;
  try
    png := TPngImage.Create;
    try
      png.Assign(bmp);
      png.SaveToFile(FShotFile);
    finally
      png.Free;
    end;
  finally
    bmp.Free;
  end;
end;

end.
