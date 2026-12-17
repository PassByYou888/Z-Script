unit ShimGenUiProbe;

{ Automated UI inspection for the ShimGen front ends.

  The two windows of this tool are the product, so a change in a `.lfm`/`.dfm`
  must be verifiable without a human hunched over the screen: this unit walks a
  form, writes its control geometry and effective font sizes to a text file and
  captures the real window bitmap through `PrintWindow`. Running it once proves
  three things a compile cannot - that the form streams, that no control lost
  its caption, and that body text really is at least 12 pt.

  Everything here is plain VCL/LCL plus one Win32 call, so the same code backs
  both front ends. }

{$DEFINE FPC_DELPHI_MODE}
{$I ..\src\ZS.Define.inc}

interface

uses
  SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, ExtCtrls
  {$IFDEF FPC}
  , Windows, LCLType, LCLIntf
  {$ELSE}
  , Winapi.Windows
  {$ENDIF};

{ Walks AForm and writes into AOutputDir:

    <aPrefix>.txt   control tree, geometry and font sizes in points
    <aPrefix>.bmp   the window as the compositor draws it

  The form is also captured at a wider and a narrower client width, which is
  what exposes broken anchors. Returns False and fills AError when the text
  dump could not be written; a failed bitmap only adds a note to the dump,
  because a headless session may refuse to paint. }
function ShimGenUiProbeForm(AForm: TForm; const AOutputDir,
  APrefix: string; out AError: string): Boolean;

{ Reads `--ui-probe=<folder>` from the command line. Empty when the switch is
  absent or has no value. }
function ShimGenUiProbeParam: string;

implementation

const
  { PrintWindow flag from Windows 8.1 on: ask the window to render itself
    completely instead of only its client area. Defined here because the
    Delphi and FPC headers disagree about when it appeared. }
  CPrintWindowFullContent = 2;
  { WM_PRINT fallback, used when user32 does not export PrintWindow. }
  CWMPrint = $0317;
  CPrfNonClient = $00000002;
  CPrfClient = $00000004;
  CPrfEraseBkgnd = $00000008;
  CPrfChildren = $00000010;

type
  TPrintWindowProc = function(AWnd: THandle; ADC: HDC;
    AFlags: Cardinal): LongBool; stdcall;
  TSendMessageProc = function(AWnd: THandle; AMsg: Cardinal;
    AWParam: NativeUInt; ALParam: NativeInt): NativeInt; stdcall;

  { VCL keeps TControl.Font protected, so reading an arbitrary control's font
    from a helper unit needs a descendant as the key. }
  TControlFontCrack = class(TControl);

const
  { ANSI entry point names, so neither compiler has to convert a literal. }
  CUser32Lib: PAnsiChar = 'user32.dll';
  CPrintWindowName: PAnsiChar = 'PrintWindow';
  CSendMessageName: PAnsiChar = 'SendMessageW';

{ `PrintWindow` is a user32 export that older FPC/Delphi header versions do not
  declare, so it is resolved at run time; `WM_PRINT` then covers the rest.

  AMode 0 paints through `PrintWindow` with AFlags, AMode 1 forces a `WM_PRINT`
  round trip. Both are needed: `PrintWindow` succeeds silently and paints an
  empty bitmap for windows the compositor has never shown, and `WM_PRINT`
  returns without painting on some controls. }
function PaintWindowInto(AWnd: THandle; ADC: HDC; const AMode,
  AFlags: Cardinal): Boolean;
var
  proc: TPrintWindowProc;
  sendProc: TSendMessageProc;
  user32: THandle;
begin
  Result := False;
  user32 := GetModuleHandleA(CUser32Lib);
  if user32 = 0 then
      Exit;
  if AMode = 0 then
    begin
      proc := TPrintWindowProc(GetProcAddress(user32, CPrintWindowName));
      if Assigned(proc) then
          Result := proc(AWnd, ADC, AFlags);
      Exit;
    end;
  sendProc := TSendMessageProc(GetProcAddress(user32, CSendMessageName));
  if Assigned(sendProc) then
    begin
      { WM_PRINT answers 0 by design even when it painted, so the result of the
        message is ignored; CaptureWindow decides success by looking at the
        pixels. }
      sendProc(AWnd, CWMPrint, NativeUInt(ADC),
        NativeInt(CPrfNonClient or CPrfClient or CPrfChildren or
        CPrfEraseBkgnd));
      Result := True;
    end;
end;

{ A capture that painted nothing but the background is worthless as evidence,
  so sample a grid of pixels before declaring success. }
function CaptureIsBlank(ABitmap: Graphics.TBitmap): Boolean;
var
  x, y: Integer;
  c: TColor;
  bg: TColor;
begin
  Result := True;
  bg := ABitmap.Canvas.Pixels[0, 0];
  y := 0;
  while y < ABitmap.Height do
    begin
      x := 0;
      while x < ABitmap.Width do
        begin
          c := ABitmap.Canvas.Pixels[x, y];
          if c <> bg then
              Exit(False);
          Inc(x, 17);
        end;
      Inc(y, 13);
    end;
end;

function ShimGenUiProbeParam: string;
var
  i, p: Integer;
  s: string;
begin
  Result := '';
  for i := 1 to ParamCount do
    begin
      s := ParamStr(i);
      if Pos('--ui-probe=', s) = 1 then
        begin
          p := Pos('=', s);
          Result := Trim(Copy(s, p + 1, Length(s)));
          Exit;
        end;
    end;
end;

function ControlText(AControl: TControl): string;
begin
  Result := '';
  if AControl is TLabel then
      Result := TLabel(AControl).Caption
  else if AControl is TButton then
      Result := TButton(AControl).Caption
  else if AControl is TCheckBox then
      Result := TCheckBox(AControl).Caption
  else if AControl is TEdit then
      Result := TEdit(AControl).Text
  else if AControl is TMemo then
      Result := '<memo>'
  else if AControl is TPanel then
      Result := TPanel(AControl).Caption
  else if AControl is TListBox then
      Result := Format('<listbox %d item(s)>', [TListBox(AControl).Items.Count]);
  { Captions can carry line breaks; the dump is line oriented. }
  Result := StringReplace(Result, sLineBreak, ' \n ', [rfReplaceAll]);
  if Length(Result) > 70 then
      Result := Copy(Result, 1, 70) + '...';
end;

procedure DumpControl(AControl: TControl; const AParentPath: string;
  ALines: TStrings; var AMinFontPt: Integer);
var
  i: Integer;
  path, name, text: string;
  fontPt: Integer;
  win: TWinControl;
begin
  name := AControl.Name;
  if name = '' then
      name := '<' + AControl.ClassName + '>';
  if AParentPath = '' then
      path := name
  else
      path := AParentPath + '.' + name;

  fontPt := TControlFontCrack(AControl).Font.Size;
  if (fontPt > 0) and (fontPt < AMinFontPt) and AControl.Visible then
      AMinFontPt := fontPt;
  text := ControlText(AControl);
  ALines.Add(Format('%s | %s | l=%d t=%d w=%d h=%d | font=%dpt | visible=%s | %s',
    [AControl.ClassName, path, AControl.Left, AControl.Top, AControl.Width,
     AControl.Height, fontPt, BoolToStr(AControl.Visible, True), text]));

  if AControl is TWinControl then
    begin
      win := TWinControl(AControl);
      for i := 0 to win.ControlCount - 1 do
          DumpControl(win.Controls[i], path, ALines, AMinFontPt);
    end;
end;

{ A window that has never painted hands `PrintWindow` an empty bitmap, and a
  freshly shown form often paints a frame later, so give pending paint messages a
  few turns of the loop before anything is captured. Forced `Update` calls are
  deliberately avoided: repainting the frame by hand right before `PrintWindow`
  is what makes the captured surface come back empty. }
procedure PumpPaint(AForm: TForm);
var
  i: Integer;
begin
  if not AForm.Visible then
      AForm.Show;
  for i := 1 to 6 do
    begin
      Application.ProcessMessages;
      Sleep(25);
    end;
end;

{ FPC's `Rect()` helper is not available in every unit combination, so build
    the record by hand; both compilers lay TRect out the same way. }
function MakeRect(ALeft, ATop, ARight, ABottom: Integer): TRect;
begin
  Result.Left := ALeft;
  Result.Top := ATop;
  Result.Right := ARight;
  Result.Bottom := ABottom;
end;

{ Copies the window surface straight out of its device context. This is the
  one strategy that does not go through the compositor or the window
  procedure, so it still yields a picture in a session where `PrintWindow`
  answers with a blank sheet. }
function BltWindow(AWnd: THandle; ADC: HDC; AWidth, AHeight: Integer): Boolean;
var
  src: HDC;
begin
  Result := False;
  src := GetWindowDC(AWnd);
  if src = 0 then
      Exit;
  try
    {$IFDEF FPC}
    Result := Windows.BitBlt(ADC, 0, 0, AWidth, AHeight, src, 0, 0, SRCCOPY);
    {$ELSE}
    Result := Winapi.Windows.BitBlt(ADC, 0, 0, AWidth, AHeight, src, 0, 0,
      SRCCOPY);
    {$ENDIF}
  finally
    ReleaseDC(AWnd, src);
  end;
end;

function CaptureWindow(AForm: TForm; const AFileName: string;
  out ANote: string): Boolean;
var
  { Fully qualified: FPC's System unit also declares a bitset type named
    TBitmap, and inside this unit the wrong one wins. }
  bmp: Graphics.TBitmap;
  r: TRect;
  w, h, attempt, firstAttempt, mode, flags: Integer;
  painted: Boolean;
  attemptName, tried: string;
begin
  Result := False;
  ANote := '';
  try
    if not AForm.HandleAllocated then
        AForm.HandleNeeded;
    {$IFDEF FPC}
    Windows.GetWindowRect(AForm.Handle, r);
    {$ELSE}
    Winapi.Windows.GetWindowRect(AForm.Handle, r);
    {$ENDIF}
    w := r.Right - r.Left;
    h := r.Bottom - r.Top;
    if (w <= 0) or (h <= 0) then
      begin
        ANote := 'window has no size';
        Exit;
      end;

    { `SHIMGEN_UI_CAPTURE=blt` skips the compositor channels. Diagnostics only:
      it tells an artifact of `PrintWindow` apart from a real painting problem. }
    firstAttempt := 0;
    { Fully qualified: the `Windows` unit also exports a C style
      `GetEnvironmentVariable`, and FPC picks that one inside this unit. }
    if SameText(Trim(SysUtils.GetEnvironmentVariable('SHIMGEN_UI_CAPTURE')),
      'blt') then
        firstAttempt := 2;

    bmp := Graphics.TBitmap.Create;
    try
      bmp.Canvas.Brush.Color := clWhite;

      { Three strategies. A capture that only painted the background is not
        evidence, so "painted nothing" counts as failure and the next strategy
        runs. The last one asks the form to draw itself into our DC, which is the
        only one that survives a session without a compositor (disconnected
        desktop, service session): `PrintWindow` answers with a white sheet
        there. }
      attempt := firstAttempt;
      tried := '';
      painted := False;
      repeat
        case attempt of
          0:
            begin
              mode := 0;
              flags := CPrintWindowFullContent;
              attemptName := 'PrintWindow(full content)';
            end;
          1:
            begin
              mode := 0;
              flags := 0;
              attemptName := 'PrintWindow(basic)';
            end;
          2:
            begin
              mode := 3;
              flags := 0;
              attemptName := 'BitBlt(window DC)';
            end;
          3:
            begin
              mode := 1;
              flags := 0;
              attemptName := 'WM_PRINT';
            end;
        else
          begin
            mode := 2;
            flags := 0;
            attemptName := 'PaintTo';
          end;
        end;

        if mode = 2 then
          begin
            { `PaintTo` only draws the client area, so the bitmap is client
              sized and offset free. }
            bmp.Width := AForm.ClientWidth;
            bmp.Height := AForm.ClientHeight;
            bmp.Canvas.FillRect(MakeRect(0, 0, bmp.Width, bmp.Height));
            {$IFDEF FPC}
            AForm.PaintTo(bmp.Canvas, 0, 0);
            {$ELSE}
            AForm.PaintTo(bmp.Canvas.Handle, 0, 0);
            {$ENDIF}
            painted := not CaptureIsBlank(bmp);
          end
        else
          begin
            bmp.Width := w;
            bmp.Height := h;
            bmp.Canvas.FillRect(MakeRect(0, 0, w, h));
            if mode = 3 then
                painted := BltWindow(AForm.Handle, bmp.Canvas.Handle, w, h)
            else
                painted := PaintWindowInto(AForm.Handle, bmp.Canvas.Handle, mode,
                  flags);
            if painted then
                painted := not CaptureIsBlank(bmp);
          end;

        if not painted then
          begin
            if tried <> '' then
                tried := tried + '; ';
            tried := tried + attemptName;
          end;
        Inc(attempt);
      until painted or (attempt > 4);

      if painted then
          ANote := 'via ' + attemptName
      else
          ANote := tried + ' produced nothing';

      { The bitmap is kept even when blank: it records which attempt ran. }
      bmp.SaveToFile(AFileName);
      Result := painted;
    finally
      bmp.Free;
    end;
  except
    on e: Exception do
        ANote := e.ClassName + ': ' + e.Message;
  end;
end;

procedure ProbeOneForm(AForm: TForm; const AOutputDir, APrefix: string;
  ALines: TStrings);
var
  minFontPt, savedWidth: Integer;
  shotName, note: string;
begin
  minFontPt := 999;
  { A form that has never painted has no bitmap to copy, so force a paint
    before the first capture. }
  PumpPaint(AForm);
  ALines.Add('=== form ' + APrefix + ' ===');
  ALines.Add(Format('class=%s caption=%s client=%dx%d',
    [AForm.ClassName, AForm.Caption, AForm.ClientWidth, AForm.ClientHeight]));
  DumpControl(AForm, '', ALines, minFontPt);
  ALines.Add(Format('min_visible_font_pt=%d', [minFontPt]));

  shotName := IncludeTrailingPathDelimiter(AOutputDir) + APrefix +
    '-initial.bmp';
  if CaptureWindow(AForm, shotName, note) then
      ALines.Add('capture: ' + ExtractFileName(shotName) + ' [' + note + ']')
  else
      ALines.Add('capture FAILED (initial): ' + note);

  { Resize twice: a broken anchor shows up as a control that keeps its old
    right/bottom edge. }
  savedWidth := AForm.ClientWidth;
  try
    AForm.ClientWidth := savedWidth + 260;
    PumpPaint(AForm);
    ALines.Add(Format('resized: client=%dx%d', [AForm.ClientWidth,
      AForm.ClientHeight]));
    shotName := IncludeTrailingPathDelimiter(AOutputDir) + APrefix +
      '-wide.bmp';
    if CaptureWindow(AForm, shotName, note) then
        ALines.Add('capture: ' + ExtractFileName(shotName) + ' [' + note + ']')
    else
        ALines.Add('capture FAILED (wide): ' + note);
    minFontPt := 999;
    DumpControl(AForm, 'wide.', ALines, minFontPt);

    AForm.ClientWidth := savedWidth - 200;
    PumpPaint(AForm);
    shotName := IncludeTrailingPathDelimiter(AOutputDir) + APrefix +
      '-narrow.bmp';
    if CaptureWindow(AForm, shotName, note) then
        ALines.Add('capture: ' + ExtractFileName(shotName) + ' [' + note + ']')
    else
        ALines.Add('capture FAILED (narrow): ' + note);
  finally
    AForm.ClientWidth := savedWidth;
    PumpPaint(AForm);
  end;
end;

function ShimGenUiProbeForm(AForm: TForm; const AOutputDir,
  APrefix: string; out AError: string): Boolean;
var
  lines: TStringList;
  fileName: string;
begin
  Result := False;
  AError := '';
  if AForm = nil then
    begin
      AError := 'no form to probe';
      Exit;
    end;
  if Trim(AOutputDir) = '' then
    begin
      AError := 'probe output folder is empty';
      Exit;
    end;
  ForceDirectories(AOutputDir);
  lines := TStringList.Create;
  try
    ProbeOneForm(AForm, AOutputDir, APrefix, lines);
    fileName := IncludeTrailingPathDelimiter(AOutputDir) + APrefix + '.txt';
    try
      lines.SaveToFile(fileName);
      Result := True;
    except
      on e: Exception do
          AError := 'cannot write ' + fileName + ': ' + e.Message;
    end;
  finally
    lines.Free;
  end;
end;

end.
