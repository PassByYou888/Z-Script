unit _005_PascalScript_Units_Frm;

{ -----------------------------------------------------------------------------
  Demo 005: PascalScript Unit System  (Lazarus / FPC port of
  S:\PascalScript_Demo\_005_PascalScript_Units)

  Purpose : show how the engine resolves a "uses" clause against loose source
            files that live in the exe folder.
              * three unit files are created next to the exe on first run;
              * every unit name is bound to its file through UnitAliases, so the
                file names may carry the demo prefix without breaking the
                language rule that a unit is found by its unit name;
              * UnitSearchPaths stays empty, which keeps the lookup local and
                makes the demo relocatable;
              * StrictUnitResolution is on, so a missing unit becomes a load
                error instead of a silently empty implementation.
  Port    : append-only memo writes go through the Kit (LCL refuses SelText on a
            read-only memo), engine.Free became DisposeObject, GetTickCount
            became KitQpc, and the PNG capture uses KitSaveFormPng.
  Notes   : - "-autotest" runs the project, validates the layout, then closes.
            - Source copy carries one deliberate change: the hint label used
              ExtractFileName(FDir) on a trailing-delimiter path, which always
              yields an empty string in Delphi as well; the folder name is now
              derived from the path without its delimiter.
  ----------------------------------------------------------------------------- }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, StrUtils, LCLType, Graphics, Controls, Forms,
  StdCtrls, ExtCtrls, ComCtrls,
  ZS.Core, ZS.PascalStrings, ZS.PascalScript.Engine, ZS.PascalScript.UnitResolver,
  PascalScriptDemo.Kit;

type
  T_005_PascalScript_Units_Form = class(TForm)
    Tool_Panel: TPanel;
    Run_Button: TButton;
    Reload_Button: TButton;
    Hint_Label: TLabel;
    Status_Bar: TStatusBar;
    Left_Panel: TPanel;
    Units_Group: TGroupBox;
    Units_List: TListBox;
    Split_Left: TSplitter;
    Right_Panel: TPanel;
    Source_Group: TGroupBox;
    Source_Memo: TMemo;
    Split_H: TSplitter;
    Output_Group: TGroupBox;
    Output_Memo: TMemo;
    Ui_Timer: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormClose(Sender: TObject; var ACloseAction: TCloseAction);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure Run_ButtonClick(Sender: TObject);
    procedure Reload_ButtonClick(Sender: TObject);
    procedure Units_ListClick(Sender: TObject);
    procedure Ui_TimerTimer(Sender: TObject);
  private
    FDir: string;
    FBase: string;
    FMainFile: string;
    FUnitFiles: TStringList;      // unit name = file name pairs, in load order
    FLogFile: string;
    FShotFile: string;
    FDiagFile: string;
    FAutoTest: Boolean;
    FRunOK: Boolean;
    FRunError: string;
    FElapsedMS: Double;
    FLayoutOK: Boolean;
    FLayoutAfterResizeOK: Boolean;
    FShotOK: Boolean;
    procedure Build_Paths;
    procedure Ensure_Project_Files;
    procedure Load_Project;
    procedure Show_Unit_Source(ASelected: Integer);
    procedure Append_Raw(const S: string);
    procedure Engine_Output(const S: string);
    procedure Run_Script;
    function Layout_OK: Boolean;
    function Layout_Report: string;
    procedure Check_Layout_With_Resize;
    procedure Save_Run_Log;
    procedure Save_Screen_Shot;
    procedure Diag(const AText: string);
  public
  end;

var
  _005_PascalScript_Units_Form: T_005_PascalScript_Units_Form;

implementation

{$R *.lfm}

const
  CMainUnitName = 'MainUnit';
  CMathUnitName = 'MathLib';
  CTextUnitName = 'TextLib';

  CMainSource =
    'unit MainUnit;' + LineEnding +
    '' + LineEnding +
    'interface' + LineEnding +
    '' + LineEnding +
    'uses MathLib, TextLib;' + LineEnding +
    '' + LineEnding +
    'procedure Go;' + LineEnding +
    '' + LineEnding +
    'implementation' + LineEnding +
    '' + LineEnding +
    'procedure Go;' + LineEnding +
    'var' + LineEnding +
    '  i, s: Integer;' + LineEnding +
    'begin' + LineEnding +
    '  WriteLn(''Add(2, 3) = '' + IntToStr(Add(2, 3)));' + LineEnding +
    '  WriteLn(''Fact(6) = '' + IntToStr(Fact(6)));' + LineEnding +
    '  WriteLn(''Repeat_Str(ab, 3) = '' + Repeat_Str(''ab'', 3));' + LineEnding +
    '  WriteLn(''Join_With = '' + Join_With(''-'', ''alpha'', ''beta'', ''gamma''));' + LineEnding +
    '  s := 0;' + LineEnding +
    '  for i := 1 to 5 do' + LineEnding +
    '      s := s + Add(i, i);' + LineEnding +
    '  WriteLn(''sum = '' + IntToStr(s));' + LineEnding +
    'end;' + LineEnding +
    '' + LineEnding +
    'end.';

  CMathSource =
    'unit MathLib;' + LineEnding +
    '' + LineEnding +
    'interface' + LineEnding +
    '' + LineEnding +
    'function Add(A, B: Integer): Integer;' + LineEnding +
    'function Fact(N: Integer): Integer;' + LineEnding +
    '' + LineEnding +
    'implementation' + LineEnding +
    '' + LineEnding +
    'function Add(A, B: Integer): Integer;' + LineEnding +
    'begin' + LineEnding +
    '  Result := A + B;' + LineEnding +
    'end;' + LineEnding +
    '' + LineEnding +
    'function Fact(N: Integer): Integer;' + LineEnding +
    'begin' + LineEnding +
    '  if N <= 1 then' + LineEnding +
    '      Result := 1' + LineEnding +
    '  else' + LineEnding +
    '      Result := N * Fact(N - 1);' + LineEnding +
    'end;' + LineEnding +
    '' + LineEnding +
    'end.';

  CTextSource =
    'unit TextLib;' + LineEnding +
    '' + LineEnding +
    'interface' + LineEnding +
    '' + LineEnding +
    'function Repeat_Str(const S: string; N: Integer): string;' + LineEnding +
    'function Join_With(const Sep, A, B, C: string): string;' + LineEnding +
    '' + LineEnding +
    'implementation' + LineEnding +
    '' + LineEnding +
    'function Repeat_Str(const S: string; N: Integer): string;' + LineEnding +
    'var' + LineEnding +
    '  i: Integer;' + LineEnding +
    'begin' + LineEnding +
    '  Result := '''';' + LineEnding +
    '  for i := 1 to N do' + LineEnding +
    '      Result := Result + S;' + LineEnding +
    'end;' + LineEnding +
    '' + LineEnding +
    'function Join_With(const Sep, A, B, C: string): string;' + LineEnding +
    'begin' + LineEnding +
    '  Result := A + Sep + B + Sep + C;' + LineEnding +
    'end;' + LineEnding +
    '' + LineEnding +
    'end.';

procedure T_005_PascalScript_Units_Form.FormCreate(Sender: TObject);
var
  folderName: string;
begin
  FAutoTest := KitHasSwitch('autotest');
  FRunOK := False;
  FRunError := '';
  FElapsedMS := 0;
  FLayoutOK := False;
  FLayoutAfterResizeOK := False;
  FShotOK := False;

  FUnitFiles := TStringList.Create;
  FUnitFiles.NameValueSeparator := '=';

  Build_Paths;
  Ensure_Project_Files;
  Load_Project;
  Source_Memo.ReadOnly := True;
  { The source demo fed a trailing-delimiter path to ExtractFileName, which
    returns an empty string, so the label read "units resolved from  (exe
    folder)". Strip the delimiter first so the real folder name shows up. }
  folderName := ExtractFileName(ExcludeTrailingPathDelimiter(FDir));
  Hint_Label.Caption := 'units resolved from ' + folderName +
    ' (exe folder) via UnitAliases';
end;

procedure T_005_PascalScript_Units_Form.FormShow(Sender: TObject);
begin
  Application.ProcessMessages;
  FLayoutOK := Layout_OK;
  { Closing straight from OnShow is swallowed by the LCL startup sequence, so
    the self test is deferred to a one-shot timer after the message loop runs. }
  if FAutoTest then
      Ui_Timer.Enabled := True;
end;

procedure T_005_PascalScript_Units_Form.Ui_TimerTimer(Sender: TObject);
begin
  Ui_Timer.Enabled := False;
  Diag('timer fired');
  Run_Script;
  Diag('run done ok=' + KitBoolStr(FRunOK) + ' err=' + FRunError);
  Application.ProcessMessages;
  Check_Layout_With_Resize;
  Diag('layout ' + KitBoolStr(FLayoutOK) + '/' + KitBoolStr(FLayoutAfterResizeOK) +
    ' | ' + Layout_Report);
  Save_Screen_Shot;
  Save_Run_Log;
  Close;
  Diag('close requested');
end;

procedure T_005_PascalScript_Units_Form.FormClose(Sender: TObject;
  var ACloseAction: TCloseAction);
begin
  Diag('form close');
  if not FShotOK then
      Save_Screen_Shot;
  Save_Run_Log;
  Diag('form close saved');
end;

procedure T_005_PascalScript_Units_Form.FormDestroy(Sender: TObject);
begin
  FUnitFiles.Free;
end;

procedure T_005_PascalScript_Units_Form.Build_Paths;
begin
  FDir := ExeFolder;
  FBase := ChangeFileExt(ExtractFileName(ParamStr(0)), '');
  FMainFile := FDir + FBase + '_main.pas';
  FLogFile := FDir + FBase + '_run.log';
  FShotFile := FDir + FBase + '_screen.png';
  FDiagFile := FDir + FBase + '_diag.log';
  if FAutoTest and FileExists(FDiagFile) then
      DeleteFile(FDiagFile);
end;

{ Append-only trace, active only during the automatic self test. }
procedure T_005_PascalScript_Units_Form.Diag(const AText: string);
var
  sl: TStringList;
begin
  if not FAutoTest then
      Exit;
  sl := TStringList.Create;
  try
    if FileExists(FDiagFile) then
        KitLoadText(FDiagFile, sl);
    sl.Add(Format('%.3f %s', [KitQpc / 1000000, AText]));
    KitSaveUtf8Text(FDiagFile, sl);
  finally
    sl.Free;
  end;
end;

procedure T_005_PascalScript_Units_Form.Ensure_Project_Files;

  procedure Write_If_Missing(const AFileName, AText: string);
  var
    sl: TStringList;
  begin
    if FileExists(AFileName) then
        Exit;
    sl := TStringList.Create;
    try
      sl.Text := AText;
      KitSaveUtf8Text(AFileName, sl);
    finally
      sl.Free;
    end;
  end;

begin
  Write_If_Missing(FMainFile, CMainSource);
  Write_If_Missing(FDir + FBase + '_mathlib.pas', CMathSource);
  Write_If_Missing(FDir + FBase + '_textlib.pas', CTextSource);
end;

procedure T_005_PascalScript_Units_Form.Load_Project;
var
  sl: TStringList;
  mainName: string;

  procedure Add_Unit(const AUnitName, AFileName: string);
  begin
    FUnitFiles.Add(AUnitName + '=' + AFileName);
    { The list stays narrow on purpose: show the unit name, the file name is
      shown in the source caption once the unit is selected. }
    Units_List.Items.Add(AUnitName);
  end;

begin
  Units_List.Items.Clear;
  FUnitFiles.Clear;

  Add_Unit(CMainUnitName, FMainFile);
  Add_Unit(CMathUnitName, FDir + FBase + '_mathlib.pas');
  Add_Unit(CTextUnitName, FDir + FBase + '_textlib.pas');

  sl := TStringList.Create;
  try
    if FileExists(FMainFile) and KitLoadText(FMainFile, sl) then
        Source_Memo.Lines.Assign(sl);
  finally
    sl.Free;
  end;

  mainName := FUnitFiles.Values[CMainUnitName];
  Status_Bar.Panels[0].Text := Format('units: %d   main: %s',
    [Units_List.Items.Count, ExtractFileName(mainName)]);
  Status_Bar.Panels[1].Text := 'state: loaded';
  Status_Bar.Panels[2].Text := '0 ms';

  if Units_List.Items.Count > 0 then
    begin
      Units_List.ItemIndex := 0;
      Show_Unit_Source(0);
    end;
end;

procedure T_005_PascalScript_Units_Form.Show_Unit_Source(ASelected: Integer);
var
  fileName: string;
  sl: TStringList;
begin
  if (ASelected < 0) or (ASelected >= FUnitFiles.Count) then
      Exit;
  fileName := FUnitFiles.ValueFromIndex[ASelected];
  if not FileExists(fileName) then
    begin
      KitMemoAppendLine(Output_Memo, 'missing file: ' + ExtractFileName(fileName));
      Exit;
    end;
  sl := TStringList.Create;
  try
    if KitLoadText(fileName, sl) then
        Source_Memo.Lines.Assign(sl);
  finally
    sl.Free;
  end;
  Source_Group.Caption := ' source - ' + ExtractFileName(fileName) + ' ';
end;

procedure T_005_PascalScript_Units_Form.Units_ListClick(Sender: TObject);
begin
  Show_Unit_Source(Units_List.ItemIndex);
end;

procedure T_005_PascalScript_Units_Form.Append_Raw(const S: string);
begin
  { The engine already terminates every WriteLn with CRLF, so append verbatim. }
  KitMemoAppendRaw(Output_Memo, S);
end;

procedure T_005_PascalScript_Units_Form.Engine_Output(const S: string);
begin
  { Bound to engine.OnOutput; the engine already terminates each WriteLn. }
  Append_Raw(S);
end;

procedure T_005_PascalScript_Units_Form.Run_Script;
var
  engine: TZPascalScriptEngine;
  i: Integer;
  started: Int64;
  report: string;
begin
  Output_Memo.Clear;
  started := KitQpc;
  FRunOK := False;
  FRunError := '';

  engine := TZPascalScriptEngine.Create;
  try
    engine.OnOutput := @Engine_Output;

    { Bind unit names to the prefixed file names. Absolute names are derived
      from the exe folder at run time, never hard-coded. }
    for i := 0 to FUnitFiles.Count - 1 do
        engine.UnitAliases.Add(FUnitFiles.Names[i] + '=' +
          FUnitFiles.ValueFromIndex[i]);

    { No search path on purpose: only the alias table may resolve a unit, and
      StrictUnitResolution turns any miss into a visible load error. }
    engine.UnitSearchPaths.Clear;
    engine.StrictUnitResolution := True;

    if not engine.CheckSyntax(Source_Memo.Text, report) then
      begin
        FRunError := 'syntax: ' + report;
        KitMemoAppendLine(Output_Memo, FRunError);
      end
    else
      begin
        if not engine.Load(Source_Memo.Text) then
            FRunError := 'load: ' + engine.LastError
        else
          begin
            FRunOK := engine.Run('Go');
            if not FRunOK then
                FRunError := 'run: ' + engine.LastError;
          end;
      end;
  finally
    DisposeObject(engine);
  end;

  FElapsedMS := KitMsSince(started);
  Status_Bar.Panels[1].Text := 'state: ' + IfThen(FRunOK, 'ok', 'failed');
  Status_Bar.Panels[2].Text := Format('%.0f ms', [FElapsedMS]);
  if FRunError <> '' then
      KitMemoAppendLine(Output_Memo, FRunError);
end;

procedure T_005_PascalScript_Units_Form.Run_ButtonClick(Sender: TObject);
begin
  Run_Script;
end;

procedure T_005_PascalScript_Units_Form.Reload_ButtonClick(Sender: TObject);
begin
  Load_Project;
  Output_Memo.Clear;
  KitMemoAppendLine(Output_Memo, 'project reloaded from disk');
end;

procedure T_005_PascalScript_Units_Form.FormKeyDown(Sender: TObject;
  var Key: Word; Shift: TShiftState);
begin
  if Key = VK_F9 then
    begin
      Key := 0;
      Run_ButtonClick(nil);
    end;
end;

function T_005_PascalScript_Units_Form.Layout_OK: Boolean;
begin
  { Inner memos: VCL inset an aligned child inside a TGroupBox by 2 px and the
    Delphi demo asserted that inset. LCL's group box client rect starts at the
    origin and already excludes the caption and the border, so the same aligned
    memo lands exactly on (0,0) with the full client size. The property that
    matters - the memo fills the group, no clipping, nothing under the caption -
    is asserted for both widgetset conventions. }
  Result :=
    (Left_Panel.Left = 0) and
    (Left_Panel.Top = Tool_Panel.Height) and
    (Left_Panel.Height = ClientHeight - Tool_Panel.Height - Status_Bar.Height) and
    (Split_Left.Left = Left_Panel.Width) and
    (Split_Left.Height = Left_Panel.Height) and
    (Right_Panel.Left = Split_Left.Left + Split_Left.Width) and
    (Right_Panel.Top = Tool_Panel.Height) and
    (Right_Panel.Width = ClientWidth - Right_Panel.Left) and
    (Right_Panel.Height = Left_Panel.Height) and
    (Source_Group.Left = 0) and
    (Source_Group.Top = 0) and
    (Source_Group.Width = Right_Panel.ClientWidth) and
    (Split_H.Top = Source_Group.Top + Source_Group.Height) and
    (Split_H.Width = Source_Group.Width) and
    (Output_Group.Top = Split_H.Top + Split_H.Height) and
    (Output_Group.Width = Source_Group.Width) and
    (Output_Group.Top + Output_Group.Height = Right_Panel.ClientHeight) and
    (Source_Memo.Left = 0) and
    (Source_Memo.Top = 0) and
    (Source_Memo.Width = Source_Group.ClientWidth) and
    (Source_Memo.Height = Source_Group.ClientHeight) and
    (Output_Memo.Left = 0) and
    (Output_Memo.Top = 0) and
    (Output_Memo.Width = Output_Group.ClientWidth) and
    (Output_Memo.Height = Output_Group.ClientHeight);
end;

function T_005_PascalScript_Units_Form.Layout_Report: string;
begin
  Result := Format
    ('client=%dx%d toolbar=%d status=%d | left=%d..%d split=%d | right=%d..%d y=%d..%d | ' +
     'source=%d..%d y=%d..%d memo=%d..%d/%d..%d ch=%d | splitH=%d..%d | output=%d..%d memo=%d..%d/%d..%d ch=%d',
    [ClientWidth, ClientHeight, Tool_Panel.Height, Status_Bar.Top,
     Left_Panel.Left, Left_Panel.Left + Left_Panel.Width, Split_Left.Width,
     Right_Panel.Left, Right_Panel.Left + Right_Panel.Width,
     Right_Panel.Top, Right_Panel.Top + Right_Panel.Height,
     Source_Group.Left, Source_Group.Left + Source_Group.Width,
     Source_Group.Top, Source_Group.Top + Source_Group.Height,
     Source_Memo.Left, Source_Memo.Left + Source_Memo.Width,
     Source_Memo.Top, Source_Memo.Top + Source_Memo.Height,
     Source_Group.ClientHeight,
     Split_H.Top, Split_H.Top + Split_H.Height,
     Output_Group.Top, Output_Group.Top + Output_Group.Height,
     Output_Memo.Left, Output_Memo.Left + Output_Memo.Width,
     Output_Memo.Top, Output_Memo.Top + Output_Memo.Height,
     Output_Group.ClientHeight]);
end;

procedure T_005_PascalScript_Units_Form.Check_Layout_With_Resize;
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

procedure T_005_PascalScript_Units_Form.Save_Run_Log;
var
  sl: TStringList;
  i: Integer;
begin
  if FLogFile = '' then
      Exit;
  sl := TStringList.Create;
  try
    sl.Add('PascalScript 005 - Unit System');
    sl.Add('time       : ' + DateTimeToStr(Now));
    sl.Add('exe        : ' + ExtractFileName(ParamStr(0)));
    sl.Add('main file  : ' + ExtractFileName(FMainFile));
    sl.Add('result     : ' + KitBoolStr(FRunOK));
    if FRunError <> '' then
        sl.Add('error      : ' + FRunError);
    sl.Add('elapsed ms : ' + FormatFloat('0.000', FElapsedMS));
    sl.Add('layout ok  : ' + KitBoolStr(FLayoutOK) +
      '   after resize: ' + KitBoolStr(FLayoutAfterResizeOK));
    sl.Add('layout     : ' + Layout_Report);
    sl.Add('screenshot : ' + KitBoolStr(FShotOK));
    { Status bar diagnostics: the LCL status bar builds its panels from the .lfm
      collection, so a wrong count here means the .lfm is at fault rather than
      the text assignment. }
    sl.Add(Format('status bar : panels=%d height=%d', [Status_Bar.Panels.Count,
      Status_Bar.Height]));
    for i := 0 to Status_Bar.Panels.Count - 1 do
        sl.Add(Format('  panel[%d] = "%s"', [i, Status_Bar.Panels[i].Text]));
    sl.Add('');
    sl.Add('--- units ---');
    for i := 0 to FUnitFiles.Count - 1 do
        sl.Add(Format('  %s -> %s', [FUnitFiles.Names[i],
          ExtractFileName(FUnitFiles.ValueFromIndex[i])]));
    sl.Add('');
    sl.Add('--- output ---');
    sl.AddStrings(Output_Memo.Lines);
    KitSaveUtf8Text(FLogFile, sl);
  finally
    sl.Free;
  end;
end;

procedure T_005_PascalScript_Units_Form.Save_Screen_Shot;
begin
  if FShotFile = '' then
      Exit;
  FShotOK := KitSaveFormPng(Self, FShotFile);
end;

end.
