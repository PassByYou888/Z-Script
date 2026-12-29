{ -----------------------------------------------------------------------------
  Unit: Z.PascalScript.SyntaxCheck
  Layer: static analysis (no execution)
  Purpose: parse a script with error recovery enabled and report every syntax
           problem found, each with its exact line and column.
  Notes:
    - The checker owns a private TParsingEngine, so the caller's loaded script
      (if any) is never touched.
    - Declaration-level errors are still fatal by design: once a declaration
      container is corrupted, later declarations cannot be trusted. Everything
      inside method bodies is recoverable, which is where most mistakes live.
    - Output is plain English text; the caller decides how to display it.
  ----------------------------------------------------------------------------- }
unit ZS.PascalScript.SyntaxCheck;

{$IFDEF FPC}
{$MODE DELPHI}
{$ENDIF}
{$H+}

interface

uses
  SysUtils, Classes,
  ZS.Core, ZS.PascalStrings, ZS.UPascalStrings, ZS.Parsing,
  ZS.PascalScript.Parsing;

type
  { One-shot syntax checker. Create with the source, call Check, read Report.
    Collecting several errors requires the parser's checker mode, which is
    enabled here and nowhere else, so normal loading keeps fail-fast semantics. }
  TZPSSyntaxCheck = class(TCore_Object_Intermediate)
  private
    FSource: TP_String;
    FParser: TParsingEngine;
    FOnGetFile: TGetFileEvent;
    FChecked: Boolean;
    FClean: Boolean;
    function GetIssueCount: Integer;
    function GetIssue(AIndex: Integer): TZPSSyntaxIssue;
  public
    constructor Create(const ASource: TP_String);
    destructor Destroy; override;
    { Runs the parse. Returns True when the source is syntactically clean.
      Calling it more than once re-parses from scratch. }
    function Check: Boolean;
    { All diagnostics as "line L, col C: message" lines, one per line.
      Empty string when clean. Never nil. }
    function Report: string;
    property Checked: Boolean read FChecked;
    property Clean: Boolean read FClean;
    property IssueCount: Integer read GetIssueCount;
    property Issue[AIndex: Integer]: TZPSSyntaxIssue read GetIssue;
    { Optional unit-source provider. A pure library / unit that uses other
      units needs their interface declarations to resolve types during a
      standalone syntax check, so the host (or its engine) can supply the same
      unit lookup callback used by normal loading. }
    property OnGetFile: TGetFileEvent read FOnGetFile write FOnGetFile;
  end;

{ Convenience wrapper: checks ASource and returns the formatted report. }
function ZPS_Check_Syntax(const ASource: TP_String; out AReport: string): Boolean;

implementation

constructor TZPSSyntaxCheck.Create(const ASource: TP_String);
begin
  inherited Create;
  FSource := ASource;
  FParser := nil;
  FOnGetFile := nil;
  FChecked := False;
  FClean := False;
end;

destructor TZPSSyntaxCheck.Destroy;
begin
  if FParser <> nil then
      DisposeObject(FParser);
  FParser := nil;
  inherited Destroy;
end;

function TZPSSyntaxCheck.GetIssueCount: Integer;
begin
  if FParser = nil then
      Result := 0
  else
      Result := FParser.SyntaxIssues.Count;
end;

function TZPSSyntaxCheck.GetIssue(AIndex: Integer): TZPSSyntaxIssue;
begin
  if (FParser = nil) or (AIndex < 0) or (AIndex >= FParser.SyntaxIssues.Count) then
      Result := nil
  else
      Result := TZPSSyntaxIssue(FParser.SyntaxIssues[AIndex]);
end;

function TZPSSyntaxCheck.Check: Boolean;
begin
  if FParser <> nil then
      DisposeObject(FParser);
  FParser := TParsingEngine.Create;
  { TolerantParsing stays off: skipping unsupported declarations would hide
    real syntax errors instead of reporting them. }
  FParser.TolerantParsing := False;
  FParser.SyntaxCheckMode := True;
  FParser.OnGetFile := FOnGetFile;
  FClean := FParser.Parsing(FSource);
  { Belt and braces: a diagnostic always means "not clean". }
  if FClean and (FParser.SyntaxIssues.Count > 0) then
      FClean := False;
  { A failed parse must never yield an empty report. Declaration paths that
    abort without a position land here, so the raw engine error text (which
    already carries "line N:" prefixes) becomes the last-resort diagnostic. }
  if (not FClean) and (FParser.SyntaxIssues.Count = 0) then
    begin
      if FParser.LastErrorText.Text <> '' then
        begin
          if FParser.LastErrorPos > 0 then
              FParser.AddSyntaxIssue(FParser.LastErrorText.Text,
                FParser.LastErrorPos, True)
          else
              FParser.AddSyntaxIssue(FParser.LastErrorText.Text, 1, True);
        end
      else
          FParser.AddSyntaxIssueRaw('parse failed without a recorded diagnostic', True);
    end;
  FChecked := True;
  Result := FClean;
end;

function TZPSSyntaxCheck.Report: string;
begin
  if FParser = nil then
      Result := ''
  else
      Result := FParser.SyntaxIssueText;
end;

function ZPS_Check_Syntax(const ASource: TP_String; out AReport: string): Boolean;
var
  checker: TZPSSyntaxCheck;
begin
  checker := TZPSSyntaxCheck.Create(ASource);
  try
    Result := checker.Check;
    AReport := checker.Report;
  finally
    DisposeObject(checker);
  end;
end;

end.
