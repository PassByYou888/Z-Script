unit ScriptSymbolIndex;

{ Lightweight declaration index for the script editor.

  Why not the parser: the IDE needs name, owning type, prototype text and the
  line number of every declaration, including declarations the parser would only
  report after a successful full parse. A line scanner gives all four in one
  pass, keeps working on half-typed code and never allocates script objects, so
  the search box can rebuild the index on every keystroke.

  What it recognises:
  - `function` / `procedure` / `constructor` / `destructor` at any indentation;
  - `type X = class` / `X = class(TBase)` / `X = record` blocks, whose members
    are reported as methods owned by X;
  - namespaced declarations (`procedure TFoo.Bar`) keep TFoo as the owner.

  Known limits (documented on purpose): parameters spanning several lines are
  indexed by their first line, and a nested type block ends at the first
  `end;` that the scanner sees, which is right for the grammar this engine
  accepts but would be wrong for deeply nested anonymous types. }

{$DEFINE FPC_DELPHI_MODE}
{$I ..\src\ZS.Define.inc}

interface

uses
  SysUtils, Classes, ZS.Core, ZS.PascalStrings, ZS.ListEngine;

type
  TScriptSymbolKind = (sskProcedure, sskFunction, sskConstructor,
    sskDestructor, sskType, sskMethod, sskProperty);

  TScriptSymbol = class(TCore_Object_Intermediate)
  private
    FName: string;
    FOwner: string;
    FPrototype: string;
    FKind: TScriptSymbolKind;
    FLine: Integer;
  public
    constructor Create(const AName, AOwner, APrototype: string;
      AKind: TScriptSymbolKind; ALine: Integer);
    { Display name, "Owner.Name" when the symbol belongs to a type. }
    function FullName: string;
    property Name: string read FName;
    property Owner: string read FOwner;
    property Prototype: string read FPrototype;
    property Kind: TScriptSymbolKind read FKind;
    property Line: Integer read FLine;
  end;

  TScriptSymbolList = class(TCore_ObjectList)
  public
    constructor Create; overload;
    function AddSymbol(const AName, AOwner, APrototype: string;
      AKind: TScriptSymbolKind; ALine: Integer): TScriptSymbol;
  end;

  TScriptSymbolIndex = class(TCore_Object_Intermediate)
  private
    FSymbols: TScriptSymbolList;
    procedure ScanLine(const ALine: string; ALineNo: Integer;
      var ACurrentType: string; var AInTypeBlock: Boolean);
  public
    constructor Create;
    destructor Destroy; override;
    { Rebuilds the whole index from AText. Cheap enough to call per keystroke
      on the script sizes this editor handles. }
    procedure Rebuild(const AText: string);
    function Count: Integer;
    function GetSymbol(AIndex: Integer): TScriptSymbol;
    { Case-insensitive substring match on the full name, then on the prototype
      text. An empty query returns every symbol. }
    procedure Find(const AQuery: string; AInto: TCore_ObjectList);
  end;

function ScriptSymbolKindName(AKind: TScriptSymbolKind): string;

implementation

function ScriptSymbolKindName(AKind: TScriptSymbolKind): string;
begin
  case AKind of
    sskProcedure: Result := 'procedure';
    sskFunction: Result := 'function';
    sskConstructor: Result := 'constructor';
    sskDestructor: Result := 'destructor';
    sskType: Result := 'type';
    sskMethod: Result := 'method';
    sskProperty: Result := 'property';
  else
    Result := 'symbol';
  end;
end;

constructor TScriptSymbol.Create(const AName, AOwner, APrototype: string;
  AKind: TScriptSymbolKind; ALine: Integer);
begin
  inherited Create;
  FName := AName;
  FOwner := AOwner;
  FPrototype := APrototype;
  FKind := AKind;
  FLine := ALine;
end;

function TScriptSymbol.FullName: string;
begin
  if FOwner <> '' then
      Result := FOwner + '.' + FName
  else
      Result := FName;
end;

constructor TScriptSymbolList.Create;
begin
  { Owns its symbols: they are created here and freed with the list. }
  inherited Create;
end;

function TScriptSymbolList.AddSymbol(const AName, AOwner, APrototype: string;
  AKind: TScriptSymbolKind; ALine: Integer): TScriptSymbol;
begin
  Result := TScriptSymbol.Create(AName, AOwner, APrototype, AKind, ALine);
  Add(Result);
end;

constructor TScriptSymbolIndex.Create;
begin
  inherited Create;
  FSymbols := TScriptSymbolList.Create;
end;

destructor TScriptSymbolIndex.Destroy;
begin
  DisposeObject(FSymbols);
  inherited Destroy;
end;

function ScriptIdentAt(const S: string; AStart: Integer): string;
var
  i, stop: Integer;
begin
  Result := '';
  i := AStart;
  while (i <= Length(S)) and (S[i] = ' ') do
      Inc(i);
  stop := i;
  while (stop <= Length(S)) and
    (not (S[stop] in [' ', '(', ')', ':', ';', '=', ',', #9])) do
      Inc(stop);
  Result := Copy(S, i, stop - i);
end;

procedure TScriptSymbolIndex.ScanLine(const ALine: string; ALineNo: Integer;
  var ACurrentType: string; var AInTypeBlock: Boolean);
var
  trimmed, lower, name, declLine: string;
  p, q: Integer;
  kind: TScriptSymbolKind;
  owner: string;
  isRoutine: Boolean;
begin
  trimmed := Trim(ALine);
  if trimmed = '' then
      Exit;
  lower := LowerCase(trimmed);

  { A type block ends at the first `end;` the scanner meets. Members are
    indented declarations, so the check runs before the routine branch. }
  if AInTypeBlock and ((lower = 'end;') or (lower = 'end') or
    (Pos('end;', lower) = 1)) then
    begin
      AInTypeBlock := False;
      ACurrentType := '';
      Exit;
    end;

  isRoutine := False;
  kind := sskProcedure;
  if Pos('function ', lower) = 1 then
    begin
      isRoutine := True;
      kind := sskFunction;
    end
  else if Pos('procedure ', lower) = 1 then
    begin
      isRoutine := True;
      kind := sskProcedure;
    end
  else if Pos('constructor ', lower) = 1 then
    begin
      isRoutine := True;
      kind := sskConstructor;
    end
  else if Pos('destructor ', lower) = 1 then
    begin
      isRoutine := True;
      kind := sskDestructor;
    end;

  if isRoutine then
    begin
      p := Pos(' ', lower) + 1;
      name := ScriptIdentAt(trimmed, p);
      if name = '' then
          Exit;
      owner := '';
      q := Pos('.', name);
      if q > 0 then
        begin
          owner := Copy(name, 1, q - 1);
          name := Copy(name, q + 1, Length(name));
        end;
      if owner = '' then
          owner := ACurrentType;
      if AInTypeBlock then
          kind := sskMethod;
      declLine := trimmed;
      if Length(declLine) > 160 then
          declLine := Copy(declLine, 1, 157) + '...';
      FSymbols.AddSymbol(name, owner, declLine, kind, ALineNo);
      Exit;
    end;

  { `type` blocks: Name = class / Name = class(TBase) / Name = record }
  if Pos('=', lower) > 0 then
    begin
      p := Pos('=', trimmed);
      if (Pos(' class', lower) > 0) or (Pos('class(', lower) > 0) or
        (lower = 'class') then
        begin
          name := Trim(Copy(trimmed, 1, p - 1));
          if name <> '' then
            begin
              FSymbols.AddSymbol(name, '', trimmed, sskType, ALineNo);
              ACurrentType := name;
              AInTypeBlock := True;
            end;
          Exit;
        end;
      if (Pos(' record', lower) > 0) then
        begin
          name := Trim(Copy(trimmed, 1, p - 1));
          if name <> '' then
            begin
              FSymbols.AddSymbol(name, '', trimmed, sskType, ALineNo);
              ACurrentType := name;
              AInTypeBlock := True;
            end;
          Exit;
        end;
    end;

  if AInTypeBlock and (Pos('property ', lower) = 1) then
    begin
      p := Pos(' ', lower) + 1;
      name := ScriptIdentAt(trimmed, p);
      if name <> '' then
          FSymbols.AddSymbol(name, ACurrentType, trimmed, sskProperty, ALineNo);
    end;
end;

procedure TScriptSymbolIndex.Rebuild(const AText: string);
var
  lines: TPascalStringList;
  i: Integer;
  currentType: string;
  inTypeBlock: Boolean;
begin
  FSymbols.Clear;
  currentType := '';
  inTypeBlock := False;
  lines := TPascalStringList.Create;
  try
    lines.AsText := AText;
    for i := 0 to lines.Count - 1 do
        ScanLine(lines[i], i + 1, currentType, inTypeBlock);
  finally
    DisposeObject(lines);
  end;
end;

function TScriptSymbolIndex.Count: Integer;
begin
  Result := FSymbols.Count;
end;

function TScriptSymbolIndex.GetSymbol(AIndex: Integer): TScriptSymbol;
begin
  Result := FSymbols[AIndex] as TScriptSymbol;
end;

procedure TScriptSymbolIndex.Find(const AQuery: string; AInto: TCore_ObjectList);
var
  i: Integer;
  sym: TScriptSymbol;
  q: string;
begin
  if AInto = nil then
      Exit;
  AInto.Clear;
  q := LowerCase(Trim(AQuery));
  for i := 0 to FSymbols.Count - 1 do
    begin
      sym := FSymbols[i] as TScriptSymbol;
      if (q = '') or (Pos(q, LowerCase(sym.FullName)) > 0) or
        (Pos(q, LowerCase(sym.Prototype)) > 0) then
          AInto.Add(sym);
    end;
end;

end.
