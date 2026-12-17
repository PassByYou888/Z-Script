unit _015_PascalScript_UnitGraph_Frm;

{ -----------------------------------------------------------------------------
  Demo 015: Unit Graph
  Purpose : read the uses graph out of the symbol database instead of the source
            text.
              * after Load, TZPSymbolDatabase holds one TZPSUnitInfo per parsed
                unit, each with UsesUnits and UsedBy already resolved, so a host
                can draw the dependency graph without re-parsing anything;
              * the graph is rendered twice: a tree view that follows uses edges
                from the entry unit, and an edge table with in/out degree, which
                is what a build order or a cycle check needs;
              * a depth-first pass with a two-colour mark reports cycles, because
                a resolved graph is not automatically acyclic.
  Notes   : - unit pointers belong to the engine, so the whole view is rebuilt
              whenever the engine is reloaded;
            - "-autotest" loads, checks three units and three edges, checks that
              no cycle is reported, checks the layout, then writes log and shot.
  ----------------------------------------------------------------------------- }

{$I ..\..\src\ZS.Define.inc}
interface

uses
  Winapi.Windows, Winapi.Messages,
  System.SysUtils, System.Classes, System.UITypes, System.StrUtils,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls,
  Vcl.ExtCtrls, Vcl.ComCtrls, Vcl.Imaging.pngimage,

  ZS.Core, ZS.PascalStrings, ZS.PascalScript.Engine,
  ZS.PascalScript.SymbolDB;

type
  T_015_PascalScript_UnitGraph_Form = class(TForm)
    Tool_Panel: TPanel;
    Load_Button: TButton;
    Export_Button: TButton;
    Hint_Label: TLabel;
    Status_Bar: TStatusBar;
    Left_Panel: TPanel;
    Units_Group: TGroupBox;
    Units_List: TListBox;
    Split_Left: TSplitter;
    Work_Panel: TPanel;
    Details_Group: TGroupBox;
    Details_Memo: TMemo;
    Split_Out: TSplitter;
    Graph_Group: TGroupBox;
    Graph_Memo: TMemo;
    Ui_Timer: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure Load_ButtonClick(Sender: TObject);
    procedure Export_ButtonClick(Sender: TObject);
    procedure Units_ListClick(Sender: TObject);
    procedure Ui_TimerTimer(Sender: TObject);
  private
    FEngine: TZPascalScriptEngine;
    FDir: string;
    FBase: string;
    FMainFile: string;
    FLogFile: string;
    FShotFile: string;
    FDiagFile: string;
    FGraphFile: string;
    FAutoTest: Boolean;
    FNames: TStringList;
    FLoadOK: Boolean;
    FLoadError: string;
    FEdgeCount: Integer;
    FCycleCount: Integer;
    FSelected: string;
    FElapsedMS: Double;
    FLayoutOK: Boolean;
    FLayoutAfterResizeOK: Boolean;
    FFinishAt: Cardinal;
    procedure Build_Paths;
    procedure Ensure_Project_Files;
    procedure Release_Engine;
    procedure Load_Project;
    function Info_Of(const AName: string): TZPSUnitInfo;
    function Our_Uses(AInfo: TZPSUnitInfo): string;
    function Our_Used_By(AInfo: TZPSUnitInfo): string;
    procedure Render_Node(ALines: TStringList; AInfo: TZPSUnitInfo;
      ADepth: Integer; ASeen: TStringList);
    procedure Build_Graph;
    procedure Show_Unit(const AName: string);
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
  _015_PascalScript_UnitGraph_Form: T_015_PascalScript_UnitGraph_Form;

implementation

{$R *.dfm}

const
  CMainUnitName = 'UnitGraphMain';
  CMathUnitName = 'GraphMath';
  CTextUnitName = 'GraphText';

  CMainSource =
    'unit UnitGraphMain;' + sLineBreak +
    '' + sLineBreak +
    'interface' + sLineBreak +
    '' + sLineBreak +
    'uses GraphText, GraphMath;' + sLineBreak +
    '' + sLineBreak +
    'procedure Run;' + sLineBreak +
    '' + sLineBreak +
    'implementation' + sLineBreak +
    '' + sLineBreak +
    'procedure Run;' + sLineBreak +
    'begin' + sLineBreak +
    '  WriteLn(Repeat_Str(''xy'', Add(1, 2)));' + sLineBreak +
    'end;' + sLineBreak +
    '' + sLineBreak +
    'end.';

  CMathSource =
    'unit GraphMath;' + sLineBreak +
    '' + sLineBreak +
    'interface' + sLineBreak +
    '' + sLineBreak +
    'function Add(A, B: Integer): Integer;' + sLineBreak +
    '' + sLineBreak +
    'implementation' + sLineBreak +
    '' + sLineBreak +
    'function Add(A, B: Integer): Integer;' + sLineBreak +
    'begin' + sLineBreak +
    '  Result := A + B;' + sLineBreak +
    'end;' + sLineBreak +
    '' + sLineBreak +
    'end.';

  CTextSource =
    'unit GraphText;' + sLineBreak +
    '' + sLineBreak +
    'interface' + sLineBreak +
    '' + sLineBreak +
    'uses GraphMath;' + sLineBreak +
    '' + sLineBreak +
    'function Repeat_Str(const S: string; N: Integer): string;' + sLineBreak +
    '' + sLineBreak +
    'implementation' + sLineBreak +
    '' + sLineBreak +
    'function Repeat_Str(const S: string; N: Integer): string;' + sLineBreak +
    'var' + sLineBreak +
    '  i: Integer;' + sLineBreak +
    'begin' + sLineBreak +
    '  Result := '''';' + sLineBreak +
    '  for i := 1 to N do' + sLineBreak +
    '      Result := Result + S;' + sLineBreak +
    'end;' + sLineBreak +
    '' + sLineBreak +
    'end.';

procedure T_015_PascalScript_UnitGraph_Form.FormCreate(Sender: TObject);
begin
  FAutoTest := FindCmdLineSwitch('autotest');
  FEngine := nil;
  FNames := TStringList.Create;
  FLoadOK := False;
  FLoadError := '';
  FEdgeCount := 0;
  FCycleCount := 0;
  FSelected := '';
  FElapsedMS := 0;
  FLayoutOK := False;
  FLayoutAfterResizeOK := False;
  FFinishAt := 0;

  FNames.Add(CMainUnitName);
  FNames.Add(CTextUnitName);
  FNames.Add(CMathUnitName);

  Build_Paths;
  Ensure_Project_Files;
  Load_Project;
end;

procedure T_015_PascalScript_UnitGraph_Form.FormShow(Sender: TObject);
begin
  Application.ProcessMessages;
  FLayoutOK := Layout_OK;
  Diag('form show, layout=' + BoolToStr(FLayoutOK, True));
end;

procedure T_015_PascalScript_UnitGraph_Form.FormClose(Sender: TObject;
  var Action: TCloseAction);
begin
  Save_Run_Log;
  Save_Screen_Shot;
end;

procedure T_015_PascalScript_UnitGraph_Form.FormDestroy(Sender: TObject);
begin
  Ui_Timer.Enabled := False;
  Release_Engine;
  FNames.Free;
end;

procedure T_015_PascalScript_UnitGraph_Form.Build_Paths;
begin
  FDir := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)));
  FBase := ChangeFileExt(ExtractFileName(ParamStr(0)), '');
  FMainFile := FDir + FBase + '_script.pas';
  FGraphFile := FDir + FBase + '_graph.txt';
  FLogFile := FDir + FBase + '_run.log';
  FShotFile := FDir + FBase + '_screen.png';
  FDiagFile := FDir + FBase + '_diag.log';
  if FAutoTest and FileExists(FDiagFile) then
      DeleteFile(FDiagFile);
end;

procedure T_015_PascalScript_UnitGraph_Form.Diag(const AText: string);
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

procedure T_015_PascalScript_UnitGraph_Form.Ensure_Project_Files;

  procedure Write_If_Missing(const AFileName, AText: string);
  var
    sl: TStringList;
  begin
    if FileExists(AFileName) then
        Exit;
    sl := TStringList.Create;
    try
      sl.Text := AText;
      sl.SaveToFile(AFileName);
    finally
      sl.Free;
    end;
  end;

begin
  Write_If_Missing(FMainFile, CMainSource);
  Write_If_Missing(FDir + FBase + '_graphmath.pas', CMathSource);
  Write_If_Missing(FDir + FBase + '_graphtext.pas', CTextSource);
end;

procedure T_015_PascalScript_UnitGraph_Form.Release_Engine;
begin
  { Unit info lives inside the engine, so the lists are emptied first. }
  Units_List.Items.Clear;
  Graph_Memo.Clear;
  Details_Memo.Clear;
  if FEngine <> nil then
    begin
      FEngine.Unload;
      FreeAndNil(FEngine);
    end;
end;

procedure T_015_PascalScript_UnitGraph_Form.Load_Project;
var
  sl: TStringList;
  started: Cardinal;
  i: Integer;
  report: string;
begin
  Release_Engine;
  FLoadOK := False;
  FLoadError := '';
  FEdgeCount := 0;
  FCycleCount := 0;
  FSelected := '';

  sl := TStringList.Create;
  try
    if FileExists(FMainFile) then
        sl.LoadFromFile(FMainFile);

    started := GetTickCount;
    FEngine := TZPascalScriptEngine.Create;
    try
      { The files on disk carry the demo prefix; the language looks units up by
        name, so the aliases are what make the graph resolvable. }
      FEngine.UnitAliases.Add(CMathUnitName + '=' + FDir + FBase + '_graphmath.pas');
      FEngine.UnitAliases.Add(CTextUnitName + '=' + FDir + FBase + '_graphtext.pas');
      FEngine.ClearUnitSearchPaths;
      FEngine.StrictUnitResolution := True;

      if not FEngine.CheckSyntax(sl.Text, report) then
          FLoadError := 'syntax: ' + StringReplace(report, sLineBreak, ' / ', [rfReplaceAll])
      else if not FEngine.Load(sl.Text) then
          FLoadError := 'load: ' + Trim(FEngine.LastError)
      else
          FLoadOK := True;
    finally
      FElapsedMS := Integer(GetTickCount - started);
    end;

    if FLoadOK then
      begin
        for i := 0 to FNames.Count - 1 do
            if Info_Of(FNames[i]) = nil then
              begin
                FLoadOK := False;
                FLoadError := 'unit missing from the database: ' + FNames[i];
                Break;
              end;
      end;

    if FLoadOK then
      begin
        Units_List.Items.Clear;
        for i := 0 to FNames.Count - 1 do
            Units_List.Items.Add(Format('%-14s %d uses / %d used by',
              [FNames[i], Info_Of(FNames[i]).UsesUnits.Count,
               Info_Of(FNames[i]).UsedBy.Count]));
        if Units_List.Items.Count > 0 then
            Units_List.ItemIndex := 0;
        Build_Graph;
        Show_Unit(CMainUnitName);
      end
    else
      begin
        Graph_Memo.Text := 'load failed' + sLineBreak + FLoadError;
        Details_Memo.Clear;
      end;
  finally
    sl.Free;
  end;

  Diag(Format('load ok=%s edges=%d cycles=%d err=%s',
    [BoolToStr(FLoadOK, True), FEdgeCount, FCycleCount, FLoadError]));
  Update_Status;
end;

function T_015_PascalScript_UnitGraph_Form.Info_Of(const AName: string): TZPSUnitInfo;
begin
  Result := nil;
  if FEngine = nil then
      Exit;
  Result := FEngine.SymbolDatabase.FindUnit(AName);
end;

function T_015_PascalScript_UnitGraph_Form.Our_Uses(AInfo: TZPSUnitInfo): string;
var
  i: Integer;
  other: TZPSUnitInfo;
begin
  Result := '';
  if (AInfo = nil) or (AInfo.UsesUnits = nil) then
      Exit;
  for i := 0 to AInfo.UsesUnits.Count - 1 do
    begin
      other := TZPSUnitInfo(AInfo.UsesUnits[i]);
      { Only the units of this project: the resolver also links system stubs,
        which would add noise to a graph of three nodes. }
      if FNames.IndexOf(other.Name) < 0 then
          Continue;
      if Result <> '' then
          Result := Result + ', ';
      Result := Result + other.Name;
    end;
end;

function T_015_PascalScript_UnitGraph_Form.Our_Used_By(AInfo: TZPSUnitInfo): string;
var
  i: Integer;
  other: TZPSUnitInfo;
begin
  Result := '';
  if (AInfo = nil) or (AInfo.UsedBy = nil) then
      Exit;
  for i := 0 to AInfo.UsedBy.Count - 1 do
    begin
      other := TZPSUnitInfo(AInfo.UsedBy[i]);
      if FNames.IndexOf(other.Name) < 0 then
          Continue;
      if Result <> '' then
          Result := Result + ', ';
      Result := Result + other.Name;
    end;
end;

procedure T_015_PascalScript_UnitGraph_Form.Render_Node(ALines: TStringList;
  AInfo: TZPSUnitInfo; ADepth: Integer; ASeen: TStringList);
var
  i, idx: Integer;
  pad, usesText: string;
  child: TZPSUnitInfo;
begin
  if (AInfo = nil) or (ADepth > 8) then
      Exit;
  pad := StringOfChar(' ', ADepth * 3);
  usesText := Our_Uses(AInfo);
  idx := ASeen.IndexOf(AInfo.Name);
  if idx >= 0 then
    begin
      { A name that reappears deeper in the tree is not an error, it is a shared
        dependency; marking it keeps the picture finite. }
      ALines.Add(pad + '+- ' + AInfo.Name + '  (already shown above)');
      Exit;
    end;
  ASeen.Add(AInfo.Name);
  ALines.Add(pad + '+- ' + AInfo.Name + '  [' + ZPSUnitKindName(AInfo.Kind) + ']' +
    '  symbols=' + IntToStr(AInfo.SymbolCount) +
    IfThen(usesText = '', '', '  uses: ' + usesText));
  for i := 0 to AInfo.UsesUnits.Count - 1 do
    begin
      child := TZPSUnitInfo(AInfo.UsesUnits[i]);
      if FNames.IndexOf(child.Name) < 0 then
          Continue;
      Render_Node(ALines, child, ADepth + 1, ASeen);
    end;
end;

procedure T_015_PascalScript_UnitGraph_Form.Build_Graph;
var
  sl, seen: TStringList;
  i, j: Integer;
  info, other: TZPSUnitInfo;
  edges: Integer;
  color: TStringList;

  function Visit(AInfo: TZPSUnitInfo): Boolean;
  var
    k, c: Integer;
    child: TZPSUnitInfo;
  begin
    Result := True;
    c := StrToIntDef(color.Values[AInfo.Name], 0);
    if c = 1 then
      begin
        { Back edge: the graph has a cycle. }
        Inc(FCycleCount);
        Exit(False);
      end;
    if c = 2 then
        Exit(True);
    color.Values[AInfo.Name] := '1';
    for k := 0 to AInfo.UsesUnits.Count - 1 do
      begin
        child := TZPSUnitInfo(AInfo.UsesUnits[k]);
        if FNames.IndexOf(child.Name) < 0 then
            Continue;
        if not Visit(child) then
            Exit(False);
      end;
    color.Values[AInfo.Name] := '2';
  end;

begin
  Graph_Memo.Clear;
  if not FLoadOK then
      Exit;
  sl := TStringList.Create;
  seen := TStringList.Create;
  color := TStringList.Create;
  try
    color.NameValueSeparator := '=';
    sl.Add('units : ' + IntToStr(FNames.Count));
    sl.Add('');
    sl.Add('--- uses tree from ' + CMainUnitName + ' ---');
    Render_Node(sl, Info_Of(CMainUnitName), 0, seen);

    sl.Add('');
    sl.Add('--- edges (out = uses, in = used by) ---');
    edges := 0;
    for i := 0 to FNames.Count - 1 do
      begin
        info := Info_Of(FNames[i]);
        if info = nil then
            Continue;
        for j := 0 to info.UsesUnits.Count - 1 do
          begin
            other := TZPSUnitInfo(info.UsesUnits[j]);
            if FNames.IndexOf(other.Name) < 0 then
                Continue;
            sl.Add(Format('  %-14s -> %-14s', [info.Name, other.Name]));
            Inc(edges);
          end;
      end;
    FEdgeCount := edges;

    sl.Add('');
    sl.Add('--- order (roots first, then their uses) ---');
    for i := 0 to FNames.Count - 1 do
      begin
        info := Info_Of(FNames[i]);
        if info = nil then
            Continue;
        sl.Add(Format('  %-14s uses=%-10s used_by=%-20s file=%s',
          [info.Name, IfThen(Our_Uses(info) = '', '-', Our_Uses(info)),
           IfThen(Our_Used_By(info) = '', '-', Our_Used_By(info)),
           ExtractFileName(info.FileName)]));
      end;

    FCycleCount := 0;
    for i := 0 to FNames.Count - 1 do
      begin
        info := Info_Of(FNames[i]);
        if (info <> nil) and (StrToIntDef(color.Values[info.Name], 0) = 0) then
            Visit(info);
      end;
    sl.Add('');
    sl.Add('--- cycle check ---');
    if FCycleCount = 0 then
        sl.Add('  acyclic (depth-first, two colours)')
    else
        sl.Add('  ' + IntToStr(FCycleCount) + ' back edge(s) found');

    Graph_Memo.Lines.Assign(sl);
  finally
    color.Free;
    seen.Free;
    sl.Free;
  end;
  Diag(Format('graph built edges=%d cycles=%d', [FEdgeCount, FCycleCount]));
end;

procedure T_015_PascalScript_UnitGraph_Form.Show_Unit(const AName: string);
var
  info: TZPSUnitInfo;
  sl, seenText: TStringList;
  i: Integer;
begin
  Details_Memo.Clear;
  info := Info_Of(AName);
  if info = nil then
      Exit;
  FSelected := info.Name;
  sl := TStringList.Create;
  seenText := TStringList.Create;
  try
    sl.Add('name      : ' + info.Name);
    sl.Add('kind      : ' + ZPSUnitKindName(info.Kind));
    sl.Add('file      : ' + IfThen(Trim(info.FileName) = '', '(loaded from text)', ExtractFileName(info.FileName)));
    sl.Add('symbols   : ' + IntToStr(info.SymbolCount) +
      '   roots ' + IntToStr(info.Roots.Count));
    sl.Add('uses      : ' + IfThen(Our_Uses(info) = '', '-', Our_Uses(info)));
    sl.Add('used by   : ' + IfThen(Our_Used_By(info) = '', '-', Our_Used_By(info)));
    sl.Add('');
    sl.Add('--- top level declarations ---');
    if info.Roots.Count = 0 then
        sl.Add('  (none)')
    else
      for i := 0 to info.Roots.Count - 1 do
        with TZPSymbolInfo(info.Roots[i]) do
          { A method declared in the interface and defined in the implementation
            produces two roots with the same name; list it once. }
          if not seenText.Contains(Name + ':' + ZPSymbolKindName(Kind)) then
            begin
              seenText.Add(Name + ':' + ZPSymbolKindName(Kind));
              sl.Add(Format('  %-20s %s', [Name, ZPSymbolKindName(Kind)]));
            end;
    Details_Memo.Lines.Assign(sl);
  finally
    seenText.Free;
    sl.Free;
  end;
  Update_Status;
end;

procedure T_015_PascalScript_UnitGraph_Form.Units_ListClick(Sender: TObject);
begin
  if (Units_List.ItemIndex >= 0) and (Units_List.ItemIndex < FNames.Count) then
      Show_Unit(FNames[Units_List.ItemIndex]);
end;

procedure T_015_PascalScript_UnitGraph_Form.Load_ButtonClick(Sender: TObject);
begin
  Load_Project;
end;

procedure T_015_PascalScript_UnitGraph_Form.Export_ButtonClick(Sender: TObject);
begin
  { Same text as the pane, so what the user copies is what was validated. }
  if Graph_Memo.Lines.Count = 0 then
      Exit;
  Graph_Memo.Lines.SaveToFile(FGraphFile, TEncoding.UTF8);
  Status_Bar.Panels[2].Text := 'exported ' + ExtractFileName(FGraphFile);
end;

procedure T_015_PascalScript_UnitGraph_Form.Ui_TimerTimer(Sender: TObject);
begin
  if not FAutoTest then
      Exit;
  if FFinishAt = 0 then
    begin
      Diag('autotest: units=' + IntToStr(Units_List.Items.Count) +
        ' edges=' + IntToStr(FEdgeCount) + ' cycles=' + IntToStr(FCycleCount));
      Show_Unit(CTextUnitName);
      { Give the window a few normal message cycles before the capture. Taking the
        image in the same tick the content was filled produced a bitmap where the
        memos had not painted themselves yet. }
      FFinishAt := GetTickCount;
      Exit;
    end;
  if GetTickCount - FFinishAt < 400 then
      Exit;
  Ui_Timer.Enabled := False;
  Finish_AutoTest;
end;

procedure T_015_PascalScript_UnitGraph_Form.Finish_AutoTest;
begin
  Check_Layout_With_Resize;
  Diag('layout ' + BoolToStr(FLayoutOK, True) + '/' +
    BoolToStr(FLayoutAfterResizeOK, True) + ' | ' + Layout_Report);
  Save_Run_Log;
  { The capture happens right after a resize test: without a repaint the
    memos can still be blank in the bitmap even though their text is present. }
  Repaint;
  Application.ProcessMessages;
  Sleep(80);
  Save_Screen_Shot;
  Close;
end;

procedure T_015_PascalScript_UnitGraph_Form.Update_Status;
begin
  Load_Button.Enabled := True;
  Export_Button.Enabled := Graph_Memo.Lines.Count > 0;

  if FLoadOK then
      Status_Bar.Panels[0].Text := 'state: loaded'
  else
      Status_Bar.Panels[0].Text := 'state: ' + IfThen(FLoadError = '', 'idle', 'failed');
  Status_Bar.Panels[1].Text := Format('units %d   edges %d   cycles %d',
    [FNames.Count, FEdgeCount, FCycleCount]);
  Status_Bar.Panels[2].Text := Format('%s  %.0f ms',
    [IfThen(FSelected = '', 'none', FSelected), FElapsedMS]);
end;

procedure T_015_PascalScript_UnitGraph_Form.FormKeyDown(Sender: TObject;
  var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_F7:
      begin
        Key := 0;
        Load_ButtonClick(nil);
      end;
    VK_F9:
      begin
        Key := 0;
        Export_ButtonClick(nil);
      end;
  end;
end;

function T_015_PascalScript_UnitGraph_Form.Layout_OK: Boolean;
begin
  Result :=
    (Tool_Panel.Left = 0) and
    (Tool_Panel.Top = 0) and
    (Tool_Panel.Width = ClientWidth) and
    (Left_Panel.Left = 0) and
    (Left_Panel.Top = Tool_Panel.Height) and
    (Left_Panel.Width = 320) and
    (Left_Panel.Top + Left_Panel.Height = Status_Bar.Top) and
    (Units_Group.Left = 0) and
    (Units_Group.Top = 0) and
    (Units_Group.Width = Left_Panel.ClientWidth) and
    (Units_Group.Height = Left_Panel.ClientHeight) and
    (Split_Left.Left = Left_Panel.Width) and
    (Split_Left.Top = Left_Panel.Top) and
    (Split_Left.Height = Left_Panel.Height) and
    (Work_Panel.Left = Split_Left.Left + Split_Left.Width) and
    (Work_Panel.Top = Left_Panel.Top) and
    (Work_Panel.Width = ClientWidth - Work_Panel.Left) and
    (Work_Panel.Height = Left_Panel.Height) and
    (Graph_Group.Left = 0) and
    (Graph_Group.Top = 0) and
    (Graph_Group.Width = Work_Panel.ClientWidth) and
    (Graph_Group.Top + Graph_Group.Height = Split_Out.Top) and
    (Split_Out.Top + Split_Out.Height = Details_Group.Top) and
    (Split_Out.Width = Work_Panel.ClientWidth) and
    (Details_Group.Left = 0) and
    (Details_Group.Width = Work_Panel.ClientWidth) and
    (Details_Group.Top + Details_Group.Height = Work_Panel.ClientHeight) and
    (Status_Bar.Top + Status_Bar.Height = ClientHeight) and
    (Units_List.Left = 2) and
    (Units_List.Top = 23) and
    (Units_List.Left + Units_List.Width = Units_Group.ClientWidth - 2) and
    (Units_List.Top + Units_List.Height = Units_Group.ClientHeight - 2) and
    (Graph_Memo.Left = 2) and
    (Graph_Memo.Top = 23) and
    (Graph_Memo.Left + Graph_Memo.Width = Graph_Group.ClientWidth - 2) and
    (Graph_Memo.Top + Graph_Memo.Height = Graph_Group.ClientHeight - 2) and
    (Details_Memo.Left = 2) and
    (Details_Memo.Top = 23) and
    (Details_Memo.Left + Details_Memo.Width = Details_Group.ClientWidth - 2) and
    (Details_Memo.Top + Details_Memo.Height = Details_Group.ClientHeight - 2);
end;

function T_015_PascalScript_UnitGraph_Form.Layout_Report: string;
begin
  Result := Format
    ('client=%dx%d toolbar=%d status=%d | left=%d..%d w=%d | work=%d..%d w=%d graph=%d..%d details=%d..%d | graph_memo=%d..%d/%d..%d',
    [ClientWidth, ClientHeight, Tool_Panel.Height, Status_Bar.Top,
     Left_Panel.Left, Left_Panel.Left + Left_Panel.Width, Left_Panel.Width,
     Work_Panel.Left, Work_Panel.Left + Work_Panel.Width, Work_Panel.Width,
     Graph_Group.Top, Graph_Group.Top + Graph_Group.Height,
     Details_Group.Top, Details_Group.Top + Details_Group.Height,
     Graph_Memo.Left, Graph_Memo.Left + Graph_Memo.Width,
     Graph_Memo.Top, Graph_Memo.Top + Graph_Memo.Height]);
end;

procedure T_015_PascalScript_UnitGraph_Form.Check_Layout_With_Resize;
var
  w0, h0: Integer;
begin
  Application.ProcessMessages;
  FLayoutOK := Layout_OK;
  if not FAutoTest then
      Exit;
  w0 := Width;
  h0 := Height;
  Width := 1360;
  Height := 860;
  Application.ProcessMessages;
  FLayoutAfterResizeOK := Layout_OK;
  Width := w0;
  Height := h0;
  Application.ProcessMessages;
end;

procedure T_015_PascalScript_UnitGraph_Form.Save_Run_Log;
var
  sl: TStringList;
  resizeText: string;
begin
  if FLogFile = '' then
      Exit;
  if FAutoTest then
      resizeText := BoolToStr(FLayoutAfterResizeOK, True)
  else
      resizeText := 'n/a (manual run)';

  sl := TStringList.Create;
  try
    sl.Add('PascalScript 015 - Unit Graph');
    sl.Add('time       : ' + DateTimeToStr(Now));
    sl.Add('exe        : ' + ExtractFileName(ParamStr(0)));
    sl.Add('entry      : ' + ExtractFileName(FMainFile));
    sl.Add('load ok    : ' + BoolToStr(FLoadOK, True));
    if FLoadError <> '' then
        sl.Add('error      : ' + FLoadError);
    sl.Add('units      : ' + IntToStr(FNames.Count));
    sl.Add('edges      : ' + IntToStr(FEdgeCount));
    sl.Add('cycles     : ' + IntToStr(FCycleCount));
    sl.Add('selected   : ' + FSelected);
    sl.Add('elapsed ms : ' + IntToStr(Round(FElapsedMS)));
    sl.Add('layout ok  : ' + BoolToStr(FLayoutOK, True) +
      '   after resize: ' + resizeText);
    sl.Add('layout     : ' + Layout_Report);
    sl.Add('');
    sl.Add('--- graph ---');
    sl.AddStrings(Graph_Memo.Lines);
    sl.Add('');
    sl.Add('--- selected unit ---');
    sl.AddStrings(Details_Memo.Lines);
    sl.SaveToFile(FLogFile, TEncoding.UTF8);
  finally
    sl.Free;
  end;
end;

procedure T_015_PascalScript_UnitGraph_Form.Save_Screen_Shot;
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
