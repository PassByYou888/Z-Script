unit UArraySeq;
{ Sequential integer vector over a fixed array: append, insert, erase,
  search, reverse and insertion sort. Mirrors a C++ vector of ints. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UStr;

type
  TSeq = record
    Count: Integer;
    Items: array[0..127] of Integer;
  end;

procedure SeqInit(var S: TSeq);
function SeqAppend(var S; Value: Integer): Boolean;
function SeqInsert(var S; Pos, Value: Integer): Boolean;
function SeqRemove(var S; Pos: Integer): Boolean;
function SeqFind(const S: TSeq; Value: Integer): Integer;
procedure SeqReverse(var S);
procedure SeqSort(var S);
function SeqSum(const S: TSeq): Integer;
function SeqCount(const S: TSeq): Integer;
function SeqToString(const S: TSeq): string;

implementation

procedure SeqInit(var S: TSeq);
begin
  S.Count := 0;
end;

function SeqAppend(var S; Value: Integer): Boolean;
begin
  Result := False;
  if S.Count >= 128 then
      Exit;
  S.Items[S.Count] := Value;
  S.Count := S.Count + 1;
  Result := True;
end;

function SeqInsert(var S; Pos, Value: Integer): Boolean;
var
  I: Integer;
begin
  Result := False;
  if (Pos < 0) or (Pos > S.Count) or (S.Count >= 128) then
      Exit;
  I := S.Count;
  while I > Pos do
    begin
      S.Items[I] := S.Items[I - 1];
      I := I - 1;
    end;
  S.Items[Pos] := Value;
  S.Count := S.Count + 1;
  Result := True;
end;

function SeqRemove(var S; Pos: Integer): Boolean;
var
  I: Integer;
begin
  Result := False;
  if (Pos < 0) or (Pos >= S.Count) then
      Exit;
  I := Pos;
  while I < S.Count - 1 do
    begin
      S.Items[I] := S.Items[I + 1];
      I := I + 1;
    end;
  S.Count := S.Count - 1;
  Result := True;
end;

function SeqFind(const S: TSeq; Value: Integer): Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to S.Count - 1 do
      if S.Items[I] = Value then
        begin
          Result := I;
          Exit;
        end;
end;

procedure SeqReverse(var S);
var
  I, T: Integer;
begin
  for I := 0 to (S.Count div 2) - 1 do
    begin
      T := S.Items[I];
      S.Items[I] := S.Items[S.Count - 1 - I];
      S.Items[S.Count - 1 - I] := T;
    end;
end;

procedure SeqSort(var S);
var
  I, J, Key: Integer;
begin
  for I := 1 to S.Count - 1 do
    begin
      Key := S.Items[I];
      J := I - 1;
      while (J >= 0) and (S.Items[J] > Key) do
        begin
          S.Items[J + 1] := S.Items[J];
          J := J - 1;
        end;
      S.Items[J + 1] := Key;
    end;
end;

function SeqSum(const S: TSeq): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to S.Count - 1 do
      Result := Result + S.Items[I];
end;

function SeqCount(const S: TSeq): Integer;
begin
  Result := S.Count;
end;

function SeqToString(const S: TSeq): string;
var
  I: Integer;
  T: string;
begin
  T := '';
  for I := 0 to S.Count - 1 do
    begin
      if T <> '' then
          T := T + ' ';
      T := T + IntToStr(S.Items[I]);
    end;
  if T = '' then
      Result := '(empty)'
  else
      Result := T;
end;

end.
