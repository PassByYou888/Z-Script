unit _006_PascalScript_Backends_Frm;

{ -----------------------------------------------------------------------------
  Demo 006: Execution Backends
  Purpose : run one script through both engines the library ships
              * ebTreeWalk   - the interpreter walks the AST directly;
              * ebBytecode   - the same AST is compiled to bytecode and executed
                               by the VM (CompileBytecode must succeed first);
            and compare wall-clock time plus the checksum the script prints.
  Notes   : - the checksum comparison is the correctness gate: identical output
              from both backends means the bytecode path is faithful;
            - "-autotest" runs both, validates layout, saves the log, closes.
  ----------------------------------------------------------------------------- }

{$I ..\..\src\ZS.Define.inc}
interface

uses
  Winapi.Windows, Winapi.Messages,
  System.SysUtils, System.Classes, System.UITypes, System.StrUtils,
  System.Diagnostics,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls,
  Vcl.ExtCtrls, Vcl.ComCtrls, Vcl.Imaging.pngimage,

  ZS.Core, ZS.PascalStrings, ZS.PascalScript.Engine;

type
  T_006_PascalScript_Backends_Form = class(TForm)
    Tool_Panel: TPanel;
    Run_Button: TButton;
    Hint_Label: TLabel;
    Status_Bar: TStatusBar;
    Main_Panel: TPanel;
    Source_Group: TGroupBox;
    Source_Memo: TMemo;
    Split_1: TSplitter;
    Right_Panel: TPanel;
    Result_Group: TGroupBox;
    Results_View: TListView;
    Split_H: TSplitter;
    Output_Group: TGroupBox;
    Output_Memo: TMemo;
    Ui_Timer: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure Run_ButtonClick(Sender: TObject);
    procedure Ui_TimerTimer(Sender: TObject);
  private
    FDir: string;
    FBase: string;
    FScriptFile: string;
    FLogFile: string;
    FShotFile: string;
    FDiagFile: string;
    FAutoTest: Boolean;
    FLastOutput: TStringList;
    FTreeMS: Int64;
    FByteMS: Int64;
    FTreeChecksum: string;
    FByteChecksum: string;
    FBothOK: Boolean;
    FChecksumsMatch: Boolean;
    FLayoutOK: Boolean;
    FLayoutAfterResizeOK: Boolean;
    procedure Build_Paths;
    procedure Ensure_Script_File;
    procedure Load_Script_File;
    procedure Engine_Output(const S: string);
    procedure Run_One(ABackend: TZPSExecutionBackend; const ALabel: string);
    procedure Run_Both;
    function Layout_OK: Boolean;
    function Layout_Report: string;
    procedure Check_Layout_With_Resize;
    procedure Save_Run_Log;
    procedure Save_Screen_Shot;
    procedure Diag(const AText: string);
  public
  end;

var
  _006_PascalScript_Backends_Form: T_006_PascalScript_Backends_Form;

implementation

{$R *.dfm}

const
  CDefaultScript =
    'unit Bench;' + sLineBreak +
    '' + sLineBreak +
    'interface' + sLineBreak +
    '' + sLineBreak +
    'function Sum_To(N: Integer): Integer;' + sLineBreak +
    'procedure Go;' + sLineBreak +
    '' + sLineBreak +
    'implementation' + sLineBreak +
    '' + sLineBreak +
    'function Sum_To(N: Integer): Integer;' + sLineBreak +
    'var' + sLineBreak +
    '  i, s: Integer;' + sLineBreak +
    'begin' + sLineBreak +
    '  s := 0;' + sLineBreak +
    '  for i := 1 to N do' + sLineBreak +
    '      s := (s + i * 3) mod 1000003;' + sLineBreak +
    '  Result := s;' + sLineBreak +
    'end;' + sLineBreak +
    '' + sLineBreak +
    'procedure Go;' + sLineBreak +
    'var' + sLineBreak +
    '  i, total: Integer;' + sLineBreak +
    'begin' + sLineBreak +
    '  total := 0;' + sLineBreak +
    '  for i := 1 to 60 do' + sLineBreak +
    '      total := (total + Sum_To(2000)) mod 1000003;' + sLineBreak +
    '  WriteLn(''checksum = '' + IntToStr(total));' + sLineBreak +
    'end;' + sLineBreak +
    '' + sLineBreak +
    'end.';

procedure T_006_PascalScript_Backends_Form.FormCreate(Sender: TObject);
begin
  FAutoTest := FindCmdLineSwitch('autotest');
  FLastOutput := TStringList.Create;
  FTreeMS := 0;
  FByteMS := 0;
  FBothOK := False;
  FChecksumsMatch := False;
  FLayoutOK := False;
  FLayoutAfterResizeOK := False;

  Build_Paths;
  Ensure_Script_File;
  Load_Script_File;
  Source_Memo.ReadOnly := True;
end;

procedure T_006_PascalScript_Backends_Form.FormShow(Sender: TObject);
begin
  Application.ProcessMessages;
  FLayoutOK := Layout_OK;
  if FAutoTest then
      Ui_Timer.Enabled := True;
end;

procedure T_006_PascalScript_Backends_Form.Ui_TimerTimer(Sender: TObject);
begin
  Ui_Timer.Enabled := False;
  Run_Both;
  Diag('run done ok=' + BoolToStr(FBothOK, True) + ' match=' +
    BoolToStr(FChecksumsMatch, True) + ' tree=' + IntToStr(FTreeMS) +
    ' byte=' + IntToStr(FByteMS));
  Application.ProcessMessages;
  Check_Layout_With_Resize;
  Diag('layout ' + BoolToStr(FLayoutOK, True) + '/' +
    BoolToStr(FLayoutAfterResizeOK, True) + ' | ' + Layout_Report);
  Save_Run_Log;
  Save_Screen_Shot;
  Close;
end;

procedure T_006_PascalScript_Backends_Form.FormDestroy(Sender: TObject);
begin
  FLastOutput.Free;
end;

procedure T_006_PascalScript_Backends_Form.Build_Paths;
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

procedure T_006_PascalScript_Backends_Form.Ensure_Script_File;
var
  sl: TStringList;
begin
  if FileExists(FScriptFile) then
      Exit;
  sl := TStringList.Create;
  try
    sl.Text := CDefaultScript;
    sl.SaveToFile(FScriptFile);
  finally
    sl.Free;
  end;
end;

procedure T_006_PascalScript_Backends_Form.Load_Script_File;
var
  sl: TStringList;
begin
  if not FileExists(FScriptFile) then
      Exit;
  sl := TStringList.Create;
  try
    sl.LoadFromFile(FScriptFile);
    Source_Memo.Lines.Assign(sl);
  finally
    sl.Free;
  end;
end;

procedure T_006_PascalScript_Backends_Form.Diag(const AText: string);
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

procedure T_006_PascalScript_Backends_Form.Engine_Output(const S: string);
begin
  { Collected per backend run so the checksum can be parsed afterwards. }
  FLastOutput.Add(S);
  Output_Memo.SelStart := Output_Memo.GetTextLen;
  Output_Memo.SelLength := 0;
  Output_Memo.SelText := S;
end;

procedure T_006_PascalScript_Backends_Form.Run_One(ABackend: TZPSExecutionBackend;
  const ALabel: string);
var
  engine: TZPascalScriptEngine;
  watch: TStopwatch;
  elapsed: Int64;
  ok: Boolean;
  i: Integer;
  checksum: string;
  item: TListItem;
begin
  FLastOutput.Clear;
  Output_Memo.Lines.Add('--- ' + ALabel + ' ---');
  checksum := '';
  elapsed := 0;

  engine := TZPascalScriptEngine.Create;
  try
    engine.OnOutput := Engine_Output;
    engine.ExecutionBackend := ABackend;
    ok := engine.Load(Source_Memo.Text);
    if ok and (ABackend = ebBytecode) then
      begin
        ok := engine.CompileBytecode;
        if not ok then
            FLastOutput.Add('bytecode compile failed: ' + engine.LastError);
      end;
    if ok then
      begin
        watch := TStopwatch.StartNew;
        ok := engine.Run('Go');
        watch.Stop;
        elapsed := watch.ElapsedMilliseconds;
        if not ok then
            FLastOutput.Add('run failed: ' + engine.LastError);
      end;
  finally
    engine.Free;
  end;

  for i := 0 to FLastOutput.Count - 1 do
    if StartsText('checksum = ', Trim(FLastOutput[i])) then
        checksum := Trim(Copy(Trim(FLastOutput[i]), Length('checksum = ') + 1, MaxInt));

  item := Results_View.Items.Add;
  item.Caption := ALabel;
  item.SubItems.Add(IntToStr(elapsed));
  item.SubItems.Add(IfThen(checksum = '', '(none)', checksum));

  if ABackend = ebBytecode then
    begin
      FByteMS := elapsed;
      FByteChecksum := checksum;
      FBothOK := FBothOK and ok;
    end
  else
    begin
      FTreeMS := elapsed;
      FTreeChecksum := checksum;
      FBothOK := ok;
    end;
end;

procedure T_006_PascalScript_Backends_Form.Run_Both;
var
  speedup: Double;
begin
  Results_View.Items.Clear;
  Output_Memo.Clear;
  FBothOK := False;
  FChecksumsMatch := False;
  FTreeChecksum := '';
  FByteChecksum := '';

  Run_One(ebTreeWalk, 'tree walk');
  Run_One(ebBytecode, 'bytecode');

  FChecksumsMatch := (FTreeChecksum <> '') and (FTreeChecksum = FByteChecksum);

  if FByteMS > 0 then
      speedup := FTreeMS / FByteMS
  else
      speedup := 0;
  Status_Bar.Panels[0].Text := Format('tree %d ms / bytecode %d ms / speedup x%.2f',
    [FTreeMS, FByteMS, speedup]);
  Status_Bar.Panels[1].Text := 'checksums ' +
    IfThen(FChecksumsMatch, 'match', 'DIFFER');
  Status_Bar.Panels[2].Text := IfThen(FBothOK, 'state: ok', 'state: failed');

  if not FBothOK then
    begin
      Output_Memo.Lines.Add('!!! at least one backend failed');
      Diag('backend failure, tree=' + IntToStr(FTreeMS) + ' byte=' + IntToStr(FByteMS));
    end;
end;

procedure T_006_PascalScript_Backends_Form.Run_ButtonClick(Sender: TObject);
begin
  Run_Both;
end;

procedure T_006_PascalScript_Backends_Form.FormKeyDown(Sender: TObject;
  var Key: Word; Shift: TShiftState);
begin
  if Key = VK_F9 then
    begin
      Key := 0;
      Run_ButtonClick(nil);
    end;
end;

function T_006_PascalScript_Backends_Form.Layout_OK: Boolean;
begin
  Result :=
    (Main_Panel.Left = 0) and
    (Main_Panel.Top = Tool_Panel.Height) and
    (Main_Panel.Width = ClientWidth) and
    (Main_Panel.Height = ClientHeight - Tool_Panel.Height - Status_Bar.Height) and
    (Source_Group.Left = 0) and
    (Source_Group.Top = 0) and
    (Source_Group.Width = 560) and
    (Source_Group.Height = Main_Panel.ClientHeight) and
    (Split_1.Left = Source_Group.Width) and
    (Split_1.Height = Source_Group.Height) and
    (Right_Panel.Left = Split_1.Left + Split_1.Width) and
    (Right_Panel.Top = 0) and
    (Right_Panel.Width = Main_Panel.ClientWidth - Right_Panel.Left) and
    (Right_Panel.Height = Main_Panel.ClientHeight) and
    (Result_Group.Left = 0) and
    (Result_Group.Top = 0) and
    (Result_Group.Width = Right_Panel.ClientWidth) and
    (Split_H.Top = Result_Group.Top + Result_Group.Height) and
    (Split_H.Width = Result_Group.Width) and
    (Output_Group.Top = Split_H.Top + Split_H.Height) and
    (Output_Group.Width = Result_Group.Width) and
    (Output_Group.Top + Output_Group.Height = Right_Panel.ClientHeight) and
    (Source_Memo.Left = 2) and
    (Source_Memo.Top > 0) and
    (Source_Memo.Left + Source_Memo.Width = Source_Group.ClientWidth - 2) and
    (Source_Memo.Top + Source_Memo.Height = Source_Group.ClientHeight - 2) and
    (Output_Memo.Left = 2) and
    (Output_Memo.Top > 0) and
    (Output_Memo.Left + Output_Memo.Width = Output_Group.ClientWidth - 2) and
    (Output_Memo.Top + Output_Memo.Height = Output_Group.ClientHeight - 2);
end;

function T_006_PascalScript_Backends_Form.Layout_Report: string;
begin
  Result := Format
    ('client=%dx%d toolbar=%d status=%d | main=%d..%d y=%d..%d | source=%d..%d | ' +
     'right=%d..%d | result=%d..%d | splitH=%d | output=%d..%d',
    [ClientWidth, ClientHeight, Tool_Panel.Height, Status_Bar.Top,
     Main_Panel.Left, Main_Panel.Left + Main_Panel.Width,
     Main_Panel.Top, Main_Panel.Top + Main_Panel.Height,
     Source_Group.Left, Source_Group.Left + Source_Group.Width,
     Right_Panel.Left, Right_Panel.Left + Right_Panel.Width,
     Result_Group.Top, Result_Group.Top + Result_Group.Height,
     Split_H.Top,
     Output_Group.Top, Output_Group.Top + Output_Group.Height]);
end;

procedure T_006_PascalScript_Backends_Form.Check_Layout_With_Resize;
var
  w0, h0: Integer;
begin
  Application.ProcessMessages;
  FLayoutOK := Layout_OK;
  if not FAutoTest then
      Exit;
  w0 := Width;
  h0 := Height;
  Width := 1420;
  Height := 900;
  Application.ProcessMessages;
  FLayoutAfterResizeOK := Layout_OK;
  Width := w0;
  Height := h0;
  Application.ProcessMessages;
end;

procedure T_006_PascalScript_Backends_Form.Save_Run_Log;
var
  sl: TStringList;
  i: Integer;
begin
  if FLogFile = '' then
      Exit;
  sl := TStringList.Create;
  try
    sl.Add('PascalScript 006 - Execution Backends');
    sl.Add('time       : ' + DateTimeToStr(Now));
    sl.Add('exe        : ' + ExtractFileName(ParamStr(0)));
    sl.Add('script     : ' + ExtractFileName(FScriptFile));
    sl.Add('both ok    : ' + BoolToStr(FBothOK, True));
    sl.Add('checksums  : ' + BoolToStr(FChecksumsMatch, True));
    sl.Add('tree ms    : ' + IntToStr(FTreeMS) + '  checksum=' + FTreeChecksum);
    sl.Add('bytecode ms: ' + IntToStr(FByteMS) + '  checksum=' + FByteChecksum);
    sl.Add('layout ok  : ' + BoolToStr(FLayoutOK, True) +
      '   after resize: ' + BoolToStr(FLayoutAfterResizeOK, True));
    sl.Add('layout     : ' + Layout_Report);
    sl.Add('');
    sl.Add('--- results ---');
    for i := 0 to Results_View.Items.Count - 1 do
        sl.Add(Format('  %s | %s ms | %s', [Results_View.Items[i].Caption,
          Results_View.Items[i].SubItems[0], Results_View.Items[i].SubItems[1]]));
    sl.Add('');
    sl.Add('--- output ---');
    sl.AddStrings(Output_Memo.Lines);
    sl.SaveToFile(FLogFile, TEncoding.UTF8);
  finally
    sl.Free;
  end;
end;

procedure T_006_PascalScript_Backends_Form.Save_Screen_Shot;
var
  bmp: TBitmap;
  png: TPngImage;
begin
  if FShotFile = '' then
      Exit;
  { TBitmap.SaveToFile writes BMP data whatever the file extension says, so the
    capture has to pass through TPngImage to become a real PNG. }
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
