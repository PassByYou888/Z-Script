unit _010_PascalScript_Symbols_Frm;

{ -----------------------------------------------------------------------------
  Demo 010: Symbol Browser  (Lazarus / FPC port of
  S:\PascalScript_Demo\_010_PascalScript_Symbols)

  Purpose : turn the declarations the parser collected into a browsable model.
              * engine.Load builds TZPSymbolDatabase from the parsed units, so a
                host can inspect what the script actually declared;
              * the demo keeps the engine alive and walks the database instead of
                re-parsing text, which is what a real IDE plugin would do;
              * units, roots, children and member visibility all come from the
                database, so nested records and class members show up as a tree;
              * the filter runs over simple name and full name, which is how a
                "go to symbol" box usually behaves.
  Port    : VCL/Winapi replaced with LCL; tree nodes keep TZPSymbolInfo pointers
            in their Data field exactly like the original; GetTickCount became
            KitQpc/KitMsSince (Double, so the report formats it); TEncoding.UTF8
            became KitSaveUtf8Text without BOM; the group box layout assertions
            now demand "aligned child fills its container" because LCL client
            rects start at (0,0) while VCL insets by 2 px; DisposeObject owns the
            engine (TCore_Object_Intermediate).
  Notes   : - symbol pointers belong to the engine and die on Unload, therefore
              the form owns one engine and rebuilds the whole view on reload;
            - "-autotest" rebuilds, selects a known declaration, validates the
              layout, writes the log plus a screenshot and closes.
  ----------------------------------------------------------------------------- }

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, StrUtils, LCLType, Graphics, Controls, Forms,
  StdCtrls, ExtCtrls, ComCtrls,
  ZS.Core, ZS.PascalStrings, ZS.PascalScript.Engine,
  ZS.PascalScript.SymbolDB,
  PascalScriptDemo.Kit;

type
  T_010_PascalScript_Symbols_Form = class(TForm)
    Tool_Panel: TPanel;
    Rebuild_Button: TButton;
    Filter_Button: TButton;
    Filter_Edit: TEdit;
    Hint_Label: TLabel;
    Left_Panel: TPanel;
    Units_Group: TGroupBox;
    Units_List: TListBox;
    Symbols_Group: TGroupBox;
    Symbols_Tree: TTreeView;
    Split_Left: TSplitter;
    Right_Panel: TPanel;
    Details_Group: TGroupBox;
    Symbol_Memo: TMemo;
    Split_H: TSplitter;
    Summary_Group: TGroupBox;
    Summary_Memo: TMemo;
    Status_Bar: TStatusBar;
    Ui_Timer: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormClose(Sender: TObject; var ACloseAction: TCloseAction);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure Rebuild_ButtonClick(Sender: TObject);
    procedure Filter_ButtonClick(Sender: TObject);
    procedure Units_ListClick(Sender: TObject);
    procedure Symbols_TreeChange(Sender: TObject; Node: TTreeNode);
    procedure Ui_TimerTimer(Sender: TObject);
  private
    FEngine: TZPascalScriptEngine;
    FDir: string;
    FBase: string;
    FMainFile: string;
    FUnitFiles: TStringList;
    FLogFile: string;
    FShotFile: string;
    FDiagFile: string;
    FAutoTest: Boolean;
    FDiagOn: Boolean;
    FBuildOK: Boolean;
    FBuildError: string;
    FUnitCount: Integer;
    FSymbolCount: Integer;
    FNodeCount: Integer;
    FSelectedText: string;
    FElapsedMS: Double;
    FLayoutOK: Boolean;
    FLayoutAfterResizeOK: Boolean;
    FShotOK: Boolean;
    FShowTick: Int64;
    procedure Build_Paths;
    procedure Ensure_Project_Files;
    procedure Load_Project;
    procedure Release_Engine;
    procedure Fill_Units;
    procedure Fill_Tree_By_Roots;
    procedure Fill_Tree_By_Filter(const AFilter: string);
    procedure Add_Symbol_Node(AParent: TTreeNode; ASymbol: TZPSymbolInfo;
      ADepth: Integer);
    procedure Show_Symbol(ASymbol: TZPSymbolInfo);
    procedure Show_Summary;
    function Selected_Unit_Info: TZPSUnitInfo;
    function Layout_OK: Boolean;
    function Layout_Report: string;
    procedure Check_Layout_With_Resize;
    procedure Save_Run_Log;
    procedure Save_Screen_Shot;
    procedure Diag(const AText: string);
  public
  end;

var
  _010_PascalScript_Symbols_Form: T_010_PascalScript_Symbols_Form;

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
    'type' + LineEnding +
    '  TAccumulator = record' + LineEnding +
    '    Total: Integer;' + LineEnding +
    '    Label_: string;' + LineEnding +
    '  end;' + LineEnding +
    '' + LineEnding +
    'const' + LineEnding +
    '  CScale = 3;' + LineEnding +
    '' + LineEnding +
    'procedure Go;' + LineEnding +
    '' + LineEnding +
    'implementation' + LineEnding +
    '' + LineEnding +
    'procedure Go;' + LineEnding +
    'var' + LineEnding +
    '  acc: TAccumulator;' + LineEnding +
    '  i: Integer;' + LineEnding +
    'begin' + LineEnding +
    '  acc.Label_ := ''acc'';' + LineEnding +
    '  acc.Total := 0;' + LineEnding +
    '  for i := 1 to 4 do' + LineEnding +
    '      acc.Total := acc.Total + Add(i * CScale, i);' + LineEnding +
    '  WriteLn(acc.Label_ + '' total = '' + IntToStr(acc.Total));' + LineEnding +
    '  WriteLn(''Fact(5) = '' + IntToStr(Fact(5)));' + LineEnding +
    '  WriteLn(''Repeat_Str(ab, 3) = '' + Repeat_Str(''ab'', 3));' + LineEnding +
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
    'end.';

procedure T_010_PascalScript_Symbols_Form.FormCreate(Sender: TObject);
begin
  { LCL's TTimer.Enabled defaults to True, so the timer is already ticking during
    OnCreate - before FormShow ever runs and before the window can paint. Stop it
    here and let FormShow start it, otherwise the self test captures a blank
    frame and FShowTick is still 0. }
  Ui_Timer.Enabled := False;
  FAutoTest := KitHasSwitch('autotest');
  FEngine := nil;
  FUnitFiles := TStringList.Create;
  FUnitFiles.NameValueSeparator := '=';
  FBuildOK := False;
  FBuildError := '';
  FUnitCount := 0;
  FSymbolCount := 0;
  FNodeCount := 0;
  FSelectedText := '';
  FElapsedMS := 0;
  FLayoutOK := False;
  FLayoutAfterResizeOK := False;
  FShotOK := False;
  FShowTick := 0;

  Build_Paths;
  Ensure_Project_Files;
  Load_Project;
end;

procedure T_010_PascalScript_Symbols_Form.FormShow(Sender: TObject);
begin
  Application.ProcessMessages;
  FShowTick := KitQpc;
  { Layout must be read after the handle exists and the aligned pass has run. }
  FLayoutOK := Layout_OK;
  if FAutoTest then
      Ui_Timer.Enabled := True;
end;

procedure T_010_PascalScript_Symbols_Form.FormClose(Sender: TObject;
  var ACloseAction: TCloseAction);
begin
  { The screenshot has to be taken while the window is still visible: in LCL
    GetFormImage returns nil once the window is being destroyed. }
  if not FShotOK then
      Save_Screen_Shot;
  Save_Run_Log;
end;

procedure T_010_PascalScript_Symbols_Form.FormDestroy(Sender: TObject);
begin
  Ui_Timer.Enabled := False;
  Release_Engine;
  FUnitFiles.Free;
end;

procedure T_010_PascalScript_Symbols_Form.Build_Paths;
begin
  FDir := ExeFolder;
  FBase := ChangeFileExt(ExtractFileName(ParamStr(0)), '');
  FMainFile := FDir + FBase + '_main.pas';
  FLogFile := FDir + FBase + '_run.log';
  FShotFile := FDir + FBase + '_screen.png';
  FDiagFile := FDir + FBase + '_diag.log';
  FDiagOn := FAutoTest or KitHasSwitch('diag');
  if FDiagOn and FileExists(FDiagFile) then
      DeleteFile(FDiagFile);
end;

procedure T_010_PascalScript_Symbols_Form.Diag(const AText: string);
var
  sl: TStringList;
begin
  if not FDiagOn then
      Exit;
  { No worker thread in this demo, so no lock is needed; exceptions are still
    swallowed because diagnostics must never break the main flow. }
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
    { best effort only }
  end;
end;

procedure T_010_PascalScript_Symbols_Form.Ensure_Project_Files;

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
  { All sources live next to the executable and carry its base name, so the
    folder can be copied anywhere and still works. }
  Write_If_Missing(FMainFile, CMainSource);
  Write_If_Missing(FDir + FBase + '_mathlib.pas', CMathSource);
  Write_If_Missing(FDir + FBase + '_textlib.pas', CTextSource);
end;

procedure T_010_PascalScript_Symbols_Form.Release_Engine;
begin
  { Symbol pointers live inside the engine, so the view has to be emptied before
    the engine disappears - otherwise the tree would keep dangling data. }
  Symbols_Tree.Items.Clear;
  Units_List.Items.Clear;
  if FEngine <> nil then
    begin
      FEngine.Unload;
      DisposeObject(FEngine);
      FEngine := nil;
    end;
end;

procedure T_010_PascalScript_Symbols_Form.Load_Project;
var
  sl: TStringList;
  started: Int64;
  i: Integer;
  report: string;
begin
  Release_Engine;
  Symbol_Memo.Clear;
  Summary_Memo.Clear;
  FBuildOK := False;
  FBuildError := '';

  FUnitFiles.Clear;
  FUnitFiles.Add(CMainUnitName + '=' + FMainFile);
  FUnitFiles.Add(CMathUnitName + '=' + FDir + FBase + '_mathlib.pas');
  FUnitFiles.Add(CTextUnitName + '=' + FDir + FBase + '_textlib.pas');

  sl := TStringList.Create;
  try
    if FileExists(FMainFile) then
        KitLoadText(FMainFile, sl);

    started := KitQpc;
    FEngine := TZPascalScriptEngine.Create;
    try
      { Bind unit names to the prefixed files: the language looks a unit up by
        its name and the files on disk carry the demo prefix. }
      for i := 0 to FUnitFiles.Count - 1 do
          FEngine.UnitAliases.Add(FUnitFiles.Names[i] + '=' +
            FUnitFiles.ValueFromIndex[i]);
      FEngine.ClearUnitSearchPaths;
      FEngine.StrictUnitResolution := True;

      if not FEngine.CheckSyntax(sl.Text, report) then
          FBuildError := 'syntax: ' + report
      else if not FEngine.Load(sl.Text) then
          FBuildError := 'load: ' + FEngine.LastError
      else
          FBuildOK := True;
    finally
      FElapsedMS := KitMsSince(started);
    end;

    if FBuildOK then
      begin
        FUnitCount := FEngine.SymbolDatabase.UnitCount;
        FSymbolCount := FEngine.SymbolDatabase.SymbolCount;
        Fill_Units;
        Fill_Tree_By_Roots;
        Show_Summary;
      end
    else
      begin
        FUnitCount := 0;
        FSymbolCount := 0;
        Summary_Memo.Lines.Add('build failed');
        Summary_Memo.Lines.Add(FBuildError);
      end;
  finally
    sl.Free;
  end;

  Status_Bar.Panels[0].Text := IfThen(FBuildOK, 'loaded', 'failed: ' + FBuildError);
  Status_Bar.Panels[1].Text := Format('units %d   symbols %d   nodes %d',
    [FUnitCount, FSymbolCount, FNodeCount]);
  Status_Bar.Panels[2].Text := Format('%.0f ms', [FElapsedMS]);
  Diag(Format('build ok=%s units=%d symbols=%d nodes=%d err=%s',
    [KitBoolStr(FBuildOK), FUnitCount, FSymbolCount, FNodeCount, FBuildError]));
end;

procedure T_010_PascalScript_Symbols_Form.Fill_Units;
var
  i: Integer;
  info: TZPSUnitInfo;
begin
  Units_List.Items.Clear;
  if not FBuildOK then
      Exit;
  for i := 0 to FEngine.SymbolDatabase.UnitCount - 1 do
    begin
      info := TZPSUnitInfo(FEngine.SymbolDatabase.Units[i]);
      { Kind tells a real source unit apart from a system stub the resolver
        created, which matters when a script uses something that does not exist
        locally. }
      Units_List.Items.Add(Format('%s (%s)  %d symbols',
        [info.Name, ZPSUnitKindName(info.Kind), info.SymbolCount]));
    end;
  if Units_List.Items.Count > 0 then
      Units_List.ItemIndex := 0;
end;

function T_010_PascalScript_Symbols_Form.Selected_Unit_Info: TZPSUnitInfo;
begin
  Result := nil;
  if not FBuildOK then
      Exit;
  if (Units_List.ItemIndex < 0) or
     (Units_List.ItemIndex >= FEngine.SymbolDatabase.UnitCount) then
      Exit;
  Result := TZPSUnitInfo(FEngine.SymbolDatabase.Units[Units_List.ItemIndex]);
end;

procedure T_010_PascalScript_Symbols_Form.Add_Symbol_Node(AParent: TTreeNode;
  ASymbol: TZPSymbolInfo; ADepth: Integer);
var
  node: TTreeNode;
  i: Integer;
  { "Caption" belongs to unit Controls and cannot be used as a local name. }
  nodeText: string;
begin
  { Depth guard only; the real tree is shallow, but a future language feature
    could nest deeper than the screen can show. }
  if (ASymbol = nil) or (ADepth > 6) then
      Exit;

  nodeText := ASymbol.Name + ' : ' + ZPSymbolKindName(ASymbol.Kind);
  if ASymbol.TypeName <> '' then
      nodeText := nodeText + ' of ' + ASymbol.TypeName;
  { The symbol pointer rides along in Data; it stays valid while the engine is
    loaded, which is exactly the lifetime of this view. }
  node := Symbols_Tree.Items.AddChildObject(AParent, nodeText, ASymbol);
  Inc(FNodeCount);

  if ASymbol.Children <> nil then
    for i := 0 to ASymbol.Children.Count - 1 do
        Add_Symbol_Node(node, TZPSymbolInfo(ASymbol.Children[i]), ADepth + 1);
end;

procedure T_010_PascalScript_Symbols_Form.Fill_Tree_By_Roots;
var
  info: TZPSUnitInfo;
  i: Integer;
  node: TTreeNode;
begin
  Symbols_Tree.Items.BeginUpdate;
  try
    Symbols_Tree.Items.Clear;
    FNodeCount := 0;
    info := Selected_Unit_Info;
    if info = nil then
        Exit;
    { Roots hold top-level declarations only; members hang below their owner. }
    for i := 0 to info.Roots.Count - 1 do
        Add_Symbol_Node(nil, TZPSymbolInfo(info.Roots[i]), 0);
    if Symbols_Tree.Items.Count > 0 then
      begin
        node := Symbols_Tree.Items[0];
        Symbols_Tree.Selected := node;
      end;
  finally
    Symbols_Tree.Items.EndUpdate;
  end;
  Status_Bar.Panels[1].Text := Format('units %d   symbols %d   nodes %d',
    [FUnitCount, FSymbolCount, FNodeCount]);
end;

procedure T_010_PascalScript_Symbols_Form.Fill_Tree_By_Filter(const AFilter: string);
var
  i, j: Integer;
  info: TZPSUnitInfo;
  sym: TZPSymbolInfo;
  needle: string;
begin
  needle := LowerCase(Trim(AFilter));
  Symbols_Tree.Items.BeginUpdate;
  try
    Symbols_Tree.Items.Clear;
    FNodeCount := 0;
    if (needle = '') or (not FBuildOK) then
      begin
        Fill_Tree_By_Roots;
        Exit;
      end;

    { Flat list on purpose: a filtered result is a jump list, not a hierarchy. }
    for i := 0 to FEngine.SymbolDatabase.UnitCount - 1 do
      begin
        info := TZPSUnitInfo(FEngine.SymbolDatabase.Units[i]);
        if info.Symbols = nil then
            Continue;
        for j := 0 to info.Symbols.Count - 1 do
          begin
            sym := TZPSymbolInfo(info.Symbols[j]);
            if (Pos(needle, LowerCase(sym.Name)) > 0) or
               (Pos(needle, LowerCase(sym.FullName)) > 0) then
              begin
                Symbols_Tree.Items.AddChildObject(nil,
                  Format('%s  [%s]  %s', [sym.Name, ZPSymbolKindName(sym.Kind),
                    info.Name]), sym);
                Inc(FNodeCount);
              end;
          end;
      end;
    if Symbols_Tree.Items.Count > 0 then
        Symbols_Tree.Selected := Symbols_Tree.Items[0];
  finally
    Symbols_Tree.Items.EndUpdate;
  end;
  Status_Bar.Panels[1].Text := Format('filter "%s": %d matches', [Trim(AFilter), FNodeCount]);
end;

procedure T_010_PascalScript_Symbols_Form.Show_Symbol(ASymbol: TZPSymbolInfo);
var
  sl: TStringList;
  i: Integer;
begin
  Symbol_Memo.Clear;
  if ASymbol = nil then
      Exit;
  sl := TStringList.Create;
  try
    sl.Add('name       : ' + ASymbol.Name);
    sl.Add('full name  : ' + ASymbol.FullName);
    sl.Add('kind       : ' + ZPSymbolKindName(ASymbol.Kind));
    sl.Add('type       : ' + ASymbol.TypeName);
    if ASymbol.BaseType <> '' then
        sl.Add('base type  : ' + ASymbol.BaseType);
    if ASymbol.ReturnType <> '' then
        sl.Add('returns    : ' + ASymbol.ReturnType);
    if ASymbol.Signature <> '' then
        sl.Add('signature  : ' + ASymbol.Signature);
    if ASymbol.ValueText <> '' then
        sl.Add('value      : ' + ASymbol.ValueText);
    sl.Add('visibility : ' + IntToStr(Ord(ASymbol.Visibility)));
    if ASymbol.UnitInfo <> nil then
        sl.Add('unit       : ' + ASymbol.UnitInfo.Name);
    if ASymbol.Parent <> nil then
        sl.Add('parent     : ' + ASymbol.Parent.FullName);
    sl.Add('source pos : ' + IntToStr(ASymbol.StartPos) + '..' +
      IntToStr(ASymbol.EndPos));
    sl.Add('children   : ' + IntToStr(ASymbol.ChildCount));
    sl.Add('');
    sl.Add('--- declaration text ---');
    if ASymbol.DeclText <> '' then
        sl.Add(ASymbol.DeclText)
    else
        sl.Add('(the parser recorded no text for this declaration)');

    if (ASymbol.Children <> nil) and (ASymbol.Children.Count > 0) then
      begin
        sl.Add('');
        sl.Add('--- members ---');
        for i := 0 to ASymbol.Children.Count - 1 do
            with TZPSymbolInfo(ASymbol.Children[i]) do
                sl.Add(Format('  %-24s %-14s %s', [Name, ZPSymbolKindName(Kind), TypeName]));
      end;

    Symbol_Memo.Lines.Assign(sl);
    FSelectedText := ASymbol.FullName + ' [' + ZPSymbolKindName(ASymbol.Kind) + ']';
  finally
    sl.Free;
  end;
  Status_Bar.Panels[0].Text := 'selected: ' + FSelectedText;
end;

procedure T_010_PascalScript_Symbols_Form.Show_Summary;
var
  sl: TStringList;
  i, k: Integer;
  info: TZPSUnitInfo;
  usesText: string;
begin
  Summary_Memo.Clear;
  if not FBuildOK then
      Exit;
  sl := TStringList.Create;
  try
    sl.Add('database   : ' + FEngine.SymbolDatabase.Summary);
    sl.Add(Format('units %d   symbols %d', [FUnitCount, FSymbolCount]));
    sl.Add('');
    sl.Add('--- units ---');
    for i := 0 to FEngine.SymbolDatabase.UnitCount - 1 do
      begin
        info := TZPSUnitInfo(FEngine.SymbolDatabase.Units[i]);
        sl.Add(Format('  %-12s %-8s roots=%-4d symbols=%-4d file=%s',
          [info.Name, ZPSUnitKindName(info.Kind), info.Roots.Count,
           info.SymbolCount, ExtractFileName(info.FileName)]));
        if info.UsesUnits.Count > 0 then
          begin
            { FPC has no inline "var" inside a begin block, so the helper is
              declared at the top of the routine. }
            usesText := '';
            for k := 0 to info.UsesUnits.Count - 1 do
              begin
                if usesText <> '' then
                    usesText := usesText + ', ';
                usesText := usesText + TZPSUnitInfo(info.UsesUnits[k]).Name;
              end;
            sl.Add('      uses: ' + usesText);
          end;
      end;
    Summary_Memo.Lines.Assign(sl);
  finally
    sl.Free;
  end;
end;

procedure T_010_PascalScript_Symbols_Form.Units_ListClick(Sender: TObject);
begin
  if Trim(Filter_Edit.Text) = '' then
      Fill_Tree_By_Roots
  else
      Fill_Tree_By_Filter(Filter_Edit.Text);
end;

procedure T_010_PascalScript_Symbols_Form.Symbols_TreeChange(Sender: TObject;
  Node: TTreeNode);
begin
  if (Node <> nil) and (Node.Data <> nil) then
      Show_Symbol(TZPSymbolInfo(Node.Data))
  else
      Show_Symbol(nil);
end;

procedure T_010_PascalScript_Symbols_Form.Rebuild_ButtonClick(Sender: TObject);
begin
  Load_Project;
end;

procedure T_010_PascalScript_Symbols_Form.Filter_ButtonClick(Sender: TObject);
begin
  Fill_Tree_By_Filter(Filter_Edit.Text);
end;

procedure T_010_PascalScript_Symbols_Form.Ui_TimerTimer(Sender: TObject);
var
  i: Integer;
  node: TTreeNode;
  treeText: string;
begin
  { The first tick can fire before the window has painted anything, and
    GetFormImage would then return an all-white bitmap. Wait for the first frame
    (the timer stays enabled, this is not the one-shot stop yet). }
  { Measured: the first painted frame arrives well inside 300 ms; waiting for it
    is what makes the capture non-blank. }
  if KitMsSince(FShowTick) < 300 then
      Exit;

  { One shot from here on: the self test only needs the window to exist. }
  Ui_Timer.Enabled := False;
  if not FAutoTest then
      Exit;

  Diag('autotest: units filled=' + IntToStr(Units_List.Items.Count) +
    ' nodes=' + IntToStr(Symbols_Tree.Items.Count));

  { Prefer a declaration from MathLib: the unit list also contains a "System"
    stub unit the resolver creates, and picking by index would land there.
    FPC has no TStringHelper.StartsWith, so compare the prefix directly. }
  for i := 0 to Units_List.Items.Count - 1 do
    if SameText(LeftStr(Units_List.Items[i], Length(CMathUnitName)), CMathUnitName) then
      begin
        Units_List.ItemIndex := i;
        Break;
      end;
  Fill_Tree_By_Roots;
  node := nil;
  for i := 0 to Symbols_Tree.Items.Count - 1 do
    begin
      treeText := Symbols_Tree.Items[i].Text;
      if SameText(LeftStr(treeText, Length('Add ')), 'Add ') then
        begin
          node := Symbols_Tree.Items[i];
          Break;
        end;
    end;
  if node = nil then
    for i := 0 to Symbols_Tree.Items.Count - 1 do
      if Symbols_Tree.Items[i].Level = 0 then
        begin
          node := Symbols_Tree.Items[i];
          Break;
        end;
  if node <> nil then
    begin
      Symbols_Tree.Selected := node;
      Show_Symbol(TZPSymbolInfo(node.Data));
    end;
  Diag('autotest: selected "' + FSelectedText + '"');

  { Exercise the filter path too, otherwise a broken jump list would only show
    up when a human types in the box. The result is kept in the log. }
  Fill_Tree_By_Filter(Filter_Edit.Text);
  Diag(Format('autotest: filter "%s" -> %d matches', [Filter_Edit.Text, FNodeCount]));
  Fill_Tree_By_Roots;
  if (node <> nil) and (node.Data <> nil) then
      Show_Symbol(TZPSymbolInfo(node.Data));

  Application.ProcessMessages;
  Check_Layout_With_Resize;
  Diag('layout ' + KitBoolStr(FLayoutOK) + '/' +
    KitBoolStr(FLayoutAfterResizeOK) + ' | ' + Layout_Report);
  { The resize probe left the window dirty; force a synchronous paint before
    the capture, otherwise the bitmap can still hold the scaled-down frame. }
  Repaint;
  Application.ProcessMessages;
  Save_Screen_Shot;
  Save_Run_Log;
  Close;
end;

procedure T_010_PascalScript_Symbols_Form.FormKeyDown(Sender: TObject;
  var Key: Word; Shift: TShiftState);
begin
  if Key = VK_F9 then
    begin
      Key := 0;
      Rebuild_ButtonClick(nil);
    end;
end;

function T_010_PascalScript_Symbols_Form.Layout_OK: Boolean;
begin
  { Aligned children are asserted as filling their container: LCL group boxes
    expose a client rect that starts at (0,0), unlike the VCL 2 px inset. }
  Result :=
    (Tool_Panel.Left = 0) and
    (Tool_Panel.Top = 0) and
    (Tool_Panel.Width = ClientWidth) and
    (Left_Panel.Left = 0) and
    (Left_Panel.Top = Tool_Panel.Height) and
    (Left_Panel.Width = 340) and
    (Left_Panel.Top + Left_Panel.Height = Status_Bar.Top) and
    (Units_Group.Left = 0) and
    (Units_Group.Top = 0) and
    (Units_Group.Width = Left_Panel.ClientWidth) and
    (Symbols_Group.Top = Units_Group.Top + Units_Group.Height) and
    (Symbols_Group.Width = Units_Group.Width) and
    (Symbols_Group.Top + Symbols_Group.Height = Left_Panel.ClientHeight) and
    (Split_Left.Left = Left_Panel.Width) and
    (Split_Left.Height = Left_Panel.Height) and
    (Right_Panel.Left = Split_Left.Left + Split_Left.Width) and
    (Right_Panel.Top = Left_Panel.Top) and
    (Right_Panel.Width = ClientWidth - Right_Panel.Left) and
    (Right_Panel.Height = Left_Panel.Height) and
    (Details_Group.Left = 0) and
    (Details_Group.Top = 0) and
    (Details_Group.Width = Right_Panel.ClientWidth) and
    (Split_H.Top = Details_Group.Top + Details_Group.Height) and
    (Split_H.Width = Details_Group.Width) and
    (Summary_Group.Top = Split_H.Top + Split_H.Height) and
    (Summary_Group.Width = Details_Group.Width) and
    (Summary_Group.Top + Summary_Group.Height = Right_Panel.ClientHeight) and
    (Units_List.Left = 0) and
    (Units_List.Top = 0) and
    (Units_List.Width = Units_Group.ClientWidth) and
    (Units_List.Height = Units_Group.ClientHeight) and
    (Symbols_Tree.Left = 0) and
    (Symbols_Tree.Top = 0) and
    (Symbols_Tree.Width = Symbols_Group.ClientWidth) and
    (Symbols_Tree.Height = Symbols_Group.ClientHeight) and
    (Symbol_Memo.Left = 0) and
    (Symbol_Memo.Top = 0) and
    (Symbol_Memo.Width = Details_Group.ClientWidth) and
    (Symbol_Memo.Height = Details_Group.ClientHeight) and
    (Summary_Memo.Left = 0) and
    (Summary_Memo.Top = 0) and
    (Summary_Memo.Width = Summary_Group.ClientWidth) and
    (Summary_Memo.Height = Summary_Group.ClientHeight);
end;

function T_010_PascalScript_Symbols_Form.Layout_Report: string;
begin
  Result := Format
    ('client=%dx%d toolbar=%d status=%d | left=%d..%d h=%d | units=%d..%d | ' +
     'symbols=%d..%d | right=%d..%d | details=%d..%d | summary=%d..%d | ' +
     'tree=%d..%d/%d..%d',
    [ClientWidth, ClientHeight, Tool_Panel.Height, Status_Bar.Top,
     Left_Panel.Left, Left_Panel.Left + Left_Panel.Width, Left_Panel.Height,
     Units_Group.Top, Units_Group.Top + Units_Group.Height,
     Symbols_Group.Top, Symbols_Group.Top + Symbols_Group.Height,
     Right_Panel.Left, Right_Panel.Left + Right_Panel.Width,
     Details_Group.Top, Details_Group.Top + Details_Group.Height,
     Summary_Group.Top, Summary_Group.Top + Summary_Group.Height,
     Symbols_Tree.Left, Symbols_Tree.Left + Symbols_Tree.Width,
     Symbols_Tree.Top, Symbols_Tree.Top + Symbols_Tree.Height]);
end;

procedure T_010_PascalScript_Symbols_Form.Check_Layout_With_Resize;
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

procedure T_010_PascalScript_Symbols_Form.Save_Run_Log;
var
  sl: TStringList;
  i: Integer;
begin
  if FLogFile = '' then
      Exit;
  sl := TStringList.Create;
  try
    sl.Add('PascalScript 010 - Symbol Browser');
    sl.Add('time       : ' + DateTimeToStr(Now));
    sl.Add('exe        : ' + ExtractFileName(ParamStr(0)));
    sl.Add('main file  : ' + ExtractFileName(FMainFile));
    sl.Add('build ok   : ' + KitBoolStr(FBuildOK));
    if FBuildError <> '' then
        sl.Add('error      : ' + FBuildError);
    sl.Add('units      : ' + IntToStr(FUnitCount));
    sl.Add('symbols    : ' + IntToStr(FSymbolCount));
    sl.Add('tree nodes : ' + IntToStr(FNodeCount));
    sl.Add('selected   : ' + FSelectedText);
    sl.Add('elapsed ms : ' + FormatFloat('0.000', FElapsedMS));
    sl.Add('layout ok  : ' + KitBoolStr(FLayoutOK) +
      '   after resize: ' + KitBoolStr(FLayoutAfterResizeOK));
    sl.Add('layout     : ' + Layout_Report);
    sl.Add('screenshot : ' + KitBoolStr(FShotOK));
    sl.Add('');
    sl.Add('--- units ---');
    for i := 0 to Units_List.Items.Count - 1 do
        sl.Add('  ' + Units_List.Items[i]);
    sl.Add('');
    sl.Add('--- selected declaration ---');
    sl.AddStrings(Symbol_Memo.Lines);
    sl.Add('');
    sl.Add('--- summary ---');
    sl.AddStrings(Summary_Memo.Lines);
    KitSaveUtf8Text(FLogFile, sl);
  finally
    sl.Free;
  end;
end;

procedure T_010_PascalScript_Symbols_Form.Save_Screen_Shot;
begin
  if FShotFile = '' then
      Exit;
  FShotOK := KitSaveFormPng(Self, FShotFile);
end;

end.
