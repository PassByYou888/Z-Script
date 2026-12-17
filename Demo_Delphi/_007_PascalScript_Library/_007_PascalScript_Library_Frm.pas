unit _007_PascalScript_Library_Frm;

{ -----------------------------------------------------------------------------
  Demo 007: Script Library Runner
  Purpose : replay a set of real scripts taken from ScriptEngine\Scripts and
            check each one against the output recorded in cases.txt.
              * the case data lives in a json file next to the exe, generated
                once from the library (name / expected output / source);
              * a tiny built-in fallback keeps the exe usable when the json is
                missing, so the demo still runs after being copied elsewhere;
              * every case gets a fresh engine, so globals never leak between
                runs and a failing case cannot poison the next one.
  Notes   : - output comparison trims the trailing line break only; leading
              spaces and inner blank lines still have to match exactly;
            * "-autotest" runs all cases, validates layout, writes the log.
  ----------------------------------------------------------------------------- }

{$I ..\..\src\ZS.Define.inc}
interface

uses
  Winapi.Windows, Winapi.Messages,
  System.SysUtils, System.Classes, System.UITypes, System.StrUtils,
  System.Diagnostics, System.JSON, System.Generics.Collections,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls,
  Vcl.ExtCtrls, Vcl.ComCtrls, Vcl.Imaging.pngimage,

  ZS.Core, ZS.PascalStrings, ZS.PascalScript.Engine;

type
  TLibraryCase = record
    Name: string;
    Expect: string;
    Source: string;
    Actual: string;
    Passed: Boolean;
    Error: string;
  end;

  T_007_PascalScript_Library_Form = class(TForm)
    Tool_Panel: TPanel;
    Run_Button: TButton;
    Hint_Label: TLabel;
    Status_Bar: TStatusBar;
    Main_Panel: TPanel;
    Case_Group: TGroupBox;
    Cases_View: TListView;
    Split_1: TSplitter;
    Right_Panel: TPanel;
    Source_Group: TGroupBox;
    Source_Memo: TMemo;
    Split_H: TSplitter;
    Output_Group: TGroupBox;
    Output_Memo: TMemo;
    Ui_Timer: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure Run_ButtonClick(Sender: TObject);
    procedure Cases_ViewSelectItem(Sender: TObject; Item: TListItem;
      Selected: Boolean);
    procedure Ui_TimerTimer(Sender: TObject);
  private
    FDir: string;
    FBase: string;
    FDataFile: string;
    FLogFile: string;
    FShotFile: string;
    FDiagFile: string;
    FAutoTest: Boolean;
    FCases: array of TLibraryCase;
    FLastOutput: TStringList;
    FPassed: Integer;
    FElapsedMS: Double;
    FSourceKind: string;
    FLayoutOK: Boolean;
    FLayoutAfterResizeOK: Boolean;
    procedure Build_Paths;
    procedure Load_Cases;
    procedure Load_Cases_From_Json(const AFileName: string);
    procedure Load_Builtin_Cases;
    procedure Engine_Output(const S: string);
    function Run_One(AIndex: Integer): Boolean;
    procedure Run_All;
    procedure Show_Case(AIndex: Integer);
    function Layout_OK: Boolean;
    function Layout_Report: string;
    procedure Check_Layout_With_Resize;
    procedure Save_Run_Log;
    procedure Save_Screen_Shot;
    procedure Diag(const AText: string);
  public
  end;

var
  _007_PascalScript_Library_Form: T_007_PascalScript_Library_Form;

implementation

{$R *.dfm}

function Trim_EOL(const S: string): string;
begin
  { Only line terminators are trimmed: the case expectations never encode a
    trailing newline, while the engine always terminates the last WriteLn. }
  Result := S;
  while (Result <> '') and CharInSet(Result[Length(Result)], [#13, #10]) do
      Delete(Result, Length(Result), 1);
end;

procedure T_007_PascalScript_Library_Form.FormCreate(Sender: TObject);
begin
  FAutoTest := FindCmdLineSwitch('autotest');
  FLastOutput := TStringList.Create;
  FPassed := 0;
  FElapsedMS := 0;
  FLayoutOK := False;
  FLayoutAfterResizeOK := False;
  FSourceKind := '(none)';

  Build_Paths;
  Load_Cases;
  Source_Memo.ReadOnly := True;
  Status_Bar.Panels[0].Text := Format('cases: %d from %s', [Length(FCases), FSourceKind]);
  if Length(FCases) > 0 then
    begin
      Cases_View.ItemIndex := 0;
      Show_Case(0);
    end;
end;

procedure T_007_PascalScript_Library_Form.FormShow(Sender: TObject);
begin
  Application.ProcessMessages;
  FLayoutOK := Layout_OK;
  if FAutoTest then
      Ui_Timer.Enabled := True;
end;

procedure T_007_PascalScript_Library_Form.Ui_TimerTimer(Sender: TObject);
begin
  Ui_Timer.Enabled := False;
  Run_All;
  Diag(Format('run done passed=%d/%d in %.0f ms', [FPassed, Length(FCases), FElapsedMS]));
  Application.ProcessMessages;
  Check_Layout_With_Resize;
  Diag('layout ' + BoolToStr(FLayoutOK, True) + '/' +
    BoolToStr(FLayoutAfterResizeOK, True) + ' | ' + Layout_Report);
  Save_Run_Log;
  Save_Screen_Shot;
  Close;
end;

procedure T_007_PascalScript_Library_Form.FormDestroy(Sender: TObject);
begin
  FLastOutput.Free;
end;

procedure T_007_PascalScript_Library_Form.Build_Paths;
begin
  FDir := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)));
  FBase := ChangeFileExt(ExtractFileName(ParamStr(0)), '');
  FDataFile := FDir + FBase + '_cases.json';
  FLogFile := FDir + FBase + '_run.log';
  FShotFile := FDir + FBase + '_screen.png';
  FDiagFile := FDir + FBase + '_diag.log';
  if FAutoTest and FileExists(FDiagFile) then
      DeleteFile(FDiagFile);
end;

procedure T_007_PascalScript_Library_Form.Diag(const AText: string);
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

procedure T_007_PascalScript_Library_Form.Load_Cases;
begin
  SetLength(FCases, 0);
  if FileExists(FDataFile) then
    begin
      Load_Cases_From_Json(FDataFile);
      FSourceKind := ExtractFileName(FDataFile);
    end;
  if Length(FCases) = 0 then
    begin
      { Fallback so a lone exe still demonstrates the runner. }
      Load_Builtin_Cases;
      FSourceKind := 'built-in fallback';
    end;

  Cases_View.Items.Clear;
  for var i := 0 to High(FCases) do
    begin
      var item := Cases_View.Items.Add;
      item.Caption := FCases[i].Name;
      item.SubItems.Add('not run');
    end;
end;

procedure T_007_PascalScript_Library_Form.Load_Cases_From_Json(const AFileName: string);
var
  sl: TStringList;
  root: TJSONValue;
  arr: TJSONArray;
  obj: TJSONObject;
  i: Integer;
begin
  sl := TStringList.Create;
  try
    sl.LoadFromFile(AFileName, TEncoding.UTF8);
    root := TJSONObject.ParseJSONValue(sl.Text);
    if root = nil then
        Exit;
    try
      if not (root is TJSONArray) then
          Exit;
      arr := TJSONArray(root);
      SetLength(FCases, arr.Count);
      for i := 0 to arr.Count - 1 do
        begin
          obj := arr.Items[i] as TJSONObject;
          FCases[i].Name := obj.GetValue<string>('name');
          FCases[i].Expect := obj.GetValue<string>('expect');
          FCases[i].Source := obj.GetValue<string>('source');
          FCases[i].Actual := '';
          FCases[i].Passed := False;
          FCases[i].Error := '';
        end;
    finally
      root.Free;
    end;
  finally
    sl.Free;
  end;
end;

procedure T_007_PascalScript_Library_Form.Load_Builtin_Cases;

  procedure Add(const AName, AExpect, ASource: string);
  begin
    SetLength(FCases, Length(FCases) + 1);
    FCases[High(FCases)].Name := AName;
    FCases[High(FCases)].Expect := AExpect;
    FCases[High(FCases)].Source := ASource;
    FCases[High(FCases)].Actual := '';
    FCases[High(FCases)].Passed := False;
    FCases[High(FCases)].Error := '';
  end;

begin
  Add('builtin_hello', 'Hello, PascalScript',
    'unit b0;' + sLineBreak +
    'interface' + sLineBreak +
    'procedure Run;' + sLineBreak +
    'implementation' + sLineBreak +
    'procedure Run;' + sLineBreak +
    'begin' + sLineBreak +
    '  WriteLn(''Hello, PascalScript'');' + sLineBreak +
    'end;' + sLineBreak +
    'end.');
  Add('builtin_loop', '55',
    'unit b1;' + sLineBreak +
    'interface' + sLineBreak +
    'procedure Run;' + sLineBreak +
    'implementation' + sLineBreak +
    'procedure Run;' + sLineBreak +
    'var i, s: Integer;' + sLineBreak +
    'begin' + sLineBreak +
    '  s := 0;' + sLineBreak +
    '  for i := 1 to 10 do s := s + i;' + sLineBreak +
    '  WriteLn(IntToStr(s));' + sLineBreak +
    'end;' + sLineBreak +
    'end.');
end;

procedure T_007_PascalScript_Library_Form.Engine_Output(const S: string);
begin
  FLastOutput.Add(S);
end;

function T_007_PascalScript_Library_Form.Run_One(AIndex: Integer): Boolean;
var
  engine: TZPascalScriptEngine;
  i: Integer;
begin
  Result := False;
  FLastOutput.Clear;
  FCases[AIndex].Actual := '';
  FCases[AIndex].Error := '';

  engine := TZPascalScriptEngine.Create;
  try
    engine.OnOutput := Engine_Output;
    if not engine.Load(FCases[AIndex].Source) then
      begin
        FCases[AIndex].Error := 'load: ' + engine.LastError;
        Exit;
      end;
    if not engine.Run('Run') then
      begin
        FCases[AIndex].Error := 'run: ' + engine.LastError;
        Exit;
      end;
  finally
    engine.Free;
  end;

  for i := 0 to FLastOutput.Count - 1 do
      FCases[AIndex].Actual := FCases[AIndex].Actual + FLastOutput[i];

  Result := Trim_EOL(FCases[AIndex].Actual) = Trim_EOL(FCases[AIndex].Expect);
  if not Result then
      FCases[AIndex].Error := 'output mismatch';
end;

procedure T_007_PascalScript_Library_Form.Run_All;
var
  i: Integer;
  started: TStopwatch;
  item: TListItem;
begin
  FPassed := 0;
  started := TStopwatch.StartNew;
  for i := 0 to High(FCases) do
    begin
      FCases[i].Passed := Run_One(i);
      if FCases[i].Passed then
          Inc(FPassed);
      if i < Cases_View.Items.Count then
        begin
          item := Cases_View.Items[i];
          if FCases[i].Passed then
              item.SubItems[0] := 'PASS'
          else
              item.SubItems[0] := 'FAIL ' + FCases[i].Error;
        end;
    end;
  started.Stop;
  FElapsedMS := started.ElapsedMilliseconds;

  Status_Bar.Panels[0].Text := Format('cases: %d from %s', [Length(FCases), FSourceKind]);
  Status_Bar.Panels[1].Text := Format('passed %d / %d', [FPassed, Length(FCases)]);
  Status_Bar.Panels[2].Text := Format('%.0f ms', [FElapsedMS]);

  if Length(FCases) > 0 then
      Show_Case(Cases_View.ItemIndex);

  if FPassed < Length(FCases) then
      Diag(Format('failures: %d of %d', [Length(FCases) - FPassed, Length(FCases)]));
end;

procedure T_007_PascalScript_Library_Form.Show_Case(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex > High(FCases)) then
      Exit;
  Source_Group.Caption := Format(' source - %s ', [FCases[AIndex].Name]);
  Source_Memo.Lines.Text := FCases[AIndex].Source;
  Output_Memo.Clear;
  Output_Memo.Lines.Add('status : ' + IfThen(FCases[AIndex].Passed, 'PASS',
    IfThen(FCases[AIndex].Actual = '', 'not run', 'FAIL')));
  if FCases[AIndex].Error <> '' then
      Output_Memo.Lines.Add('error  : ' + FCases[AIndex].Error);
  Output_Memo.Lines.Add('');
  Output_Memo.Lines.Add('--- expected ---');
  Output_Memo.Lines.AddStrings(FCases[AIndex].Expect.Split([#13#10]));
  Output_Memo.Lines.Add('');
  Output_Memo.Lines.Add('--- actual ---');
  Output_Memo.Lines.AddStrings(FCases[AIndex].Actual.Split([#13#10]));
end;

procedure T_007_PascalScript_Library_Form.Cases_ViewSelectItem(Sender: TObject;
  Item: TListItem; Selected: Boolean);
begin
  if Selected and (Item <> nil) then
      Show_Case(Item.Index);
end;

procedure T_007_PascalScript_Library_Form.Run_ButtonClick(Sender: TObject);
begin
  Run_All;
end;

procedure T_007_PascalScript_Library_Form.FormKeyDown(Sender: TObject;
  var Key: Word; Shift: TShiftState);
begin
  if Key = VK_F9 then
    begin
      Key := 0;
      Run_ButtonClick(nil);
    end;
end;

function T_007_PascalScript_Library_Form.Layout_OK: Boolean;
begin
  Result :=
    (Main_Panel.Left = 0) and
    (Main_Panel.Top = Tool_Panel.Height) and
    (Main_Panel.Width = ClientWidth) and
    (Main_Panel.Height = ClientHeight - Tool_Panel.Height - Status_Bar.Height) and
    (Case_Group.Left = 0) and
    (Case_Group.Top = 0) and
    (Case_Group.Width = 380) and
    (Case_Group.Height = Main_Panel.ClientHeight) and
    (Split_1.Left = Case_Group.Width) and
    (Split_1.Left + Split_1.Width = Right_Panel.Left) and
    (Split_1.Height = Case_Group.Height) and
    (Right_Panel.Top = 0) and
    (Right_Panel.Width = Main_Panel.ClientWidth - Right_Panel.Left) and
    (Right_Panel.Height = Main_Panel.ClientHeight) and
    (Source_Group.Left = 0) and
    (Source_Group.Top = 0) and
    (Source_Group.Width = Right_Panel.ClientWidth) and
    (Split_H.Top = Source_Group.Top + Source_Group.Height) and
    (Split_H.Width = Source_Group.Width) and
    (Output_Group.Top = Split_H.Top + Split_H.Height) and
    (Output_Group.Width = Source_Group.Width) and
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

function T_007_PascalScript_Library_Form.Layout_Report: string;
begin
  Result := Format
    ('client=%dx%d toolbar=%d status=%d | main=%d..%d y=%d..%d | cases=%d..%d | ' +
     'right=%d..%d | source=%d..%d | output=%d..%d',
    [ClientWidth, ClientHeight, Tool_Panel.Height, Status_Bar.Top,
     Main_Panel.Left, Main_Panel.Left + Main_Panel.Width,
     Main_Panel.Top, Main_Panel.Top + Main_Panel.Height,
     Case_Group.Left, Case_Group.Left + Case_Group.Width,
     Right_Panel.Left, Right_Panel.Left + Right_Panel.Width,
     Source_Group.Top, Source_Group.Top + Source_Group.Height,
     Output_Group.Top, Output_Group.Top + Output_Group.Height]);
end;

procedure T_007_PascalScript_Library_Form.Check_Layout_With_Resize;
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

procedure T_007_PascalScript_Library_Form.Save_Run_Log;
var
  sl: TStringList;
  i: Integer;
begin
  if FLogFile = '' then
      Exit;
  sl := TStringList.Create;
  try
    sl.Add('PascalScript 007 - Script Library');
    sl.Add('time       : ' + DateTimeToStr(Now));
    sl.Add('exe        : ' + ExtractFileName(ParamStr(0)));
    sl.Add('case data  : ' + FSourceKind);
    sl.Add('cases      : ' + IntToStr(Length(FCases)));
    sl.Add('passed     : ' + IntToStr(FPassed));
    sl.Add('elapsed ms : ' + FormatFloat('0.000', FElapsedMS));
    sl.Add('layout ok  : ' + BoolToStr(FLayoutOK, True) +
      '   after resize: ' + BoolToStr(FLayoutAfterResizeOK, True));
    sl.Add('layout     : ' + Layout_Report);
    sl.Add('');
    sl.Add('--- case results ---');
    for i := 0 to High(FCases) do
      begin
        sl.Add(Format('  %-20s %s', [FCases[i].Name,
          IfThen(FCases[i].Passed, 'PASS', 'FAIL ' + FCases[i].Error)]));
        if not FCases[i].Passed then
          begin
            sl.Add('    expected: ' + StringReplace(Trim_EOL(FCases[i].Expect),
              sLineBreak, ' | ', [rfReplaceAll]));
            sl.Add('    actual  : ' + StringReplace(Trim_EOL(FCases[i].Actual),
              sLineBreak, ' | ', [rfReplaceAll]));
          end;
      end;
    sl.SaveToFile(FLogFile, TEncoding.UTF8);
  finally
    sl.Free;
  end;
end;

procedure T_007_PascalScript_Library_Form.Save_Screen_Shot;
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
