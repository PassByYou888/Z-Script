unit _018_PascalScript_HotReload_Frm;

{ -----------------------------------------------------------------------------
  Demo 018: Hot Reload  (Lazarus / FPC port of
  S:\PascalScript_Demo\_018_PascalScript_HotReload)

  Purpose : the script lives in a file next to the exe; a timer compares its
            timestamp and reloads runs it again without restarting the host. Every
            reload is a brand new engine, so a script that failed to load cannot
            leave the session in a broken state - the next revision starts clean.
  Port    : LCL instead of VCL. FPC has no System.IOUtils, so the file stamp comes
            from FindFirst (the same fields a directory scan would report), and the
            capture goes through the Kit.
  Notes   : - the "Rewrite file" button regenerates the file with a new revision
              number, which is the shortest way to demonstrate the watcher without
              an external editor;
            - a reload is skipped while a run is in flight, and the pending change
              is picked up on the next tick because the timestamp is still newer.
  ----------------------------------------------------------------------------- }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, StrUtils, LCLType, Graphics, Controls, Forms,
  StdCtrls, ExtCtrls, ComCtrls,
  SyncObjs,
  ZS.Core, ZS.PascalStrings, ZS.PascalScript.Engine,
  PascalScriptDemo.Kit;

type
  T_018_PascalScript_HotReload_Form = class(TForm)
    Tool_Panel: TPanel;
    Run_Button: TButton;
    Revise_Button: TButton;
    Watch_Check: TCheckBox;
    Hint_Label: TLabel;
    Status_Bar: TStatusBar;
    Versions_Group: TGroupBox;
    Versions_View: TListView;
    Split_Left: TSplitter;
    Work_Panel: TPanel;
    Output_Group: TGroupBox;
    Output_Memo: TMemo;
    Split_Out: TSplitter;
    Source_Group: TGroupBox;
    Source_Memo: TMemo;
    Ui_Timer: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormClose(Sender: TObject; var ACloseAction: TCloseAction);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure Run_ButtonClick(Sender: TObject);
    procedure Revise_ButtonClick(Sender: TObject);
    procedure Watch_CheckClick(Sender: TObject);
    procedure Ui_TimerTimer(Sender: TObject);
  private
    FLock: SyncObjs.TCriticalSection;
    FScriptFile: string;
    FLogFile: string;
    FShotFile: string;
    FDiagFile: string;
    FAutoTest: Boolean;
    FBusy: Boolean;
    FRunOK: Boolean;
    FRunError: string;
    FOutput: string;
    FVersion: Integer;
    FRunStart: Int64;
    FLastStamp: Int64;
    FLastSize: Int64;
    FReason: string;
    FReloads: Integer;
    FPhase: Integer;
    FFinishPending: Boolean;
    FLayoutOK: Boolean;
    FLayoutAfterResizeOK: Boolean;
    FShotOK: Boolean;
    FShowTick: Int64;
    procedure Build_Paths;
    function Make_Source(ARevision: Integer): string;
    function Stamp_Of(const AFile: string; out AStamp, ASize: Int64): Boolean;
    procedure Write_Script(ARevision: Integer);
    procedure Simulate_External_Edit(ARevision: Integer);
    procedure Load_Source_Into_Memo;
    procedure Start_Run(const AReason: string);
    procedure Worker_Run(Sender: TCompute);
    procedure Worker_Done(Sender: TCompute);
    procedure Worker_Output(const S: string);
    procedure Add_Version_Row(const AReason: string; AMillis: Int64;
      const AStatus: string);
    procedure Check_File_Change;
    procedure Update_Status;
    procedure Finish_AutoTest;
    function Layout_OK: Boolean;
    function Layout_Report: string;
    procedure Check_Layout_With_Resize;
    procedure Save_Run_Log;
    procedure Save_Screen_Shot;
    procedure Diag(const AText: string);
  public
  end;

var
  _018_PascalScript_HotReload_Form: T_018_PascalScript_HotReload_Form;

implementation

{$R *.lfm}

const
  CStepLimit = 150000;

function Make_Text(ARevision: Integer): string;
begin
  { The revision number is baked into both the comment and the output, so a stale
    run is visible at a glance. }
  Result :=
    'unit HotDemo;' + LineEnding +
    '' + LineEnding +
    'interface' + LineEnding +
    '' + LineEnding +
    'procedure Run;' + LineEnding +
    '' + LineEnding +
    'implementation' + LineEnding +
    '' + LineEnding +
    'procedure Run;' + LineEnding +
    'begin' + LineEnding +
    '  // revision ' + IntToStr(ARevision) + LineEnding +
    '  WriteLn(''revision ' + IntToStr(ARevision) + ''');' + LineEnding +
    '  WriteLn(''host reloaded without a restart'');' + LineEnding +
    'end;' + LineEnding +
    '' + LineEnding +
    'end.';
end;

procedure T_018_PascalScript_HotReload_Form.FormCreate(Sender: TObject);
begin
  { LCL's TTimer.Enabled is True by default. The watcher must not fire before the
    window is shown, or the autotest phases start against an unpainted form. }
  Ui_Timer.Enabled := False;
  FAutoTest := KitHasSwitch('autotest');
  FLock := SyncObjs.TCriticalSection.Create;
  FBusy := False;
  FRunOK := False;
  FRunError := '';
  FOutput := '';
  FVersion := 1;
  FReloads := 0;
  FPhase := 0;
  FFinishPending := False;
  FLayoutOK := False;
  FLayoutAfterResizeOK := False;
  FShotOK := False;
  FShowTick := 0;
  FLastStamp := 0;
  FLastSize := -1;
  FReason := 'initial';

  Build_Paths;
  { The first revision is always written: a leftover file from an older build
    would otherwise run with a revision number the demo did not expect. }
  Write_Script(1);
  Load_Source_Into_Memo;
  Versions_View.ViewStyle := vsReport;
  Update_Status;
  Diag('form create, file=' + FScriptFile);
end;

procedure T_018_PascalScript_HotReload_Form.FormShow(Sender: TObject);
begin
  Application.ProcessMessages;
  FShowTick := KitQpc;
  FLayoutOK := Layout_OK;
  Diag('form show, layout=' + KitBoolStr(FLayoutOK));
  Ui_Timer.Enabled := True;
end;

procedure T_018_PascalScript_HotReload_Form.FormClose(Sender: TObject;
  var ACloseAction: TCloseAction);
var
  started: Int64;
begin
  Ui_Timer.Enabled := False;
  started := KitQpc;
  while FBusy and (KitMsSince(started) < 5000) do
    begin
      CheckThreadSync;
      Application.ProcessMessages;
      Sleep(1);
    end;
  Save_Run_Log;
  if not FShotOK then
      Save_Screen_Shot;
end;

procedure T_018_PascalScript_HotReload_Form.FormDestroy(Sender: TObject);
begin
  Ui_Timer.Enabled := False;
  FLock.Free;
end;

procedure T_018_PascalScript_HotReload_Form.Build_Paths;
begin
  FScriptFile := ExeSideFile('_script.pas');
  FLogFile := ExeSideFile('_run.log');
  FShotFile := ExeSideFile('_screen.png');
  FDiagFile := ExeSideFile('_diag.log');
  if FAutoTest and FileExists(FDiagFile) then
      DeleteFile(FDiagFile);
end;

procedure T_018_PascalScript_HotReload_Form.Diag(const AText: string);
var
  sl: TStringList;
begin
  if not FAutoTest then
      Exit;
  FLock.Enter;
  try
    try
      sl := TStringList.Create;
      try
        if FileExists(FDiagFile) then
            KitLoadText(FDiagFile, sl);
        sl.Add(Format('%.3f %s', [KitQpc / 1000000, AText]));
        KitSaveUtf8Text(FDiagFile, sl);
      finally
        sl.Free;
      end;
    except
      { diagnostics must never break the demo }
    end;
  finally
    FLock.Leave;
  end;
end;

function T_018_PascalScript_HotReload_Form.Make_Source(ARevision: Integer): string;
begin
  Result := Make_Text(ARevision);
end;

function T_018_PascalScript_HotReload_Form.Stamp_Of(const AFile: string;
  out AStamp, ASize: Int64): Boolean;
var
  sr: TSearchRec;
begin
  { FPC has no System.IOUtils.TFile, and FileAge only returns whole minutes, which
    a fast rewrite would not change. A directory scan gives the exact timestamp
    plus the size in one call, which is what the watcher compares. }
  Result := False;
  AStamp := 0;
  ASize := -1;
  if FindFirst(AFile, faAnyFile, sr) = 0 then
    try
      AStamp := sr.Time;
      ASize := sr.Size;
      Result := True;
    finally
      FindClose(sr);
    end;
end;

procedure T_018_PascalScript_HotReload_Form.Write_Script(ARevision: Integer);
var
  sl: TStringList;
begin
  FVersion := ARevision;
  sl := TStringList.Create;
  try
    sl.Text := Make_Source(ARevision);
    KitSaveUtf8Text(FScriptFile, sl);
  finally
    sl.Free;
  end;
  { The stamp is read back from disk rather than assumed: sharing and the
    timestamp granularity decide what the watcher will actually see. }
  Stamp_Of(FScriptFile, FLastStamp, FLastSize);
  Diag('script written revision=' + IntToStr(ARevision) + ' bytes=' +
    IntToStr(FLastSize));
end;

procedure T_018_PascalScript_HotReload_Form.Simulate_External_Edit(ARevision: Integer);
begin
  { Writing the file updates the cached stamp, which is exactly what an editor
    saving it would NOT do from the watcher's point of view. Clearing the stamp
    makes the next tick behave like a real external change. }
  Write_Script(ARevision);
  FLastStamp := 0;
  FLastSize := -1;
  Load_Source_Into_Memo;
  Check_File_Change;
end;

procedure T_018_PascalScript_HotReload_Form.Load_Source_Into_Memo;
var
  sl: TStringList;
begin
  if not FileExists(FScriptFile) then
      Exit;
  sl := TStringList.Create;
  try
    KitLoadText(FScriptFile, sl);
    Source_Memo.Text := sl.Text;
  finally
    sl.Free;
  end;
end;

procedure T_018_PascalScript_HotReload_Form.Start_Run(const AReason: string);
begin
  if FBusy then
      Exit;
  FBusy := True;
  FReason := AReason;
  FRunOK := False;
  FRunError := '';
  FRunStart := KitQpc;
  FLock.Enter;
  try
    FOutput := '';
  finally
    FLock.Leave;
  end;
  Update_Status;
  Diag('run start reason=' + AReason);
  TCompute.RunM(nil, nil, @Worker_Run, @Worker_Done, @FBusy, nil);
end;

procedure T_018_PascalScript_HotReload_Form.Worker_Run(Sender: TCompute);
var
  engine: TZPascalScriptEngine;
  sl: TStringList;
  src: string;
  ok: Boolean;
begin
  { The worker reads the file itself: that is the whole point of the demo, the
    text on disk is the input, not the copy the UI happens to show. }
  sl := TStringList.Create;
  try
    if FileExists(FScriptFile) then
        KitLoadText(FScriptFile, sl);
    src := sl.Text;
  finally
    sl.Free;
  end;

  engine := TZPascalScriptEngine.Create;
  try
    engine.OnOutput := @Worker_Output;
    ok := engine.Load(src);
    if ok then
      begin
        engine.Interpreter.MaxSteps := CStepLimit;
        ok := engine.Run('Run');
      end;
    FLock.Enter;
    try
      FRunOK := ok;
      if not ok then
          FRunError := Trim(engine.LastError);
    finally
      FLock.Leave;
    end;
    engine.Unload;
  finally
    DisposeObject(engine);
  end;
end;

procedure T_018_PascalScript_HotReload_Form.Worker_Done(Sender: TCompute);
var
  elapsed: Int64;
  outText: string;
  reason: string;
begin
  FLock.Enter;
  try
    outText := FOutput;
    reason := FReason;
  finally
    FLock.Leave;
  end;
  elapsed := Round(KitMsSince(FRunStart));
  FBusy := False;
  Output_Memo.Text := outText;

  if reason = 'initial' then
      FReloads := 0
  else
      Inc(FReloads);

  Add_Version_Row(reason, elapsed, IfThen(FRunOK, 'ok', 'error'));
  if not FRunOK then
      KitMemoAppendLine(Output_Memo, 'error: ' + FRunError);
  Update_Status;
  Diag('run done reason=' + reason + ' ok=' + KitBoolStr(FRunOK) +
    ' ms=' + IntToStr(elapsed));
  if FAutoTest then
      FFinishPending := True;
end;

procedure T_018_PascalScript_HotReload_Form.Worker_Output(const S: string);
begin
  FLock.Enter;
  try
    FOutput := FOutput + S;
  finally
    FLock.Leave;
  end;
end;

procedure T_018_PascalScript_HotReload_Form.Add_Version_Row(const AReason: string;
  AMillis: Int64; const AStatus: string);
var
  item: TListItem;
  sl: TStringList;
  bytes: Integer;
begin
  sl := TStringList.Create;
  try
    if FileExists(FScriptFile) then
        KitLoadText(FScriptFile, sl);
    bytes := Length(sl.Text);
  finally
    sl.Free;
  end;

  item := Versions_View.Items.Add;
  item.Caption := 'v' + IntToStr(FVersion);
  item.SubItems.Add(AReason);
  item.SubItems.Add(IntToStr(bytes));
  item.SubItems.Add(IntToStr(AMillis));
  item.SubItems.Add(AStatus);
  Versions_View.Items.Item[Versions_View.Items.Count - 1].MakeVisible(False);
end;

procedure T_018_PascalScript_HotReload_Form.Check_File_Change;
var
  stamp, size: Int64;
begin
  if (not Watch_Check.Checked) or FBusy or (not FileExists(FScriptFile)) then
      Exit;
  if not Stamp_Of(FScriptFile, stamp, size) then
      Exit;
  if (stamp <> FLastStamp) or (size <> FLastSize) then
    begin
      FLastStamp := stamp;
      FLastSize := size;
      Load_Source_Into_Memo;
      Diag('file change detected, reloading');
      Start_Run('file changed');
    end;
end;

procedure T_018_PascalScript_HotReload_Form.Ui_TimerTimer(Sender: TObject);
begin
  CheckThreadSync;

  if FAutoTest then
    case FPhase of
      0:
        { Wait for one painted frame: the first capture must not be blank. }
        if KitMsSince(FShowTick) >= 300 then
          begin
            FPhase := 1;
            Start_Run('initial');
          end;
      1:
        if FFinishPending then
          begin
            FFinishPending := False;
            FPhase := 2;
            Diag('autotest: rewriting file to revision 2');
            Simulate_External_Edit(2);
          end;
      2:
        if (not FBusy) and (Versions_View.Items.Count >= 2) then
          begin
            FPhase := 3;
            Diag('autotest: second run picked up');
            Finish_AutoTest;
          end;
    end;

  Check_File_Change;
end;

procedure T_018_PascalScript_HotReload_Form.Run_ButtonClick(Sender: TObject);
begin
  Start_Run('manual');
end;

procedure T_018_PascalScript_HotReload_Form.Revise_ButtonClick(Sender: TObject);
begin
  { Rewriting the file is the demo's stand-in for an editor saving a change. }
  Simulate_External_Edit(FVersion + 1);
  Diag('manual rewrite to revision ' + IntToStr(FVersion));
end;

procedure T_018_PascalScript_HotReload_Form.Watch_CheckClick(Sender: TObject);
begin
  if Watch_Check.Checked then
    begin
      FLastStamp := 0;
      FLastSize := -1;
      Check_File_Change;
    end;
  Update_Status;
end;

procedure T_018_PascalScript_HotReload_Form.Update_Status;
begin
  Run_Button.Enabled := not FBusy;
  Revise_Button.Enabled := not FBusy;
  Status_Bar.Panels[0].Text := Format('file %s   revision %d',
    [ExtractFileName(FScriptFile), FVersion]);
  Status_Bar.Panels[1].Text := Format('watcher %s   reloads %d',
    [IfThen(Watch_Check.Checked, 'on', 'off'), FReloads]);
  if FBusy then
      Status_Bar.Panels[2].Text := 'running'
  else if FRunError <> '' then
      Status_Bar.Panels[2].Text := 'error'
  else if Versions_View.Items.Count > 0 then
      Status_Bar.Panels[2].Text := 'ready'
  else
      Status_Bar.Panels[2].Text := 'idle';
end;

procedure T_018_PascalScript_HotReload_Form.FormKeyDown(Sender: TObject;
  var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_F5:
      begin
        Key := 0;
        Start_Run('manual');
      end;
    VK_F7:
      begin
        Key := 0;
        Revise_ButtonClick(nil);
      end;
  end;
end;

function T_018_PascalScript_HotReload_Form.Layout_OK: Boolean;
begin
  { Aligned children fill their container: LCL client rects start at (0,0), there
    is no VCL style 2 px group box inset and no 23 px caption band. }
  Result :=
    (Tool_Panel.Left = 0) and
    (Tool_Panel.Top = 0) and
    (Tool_Panel.Width = ClientWidth) and
    (Versions_Group.Left = 0) and
    (Versions_Group.Top = Tool_Panel.Height) and
    (Versions_Group.Width = 480) and
    (Versions_Group.Top + Versions_Group.Height = Status_Bar.Top) and
    (Split_Left.Left = Versions_Group.Width) and
    (Split_Left.Height = Versions_Group.Height) and
    (Work_Panel.Left = Split_Left.Left + Split_Left.Width) and
    (Work_Panel.Top = Versions_Group.Top) and
    (Work_Panel.Width = ClientWidth - Work_Panel.Left) and
    (Work_Panel.Height = Versions_Group.Height) and
    (Source_Group.Left = 0) and
    (Source_Group.Top = 0) and
    (Source_Group.Width = Work_Panel.ClientWidth) and
    (Source_Group.Top + Source_Group.Height = Split_Out.Top) and
    (Split_Out.Top + Split_Out.Height = Output_Group.Top) and
    (Output_Group.Left = 0) and
    (Output_Group.Width = Work_Panel.ClientWidth) and
    (Output_Group.Top + Output_Group.Height = Work_Panel.ClientHeight) and
    (Status_Bar.Top + Status_Bar.Height = ClientHeight) and
    (Versions_View.Left = 0) and
    (Versions_View.Top = 0) and
    (Versions_View.Width = Versions_Group.ClientWidth) and
    (Versions_View.Height = Versions_Group.ClientHeight) and
    (Source_Memo.Left = 0) and
    (Source_Memo.Top = 0) and
    (Source_Memo.Width = Source_Group.ClientWidth) and
    (Source_Memo.Height = Source_Group.ClientHeight) and
    (Output_Memo.Left = 0) and
    (Output_Memo.Top = 0) and
    (Output_Memo.Width = Output_Group.ClientWidth) and
    (Output_Memo.Height = Output_Group.ClientHeight);
end;

function T_018_PascalScript_HotReload_Form.Layout_Report: string;
begin
  Result := Format
    ('client=%dx%d versions=%d..%d w=%d work=%d..%d w=%d source=%d..%d out=%d..%d',
    [ClientWidth, ClientHeight,
     Versions_Group.Top, Versions_Group.Top + Versions_Group.Height, Versions_Group.Width,
     Work_Panel.Left, Work_Panel.Left + Work_Panel.Width, Work_Panel.Width,
     Source_Group.Top, Source_Group.Top + Source_Group.Height,
     Output_Group.Top, Output_Group.Top + Output_Group.Height]);
end;

procedure T_018_PascalScript_HotReload_Form.Check_Layout_With_Resize;
var
  w0, h0: Integer;
begin
  Application.ProcessMessages;
  FLayoutOK := Layout_OK;
  if not FAutoTest then
      Exit;
  w0 := Width;
  h0 := Height;
  Width := 1400;
  Height := 900;
  Application.ProcessMessages;
  FLayoutAfterResizeOK := Layout_OK;
  Width := w0;
  Height := h0;
  Application.ProcessMessages;
end;

procedure T_018_PascalScript_HotReload_Form.Finish_AutoTest;
begin
  Ui_Timer.Enabled := False;
  Check_Layout_With_Resize;
  Diag('layout ' + KitBoolStr(FLayoutOK) + '/' +
    KitBoolStr(FLayoutAfterResizeOK) + ' | ' + Layout_Report);
  Save_Run_Log;
  { The capture happens right after a resize test: without a repaint the panes
    can still be blank in the bitmap even though their text is present. }
  Repaint;
  Application.ProcessMessages;
  Sleep(300);
  Save_Screen_Shot;
  Close;
end;

procedure T_018_PascalScript_HotReload_Form.Save_Run_Log;
var
  sl: TStringList;
  outText: string;
  i: Integer;
  row: TListItem;
begin
  if FLogFile = '' then
      Exit;
  outText := Output_Memo.Text;

  sl := TStringList.Create;
  try
    sl.Add('PascalScript 018 - Hot Reload');
    sl.Add('time         : ' + DateTimeToStr(Now));
    sl.Add('exe          : ' + ExtractFileName(ParamStr(0)));
    sl.Add('script file  : ' + ExtractFileName(FScriptFile));
    sl.Add('revision     : ' + IntToStr(FVersion));
    sl.Add('reloads      : ' + IntToStr(FReloads));
    sl.Add('versions     : ' + IntToStr(Versions_View.Items.Count));
    sl.Add('last run ok  : ' + KitBoolStr(FRunOK));
    if FRunError <> '' then
        sl.Add('last error   : ' + FRunError);
    sl.Add('output check : revision2=' +
      KitBoolStr(Pos('revision 2', outText) > 0) +
      ' hostline=' + KitBoolStr(Pos('host reloaded without a restart', outText) > 0));
    sl.Add('layout ok    : ' + KitBoolStr(FLayoutOK) +
      '   after resize: ' + KitBoolStr(FLayoutAfterResizeOK));
    sl.Add('layout       : ' + Layout_Report);
    sl.Add('screenshot   : ' + KitBoolStr(FShotOK));
    sl.Add('');
    sl.Add('--- reload history ---');
    for i := 0 to Versions_View.Items.Count - 1 do
      begin
        { An explicit local instead of a with-block: Caption and SubItems would
          otherwise be read through a form-level identifier. }
        row := Versions_View.Items[i];
        sl.Add(Format('  %-4s %-14s %-8s %-6s %s',
          [row.Caption, row.SubItems[0], row.SubItems[1], row.SubItems[2],
           row.SubItems[3]]));
      end;
    sl.Add('');
    sl.Add('--- current output ---');
    sl.Add(outText);
    KitSaveUtf8Text(FLogFile, sl);
  finally
    sl.Free;
  end;
end;

procedure T_018_PascalScript_HotReload_Form.Save_Screen_Shot;
begin
  if FShotFile = '' then
      Exit;
  FShotOK := KitSaveFormPng(Self, FShotFile);
end;

end.
