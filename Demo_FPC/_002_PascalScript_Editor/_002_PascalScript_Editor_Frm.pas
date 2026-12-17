unit _002_PascalScript_Editor_Frm;

{ -----------------------------------------------------------------------------
  Demo 002: PascalScript Editor  (Lazarus / FPC port of
  S:\PascalScript_Demo\_002_PascalScript_Editor)

  Purpose : edit a script, statically check it, run it and read the captured
            output. It shows the two entry points a real tool needs:
              engine.CheckSyntax(source, report)  - all diagnostics at once
              engine.Load + engine.Run('Run')     - execution
  Port    : VCL -> LCL, 1:1 controls. The .dfm became a .lfm. The script is
            checked and run from OnShow instead of OnCreate, because an LCL memo
            cannot accept SelText before its handle exists; the screenshot is
            taken from the autotest timer while the window is still visible.
            Engine released with DisposeObject, timing through KitQpc.
  Files   : <exe>_script.pas (created on first start), <exe>_untitled.pas (New),
            <exe>_run.log and <exe>_screen.png on close - all next to the exe.
  ----------------------------------------------------------------------------- }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, StrUtils, LCLType, Graphics, Controls, Forms, Dialogs,
  StdCtrls, ExtCtrls, ComCtrls,
  ZS.Core, ZS.PascalStrings, ZS.PascalScript.Engine, PascalScriptDemo.Kit;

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
    procedure FormShow(Sender: TObject);
    procedure FormClose(Sender: TObject; var ACloseAction: TCloseAction);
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
    FShotOK: Boolean;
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

{$R *.lfm}

const
  CDefaultScript =
    'unit EditorScript;' + LineEnding +
    '' + LineEnding +
    'interface' + LineEnding +
    '' + LineEnding +
    'type' + LineEnding +
    '  TIntArray = array of Integer;' + LineEnding +
    '' + LineEnding +
    'function Sum(A: TIntArray): Integer;' + LineEnding +
    'procedure Run;' + LineEnding +
    '' + LineEnding +
    'implementation' + LineEnding +
    '' + LineEnding +
    'function Sum(A: TIntArray): Integer;' + LineEnding +
    'var' + LineEnding +
    '  i: Integer;' + LineEnding +
    'begin' + LineEnding +
    '  Result := 0;' + LineEnding +
    '  for i := 0 to High(A) do' + LineEnding +
    '      Result := Result + A[i];' + LineEnding +
    'end;' + LineEnding +
    '' + LineEnding +
    'procedure Run;' + LineEnding +
    'var' + LineEnding +
    '  A: TIntArray;' + LineEnding +
    '  i, j, t: Integer;' + LineEnding +
    'begin' + LineEnding +
    '  SetLength(A, 8);' + LineEnding +
    '  for i := 0 to High(A) do' + LineEnding +
    '      A[i] := (i * 37) mod 11;' + LineEnding +
    '  WriteLn(''before sort:'');' + LineEnding +
    '  for i := 0 to High(A) do' + LineEnding +
    '      WriteLn(''  ['' + IntToStr(i) + ''] = '' + IntToStr(A[i]));' + LineEnding +
    '  for i := 0 to High(A) - 1 do' + LineEnding +
    '    for j := 0 to High(A) - 1 - i do' + LineEnding +
    '      if A[j] > A[j + 1] then' + LineEnding +
    '        begin' + LineEnding +
    '          t := A[j];' + LineEnding +
    '          A[j] := A[j + 1];' + LineEnding +
    '          A[j + 1] := t;' + LineEnding +
    '        end;' + LineEnding +
    '  WriteLn(''after sort:'');' + LineEnding +
    '  for i := 0 to High(A) do' + LineEnding +
    '      WriteLn(''  ['' + IntToStr(i) + ''] = '' + IntToStr(A[i]));' + LineEnding +
    '  WriteLn(''sum = '' + IntToStr(Sum(A)));' + LineEnding +
    'end;' + LineEnding +
    '' + LineEnding +
    'end.';

procedure T_002_PascalScript_Editor_Form.FormCreate(Sender: TObject);
begin
  FAutoTest := KitHasSwitch('autotest');
  FEngine := nil;
  FRunCount := 0;
  FRunOK := False;
  FCheckOK := False;
  FChecked := False;
  FModified := False;
  FShotOK := False;
  FElapsedMS := 0;
  FLayoutOK := False;
  FLayoutAfterResizeOK := False;

  Build_Paths;
  Open_Dialog.InitialDir := FDir;

  FEngine := TZPascalScriptEngine.Create;
  FEngine.OnOutput := @Capture_Output;

  Ensure_Script_File;
  Load_Source_File;
  Update_Caret;
  Set_Status;

  if FAutoTest then
      Auto_Close_Timer.Enabled := True;
end;

procedure T_002_PascalScript_Editor_Form.FormShow(Sender: TObject);
begin
  { Check and run once the window exists: an LCL memo without a handle silently
    swallows SelText, and control bounds are design-time values until then. }
  if FAutoTest and (FRunCount = 0) then
    begin
      Check_Syntax;
      Run_Script;
    end;
  Check_Layout_With_Resize;
end;

procedure T_002_PascalScript_Editor_Form.FormClose(Sender: TObject;
  var ACloseAction: TCloseAction);
begin
  if not FShotOK then
      Save_Screen_Shot;
  Save_Run_Log;
end;

procedure T_002_PascalScript_Editor_Form.FormDestroy(Sender: TObject);
begin
  if FEngine <> nil then
      DisposeObject(FEngine);
  FEngine := nil;
end;

procedure T_002_PascalScript_Editor_Form.Build_Paths;
begin
  FDir := ExeFolder;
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
    KitSaveUtf8Text(FScriptFile, sl);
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
    if KitLoadText(FScriptFile, sl) then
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
    KitSaveUtf8Text(FScriptFile, sl);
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
  { The engine already ends every WriteLn with CRLF, so the text is appended
    verbatim. The Kit handles the read-only memo, which LCL would otherwise
    refuse to write into silently. }
  KitMemoAppendRaw(Output_Memo, S);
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
  ticks: Int64;
  ok: Boolean;
begin
  Output_Memo.Lines.BeginUpdate;
  try
    Output_Memo.Clear;
    Append_Output('--- run ' + IntToStr(FRunCount + 1) + ' of ' +
      ExtractFileName(FScriptFile) + ' ---');

    ticks := KitQpc;
    ok := FEngine.Load(Source_Memo.Text);
    if ok then
        ok := FEngine.Run('Run');

    FElapsedMS := KitMsSince(ticks);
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
    sl.Add('check      : ' + KitBoolStr(FCheckOK));
    sl.Add('run count  : ' + IntToStr(FRunCount));
    sl.Add('run result : ' + KitBoolStr(FRunOK));
    sl.Add('elapsed ms : ' + FormatFloat('0.000', FElapsedMS));
    sl.Add('layout ok  : ' + KitBoolStr(FLayoutOK) +
      '   after resize: ' + KitBoolStr(FLayoutAfterResizeOK));
    sl.Add('layout     : ' + Layout_Report);
    sl.Add('screenshot : ' + KitBoolStr(FShotOK));
    sl.Add('');
    sl.Add('--- diagnostics ---');
    sl.AddStrings(Diag_Memo.Lines);
    sl.Add('');
    sl.Add('--- output ---');
    sl.AddStrings(Output_Memo.Lines);
    KitSaveUtf8Text(FLogFile, sl);
  finally
    sl.Free;
  end;
end;

procedure T_002_PascalScript_Editor_Form.Save_Screen_Shot;
begin
  if FShotFile = '' then
      Exit;
  FShotOK := KitSaveFormPng(Self, FShotFile);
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
  Result := Result + LineEnding + Format
    ('  src(left=%d top=%d/%d w=%d/%d bottom=%d split=%d) page(top=%d splitbottom=%d w=%d/%d bottom=%d status=%d) ' +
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
        LineEnding + dir, mtWarning, [mbOK], 0);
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
  Application.ProcessMessages;
  Save_Screen_Shot;
  Auto_Close_Timer.Enabled := False;
  Close;
end;

end.
