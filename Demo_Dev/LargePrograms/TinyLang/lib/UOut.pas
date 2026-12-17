unit UOut;
{ Output collector. Library code must not depend on the host console, so the
  interpreter appends lines here and the driver prints them. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

type
  TOutput = record
    Count: Integer;
    Lines: array[0..255] of string;
  end;

procedure OutClear(var O: TOutput);
procedure OutAppend(var O: TOutput; const S: string);
function OutCount(const O: TOutput): Integer;
function OutLine(const O: TOutput; I: Integer): string;
function OutJoin(const O: TOutput; const Separator: string): string;

implementation

procedure OutClear(var O: TOutput);
begin
  O.Count := 0;
end;

procedure OutAppend(var O: TOutput; const S: string);
begin
  if O.Count >= 256 then
      Exit;
  O.Lines[O.Count] := S;
  O.Count := O.Count + 1;
end;

function OutCount(const O: TOutput): Integer;
begin
  Result := O.Count;
end;

function OutLine(const O: TOutput; I: Integer): string;
begin
  if (I < 0) or (I >= O.Count) then
      Result := ''
  else
      Result := O.Lines[I];
end;

function OutJoin(const O: TOutput; const Separator: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to O.Count - 1 do
    begin
      if I > 0 then
          Result := Result + Separator;
      Result := Result + O.Lines[I];
    end;
end;

end.
