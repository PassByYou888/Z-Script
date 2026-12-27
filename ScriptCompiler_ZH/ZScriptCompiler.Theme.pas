unit ZScriptCompiler.Theme;

{ ZScript Editor Tool 的语义色板与编辑器着色。
  浅色与深色共用同一套语义 token，主窗体不散落裸色值。 }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Graphics, StdCtrls, SynEdit, SynGutterBase, SynHighlighterPas;

type
  TCompilerPalette = record
    Dark: Boolean;

    { 界面语义色 }
    Bg: TColor;
    Surface: TColor;
    Surface2: TColor;
    Surface3: TColor;
    Border: TColor;
    BorderSoft: TColor;
    Text: TColor;
    Text2: TColor;
    Muted: TColor;
    Accent: TColor;
    AccentHover: TColor;
    AccentSoft: TColor;
    OnAccent: TColor;
    Success: TColor;
    SuccessSoft: TColor;
    Warning: TColor;
    WarningSoft: TColor;
    Danger: TColor;
    DangerSoft: TColor;
    Info: TColor;
    InfoSoft: TColor;
    Hover: TColor;
    Selection: TColor;

    { 编辑器与语法着色 }
    EditorBg: TColor;
    EditorText: TColor;
    EditorGutterBg: TColor;
    EditorGutterText: TColor;
    EditorSelection: TColor;
    EditorCurrentLine: TColor;
    SynComment: TColor;
    SynKeyword: TColor;
    SynString: TColor;
    SynNumber: TColor;
    SynSymbol: TColor;
    SynDirective: TColor;
  end;

function LightPalette: TCompilerPalette;
function DarkPalette: TCompilerPalette;
function GetCompilerPalette(ADark: Boolean): TCompilerPalette;
function PaletteThemeName(const P: TCompilerPalette): string;

procedure StyleButton(ABtn: TButton; const P: TCompilerPalette;
  APrimary: Boolean = False);
procedure StyleEditControl(AEdit: TCustomEdit; const P: TCompilerPalette);
procedure StyleListBox(AListBox: TListBox; const P: TCompilerPalette);
procedure ApplyEditorTheme(AEdit: TSynEdit; AHighlighter: TSynFreePascalSyn;
  const P: TCompilerPalette);

implementation

function C(R, G, B: Byte): TColor; inline;
begin
  { LCL 的 TColor 是 $00BBGGRR，不使用依赖 Windows 单元的 RGB()。 }
  Result := TColor(R or (G shl 8) or (B shl 16));
end;

function LightPalette: TCompilerPalette;
begin
  Result.Dark := False;
  Result.Bg := C($F3, $F5, $F9);
  Result.Surface := C($FF, $FF, $FF);
  Result.Surface2 := C($F8, $FA, $FC);
  Result.Surface3 := C($EE, $F2, $F7);
  Result.Border := C($CB, $D5, $E1);
  Result.BorderSoft := C($E2, $E8, $F0);
  Result.Text := C($0F, $17, $2A);
  Result.Text2 := C($33, $41, $55);
  Result.Muted := C($64, $74, $8B);
  Result.Accent := C($25, $63, $EB);
  Result.AccentHover := C($1D, $4E, $D8);
  Result.AccentSoft := C($DB, $EA, $FE);
  Result.OnAccent := clWhite;
  Result.Success := C($15, $80, $3D);
  Result.SuccessSoft := C($DC, $FC, $E7);
  Result.Warning := C($B4, $53, $09);
  Result.WarningSoft := C($FE, $F3, $C7);
  Result.Danger := C($B9, $1C, $1C);
  Result.DangerSoft := C($FE, $E2, $E2);
  Result.Info := C($03, $69, $A1);
  Result.InfoSoft := C($E0, $F2, $FE);
  Result.Hover := C($F1, $F5, $F9);
  Result.Selection := C($DB, $EA, $FE);

  Result.EditorBg := C($FF, $FF, $FF);
  Result.EditorText := C($0F, $17, $2A);
  Result.EditorGutterBg := C($F1, $F5, $F9);
  Result.EditorGutterText := C($64, $74, $8B);
  Result.EditorSelection := C($DB, $EA, $FE);
  Result.EditorCurrentLine := C($FE, $F3, $C7);
  Result.SynComment := C($0F, $7B, $0F);
  Result.SynKeyword := C($00, $00, $80);
  Result.SynString := C($1D, $4E, $D8);
  Result.SynNumber := C($7C, $3A, $ED);
  Result.SynSymbol := C($0F, $17, $2A);
  Result.SynDirective := C($0E, $74, $90);
end;

function DarkPalette: TCompilerPalette;
begin
  Result.Dark := True;
  Result.Bg := C($0B, $11, $20);
  Result.Surface := C($11, $1A, $2E);
  Result.Surface2 := C($17, $23, $3C);
  Result.Surface3 := C($1E, $2C, $48);
  Result.Border := C($33, $41, $55);
  Result.BorderSoft := C($24, $32, $4A);
  Result.Text := C($F1, $F5, $F9);
  Result.Text2 := C($CB, $D5, $E1);
  Result.Muted := C($94, $A3, $B8);
  Result.Accent := C($81, $8C, $F8);
  Result.AccentHover := C($A5, $B4, $FC);
  Result.AccentSoft := C($1E, $2A, $4F);
  Result.OnAccent := C($0B, $11, $20);
  Result.Success := C($4A, $DE, $80);
  Result.SuccessSoft := C($12, $35, $24);
  Result.Warning := C($FB, $BF, $24);
  Result.WarningSoft := C($3A, $2C, $10);
  Result.Danger := C($F8, $71, $71);
  Result.DangerSoft := C($3B, $16, $16);
  Result.Info := C($38, $BD, $F8);
  Result.InfoSoft := C($0C, $2C, $3E);
  Result.Hover := C($1B, $29, $44);
  Result.Selection := C($26, $3B, $67);

  Result.EditorBg := C($11, $1A, $2E);
  Result.EditorText := C($E2, $E8, $F0);
  Result.EditorGutterBg := C($0B, $11, $20);
  Result.EditorGutterText := C($64, $74, $8B);
  Result.EditorSelection := C($2B, $41, $70);
  Result.EditorCurrentLine := C($3A, $2C, $10);
  Result.SynComment := C($6A, $99, $55);
  Result.SynKeyword := C($C5, $86, $C0);
  Result.SynString := C($CE, $91, $78);
  Result.SynNumber := C($B5, $CE, $A8);
  Result.SynSymbol := C($D4, $D4, $D4);
  Result.SynDirective := C($4E, $C9, $B0);
end;

function GetCompilerPalette(ADark: Boolean): TCompilerPalette;
begin
  if ADark then
    Result := DarkPalette
  else
    Result := LightPalette;
end;

function PaletteThemeName(const P: TCompilerPalette): string;
begin
  if P.Dark then
    Result := '深色'
  else
    Result := '浅色';
end;

procedure StyleButton(ABtn: TButton; const P: TCompilerPalette;
  APrimary: Boolean);
begin
  if ABtn = nil then
    Exit;
  ABtn.Font.Quality := fqClearType;
  if APrimary then
  begin
    ABtn.Color := P.Accent;
    ABtn.Font.Color := P.OnAccent;
    ABtn.Font.Style := [fsBold];
  end
  else
  begin
    ABtn.Color := P.Surface2;
    ABtn.Font.Color := P.Text;
    ABtn.Font.Style := [];
  end;
end;

procedure StyleEditControl(AEdit: TCustomEdit; const P: TCompilerPalette);
begin
  if AEdit = nil then
    Exit;
  AEdit.Color := P.Surface;
  AEdit.Font.Color := P.Text;
  AEdit.Font.Quality := fqClearType;
end;

procedure StyleListBox(AListBox: TListBox; const P: TCompilerPalette);
begin
  if AListBox = nil then
    Exit;
  AListBox.Color := P.Surface;
  AListBox.Font.Color := P.Text;
  AListBox.Font.Quality := fqClearType;
end;

procedure ApplyEditorTheme(AEdit: TSynEdit; AHighlighter: TSynFreePascalSyn;
  const P: TCompilerPalette);
var
  i: Integer;
  part: TSynGutterPartBase;
begin
  if AEdit = nil then
    Exit;

  AEdit.Color := P.EditorBg;
  AEdit.Font.Color := P.EditorText;
  { 关键：SynEdit 默认 SynDefaultFontQuality=fqNonAntialiased，必须显式覆盖。 }
  AEdit.Font.Quality := fqClearType;
  AEdit.RightEdgeColor := P.BorderSoft;

  if AEdit.Gutter <> nil then
  begin
    AEdit.Gutter.Color := P.EditorGutterBg;
    { LCL 4.8 的 TSynGutter.SetColor 只改内部字段，不会通知各部件重绘；
      行号和折叠区必须逐个写入 MarkupInfo 才能真正跟随主题。 }
    if AEdit.Gutter.LineNumberPart <> nil then
    begin
      AEdit.Gutter.LineNumberPart.MarkupInfo.Background := P.EditorGutterBg;
      AEdit.Gutter.LineNumberPart.MarkupInfo.Foreground := P.EditorGutterText;
    end;
    if AEdit.Gutter.Parts <> nil then
      for i := 0 to AEdit.Gutter.Parts.Count - 1 do
      begin
        part := AEdit.Gutter.Parts[i];
        if (part <> nil) and (part <> AEdit.Gutter.LineNumberPart) then
            part.MarkupInfo.Background := P.EditorGutterBg;
      end;
  end;

  if AHighlighter <> nil then
  begin
    AHighlighter.CommentAttri.Foreground := P.SynComment;
    AHighlighter.CommentAttri.Style := [fsItalic];
    AHighlighter.KeyAttri.Foreground := P.SynKeyword;
    AHighlighter.KeyAttri.Style := [fsBold];
    AHighlighter.StringAttri.Foreground := P.SynString;
    AHighlighter.StringAttri.Style := [];
    AHighlighter.NumberAttri.Foreground := P.SynNumber;
    AHighlighter.NumberAttri.Style := [];
    AHighlighter.SymbolAttri.Foreground := P.SynSymbol;
    AHighlighter.SymbolAttri.Style := [];
    AHighlighter.IdentifierAttri.Foreground := P.EditorText;
    AHighlighter.IdentifierAttri.Style := [];
    AHighlighter.ModifierAttri.Foreground := P.SynKeyword;
    AHighlighter.ModifierAttri.Style := [fsBold];
    AHighlighter.DirectiveAttri.Foreground := P.SynDirective;
    AHighlighter.DirectiveAttri.Style := [];
    AHighlighter.AsmAttri.Foreground := P.Text2;
    AHighlighter.AsmAttri.Style := [];
  end;
end;

end.
