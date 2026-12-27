unit ZScriptCompiler.Embed;

{ ZScript Editor Tool 的嵌入式宿主包装。

  使用方式（宿主为普通 Lazarus + FPC 桌面程序）：
    FEditor := TZScriptEditorTool.Create(Self);
    FEditor.Parent := Self;           // 或留空，由宿主在 FormDestroy 中释放
    FEditor.Attach(PanelEditorHost);  // PanelEditorHost 是任意 TWinControl
    FEditor.LoadScriptFile('demo.zps');
    FEditor.OnRunFinished := @EditorRunFinished;

  该组件把 ZScriptCompiler.Main.TZScriptCompilerForm 作为子窗体挂到宿主
  TWinControl 内，不弹出独立窗口；宿主销毁或 Detach 时会自动恢复独立窗体
  状态并释放内部引擎。 }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Controls, Forms, ExtCtrls, ZScriptCompiler.Main;

type
  TZScriptEditorTool = class(TComponent)
  private
    FForm: TZScriptCompilerForm;
    FHost: TWinControl;
    FSyncTimer: TTimer;
    FSavedChrome: Boolean;
    FOrigBorderStyle: TFormBorderStyle;
    FOrigBorderIcons: TBorderIcons;
    FOrigMinWidth: Integer;
    FOrigMinHeight: Integer;
    FOnRunFinished: TZScriptRunFinishedEvent;
    procedure EnsureForm;
    procedure SyncEmbeddedBounds;
    procedure HandleSyncTimer(Sender: TObject);
    procedure HandleRunFinished(Sender: TObject; ASucceeded: Boolean;
      AElapsedMs: Int64; const AErrorMessage: string);
    function GetForm: TZScriptCompilerForm;
    function GetHostControl: TWinControl;
    function GetScriptText: string;
    procedure SetScriptText(const AValue: string);
    function GetCurrentFileName: string;
    function GetIsRunning: Boolean;
    function GetDarkTheme: Boolean;
    procedure SetDarkTheme(AValue: Boolean);
    function GetEnglish: Boolean;
    procedure SetEnglish(AValue: Boolean);
    function GetEditorFontName: string;
    procedure SetEditorFontName(const AValue: string);
    function GetEditorFontSizePt: Integer;
    procedure SetEditorFontSizePt(AValue: Integer);
    function GetLastRunSucceeded: Boolean;
    function GetLastRunElapsedMs: Int64;
    function GetLastRunErrorMessage: string;
  protected
    procedure Notification(AComponent: TComponent;
      Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    { 将编辑器嵌入到 AHost 内；传 nil 等价于 Detach。 }
    procedure Attach(AHost: TWinControl);
    procedure Detach;
    function LoadScriptFile(const AFileName: string): Boolean;
    function SaveScriptFile(const AFileName: string): Boolean;
    function LoadScriptText(const AText: string;
      const AFileName: string = ''): Boolean;
    function CheckSyntax: Boolean;
    procedure RunScript;
    procedure FocusEditor;
    function DiagnosticCount: Integer;
    function GetDiagnosticLine(AIndex: Integer): Integer;
    function GetDiagnosticColumn(AIndex: Integer): Integer;
    function GetDiagnosticMessage(AIndex: Integer): string;

    property Form: TZScriptCompilerForm read GetForm;
    property HostControl: TWinControl read GetHostControl;
    property ScriptText: string read GetScriptText write SetScriptText;
    property CurrentFileName: string read GetCurrentFileName;
    property IsRunning: Boolean read GetIsRunning;
    property DarkTheme: Boolean read GetDarkTheme write SetDarkTheme;
    { Interface language: True = English (default), False = Chinese. }
    property English: Boolean read GetEnglish write SetEnglish;
    property EditorFontName: string read GetEditorFontName write SetEditorFontName;
    property EditorFontSizePt: Integer read GetEditorFontSizePt
      write SetEditorFontSizePt;
    property LastRunSucceeded: Boolean read GetLastRunSucceeded;
    property LastRunElapsedMs: Int64 read GetLastRunElapsedMs;
    property LastRunErrorMessage: string read GetLastRunErrorMessage;
    property OnRunFinished: TZScriptRunFinishedEvent read FOnRunFinished
      write FOnRunFinished;
  end;

implementation

constructor TZScriptEditorTool.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FForm := nil;
  FHost := nil;
  FOnRunFinished := nil;
  FSavedChrome := False;
  FSyncTimer := TTimer.Create(Self);
  FSyncTimer.Enabled := False;
  FSyncTimer.Interval := 80;
  FSyncTimer.OnTimer := @HandleSyncTimer;
end;

destructor TZScriptEditorTool.Destroy;
begin
  Detach;
  FreeAndNil(FSyncTimer);
  if FForm <> nil then
  begin
    FForm.OnRunFinished := nil;
    FreeAndNil(FForm);
  end;
  inherited Destroy;
end;

procedure TZScriptEditorTool.Notification(AComponent: TComponent;
  Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FForm) then
      FForm := nil;
  if (Operation = opRemove) and (AComponent = FHost) then
      FHost := nil;
end;

procedure TZScriptEditorTool.EnsureForm;
begin
  if FForm <> nil then
      Exit;
  FForm := TZScriptCompilerForm.Create(Self);
  FForm.FreeNotification(Self);
  FForm.OnRunFinished := @HandleRunFinished;
end;

procedure TZScriptEditorTool.SyncEmbeddedBounds;
begin
  if (FForm = nil) or (FHost = nil) or (FForm.Parent <> FHost) then
      Exit;
  if (FForm.Left <> 0) or (FForm.Top <> 0) or
     (FForm.Width <> FHost.ClientWidth) or
     (FForm.Height <> FHost.ClientHeight) then
      FForm.SetBounds(0, 0, FHost.ClientWidth, FHost.ClientHeight);
end;

procedure TZScriptEditorTool.HandleSyncTimer(Sender: TObject);
begin
  SyncEmbeddedBounds;
end;

procedure TZScriptEditorTool.HandleRunFinished(Sender: TObject;
  ASucceeded: Boolean; AElapsedMs: Int64; const AErrorMessage: string);
begin
  if Assigned(FOnRunFinished) then
      FOnRunFinished(Self, ASucceeded, AElapsedMs, AErrorMessage);
end;

function TZScriptEditorTool.GetForm: TZScriptCompilerForm;
begin
  EnsureForm;
  Result := FForm;
end;

function TZScriptEditorTool.GetHostControl: TWinControl;
begin
  Result := FHost;
end;

procedure TZScriptEditorTool.Attach(AHost: TWinControl);
begin
  if AHost = nil then
  begin
    Detach;
    Exit;
  end;
  EnsureForm;
  if FForm.Parent = AHost then
  begin
    FHost := AHost;
    FForm.Align := alClient;
    SyncEmbeddedBounds;
    FSyncTimer.Enabled := True;
    Exit;
  end;
  if FForm.Parent <> nil then
  begin
    FForm.Hide;
    FForm.Parent := nil;
  end;
  FHost := AHost;
  FHost.FreeNotification(Self);
  if not FSavedChrome then
  begin
    FOrigBorderStyle := FForm.BorderStyle;
    FOrigBorderIcons := FForm.BorderIcons;
    FOrigMinWidth := FForm.Constraints.MinWidth;
    FOrigMinHeight := FForm.Constraints.MinHeight;
    FSavedChrome := True;
  end;
  // 嵌入模式下不能沿用独立窗体的最小尺寸，否则宿主面板较小时会被强制撑破。
  FForm.Constraints.MinWidth := 0;
  FForm.Constraints.MinHeight := 0;
  FForm.BorderStyle := bsNone;
  FForm.BorderIcons := [];
  FForm.Align := alClient;
  FForm.Parent := FHost;
  FForm.Show;
  FForm.Align := alClient;
  SyncEmbeddedBounds;
  FSyncTimer.Enabled := True;
end;

procedure TZScriptEditorTool.Detach;
begin
  FSyncTimer.Enabled := False;
  if FForm <> nil then
  begin
    FForm.Hide;
    if FForm.Parent <> nil then
        FForm.Parent := nil;
    if FSavedChrome then
    begin
      FForm.BorderStyle := FOrigBorderStyle;
      FForm.BorderIcons := FOrigBorderIcons;
      FForm.Constraints.MinWidth := FOrigMinWidth;
      FForm.Constraints.MinHeight := FOrigMinHeight;
      FSavedChrome := False;
    end;
  end;
  if FHost <> nil then
  begin
    FHost.RemoveFreeNotification(Self);
    FHost := nil;
  end;
end;

function TZScriptEditorTool.LoadScriptFile(const AFileName: string): Boolean;
begin
  EnsureForm;
  Result := FForm.LoadScriptFile(AFileName);
end;

function TZScriptEditorTool.SaveScriptFile(const AFileName: string): Boolean;
begin
  EnsureForm;
  Result := FForm.SaveScriptFile(AFileName);
end;

function TZScriptEditorTool.LoadScriptText(const AText: string;
  const AFileName: string): Boolean;
begin
  EnsureForm;
  Result := FForm.SetScriptText(AText, AFileName);
end;

function TZScriptEditorTool.CheckSyntax: Boolean;
begin
  EnsureForm;
  Result := FForm.CheckSyntax;
end;

procedure TZScriptEditorTool.RunScript;
begin
  EnsureForm;
  FForm.RunScript;
end;

procedure TZScriptEditorTool.FocusEditor;
begin
  EnsureForm;
  // 宿主尚未显示时（例如在宿主 FormCreate 阶段嵌入），不能强行 SetFocus，
  // 否则 LCL 会抛出 “TCustomForm.SetFocus ... Can not focus” 异常。
  // 等宿主显示后再调用本方法即可正常聚焦到 SynEdit。
  if FForm.Showing and FForm.CanFocus then
      FForm.FocusEditor;
end;

function TZScriptEditorTool.DiagnosticCount: Integer;
begin
  EnsureForm;
  Result := FForm.DiagnosticCount;
end;

function TZScriptEditorTool.GetDiagnosticLine(AIndex: Integer): Integer;
begin
  EnsureForm;
  Result := FForm.GetDiagnosticLine(AIndex);
end;

function TZScriptEditorTool.GetDiagnosticColumn(AIndex: Integer): Integer;
begin
  EnsureForm;
  Result := FForm.GetDiagnosticColumn(AIndex);
end;

function TZScriptEditorTool.GetDiagnosticMessage(AIndex: Integer): string;
begin
  EnsureForm;
  Result := FForm.GetDiagnosticMessage(AIndex);
end;

function TZScriptEditorTool.GetScriptText: string;
begin
  EnsureForm;
  Result := FForm.GetScriptText;
end;

procedure TZScriptEditorTool.SetScriptText(const AValue: string);
var
  fileName: string;
begin
  EnsureForm;
  fileName := FForm.CurrentFileName;
  FForm.SetScriptText(AValue, fileName);
end;

function TZScriptEditorTool.GetCurrentFileName: string;
begin
  EnsureForm;
  Result := FForm.CurrentFileName;
end;

function TZScriptEditorTool.GetIsRunning: Boolean;
begin
  EnsureForm;
  Result := FForm.IsRunningScript;
end;

function TZScriptEditorTool.GetDarkTheme: Boolean;
begin
  EnsureForm;
  Result := FForm.GetDarkTheme;
end;

procedure TZScriptEditorTool.SetDarkTheme(AValue: Boolean);
begin
  EnsureForm;
  FForm.SetDarkTheme(AValue);
end;

function TZScriptEditorTool.GetEnglish: Boolean;
begin
  EnsureForm;
  Result := FForm.GetEnglish;
end;

procedure TZScriptEditorTool.SetEnglish(AValue: Boolean);
begin
  EnsureForm;
  FForm.SetEnglish(AValue);
end;

function TZScriptEditorTool.GetEditorFontName: string;
begin
  EnsureForm;
  Result := FForm.GetEditorFontName;
end;

procedure TZScriptEditorTool.SetEditorFontName(const AValue: string);
begin
  EnsureForm;
  FForm.SetEditorFont(AValue, FForm.GetEditorFontSizePt);
end;

function TZScriptEditorTool.GetEditorFontSizePt: Integer;
begin
  EnsureForm;
  Result := FForm.GetEditorFontSizePt;
end;

procedure TZScriptEditorTool.SetEditorFontSizePt(AValue: Integer);
begin
  EnsureForm;
  FForm.SetEditorFont(FForm.GetEditorFontName, AValue);
end;

function TZScriptEditorTool.GetLastRunSucceeded: Boolean;
begin
  EnsureForm;
  Result := FForm.LastRunSucceeded;
end;

function TZScriptEditorTool.GetLastRunElapsedMs: Int64;
begin
  EnsureForm;
  Result := FForm.LastRunElapsedMs;
end;

function TZScriptEditorTool.GetLastRunErrorMessage: string;
begin
  EnsureForm;
  Result := FForm.LastRunErrorMessage;
end;

end.