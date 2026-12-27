{ -----------------------------------------------------------------------------
  Unit: Z.PascalScript.IntelliSense
  Layer: static code intelligence for editor integration
  Purpose: provides the two editor-facing queries requested by host IDEs:
    1. member completion after a dot (Obj.| / TClass.| / Self.|):
       resolves the receiver expression to a class/record type and lists the
       accessible static (class) members or instance members, including
       inherited members, fields, properties, methods, constructors and record
       fields/methods.
    2. signature help inside a call argument list after '(' (Foo(| or
       Obj.Method(a, |)): returns every matching overload with parameter names,
       types, modifiers and defaults, plus the 0-based active parameter index.
  Notes:
    - Uses a private tolerant TParsingEngine per analysis, so the caller's
      loaded script, interpreter and host bindings are never touched.
    - Incomplete source such as "Obj." or "Obj.Method(" is tolerated because
      declarations are parsed in syntax-check/recovery mode.
    - Line/column and offsets follow the engine's own convention: 1-based
      offsets into the string, lines split by #10, #13 ignored.
    - Both Delphi and FPC are supported (no platform-specific code).
  ----------------------------------------------------------------------------- }
unit ZS.PascalScript.IntelliSense;

{$DEFINE FPC_DELPHI_MODE}
{$I ZS.Define.inc}

interface

uses SysUtils, Classes, ZS.Core, ZS.PascalStrings, ZS.UPascalStrings,
  ZS.PascalScript.Native, ZS.PascalScript.Parsing;

type
  TZPSMemberKind = (zmkField, zmkProperty, zmkMethod, zmkConstructor,
    zmkDestructor, zmkType, zmkConst, zmkUnknown);

  { zccClass       : receiver is a class type name -> static members only
    zccInstance    : receiver is an instance variable/property/Result -> instance
    zccRecord      : receiver is a record variable
    zccRecordType  : receiver is a record type name
    zccUnknown     : receiver could not be classified }
  TZPSCompletionContext = (zccNone, zccInstance, zccClass, zccRecord,
    zccRecordType, zccUnknown);

  TZPSMemberInfo = class(TObject)
  public
    Name: string;
    Kind: TZPSMemberKind;
    { Declared type for fields/properties, or return type for functions. }
    TypeName: string;
    ReturnType: string;
    { Human readable declaration-like text, e.g.
      "function AddTask(A: Integer): Boolean" or "property Name: string". }
    Signature: string;
    DeclaringType: string;
    Visibility: TClassMemberVisibility;
    IsClassMember: Boolean;
    IsStatic: Boolean;
    IsInherited: Boolean;
    IsOverload: Boolean;
    ParameterCount: Integer;
    { 1-based source line when the declaration position is known, else 0. }
    Line: Integer;
  end;

  TZPSMemberList = class(TObject)
  private
    FItems: TList;
    function GetCount: Integer;
    function GetItem(AIndex: Integer): TZPSMemberInfo;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    procedure Add(AItem: TZPSMemberInfo);
    function IndexOfName(const AName: string): Integer;
    property Count: Integer read GetCount;
    property Items[AIndex: Integer]: TZPSMemberInfo read GetItem; default;
  end;

  TZPSMemberCompletion = class(TObject)
  public
    Context: TZPSCompletionContext;
    { Receiver expression before the dot, e.g. "Obj" or "Obj.GetChild()". }
    ReceiverExpr: string;
    ReceiverType: string;
    { Identifier prefix already typed after the dot (may be empty). }
    Prefix: string;
    DotOffset: Integer;
    PrefixStartOffset: Integer;
    CaretOffset: Integer;
    Members: TZPSMemberList;
    Diagnostic: string;
    constructor Create;
    destructor Destroy; override;
  end;

  TZPSSignatureParamInfo = class(TObject)
  public
    Name: string;
    TypeName: string;
    DefaultValue: string;
    Modifier: string;
    IsVar: Boolean;
    IsConst: Boolean;
    IsOut: Boolean;
    function DisplayText: string;
  end;

  TZPSSignatureParamList = class(TObject)
  private
    FItems: TList;
    function GetCount: Integer;
    function GetItem(AIndex: Integer): TZPSSignatureParamInfo;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    procedure Add(AItem: TZPSSignatureParamInfo);
    property Count: Integer read GetCount;
    property Items[AIndex: Integer]: TZPSSignatureParamInfo read GetItem; default;
  end;

  TZPSSignatureInfo = class(TObject)
  public
    Name: string;
    QualifiedName: string;
    ReturnType: string;
    SignatureText: string;
    DeclaringType: string;
    Kind: TZPSMemberKind;
    IsClassMethod: Boolean;
    IsConstructor: Boolean;
    Line: Integer;
    Params: TZPSSignatureParamList;
    constructor Create;
    destructor Destroy; override;
    function ParamCount: Integer;
  end;

  TZPSSignatureList = class(TObject)
  private
    FItems: TList;
    function GetCount: Integer;
    function GetItem(AIndex: Integer): TZPSSignatureInfo;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    procedure Add(AItem: TZPSSignatureInfo);
    function IndexOfSignatureText(const AText: string): Integer;
    property Count: Integer read GetCount;
    property Items[AIndex: Integer]: TZPSSignatureInfo read GetItem; default;
  end;

  TZPSSignatureHelp = class(TObject)
  public
    CallName: string;
    QualifiedCallName: string;
    ReceiverExpr: string;
    ReceiverType: string;
    OpenParenOffset: Integer;
    { 0-based index of the argument under the caret. }
    ActiveParameter: Integer;
    { 0-based index into Signatures. }
    ActiveSignature: Integer;
    Signatures: TZPSSignatureList;
    Diagnostic: string;
    constructor Create;
    destructor Destroy; override;
  end;

  { Symbol categories returned by declaration lookup and workspace search. }
  TZPSSymbolKind = (zskUnknown, zskProcedure, zskFunction, zskMethod,
    zskConstructor, zskDestructor, zskProperty, zskField, zskVariable,
    zskParameter, zskLocal, zskConstant, zskType, zskClass, zskRecord,
    zskEnum, zskUnit);

  { One declaration found at the caret or by a symbol search. All positions use
    the engine convention: 1-based source offset, line split by #10, #13
    ignored, 1-based column. Line/Column are 0 when no source span is known
    (for example host functions or synthetic declarations). }
  TZPSSymbolInfo = class(TObject)
  public
    Name: string;
    QualifiedName: string;
    Kind: TZPSSymbolKind;
    KindName: string;
    { Unit that declares the symbol; empty when unknown. }
    UnitName: string;
    { Owning class/record for members, or empty for global declarations. }
    DeclaringType: string;
    { Enclosing routine for local variables/parameters, or empty. }
    ContainerName: string;
    Signature: string;
    TypeName: string;
    ReturnType: string;
    Visibility: TClassMemberVisibility;
    IsLocal: Boolean;
    IsInherited: Boolean;
    IsOverload: Boolean;
    IsClassMember: Boolean;
    IsStatic: Boolean;
    Position: Integer;
    EndPosition: Integer;
    Line: Integer;
    Column: Integer;
    function DisplayText: string;
  end;

  TZPSSymbolList = class(TObject)
  private
    FItems: TList;
    function GetCount: Integer;
    function GetItem(AIndex: Integer): TZPSSymbolInfo;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    procedure Add(AItem: TZPSSymbolInfo);
    function IndexOfQualifiedName(const AName: string): Integer;
    property Count: Integer read GetCount;
    property Items[AIndex: Integer]: TZPSSymbolInfo read GetItem; default;
  end;

  { Result of FindDeclaration/FindDeclarationAtPos. Symbol points to the first
    candidate and is owned by Symbols; callers must not free Symbol directly. }
  TZPSFindDeclarationResult = class(TObject)
  public
    Found: Boolean;
    Identifier: string;
    QualifiedName: string;
    CaretLine: Integer;
    CaretColumn: Integer;
    CaretOffset: Integer;
    ReceiverExpr: string;
    ReceiverType: string;
    Symbol: TZPSSymbolInfo;
    { All matching declarations (usually one; overloads and ambiguous matches
      may produce several). The first item is the same object as Symbol. }
    Symbols: TZPSSymbolList;
    Diagnostic: string;
    constructor Create;
    destructor Destroy; override;
  end;

  { Result of SearchSymbols. TotalMatches counts unique matches before the
    AMaxResults cutoff; Truncated is True when at least one match was omitted. }
  TZPSSymbolSearchResult = class(TObject)
  public
    Query: string;
    TotalMatches: Integer;
    Truncated: Boolean;
    Symbols: TZPSSymbolList;
    Diagnostic: string;
    constructor Create;
    destructor Destroy; override;
  end;

  { Internal lexical types exposed because the analyzer's private helpers use
    them. Host applications normally do not need them. }
  TZPSITokenKind = (tikIdent, tikNumber, tikString, tikSymbol);

  TZPSIToken = record
    StartPos: Integer;
    EndPos: Integer;
    Kind: TZPSITokenKind;
    Text: string;
  end;

  TZPSITokenArray = array of TZPSIToken;

  TZPSIChainStep = record
    Name: string;
    IsCall: Boolean;
  end;

  TZPSIChainStepArray = array of TZPSIChainStep;

  TZPSIScopeKind = (skNone, skGlobalMethod, skClassMethod, skRecordMethod, skMain);

  TZPSIScope = record
    Kind: TZPSIScopeKind;
    Name: string;
    Qualifier: string;
    Method: TMethodDecl;
    ClassMethod: TClassMethod;
    OwnerClass: TTypeClassDecl;
    OwnerRecord: TTypeRecordDecl;
  end;

  { Internal per-unit source/token context used by declaration lookup and
    symbol search. Exposed in the interface only because the analyzer's
    methods declare it; host applications should ignore it. }
  TZPSIUnitEntry = class(TObject)
  public
    Parser: TParsingEngine;
    UnitName: string;
    Source: string;
    Tokens: TZPSITokenArray;
    IsMain: Boolean;
  end;

  { Standalone analyzer over a source buffer. Create once per buffer version,
    set OnGetFile / HostFunctions before the first query, then call
    GetMemberCompletion* / GetSignatureHelp* / FindDeclaration* /
    SearchSymbols. The source can be incomplete. }
  TZPSIntelliSense = class(TObject)
  private
    FSource: string;
    FRegistry: TZPSHostRegistry;
    FOnGetFile: TGetFileEvent;
    FTolerantUnitResolution: Boolean;
    FHostFunctions: TCore_ObjectList;
    FParser: TParsingEngine;
    FTokens: TZPSITokenArray;
    FActiveTokens: TZPSITokenArray;
    FUnits: TList;
    FSearchLimit: Integer;
    FParseOK: Boolean;
    FAnalyzed: Boolean;
    FScope: TZPSIScope;
    { Records whose bodies were already scanned from source text. Tolerant
      parsing intentionally skips record bodies, so IntelliSense fills record
      fields/methods itself on first use. }
    FRecordCache: TList;
    procedure BuildUnitIndex;
    function CurrentUnitEntry: TZPSIUnitEntry;
    function FindUnitOfType(AType: TTypeDecl): TZPSIUnitEntry;
    function FindUnitByName(const AName: string): TZPSIUnitEntry;
    procedure EnsureRecordMembersForEntry(ARec: TTypeRecordDecl;
      AEntry: TZPSIUnitEntry);
    function FindMethodInEntry(AEntry: TZPSIUnitEntry; const AName: string;
      out AMethod: TMethodDecl): Boolean;
    function FindTypeInEntry(AEntry: TZPSIUnitEntry; const AName: string;
      out AType: TTypeDecl): Boolean;
    function FindVarInEntry(AEntry: TZPSIUnitEntry; const AName: string;
      out AVar: TVarDecl): Boolean;
    function FindConstInEntry(AEntry: TZPSIUnitEntry; const AName: string;
      out AConst: TConstDecl): Boolean;
    function NewSymbol(const AName: string): TZPSSymbolInfo;
    procedure FillSymbolPos(ASymbol: TZPSSymbolInfo; AEntry: TZPSIUnitEntry;
      APos, AEndPos: Integer);
    function SymbolFromType(AEntry: TZPSIUnitEntry;
      AType: TTypeDecl): TZPSSymbolInfo;
    function SymbolFromMethod(AEntry: TZPSIUnitEntry;
      AM: TMethodDecl): TZPSSymbolInfo;
    function SymbolFromVar(AEntry: TZPSIUnitEntry; AVar: TVarDecl;
      AKind: TZPSSymbolKind; const AContainer: string): TZPSSymbolInfo;
    function SymbolFromConst(AEntry: TZPSIUnitEntry;
      AConst: TConstDecl): TZPSSymbolInfo;
    function SymbolFromClassMember(AEntry: TZPSIUnitEntry;
      AOwner: TTypeClassDecl; AMember: TClassMember): TZPSSymbolInfo;
    function SymbolFromRecordField(AEntry: TZPSIUnitEntry;
      ARec: TTypeRecordDecl; AVar: TVarDecl): TZPSSymbolInfo;
    function SymbolFromRecordMethod(AEntry: TZPSIUnitEntry;
      ARec: TTypeRecordDecl; AM: TClassMethod): TZPSSymbolInfo;
    function SymbolFromHostFunction(AInfo: TZPSHostMethodInfo): TZPSSymbolInfo;
    procedure AddClassMemberCandidates(AClass: TTypeClassDecl;
      const AName: string; AStaticContext: Boolean;
      ASymbols: TZPSSymbolList);
    procedure AddSymbolForEntry(ASymbol: TZPSSymbolInfo;
      ASymbols: TZPSSymbolList);
    function ResolveSymbolInEntry(AEntry: TZPSIUnitEntry; const AName: string;
      ASymbols: TZPSSymbolList): Boolean;
    procedure ResolveSimpleIdentifier(const AName: string;
      const AScope: TZPSIScope; ASymbols: TZPSSymbolList);
    procedure ResolveMemberAtType(AType: TTypeDecl; AIsTypeRef: Boolean;
      const AName: string; ASymbols: TZPSSymbolList);
    procedure AddMatchingSearchSymbol(ASymbol: TZPSSymbolInfo;
      ASearchResult: TZPSSymbolSearchResult; ASeen: TStringList);
    procedure CollectSearchSymbolsForUnit(AEntry: TZPSIUnitEntry;
      ASearchResult: TZPSSymbolSearchResult; ASeen: TStringList);
    procedure EnsureRecordMembersParsed(ARec: TTypeRecordDecl);
    function NormalizeAlias(AType: TTypeDecl): TTypeDecl;
    function ResolveTypeRaw(const AName: string): TTypeDecl;
    function FindLocalType(const AScope: TZPSIScope;
      const AName: string): TTypeDecl;
    function ResolveTypeName(const AName: string): TTypeDecl;
    function ResolveVarType(ADecl: TVarDecl): TTypeDecl;
    function FindGlobalVar(const AName: string): TVarDecl;
    function ResolveBaseClass(AClass: TTypeClassDecl): TTypeClassDecl;
    function FindClassMember(AClass: TTypeClassDecl; const AName: string;
      AStaticContext: Boolean; out AMember: TClassMember;
      out ADeclType: TTypeClassDecl): Boolean;
    function ResolveMemberValueType(AMember: TClassMember): TTypeDecl;
    function FindRecordField(ARec: TTypeRecordDecl;
      const AName: string): TVarDecl;
    function FindRecordMethod(ARec: TTypeRecordDecl;
      const AName: string): TClassMethod;
    function ResolveRoutineScope(const AName: string): TZPSIScope;
    function FindCurrentScope(APos: Integer): TZPSIScope;
    function ScopeFindVar(const AScope: TZPSIScope; const AName: string;
      out ADecl: TVarDecl): Boolean;
    function ResolveSimpleName(const AName: string; out AType: TTypeDecl;
      out AIsTypeRef: Boolean; out AErr: string): Boolean;
    function ResolveChain(const ASteps: TZPSIChainStepArray;
      out AType: TTypeDecl; out AIsTypeRef: Boolean;
      out AErr: string): Boolean;
    procedure AddClassMemberInfo(AList: TZPSMemberList; AMember: TClassMember;
      const ADeclaringTypeName: string; AIsInherited: Boolean);
    procedure CollectClassMembers(AClass: TTypeClassDecl;
      AStaticContext: Boolean; AList: TZPSMemberList);
    procedure CollectRecordMembers(ARec: TTypeRecordDecl; AIsTypeRef: Boolean;
      AList: TZPSMemberList);
    procedure CollectMembersForType(AType: TTypeDecl; AIsTypeRef: Boolean;
      out AContext: TZPSCompletionContext; AList: TZPSMemberList);
    function FindMethodInUnits(const AName: string): TMethodDecl;
    function FindGlobalMethod(const AName: string): TMethodDecl;
    procedure AddClassMethodSignature(AList: TZPSSignatureList;
      AM: TClassMethod; const ADeclaringTypeName: string);
    procedure AddGlobalMethodSignature(AList: TZPSSignatureList;
      AM: TMethodDecl; const AQualifiedPrefix: string);
    procedure AddHostFunctionSignature(AList: TZPSSignatureList;
      AInfo: TZPSHostMethodInfo);
    procedure AddBuiltinSignatures(const AName: string;
      AList: TZPSSignatureList);
    procedure CollectClassMethodSignatures(AClass: TTypeClassDecl;
      AStaticContext: Boolean; const AName: string;
      AList: TZPSSignatureList);
    procedure CollectRecordMethodSignatures(ARec: TTypeRecordDecl;
      AStaticContext: Boolean; const AName: string;
      AList: TZPSSignatureList);
  public
    constructor Create(const ASource: string; ARegistry: TZPSHostRegistry = nil);
    destructor Destroy; override;
    { Optional unit source callback, forwarded to the private parser. }
    property OnGetFile: TGetFileEvent read FOnGetFile write FOnGetFile;
    property TolerantUnitResolution: Boolean read FTolerantUnitResolution
      write FTolerantUnitResolution;
    { Non-owning list of TZPSHostMethodInfo (engine FFunctions). Used for
      signature help of host functions registered via RegisterFunction. }
    property HostFunctions: TCore_ObjectList read FHostFunctions
      write FHostFunctions;
    property ParseSucceeded: Boolean read FParseOK;
    procedure Analyze;
    function GetMemberCompletion(ALine, AColumn: Integer): TZPSMemberCompletion;
    function GetMemberCompletionAtPos(APos: Integer): TZPSMemberCompletion;
    function GetSignatureHelp(ALine, AColumn: Integer): TZPSSignatureHelp;
    function GetSignatureHelpAtPos(APos: Integer): TZPSSignatureHelp;
    { Resolve the identifier at a 1-based line/column (or offset) to its
      declaration: unit, prototype/signature and source position. Supports
      local/global symbols, Class.Member / Obj.Member (inherited included),
      record fields/methods, Self, Result and Unit.Symbol references. }
    function FindDeclaration(ALine, AColumn: Integer): TZPSFindDeclarationResult;
    function FindDeclarationAtPos(APos: Integer): TZPSFindDeclarationResult;
    { Case-insensitive substring search over declarations in the current
      script and every resolved unit: global routines, variables, constants,
      types, classes/records and all of their members. AMaxResults <= 0 uses
      the default limit (200). }
    function SearchSymbols(const AQuery: string;
      AMaxResults: Integer = 200): TZPSSymbolSearchResult;
  end;

{ Engine-convention position helpers (same counting rules as parser
  diagnostics: 1-based line, 1-based column, #10 ends a line, #13 ignored). }
function ZPSIntelliSense_LineColToPos(const ASource: string;
  ALine, AColumn: Integer): Integer;
procedure ZPSIntelliSense_PosToLineCol(const ASource: string; APos: Integer;
  out ALine, AColumn: Integer);

implementation

function ToPS(const S: string): TP_String;
begin
  Result.Text := S;
end;

function IsIdentStartCh(C: Char): Boolean;
begin
  Result := C in ['A'..'Z', 'a'..'z', '_'];
end;

function IsIdentCharCh(C: Char): Boolean;
begin
  Result := C in ['A'..'Z', 'a'..'z', '0'..'9', '_'];
end;

function StartsWithText(const AText, APrefix: string): Boolean;
begin
  Result := (Length(APrefix) = 0) or
    ((Length(AText) >= Length(APrefix)) and
     SameText(Copy(AText, 1, Length(APrefix)), APrefix));
end;

{ ---------------------------------------------------------------------------
  Position helpers
  --------------------------------------------------------------------------- }

function ZPSIntelliSense_LineColToPos(const ASource: string;
  ALine, AColumn: Integer): Integer;
var
  i, line, lineStart, lineEnd, lineLen, maxCol, col: Integer;
begin
  if ALine < 1 then ALine := 1;
  if AColumn < 1 then AColumn := 1;
  line := 1;
  lineStart := 1;
  i := 1;
  while (i <= Length(ASource)) and (line < ALine) do
  begin
    if ASource[i] = #10 then
    begin
      Inc(line);
      lineStart := i + 1;
    end;
    Inc(i);
  end;
  if line < ALine then
  begin
    Result := Length(ASource) + 1;
    Exit;
  end;
  lineEnd := lineStart;
  while (lineEnd <= Length(ASource)) and
    not (ASource[lineEnd] in [#13, #10]) do
      Inc(lineEnd);
  lineLen := lineEnd - lineStart;
  maxCol := lineLen + 1;
  col := AColumn;
  if col > maxCol then col := maxCol;
  Result := lineStart + col - 1;
end;

procedure ZPSIntelliSense_PosToLineCol(const ASource: string; APos: Integer;
  out ALine, AColumn: Integer);
var
  i, limit: Integer;
begin
  ALine := 1;
  AColumn := 1;
  if ASource = '' then Exit;
  limit := APos;
  if limit > Length(ASource) + 1 then limit := Length(ASource) + 1;
  for i := 1 to limit - 1 do
  begin
    if ASource[i] = #10 then
    begin
      Inc(ALine);
      AColumn := 1;
    end
    else if ASource[i] <> #13 then
      Inc(AColumn);
  end;
end;

{ ---------------------------------------------------------------------------
  Lightweight Pascal tokenizer (comments and strings are skipped, so caret
  context checks never fire inside them).
  --------------------------------------------------------------------------- }

procedure AddToken(var AList: TZPSITokenArray; var ACount: Integer;
  AStart, AEnd: Integer; AKind: TZPSITokenKind; const AText: string);
var
  newSize: Integer;
begin
  if ACount >= Length(AList) then
  begin
    newSize := Length(AList) * 2 + 64;
    SetLength(AList, newSize);
  end;
  AList[ACount].StartPos := AStart;
  AList[ACount].EndPos := AEnd;
  AList[ACount].Kind := AKind;
  AList[ACount].Text := AText;
  Inc(ACount);
end;

function TokenizeSource(const ASource: string): TZPSITokenArray;
var
  i, n, len, start: Integer;
  c: Char;
  piece: string;
begin
  SetLength(Result, 0);
  n := 0;
  len := Length(ASource);
  i := 1;
  while i <= len do
  begin
    c := ASource[i];
    if c in [' ', #9, #10, #13] then
    begin
      Inc(i);
      Continue;
    end;

    { // line comment }
    if (c = '/') and (i < len) and (ASource[i + 1] = '/') then
    begin
      Inc(i, 2);
      while (i <= len) and not (ASource[i] in [#10, #13]) do
        Inc(i);
      Continue;
    end;

    // Braced comment: { ... } (also covers compiler directives)
    if c = '{' then
    begin
      Inc(i);
      while (i <= len) and (ASource[i] <> '}') do
        Inc(i);
      if i <= len then Inc(i);
      Continue;
    end;

    { (* ... *) comment }
    if (c = '(') and (i < len) and (ASource[i + 1] = '*') then
    begin
      Inc(i, 2);
      while i <= len do
      begin
        if (ASource[i] = '*') and (i < len) and (ASource[i + 1] = ')') then
        begin
          Inc(i, 2);
          Break;
        end;
        Inc(i);
      end;
      Continue;
    end;

    { String literal; an unterminated literal stops at end of line so the
      following lines remain visible to the analyzer while typing. }
    if c = '''' then
    begin
      start := i;
      Inc(i);
      while i <= len do
      begin
        if ASource[i] = '''' then
        begin
          if (i < len) and (ASource[i + 1] = '''') then
            Inc(i, 2)
          else
          begin
            Inc(i);
            Break;
          end;
        end
        else if ASource[i] = #10 then
          Break
        else
          Inc(i);
      end;
      piece := Copy(ASource, start, i - start);
      AddToken(Result, n, start, i - 1, tikString, piece);
      Continue;
    end;

    { Identifier or keyword }
    if IsIdentStartCh(c) then
    begin
      start := i;
      Inc(i);
      while (i <= len) and IsIdentCharCh(ASource[i]) do
        Inc(i);
      piece := Copy(ASource, start, i - start);
      AddToken(Result, n, start, i - 1, tikIdent, piece);
      Continue;
    end;

    { Number (including $hex and #char-code forms) }
    if (c in ['0'..'9']) or (c = '$') or (c = '#') then
    begin
      start := i;
      Inc(i);
      while (i <= len) and (ASource[i] in ['0'..'9', 'A'..'F', 'a'..'f',
        'x', 'X', '$', '#', '_']) do
        Inc(i);
      piece := Copy(ASource, start, i - start);
      AddToken(Result, n, start, i - 1, tikNumber, piece);
      Continue;
    end;

    { Two-character symbols that matter for token boundaries }
    if (i < len) and (
      ((c = '.') and (ASource[i + 1] = '.')) or
      ((c = ':') and (ASource[i + 1] = '=')) or
      ((c = '<') and (ASource[i + 1] in ['=', '>'])) or
      ((c = '>') and (ASource[i + 1] = '='))) then
    begin
      piece := Copy(ASource, i, 2);
      AddToken(Result, n, i, i + 1, tikSymbol, piece);
      Inc(i, 2);
      Continue;
    end;

    AddToken(Result, n, i, i, tikSymbol, c);
    Inc(i);
  end;
  SetLength(Result, n);
end;

function CaretInStringOrComment(const ASource: string; APos: Integer): Boolean;
var
  i, limit: Integer;
  c: Char;
  inStr, inBrace, inParen, inLineCmt: Boolean;
begin
  limit := APos - 1;
  if limit > Length(ASource) then limit := Length(ASource);
  inStr := False;
  inBrace := False;
  inParen := False;
  inLineCmt := False;
  i := 1;
  while i <= limit do
  begin
    c := ASource[i];
    if inLineCmt then
    begin
      if c = #10 then inLineCmt := False;
      Inc(i);
      Continue;
    end;
    if inBrace then
    begin
      if c = '}' then inBrace := False;
      Inc(i);
      Continue;
    end;
    if inParen then
    begin
      if (c = '*') and (i < limit) and (ASource[i + 1] = ')') then
      begin
        inParen := False;
        Inc(i, 2);
      end
      else
        Inc(i);
      Continue;
    end;
    if inStr then
    begin
      if c = '''' then
      begin
        if (i < limit) and (ASource[i + 1] = '''') then
          Inc(i, 2)
        else
        begin
          inStr := False;
          Inc(i);
        end;
      end
      else if c = #10 then
      begin
        inStr := False;
        Inc(i);
      end
      else
        Inc(i);
      Continue;
    end;

    if c = '''' then
    begin
      inStr := True;
      Inc(i);
    end
    else if (c = '/') and (i < limit) and (ASource[i + 1] = '/') then
    begin
      inLineCmt := True;
      Inc(i, 2);
    end
    else if c = '{' then
    begin
      inBrace := True;
      Inc(i);
    end
    else if (c = '(') and (i < limit) and (ASource[i + 1] = '*') then
    begin
      inParen := True;
      Inc(i, 2);
    end
    else
      Inc(i);
  end;
  Result := inStr or inBrace or inParen or inLineCmt;
end;

{ ---------------------------------------------------------------------------
  Result containers
  --------------------------------------------------------------------------- }

constructor TZPSMemberList.Create;
begin
  inherited Create;
  FItems := TList.Create;
end;

destructor TZPSMemberList.Destroy;
begin
  Clear;
  FItems.Free;
  inherited Destroy;
end;

procedure TZPSMemberList.Clear;
var
  i: Integer;
begin
  for i := 0 to FItems.Count - 1 do
    TObject(FItems[i]).Free;
  FItems.Clear;
end;

procedure TZPSMemberList.Add(AItem: TZPSMemberInfo);
begin
  FItems.Add(AItem);
end;

function TZPSMemberList.GetCount: Integer;
begin
  Result := FItems.Count;
end;

function TZPSMemberList.GetItem(AIndex: Integer): TZPSMemberInfo;
begin
  Result := TZPSMemberInfo(FItems[AIndex]);
end;

function TZPSMemberList.IndexOfName(const AName: string): Integer;
var
  i: Integer;
begin
  for i := 0 to FItems.Count - 1 do
    if SameText(TZPSMemberInfo(FItems[i]).Name, AName) then
    begin
      Result := i;
      Exit;
    end;
  Result := -1;
end;

constructor TZPSMemberCompletion.Create;
begin
  inherited Create;
  Members := TZPSMemberList.Create;
  Context := zccNone;
end;

destructor TZPSMemberCompletion.Destroy;
begin
  Members.Free;
  inherited Destroy;
end;

constructor TZPSSignatureParamList.Create;
begin
  inherited Create;
  FItems := TList.Create;
end;

destructor TZPSSignatureParamList.Destroy;
begin
  Clear;
  FItems.Free;
  inherited Destroy;
end;

procedure TZPSSignatureParamList.Clear;
var
  i: Integer;
begin
  for i := 0 to FItems.Count - 1 do
    TObject(FItems[i]).Free;
  FItems.Clear;
end;

procedure TZPSSignatureParamList.Add(AItem: TZPSSignatureParamInfo);
begin
  FItems.Add(AItem);
end;

function TZPSSignatureParamList.GetCount: Integer;
begin
  Result := FItems.Count;
end;

function TZPSSignatureParamList.GetItem(AIndex: Integer): TZPSSignatureParamInfo;
begin
  Result := TZPSSignatureParamInfo(FItems[AIndex]);
end;

function TZPSSignatureParamInfo.DisplayText: string;
begin
  Result := Name;
  if TypeName <> '' then Result := Result + ': ' + TypeName;
  if Modifier <> '' then Result := Modifier + ' ' + Result;
  if DefaultValue <> '' then Result := Result + ' = ' + DefaultValue;
end;

constructor TZPSSignatureInfo.Create;
begin
  inherited Create;
  Params := TZPSSignatureParamList.Create;
  Kind := zmkUnknown;
end;

destructor TZPSSignatureInfo.Destroy;
begin
  Params.Free;
  inherited Destroy;
end;

function TZPSSignatureInfo.ParamCount: Integer;
begin
  Result := Params.Count;
end;

constructor TZPSSignatureList.Create;
begin
  inherited Create;
  FItems := TList.Create;
end;

destructor TZPSSignatureList.Destroy;
begin
  Clear;
  FItems.Free;
  inherited Destroy;
end;

procedure TZPSSignatureList.Clear;
var
  i: Integer;
begin
  for i := 0 to FItems.Count - 1 do
    TObject(FItems[i]).Free;
  FItems.Clear;
end;

procedure TZPSSignatureList.Add(AItem: TZPSSignatureInfo);
begin
  FItems.Add(AItem);
end;

function TZPSSignatureList.GetCount: Integer;
begin
  Result := FItems.Count;
end;

function TZPSSignatureList.GetItem(AIndex: Integer): TZPSSignatureInfo;
begin
  Result := TZPSSignatureInfo(FItems[AIndex]);
end;

function TZPSSignatureList.IndexOfSignatureText(const AText: string): Integer;
var
  i: Integer;
begin
  for i := 0 to FItems.Count - 1 do
    if SameText(TZPSSignatureInfo(FItems[i]).SignatureText, AText) then
    begin
      Result := i;
      Exit;
    end;
  Result := -1;
end;

constructor TZPSSignatureHelp.Create;
begin
  inherited Create;
  Signatures := TZPSSignatureList.Create;
  ActiveParameter := 0;
  ActiveSignature := 0;
end;

destructor TZPSSignatureHelp.Destroy;
begin
  Signatures.Free;
  inherited Destroy;
end;

function SymbolKindName(AKind: TZPSSymbolKind): string;
begin
  case AKind of
    zskProcedure: Result := 'procedure';
    zskFunction: Result := 'function';
    zskMethod: Result := 'method';
    zskConstructor: Result := 'constructor';
    zskDestructor: Result := 'destructor';
    zskProperty: Result := 'property';
    zskField: Result := 'field';
    zskVariable: Result := 'variable';
    zskParameter: Result := 'parameter';
    zskLocal: Result := 'local';
    zskConstant: Result := 'constant';
    zskType: Result := 'type';
    zskClass: Result := 'class';
    zskRecord: Result := 'record';
    zskEnum: Result := 'enum';
    zskUnit: Result := 'unit';
  else
    Result := 'unknown';
  end;
end;

function TZPSSymbolInfo.DisplayText: string;
begin
  if Trim(Signature) <> '' then
    Result := Signature
  else if QualifiedName <> '' then
    Result := QualifiedName
  else
    Result := Name;
end;

constructor TZPSSymbolList.Create;
begin
  inherited Create;
  FItems := TList.Create;
end;

destructor TZPSSymbolList.Destroy;
begin
  Clear;
  FItems.Free;
  inherited Destroy;
end;

function TZPSSymbolList.GetCount: Integer;
begin
  Result := FItems.Count;
end;

function TZPSSymbolList.GetItem(AIndex: Integer): TZPSSymbolInfo;
begin
  Result := TZPSSymbolInfo(FItems[AIndex]);
end;

procedure TZPSSymbolList.Clear;
var
  i: Integer;
begin
  for i := 0 to FItems.Count - 1 do
    TObject(FItems[i]).Free;
  FItems.Clear;
end;

procedure TZPSSymbolList.Add(AItem: TZPSSymbolInfo);
begin
  if AItem <> nil then
    FItems.Add(AItem);
end;

function TZPSSymbolList.IndexOfQualifiedName(const AName: string): Integer;
var
  i: Integer;
begin
  Result := -1;
  for i := 0 to FItems.Count - 1 do
    if SameText(Items[i].QualifiedName, AName) then
    begin
      Result := i;
      Exit;
    end;
end;

constructor TZPSFindDeclarationResult.Create;
begin
  inherited Create;
  Symbols := TZPSSymbolList.Create;
  Symbol := nil;
end;

destructor TZPSFindDeclarationResult.Destroy;
begin
  Symbols.Free;
  Symbol := nil;
  inherited Destroy;
end;

constructor TZPSSymbolSearchResult.Create;
begin
  inherited Create;
  Symbols := TZPSSymbolList.Create;
end;

destructor TZPSSymbolSearchResult.Destroy;
begin
  Symbols.Free;
  inherited Destroy;
end;

{ ---------------------------------------------------------------------------
  Token / declaration helpers
  --------------------------------------------------------------------------- }

function TokenIsIdent(const ATokens: TZPSITokenArray; AIndex: Integer;
  const AText: string): Boolean;
begin
  Result := (AIndex >= 0) and (AIndex <= High(ATokens)) and
    (ATokens[AIndex].Kind = tikIdent) and SameText(ATokens[AIndex].Text, AText);
end;

function TokenIsSymbol(const ATokens: TZPSITokenArray; AIndex: Integer;
  const AText: string): Boolean;
begin
  Result := (AIndex >= 0) and (AIndex <= High(ATokens)) and
    (ATokens[AIndex].Kind = tikSymbol) and (ATokens[AIndex].Text = AText);
end;

function FindMatchingForward(const ATokens: TZPSITokenArray; AOpenIndex: Integer;
  const AOpenText, ACloseText: string): Integer;
var
  i, depth: Integer;
begin
  Result := -1;
  depth := 0;
  for i := AOpenIndex to High(ATokens) do
  begin
    if (ATokens[i].Kind = tikSymbol) and (ATokens[i].Text = AOpenText) then
      Inc(depth)
    else if (ATokens[i].Kind = tikSymbol) and (ATokens[i].Text = ACloseText) then
    begin
      Dec(depth);
      if depth = 0 then
      begin
        Result := i;
        Exit;
      end;
    end;
  end;
end;

function FindMatchingBackward(const ATokens: TZPSITokenArray; ACloseIndex: Integer;
  const AOpenText, ACloseText: string): Integer;
var
  i, depth: Integer;
begin
  Result := -1;
  depth := 0;
  for i := ACloseIndex downto 0 do
  begin
    if (ATokens[i].Kind = tikSymbol) and (ATokens[i].Text = ACloseText) then
      Inc(depth)
    else if (ATokens[i].Kind = tikSymbol) and (ATokens[i].Text = AOpenText) then
    begin
      Dec(depth);
      if depth = 0 then
      begin
        Result := i;
        Exit;
      end;
    end;
  end;
end;

function IsClassBlockOpen(const ATokens: TZPSITokenArray; AIndex: Integer): Boolean;
var
  j: Integer;
  nextText, prevText, prevPrevText: string;
begin
  Result := False;
  if (AIndex < 0) or (AIndex > High(ATokens)) then Exit;
  if not ((ATokens[AIndex].Kind = tikIdent) and
    SameText(ATokens[AIndex].Text, 'class')) then Exit;

  { "class function / class var / class property / class operator ..." are
    modifiers, not a class body. }
  if AIndex + 1 <= High(ATokens) then
  begin
    if ATokens[AIndex + 1].Kind = tikIdent then
    begin
      nextText := ATokens[AIndex + 1].Text;
      if SameText(nextText, 'function') or SameText(nextText, 'procedure') or
         SameText(nextText, 'constructor') or SameText(nextText, 'destructor') or
         SameText(nextText, 'operator') or SameText(nextText, 'var') or
         SameText(nextText, 'property') or SameText(nextText, 'const') or
         SameText(nextText, 'threadvar') or SameText(nextText, 'of') then
      begin
        Exit(False);
      end;
    end;
    if TokenIsSymbol(ATokens, AIndex + 1, ';') then
      Exit(False); { forward declaration: TFoo = class; }
    if TokenIsSymbol(ATokens, AIndex + 1, '(') then
    begin
      j := FindMatchingForward(ATokens, AIndex + 1, '(', ')');
      if j < 0 then Exit(False);
      if TokenIsSymbol(ATokens, j + 1, ';') then
        Exit(False); { forward declaration with ancestor: TFoo = class(TBar); }
    end;
  end;

  prevText := '';
  prevPrevText := '';
  if AIndex > 0 then prevText := ATokens[AIndex - 1].Text;
  if AIndex > 1 then prevPrevText := ATokens[AIndex - 2].Text;
  if (ATokens[AIndex - 1].Kind = tikSymbol) and (prevText = '=') then
    Result := True
  else if (ATokens[AIndex - 1].Kind = tikIdent) and SameText(prevText, 'packed') and
    (AIndex > 1) and (ATokens[AIndex - 2].Kind = tikSymbol) and (prevPrevText = '=') then
    Result := True;
end;

{ Extracts the postfix receiver expression ending at AEndIndex. Returns the
  chain steps in source order and the start token index. Supports:
  Ident(.Ident)*, calls Ident(...), and array indexing Ident[...]. }
function ExtractReceiverChain(const ATokens: TZPSITokenArray;
  AEndIndex: Integer; out AStartIndex: Integer;
  out ASteps: TZPSIChainStepArray): Boolean;
var
  i, j, openIdx, stepCount, tokIdx: Integer;
  rev: TZPSIChainStepArray;
begin
  Result := False;
  AStartIndex := -1;
  SetLength(ASteps, 0);
  if (AEndIndex < 0) or (AEndIndex > High(ATokens)) then Exit;
  SetLength(rev, 0);
  stepCount := 0;
  i := AEndIndex;
  while i >= 0 do
  begin
    { Skip a suffix [...] attached to the previous atom. }
    if TokenIsSymbol(ATokens, i, ']') then
    begin
      openIdx := FindMatchingBackward(ATokens, i, '[', ']');
      if openIdx < 0 then Exit;
      i := openIdx - 1;
      Continue;
    end;

    if TokenIsSymbol(ATokens, i, ')') then
    begin
      openIdx := FindMatchingBackward(ATokens, i, '(', ')');
      if openIdx < 1 then Exit;
      if ATokens[openIdx - 1].Kind <> tikIdent then Exit;
      tokIdx := openIdx - 1;
      if stepCount >= Length(rev) then
        SetLength(rev, stepCount * 2 + 8);
      rev[stepCount].Name := ATokens[tokIdx].Text;
      rev[stepCount].IsCall := True;
      Inc(stepCount);
      AStartIndex := tokIdx;
      i := tokIdx - 1;
    end
    else if ATokens[i].Kind = tikIdent then
    begin
      if stepCount >= Length(rev) then
        SetLength(rev, stepCount * 2 + 8);
      rev[stepCount].Name := ATokens[i].Text;
      rev[stepCount].IsCall := False;
      Inc(stepCount);
      AStartIndex := i;
      Dec(i);
    end
    else
      Exit;

    { Another segment follows only when preceded by a single member dot. }
    if (i >= 0) and (ATokens[i].Kind = tikSymbol) and (ATokens[i].Text = '.') then
    begin
      Dec(i);
      if i < 0 then Exit;
      Continue;
    end
    else
      Break;
  end;

  if (stepCount = 0) or (AStartIndex < 0) then Exit;
  SetLength(ASteps, stepCount);
  for j := 0 to stepCount - 1 do
    ASteps[j] := rev[stepCount - 1 - j];
  Result := True;
end;

function ScopeIsClassContext(const AScope: TZPSIScope): Boolean;
begin
  Result := False;
  if (AScope.Kind in [skClassMethod, skRecordMethod]) and
    (AScope.ClassMethod <> nil) then
    Result := (cmtClass in AScope.ClassMethod.ClassMethodTypes) or
      (cmtStatic in AScope.ClassMethod.ClassMethodTypes);
end;

function MemberMatchesStaticContext(AMember: TClassMember;
  AStaticContext: Boolean): Boolean;
var
  m: TClassMethod;
  isClassLevel: Boolean;
begin
  Result := False;
  if AMember = nil then Exit;
  if AMember is TClassMethod then
  begin
    m := TClassMethod(AMember);
    isClassLevel := (cmdConstructor in m.ClassMethodTypes) or
      (cmtClass in m.ClassMethodTypes) or (cmtStatic in m.ClassMethodTypes);
    if AStaticContext then
      Result := isClassLevel
    else
      Result := not isClassLevel;
  end
  else if AMember is TClassMemberField then
    Result := TClassMemberField(AMember).IsClassVar = AStaticContext
  else if AMember is TClassMemberProperty then
    Result := TClassMemberProperty(AMember).IsClassProperty = AStaticContext;
end;

function MemberKindOf(AMember: TClassMember): TZPSMemberKind;
begin
  if AMember is TClassMethod then
  begin
    if cmdConstructor in TClassMethod(AMember).ClassMethodTypes then
      Result := zmkConstructor
    else if cmdDestroy in TClassMethod(AMember).ClassMethodTypes then
      Result := zmkDestructor
    else
      Result := zmkMethod;
  end
  else if AMember is TClassMemberProperty then
    Result := zmkProperty
  else if AMember is TClassMemberField then
    Result := zmkField
  else
    Result := zmkUnknown;
end;

function ClassMethodParams(AM: TClassMethod): TVarDeclList;
begin
  Result := nil;
  if AM = nil then Exit;
  if AM.ImplParamList.VarList.FList.Count > 0 then
    Result := AM.ImplParamList.VarList
  else
    Result := AM.ParamList.VarList;
end;

procedure GetOrderedVarNames(AVarList: TVarDeclList; ANames: TStringList);
var
  i, j, keyPos, curPos: Integer;
  key: string;
  keyDecl, curDecl: TVarDecl;
  allHavePos: Boolean;
begin
  ANames.Clear;
  if AVarList = nil then Exit;
  AVarList.FList.GetNameList(ANames);
  allHavePos := True;
  for i := 0 to ANames.Count - 1 do
  begin
    curDecl := AVarList.Decl[ToPS(ANames[i])];
    if (curDecl = nil) or (curDecl.bPos <= 0) then
    begin
      allHavePos := False;
      Break;
    end;
  end;
  if not allHavePos then Exit;
  for i := 1 to ANames.Count - 1 do
  begin
    key := ANames[i];
    keyDecl := AVarList.Decl[ToPS(key)];
    keyPos := keyDecl.bPos;
    j := i - 1;
    while j >= 0 do
    begin
      curDecl := AVarList.Decl[ToPS(ANames[j])];
      curPos := curDecl.bPos;
      if curPos <= keyPos then Break;
      ANames[j + 1] := ANames[j];
      Dec(j);
    end;
    ANames[j + 1] := key;
  end;
end;

function BuildParamsText(AVarList: TVarDeclList): string;
var
  names: TStringList;
  i: Integer;
  d: TVarDecl;
  p, op: string;
begin
  Result := '';
  if AVarList = nil then Exit;
  names := TStringList.Create;
  names.CaseSensitive := False;
  try
    GetOrderedVarNames(AVarList, names);
    for i := 0 to names.Count - 1 do
    begin
      d := AVarList.Decl[ToPS(names[i])];
      if d = nil then Continue;
      p := '';
      op := LowerCase(Trim(d.OperationDecl.Text));
      if op <> '' then p := op + ' ';
      p := p + d.Name.Text;
      if Trim(d.TypeDecl.Text) <> '' then p := p + ': ' + Trim(d.TypeDecl.Text);
      if Trim(d.InitValueDecl.Text) <> '' then p := p + ' = ' + Trim(d.InitValueDecl.Text);
      if Result <> '' then Result := Result + '; ';
      Result := Result + p;
    end;
  finally
    names.Free;
  end;
end;

procedure AddParamInfosFromVarList(AOut: TZPSSignatureParamList;
  AVarList: TVarDeclList);
var
  names: TStringList;
  i: Integer;
  d: TVarDecl;
  p: TZPSSignatureParamInfo;
  op: string;
begin
  if AVarList = nil then Exit;
  names := TStringList.Create;
  names.CaseSensitive := False;
  try
    GetOrderedVarNames(AVarList, names);
    for i := 0 to names.Count - 1 do
    begin
      d := AVarList.Decl[ToPS(names[i])];
      if d = nil then Continue;
      p := TZPSSignatureParamInfo.Create;
      p.Name := d.Name.Text;
      p.TypeName := Trim(d.TypeDecl.Text);
      p.DefaultValue := Trim(d.InitValueDecl.Text);
      op := LowerCase(Trim(d.OperationDecl.Text));
      p.Modifier := op;
      p.IsVar := op = 'var';
      p.IsConst := op = 'const';
      p.IsOut := op = 'out';
      AOut.Add(p);
    end;
  finally
    names.Free;
  end;
end;

function BuildClassMethodSignature(AM: TClassMethod): string;
var
  params, ret, kw, prefix: string;
begin
  Result := '';
  if AM = nil then Exit;
  params := BuildParamsText(ClassMethodParams(AM));
  ret := '';
  if AM.ReturnDecl <> nil then ret := Trim(AM.ReturnDecl.TypeDecl.Text);
  if cmdConstructor in AM.ClassMethodTypes then
    kw := 'constructor'
  else if cmdDestroy in AM.ClassMethodTypes then
    kw := 'destructor'
  else if ret <> '' then
    kw := 'function'
  else
    kw := 'procedure';
  prefix := '';
  if ((cmtClass in AM.ClassMethodTypes) or (cmtStatic in AM.ClassMethodTypes)) and
    (kw <> 'constructor') and (kw <> 'destructor') then
    prefix := 'class ';
  Result := prefix + kw + ' ' + AM.Name.Text + '(' + params + ')';
  if (kw = 'function') and (ret <> '') then
    Result := Result + ': ' + ret;
  if cmtStatic in AM.ClassMethodTypes then
    Result := Result + '; static';
end;

function BuildGlobalMethodSignature(AM: TMethodDecl): string;
var
  ret, kw: string;
begin
  Result := '';
  if AM = nil then Exit;
  ret := '';
  if AM.ReturnDecl <> nil then ret := Trim(AM.ReturnDecl.TypeDecl.Text);
  if ret <> '' then kw := 'function' else kw := 'procedure';
  Result := kw + ' ' + AM.Name.Text + '(' +
    BuildParamsText(AM.ParamList.VarList) + ')';
  if (kw = 'function') and (ret <> '') then
    Result := Result + ': ' + ret;
end;

procedure ParseParamSpecs(AOut: TZPSSignatureParamList; const ASpecs: string);
var
  rest, item, s, modi, nm, typ, def: string;
  p, semi: Integer;
  info: TZPSSignatureParamInfo;
begin
  rest := Trim(ASpecs);
  while rest <> '' do
  begin
    semi := Pos(';', rest);
    if semi > 0 then
    begin
      item := Trim(Copy(rest, 1, semi - 1));
      rest := Trim(Copy(rest, semi + 1, MaxInt));
    end
    else
    begin
      item := rest;
      rest := '';
    end;
    if item = '' then Continue;
    s := item;
    def := '';
    p := Pos('=', s);
    if p > 0 then
    begin
      def := Trim(Copy(s, p + 1, MaxInt));
      s := Trim(Copy(s, 1, p - 1));
    end;
    modi := '';
    if StartsWithText(s, 'const ') then
    begin
      modi := 'const';
      s := Trim(Copy(s, 7, MaxInt));
    end
    else if StartsWithText(s, 'var ') then
    begin
      modi := 'var';
      s := Trim(Copy(s, 5, MaxInt));
    end
    else if StartsWithText(s, 'out ') then
    begin
      modi := 'out';
      s := Trim(Copy(s, 5, MaxInt));
    end
    else if StartsWithText(s, 'in ') then
    begin
      modi := 'in';
      s := Trim(Copy(s, 4, MaxInt));
    end;
    nm := s;
    typ := '';
    p := Pos(':', s);
    if p > 0 then
    begin
      nm := Trim(Copy(s, 1, p - 1));
      typ := Trim(Copy(s, p + 1, MaxInt));
    end;
    info := TZPSSignatureParamInfo.Create;
    info.Name := nm;
    info.TypeName := typ;
    info.Modifier := modi;
    info.DefaultValue := def;
    info.IsVar := modi = 'var';
    info.IsConst := modi = 'const';
    info.IsOut := modi = 'out';
    AOut.Add(info);
  end;
end;

procedure AddBuiltinSignature(AList: TZPSSignatureList; const AName,
  AParamSpecs, ARetType: string);
var
  sig: TZPSSignatureInfo;
begin
  sig := TZPSSignatureInfo.Create;
  sig.Name := AName;
  sig.QualifiedName := AName;
  sig.DeclaringType := 'System';
  sig.Kind := zmkMethod;
  sig.ReturnType := ARetType;
  ParseParamSpecs(sig.Params, AParamSpecs);
  if ARetType <> '' then
    sig.SignatureText := 'function ' + AName + '(' + AParamSpecs + '): ' + ARetType
  else
    sig.SignatureText := 'procedure ' + AName + '(' + AParamSpecs + ')';
  AList.Add(sig);
end;

function NativeKindTypeName(AKind: TZPSValueKind): string;
begin
  case AKind of
    zvInteger: Result := 'Integer';
    zvFloat: Result := 'Double';
    zvBoolean: Result := 'Boolean';
    zvString: Result := 'String';
    zvObject: Result := 'TObject';
    zvVariant: Result := 'Variant';
  else
    Result := '';
  end;
end;

function PosToLine(const ASource: string; APos: Integer): Integer;
var
  l, c: Integer;
begin
  if APos <= 0 then
  begin
    Result := 0;
    Exit;
  end;
  ZPSIntelliSense_PosToLineCol(ASource, APos, l, c);
  Result := l;
end;

{ ---------------------------------------------------------------------------
  TZPSIntelliSense
  --------------------------------------------------------------------------- }

constructor TZPSIntelliSense.Create(const ASource: string;
  ARegistry: TZPSHostRegistry);
begin
  inherited Create;
  FSource := ASource;
  FRegistry := ARegistry;
  FOnGetFile := nil;
  FTolerantUnitResolution := True;
  FHostFunctions := nil;
  FParser := nil;
  FParseOK := False;
  FAnalyzed := False;
  FRecordCache := TList.Create;
  FUnits := TList.Create;
  SetLength(FActiveTokens, 0);
end;

destructor TZPSIntelliSense.Destroy;
var
  i: Integer;
begin
  if FRecordCache <> nil then
    FRecordCache.Free;
  FRecordCache := nil;
  if FUnits <> nil then
  begin
    for i := 0 to FUnits.Count - 1 do
      TObject(FUnits[i]).Free;
    FUnits.Free;
  end;
  FUnits := nil;
  if FParser <> nil then
    DisposeObject(FParser);
  FParser := nil;
  inherited Destroy;
end;

procedure TZPSIntelliSense.Analyze;
var
  src: TP_String;
begin
  if FAnalyzed then Exit;
  if FParser <> nil then
  begin
    DisposeObject(FParser);
    FParser := nil;
  end;
  FParser := TParsingEngine.Create;
  if FRegistry <> nil then
  begin
    DisposeObject(FParser.NativeHostRegistry);
    FParser.NativeHostRegistry := FRegistry;
    FParser.OwnsNativeHostRegistry := False;
  end;
  FParser.OnGetFile := FOnGetFile;
  FParser.TolerantParsing := True;
  FParser.TolerantUnitResolution := FTolerantUnitResolution;
  FParser.CaptureTopLevelDecls := True;
  FParser.SyntaxCheckMode := True;
  src.Text := FSource;
  FParseOK := FParser.Parsing(src);
  FTokens := TokenizeSource(FSource);
  FActiveTokens := FTokens;
  BuildUnitIndex;
  FAnalyzed := True;
end;

function TZPSIntelliSense.GetMemberCompletion(ALine,
  AColumn: Integer): TZPSMemberCompletion;
begin
  Result := GetMemberCompletionAtPos(
    ZPSIntelliSense_LineColToPos(FSource, ALine, AColumn));
end;

function TZPSIntelliSense.GetSignatureHelp(ALine,
  AColumn: Integer): TZPSSignatureHelp;
begin
  Result := GetSignatureHelpAtPos(
    ZPSIntelliSense_LineColToPos(FSource, ALine, AColumn));
end;

function TZPSIntelliSense.NormalizeAlias(AType: TTypeDecl): TTypeDecl;
var
  t, nxt: TTypeDecl;
  guard: Integer;
begin
  t := AType;
  guard := 0;
  while (t <> nil) and (t is TTypeLinkDecl) and (guard < 64) do
  begin
    Inc(guard);
    nxt := TTypeLinkDecl(t).Link;
    if (nxt = nil) and (TTypeLinkDecl(t).LinkDecl.Text <> '') and
      (FParser <> nil) then
      nxt := FParser.FindOverType(TTypeLinkDecl(t).LinkDecl, True, True);
    if (nxt = nil) or (nxt = t) then Break;
    t := nxt;
  end;
  Result := t;
end;

function TZPSIntelliSense.ResolveTypeRaw(const AName: string): TTypeDecl;
var
  nm: string;
begin
  Result := nil;
  nm := Trim(AName);
  if (nm = '') or (FParser = nil) then Exit;
  Result := NormalizeAlias(FParser.FindOverType(ToPS(nm), True, True));
end;

function TZPSIntelliSense.FindLocalType(const AScope: TZPSIScope;
  const AName: string): TTypeDecl;
var
  t: TTypeDecl;
begin
  Result := nil;
  t := nil;
  if (AScope.Kind = skGlobalMethod) and (AScope.Method <> nil) then
  begin
    if AScope.Method.TypeContainer <> nil then
      t := AScope.Method.TypeContainer.TypeList.Decl[ToPS(AName)];
  end
  else if (AScope.Kind in [skClassMethod, skRecordMethod]) and
    (AScope.ClassMethod <> nil) then
  begin
    if AScope.ClassMethod.TypeContainer <> nil then
      t := AScope.ClassMethod.TypeContainer.TypeList.Decl[ToPS(AName)];
  end;
  Result := NormalizeAlias(t);
end;

function TZPSIntelliSense.ResolveTypeName(const AName: string): TTypeDecl;
var
  t: TTypeDecl;
begin
  t := FindLocalType(FScope, AName);
  if t <> nil then
  begin
    Result := t;
    Exit;
  end;
  Result := ResolveTypeRaw(AName);
end;

function TZPSIntelliSense.ResolveVarType(ADecl: TVarDecl): TTypeDecl;
begin
  Result := nil;
  if ADecl = nil then Exit;
  Result := NormalizeAlias(ADecl.ValueType);
  if Result = nil then
    Result := ResolveTypeName(ADecl.TypeDecl.Text);
end;

function TZPSIntelliSense.FindGlobalVar(const AName: string): TVarDecl;
var
  cs: TCodeStruct;
begin
  Result := nil;
  if (FParser = nil) or (FParser.CodeStruct = nil) then Exit;
  cs := FParser.CodeStruct;
  if cs.Imp <> nil then
    Result := cs.Imp.VarContainer.VarList.Decl[ToPS(AName)];
  if (Result = nil) and (cs.Header <> nil) then
    Result := cs.Header.VarContainer.VarList.Decl[ToPS(AName)];
end;

function TZPSIntelliSense.ResolveBaseClass(
  AClass: TTypeClassDecl): TTypeClassDecl;
var
  t: TTypeDecl;
begin
  Result := nil;
  if AClass = nil then Exit;
  if AClass.InheritedDecl <> nil then
  begin
    t := NormalizeAlias(AClass.InheritedDecl);
    if t is TTypeClassDecl then
      Result := TTypeClassDecl(t);
    Exit;
  end;
  if Trim(AClass.InheritedName) <> '' then
  begin
    t := ResolveTypeRaw(AClass.InheritedName);
    if t is TTypeClassDecl then
      Result := TTypeClassDecl(t);
  end;
end;

function TZPSIntelliSense.FindClassMember(AClass: TTypeClassDecl;
  const AName: string; AStaticContext: Boolean; out AMember: TClassMember;
  out ADeclType: TTypeClassDecl): Boolean;
var
  cur: TTypeClassDecl;
  i, guard: Integer;
  m: TClassMember;
begin
  Result := False;
  AMember := nil;
  ADeclType := nil;
  cur := AClass;
  guard := 0;
  while (cur <> nil) and (guard < 64) do
  begin
    for i := 0 to cur.Overloads.Count - 1 do
    begin
      m := TClassMember(cur.Overloads[i]);
      if m = nil then Continue;
      if not SameText(m.Name.Text, AName) then Continue;
      if not MemberMatchesStaticContext(m, AStaticContext) then Continue;
      AMember := m;
      ADeclType := cur;
      Result := True;
      Exit;
    end;
    cur := ResolveBaseClass(cur);
    Inc(guard);
  end;
end;

function TZPSIntelliSense.ResolveMemberValueType(
  AMember: TClassMember): TTypeDecl;
var
  t: TTypeDecl;
begin
  Result := nil;
  if AMember = nil then Exit;
  if AMember is TClassMemberField then
  begin
    t := NormalizeAlias(TClassMemberField(AMember).ValueType);
    if t = nil then
      t := ResolveTypeRaw(TClassMemberField(AMember).TypeDecl.Text);
    Result := t;
  end
  else if AMember is TClassMemberProperty then
  begin
    t := NormalizeAlias(TClassMemberProperty(AMember).ValueType);
    if t = nil then
      t := ResolveTypeRaw(TClassMemberProperty(AMember).TypeDecl.Text);
    Result := t;
  end
  else if AMember is TClassMethod then
  begin
    if TClassMethod(AMember).ReturnDecl <> nil then
    begin
      t := NormalizeAlias(TClassMethod(AMember).ReturnDecl.ValueType);
      if t = nil then
        t := ResolveTypeRaw(TClassMethod(AMember).ReturnDecl.TypeDecl.Text);
      Result := t;
    end;
  end;
end;

function IsRecordDirectiveWord(const W: string): Boolean;
begin
  Result := SameText(W, 'static') or SameText(W, 'overload') or
    SameText(W, 'virtual') or SameText(W, 'override') or
    SameText(W, 'abstract') or SameText(W, 'final') or
    SameText(W, 'inline') or SameText(W, 'deprecated') or
    SameText(W, 'platform') or SameText(W, 'dynamic') or
    SameText(W, 'reintroduce') or SameText(W, 'experimental') or
    SameText(W, 'stdcall') or SameText(W, 'register') or
    SameText(W, 'cdecl') or SameText(W, 'safecall') or
    SameText(W, 'assembler') or SameText(W, 'helper');
end;

function JoinRecordTokens(const ATokens: TZPSITokenArray;
  AFrom, ATo: Integer): string;
var
  i: Integer;
  cur, prev: string;
  needSpace: Boolean;
begin
  Result := '';
  prev := '';
  for i := AFrom to ATo do
  begin
    if (i < 0) or (i > High(ATokens)) then Continue;
    cur := ATokens[i].Text;
    needSpace := (Result <> '');
    if needSpace then
    begin
      if (cur = ',') or (cur = ';') or (cur = ')') or (cur = ']') or
        (cur = '>') or (cur = '.') or (cur = ':') or (cur = '<') then
        needSpace := False
      else if (prev = '(') or (prev = '[') or (prev = '<') or (prev = '.') then
        needSpace := False;
    end;
    if needSpace then Result := Result + ' ';
    Result := Result + cur;
    prev := cur;
  end;
  Result := Trim(Result);
end;

{ Parses parameter declarations from token range AFrom..ATo (tokens strictly
  between the parentheses) into AVarList. Used for record methods, whose
  bodies/declarations the tolerant parser skips. }
procedure ParseRecordParamTokens(const ATokens: TZPSITokenArray;
  AFrom, ATo: Integer; AVarList: TVarDeclList);
var
  i, j, q, p, colonIdx, eqIdx, depth, tEnd: Integer;
  segStart: Integer;
  modifier, typeText, defText, nm: string;
  names: TStringList;
  d: TVarDecl;
begin
  if (AVarList = nil) or (AFrom > ATo) then Exit;
  names := TStringList.Create;
  names.CaseSensitive := False;
  try
    i := AFrom;
    while i <= ATo do
    begin
      segStart := i;
      depth := 0;
      j := i;
      while j <= ATo do
      begin
        if ATokens[j].Kind = tikSymbol then
        begin
          if (ATokens[j].Text = '(') or (ATokens[j].Text = '[') then
            Inc(depth)
          else if (ATokens[j].Text = ')') or (ATokens[j].Text = ']') then
          begin
            if depth > 0 then Dec(depth);
          end
          else if (depth = 0) and (ATokens[j].Text = ';') then
            Break;
        end;
        Inc(j);
      end;
      q := j - 1;

      p := segStart;
      modifier := '';
      if (p <= q) and (ATokens[p].Kind = tikIdent) and
        (SameText(ATokens[p].Text, 'const') or SameText(ATokens[p].Text, 'var') or
         SameText(ATokens[p].Text, 'out') or SameText(ATokens[p].Text, 'constref') or
         SameText(ATokens[p].Text, 'in')) then
      begin
        modifier := LowerCase(ATokens[p].Text);
        Inc(p);
      end;
      colonIdx := -1;
      eqIdx := -1;
      depth := 0;
      tEnd := q;
      for p := p to q do
      begin
        if ATokens[p].Kind = tikSymbol then
        begin
          if (ATokens[p].Text = '(') or (ATokens[p].Text = '[') then
            Inc(depth)
          else if (ATokens[p].Text = ')') or (ATokens[p].Text = ']') then
          begin
            if depth > 0 then Dec(depth);
          end
          else if (depth = 0) and (ATokens[p].Text = ':') and (colonIdx < 0) then
            colonIdx := p
          else if (depth = 0) and (ATokens[p].Text = '=') and (colonIdx >= 0) then
          begin
            eqIdx := p;
            Break;
          end;
        end;
      end;
      if colonIdx < 0 then
      begin
        i := j + 1;
        Continue;
      end;
      if eqIdx >= 0 then
        tEnd := eqIdx - 1;
      typeText := JoinRecordTokens(ATokens, colonIdx + 1, tEnd);
      defText := '';
      if eqIdx >= 0 then
        defText := JoinRecordTokens(ATokens, eqIdx + 1, q);

      { Re-scan name identifiers before the colon (the loop above reused p). }
      names.Clear;
      p := segStart;
      if modifier <> '' then Inc(p);
      while p < colonIdx do
      begin
        if ATokens[p].Kind = tikIdent then
          names.Add(ATokens[p].Text);
        Inc(p);
      end;
      for p := 0 to names.Count - 1 do
      begin
        nm := names[p];
        d := TVarDecl.Create(AVarList);
        d.Name := ToPS(nm);
        d.TypeDecl := ToPS(typeText);
        d.OperationDecl := ToPS(modifier);
        d.InitValueDecl := ToPS(defText);
        if StartsWithText(LowerCase(Trim(typeText)), 'array of') then
          d.IsOpenArray := True;
        d.bPos := ATokens[segStart].StartPos + p;
        d.ePos := ATokens[q].EndPos;
        AVarList.AddVarDecl(d);
      end;
      i := j + 1;
    end;
  finally
    names.Free;
  end;
end;

procedure TZPSIntelliSense.EnsureRecordMembersParsed(ARec: TTypeRecordDecl);
var
  firstIdx, lastIdx, i, j, k, depth, nestedRec, typeStart, typeEnd: Integer;
  tk: TZPSIToken;
  aPos: Integer;
  cm: TClassMethod;
  v: TVarDecl;
  classFlag, isFunction: Boolean;
  names: TStringList;
  typeText: string;
begin
  if (ARec = nil) or (FRecordCache = nil) then Exit;
  for i := 0 to FRecordCache.Count - 1 do
    if FRecordCache[i] = Pointer(ARec) then Exit;
  FRecordCache.Add(Pointer(ARec));
  if (ARec.VarList.VarList.FList.Count > 0) or (ARec.Methods.Count > 0) then Exit;

  firstIdx := -1;
  lastIdx := -1;
  for i := 0 to High(FActiveTokens) do
  begin
    if (firstIdx < 0) and (FActiveTokens[i].StartPos >= ARec.bPos) then
      firstIdx := i;
    if FActiveTokens[i].StartPos > ARec.ePos then
    begin
      lastIdx := i - 1;
      Break;
    end;
  end;
  if lastIdx < 0 then lastIdx := High(FActiveTokens);
  if (firstIdx < 0) or (firstIdx > lastIdx) then Exit;

  { Locate the 'record' keyword inside the declaration span. }
  i := firstIdx;
  while (i <= lastIdx) and not ((FActiveTokens[i].Kind = tikIdent) and
    SameText(FActiveTokens[i].Text, 'record')) do
    Inc(i);
  if i >= lastIdx then Exit;
  Inc(i);

  names := TStringList.Create;
  names.CaseSensitive := False;
  try
    classFlag := False;
    while i <= lastIdx do
    begin
      tk := FActiveTokens[i];
      if tk.Kind = tikSymbol then
      begin
        Inc(i);
        Continue;
      end;
      if tk.Kind <> tikIdent then
      begin
        Inc(i);
        Continue;
      end;

      if SameText(tk.Text, 'private') or SameText(tk.Text, 'public') or
        SameText(tk.Text, 'protected') or SameText(tk.Text, 'published') or
        SameText(tk.Text, 'strict') or SameText(tk.Text, 'var') then
      begin
        Inc(i);
        Continue;
      end;

      if SameText(tk.Text, 'class') then
      begin
        if (i < lastIdx) and (FActiveTokens[i + 1].Kind = tikIdent) and
          (SameText(FActiveTokens[i + 1].Text, 'procedure') or
           SameText(FActiveTokens[i + 1].Text, 'function') or
           SameText(FActiveTokens[i + 1].Text, 'operator')) then
        begin
          classFlag := True;
          Inc(i);
          Continue;
        end;
        Inc(i);
        Continue;
      end;

      if SameText(tk.Text, 'procedure') or SameText(tk.Text, 'function') or
        SameText(tk.Text, 'constructor') or SameText(tk.Text, 'destructor') then
      begin
        isFunction := SameText(tk.Text, 'function');
        aPos := tk.StartPos;
        Inc(i);
        if (i > lastIdx) or (FActiveTokens[i].Kind <> tikIdent) then
        begin
          classFlag := False;
          Continue;
        end;
        cm := TClassMethod.Create(nil);
        cm.Name := ToPS(FActiveTokens[i].Text);
        cm.bPos := FActiveTokens[i].StartPos;
        cm.ePos := FActiveTokens[i].EndPos;
        if classFlag then Include(cm.ClassMethodTypes, cmtClass);
        if SameText(tk.Text, 'constructor') then
          Include(cm.ClassMethodTypes, cmdConstructor)
        else if SameText(tk.Text, 'destructor') then
          Include(cm.ClassMethodTypes, cmdDestroy);
        classFlag := False;
        Inc(i);

        { Parameter list }
        if (i <= lastIdx) and (FActiveTokens[i].Kind = tikSymbol) and
          (FActiveTokens[i].Text = '(') then
        begin
          depth := 1;
          j := i + 1;
          while (j <= lastIdx) and (depth > 0) do
          begin
            if FActiveTokens[j].Kind = tikSymbol then
            begin
              if FActiveTokens[j].Text = '(' then Inc(depth)
              else if FActiveTokens[j].Text = ')' then Dec(depth);
            end;
            if depth > 0 then Inc(j);
          end;
          ParseRecordParamTokens(FActiveTokens, i + 1, j - 1, cm.ParamList.VarList);
          i := j + 1;
        end;

        { Return type }
        if (i <= lastIdx) and (FActiveTokens[i].Kind = tikSymbol) and
          (FActiveTokens[i].Text = ':') then
        begin
          Inc(i);
          typeStart := i;
          depth := 0;
          while i <= lastIdx do
          begin
            if FActiveTokens[i].Kind = tikSymbol then
            begin
              if (FActiveTokens[i].Text = '<') or (FActiveTokens[i].Text = '[') or
                (FActiveTokens[i].Text = '(') then
                Inc(depth)
              else if (FActiveTokens[i].Text = '>') or (FActiveTokens[i].Text = ']') or
                (FActiveTokens[i].Text = ')') then
              begin
                if depth > 0 then Dec(depth);
              end
              else if (depth = 0) and (FActiveTokens[i].Text = ';') then
                Break;
            end;
            Inc(i);
          end;
          typeText := JoinRecordTokens(FActiveTokens, typeStart, i - 1);
          if isFunction and (typeText <> '') then
          begin
            v := TVarDecl.Create(nil);
            v.Name := ToPS('Result');
            v.TypeDecl := ToPS(typeText);
            v.bPos := aPos;
            v.ePos := aPos;
            cm.ReturnDecl := v;
          end;
        end;

        { Trailing directives ("static;", "overload;", ...) }
        while (i <= lastIdx) and (FActiveTokens[i].Kind = tikSymbol) and
          (FActiveTokens[i].Text = ';') do
        begin
          Inc(i);
          if (i <= lastIdx) and (FActiveTokens[i].Kind = tikIdent) and
            IsRecordDirectiveWord(FActiveTokens[i].Text) then
          begin
            if SameText(FActiveTokens[i].Text, 'static') then
              Include(cm.ClassMethodTypes, cmtStatic)
            else if SameText(FActiveTokens[i].Text, 'overload') then
              Include(cm.ClassMethodTypes, cmtOverload)
            else if SameText(FActiveTokens[i].Text, 'virtual') then
              Include(cm.ClassMethodTypes, cmtVirtual)
            else if SameText(FActiveTokens[i].Text, 'override') then
              Include(cm.ClassMethodTypes, cmtOverride)
            else if SameText(FActiveTokens[i].Text, 'abstract') then
              Include(cm.ClassMethodTypes, cmtAbstract);
            Inc(i);
            if not ((i <= lastIdx) and (FActiveTokens[i].Kind = tikSymbol) and
              (FActiveTokens[i].Text = ';')) then
              Break;
          end
          else
            Break;
        end;

        ARec.AddMethod(cm);
        Continue;
      end;

      if SameText(tk.Text, 'property') then
      begin
        Inc(i);
        if (i > lastIdx) or (FActiveTokens[i].Kind <> tikIdent) then Continue;
        aPos := FActiveTokens[i].StartPos;
        names.Clear;
        names.Add(FActiveTokens[i].Text);
        Inc(i);
        depth := 0;
        while (i <= lastIdx) do
        begin
          if FActiveTokens[i].Kind = tikSymbol then
          begin
            if FActiveTokens[i].Text = '[' then Inc(depth)
            else if FActiveTokens[i].Text = ']' then
            begin
              if depth > 0 then Dec(depth);
            end
            else if (depth = 0) and (FActiveTokens[i].Text = ':') then
            begin
              Inc(i);
              Break;
            end
            else if (depth = 0) and (FActiveTokens[i].Text = ';') then
              Break;
          end;
          Inc(i);
        end;
        typeStart := i;
        depth := 0;
        while i <= lastIdx do
        begin
          if FActiveTokens[i].Kind = tikSymbol then
          begin
            if (FActiveTokens[i].Text = '(') or (FActiveTokens[i].Text = '[') then Inc(depth)
            else if (FActiveTokens[i].Text = ')') or (FActiveTokens[i].Text = ']') then
            begin
              if depth > 0 then Dec(depth);
            end
            else if (depth = 0) and (FActiveTokens[i].Text = ';') then Break;
          end;
          Inc(i);
        end;
        typeText := JoinRecordTokens(FActiveTokens, typeStart, i - 1);
        v := TVarDecl.Create(ARec.VarList.VarList);
        v.Name := ToPS(names[0]);
        v.TypeDecl := ToPS(typeText);
        v.bPos := aPos;
        v.ePos := aPos;
        ARec.VarList.VarList.AddVarDecl(v);
        if (i <= lastIdx) and (FActiveTokens[i].Text = ';') then Inc(i);
        Continue;
      end;

      if SameText(tk.Text, 'end') then
      begin
        Inc(i);
        Exit;
      end;

      { Field declaration: Name1, Name2: Type; }
      aPos := tk.StartPos;
      names.Clear;
      j := i;
      while j <= lastIdx do
      begin
        if FActiveTokens[j].Kind <> tikIdent then Break;
        names.Add(FActiveTokens[j].Text);
        Inc(j);
        if (j <= lastIdx) and (FActiveTokens[j].Kind = tikSymbol) and
          (FActiveTokens[j].Text = ',') then
        begin
          Inc(j);
          Continue;
        end;
        Break;
      end;
      if (names.Count = 0) or (j > lastIdx) or
        not ((FActiveTokens[j].Kind = tikSymbol) and (FActiveTokens[j].Text = ':')) then
      begin
        { Unrecognized token: skip to the next statement boundary. }
        while (i <= lastIdx) and not ((FActiveTokens[i].Kind = tikIdent) and
          SameText(FActiveTokens[i].Text, 'end')) and
          not ((FActiveTokens[i].Kind = tikSymbol) and (FActiveTokens[i].Text = ';')) do
          Inc(i);
        if (i <= lastIdx) and (FActiveTokens[i].Kind = tikSymbol) and
          (FActiveTokens[i].Text = ';') then Inc(i);
        Continue;
      end;
      Inc(j);
      typeStart := j;
      depth := 0;
      nestedRec := 0;
      while j <= lastIdx do
      begin
        if FActiveTokens[j].Kind = tikIdent then
        begin
          if SameText(FActiveTokens[j].Text, 'record') then
            Inc(nestedRec)
          else if SameText(FActiveTokens[j].Text, 'end') then
          begin
            if nestedRec > 0 then Dec(nestedRec)
            else Break;
          end;
        end
        else if FActiveTokens[j].Kind = tikSymbol then
        begin
          if (FActiveTokens[j].Text = '(') or (FActiveTokens[j].Text = '[') then Inc(depth)
          else if (FActiveTokens[j].Text = ')') or (FActiveTokens[j].Text = ']') then
          begin
            if depth > 0 then Dec(depth);
          end
          else if (depth = 0) and (nestedRec = 0) and
            (FActiveTokens[j].Text = ';') then
            Break;
        end;
        Inc(j);
      end;
      typeEnd := j - 1;
      typeText := JoinRecordTokens(FActiveTokens, typeStart, typeEnd);
      for k := 0 to names.Count - 1 do
      begin
        v := TVarDecl.Create(ARec.VarList.VarList);
        v.Name := ToPS(names[k]);
        v.TypeDecl := ToPS(typeText);
        v.bPos := aPos + k;
        v.ePos := aPos + k;
        ARec.VarList.VarList.AddVarDecl(v);
      end;
      i := j;
      if (i <= lastIdx) and (FActiveTokens[i].Kind = tikSymbol) and
        (FActiveTokens[i].Text = ';') then Inc(i);
    end;
  finally
    names.Free;
  end;
end;

function TZPSIntelliSense.FindRecordField(ARec: TTypeRecordDecl;
  const AName: string): TVarDecl;
begin
  Result := nil;
  if ARec = nil then Exit;
  EnsureRecordMembersParsed(ARec);
  Result := ARec.VarList.VarList.Decl[ToPS(AName)];
end;

function TZPSIntelliSense.FindRecordMethod(ARec: TTypeRecordDecl;
  const AName: string): TClassMethod;
begin
  Result := nil;
  if ARec = nil then Exit;
  EnsureRecordMembersParsed(ARec);
  Result := ARec.FindMethod(ToPS(AName));
end;

function TZPSIntelliSense.FindMethodInUnits(
  const AName: string): TMethodDecl;
var
  i: Integer;
  u: TParsingEngine;
  cs: TCodeStruct;
begin
  Result := nil;
  if (FParser = nil) or (FParser.LoadedUnits = nil) then Exit;
  for i := 0 to FParser.LoadedUnits.Count - 1 do
  begin
    if not (FParser.LoadedUnits[i] is TParsingEngine) then Continue;
    u := TParsingEngine(FParser.LoadedUnits[i]);
    cs := u.CodeStruct;
    if cs = nil then Continue;
    if cs.Header <> nil then
      Result := cs.Header.MethodContainder.MethodList.GetDecl(ToPS(AName));
    if (Result = nil) and (cs.Imp <> nil) then
      Result := cs.Imp.MethodContainder.MethodList.GetDecl(ToPS(AName));
    if Result <> nil then Exit;
  end;
end;

function TZPSIntelliSense.FindGlobalMethod(
  const AName: string): TMethodDecl;
var
  cs: TCodeStruct;
begin
  Result := nil;
  if (FParser = nil) or (FParser.CodeStruct = nil) then Exit;
  cs := FParser.CodeStruct;
  if cs.Imp <> nil then
    Result := cs.Imp.MethodContainder.MethodList.GetDecl(ToPS(AName));
  if Result = nil then
    Result := FindMethodInUnits(AName);
  if (Result = nil) and (cs.Header <> nil) then
    Result := cs.Header.MethodContainder.MethodList.GetDecl(ToPS(AName));
end;

function TZPSIntelliSense.ScopeFindVar(const AScope: TZPSIScope;
  const AName: string; out ADecl: TVarDecl): Boolean;
var
  v: TVarDecl;
begin
  Result := False;
  ADecl := nil;
  v := nil;
  if (AScope.Kind = skGlobalMethod) and (AScope.Method <> nil) then
  begin
    v := AScope.Method.LocalVarList.VarList.Decl[ToPS(AName)];
    if v = nil then
      v := AScope.Method.ParamList.VarList.Decl[ToPS(AName)];
  end
  else if (AScope.Kind in [skClassMethod, skRecordMethod, skMain]) and
    (AScope.ClassMethod <> nil) then
  begin
    v := AScope.ClassMethod.LocalVarList.VarList.Decl[ToPS(AName)];
    if v = nil then
      v := AScope.ClassMethod.ImplParamList.VarList.Decl[ToPS(AName)];
    if v = nil then
      v := AScope.ClassMethod.ParamList.VarList.Decl[ToPS(AName)];
  end;
  { main block uses TMethodDecl under skMain }
  if (v = nil) and (AScope.Kind = skMain) and (AScope.Method <> nil) then
  begin
    v := AScope.Method.LocalVarList.VarList.Decl[ToPS(AName)];
    if v = nil then
      v := AScope.Method.ParamList.VarList.Decl[ToPS(AName)];
  end;
  if v <> nil then
  begin
    ADecl := v;
    Result := True;
  end;
end;

function TZPSIntelliSense.ResolveRoutineScope(
  const AName: string): TZPSIScope;
var
  dotPos, i, guard: Integer;
  qual, mname: string;
  t: TTypeDecl;
  cls: TTypeClassDecl;
  rec: TTypeRecordDecl;
  m: TClassMember;
  cm: TClassMethod;
  md: TMethodDecl;
  cs: TCodeStruct;
  cur: TTypeClassDecl;
begin
  Result.Kind := skNone;
  Result.Name := '';
  Result.Qualifier := '';
  Result.Method := nil;
  Result.ClassMethod := nil;
  Result.OwnerClass := nil;
  Result.OwnerRecord := nil;
  if (FParser = nil) or (FParser.CodeStruct = nil) then Exit;
  cs := FParser.CodeStruct;

  if SameText(AName, '$main') then
  begin
    md := nil;
    if cs.Imp <> nil then
      md := cs.Imp.MethodContainder.MethodList.GetDecl(ToPS(AName));
    if md <> nil then
    begin
      Result.Kind := skMain;
      Result.Method := md;
      Result.Name := AName;
    end;
    Exit;
  end;

  dotPos := 0;
  for i := 1 to Length(AName) do
    if AName[i] = '.' then dotPos := i;
  if dotPos > 1 then
  begin
    qual := Copy(AName, 1, dotPos - 1);
    mname := Copy(AName, dotPos + 1, MaxInt);
    t := ResolveTypeRaw(qual);
    if t is TTypeClassDecl then
    begin
      cls := TTypeClassDecl(t);
      cm := nil;
      cur := cls;
      guard := 0;
      while (cur <> nil) and (guard < 64) and (cm = nil) do
      begin
        for i := 0 to cur.Overloads.Count - 1 do
        begin
          m := TClassMember(cur.Overloads[i]);
          if (m is TClassMethod) and SameText(m.Name.Text, mname) and
            TClassMethod(m).Implemented then
          begin
            cm := TClassMethod(m);
            Break;
          end;
        end;
        cur := ResolveBaseClass(cur);
        Inc(guard);
      end;
      if cm <> nil then
      begin
        Result.Kind := skClassMethod;
        Result.ClassMethod := cm;
        Result.OwnerClass := cls;
        Result.Name := mname;
        Result.Qualifier := cls.Name.Text;
        Exit;
      end;
    end
    else if t is TTypeRecordDecl then
    begin
      rec := TTypeRecordDecl(t);
      cm := rec.FindMethod(ToPS(mname));
      if cm <> nil then
      begin
        Result.Kind := skRecordMethod;
        Result.ClassMethod := cm;
        Result.OwnerRecord := rec;
        Result.Name := mname;
        Result.Qualifier := rec.Name.Text;
        Exit;
      end;
    end;
  end
  else
  begin
    md := nil;
    if cs.Imp <> nil then
      md := cs.Imp.MethodContainder.MethodList.GetDecl(ToPS(AName));
    if md = nil then
      md := FindMethodInUnits(AName);
    if (md = nil) and (cs.Header <> nil) then
      md := cs.Header.MethodContainder.MethodList.GetDecl(ToPS(AName));
    if md <> nil then
    begin
      Result.Kind := skGlobalMethod;
      Result.Method := md;
      Result.Name := AName;
    end;
  end;
end;

function TZPSIntelliSense.FindCurrentScope(APos: Integer): TZPSIScope;
var
  i, blockDepth, parenDepth, pendCount, j: Integer;
  inImpl: Boolean;
  pending: array of string;
  activeName, kw, nm: string;
  tk: TZPSIToken;

  procedure PushPending(const S: string);
  begin
    if pendCount >= Length(pending) then
      SetLength(pending, pendCount * 2 + 8);
    pending[pendCount] := S;
    Inc(pendCount);
  end;

  function PopPending: string;
  begin
    if pendCount > 0 then
    begin
      Dec(pendCount);
      Result := pending[pendCount];
    end
    else
      Result := '';
  end;

begin
  Result.Kind := skNone;
  Result.Name := '';
  Result.Qualifier := '';
  Result.Method := nil;
  Result.ClassMethod := nil;
  Result.OwnerClass := nil;
  Result.OwnerRecord := nil;
  if not FAnalyzed then Analyze;
  if FParser = nil then Exit;

  SetLength(pending, 0);
  pendCount := 0;
  activeName := '';
  blockDepth := 0;
  parenDepth := 0;
  inImpl := False;

  for i := 0 to High(FTokens) do
  begin
    if FTokens[i].StartPos >= APos then Break;
    tk := FTokens[i];
    if tk.Kind = tikSymbol then
    begin
      if tk.Text = '(' then Inc(parenDepth)
      else if tk.Text = ')' then
      begin
        if parenDepth > 0 then Dec(parenDepth);
      end;
      Continue;
    end;
    if tk.Kind <> tikIdent then Continue;
    kw := tk.Text;

    if SameText(kw, 'interface') and
      (blockDepth = 0) and (parenDepth = 0) then
      inImpl := False
    else if SameText(kw, 'program') and
      (blockDepth = 0) and (parenDepth = 0) then
      inImpl := True
    else if SameText(kw, 'implementation') and (blockDepth = 0) and (parenDepth = 0) then
      inImpl := True
    else if SameText(kw, 'begin') then
    begin
      Inc(blockDepth);
      if (blockDepth = 1) and inImpl and (activeName = '') then
      begin
        nm := PopPending;
        if nm <> '' then activeName := nm
        else activeName := '$main';
      end;
    end
    else if SameText(kw, 'case') or SameText(kw, 'try') or
      SameText(kw, 'asm') or SameText(kw, 'record') then
      Inc(blockDepth)
    else if SameText(kw, 'class') and IsClassBlockOpen(FTokens, i) then
      Inc(blockDepth)
    else if SameText(kw, 'end') then
    begin
      if blockDepth > 0 then Dec(blockDepth);
      if blockDepth = 0 then
        activeName := '';
    end
    else if inImpl and (blockDepth = 0) and (parenDepth = 0) and
      (SameText(kw, 'procedure') or SameText(kw, 'function') or
       SameText(kw, 'constructor') or SameText(kw, 'destructor')) then
    begin
      nm := '';
      j := i + 1;
      if (j <= High(FTokens)) and (FTokens[j].Kind = tikIdent) then
      begin
        nm := FTokens[j].Text;
        { skip type/procedural keywords like "procedure of object" }
        if SameText(nm, 'of') or SameText(nm, 'is') or SameText(nm, 'as') or
          SameText(nm, 'reference') or SameText(nm, 'is') then
          nm := ''
        else
        begin
          Inc(j);
          while (j + 1 <= High(FTokens)) and TokenIsSymbol(FTokens, j, '.') and
            (FTokens[j + 1].Kind = tikIdent) do
          begin
            nm := nm + '.' + FTokens[j + 1].Text;
            Inc(j, 2);
          end;
        end;
      end;
      if nm <> '' then PushPending(nm);
    end;
  end;

  if activeName = '' then Exit;
  Result := ResolveRoutineScope(activeName);
end;

function TZPSIntelliSense.ResolveSimpleName(const AName: string;
  out AType: TTypeDecl; out AIsTypeRef: Boolean; out AErr: string): Boolean;
var
  v: TVarDecl;
  m: TClassMember;
  dt: TTypeClassDecl;
  t: TTypeDecl;
begin
  AType := nil;
  AIsTypeRef := False;
  AErr := '';

  if SameText(AName, 'Self') then
  begin
    if FScope.OwnerClass <> nil then
    begin
      AType := FScope.OwnerClass;
      AIsTypeRef := ScopeIsClassContext(FScope);
      Result := True;
      Exit;
    end;
    if FScope.OwnerRecord <> nil then
    begin
      AType := FScope.OwnerRecord;
      AIsTypeRef := False;
      Result := True;
      Exit;
    end;
    AErr := 'Self is only available inside a method';
    Result := False;
    Exit;
  end;

  if SameText(AName, 'Result') then
  begin
    v := nil;
    if FScope.Kind = skGlobalMethod then
      v := FScope.Method.ReturnDecl
    else if FScope.Kind = skMain then
      v := FScope.Method.ReturnDecl
    else if FScope.ClassMethod <> nil then
      v := FScope.ClassMethod.ReturnDecl;
    if v <> nil then
    begin
      AType := ResolveVarType(v);
      AIsTypeRef := False;
      if AType <> nil then
      begin
        Result := True;
        Exit;
      end;
      AErr := 'cannot resolve Result type';
      Result := False;
      Exit;
    end;
  end;

  if ScopeFindVar(FScope, AName, v) then
  begin
    AType := ResolveVarType(v);
    AIsTypeRef := False;
    if AType <> nil then
    begin
      Result := True;
      Exit;
    end;
    AErr := 'cannot resolve type of "' + AName + '"';
    Result := False;
    Exit;
  end;

  if FScope.OwnerClass <> nil then
  begin
    if FindClassMember(FScope.OwnerClass, AName,
      ScopeIsClassContext(FScope), m, dt) or
      FindClassMember(FScope.OwnerClass, AName, False, m, dt) then
    begin
      if (m is TClassMemberField) or (m is TClassMemberProperty) then
      begin
        AType := ResolveMemberValueType(m);
        AIsTypeRef := False;
        if AType <> nil then
        begin
          Result := True;
          Exit;
        end;
      end;
    end;
  end;

  if FScope.OwnerRecord <> nil then
  begin
    v := FindRecordField(FScope.OwnerRecord, AName);
    if v <> nil then
    begin
      AType := ResolveVarType(v);
      AIsTypeRef := False;
      if AType <> nil then
      begin
        Result := True;
        Exit;
      end;
    end;
  end;

  v := FindGlobalVar(AName);
  if v <> nil then
  begin
    AType := ResolveVarType(v);
    AIsTypeRef := False;
    if AType <> nil then
    begin
      Result := True;
      Exit;
    end;
  end;

  t := ResolveTypeName(AName);
  if t <> nil then
  begin
    AType := t;
    AIsTypeRef := True;
    Result := True;
    Exit;
  end;

  AErr := 'cannot resolve receiver "' + AName + '"';
  Result := False;
end;

function TZPSIntelliSense.ResolveChain(const ASteps: TZPSIChainStepArray;
  out AType: TTypeDecl; out AIsTypeRef: Boolean;
  out AErr: string): Boolean;
var
  i: Integer;
  vType: TTypeDecl;
  m: TClassMember;
  dt: TTypeClassDecl;
  rf: TVarDecl;
  rm: TClassMethod;
  rec: TTypeRecordDecl;
begin
  AType := nil;
  AIsTypeRef := False;
  AErr := '';
  if Length(ASteps) = 0 then
  begin
    AErr := 'empty receiver expression';
    Result := False;
    Exit;
  end;
  if not ResolveSimpleName(ASteps[0].Name, AType, AIsTypeRef, AErr) then
  begin
    Result := False;
    Exit;
  end;

  for i := 1 to High(ASteps) do
  begin
    AType := NormalizeAlias(AType);
    if AType = nil then
    begin
      AErr := 'receiver type is unknown before "' + ASteps[i].Name + '"';
      Result := False;
      Exit;
    end;
    if AType is TTypeClassDecl then
    begin
      if not FindClassMember(TTypeClassDecl(AType), ASteps[i].Name,
        AIsTypeRef, m, dt) then
      begin
        if (not AIsTypeRef) and
          FindClassMember(TTypeClassDecl(AType), ASteps[i].Name, True, m, dt) then
        begin
          { fallback: class member accessed through an instance variable }
        end
        else
        begin
          AErr := 'member "' + ASteps[i].Name + '" not found in ' +
            AType.Name.Text;
          Result := False;
          Exit;
        end;
      end;
      vType := ResolveMemberValueType(m);
      if vType = nil then
      begin
        AErr := 'member "' + ASteps[i].Name + '" has no resolvable type';
        Result := False;
        Exit;
      end;
      AType := vType;
      AIsTypeRef := False;
    end
    else if AType is TTypeRecordDecl then
    begin
      rec := TTypeRecordDecl(AType);
      vType := nil;
      if not AIsTypeRef then
      begin
        rf := FindRecordField(rec, ASteps[i].Name);
        if rf <> nil then
          vType := ResolveVarType(rf);
      end;
      if vType = nil then
      begin
        rm := FindRecordMethod(rec, ASteps[i].Name);
        if rm <> nil then
        begin
          if rm.ReturnDecl <> nil then
          begin
            vType := NormalizeAlias(rm.ReturnDecl.ValueType);
            if vType = nil then
              vType := ResolveTypeRaw(rm.ReturnDecl.TypeDecl.Text);
          end;
        end;
      end;
      if vType = nil then
      begin
        AErr := 'member "' + ASteps[i].Name + '" not found in record ' +
          AType.Name.Text;
        Result := False;
        Exit;
      end;
      AType := vType;
      AIsTypeRef := False;
    end
    else
    begin
      AErr := 'type "' + AType.Name.Text + '" has no members';
      Result := False;
      Exit;
    end;
  end;
  Result := True;
end;

procedure TZPSIntelliSense.AddClassMemberInfo(AList: TZPSMemberList;
  AMember: TClassMember; const ADeclaringTypeName: string;
  AIsInherited: Boolean);
var
  info: TZPSMemberInfo;
  m: TClassMethod;
  params: TVarDeclList;
begin
  if AMember = nil then Exit;
  info := TZPSMemberInfo.Create;
  info.Name := AMember.Name.Text;
  info.Kind := MemberKindOf(AMember);
  info.Visibility := AMember.Visibility;
  info.DeclaringType := ADeclaringTypeName;
  info.IsInherited := AIsInherited;
  info.IsClassMember := False;
  info.IsStatic := False;
  info.IsOverload := False;
  info.TypeName := '';
  info.ReturnType := '';
  info.Signature := '';
  info.ParameterCount := 0;
  info.Line := 0;
  if AMember.bPos > 0 then
    info.Line := PosToLine(FSource, AMember.bPos);

  if AMember is TClassMemberField then
  begin
    info.TypeName := Trim(TClassMemberField(AMember).TypeDecl.Text);
    info.Signature := AMember.Name.Text + ': ' + info.TypeName;
    info.IsClassMember := TClassMemberField(AMember).IsClassVar;
  end
  else if AMember is TClassMemberProperty then
  begin
    info.TypeName := Trim(TClassMemberProperty(AMember).TypeDecl.Text);
    info.IsClassMember := TClassMemberProperty(AMember).IsClassProperty;
    if info.IsClassMember then
      info.Signature := 'class property ' + AMember.Name.Text + ': ' + info.TypeName
    else
      info.Signature := 'property ' + AMember.Name.Text + ': ' + info.TypeName;
  end
  else if AMember is TClassMethod then
  begin
    m := TClassMethod(AMember);
    if m.ReturnDecl <> nil then
      info.ReturnType := Trim(m.ReturnDecl.TypeDecl.Text);
    info.TypeName := info.ReturnType;
    params := ClassMethodParams(m);
    if params <> nil then
      info.ParameterCount := params.FList.Count;
    info.IsClassMember := (cmdConstructor in m.ClassMethodTypes) or
      (cmtClass in m.ClassMethodTypes) or (cmtStatic in m.ClassMethodTypes);
    info.IsStatic := cmtStatic in m.ClassMethodTypes;
    info.Signature := BuildClassMethodSignature(m);
  end;
  AList.Add(info);
end;

procedure TZPSIntelliSense.CollectClassMembers(AClass: TTypeClassDecl;
  AStaticContext: Boolean; AList: TZPSMemberList);
var
  cur: TTypeClassDecl;
  guard, i, k, sameNameCount: Integer;
  m: TClassMember;
  blocked, levelNames: TStringList;
begin
  blocked := TStringList.Create;
  blocked.CaseSensitive := False;
  levelNames := TStringList.Create;
  levelNames.CaseSensitive := False;
  try
    cur := AClass;
    guard := 0;
    while (cur <> nil) and (guard < 64) do
    begin
      levelNames.Clear;
      for i := 0 to cur.Overloads.Count - 1 do
      begin
        m := TClassMember(cur.Overloads[i]);
        if m = nil then Continue;
        if not MemberMatchesStaticContext(m, AStaticContext) then Continue;
        if blocked.IndexOf(m.Name.Text) >= 0 then Continue;
        AddClassMemberInfo(AList, m, cur.Name.Text, cur <> AClass);
        { Mark overloads within the same declaring class. }
        sameNameCount := 0;
        for k := 0 to cur.Overloads.Count - 1 do
          if (TClassMember(cur.Overloads[k]) <> nil) and
            SameText(TClassMember(cur.Overloads[k]).Name.Text, m.Name.Text) then
            Inc(sameNameCount);
        if AList.Count > 0 then
          AList[AList.Count - 1].IsOverload := sameNameCount > 1;
        if levelNames.IndexOf(m.Name.Text) < 0 then
          levelNames.Add(m.Name.Text);
      end;
      for i := 0 to levelNames.Count - 1 do
        blocked.Add(levelNames[i]);
      cur := ResolveBaseClass(cur);
      Inc(guard);
    end;
  finally
    blocked.Free;
    levelNames.Free;
  end;
end;

procedure TZPSIntelliSense.CollectRecordMembers(ARec: TTypeRecordDecl;
  AIsTypeRef: Boolean; AList: TZPSMemberList);
var
  names: TStringList;
  i: Integer;
  v: TVarDecl;
  cm: TClassMethod;
  info: TZPSMemberInfo;
  isClassLevel: Boolean;
begin
  if ARec = nil then Exit;
  EnsureRecordMembersParsed(ARec);
  if not AIsTypeRef then
  begin
    names := TStringList.Create;
    names.CaseSensitive := False;
    try
      GetOrderedVarNames(ARec.VarList.VarList, names);
      for i := 0 to names.Count - 1 do
      begin
        v := ARec.VarList.VarList.Decl[ToPS(names[i])];
        if v = nil then Continue;
        info := TZPSMemberInfo.Create;
        info.Name := v.Name.Text;
        info.Kind := zmkField;
        info.TypeName := Trim(v.TypeDecl.Text);
        info.ReturnType := '';
        info.Signature := v.Name.Text + ': ' + info.TypeName;
        info.DeclaringType := ARec.Name.Text;
        info.Visibility := cmvPublic;
        info.IsClassMember := False;
        info.IsStatic := False;
        info.IsInherited := False;
        info.IsOverload := False;
        info.ParameterCount := 0;
        if v.bPos > 0 then info.Line := PosToLine(FSource, v.bPos)
        else info.Line := 0;
        AList.Add(info);
      end;
    finally
      names.Free;
    end;
  end;

  names := TStringList.Create;
  names.CaseSensitive := False;
  try
    ARec.Methods.GetNameList(names);
    for i := 0 to names.Count - 1 do
    begin
      cm := TClassMethod(ARec.Methods[names[i]]);
      if cm = nil then Continue;
      isClassLevel := (cmdConstructor in cm.ClassMethodTypes) or
        (cmtClass in cm.ClassMethodTypes) or (cmtStatic in cm.ClassMethodTypes);
      if AIsTypeRef <> isClassLevel then Continue;
      AddClassMemberInfo(AList, cm, ARec.Name.Text, False);
    end;
  finally
    names.Free;
  end;
end;

procedure TZPSIntelliSense.CollectMembersForType(AType: TTypeDecl;
  AIsTypeRef: Boolean; out AContext: TZPSCompletionContext;
  AList: TZPSMemberList);
var
  t: TTypeDecl;
begin
  AContext := zccNone;
  t := NormalizeAlias(AType);
  if t = nil then
  begin
    AContext := zccUnknown;
    Exit;
  end;
  if t is TTypeClassDecl then
  begin
    if AIsTypeRef then AContext := zccClass else AContext := zccInstance;
    CollectClassMembers(TTypeClassDecl(t), AContext = zccClass, AList);
  end
  else if t is TTypeRecordDecl then
  begin
    if AIsTypeRef then AContext := zccRecordType else AContext := zccRecord;
    CollectRecordMembers(TTypeRecordDecl(t), AIsTypeRef, AList);
  end
  else
    AContext := zccUnknown;
end;

function TZPSIntelliSense.GetMemberCompletionAtPos(
  APos: Integer): TZPSMemberCompletion;
var
  q, p, i, dotTokIdx, startIdx: Integer;
  steps: TZPSIChainStepArray;
  expr, err: string;
  recvType: TTypeDecl;
  isTypeRef: Boolean;
  ctx: TZPSCompletionContext;
begin
  Result := TZPSMemberCompletion.Create;
  Analyze;
  if APos < 1 then APos := 1;
  if APos > Length(FSource) + 1 then APos := Length(FSource) + 1;
  Result.CaretOffset := APos;
  if FParser = nil then
  begin
    Result.Diagnostic := 'parser unavailable';
    Exit;
  end;
  if CaretInStringOrComment(FSource, APos) then
  begin
    Result.Diagnostic := 'caret is inside a string or comment';
    Exit;
  end;

  p := APos - 1;
  while (p >= 1) and IsIdentCharCh(FSource[p]) do Dec(p);
  Result.PrefixStartOffset := p + 1;
  Result.Prefix := Copy(FSource, p + 1, APos - p - 1);

  q := p;
  while (q >= 1) and (FSource[q] in [' ', #9]) do Dec(q);
  if (q < 1) or (FSource[q] <> '.') then
  begin
    Result.Diagnostic := 'no member access dot before caret';
    Exit;
  end;
  if (q > 1) and (FSource[q - 1] = '.') then
  begin
    Result.Diagnostic := 'range operator is not a member access';
    Exit;
  end;
  if (q > 1) and not (IsIdentCharCh(FSource[q - 1]) or
    (FSource[q - 1] in [')', ']'])) then
  begin
    Result.Diagnostic := 'not a member access dot';
    Exit;
  end;
  Result.DotOffset := q;

  dotTokIdx := -1;
  for i := 0 to High(FTokens) do
    if (FTokens[i].Kind = tikSymbol) and (FTokens[i].Text = '.') and
      (FTokens[i].StartPos = q) then
    begin
      dotTokIdx := i;
      Break;
    end;
  if dotTokIdx <= 0 then
  begin
    Result.Diagnostic := 'cannot locate receiver token';
    Exit;
  end;
  if not ExtractReceiverChain(FTokens, dotTokIdx - 1, startIdx, steps) then
  begin
    Result.Diagnostic := 'cannot parse receiver expression';
    Exit;
  end;
  expr := Copy(FSource, FTokens[startIdx].StartPos,
    FTokens[dotTokIdx - 1].EndPos - FTokens[startIdx].StartPos + 1);
  Result.ReceiverExpr := expr;

  FScope := FindCurrentScope(q);
  if not ResolveChain(steps, recvType, isTypeRef, err) then
  begin
    Result.Diagnostic := err;
    Exit;
  end;
  if recvType <> nil then
    Result.ReceiverType := recvType.Name.Text;
  CollectMembersForType(recvType, isTypeRef, ctx, Result.Members);
  Result.Context := ctx;
  if ctx = zccUnknown then
    Result.Diagnostic := 'receiver type "' + Result.ReceiverType +
      '" is not a class or record';
end;

procedure TZPSIntelliSense.AddClassMethodSignature(AList: TZPSSignatureList;
  AM: TClassMethod; const ADeclaringTypeName: string);
var
  sig: TZPSSignatureInfo;
  txt: string;
begin
  if AM = nil then Exit;
  txt := BuildClassMethodSignature(AM);
  if AList.IndexOfSignatureText(txt) >= 0 then Exit;
  sig := TZPSSignatureInfo.Create;
  sig.Name := AM.Name.Text;
  if ADeclaringTypeName <> '' then
    sig.QualifiedName := ADeclaringTypeName + '.' + AM.Name.Text
  else
    sig.QualifiedName := AM.Name.Text;
  sig.DeclaringType := ADeclaringTypeName;
  sig.Kind := MemberKindOf(AM);
  sig.IsClassMethod := (cmdConstructor in AM.ClassMethodTypes) or
    (cmtClass in AM.ClassMethodTypes) or (cmtStatic in AM.ClassMethodTypes);
  sig.IsConstructor := cmdConstructor in AM.ClassMethodTypes;
  sig.ReturnType := '';
  if AM.ReturnDecl <> nil then
    sig.ReturnType := Trim(AM.ReturnDecl.TypeDecl.Text);
  sig.SignatureText := txt;
  AddParamInfosFromVarList(sig.Params, ClassMethodParams(AM));
  if AM.bPos > 0 then
    sig.Line := PosToLine(FSource, AM.bPos)
  else
    sig.Line := 0;
  AList.Add(sig);
end;

procedure TZPSIntelliSense.AddGlobalMethodSignature(AList: TZPSSignatureList;
  AM: TMethodDecl; const AQualifiedPrefix: string);
var
  sig: TZPSSignatureInfo;
  txt: string;
begin
  if AM = nil then Exit;
  txt := BuildGlobalMethodSignature(AM);
  if AList.IndexOfSignatureText(txt) >= 0 then Exit;
  sig := TZPSSignatureInfo.Create;
  sig.Name := AM.Name.Text;
  if AQualifiedPrefix <> '' then
    sig.QualifiedName := AQualifiedPrefix + '.' + AM.Name.Text
  else
    sig.QualifiedName := AM.Name.Text;
  sig.Kind := zmkMethod;
  sig.IsClassMethod := False;
  sig.IsConstructor := False;
  sig.ReturnType := '';
  if AM.ReturnDecl <> nil then
    sig.ReturnType := Trim(AM.ReturnDecl.TypeDecl.Text);
  sig.SignatureText := txt;
  AddParamInfosFromVarList(sig.Params, AM.ParamList.VarList);
  sig.Line := 0;
  AList.Add(sig);
end;

procedure TZPSIntelliSense.AddHostFunctionSignature(AList: TZPSSignatureList;
  AInfo: TZPSHostMethodInfo);
var
  sig: TZPSSignatureInfo;
  i, pc: Integer;
  p: TZPSSignatureParamInfo;
  ret, spec, txt: string;
begin
  if AInfo = nil then Exit;
  pc := AInfo.ParamCount;
  spec := '';
  for i := 0 to pc - 1 do
  begin
    if i < Length(AInfo.ParamNames) then
      p := nil
    else
      p := nil;
    if spec <> '' then spec := spec + '; ';
    if (i < Length(AInfo.ParamNames)) and (AInfo.ParamNames[i] <> '') then
      spec := spec + AInfo.ParamNames[i]
    else
      spec := spec + 'A' + IntToStr(i);
    spec := spec + ': ' + NativeKindTypeName(AInfo.ParamKinds[i]);
  end;
  ret := NativeKindTypeName(AInfo.ReturnKind);
  if ret <> '' then
    txt := 'function ' + AInfo.Name + '(' + spec + '): ' + ret
  else
    txt := 'procedure ' + AInfo.Name + '(' + spec + ')';
  if AList.IndexOfSignatureText(txt) >= 0 then Exit;
  sig := TZPSSignatureInfo.Create;
  sig.Name := AInfo.Name;
  sig.QualifiedName := AInfo.Name;
  sig.DeclaringType := 'Host';
  sig.Kind := zmkMethod;
  sig.IsClassMethod := AInfo.IsClassMethod;
  sig.IsConstructor := AInfo.IsConstructor;
  sig.ReturnType := ret;
  sig.SignatureText := txt;
  for i := 0 to pc - 1 do
  begin
    p := TZPSSignatureParamInfo.Create;
    if (i < Length(AInfo.ParamNames)) and (AInfo.ParamNames[i] <> '') then
      p.Name := AInfo.ParamNames[i]
    else
      p.Name := 'A' + IntToStr(i);
    p.TypeName := NativeKindTypeName(AInfo.ParamKinds[i]);
    sig.Params.Add(p);
  end;
  AList.Add(sig);
end;

procedure TZPSIntelliSense.AddBuiltinSignatures(const AName: string;
  AList: TZPSSignatureList);
begin
  if AList.Count > 0 then Exit;
  if SameText(AName, 'WriteLn') then
    AddBuiltinSignature(AList, AName, 'const AValues: array of Variant', '')
  else if SameText(AName, 'Write') then
    AddBuiltinSignature(AList, AName, 'const AValues: array of Variant', '')
  else if SameText(AName, 'Length') then
    AddBuiltinSignature(AList, AName, 'const AValue: Variant', 'Integer')
  else if SameText(AName, 'IntToStr') then
    AddBuiltinSignature(AList, AName, 'Value: Int64', 'string')
  else if SameText(AName, 'StrToInt') then
    AddBuiltinSignature(AList, AName, 'const S: string', 'Integer')
  else if SameText(AName, 'StrToIntDef') then
    AddBuiltinSignature(AList, AName, 'const S: string; Default: Integer', 'Integer')
  else if SameText(AName, 'IntToHex') then
    AddBuiltinSignature(AList, AName, 'Value: Int64; Digits: Integer', 'string')
  else if SameText(AName, 'StrToFloat') then
    AddBuiltinSignature(AList, AName, 'const S: string', 'Double')
  else if SameText(AName, 'StrToFloatDef') then
    AddBuiltinSignature(AList, AName, 'const S: string; Default: Double', 'Double')
  else if SameText(AName, 'FloatToStr') then
    AddBuiltinSignature(AList, AName, 'Value: Double', 'string')
  else if SameText(AName, 'FormatFloat') then
    AddBuiltinSignature(AList, AName, 'const Format: string; Value: Double', 'string')
  else if SameText(AName, 'FormatDateTime') then
    AddBuiltinSignature(AList, AName, 'const Format: string; DateTime: Double', 'string')
  else if SameText(AName, 'UpperCase') or SameText(AName, 'LowerCase') or
    SameText(AName, 'Trim') or SameText(AName, 'TrimLeft') or
    SameText(AName, 'TrimRight') or SameText(AName, 'QuotedStr') or
    SameText(AName, 'ReverseString') then
    AddBuiltinSignature(AList, AName, 'const S: string', 'string')
  else if SameText(AName, 'Copy') then
    AddBuiltinSignature(AList, AName, 'const S: string; Index: Integer; Count: Integer', 'string')
  else if SameText(AName, 'Pos') then
    AddBuiltinSignature(AList, AName, 'const SubStr: string; const S: string', 'Integer')
  else if SameText(AName, 'LeftStr') then
    AddBuiltinSignature(AList, AName, 'const S: string; Count: Integer', 'string')
  else if SameText(AName, 'RightStr') then
    AddBuiltinSignature(AList, AName, 'const S: string; Count: Integer', 'string')
  else if SameText(AName, 'MidStr') then
    AddBuiltinSignature(AList, AName, 'const S: string; Start: Integer; Count: Integer', 'string')
  else if SameText(AName, 'StringOfChar') then
    AddBuiltinSignature(AList, AName, 'Ch: Char; Count: Integer', 'string')
  else if SameText(AName, 'StringReplace') then
    AddBuiltinSignature(AList, AName, 'const S: string; const OldPattern: string; const NewPattern: string; ReplaceAll: Boolean = True', 'string')
  else if SameText(AName, 'ReplaceStr') then
    AddBuiltinSignature(AList, AName, 'const S: string; const OldPattern: string; const NewPattern: string', 'string')
  else if SameText(AName, 'StartsWith') or SameText(AName, 'EndsWith') or
    SameText(AName, 'ContainsStr') or SameText(AName, 'Contains') then
    AddBuiltinSignature(AList, AName, 'const S: string; const SubStr: string', 'Boolean')
  else if SameText(AName, 'SameText') then
    AddBuiltinSignature(AList, AName, 'const S1: string; const S2: string', 'Boolean')
  else if SameText(AName, 'CompareText') then
    AddBuiltinSignature(AList, AName, 'const S1: string; const S2: string', 'Integer')
  else if SameText(AName, 'Assigned') then
    AddBuiltinSignature(AList, AName, 'const Value: Variant', 'Boolean')
  else if SameText(AName, 'Ord') then
    AddBuiltinSignature(AList, AName, 'const Value: Variant', 'Integer')
  else if SameText(AName, 'Chr') then
    AddBuiltinSignature(AList, AName, 'Code: Integer', 'string')
  else if SameText(AName, 'Min') or SameText(AName, 'Max') then
    AddBuiltinSignature(AList, AName, 'A: Double; B: Double', 'Double')
  else if SameText(AName, 'Abs') or SameText(AName, 'Sqr') or
    SameText(AName, 'Sqrt') or SameText(AName, 'Sin') or
    SameText(AName, 'Cos') or SameText(AName, 'Tan') or
    SameText(AName, 'ArcSin') or SameText(AName, 'ArcCos') or
    SameText(AName, 'ArcTan') or SameText(AName, 'Exp') or
    SameText(AName, 'Ln') or SameText(AName, 'Frac') or
    SameText(AName, 'Int') then
    AddBuiltinSignature(AList, AName, 'Value: Double', 'Double')
  else if SameText(AName, 'Floor') or SameText(AName, 'Ceil') or
    SameText(AName, 'Round') or SameText(AName, 'Trunc') then
    AddBuiltinSignature(AList, AName, 'Value: Double', 'Int64')
  else if SameText(AName, 'Power') or SameText(AName, 'Pow') then
    AddBuiltinSignature(AList, AName, 'Base: Double; Exponent: Double', 'Double')
  else if SameText(AName, 'IntPower') then
    AddBuiltinSignature(AList, AName, 'Base: Double; Exponent: Integer', 'Double')
  else if SameText(AName, 'DegToRad') or SameText(AName, 'RadToDeg') then
    AddBuiltinSignature(AList, AName, 'Value: Double', 'Double')
  else if SameText(AName, 'Random') then
    AddBuiltinSignature(AList, AName, 'Max: Integer = 0', 'Integer')
  else if SameText(AName, 'Randomize') or SameText(AName, 'Sleep') then
  begin
    if SameText(AName, 'Sleep') then
      AddBuiltinSignature(AList, AName, 'MS: Integer', '')
    else
      AddBuiltinSignature(AList, AName, '', '');
  end
  else if SameText(AName, 'Now') or SameText(AName, 'Date') or SameText(AName, 'Time') then
    AddBuiltinSignature(AList, AName, '', 'string')
  else if SameText(AName, 'ThreadID') then
    AddBuiltinSignature(AList, AName, '', 'Integer')
  else if SameText(AName, 'High') or SameText(AName, 'Low') or
    SameText(AName, 'GetArrayLength') then
    AddBuiltinSignature(AList, AName, 'const Value: Variant', 'Integer')
  else if SameText(AName, 'MakeException') then
    AddBuiltinSignature(AList, AName, 'const Msg: string', 'TObject');
end;

procedure TZPSIntelliSense.CollectClassMethodSignatures(
  AClass: TTypeClassDecl; AStaticContext: Boolean; const AName: string;
  AList: TZPSSignatureList);
var
  cur: TTypeClassDecl;
  guard, i: Integer;
  m: TClassMember;
begin
  cur := AClass;
  guard := 0;
  while (cur <> nil) and (guard < 64) do
  begin
    for i := 0 to cur.Overloads.Count - 1 do
    begin
      m := TClassMember(cur.Overloads[i]);
      if m = nil then Continue;
      if not (m is TClassMethod) then Continue;
      if not SameText(m.Name.Text, AName) then Continue;
      if not MemberMatchesStaticContext(m, AStaticContext) then Continue;
      AddClassMethodSignature(AList, TClassMethod(m), cur.Name.Text);
    end;
    cur := ResolveBaseClass(cur);
    Inc(guard);
  end;
end;

procedure TZPSIntelliSense.CollectRecordMethodSignatures(
  ARec: TTypeRecordDecl; AStaticContext: Boolean; const AName: string;
  AList: TZPSSignatureList);
var
  cm: TClassMethod;
begin
  if ARec = nil then Exit;
  cm := FindRecordMethod(ARec, AName);
  if cm = nil then Exit;
  if not MemberMatchesStaticContext(cm, AStaticContext) then Exit;
  AddClassMethodSignature(AList, cm, ARec.Name.Text);
end;

function TZPSIntelliSense.GetSignatureHelpAtPos(
  APos: Integer): TZPSSignatureHelp;
var
  i, lastIdx, openIdx, j, parenDepth, bracketDepth, depth, activeParam: Integer;
  tk: TZPSIToken;
  calleeName, recvExpr, err, qualPrefix: string;
  receiverTokEnd, startIdx: Integer;
  steps: TZPSIChainStepArray;
  recvType: TTypeDecl;
  isTypeRef: Boolean;
  md: TMethodDecl;
  info: TZPSHostMethodInfo;
begin
  Result := TZPSSignatureHelp.Create;
  Analyze;
  if APos < 1 then APos := 1;
  if APos > Length(FSource) + 1 then APos := Length(FSource) + 1;
  if FParser = nil then
  begin
    Result.Diagnostic := 'parser unavailable';
    Exit;
  end;
  if CaretInStringOrComment(FSource, APos) then
  begin
    Result.Diagnostic := 'caret is inside a string or comment';
    Exit;
  end;

  lastIdx := -1;
  for i := 0 to High(FTokens) do
  begin
    if FTokens[i].StartPos < APos then
      lastIdx := i
    else
      Break;
  end;
  if lastIdx < 1 then
  begin
    Result.Diagnostic := 'no call context';
    Exit;
  end;

  { Find the innermost unmatched '(' before the caret, stopping at statement
    boundaries when there is none (the call may already be closed). }
  parenDepth := 0;
  bracketDepth := 0;
  openIdx := -1;
  for i := lastIdx downto 0 do
  begin
    tk := FTokens[i];
    if tk.Kind = tikSymbol then
    begin
      if tk.Text = ')' then
        Inc(parenDepth)
      else if tk.Text = '(' then
      begin
        if parenDepth > 0 then
          Dec(parenDepth)
        else
        begin
          openIdx := i;
          Break;
        end;
      end
      else if tk.Text = ']' then
        Inc(bracketDepth)
      else if tk.Text = '[' then
      begin
        if bracketDepth > 0 then Dec(bracketDepth)
        else Break;
      end
      else if (parenDepth = 0) and (bracketDepth = 0) and (tk.Text = ';') then
        Break;
    end
    else if (parenDepth = 0) and (bracketDepth = 0) and (tk.Kind = tikIdent) then
    begin
      if SameText(tk.Text, 'begin') or SameText(tk.Text, 'then') or
        SameText(tk.Text, 'else') or SameText(tk.Text, 'do') or
        SameText(tk.Text, 'of') or SameText(tk.Text, 'end') then
        Break;
    end;
  end;
  if openIdx < 1 then
  begin
    Result.Diagnostic := 'no open call parenthesis before caret';
    Exit;
  end;
  Result.OpenParenOffset := FTokens[openIdx].StartPos;

  j := openIdx - 1;
  if j < 0 then
  begin
    Result.Diagnostic := 'missing call target';
    Exit;
  end;
  if FTokens[j].Kind <> tikIdent then
  begin
    Result.Diagnostic := 'call target is not a method or function name';
    Exit;
  end;
  calleeName := FTokens[j].Text;
  ReceiverTokEnd := -1;
  if (j >= 2) and TokenIsSymbol(FTokens, j - 1, '.') then
    ReceiverTokEnd := j - 2;

  FScope := FindCurrentScope(APos);

  if ReceiverTokEnd >= 0 then
  begin
    if not ExtractReceiverChain(FTokens, ReceiverTokEnd, startIdx, steps) then
    begin
      Result.Diagnostic := 'cannot parse call receiver expression';
      Exit;
    end;
    recvExpr := Copy(FSource, FTokens[startIdx].StartPos,
      FTokens[ReceiverTokEnd].EndPos - FTokens[startIdx].StartPos + 1);
    Result.ReceiverExpr := recvExpr;
    Result.CallName := calleeName;
    Result.QualifiedCallName := recvExpr + '.' + calleeName;
    if not ResolveChain(steps, recvType, isTypeRef, err) then
    begin
      Result.Diagnostic := err;
      Exit;
    end;
    recvType := NormalizeAlias(recvType);
    if recvType <> nil then
      Result.ReceiverType := recvType.Name.Text;
    if recvType is TTypeClassDecl then
      CollectClassMethodSignatures(TTypeClassDecl(recvType), isTypeRef,
        calleeName, Result.Signatures)
    else if recvType is TTypeRecordDecl then
      CollectRecordMethodSignatures(TTypeRecordDecl(recvType), isTypeRef,
        calleeName, Result.Signatures);
  end
  else
  begin
    Result.CallName := calleeName;
    Result.QualifiedCallName := calleeName;
    qualPrefix := '';
    if FScope.OwnerClass <> nil then
    begin
      CollectClassMethodSignatures(FScope.OwnerClass,
        ScopeIsClassContext(FScope), calleeName, Result.Signatures);
      if Result.Signatures.Count = 0 then
        CollectClassMethodSignatures(FScope.OwnerClass,
          not ScopeIsClassContext(FScope), calleeName, Result.Signatures);
      if Result.Signatures.Count > 0 then
        qualPrefix := FScope.OwnerClass.Name.Text;
    end;
    if (Result.Signatures.Count = 0) and (FScope.OwnerRecord <> nil) then
      CollectRecordMethodSignatures(FScope.OwnerRecord, False, calleeName,
        Result.Signatures);
    if Result.Signatures.Count = 0 then
    begin
      md := FindGlobalMethod(calleeName);
      if md <> nil then
        AddGlobalMethodSignature(Result.Signatures, md, '');
    end;
    if (Result.Signatures.Count = 0) and (FHostFunctions <> nil) then
    begin
      for i := 0 to FHostFunctions.Count - 1 do
      begin
        if FHostFunctions[i] is TZPSHostMethodInfo then
        begin
          info := TZPSHostMethodInfo(FHostFunctions[i]);
          if SameText(info.Name, calleeName) then
            AddHostFunctionSignature(Result.Signatures, info);
        end;
      end;
    end;
    if Result.Signatures.Count = 0 then
      AddBuiltinSignatures(calleeName, Result.Signatures);
  end;

  { Count top-level commas between the open parenthesis and the caret to find
    the active argument index. A depth-0 ')' means the call is already closed. }
  activeParam := 0;
  depth := 0;
  for i := openIdx + 1 to High(FTokens) do
  begin
    if FTokens[i].StartPos >= APos then Break;
    tk := FTokens[i];
    if tk.Kind <> tikSymbol then Continue;
    if (tk.Text = '(') or (tk.Text = '[') then
      Inc(depth)
    else if (tk.Text = ')') or (tk.Text = ']') then
    begin
      if depth > 0 then
        Dec(depth)
      else if tk.Text = ')' then
      begin
        Result.Diagnostic := 'caret is outside the call';
        Result.Signatures.Clear;
        Exit;
      end;
    end
    else if (tk.Text = ',') and (depth = 0) then
      Inc(activeParam);
  end;
  Result.ActiveParameter := activeParam;

  if Result.Signatures.Count = 0 then
  begin
    if Result.Diagnostic = '' then
      Result.Diagnostic := 'no signature found for "' + calleeName + '"';
    Exit;
  end;

  Result.ActiveSignature := 0;
  for i := 0 to Result.Signatures.Count - 1 do
    if Result.Signatures[i].ParamCount > activeParam then
    begin
      Result.ActiveSignature := i;
      Break;
    end;
end;

{ ---------------------------------------------------------------------------
  Declaration lookup and workspace symbol search
  --------------------------------------------------------------------------- }

function SymbolMatchesQuery(ASymbol: TZPSSymbolInfo;
  const AQuery: string): Boolean;
var
  q, hay: string;
begin
  Result := False;
  if (ASymbol = nil) or (AQuery = '') then Exit;
  q := LowerCase(Trim(AQuery));
  hay := LowerCase(ASymbol.Name);
  if Pos(q, hay) > 0 then Exit(True);
  hay := LowerCase(ASymbol.QualifiedName);
  if Pos(q, hay) > 0 then Exit(True);
  if ASymbol.UnitName <> '' then
  begin
    hay := LowerCase(ASymbol.UnitName + '.' + ASymbol.QualifiedName);
    if Pos(q, hay) > 0 then Exit(True);
  end;
end;

procedure TZPSIntelliSense.BuildUnitIndex;

  function HasParser(AParser: TParsingEngine): Boolean;
  var
    k: Integer;
  begin
    Result := False;
    if (AParser = nil) or (FUnits = nil) then Exit;
    for k := 0 to FUnits.Count - 1 do
      if TZPSIUnitEntry(FUnits[k]).Parser = AParser then
      begin
        Result := True;
        Exit;
      end;
  end;

  procedure AddParser(AParser: TParsingEngine; AIsMain: Boolean);
  var
    e: TZPSIUnitEntry;
  begin
    if AParser = nil then Exit;
    if HasParser(AParser) then Exit;
    e := TZPSIUnitEntry.Create;
    e.Parser := AParser;
    e.IsMain := AIsMain;
    if AIsMain then
    begin
      e.Source := FSource;
      e.Tokens := FTokens;
    end
    else
    begin
      e.Source := AParser.SourceText.Text;
      e.Tokens := TokenizeSource(e.Source);
    end;
    if (AParser.CodeStruct <> nil) and
      (Trim(AParser.CodeStruct.Name.Text) <> '') then
      e.UnitName := AParser.CodeStruct.Name.Text
    else if AIsMain then
      e.UnitName := 'Script'
    else
      e.UnitName := 'Unit';
    FUnits.Add(e);
  end;

var
  i: Integer;
  u: TParsingEngine;
begin
  if FUnits = nil then
    FUnits := TList.Create;
  for i := FUnits.Count - 1 downto 0 do
    TObject(FUnits[i]).Free;
  FUnits.Clear;
  AddParser(FParser, True);
  if (FParser <> nil) and (FParser.LoadedUnits <> nil) then
    for i := 0 to FParser.LoadedUnits.Count - 1 do
      if FParser.LoadedUnits[i] is TParsingEngine then
      begin
        u := TParsingEngine(FParser.LoadedUnits[i]);
        AddParser(u, False);
      end;
  if (FParser <> nil) and (FParser.SysUnitRef <> nil) then
    AddParser(FParser.SysUnitRef, False);
end;

function TZPSIntelliSense.CurrentUnitEntry: TZPSIUnitEntry;
begin
  if (FUnits <> nil) and (FUnits.Count > 0) then
    Result := TZPSIUnitEntry(FUnits[0])
  else
    Result := nil;
end;

function TZPSIntelliSense.FindUnitOfType(AType: TTypeDecl): TZPSIUnitEntry;
var
  i: Integer;
  e: TZPSIUnitEntry;
  cs: TCodeStruct;
begin
  Result := nil;
  if (AType = nil) or (FUnits = nil) then Exit;
  for i := 0 to FUnits.Count - 1 do
  begin
    e := TZPSIUnitEntry(FUnits[i]);
    if (e.Parser = nil) or (e.Parser.CodeStruct = nil) then Continue;
    cs := e.Parser.CodeStruct;
    if (cs.Header <> nil) and
      (cs.Header.TypeContainer.TypeList.GetDecl(AType.Name) = AType) then
    begin
      Result := e;
      Exit;
    end;
    if (cs.Imp <> nil) and
      (cs.Imp.TypeContainer.TypeList.GetDecl(AType.Name) = AType) then
    begin
      Result := e;
      Exit;
    end;
  end;
  if (AType is TTypeClassDecl) and TTypeClassDecl(AType).IsHostClass then
    Result := FindUnitByName('System');
end;

function TZPSIntelliSense.FindUnitByName(
  const AName: string): TZPSIUnitEntry;
var
  i: Integer;
begin
  Result := nil;
  if (FUnits = nil) or (Trim(AName) = '') then Exit;
  for i := 0 to FUnits.Count - 1 do
    if SameText(TZPSIUnitEntry(FUnits[i]).UnitName, AName) then
    begin
      Result := TZPSIUnitEntry(FUnits[i]);
      Exit;
    end;
end;

procedure TZPSIntelliSense.EnsureRecordMembersForEntry(ARec: TTypeRecordDecl;
  AEntry: TZPSIUnitEntry);
var
  saved: TZPSITokenArray;
begin
  if (ARec = nil) or (AEntry = nil) then Exit;
  saved := FActiveTokens;
  try
    FActiveTokens := AEntry.Tokens;
    EnsureRecordMembersParsed(ARec);
  finally
    FActiveTokens := saved;
  end;
end;

function TZPSIntelliSense.FindMethodInEntry(AEntry: TZPSIUnitEntry;
  const AName: string; out AMethod: TMethodDecl): Boolean;
var
  cs: TCodeStruct;
begin
  AMethod := nil;
  Result := False;
  if (AEntry = nil) or (AEntry.Parser = nil) then Exit;
  cs := AEntry.Parser.CodeStruct;
  if cs = nil then Exit;
  if cs.Imp <> nil then
    AMethod := cs.Imp.MethodContainder.MethodList.GetDecl(ToPS(AName));
  if (AMethod = nil) and (cs.Header <> nil) then
    AMethod := cs.Header.MethodContainder.MethodList.GetDecl(ToPS(AName));
  Result := AMethod <> nil;
end;

function TZPSIntelliSense.FindTypeInEntry(AEntry: TZPSIUnitEntry;
  const AName: string; out AType: TTypeDecl): Boolean;
var
  cs: TCodeStruct;
begin
  AType := nil;
  Result := False;
  if (AEntry = nil) or (AEntry.Parser = nil) then Exit;
  cs := AEntry.Parser.CodeStruct;
  if cs = nil then Exit;
  if cs.Header <> nil then
    AType := cs.Header.TypeContainer.TypeList.GetDecl(ToPS(AName));
  if (AType = nil) and (cs.Imp <> nil) then
    AType := cs.Imp.TypeContainer.TypeList.GetDecl(ToPS(AName));
  Result := AType <> nil;
end;

function TZPSIntelliSense.FindVarInEntry(AEntry: TZPSIUnitEntry;
  const AName: string; out AVar: TVarDecl): Boolean;
var
  cs: TCodeStruct;
begin
  AVar := nil;
  Result := False;
  if (AEntry = nil) or (AEntry.Parser = nil) then Exit;
  cs := AEntry.Parser.CodeStruct;
  if cs = nil then Exit;
  if cs.Imp <> nil then
    AVar := cs.Imp.VarContainer.VarList.Decl[ToPS(AName)];
  if (AVar = nil) and (cs.Header <> nil) then
    AVar := cs.Header.VarContainer.VarList.Decl[ToPS(AName)];
  Result := AVar <> nil;
end;

function TZPSIntelliSense.FindConstInEntry(AEntry: TZPSIUnitEntry;
  const AName: string; out AConst: TConstDecl): Boolean;
var
  cs: TCodeStruct;
begin
  AConst := nil;
  Result := False;
  if (AEntry = nil) or (AEntry.Parser = nil) then Exit;
  cs := AEntry.Parser.CodeStruct;
  if cs = nil then Exit;
  if cs.Header <> nil then
    AConst := cs.Header.ConstContainer.ConstList.GetDecl(ToPS(AName));
  if (AConst = nil) and (cs.Imp <> nil) then
    AConst := cs.Imp.ConstContainer.ConstList.GetDecl(ToPS(AName));
  Result := AConst <> nil;
end;

function TZPSIntelliSense.NewSymbol(const AName: string): TZPSSymbolInfo;
begin
  Result := TZPSSymbolInfo.Create;
  Result.Name := AName;
  Result.QualifiedName := AName;
  Result.Kind := zskUnknown;
  Result.KindName := 'unknown';
  Result.Visibility := cmvPublic;
end;

procedure TZPSIntelliSense.FillSymbolPos(ASymbol: TZPSSymbolInfo;
  AEntry: TZPSIUnitEntry; APos, AEndPos: Integer);
var
  l, c: Integer;
begin
  if ASymbol = nil then Exit;
  ASymbol.Position := APos;
  ASymbol.EndPosition := AEndPos;
  ASymbol.Line := 0;
  ASymbol.Column := 0;
  if (APos > 0) and (AEntry <> nil) and (AEntry.Source <> '') then
  begin
    ZPSIntelliSense_PosToLineCol(AEntry.Source, APos, l, c);
    ASymbol.Line := l;
    ASymbol.Column := c;
  end;
end;

function TZPSIntelliSense.SymbolFromType(AEntry: TZPSIUnitEntry;
  AType: TTypeDecl): TZPSSymbolInfo;
begin
  Result := nil;
  if AType = nil then Exit;
  Result := NewSymbol(AType.Name.Text);
  Result.UnitName := '';
  if AEntry <> nil then Result.UnitName := AEntry.UnitName;
  Result.QualifiedName := AType.Name.Text;
  Result.DeclaringType := '';
  Result.TypeName := AType.Name.Text;
  if AType is TTypeClassDecl then
  begin
    Result.Kind := zskClass;
    Result.Signature := 'type ' + AType.Name.Text + ' = class';
    if Trim(TTypeClassDecl(AType).InheritedName) <> '' then
      Result.Signature := Result.Signature + '(' +
        Trim(TTypeClassDecl(AType).InheritedName) + ')';
  end
  else if AType is TTypeRecordDecl then
  begin
    Result.Kind := zskRecord;
    Result.Signature := 'type ' + AType.Name.Text + ' = record';
  end
  else if AType is TTypeEnumDecl then
  begin
    Result.Kind := zskEnum;
    Result.Signature := 'type ' + AType.Name.Text + ' = enum';
  end
  else
  begin
    Result.Kind := zskType;
    Result.Signature := 'type ' + AType.Name.Text;
  end;
  Result.KindName := SymbolKindName(Result.Kind);
  FillSymbolPos(Result, AEntry, AType.bPos, AType.ePos);
end;

function TZPSIntelliSense.SymbolFromMethod(AEntry: TZPSIUnitEntry;
  AM: TMethodDecl): TZPSSymbolInfo;
begin
  Result := nil;
  if AM = nil then Exit;
  Result := NewSymbol(AM.Name.Text);
  if AEntry <> nil then Result.UnitName := AEntry.UnitName;
  Result.QualifiedName := AM.Name.Text;
  Result.Signature := BuildGlobalMethodSignature(AM);
  if AM.ReturnDecl <> nil then
  begin
    Result.ReturnType := Trim(AM.ReturnDecl.TypeDecl.Text);
    Result.TypeName := Result.ReturnType;
  end;
  if Result.TypeName <> '' then
    Result.Kind := zskFunction
  else
    Result.Kind := zskProcedure;
  Result.KindName := SymbolKindName(Result.Kind);
  FillSymbolPos(Result, AEntry, AM.bPos, AM.ePos);
end;

function TZPSIntelliSense.SymbolFromVar(AEntry: TZPSIUnitEntry;
  AVar: TVarDecl; AKind: TZPSSymbolKind;
  const AContainer: string): TZPSSymbolInfo;
begin
  Result := nil;
  if AVar = nil then Exit;
  Result := NewSymbol(AVar.Name.Text);
  if AEntry <> nil then Result.UnitName := AEntry.UnitName;
  Result.ContainerName := AContainer;
  if AContainer <> '' then
    Result.QualifiedName := AContainer + '.' + AVar.Name.Text
  else
    Result.QualifiedName := AVar.Name.Text;
  Result.Kind := AKind;
  Result.KindName := SymbolKindName(AKind);
  Result.IsLocal := AKind in [zskLocal, zskParameter];
  Result.TypeName := Trim(AVar.TypeDecl.Text);
  if Result.TypeName <> '' then
    Result.Signature := AVar.Name.Text + ': ' + Result.TypeName
  else
    Result.Signature := AVar.Name.Text;
  if Trim(AVar.InitValueDecl.Text) <> '' then
    Result.Signature := Result.Signature + ' = ' + Trim(AVar.InitValueDecl.Text);
  FillSymbolPos(Result, AEntry, AVar.bPos, AVar.ePos);
end;

function TZPSIntelliSense.SymbolFromConst(AEntry: TZPSIUnitEntry;
  AConst: TConstDecl): TZPSSymbolInfo;
begin
  Result := nil;
  if AConst = nil then Exit;
  Result := NewSymbol(AConst.Name.Text);
  if AEntry <> nil then Result.UnitName := AEntry.UnitName;
  Result.Kind := zskConstant;
  Result.KindName := SymbolKindName(Result.Kind);
  Result.TypeName := Trim(AConst.TypeDecl.Text);
  Result.Signature := 'const ' + AConst.Name.Text;
  if Result.TypeName <> '' then
    Result.Signature := Result.Signature + ': ' + Result.TypeName;
  if Trim(AConst.ValueTextDecl.Text) <> '' then
    Result.Signature := Result.Signature + ' = ' +
      Trim(AConst.ValueTextDecl.Text);
  FillSymbolPos(Result, AEntry, AConst.bPos, AConst.ePos);
end;

function TZPSIntelliSense.SymbolFromClassMember(AEntry: TZPSIUnitEntry;
  AOwner: TTypeClassDecl; AMember: TClassMember): TZPSSymbolInfo;
var
  m: TClassMethod;
  k: Integer;
begin
  Result := nil;
  if (AOwner = nil) or (AMember = nil) then Exit;
  Result := NewSymbol(AMember.Name.Text);
  if AEntry <> nil then Result.UnitName := AEntry.UnitName;
  Result.DeclaringType := AOwner.Name.Text;
  Result.QualifiedName := AOwner.Name.Text + '.' + AMember.Name.Text;
  Result.Visibility := AMember.Visibility;
  Result.KindName := 'unknown';
  if AMember is TClassMethod then
  begin
    m := TClassMethod(AMember);
    if cmdConstructor in m.ClassMethodTypes then
      Result.Kind := zskConstructor
    else if cmdDestroy in m.ClassMethodTypes then
      Result.Kind := zskDestructor
    else
      Result.Kind := zskMethod;
    if m.ReturnDecl <> nil then
    begin
      Result.ReturnType := Trim(m.ReturnDecl.TypeDecl.Text);
      Result.TypeName := Result.ReturnType;
    end;
    Result.Signature := BuildClassMethodSignature(m);
    Result.IsClassMember := (cmdConstructor in m.ClassMethodTypes) or
      (cmtClass in m.ClassMethodTypes) or (cmtStatic in m.ClassMethodTypes);
    Result.IsStatic := cmtStatic in m.ClassMethodTypes;
  end
  else if AMember is TClassMemberProperty then
  begin
    Result.Kind := zskProperty;
    Result.TypeName := Trim(TClassMemberProperty(AMember).TypeDecl.Text);
    Result.IsClassMember := TClassMemberProperty(AMember).IsClassProperty;
    Result.IsStatic := TClassMemberProperty(AMember).IsClassProperty;
    if Result.IsClassMember then
      Result.Signature := 'class property ' + AMember.Name.Text + ': ' +
        Result.TypeName
    else
      Result.Signature := 'property ' + AMember.Name.Text + ': ' +
        Result.TypeName;
  end
  else if AMember is TClassMemberField then
  begin
    Result.Kind := zskField;
    Result.TypeName := Trim(TClassMemberField(AMember).TypeDecl.Text);
    Result.IsClassMember := TClassMemberField(AMember).IsClassVar;
    Result.IsStatic := TClassMemberField(AMember).IsClassVar;
    Result.Signature := AMember.Name.Text + ': ' + Result.TypeName;
  end
  else
    Result.Kind := zskUnknown;
  Result.KindName := SymbolKindName(Result.Kind);
  Result.IsOverload := False;
  for k := 0 to AOwner.Overloads.Count - 1 do
    if (TClassMember(AOwner.Overloads[k]) <> nil) and
      SameText(TClassMember(AOwner.Overloads[k]).Name.Text,
        AMember.Name.Text) then
    begin
      Result.IsOverload := True;
      Break;
    end;
  FillSymbolPos(Result, AEntry, AMember.bPos, AMember.ePos);
end;

function TZPSIntelliSense.SymbolFromRecordField(AEntry: TZPSIUnitEntry;
  ARec: TTypeRecordDecl; AVar: TVarDecl): TZPSSymbolInfo;
begin
  Result := nil;
  if (ARec = nil) or (AVar = nil) then Exit;
  Result := NewSymbol(AVar.Name.Text);
  if AEntry <> nil then Result.UnitName := AEntry.UnitName;
  Result.Kind := zskField;
  Result.KindName := SymbolKindName(Result.Kind);
  Result.DeclaringType := ARec.Name.Text;
  Result.QualifiedName := ARec.Name.Text + '.' + AVar.Name.Text;
  Result.TypeName := Trim(AVar.TypeDecl.Text);
  if Result.TypeName <> '' then
    Result.Signature := AVar.Name.Text + ': ' + Result.TypeName
  else
    Result.Signature := AVar.Name.Text;
  FillSymbolPos(Result, AEntry, AVar.bPos, AVar.ePos);
end;

function TZPSIntelliSense.SymbolFromRecordMethod(AEntry: TZPSIUnitEntry;
  ARec: TTypeRecordDecl; AM: TClassMethod): TZPSSymbolInfo;
begin
  Result := nil;
  if (ARec = nil) or (AM = nil) then Exit;
  Result := NewSymbol(AM.Name.Text);
  if AEntry <> nil then Result.UnitName := AEntry.UnitName;
  if cmdConstructor in AM.ClassMethodTypes then
    Result.Kind := zskConstructor
  else if cmdDestroy in AM.ClassMethodTypes then
    Result.Kind := zskDestructor
  else
    Result.Kind := zskMethod;
  Result.KindName := SymbolKindName(Result.Kind);
  Result.DeclaringType := ARec.Name.Text;
  Result.QualifiedName := ARec.Name.Text + '.' + AM.Name.Text;
  if AM.ReturnDecl <> nil then
  begin
    Result.ReturnType := Trim(AM.ReturnDecl.TypeDecl.Text);
    Result.TypeName := Result.ReturnType;
  end;
  Result.Signature := BuildClassMethodSignature(AM);
  Result.IsClassMember := (cmdConstructor in AM.ClassMethodTypes) or
    (cmtClass in AM.ClassMethodTypes) or (cmtStatic in AM.ClassMethodTypes);
  Result.IsStatic := cmtStatic in AM.ClassMethodTypes;
  FillSymbolPos(Result, AEntry, AM.bPos, AM.ePos);
end;

function TZPSIntelliSense.SymbolFromHostFunction(
  AInfo: TZPSHostMethodInfo): TZPSSymbolInfo;
var
  i, pc: Integer;
  spec, ret, nm: string;
begin
  Result := nil;
  if AInfo = nil then Exit;
  Result := NewSymbol(AInfo.Name);
  Result.UnitName := 'Host';
  Result.DeclaringType := 'Host';
  Result.KindName := 'function';
  pc := AInfo.ParamCount;
  spec := '';
  for i := 0 to pc - 1 do
  begin
    if spec <> '' then spec := spec + '; ';
    if (i < Length(AInfo.ParamNames)) and (AInfo.ParamNames[i] <> '') then
      nm := AInfo.ParamNames[i]
    else
      nm := 'A' + IntToStr(i);
    spec := spec + nm + ': ' + NativeKindTypeName(AInfo.ParamKinds[i]);
  end;
  ret := NativeKindTypeName(AInfo.ReturnKind);
  if ret <> '' then
  begin
    Result.Kind := zskFunction;
    Result.Signature := 'function ' + AInfo.Name + '(' + spec + '): ' + ret;
    Result.ReturnType := ret;
    Result.TypeName := ret;
  end
  else
  begin
    Result.Kind := zskProcedure;
    Result.Signature := 'procedure ' + AInfo.Name + '(' + spec + ')';
  end;
  Result.KindName := SymbolKindName(Result.Kind);
  Result.IsStatic := AInfo.IsStatic;
  FillSymbolPos(Result, nil, 0, 0);
end;

procedure TZPSIntelliSense.AddClassMemberCandidates(AClass: TTypeClassDecl;
  const AName: string; AStaticContext: Boolean; ASymbols: TZPSSymbolList);
var
  m, om: TClassMember;
  dt: TTypeClassDecl;
  e: TZPSIUnitEntry;
  i: Integer;
  sym: TZPSSymbolInfo;
  overloads: Integer;
begin
  if (AClass = nil) or (ASymbols = nil) then Exit;
  if not FindClassMember(AClass, AName, AStaticContext, m, dt) then Exit;
  e := FindUnitOfType(dt);
  if e = nil then e := CurrentUnitEntry;
  overloads := 0;
  for i := 0 to dt.Overloads.Count - 1 do
    if (TClassMember(dt.Overloads[i]) <> nil) and
      SameText(TClassMember(dt.Overloads[i]).Name.Text, AName) and
      MemberMatchesStaticContext(TClassMember(dt.Overloads[i]),
        AStaticContext) then
      Inc(overloads);
  for i := 0 to dt.Overloads.Count - 1 do
  begin
    om := TClassMember(dt.Overloads[i]);
    if (om = nil) or (not SameText(om.Name.Text, AName)) then Continue;
    if not MemberMatchesStaticContext(om, AStaticContext) then Continue;
    sym := SymbolFromClassMember(e, dt, om);
    if sym <> nil then
    begin
      sym.IsInherited := not SameText(dt.Name.Text, AClass.Name.Text);
      sym.IsOverload := overloads > 1;
      ASymbols.Add(sym);
    end;
  end;
end;

procedure TZPSIntelliSense.AddSymbolForEntry(ASymbol: TZPSSymbolInfo;
  ASymbols: TZPSSymbolList);
begin
  if ASymbol = nil then Exit;
  if ASymbols <> nil then
    ASymbols.Add(ASymbol)
  else
    ASymbol.Free;
end;

function TZPSIntelliSense.ResolveSymbolInEntry(AEntry: TZPSIUnitEntry;
  const AName: string; ASymbols: TZPSSymbolList): Boolean;
var
  m: TMethodDecl;
  v: TVarDecl;
  c: TConstDecl;
  t: TTypeDecl;
  sym: TZPSSymbolInfo;
begin
  Result := False;
  if (AEntry = nil) or (ASymbols = nil) then Exit;
  if FindMethodInEntry(AEntry, AName, m) then
  begin
    sym := SymbolFromMethod(AEntry, m);
    ASymbols.Add(sym);
    Result := True;
    Exit;
  end;
  if FindVarInEntry(AEntry, AName, v) then
  begin
    sym := SymbolFromVar(AEntry, v, zskVariable, '');
    ASymbols.Add(sym);
    Result := True;
    Exit;
  end;
  if FindConstInEntry(AEntry, AName, c) then
  begin
    sym := SymbolFromConst(AEntry, c);
    ASymbols.Add(sym);
    Result := True;
    Exit;
  end;
  if FindTypeInEntry(AEntry, AName, t) then
  begin
    sym := SymbolFromType(AEntry, t);
    ASymbols.Add(sym);
    Result := True;
    Exit;
  end;
end;

procedure TZPSIntelliSense.ResolveMemberAtType(AType: TTypeDecl;
  AIsTypeRef: Boolean; const AName: string; ASymbols: TZPSSymbolList);
var
  t: TTypeDecl;
  before: Integer;
  rec: TTypeRecordDecl;
  e: TZPSIUnitEntry;
  v: TVarDecl;
  m: TClassMethod;
begin
  if (AType = nil) or (ASymbols = nil) then Exit;
  t := NormalizeAlias(AType);
  if t is TTypeClassDecl then
  begin
    before := ASymbols.Count;
    AddClassMemberCandidates(TTypeClassDecl(t), AName, AIsTypeRef,
      ASymbols);
    if ASymbols.Count = before then
      AddClassMemberCandidates(TTypeClassDecl(t), AName, not AIsTypeRef,
        ASymbols);
  end
  else if t is TTypeRecordDecl then
  begin
    rec := TTypeRecordDecl(t);
    e := FindUnitOfType(rec);
    if e = nil then e := CurrentUnitEntry;
    EnsureRecordMembersForEntry(rec, e);
    v := rec.VarList.VarList.Decl[ToPS(AName)];
    if v <> nil then
      ASymbols.Add(SymbolFromRecordField(e, rec, v));
    m := rec.FindMethod(ToPS(AName));
    if m <> nil then
      ASymbols.Add(SymbolFromRecordMethod(e, rec, m));
  end;
end;

procedure TZPSIntelliSense.ResolveSimpleIdentifier(const AName: string;
  const AScope: TZPSIScope; ASymbols: TZPSSymbolList);
var
  v: TVarDecl;
  kind: TZPSSymbolKind;
  container: string;
  isParam: Boolean;
  e: TZPSIUnitEntry;
  i: Integer;
  rec: TTypeRecordDecl;
  rf: TVarDecl;
  rm: TClassMethod;
  before: Integer;
  info: TZPSHostMethodInfo;
  sym: TZPSSymbolInfo;
begin
  if ASymbols = nil then Exit;
  container := '';
  if AScope.OwnerClass <> nil then
    container := AScope.OwnerClass.Name.Text;
  if AScope.OwnerRecord <> nil then
    container := AScope.OwnerRecord.Name.Text;
  if AScope.ClassMethod <> nil then
  begin
    if container <> '' then container := container + '.';
    container := container + AScope.ClassMethod.Name.Text;
  end
  else if AScope.Method <> nil then
  begin
    if container <> '' then container := container + '.';
    container := container + AScope.Method.Name.Text;
  end;

  if SameText(AName, 'Self') then
  begin
    if AScope.OwnerClass <> nil then
    begin
      e := FindUnitOfType(AScope.OwnerClass);
      if e = nil then e := CurrentUnitEntry;
      ASymbols.Add(SymbolFromType(e, AScope.OwnerClass));
      Exit;
    end;
    if AScope.OwnerRecord <> nil then
    begin
      e := FindUnitOfType(AScope.OwnerRecord);
      if e = nil then e := CurrentUnitEntry;
      ASymbols.Add(SymbolFromType(e, AScope.OwnerRecord));
      Exit;
    end;
    Exit;
  end;

  if SameText(AName, 'Result') then
  begin
    v := nil;
    if (AScope.Kind = skGlobalMethod) or (AScope.Kind = skMain) then
      v := AScope.Method.ReturnDecl
    else if AScope.ClassMethod <> nil then
      v := AScope.ClassMethod.ReturnDecl;
    if v <> nil then
    begin
      sym := SymbolFromVar(CurrentUnitEntry, v, zskLocal, container);
      sym.QualifiedName := container + '.Result';
      sym.Name := 'Result';
      sym.Signature := 'Result: ' + Trim(v.TypeDecl.Text);
      if sym.Position <= 0 then
        FillSymbolPos(sym, CurrentUnitEntry, 0, 0);
      sym.IsLocal := True;
      sym.KindName := SymbolKindName(sym.Kind);
      ASymbols.Add(sym);
      Exit;
    end;
  end;

  if ScopeFindVar(AScope, AName, v) then
  begin
    isParam := False;
    if (AScope.Kind = skGlobalMethod) and (AScope.Method <> nil) then
    begin
      if AScope.Method.ParamList.VarList.Decl[ToPS(AName)] = v then
        isParam := True;
    end
    else if (AScope.Kind in [skClassMethod, skRecordMethod, skMain]) and
      (AScope.ClassMethod <> nil) then
    begin
      if (AScope.ClassMethod.ParamList.VarList.Decl[ToPS(AName)] = v) or
        (AScope.ClassMethod.ImplParamList.VarList.Decl[ToPS(AName)] = v) then
        isParam := True;
    end;
    if (AScope.Kind = skMain) and (AScope.Method <> nil) then
      if AScope.Method.ParamList.VarList.Decl[ToPS(AName)] = v then
        isParam := True;
    if isParam then kind := zskParameter else kind := zskLocal;
    sym := SymbolFromVar(CurrentUnitEntry, v, kind, container);
    ASymbols.Add(sym);
    Exit;
  end;

  if AScope.OwnerClass <> nil then
  begin
    before := ASymbols.Count;
    AddClassMemberCandidates(AScope.OwnerClass, AName,
      ScopeIsClassContext(AScope), ASymbols);
    if ASymbols.Count = before then
      AddClassMemberCandidates(AScope.OwnerClass, AName,
        not ScopeIsClassContext(AScope), ASymbols);
    if ASymbols.Count > before then Exit;
  end;

  if AScope.OwnerRecord <> nil then
  begin
    rec := AScope.OwnerRecord;
    e := FindUnitOfType(rec);
    if e = nil then e := CurrentUnitEntry;
    EnsureRecordMembersForEntry(rec, e);
    rf := rec.VarList.VarList.Decl[ToPS(AName)];
    if rf <> nil then
    begin
      ASymbols.Add(SymbolFromRecordField(e, rec, rf));
      Exit;
    end;
    rm := rec.FindMethod(ToPS(AName));
    if rm <> nil then
    begin
      ASymbols.Add(SymbolFromRecordMethod(e, rec, rm));
      Exit;
    end;
  end;

  if FUnits <> nil then
    for i := 0 to FUnits.Count - 1 do
      if ResolveSymbolInEntry(TZPSIUnitEntry(FUnits[i]), AName, ASymbols) then
        Exit;

  e := FindUnitByName(AName);
  if e <> nil then
  begin
    sym := NewSymbol(e.UnitName);
    sym.UnitName := e.UnitName;
    sym.QualifiedName := e.UnitName;
    sym.Kind := zskUnit;
    sym.KindName := SymbolKindName(zskUnit);
    sym.Signature := 'unit ' + e.UnitName;
    sym.Position := 0;
    sym.EndPosition := 0;
    sym.Line := 0;
    sym.Column := 0;
    ASymbols.Add(sym);
    Exit;
  end;

  if FHostFunctions <> nil then
    for i := 0 to FHostFunctions.Count - 1 do
      if FHostFunctions[i] is TZPSHostMethodInfo then
      begin
        info := TZPSHostMethodInfo(FHostFunctions[i]);
        if SameText(info.Name, AName) then
        begin
          sym := SymbolFromHostFunction(info);
          ASymbols.Add(sym);
          Exit;
        end;
      end;
end;

function TZPSIntelliSense.FindDeclaration(ALine,
  AColumn: Integer): TZPSFindDeclarationResult;
begin
  Result := FindDeclarationAtPos(
    ZPSIntelliSense_LineColToPos(FSource, ALine, AColumn));
end;

function TZPSIntelliSense.FindDeclarationAtPos(
  APos: Integer): TZPSFindDeclarationResult;
var
  i, tokIdx, startIdx: Integer;
  ident, expr, err: string;
  steps: TZPSIChainStepArray;
  recvType: TTypeDecl;
  isTypeRef: Boolean;
  unitEntry: TZPSIUnitEntry;
  scope: TZPSIScope;
begin
  Result := TZPSFindDeclarationResult.Create;
  Analyze;
  if APos < 1 then APos := 1;
  if APos > Length(FSource) + 1 then APos := Length(FSource) + 1;
  Result.CaretOffset := APos;
  if FParser = nil then
  begin
    Result.Diagnostic := 'parser unavailable';
    Exit;
  end;
  ZPSIntelliSense_PosToLineCol(FSource, APos, Result.CaretLine,
    Result.CaretColumn);
  if CaretInStringOrComment(FSource, APos) then
  begin
    Result.Diagnostic := 'caret is inside a string or comment';
    Exit;
  end;

  tokIdx := -1;
  for i := 0 to High(FTokens) do
    if (FTokens[i].Kind = tikIdent) and
      (FTokens[i].StartPos <= APos) and
      (APos <= FTokens[i].EndPos + 1) then
    begin
      tokIdx := i;
      Break;
    end;
  if tokIdx < 0 then
  begin
    Result.Diagnostic := 'no identifier at caret';
    Exit;
  end;

  ident := FTokens[tokIdx].Text;
  Result.Identifier := ident;
  scope := FindCurrentScope(FTokens[tokIdx].StartPos);
  FScope := scope;

  if (tokIdx > 0) and TokenIsSymbol(FTokens, tokIdx - 1, '.') then
  begin
    if not ExtractReceiverChain(FTokens, tokIdx - 2, startIdx, steps) then
    begin
      Result.Diagnostic := 'cannot parse receiver expression';
      Exit;
    end;
    expr := Copy(FSource, FTokens[startIdx].StartPos,
      FTokens[tokIdx - 2].EndPos - FTokens[startIdx].StartPos + 1);
    Result.ReceiverExpr := expr;
    if ResolveChain(steps, recvType, isTypeRef, err) then
    begin
      if recvType <> nil then
        Result.ReceiverType := recvType.Name.Text;
      ResolveMemberAtType(recvType, isTypeRef, ident, Result.Symbols);
    end
    else
    begin
      unitEntry := nil;
      if (Length(steps) = 1) and (not steps[0].IsCall) then
        unitEntry := FindUnitByName(steps[0].Name);
      if unitEntry <> nil then
        Result.ReceiverType := 'unit ' + unitEntry.UnitName
      else
        Result.Diagnostic := err;
      if unitEntry <> nil then
        ResolveSymbolInEntry(unitEntry, ident, Result.Symbols);
    end;
  end
  else
    ResolveSimpleIdentifier(ident, scope, Result.Symbols);

  if Result.Symbols.Count > 0 then
  begin
    Result.Found := True;
    Result.Symbol := Result.Symbols[0];
    Result.QualifiedName := Result.Symbol.QualifiedName;
  end
  else if Result.Diagnostic = '' then
    Result.Diagnostic := 'no declaration found for "' + ident + '"';
end;

procedure TZPSIntelliSense.AddMatchingSearchSymbol(ASymbol: TZPSSymbolInfo;
  ASearchResult: TZPSSymbolSearchResult; ASeen: TStringList);
var
  key: string;
begin
  if ASymbol = nil then Exit;
  if not SymbolMatchesQuery(ASymbol, ASearchResult.Query) then
  begin
    ASymbol.Free;
    Exit;
  end;
  key := LowerCase(ASymbol.UnitName + '|' + ASymbol.QualifiedName + '|' +
    ASymbol.Signature);
  if ASeen.IndexOf(key) >= 0 then
  begin
    ASymbol.Free;
    Exit;
  end;
  ASeen.Add(key);
  Inc(ASearchResult.TotalMatches);
  if ASearchResult.Symbols.Count < FSearchLimit then
    ASearchResult.Symbols.Add(ASymbol)
  else
  begin
    ASearchResult.Truncated := True;
    ASymbol.Free;
  end;
end;

procedure TZPSIntelliSense.CollectSearchSymbolsForUnit(AEntry: TZPSIUnitEntry;
  ASearchResult: TZPSSymbolSearchResult; ASeen: TStringList);

  procedure ScanLists(AMethods: TMethodList; AVars: TVarDeclList;
    AConsts: TConstDeclList; ATypes: TTypeList);
  var
    names: TStringList;
    i, k: Integer;
    t: TTypeDecl;
    cd: TTypeClassDecl;
    rec: TTypeRecordDecl;
    m: TMethodDecl;
    v: TVarDecl;
    c: TConstDecl;
    cm: TClassMethod;
  begin
    names := TStringList.Create;
    names.CaseSensitive := False;
    try
      if ATypes <> nil then
      begin
        ATypes.FList.GetNameList(names);
        for i := 0 to names.Count - 1 do
        begin
          t := ATypes.GetDecl(ToPS(names[i]));
          if t = nil then Continue;
          AddMatchingSearchSymbol(SymbolFromType(AEntry, t),
            ASearchResult, ASeen);
          if t is TTypeClassDecl then
          begin
            cd := TTypeClassDecl(t);
            for k := 0 to cd.Overloads.Count - 1 do
              if cd.Overloads[k] is TClassMember then
                AddMatchingSearchSymbol(SymbolFromClassMember(AEntry, cd,
                  TClassMember(cd.Overloads[k])), ASearchResult, ASeen);
          end
          else if t is TTypeRecordDecl then
          begin
            rec := TTypeRecordDecl(t);
            EnsureRecordMembersForEntry(rec, AEntry);
            names.Clear;
            rec.VarList.VarList.FList.GetNameList(names);
            for k := 0 to names.Count - 1 do
            begin
              v := rec.VarList.VarList.Decl[ToPS(names[k])];
              if v <> nil then
                AddMatchingSearchSymbol(SymbolFromRecordField(AEntry, rec, v),
                  ASearchResult, ASeen);
            end;
            names.Clear;
            rec.Methods.GetNameList(names);
            for k := 0 to names.Count - 1 do
            begin
              cm := TClassMethod(rec.Methods[names[k]]);
              if cm <> nil then
                AddMatchingSearchSymbol(SymbolFromRecordMethod(AEntry, rec, cm),
                  ASearchResult, ASeen);
            end;
            names.Clear;
            ATypes.FList.GetNameList(names);
          end;
        end;
      end;

      if AMethods <> nil then
      begin
        names.Clear;
        AMethods.FList.GetNameList(names);
        for i := 0 to names.Count - 1 do
        begin
          m := AMethods.GetDecl(ToPS(names[i]));
          if m <> nil then
            AddMatchingSearchSymbol(SymbolFromMethod(AEntry, m),
              ASearchResult, ASeen);
        end;
      end;

      if AVars <> nil then
      begin
        names.Clear;
        AVars.FList.GetNameList(names);
        for i := 0 to names.Count - 1 do
        begin
          v := AVars.Decl[ToPS(names[i])];
          if v <> nil then
            AddMatchingSearchSymbol(SymbolFromVar(AEntry, v, zskVariable, ''),
              ASearchResult, ASeen);
        end;
      end;

      if AConsts <> nil then
      begin
        names.Clear;
        AConsts.FList.GetNameList(names);
        for i := 0 to names.Count - 1 do
        begin
          c := AConsts.GetDecl(ToPS(names[i]));
          if c <> nil then
            AddMatchingSearchSymbol(SymbolFromConst(AEntry, c),
              ASearchResult, ASeen);
        end;
      end;
    finally
      names.Free;
    end;
  end;

var
  cs: TCodeStruct;
begin
  if (AEntry = nil) or (AEntry.Parser = nil) then Exit;
  cs := AEntry.Parser.CodeStruct;
  if cs = nil then Exit;
  if cs.Header <> nil then
    ScanLists(cs.Header.MethodContainder.MethodList,
      cs.Header.VarContainer.VarList,
      cs.Header.ConstContainer.ConstList,
      cs.Header.TypeContainer.TypeList);
  if cs.Imp <> nil then
    ScanLists(cs.Imp.MethodContainder.MethodList,
      cs.Imp.VarContainer.VarList,
      cs.Imp.ConstContainer.ConstList,
      cs.Imp.TypeContainer.TypeList);
end;

function TZPSIntelliSense.SearchSymbols(const AQuery: string;
  AMaxResults: Integer): TZPSSymbolSearchResult;
var
  seen: TStringList;
  i: Integer;
  info: TZPSHostMethodInfo;
begin
  Result := TZPSSymbolSearchResult.Create;
  Result.Query := Trim(AQuery);
  Analyze;
  if Result.Query = '' then
  begin
    Result.Diagnostic := 'empty search query';
    Exit;
  end;
  if AMaxResults <= 0 then AMaxResults := 200;
  FSearchLimit := AMaxResults;
  seen := TStringList.Create;
  seen.CaseSensitive := False;
  try
    if FUnits <> nil then
      for i := 0 to FUnits.Count - 1 do
        CollectSearchSymbolsForUnit(TZPSIUnitEntry(FUnits[i]), Result, seen);
    if FHostFunctions <> nil then
      for i := 0 to FHostFunctions.Count - 1 do
        if FHostFunctions[i] is TZPSHostMethodInfo then
        begin
          info := TZPSHostMethodInfo(FHostFunctions[i]);
          AddMatchingSearchSymbol(SymbolFromHostFunction(info), Result, seen);
        end;
  finally
    seen.Free;
  end;
  if Result.Symbols.Count = 0 then
    Result.Diagnostic := 'no declarations match "' + Result.Query + '"';
end;

end.
