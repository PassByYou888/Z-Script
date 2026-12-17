unit UTable;
{ Very small text table formatter: rules, centred headings and fixed width
  columns. The suite prints reports with it so the output has a stable shape. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UStr;

function RuleLine(Width: Integer; Ch: string): string;
function CenterText(const S: string; Width: Integer): string;
function Row3(const A, B, C: string; W1, W2, W3: Integer): string;
function Row4(const A, B, C, D: string; W1, W2, W3, W4: Integer): string;
function NumberRow(const LabelText: string; Value: Int64; Width: Integer): string;
function SectionTitle(const Title: string; Width: Integer): string;
function KVLine(const Key, Value: string; Width: Integer): string;
function BarOf(Value, MaxValue, Width: Integer): string;

implementation

function RuleLine(Width: Integer; Ch: string): string;
begin
  Result := RepeatStr(Ch, Width);
end;

function CenterText(const S: string; Width: Integer): string;
var
  Left: Integer;
begin
  if Length(S) >= Width then
    begin
      Result := Copy(S, 1, Width);
      Exit;
    end;
  Left := (Width - Length(S)) div 2;
  Result := RepeatStr(' ', Left) + S;
  Result := Result + RepeatStr(' ', Width - Length(Result));
end;

function Row3(const A, B, C: string; W1, W2, W3: Integer): string;
begin
  Result := PadRight(A, W1, ' ') + '|' +
            PadLeft(B, W2, ' ') + '|' +
            PadLeft(C, W3, ' ');
end;

function Row4(const A, B, C, D: string; W1, W2, W3, W4: Integer): string;
begin
  Result := PadRight(A, W1, ' ') + '|' +
            PadLeft(B, W2, ' ') + '|' +
            PadLeft(C, W3, ' ') + '|' +
            PadLeft(D, W4, ' ');
end;

function NumberRow(const LabelText: string; Value: Int64; Width: Integer): string;
begin
  Result := PadRight(LabelText, Width - 10, '.') +
            PadLeft(IntToStr(Value), 10, ' ');
end;

function SectionTitle(const Title: string; Width: Integer): string;
begin
  Result := RuleLine(Width, '=') + '  ' + Title + '  ' + RuleLine(Width, '=');
end;

function KVLine(const Key, Value: string; Width: Integer): string;
begin
  Result := PadRight(Key, Width, '.') + Value;
end;

function BarOf(Value, MaxValue, Width: Integer): string;
var
  Filled: Integer;
begin
  if MaxValue <= 0 then
    begin
      Result := RepeatStr('.', Width);
      Exit;
    end;
  Filled := Value * Width div MaxValue;
  if Filled < 0 then
      Filled := 0;
  if Filled > Width then
      Filled := Width;
  Result := RepeatStr('#', Filled) + RepeatStr('.', Width - Filled);
end;

end.
