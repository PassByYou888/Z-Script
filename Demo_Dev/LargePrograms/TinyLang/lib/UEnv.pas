unit UEnv;
{ Variable environment for TinyLang. A flat name table avoids arrays of
  records and keeps lookup straightforward. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

type
  TEnv = record
    Count: Integer;
    Names: array[0..63] of string;
    Values: array[0..63] of Int64;
  end;

procedure EnvClear(var E: TEnv);
function EnvGet(const E: TEnv; const Name: string): Int64;
procedure EnvSet(var E: TEnv; const Name: string; Value: Int64);
function EnvHas(const E: TEnv; const Name: string): Boolean;
function EnvCount(const E: TEnv): Integer;
function EnvNameAt(const E: TEnv; I: Integer): string;
function EnvValueAt(const E: TEnv; I: Integer): Int64;
function EnvDump(const E: TEnv): string;

implementation

procedure EnvClear(var E: TEnv);
begin
  E.Count := 0;
end;

function EnvFind(const E: TEnv; const Name: string): Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to E.Count - 1 do
      if E.Names[I] = Name then
        begin
          Result := I;
          Exit;
        end;
end;

function EnvGet(const E: TEnv; const Name: string): Int64;
var
  P: Integer;
begin
  P := EnvFind(E, Name);
  if P < 0 then
      Result := 0
  else
      Result := E.Values[P];
end;

procedure EnvSet(var E: TEnv; const Name: string; Value: Int64);
var
  P: Integer;
begin
  P := EnvFind(E, Name);
  if P >= 0 then
    begin
      E.Values[P] := Value;
      Exit;
    end;
  if E.Count >= 64 then
      Exit;
  E.Names[E.Count] := Name;
  E.Values[E.Count] := Value;
  E.Count := E.Count + 1;
end;

function EnvHas(const E: TEnv; const Name: string): Boolean;
begin
  Result := EnvFind(E, Name) >= 0;
end;

function EnvCount(const E: TEnv): Integer;
begin
  Result := E.Count;
end;

function EnvNameAt(const E: TEnv; I: Integer): string;
begin
  if (I < 0) or (I >= E.Count) then
      Result := ''
  else
      Result := E.Names[I];
end;

function EnvValueAt(const E: TEnv; I: Integer): Int64;
begin
  if (I < 0) or (I >= E.Count) then
      Result := 0
  else
      Result := E.Values[I];
end;

function EnvDump(const E: TEnv): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to E.Count - 1 do
    begin
      if I > 0 then
          Result := Result + ', ';
      Result := Result + E.Names[I] + '=' + IntToStr(E.Values[I]);
    end;
  if Result = '' then
      Result := '(no variables)';
end;

end.
