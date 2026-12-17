unit USearch;
{ Binary search variants over a sorted fixed array, plus a linear scan used
  by the driver for unsorted data. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UTypes;

function BinarySearch(const A: TIntArray; N, Key: Integer): Integer;
function LowerBound(const A: TIntArray; N, Key: Integer): Integer;
function UpperBound(const A: TIntArray; N, Key: Integer): Integer;
function LinearSearch(const A: TIntArray; N, Key: Integer): Integer;
function CountOccurrences(const A: TIntArray; N, Key: Integer): Integer;

implementation

function BinarySearch(const A: TIntArray; N, Key: Integer): Integer;
var
  Lo, Hi, Mid: Integer;
begin
  Result := -1;
  Lo := 0;
  Hi := N - 1;
  while Lo <= Hi do
    begin
      Mid := (Lo + Hi) div 2;
      if A[Mid] = Key then
        begin
          Result := Mid;
          Exit;
        end;
      if A[Mid] < Key then
          Lo := Mid + 1
      else
          Hi := Mid - 1;
    end;
end;

function LowerBound(const A: TIntArray; N, Key: Integer): Integer;
var
  Lo, Hi, Mid: Integer;
begin
  Lo := 0;
  Hi := N;
  while Lo < Hi do
    begin
      Mid := (Lo + Hi) div 2;
      if A[Mid] < Key then
          Lo := Mid + 1
      else
          Hi := Mid;
    end;
  Result := Lo;
end;

function UpperBound(const A: TIntArray; N, Key: Integer): Integer;
var
  Lo, Hi, Mid: Integer;
begin
  Lo := 0;
  Hi := N;
  while Lo < Hi do
    begin
      Mid := (Lo + Hi) div 2;
      if A[Mid] <= Key then
          Lo := Mid + 1
      else
          Hi := Mid;
    end;
  Result := Lo;
end;

function LinearSearch(const A: TIntArray; N, Key: Integer): Integer;
var
  I: Integer;
begin
  Result := -1;
  for I := 0 to N - 1 do
      if A[I] = Key then
        begin
          Result := I;
          Exit;
        end;
end;

function CountOccurrences(const A: TIntArray; N, Key: Integer): Integer;
var
  I, C: Integer;
begin
  C := 0;
  for I := 0 to N - 1 do
      if A[I] = Key then
          C := C + 1;
  Result := C;
end;

end.
