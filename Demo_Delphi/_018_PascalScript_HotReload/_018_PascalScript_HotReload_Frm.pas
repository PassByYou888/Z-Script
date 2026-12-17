unit _018_PascalScript_HotReload_Frm;

{ -----------------------------------------------------------------------------
  Demo 018: Hot Reload
  Purpose : the script lives in a file next to the exe; a timer compares its
            timestamp and reloads runs it again without restarting the host. Every
            reload is a brand new engine, so a script that failed to load cannot
            leave the session in a broken state - the next revision starts clean.
  Notes   : - the "Rewrite file" button regenerates the file with a new revision
              number, which is the shortest way to demonstrate the watcher without
              an external editor;
            - a reload is skipped while a run is in flight, and the pending change
              is picked up on the next tick because the timestamp is still newer.
  ----------------------------------------------------------------------------- }

{$I ..\..\src\ZS.Define.inc}
interface

uses
  Winapi.Windows, Winapi.Messages,
  System.SysUtils, System.Classes, System.SyncObjs, System.UITypes, System.StrUtils,
  System.IOUtils,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls,
  Vcl.ExtCtrls, Vcl.ComCtrls, Vcl.Imaging.pngimage,

  ZS.Core, ZS.PascalStrings, ZS.PascalScript.Engine;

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
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure Run_ButtonClick(Sender: TObject);
    procedure Revise_ButtonClick(Sender: TObject);
    procedure Watch_CheckClick(Sender: TObject);
    procedure Ui_TimerTimer(Sender: TObject);
  private
    FLock: TCriticalSection;
    FDir: string;
    FBase: string;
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
    FRunStart: Cardinal;
    FLastStamp: TDateTime;
    FLastSize: Int64;
    FReason: string;
    FReloads: Integer;
    FStartTick: Cardinal;
    FPhase: Integer;
    FFinishPending: Boolean;
    FLayoutOK: Boolean;
    FLayoutAfterResizeOK: Boolean;
    procedure Build_Paths;
    function Make_Source(ARevision: Integer): string;
    procedure Write_Script(ARevision: Integer);
    procedure Simulate_External_Edit(ARevision: Integer);
    procedure Load_Source_Into_Memo;
    procedure Start_Run(const AReason: string);
    procedure Worker_Run(Sender: TCompute);
    procedure Worker_Done(Sender: TCompute);
    procedure Worker_Output(const S: string);
    procedure Add_Version_Row(AMillis: Cardinal; const AStatus: string);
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

{$R *.dfm}

const
  CStepLimit = 150000;

function Make_Text(ARevision: Integer): string;
begin
  { The revision number is baked into both the comment and the output, so a stale
    run is visible at a glance. }
  Result :=
    'unit HotDemo;' + sLineBreak +
    '' + sLineBreak +
    'interface' + sLineBreak +
    '' + sLineBreak +
    'procedure Run;' + sLineBreak +
    '' + sLineBreak +
    'implementation' + sLineBreak +
    '' + sLineBreak +
    'procedure Run;' + sLineBreak +
    'begin' + sLineBreak +
    '  // revision ' + IntToStr(ARevision) + sLineBreak +
    '  WriteLn(''revision ' + IntToStr(ARevision) + ''');' + sLineBreak +
    '  WriteLn(''host reloaded without a restart'');' + sLineBreak +
    'end;' + sLineBreak +
    '' + sLineBreak +
    'end.';
end;

procedure T_018_PascalScript_HotReload_Form.FormCreate(Sender: TObject);
begin
  FAutoTest := FindCmdLineSwitch('autotest');
  FLock := TCriticalSection.Create;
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
  FLastStamp := 0;
  FLastSize := -1;
  FReason := 'initial';

  Build_Paths;
  { The first revision is always written: a leftover file from an older build
    would otherwise run with a revision number the demo did not expect. }
  Write_Script(1);
  Load_Source_Into_Memo;
  Versions_View.ViewStyle := vsReport;
  FStartTick := GetTickCount;
  Update_Status;
  Diag('form create, file=' + FScriptFile);
end;

procedure T_018_PascalScript_HotReload_Form.FormShow(Sender: TObject);
begin
  Application.ProcessMessages;
  FLayoutOK := Layout_OK;
  Diag('form show, layout=' + BoolToStr(FLayoutOK, True));
end;

procedure T_018_PascalScript_HotReload_Form.FormClose(Sender: TObject;
  var Action: TCloseAction);
var
  started: Cardinal;
begin
  Ui_Timer.Enabled := False;
  started := GetTickCount;
  while FBusy and (GetTickCount - started < 5000) do
    begin
      CheckThreadSync;
      Application.ProcessMessages;
      Sleep(1);
    end;
  Save_Run_Log;
  Save_Screen_Shot;
end;

procedure T_018_PascalScript_HotReload_Form.FormDestroy(Sender: TObject);
begin
  Ui_Timer.Enabled := False;
  FLock.Free;
end;

procedure T_018_PascalScript_HotReload_Form.Build_Paths;
begin
  FDir := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)));
  FBase := ChangeFileExt(ExtractFileName(ParamStr(0)), '');
  FScriptFile := FDir + FBase + '_script.pas';
  FLogFile := FDir + FBase + '_run.log';
  FShotFile := FDir + FBase + '_screen.png';
  FDiagFile := FDir + FBase + '_diag.log';
  if FAutoTest and FileExists(FDiagFile) then
      DeleteFile(FDiagFile);
end;

procedure T_018_PascalScript_HotReload_Form.Diag(const AText: string);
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

function T_018_PascalScript_HotReload_Form.Make_Source(ARevision: Integer): string;
begin
  Result := Make_Text(ARevision);
end;

procedure T_018_PascalScript_HotReload_Form.Write_Script(ARevision: Integer);
var
  sl: TStringList;
begin
  FVersion := ARevision;
  sl := TStringList.Create;
  try
    sl.Text := Make_Source(ARevision);
    sl.SaveToFile(FScriptFile, TEncoding.UTF8);
  finally
    sl.Free;
  end;
  { The stamp is read back from disk rather than assumed: sharing and the
    timestamp granularity decide what the watcher will actually see. }
  FLastStamp := TFile.GetLastWriteTime(FScriptFile);
  FLastSize := TFile.GetSize(FScriptFile);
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
    sl.LoadFromFile(FScriptFile);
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
  FRunStart := GetTickCount;
  FLock.Enter;
  try
    FOutput := '';
  finally
    FLock.Leave;
  end;
  Update_Status;
  Diag('run start reason=' + AReason);
  TCompute.RunM(nil, nil, Worker_Run, Worker_Done, @FBusy, nil);
end;

procedure T_018_PascalScript_HotReload_Form.Worker_Run(Sender: TCompute);
var
  engine: TZPascalScriptEngine;
  src: string;
  ok: Boolean;
begin
  src := TFile.ReadAllText(FScriptFile, TEncoding.UTF8);
  engine := TZPascalScriptEngine.Create;
  try
    engine.OnOutput := Worker_Output;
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
    engine.Free;
  end;
end;

procedure T_018_PascalScript_HotReload_Form.Worker_Done(Sender: TCompute);
var
  elapsed: Cardinal;
  outText: string;
begin
  FLock.Enter;
  try
    outText := FOutput;
  finally
    FLock.Leave;
  end;
  elapsed := GetTickCount - FRunStart;
  FBusy := False;
  Output_Memo.Text := outText;

  if FReason = 'initial' then
      FReloads := 0
  else
      Inc(FReloads);

  Add_Version_Row(elapsed, IfThen(FRunOK, 'ok', 'error'));
  if not FRunOK then
      Output_Memo.Lines.Add('error: ' + FRunError);
  Update_Status;
  Diag('run done reason=' + FReason + ' ok=' + BoolToStr(FRunOK, True) +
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

procedure T_018_PascalScript_HotReload_Form.Add_Version_Row(AMillis: Cardinal;
  const AStatus: string);
var
  item: TListItem;
  sl: TStringList;
  bytes: Int64;
begin
  sl := TStringList.Create;
  try
    sl.LoadFromFile(FScriptFile);
    bytes := Length(sl.Text);
  finally
    sl.Free;
  end;

  item := Versions_View.Items.Add;
  item.Caption := 'v' + IntToStr(FVersion);
  item.SubItems.Add(FReason);
  item.SubItems.Add(IntToStr(bytes));
  item.SubItems.Add(IntToStr(AMillis));
  item.SubItems.Add(AStatus);
  Versions_View.Items.Item[Versions_View.Items.Count - 1].MakeVisible(False);
end;

procedure T_018_PascalScript_HotReload_Form.Check_File_Change;
var
  stamp: TDateTime;
  size: Int64;
begin
  if (not Watch_Check.Checked) or FBusy or (not FileExists(FScriptFile)) then
      Exit;
  stamp := TFile.GetLastWriteTime(FScriptFile);
  size := TFile.GetSize(FScriptFile);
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
    (Output_Group.Top + Output_Group.Height = Work_Panel.ClientHeight) and
    (Status_Bar.Top + Status_Bar.Height = ClientHeight) and
    (Versions_View.Left = 2) and
    (Versions_View.Top = 23) and
    (Versions_View.Left + Versions_View.Width = Versions_Group.ClientWidth - 2) and
    (Versions_View.Top + Versions_View.Height = Versions_Group.ClientHeight - 2) and
    (Source_Memo.Left = 2) and
    (Source_Memo.Top = 23) and
    (Source_Memo.Left + Source_Memo.Width = Source_Group.ClientWidth - 2) and
    (Source_Memo.Top + Source_Memo.Height = Source_Group.ClientHeight - 2) and
    (Output_Memo.Left = 2) and
    (Output_Memo.Top = 23) and
    (Output_Memo.Left + Output_Memo.Width = Output_Group.ClientWidth - 2) and
    (Output_Memo.Top + Output_Memo.Height = Output_Group.ClientHeight - 2);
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
  Diag('layout ' + BoolToStr(FLayoutOK, True) + '/' +
    BoolToStr(FLayoutAfterResizeOK, True) + ' | ' + Layout_Report);
  Save_Run_Log;
  Repaint;
  Application.ProcessMessages;
  Sleep(400);
  Save_Screen_Shot;
  Close;
end;

procedure T_018_PascalScript_HotReload_Form.Save_Run_Log;
var
  sl: TStringList;
  outText: string;
  i: Integer;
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
    sl.Add('last run ok  : ' + BoolToStr(FRunOK, True));
    if FRunError <> '' then
        sl.Add('last error   : ' + FRunError);
    sl.Add('output check : revision2=' +
      BoolToStr(Pos('revision 2', outText) > 0, True) +
      ' hostline=' + BoolToStr(Pos('host reloaded without a restart', outText) > 0, True));
    sl.Add('layout ok    : ' + BoolToStr(FLayoutOK, True) +
      '   after resize: ' + BoolToStr(FLayoutAfterResizeOK, True));
    sl.Add('layout       : ' + Layout_Report);
    sl.Add('');
    sl.Add('--- reload history ---');
    for i := 0 to Versions_View.Items.Count - 1 do
      with Versions_View.Items[i] do
          sl.Add(Format('  %-4s %-14s %-8s %-6s %s',
            [Caption, SubItems[0], SubItems[1], SubItems[2], SubItems[3]]));
    sl.Add('');
    sl.Add('--- current output ---');
    sl.Add(outText);
    sl.SaveToFile(FLogFile, TEncoding.UTF8);
  finally
    sl.Free;
  end;
end;

procedure T_018_PascalScript_HotReload_Form.Save_Screen_Shot;
var
  bmp: TBitmap;
  png: TPngImage;
begin
  if FShotFile = '' then
      Exit;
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
