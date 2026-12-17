unit _001_PascalScript_Hello_Frm;

{ -----------------------------------------------------------------------------
  Demo 001: PascalScript Hello Host
  Purpose : smallest GUI host for the Z PascalScript engine.
            It loads a script file that lives next to the exe, runs the
            "Run" procedure and mirrors the captured WriteLn output.
  Notes   : - every path is derived from ParamStr(0), so the exe folder can be
              copied anywhere and still runs;
            - "-autotest" runs the script, writes the log plus a screenshot
              and closes the form, which is how the demo is verified.
  ----------------------------------------------------------------------------- }

{$I ..\..\src\ZS.Define.inc}
interface

uses
  Winapi.Windows, Winapi.Messages,
  System.SysUtils, System.Classes, System.Diagnostics, System.Types,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls,
  Vcl.ExtCtrls, Vcl.ComCtrls, Vcl.Imaging.pngimage,

  ZS.Core, ZS.PascalStrings, ZS.PascalScript.Engine;

type
  T_001_PascalScript_Hello_Form = class(TForm)
    Output_Memo: TMemo;
    Source_Splitter: TSplitter;
    Source_Memo: TMemo;
    Status_Bar: TStatusBar;
    Tool_Panel: TPanel;
    Run_Button: TButton;
    Reload_Button: TButton;
    Auto_Run_Check: TCheckBox;
    Hint_Label: TLabel;
    Auto_Close_Timer: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure FormDestroy(Sender: TObject);
    procedure Run_ButtonClick(Sender: TObject);
    procedure Reload_ButtonClick(Sender: TObject);
    procedure Auto_Close_TimerTimer(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
  private
    FEngine: TZPascalScriptEngine;
    FDir: string;
    FBase: string;
    FScriptFile: string;
    FLogFile: string;
    FShotFile: string;
    FElapsedMS: Double;
    FRunCount: Integer;
    FRunOK: Boolean;
    FAutoTest: Boolean;
    FLayoutOK: Boolean;
    FLayoutAfterResizeOK: Boolean;
    procedure Build_Paths;
    procedure Ensure_Script_File;
    procedure Load_Source_File;
    procedure Append_Output(const S: string);
    procedure Append_Raw(const S: string);
    procedure Capture_Output(const S: string);
    procedure Run_Script;
    procedure Save_Run_Log;
    procedure Save_Screen_Shot;
    procedure Set_Status;
    function Layout_Report: string;
    function Layout_OK: Boolean;
    procedure Check_Layout_With_Resize;
  public
  end;

var
  _001_PascalScript_Hello_Form: T_001_PascalScript_Hello_Form;

implementation

{$R *.dfm}

const
  { Fallback script. It is written next to the exe on first start so the demo
    is self contained even when only the exe is copied. }
  CDefaultScript =
    'unit HelloScript;' + sLineBreak +
    '' + sLineBreak +
    'interface' + sLineBreak +
    '' + sLineBreak +
    'function Fib(N: Integer): Integer;' + sLineBreak +
    'procedure Run;' + sLineBreak +
    '' + sLineBreak +
    'implementation' + sLineBreak +
    '' + sLineBreak +
    'function Fib(N: Integer): Integer;' + sLineBreak +
    'begin' + sLineBreak +
    '  if N < 2 then' + sLineBreak +
    '      Result := N' + sLineBreak +
    '  else' + sLineBreak +
    '      Result := Fib(N - 1) + Fib(N - 2);' + sLineBreak +
    'end;' + sLineBreak +
    '' + sLineBreak +
    'procedure Run;' + sLineBreak +
    'var' + sLineBreak +
    '  i, total: Integer;' + sLineBreak +
    '  line: string;' + sLineBreak +
    'begin' + sLineBreak +
    '  WriteLn(''PascalScript host is alive'');' + sLineBreak +
    '  total := 0;' + sLineBreak +
    '  for i := 1 to 10 do' + sLineBreak +
    '    begin' + sLineBreak +
    '      total := total + Fib(i);' + sLineBreak +
    '      WriteLn(''fib('' + IntToStr(i) + '') = '' + IntToStr(Fib(i)));' + sLineBreak +
    '    end;' + sLineBreak +
    '  WriteLn(''sum of fib(1..10) = '' + IntToStr(total));' + sLineBreak +
    '  line := ''string'';' + sLineBreak +
    '  for i := 1 to 3 do' + sLineBreak +
    '      line := line + ''+'';' + sLineBreak +
    '  WriteLn(''string building: '' + line);' + sLineBreak +
    'end;' + sLineBreak +
    '' + sLineBreak +
    'end.';

procedure T_001_PascalScript_Hello_Form.FormCreate(Sender: TObject);
begin
  FAutoTest := FindCmdLineSwitch('autotest');
  FRunCount := 0;
  FRunOK := False;
  FElapsedMS := 0;
  FLayoutOK := False;
  FLayoutAfterResizeOK := False;
  FEngine := nil;

  Build_Paths;
  Ensure_Script_File;
  Load_Source_File;

  Hint_Label.Caption := 'script file: ' + ExtractFileName(FScriptFile);
  Set_Status;

  if Auto_Run_Check.Checked or FAutoTest then
      Run_Script;

  Check_Layout_With_Resize;

  if FAutoTest then
      Auto_Close_Timer.Enabled := True;
end;

procedure T_001_PascalScript_Hello_Form.FormClose(Sender: TObject;
  var Action: TCloseAction);
begin
  { Requirement: every demo leaves its run log and a screenshot next to the
    exe, both prefixed with the exe name. }
  Save_Run_Log;
  Save_Screen_Shot;
end;

procedure T_001_PascalScript_Hello_Form.FormDestroy(Sender: TObject);
begin
  FreeAndNil(FEngine);
end;

procedure T_001_PascalScript_Hello_Form.Build_Paths;
begin
  FDir := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)));
  FBase := ChangeFileExt(ExtractFileName(ParamStr(0)), '');
  FScriptFile := FDir + FBase + '_script.pas';
  FLogFile := FDir + FBase + '_run.log';
  FShotFile := FDir + FBase + '_screen.png';
end;

procedure T_001_PascalScript_Hello_Form.Ensure_Script_File;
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

procedure T_001_PascalScript_Hello_Form.Load_Source_File;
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

procedure T_001_PascalScript_Hello_Form.Append_Output(const S: string);
begin
  Output_Memo.Lines.Add(S);
end;

procedure T_001_PascalScript_Hello_Form.Append_Raw(const S: string);
begin
  { The engine already terminates WriteLn with CRLF, so the callback text must
    be appended verbatim. Using Lines.Add here would insert one extra blank
    line per script statement. }
  Output_Memo.SelStart := Output_Memo.GetTextLen;
  Output_Memo.SelLength := 0;
  Output_Memo.SelText := S;
end;

procedure T_001_PascalScript_Hello_Form.Capture_Output(const S: string);
begin
  Append_Raw(S);
end;

procedure T_001_PascalScript_Hello_Form.Run_Script;
var
  watch: TStopwatch;
  source: string;
  ok: Boolean;
begin
  Output_Memo.Lines.BeginUpdate;
  try
    Output_Memo.Clear;
    Append_Output('--- run ' + IntToStr(FRunCount + 1) + ' ---');

    if FEngine <> nil then
        FreeAndNil(FEngine);
    FEngine := TZPascalScriptEngine.Create;
    FEngine.OnOutput := Capture_Output;

    source := Source_Memo.Text;
    watch := TStopwatch.StartNew;
    ok := FEngine.Load(source);
    if ok then
        ok := FEngine.Run('Run');
    watch.Stop;

    FElapsedMS := watch.Elapsed.TotalMilliseconds;
    Inc(FRunCount);
    FRunOK := ok;

    if not ok then
      begin
        Append_Output('');
        Append_Output('*** engine error ***');
        Append_Output(FEngine.LastError);
      end
    else
        Append_Output('--- done ---');
  finally
    Output_Memo.Lines.EndUpdate;
  end;
  Set_Status;
end;

procedure T_001_PascalScript_Hello_Form.Save_Run_Log;
var
  sl: TStringList;
begin
  if FLogFile = '' then
      Exit;
  sl := TStringList.Create;
  try
    sl.Add('PascalScript 001 - Hello Host');
    sl.Add('time       : ' + DateTimeToStr(Now));
    sl.Add('exe        : ' + ExtractFileName(ParamStr(0)));
    sl.Add('script     : ' + ExtractFileName(FScriptFile));
    sl.Add('run count  : ' + IntToStr(FRunCount));
    sl.Add('result     : ' + BoolToStr(FRunOK, True));
    sl.Add('elapsed ms : ' + FormatFloat('0.000', FElapsedMS));
    sl.Add('layout ok  : ' + BoolToStr(FLayoutOK, True) +
      '   after resize: ' + BoolToStr(FLayoutAfterResizeOK, True));
    sl.Add('layout     : ' + Layout_Report);
    sl.Add('');
    sl.Add('--- output ---');
    sl.AddStrings(Output_Memo.Lines);
    sl.SaveToFile(FLogFile, TEncoding.UTF8);
  finally
    sl.Free;
  end;
end;

procedure T_001_PascalScript_Hello_Form.Save_Screen_Shot;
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

procedure T_001_PascalScript_Hello_Form.Set_Status;
begin
  Status_Bar.Panels[0].Text := Format('script: %s   source lines: %d',
    [ExtractFileName(FScriptFile), Source_Memo.Lines.Count]);
  if FRunCount = 0 then
      Status_Bar.Panels[1].Text := 'result: not run yet'
  else if FRunOK then
      Status_Bar.Panels[1].Text := Format('result: OK   runs: %d', [FRunCount])
  else
      Status_Bar.Panels[1].Text := Format('result: ERROR   runs: %d', [FRunCount]);
  Status_Bar.Panels[2].Text := Format('%.2f ms', [FElapsedMS]);
end;

procedure T_001_PascalScript_Hello_Form.Run_ButtonClick(Sender: TObject);
begin
  Run_Script;
end;

procedure T_001_PascalScript_Hello_Form.Reload_ButtonClick(Sender: TObject);
begin
  Ensure_Script_File;
  Load_Source_File;
  Set_Status;
end;

procedure T_001_PascalScript_Hello_Form.Auto_Close_TimerTimer(Sender: TObject);
begin
  Auto_Close_Timer.Enabled := False;
  Close;
end;

procedure T_001_PascalScript_Hello_Form.FormKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  if Key = VK_F9 then
    begin
      Key := 0;
      Run_Script;
    end;
end;

function T_001_PascalScript_Hello_Form.Layout_Report: string;
begin
  Result := Format
    ('client=%dx%d toolbar=%d status=%d source=%d..%d output=%d..%d height=%d',
    [ClientWidth, ClientHeight, Tool_Panel.Height, Status_Bar.Height,
     Source_Memo.Left, Source_Memo.Left + Source_Memo.Width,
     Output_Memo.Left, Output_Memo.Left + Output_Memo.Width,
     Output_Memo.Height]);
end;

function T_001_PascalScript_Hello_Form.Layout_OK: Boolean;
begin
  { Verifies the align chain: toolbar on top, status on bottom, source memo at
    the left edge, splitter right after it and the output memo filling the
    remaining client area. Any overlap or gap fails the check. }
  Result :=
    (Source_Memo.Left = 0) and
    (Source_Memo.Top = Tool_Panel.Height) and
    (Source_Splitter.Left = Source_Memo.Left + Source_Memo.Width) and
    (Source_Splitter.Width > 0) and
    (Output_Memo.Left = Source_Splitter.Left + Source_Splitter.Width) and
    (Output_Memo.Top = Tool_Panel.Height) and
    (Output_Memo.Left + Output_Memo.Width = ClientWidth) and
    (Output_Memo.Top + Output_Memo.Height = Status_Bar.Top) and
    (Status_Bar.Top + Status_Bar.Height = ClientHeight);
end;

procedure T_001_PascalScript_Hello_Form.Check_Layout_With_Resize;
var
  w0, h0: Integer;
begin
  Application.ProcessMessages;
  FLayoutOK := Layout_OK;

  { Only the automated run resizes the window; an interactive user keeps the
    layout untouched so the screenshot matches what a human sees. }
  if not FAutoTest then
      Exit;

  w0 := Width;
  h0 := Height;
  Width := 1400;
  Height := 880;
  Application.ProcessMessages;
  FLayoutAfterResizeOK := Layout_OK;
  Width := w0;
  Height := h0;
  Application.ProcessMessages;
end;

end.
