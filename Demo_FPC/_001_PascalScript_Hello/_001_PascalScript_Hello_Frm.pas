unit _001_PascalScript_Hello_Frm;

{ -----------------------------------------------------------------------------
  Demo 001: PascalScript Hello Host  (Lazarus / FPC port of
  S:\PascalScript_Demo\_001_PascalScript_Hello)

  Purpose : smallest GUI host for the Z PascalScript engine. It loads a script
            file that lives next to the exe, runs the "Run" procedure and
            mirrors the captured WriteLn output.
  Port    : VCL -> LCL, 1:1. The .dfm became a .lfm, nothing was rebuilt in
            code and no control changed its role. TStopwatch became the QPC
            helper in PascalScriptDemo.Kit, TPngImage became KitSaveFormPng,
            TEncoding.UTF8 became KitSaveUtf8Text, and the engine is released
            through DisposeObject (the Z family way) instead of FreeAndNil.
  Files   : <exe>_script.pas is created on first start, <exe>_run.log and
            <exe>_screen.png are written on close. All of them sit next to the
            exe, so the exe folder can be copied anywhere.
  ----------------------------------------------------------------------------- }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, LCLType, Graphics, Controls, Forms, StdCtrls, ExtCtrls,
  ComCtrls,
  ZS.Core, ZS.PascalStrings, ZS.PascalScript.Engine, PascalScriptDemo.Kit;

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
    procedure FormShow(Sender: TObject);
    procedure FormClose(Sender: TObject; var ACloseAction: TCloseAction);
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
    FShotOK: Boolean;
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

{$R *.lfm}

const
  { Fallback script. It is written next to the exe on first start so the demo
    is self contained even when only the exe is copied. }
  CDefaultScript =
    'unit HelloScript;' + LineEnding +
    '' + LineEnding +
    'interface' + LineEnding +
    '' + LineEnding +
    'function Fib(N: Integer): Integer;' + LineEnding +
    'procedure Run;' + LineEnding +
    '' + LineEnding +
    'implementation' + LineEnding +
    '' + LineEnding +
    'function Fib(N: Integer): Integer;' + LineEnding +
    'begin' + LineEnding +
    '  if N < 2 then' + LineEnding +
    '      Result := N' + LineEnding +
    '  else' + LineEnding +
    '      Result := Fib(N - 1) + Fib(N - 2);' + LineEnding +
    'end;' + LineEnding +
    '' + LineEnding +
    'procedure Run;' + LineEnding +
    'var' + LineEnding +
    '  i, total: Integer;' + LineEnding +
    '  line: string;' + LineEnding +
    'begin' + LineEnding +
    '  WriteLn(''PascalScript host is alive'');' + LineEnding +
    '  total := 0;' + LineEnding +
    '  for i := 1 to 10 do' + LineEnding +
    '    begin' + LineEnding +
    '      total := total + Fib(i);' + LineEnding +
    '      WriteLn(''fib('' + IntToStr(i) + '') = '' + IntToStr(Fib(i)));' + LineEnding +
    '    end;' + LineEnding +
    '  WriteLn(''sum of fib(1..10) = '' + IntToStr(total));' + LineEnding +
    '  line := ''string'';' + LineEnding +
    '  for i := 1 to 3 do' + LineEnding +
    '      line := line + ''+'';' + LineEnding +
    '  WriteLn(''string building: '' + line);' + LineEnding +
    'end;' + LineEnding +
    '' + LineEnding +
    'end.';

procedure T_001_PascalScript_Hello_Form.FormCreate(Sender: TObject);
begin
  FAutoTest := KitHasSwitch('autotest');
  FRunCount := 0;
  FRunOK := False;
  FShotOK := False;
  FElapsedMS := 0;
  FLayoutOK := False;
  FLayoutAfterResizeOK := False;
  FEngine := nil;

  Build_Paths;
  Ensure_Script_File;
  Load_Source_File;

  Hint_Label.Caption := 'script file: ' + ExtractFileName(FScriptFile);
  Set_Status;

  { The script is started from OnShow, not here: LCL only lets a memo accept
    SelText once its window handle exists, and inside OnCreate the output memo
    has no handle yet, so every captured WriteLn would be dropped. }
  if FAutoTest then
      Auto_Close_Timer.Enabled := True;
end;

procedure T_001_PascalScript_Hello_Form.FormShow(Sender: TObject);
begin
  if (FRunCount = 0) and (Auto_Run_Check.Checked or FAutoTest) then
      Run_Script;
  { The layout check also belongs here: LCL publishes final control bounds only
    after the window is mapped. }
  Check_Layout_With_Resize;
end;

procedure T_001_PascalScript_Hello_Form.FormClose(Sender: TObject;
  var ACloseAction: TCloseAction);
begin
  { Requirement: every demo leaves its run log and a screenshot next to the
    exe, both prefixed with the exe name. The screenshot is taken first so the
    log can record whether it actually landed. }
  if not FShotOK then
      Save_Screen_Shot;
  Save_Run_Log;
end;

procedure T_001_PascalScript_Hello_Form.FormDestroy(Sender: TObject);
begin
  if FEngine <> nil then
      DisposeObject(FEngine);
  FEngine := nil;
end;

procedure T_001_PascalScript_Hello_Form.Build_Paths;
begin
  FDir := ExeFolder;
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
    KitSaveUtf8Text(FScriptFile, sl);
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
    if KitLoadText(FScriptFile, sl) then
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
    be appended verbatim; Lines.Add would insert one extra blank line per
    statement. The Kit lifts the read-only flag for the insert, because LCL
    otherwise drops SelText without raising. }
  KitMemoAppendRaw(Output_Memo, S);
end;

procedure T_001_PascalScript_Hello_Form.Capture_Output(const S: string);
begin
  Append_Raw(S);
end;

procedure T_001_PascalScript_Hello_Form.Run_Script;
var
  ticks: Int64;
  source: string;
  ok: Boolean;
begin
  Output_Memo.Lines.BeginUpdate;
  try
    Output_Memo.Clear;
    Append_Output('--- run ' + IntToStr(FRunCount + 1) + ' ---');

    if FEngine <> nil then
      begin
        DisposeObject(FEngine);
        FEngine := nil;
      end;
    FEngine := TZPascalScriptEngine.Create;
    FEngine.OnOutput := @Capture_Output;

    source := Source_Memo.Text;
    ticks := KitQpc;
    ok := FEngine.Load(source);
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
    sl.Add('result     : ' + KitBoolStr(FRunOK));
    sl.Add('elapsed ms : ' + FormatFloat('0.000', FElapsedMS));
    sl.Add('layout ok  : ' + KitBoolStr(FLayoutOK) +
      '   after resize: ' + KitBoolStr(FLayoutAfterResizeOK));
    sl.Add('layout     : ' + Layout_Report);
    sl.Add('screenshot : ' + KitBoolStr(FShotOK));
    sl.Add('');
    sl.Add('--- output ---');
    sl.AddStrings(Output_Memo.Lines);
    KitSaveUtf8Text(FLogFile, sl);
  finally
    sl.Free;
  end;
end;

procedure T_001_PascalScript_Hello_Form.Save_Screen_Shot;
begin
  if FShotFile = '' then
      Exit;
  FShotOK := KitSaveFormPng(Self, FShotFile);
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
  { Capture while the window is still on screen: GetFormImage needs a visible
    form, and OnClose runs after the window manager has started to hide it. }
  Application.ProcessMessages;
  Save_Screen_Shot;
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
  { Every number the Layout_OK test reads is printed here, so a failed check can
    be diagnosed from the log alone. }
  Result := Format
    ('client=%dx%d toolbar=%d status=%d@%d source=%d..%d@%d splitter=%d..%d output=%d..%d@%d..%d',
    [ClientWidth, ClientHeight, Tool_Panel.Height, Status_Bar.Height, Status_Bar.Top,
     Source_Memo.Left, Source_Memo.Left + Source_Memo.Width, Source_Memo.Top,
     Source_Splitter.Left, Source_Splitter.Left + Source_Splitter.Width,
     Output_Memo.Left, Output_Memo.Left + Output_Memo.Width,
     Output_Memo.Top, Output_Memo.Top + Output_Memo.Height]);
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
