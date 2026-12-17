unit PascalScriptDemo.Kit;

{ -----------------------------------------------------------------------------
  Shared helpers for the PascalScript demo ports (Delphi VCL -> Lazarus LCL).

  Only the pieces that every port needs and that must behave identically in all
  of them live here; anything a single demo does differently stays in that demo.

    ExeFolder / ExeSideFile   every file the exe reads or writes sits next to it
    KitSaveFormPng            real PNG capture (LCL TBitmap.SaveToFile writes BMP
                              bytes whatever the extension says)
    KitQpc / KitMsSince       monotonic microsecond clock (FPC has no TStopwatch)
    KitSaveUtf8Text           UTF-8 text without a BOM, same as the Delphi demos
    KitFixLabelMetrics        re-measures every TLabel after the form loads
  ----------------------------------------------------------------------------- }

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes, Forms, Graphics, StdCtrls;

const
  { One face and one size floor keep the pages looking like the originals, which
    all use 12 pt or larger. }
  KitFaceUi = 'Segoe UI';
  KitFaceMono = 'Consolas';
  KitMinFontHeight = -16;

{ Folder of the running exe, with a trailing delimiter. }
function ExeFolder: string;
{ <exe folder><exe base name><Suffix>, e.g. ExeSideFile('_run.log'). }
function ExeSideFile(const Suffix: string): string;

{ True when the command line carries -Name or /Name (case insensitive).
  Written here because the FPC RTL spelling differs between versions. }
function KitHasSwitch(const Name: string): Boolean;
{ Value of -Name=value, or '' when the switch is absent. }
function KitSwitchValue(const Name: string): string;
{ 'True' / 'False', the spelling the Delphi logs used. }
function KitBoolStr(const B: Boolean): string;

{ Monotonic tick source. On Windows this is QueryPerformanceCounter; elsewhere
  it falls back to millisecond resolution. }
function KitQpc: Int64;
function KitMsSince(const AStartTicks: Int64): Double;

{ Saves the whole form as a real PNG. Returns False when the capture failed. }
function KitSaveFormPng(AForm: TCustomForm; const FileName: string): Boolean;

{ Writes the list as UTF-8 without BOM, one line per entry, CRLF separated. }
procedure KitSaveUtf8Text(const FileName: string; ALines: TStrings);
{ Reads UTF-8/ANSI text file; returns False when the file cannot be read. }
function KitLoadText(const FileName: string; ALines: TStrings): Boolean;

{ Re-measures every TLabel once the form is loaded. A label streamed from a
  .lfm keeps the design-time height, which clips CJK glyphs at 12 pt. }
procedure KitFixLabelMetrics(AForm: TCustomForm);

{ Appends one line to a memo, even a ReadOnly one. LCL refuses both
  EM_REPLACESEL and the widget text setter while the control is read-only, so a
  demo that logs into a read-only pane would otherwise stay blank. The flag is
  lifted for the write and restored at once. }
procedure KitMemoAppendLine(AMemo: TMemo; const S: string);
{ Appends text verbatim, no line break added: used for engine output, which
  already carries CRLF after every WriteLn. }
procedure KitMemoAppendRaw(AMemo: TMemo; const S: string);

implementation

uses
  LCLType, Controls
  {$IFDEF MSWINDOWS}, Windows{$ENDIF};

function ExeFolder: string;
begin
  Result := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)));
end;

function ExeSideFile(const Suffix: string): string;
begin
  Result := ExeFolder + ChangeFileExt(ExtractFileName(ParamStr(0)), '') + Suffix;
end;

function KitBoolStr(const B: Boolean): string;
begin
  if B then
      Result := 'True'
  else
      Result := 'False';
end;

function KitHasSwitch(const Name: string): Boolean;
var
  i: Integer;
  s: string;
begin
  Result := False;
  for i := 1 to ParamCount do
    begin
      s := ParamStr(i);
      if (s <> '') and (s[1] in ['-', '/']) then
          if SameText(Copy(s, 2, Length(s) - 1), Name) then
              Exit(True);
    end;
end;

function KitSwitchValue(const Name: string): string;
var
  i: Integer;
  s, body: string;
  p: Integer;
begin
  Result := '';
  for i := 1 to ParamCount do
    begin
      s := ParamStr(i);
      if (s = '') or not (s[1] in ['-', '/']) then
          Continue;
      body := Copy(s, 2, Length(s) - 1);
      p := Pos('=', body);
      if p = 0 then
          Continue;
      if SameText(Copy(body, 1, p - 1), Name) then
          Exit(Copy(body, p + 1, Length(body)));
    end;
end;

{$IFDEF MSWINDOWS}
var
  GQpcFrequency: Int64 = 0;
{$ENDIF}

function KitQpc: Int64;
{$IFDEF MSWINDOWS}
var
  counter: Int64;
{$ENDIF}
begin
  {$IFDEF MSWINDOWS}
  if GQpcFrequency = 0 then
      QueryPerformanceFrequency(GQpcFrequency);
  QueryPerformanceCounter(counter);
  { Microseconds, so the demos can print the same 0.001 ms resolution. }
  if GQpcFrequency > 0 then
      Result := (counter * 1000000) div GQpcFrequency
  else
      Result := GetTickCount64 * 1000;
  {$ELSE}
  Result := Trunc(Now * 86400000) * 1000;
  {$ENDIF}
end;

function KitMsSince(const AStartTicks: Int64): Double;
begin
  Result := (KitQpc - AStartTicks) / 1000.0;
end;

function KitSaveFormPng(AForm: TCustomForm; const FileName: string): Boolean;
var
  { Graphics.TBitmap has to be spelled out: the Windows unit, pulled in for
    QueryPerformanceCounter, also declares a TBitmap record type. }
  bmp: Graphics.TBitmap;
  png: TPortableNetworkGraphic;
begin
  Result := False;
  if (AForm = nil) or (FileName = '') then
      Exit;
  bmp := AForm.GetFormImage;
  if bmp = nil then
      Exit;
  try
    png := TPortableNetworkGraphic.Create;
    try
      png.Assign(bmp);
      png.SaveToFile(FileName);
      Result := True;
    finally
      png.Free;
    end;
  finally
    bmp.Free;
  end;
end;

procedure KitSaveUtf8Text(const FileName: string; ALines: TStrings);
var
  raw: RawByteString;
  stream: TFileStream;
begin
  { LCL keeps AnsiString as UTF-8, so the bytes can be written as they are.
    Going through UTF8Encode would convert UTF-8 to UTF-8 through a UTF-16
    round trip and warn about the implicit UnicodeString -> AnsiString step. }
  raw := ALines.Text;
  stream := TFileStream.Create(FileName, fmCreate);
  try
    if raw <> '' then
        stream.WriteBuffer(raw[1], Length(raw));
  finally
    stream.Free;
  end;
end;

function KitLoadText(const FileName: string; ALines: TStrings): Boolean;
var
  stream: TFileStream;
  raw: RawByteString;
begin
  Result := False;
  ALines.Clear;
  if not FileExists(FileName) then
      Exit;
  stream := TFileStream.Create(FileName, fmOpenRead or fmShareDenyWrite);
  try
    SetLength(raw, stream.Size);
    if stream.Size > 0 then
        stream.ReadBuffer(raw[1], stream.Size);
  finally
    stream.Free;
  end;
  { Drop a UTF-8 BOM, otherwise the first line starts with a stray glyph. }
  if (Length(raw) >= 3) and (raw[1] = #$EF) and (raw[2] = #$BB) and (raw[3] = #$BF) then
      Delete(raw, 1, 3);
  ALines.Text := raw;
  Result := True;
end;

procedure KitFixLabelMetrics(AForm: TCustomForm);
var
  i: Integer;
  c: TComponent;
  l: TLabel;
begin
  if AForm = nil then
      Exit;
  for i := 0 to AForm.ComponentCount - 1 do
    begin
      c := AForm.Components[i];
      if c is TLabel then
        begin
          l := TLabel(c);
          if l.AutoSize then
            begin
              l.AutoSize := False;
              { Flipping AutoSize back on forces a fresh measurement with the
                font metrics the window manager finally settled on. }
              l.AutoSize := True;
            end;
        end;
    end;
end;

procedure KitMemoAppendLine(AMemo: TMemo; const S: string);
var
  wasReadOnly: Boolean;
begin
  if AMemo = nil then
      Exit;
  wasReadOnly := AMemo.ReadOnly;
  if wasReadOnly then
      AMemo.ReadOnly := False;
  try
    AMemo.Lines.Add(S);
  finally
    if wasReadOnly then
        AMemo.ReadOnly := True;
  end;
end;

procedure KitMemoAppendRaw(AMemo: TMemo; const S: string);
var
  wasReadOnly: Boolean;
begin
  if AMemo = nil then
      Exit;
  wasReadOnly := AMemo.ReadOnly;
  if wasReadOnly then
      AMemo.ReadOnly := False;
  try
    AMemo.SelStart := AMemo.GetTextLen;
    AMemo.SelLength := 0;
    AMemo.SelText := S;
  finally
    if wasReadOnly then
        AMemo.ReadOnly := True;
  end;
end;

type
  TKitFormHook = class
    procedure FormAdded(Sender: TObject; AForm: TCustomForm);
  end;

procedure TKitFormHook.FormAdded(Sender: TObject; AForm: TCustomForm);
begin
  KitFixLabelMetrics(AForm);
end;

var
  GKitFormHook: TKitFormHook;

initialization
  GKitFormHook := TKitFormHook.Create;
  Screen.AddHandlerFormAdded(@GKitFormHook.FormAdded, True);

finalization
  Screen.RemoveHandlerFormAdded(@GKitFormHook.FormAdded);
  FreeAndNil(GKitFormHook);

end.

