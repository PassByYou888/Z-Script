{ -----------------------------------------------------------------------------
  Unit: Z.PascalScript.CodeRunTime
  Layer: legacy compatibility surface
  Purpose: keeps the historical container type names available to old code.
           The active interpreter and executor live in
           Z.PascalScript.Runtime and Z.PascalScript.Engine.
  Important: these classes are declaration shells; do not add execution logic
             here without checking all legacy callers.
  ----------------------------------------------------------------------------- }
unit ZS.PascalScript.CodeRunTime;

{$DEFINE FPC_DELPHI_MODE}
{$I ZS.Define.inc}

interface

uses ZS.Core, ZS.UnicodeMixedLib, ZS.OpCode, ZS.Parsing,
  ZS.PascalScript.Runtime, ZS.PascalScript.Host;

type
  { Historical aliases kept for old callers. They deliberately point at the
    active runtime classes instead of duplicating their implementations. }
  TRTEngine = class;
  TRTUnit = class;
  TRTContainer = class;
  TRTTypeList = class;

  TRTValue = ZS.PascalScript.Runtime.TRTValue;
  TRTScope = ZS.PascalScript.Runtime.TRTScope;
  TRTInterpreter = ZS.PascalScript.Runtime.TRTInterpreter;
  TRTHostBinding = ZS.PascalScript.Host.TRTHostBinding;

  TRTBase = class(TCore_Object)
  public
  end;

  TRTIncludeList = class(TRTBase)
  public
    Owner: TRTBase;
    FList: TCore_ListForObj;
  end;

  TRTTypeBase = class(TRTBase)
  public
    Owner: TRTTypeList;
  end;

  TRTTypeVar = class(TRTTypeBase)
  public
  end;

  TRTTypeList = class(TRTBase)
  public
    Owner: TRTBase;
    FList: TCore_ListForObj;
  end;

  TRTVarList = class(TRTBase)
  public
    Owner: TRTBase;
    FList: TCore_ListForObj;
  end;

  TRTMethodList = class(TRTBase)
  public
    Owner: TRTBase;
    FList: TCore_ListForObj;
  end;

  TRTContainer = class(TRTBase)
  public
    Owner: TRTBase;
  end;

  TRTDeclContainer = class(TRTContainer)
  public
    TypeList: TRTTypeList;
    VarList: TRTVarList;
  end;

  TRTCodeContainer = class(TRTDeclContainer)
  public
    MethodList: TRTMethodList;
  end;

  TRTHeader = class(TRTBase)
  public
    IncludeList: TRTIncludeList;
    Decl: TRTDeclContainer;
  end;

  TRTImp = class(TRTBase)
  public
    IncludeList: TRTIncludeList;
    Code: TRTCodeContainer;
  end;

  TRTUnit = class(TRTBase)
  public
    Owner: TRTEngine;
    Header: TRTHeader;
    Imp: TRTImp;
    Name: TP_String;
  end;

  TRTEngine = class(TRTBase)
  public
    UnitList: TCore_ListForObj;
  end;

implementation

end.
