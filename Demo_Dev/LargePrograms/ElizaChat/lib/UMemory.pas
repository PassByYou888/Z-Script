unit UMemory;
{ A small topic stack. The record travels by var parameter, so no unit level
  global state is needed and several sessions can coexist. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

type
  TMemory = record
    Count: Integer;
    Items: array[0..15] of string;
  end;

procedure MemClear(var M: TMemory);
procedure MemPush(var M: TMemory; const Topic: string);
function MemPop(var M: TMemory): string;
function MemPeek(const M: TMemory): string;
function MemHas(const M: TMemory; const Topic: string): Boolean;
function MemDepth(const M: TMemory): Integer;
function MemSummary(const M: TMemory): string;

implementation

uses UStr;

procedure MemClear(var M: TMemory);
begin
  M.Count := 0;
end;

procedure MemPush(var M: TMemory; const Topic: string);
begin
  if M.Count >= 16 then
    begin
      M.Items[15] := Topic;
      Exit;
    end;
  M.Items[M.Count] := Topic;
  M.Count := M.Count + 1;
end;

function MemPop(var M: TMemory): string;
begin
  if M.Count = 0 then
    begin
      Result := '';
      Exit;
    end;
  M.Count := M.Count - 1;
  Result := M.Items[M.Count];
end;

function MemPeek(const M: TMemory): string;
begin
  if M.Count = 0 then
      Result := ''
  else
      Result := M.Items[M.Count - 1];
end;

function MemHas(const M: TMemory; const Topic: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to M.Count - 1 do
      if M.Items[I] = Topic then
        begin
          Result := True;
          Exit;
        end;
end;

function MemDepth(const M: TMemory): Integer;
begin
  Result := M.Count;
end;

function MemSummary(const M: TMemory): string;
var
  I, Start: Integer;
begin
  Result := '';
  Start := 0;
  if M.Count > 3 then
      Start := M.Count - 3;
  for I := Start to M.Count - 1 do
    begin
      if Result <> '' then
          Result := Result + ' > ';
      Result := Result + M.Items[I];
    end;
  if Result = '' then
      Result := '(empty)';
end;

end.
