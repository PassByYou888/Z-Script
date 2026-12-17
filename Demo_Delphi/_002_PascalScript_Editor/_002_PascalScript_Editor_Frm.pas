unit _002_PascalScript_Editor_Frm;

{ -----------------------------------------------------------------------------
  Demo 002: PascalScript Editor
  Purpose : edit a script, statically check it, run it and read the captured
            output. It shows the two entry points a real tool needs:
              engine.CheckSyntax(source, report)  - all diagnostics at once
              engine.Load + engine.Run('Run')     - execution
  Notes   : - the working file always lives in the exe folder;
            - F5 = check, F9 = run, Ctrl+S = save;
            - "-autotest" checks and runs the script, then writes the log and
              a screenshot and closes.
  ----------------------------------------------------------------------------- }

{$I ..\..\src\ZS.Define.inc}
interface

uses
  Winapi.Windows, Winapi.Messages,
  System.SysUtils, System.Classes, System.Diagnostics, System.Types, System.StrUtils,
  System.UITypes,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls,
  Vcl.ExtCtrls, Vcl.ComCtrls, Vcl.Imaging.pngimage,

  ZS.Core, ZS.PascalStrings, ZS.PascalScript.Engine;

type
  T_002_PascalScript_Editor_Form = class(TForm)
    Source_Memo: TMemo;
    Bottom_Splitter: TSplitter;
    Page_Panel: TPageControl;
    Output_Tab: TTabSheet;
    Output_Memo: TMemo;
    Diagnostics_Tab: TTabSheet;
    Diag_Memo: TMemo;
    Status_Bar: TStatusBar;
    Tool_Panel: TPanel;
    New_Button: TButton;
    Open_Button: TButton;
    Save_Button: TButton;
    Check_Button: TButton;
    Run_Button: TButton;
    Hint_Label: TLabel;
    Open_Dialog: TOpenDialog;
    Auto_Close_Timer: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure Source_MemoChange(Sender: TObject);
    procedure Source_MemoClick(Sender: TObject);
    procedure Source_MemoKeyUp(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure New_ButtonClick(Sender: TObject);
    procedure Open_ButtonClick(Sender: TObject);
    procedure Save_ButtonClick(Sender: TObject);
    procedure Check_ButtonClick(Sender: TObject);
    procedure Run_ButtonClick(Sender: TObject);
    procedure Auto_Close_TimerTimer(Sender: TObject);
  private
    FEngine: TZPascalScriptEngine;
    FDir: string;
    FBase: string;
    FScriptFile: string;
    FLogFile: string;
    FShotFile: string;
    FElapsedMS: Double;
    FRunOK: Boolean;
    FCheckOK: Boolean;
    FChecked: Boolean;
    FRunCount: Integer;
    FAutoTest: Boolean;
    FModified: Boolean;
    FLayoutOK: Boolean;
    FLayoutAfterResizeOK: Boolean;
    procedure Build_Paths;
    procedure Ensure_Script_File;
    procedure Load_Source_File;
    procedure Save_Source_File;
    procedure New_Source;
    procedure Append_Output(const S: string);
    procedure Append_Raw(const S: string);
    procedure Capture_Output(const S: string);
    procedure Check_Syntax;
    procedure Run_Script;
    procedure Set_Status;
    procedure Update_Caret;
    procedure Save_Run_Log;
    procedure Save_Screen_Shot;
    function Layout_OK: Boolean;
    function Layout_Report: string;
    procedure Check_Layout_With_Resize;
  public
  end;

var
  _002_PascalScript_Editor_Form: T_002_PascalScript_Editor_Form;

implementation

{$R *.dfm}

const
  CDefaultScript =
    'unit EditorScript;' + sLineBreak +
    '' + sLineBreak +
    'interface' + sLineBreak +
    '' + sLineBreak +
    'type' + sLineBreak +
    '  TIntArray = array of Integer;' + sLineBreak +
    '' + sLineBreak +
    'function Sum(A: TIntArray): Integer;' + sLineBreak +
    'procedure Run;' + sLineBreak +
    '' + sLineBreak +
    'implementation' + sLineBreak +
    '' + sLineBreak +
    'function Sum(A: TIntArray): Integer;' + sLineBreak +
    'var' + sLineBreak +
    '  i: Integer;' + sLineBreak +
    'begin' + sLineBreak +
    '  Result := 0;' + sLineBreak +
    '  for i := 0 to High(A) do' + sLineBreak +
    '      Result := Result + A[i];' + sLineBreak +
    'end;' + sLineBreak +
    '' + sLineBreak +
    'procedure Run;' + sLineBreak +
    'var' + sLineBreak +
    '  A: TIntArray;' + sLineBreak +
    '  i, j, t: Integer;' + sLineBreak +
    'begin' + sLineBreak +
    '  SetLength(A, 8);' + sLineBreak +
    '  for i := 0 to High(A) do' + sLineBreak +
    '      A[i] := (i * 37) mod 11;' + sLineBreak +
    '  WriteLn(''before sort:'');' + sLineBreak +
    '  for i := 0 to High(A) do' + sLineBreak +
    '      WriteLn(''  ['' + IntToStr(i) + ''] = '' + IntToStr(A[i]));' + sLineBreak +
    '  for i := 0 to High(A) - 1 do' + sLineBreak +
    '    for j := 0 to High(A) - 1 - i do' + sLineBreak +
    '      if A[j] > A[j + 1] then' + sLineBreak +
    '        begin' + sLineBreak +
    '          t := A[j];' + sLineBreak +
    '          A[j] := A[j + 1];' + sLineBreak +
    '          A[j + 1] := t;' + sLineBreak +
    '        end;' + sLineBreak +
    '  WriteLn(''after sort:'');' + sLineBreak +
    '  for i := 0 to High(A) do' + sLineBreak +
    '      WriteLn(''  ['' + IntToStr(i) + ''] = '' + IntToStr(A[i]));' + sLineBreak +
    '  WriteLn(''sum = '' + IntToStr(Sum(A)));' + sLineBreak +
    'end;' + sLineBreak +
    '' + sLineBreak +
    'end.';

procedure T_002_PascalScript_Editor_Form.FormCreate(Sender: TObject);
begin
  FAutoTest := FindCmdLineSwitch('autotest');
  FEngine := nil;
  FRunCount := 0;
  FRunOK := False;
  FCheckOK := False;
  FChecked := False;
  FModified := False;
  FElapsedMS := 0;
  FLayoutOK := False;
  FLayoutAfterResizeOK := False;

  Build_Paths;
  Open_Dialog.InitialDir := FDir;

  FEngine := TZPascalScriptEngine.Create;
  FEngine.OnOutput := Capture_Output;

  Ensure_Script_File;
  Load_Source_File;
  Update_Caret;
  Set_Status;

  if FAutoTest then
    begin
      Check_Syntax;
      Run_Script;
      Check_Layout_With_Resize;
      Auto_Close_Timer.Enabled := True;
    end;
end;

procedure T_002_PascalScript_Editor_Form.FormClose(Sender: TObject;
  var Action: TCloseAction);
begin
  Save_Run_Log;
  Save_Screen_Shot;
end;

procedure T_002_PascalScript_Editor_Form.FormDestroy(Sender: TObject);
begin
  FreeAndNil(FEngine);
end;

procedure T_002_PascalScript_Editor_Form.Build_Paths;
begin
  FDir := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)));
  FBase := ChangeFileExt(ExtractFileName(ParamStr(0)), '');
  FScriptFile := FDir + FBase + '_script.pas';
  FLogFile := FDir + FBase + '_run.log';
  FShotFile := FDir + FBase + '_screen.png';
end;

procedure T_002_PascalScript_Editor_Form.Ensure_Script_File;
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

procedure T_002_PascalScript_Editor_Form.Load_Source_File;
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
  FModified := False;
end;

procedure T_002_PascalScript_Editor_Form.Save_Source_File;
var
  sl: TStringList;
begin
  sl := TStringList.Create;
  try
    sl.Assign(Source_Memo.Lines);
    sl.SaveToFile(FScriptFile);
  finally
    sl.Free;
  end;
  FModified := False;
  Set_Status;
end;

procedure T_002_PascalScript_Editor_Form.New_Source;
begin
  { A new document is still written next to the exe, so the demo never depends
    on a temp path the user cannot find again. }
  FScriptFile := FDir + FBase + '_untitled.pas';
  Source_Memo.Lines.Text := CDefaultScript;
  FModified := True;
  Save_Source_File;
  Diag_Memo.Clear;
  Set_Status;
end;

procedure T_002_PascalScript_Editor_Form.Append_Output(const S: string);
begin
  Output_Memo.Lines.Add(S);
end;

procedure T_002_PascalScript_Editor_Form.Append_Raw(const S: string);
begin
  Output_Memo.SelStart := Output_Memo.GetTextLen;
  Output_Memo.SelLength := 0;
  Output_Memo.SelText := S;
end;

procedure T_002_PascalScript_Editor_Form.Capture_Output(const S: string);
begin
  Append_Raw(S);
end;

procedure T_002_PascalScript_Editor_Form.Check_Syntax;
var
  report: string;
  ok: Boolean;
begin
  Diag_Memo.Clear;
  Page_Panel.ActivePage := Diagnostics_Tab;
  Diag_Memo.Lines.Add('checking ' + ExtractFileName(FScriptFile) + ' ...');

  ok := FEngine.CheckSyntax(Source_Memo.Text, report);
  FChecked := True;
  FCheckOK := ok;

  if ok then
      Diag_Memo.Lines.Add('syntax clean: no diagnostic reported')
  else
    begin
      Diag_Memo.Lines.Add('syntax check failed:');
      if report <> '' then
          Diag_Memo.Lines.Add(report)
      else
          Diag_Memo.Lines.Add('(the checker returned no text; see engine error below)');
      if FEngine.LastError <> '' then
          Diag_Memo.Lines.Add('engine: ' + FEngine.LastError);
    end;
  Set_Status;
end;

procedure T_002_PascalScript_Editor_Form.Run_Script;
var
  watch: TStopwatch;
  ok: Boolean;
begin
  Output_Memo.Lines.BeginUpdate;
  try
    Output_Memo.Clear;
    Append_Output('--- run ' + IntToStr(FRunCount + 1) + ' of ' +
      ExtractFileName(FScriptFile) + ' ---');

    watch := TStopwatch.StartNew;
    ok := FEngine.Load(Source_Memo.Text);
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
        Diag_Memo.Lines.Add('run ' + IntToStr(FRunCount) + ': ' + FEngine.LastError);
      end
    else
        Append_Output('--- done ---');
  finally
    Output_Memo.Lines.EndUpdate;
  end;
  Page_Panel.ActivePage := Output_Tab;
  Set_Status;
end;

procedure T_002_PascalScript_Editor_Form.Set_Status;
begin
  Status_Bar.Panels[1].Text := Format('file: %s%s   lines: %d',
    [ExtractFileName(FScriptFile), IfThen(FModified, ' *', ''), Source_Memo.Lines.Count]);
  if not FChecked then
      Status_Bar.Panels[2].Text := 'check: not run'
  else if FCheckOK then
      Status_Bar.Panels[2].Text := 'check: clean'
  else
      Status_Bar.Panels[2].Text := 'check: errors';
  if FRunCount = 0 then
      Status_Bar.Panels[3].Text := 'run: not yet'
  else if FRunOK then
      Status_Bar.Panels[3].Text := Format('run: OK %.1f ms', [FElapsedMS])
  else
      Status_Bar.Panels[3].Text := 'run: ERROR';
end;

procedure T_002_PascalScript_Editor_Form.Update_Caret;
begin
  Status_Bar.Panels[0].Text := Format('Ln %d, Col %d',
    [Source_Memo.CaretPos.Y + 1, Source_Memo.CaretPos.X + 1]);
end;

procedure T_002_PascalScript_Editor_Form.Save_Run_Log;
var
  sl: TStringList;
begin
  if FLogFile = '' then
      Exit;
  sl := TStringList.Create;
  try
    sl.Add('PascalScript 002 - Script Editor');
    sl.Add('time       : ' + DateTimeToStr(Now));
    sl.Add('exe        : ' + ExtractFileName(ParamStr(0)));
    sl.Add('file       : ' + ExtractFileName(FScriptFile));
    sl.Add('check      : ' + BoolToStr(FCheckOK, True));
    sl.Add('run count  : ' + IntToStr(FRunCount));
    sl.Add('run result : ' + BoolToStr(FRunOK, True));
    sl.Add('elapsed ms : ' + FormatFloat('0.000', FElapsedMS));
    sl.Add('layout ok  : ' + BoolToStr(FLayoutOK, True) +
      '   after resize: ' + BoolToStr(FLayoutAfterResizeOK, True));
    sl.Add('layout     : ' + Layout_Report);
    sl.Add('');
    sl.Add('--- diagnostics ---');
    sl.AddStrings(Diag_Memo.Lines);
    sl.Add('');
    sl.Add('--- output ---');
    sl.AddStrings(Output_Memo.Lines);
    sl.SaveToFile(FLogFile, TEncoding.UTF8);
  finally
    sl.Free;
  end;
end;

procedure T_002_PascalScript_Editor_Form.Save_Screen_Shot;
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

function T_002_PascalScript_Editor_Form.Layout_OK: Boolean;
begin
  Result :=
    (Source_Memo.Left = 0) and
    (Source_Memo.Top = Tool_Panel.Height) and
    (Source_Memo.Width = ClientWidth) and
    (Source_Memo.Top + Source_Memo.Height = Bottom_Splitter.Top) and
    (Page_Panel.Top = Bottom_Splitter.Top + Bottom_Splitter.Height) and
    (Page_Panel.Width = ClientWidth) and
    (Page_Panel.Top + Page_Panel.Height = Status_Bar.Top) and
    (Status_Bar.Top + Status_Bar.Height = ClientHeight) and
    (Output_Memo.Width = Output_Tab.ClientWidth) and
    (Output_Memo.Height = Output_Tab.ClientHeight) and
    (Output_Tab.Width <= Page_Panel.ClientWidth) and
    (Output_Tab.Height <= Page_Panel.ClientHeight);
end;

function T_002_PascalScript_Editor_Form.Layout_Report: string;
begin
  Result := Format
    ('client=%dx%d toolbar=%d editor=%d..%d page=%d..%d status=%d',
    [ClientWidth, ClientHeight, Tool_Panel.Height,
     Source_Memo.Top, Source_Memo.Top + Source_Memo.Height,
     Page_Panel.Top, Page_Panel.Top + Page_Panel.Height, Status_Bar.Top]);
  Result := Result + sLineBreak + Format
    ('  src(0=%d top=%d/%d w=%d/%d bottom=%d split=%d) page(top=%d splitbottom=%d w=%d/%d bottom=%d status=%d) ' +
     'status(bottom=%d h=%d) tab(%dx%d page=%dx%d) out(%dx%d)',
    [Source_Memo.Left, Source_Memo.Top, Tool_Panel.Height,
     Source_Memo.Width, ClientWidth, Source_Memo.Top + Source_Memo.Height,
     Bottom_Splitter.Top, Page_Panel.Top,
     Bottom_Splitter.Top + Bottom_Splitter.Height,
     Page_Panel.Width, ClientWidth, Page_Panel.Top + Page_Panel.Height,
     Status_Bar.Top, Status_Bar.Top + Status_Bar.Height, Status_Bar.Height,
     Output_Tab.ClientWidth, Output_Tab.ClientHeight,
     Page_Panel.ClientWidth, Page_Panel.ClientHeight,
     Output_Memo.Width, Output_Memo.Height]);
end;

procedure T_002_PascalScript_Editor_Form.Check_Layout_With_Resize;
var
  w0, h0: Integer;
begin
  Application.ProcessMessages;
  FLayoutOK := Layout_OK;
  if not FAutoTest then
      Exit;
  w0 := Width;
  h0 := Height;
  Width := 1480;
  Height := 940;
  Application.ProcessMessages;
  FLayoutAfterResizeOK := Layout_OK;
  Width := w0;
  Height := h0;
  Application.ProcessMessages;
end;

procedure T_002_PascalScript_Editor_Form.FormKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  if (Key = Ord('S')) and (ssCtrl in Shift) then
    begin
      Key := 0;
      Save_Source_File;
      Exit;
    end;
  case Key of
    VK_F5:
      begin
        Key := 0;
        Check_Syntax;
      end;
    VK_F9:
      begin
        Key := 0;
        Run_Script;
      end;
  end;
end;

procedure T_002_PascalScript_Editor_Form.Source_MemoChange(Sender: TObject);
begin
  FModified := True;
  Set_Status;
end;

procedure T_002_PascalScript_Editor_Form.Source_MemoClick(Sender: TObject);
begin
  Update_Caret;
end;

procedure T_002_PascalScript_Editor_Form.Source_MemoKeyUp(Sender: TObject;
  var Key: Word; Shift: TShiftState);
begin
  Update_Caret;
end;

procedure T_002_PascalScript_Editor_Form.New_ButtonClick(Sender: TObject);
begin
  New_Source;
end;

procedure T_002_PascalScript_Editor_Form.Open_ButtonClick(Sender: TObject);
var
  target, dir: string;
begin
  Open_Dialog.InitialDir := FDir;
  if not Open_Dialog.Execute then
      Exit;
  target := ExpandFileName(Open_Dialog.FileName);
  dir := ExcludeTrailingPathDelimiter(FDir);
  { The demo contract is "all files live next to the exe". Opening a script
    from elsewhere would silently break that, so it is rejected with a hint. }
  if not SameText(ExtractFileDir(target), dir) then
    begin
      MessageDlg('This demo only opens scripts stored in its own folder:' +
        sLineBreak + dir, mtWarning, [mbOK], 0);
      Exit;
    end;
  FScriptFile := target;
  Load_Source_File;
  Diag_Memo.Clear;
  Output_Memo.Clear;
  Update_Caret;
  Set_Status;
end;

procedure T_002_PascalScript_Editor_Form.Save_ButtonClick(Sender: TObject);
begin
  Save_Source_File;
end;

procedure T_002_PascalScript_Editor_Form.Check_ButtonClick(Sender: TObject);
begin
  Check_Syntax;
end;

procedure T_002_PascalScript_Editor_Form.Run_ButtonClick(Sender: TObject);
begin
  Run_Script;
end;

procedure T_002_PascalScript_Editor_Form.Auto_Close_TimerTimer(Sender: TObject);
begin
  Auto_Close_Timer.Enabled := False;
  Close;
end;

end.
