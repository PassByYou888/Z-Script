unit UDate;
{ Calendar arithmetic for 1900..2099 without any library date type: dates are
  packed as YYYYMMDD integers and serials count days since 1900-01-01. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UStr;

function IsLeapYear(Year: Integer): Boolean;
function DaysInMonth(Year, Month: Integer): Integer;
function DayOfYear(Year, Month, Day: Integer): Integer;
function DateToSerial(Year, Month, Day: Integer): Int64;
procedure SerialToDate(Serial: Int64; var Year, Month, Day: Integer);
function WeekdayOf(Year, Month, Day: Integer): Integer;
function MonthName(Month: Integer): string;
function ShortMonthName(Month: Integer): string;
function DateToText(Year, Month, Day: Integer): string;
function DateDiffDays(Y1, M1, D1, Y2, M2, D2: Integer): Int64;
function AddDays(Y, M, D: Integer; Days: Integer; var OY, OM, OD: Integer): Boolean;
function IsValidDate(Year, Month, Day: Integer): Boolean;

implementation

function IsLeapYear(Year: Integer): Boolean;
begin
  if Year mod 400 = 0 then
      Result := True
  else if Year mod 100 = 0 then
      Result := False
  else
      Result := Year mod 4 = 0;
end;

function DaysInMonth(Year, Month: Integer): Integer;
begin
  case Month of
    1, 3, 5, 7, 8, 10, 12: Result := 31;
    4, 6, 9, 11: Result := 30;
    2: if IsLeapYear(Year) then
           Result := 29
       else
           Result := 28;
  else
    Result := 0;
  end;
end;

function DayOfYear(Year, Month, Day: Integer): Integer;
var
  M, Acc: Integer;
begin
  Acc := 0;
  if Month > 1 then
      for M := 1 to Month - 1 do
          Acc := Acc + DaysInMonth(Year, M);
  Result := Acc + Day;
end;

function DateToSerial(Year, Month, Day: Integer): Int64;
var
  Y, Acc: Integer;
begin
  Acc := 0;
  for Y := 1900 to Year - 1 do
      if IsLeapYear(Y) then
          Acc := Acc + 366
      else
          Acc := Acc + 365;
  Result := Acc + DayOfYear(Year, Month, Day) - 1;
end;

procedure SerialToDate(Serial: Int64; var Year, Month, Day: Integer);
var
  Y, Rem, M, DIM: Integer;
begin
  Y := 1900;
  Rem := Serial;
  while True do
    begin
      if IsLeapYear(Y) then
          DIM := 366
      else
          DIM := 365;
      if Rem < DIM then
          Break;
      Rem := Rem - DIM;
      Y := Y + 1;
    end;
  Month := 1;
  while True do
    begin
      DIM := DaysInMonth(Y, Month);
      if Rem < DIM then
          Break;
      Rem := Rem - DIM;
      Month := Month + 1;
    end;
  Year := Y;
  Day := Rem + 1;
end;

function WeekdayOf(Year, Month, Day: Integer): Integer;
begin
  { 1900-01-01 was a Monday, encoded as 1 with 0 = Sunday. }
  Result := (DateToSerial(Year, Month, Day) + 1) mod 7;
end;

function MonthName(Month: Integer): string;
begin
  case Month of
    1: Result := 'January';
    2: Result := 'February';
    3: Result := 'March';
    4: Result := 'April';
    5: Result := 'May';
    6: Result := 'June';
    7: Result := 'July';
    8: Result := 'August';
    9: Result := 'September';
    10: Result := 'October';
    11: Result := 'November';
    12: Result := 'December';
  else
    Result := '?';
  end;
end;

function ShortMonthName(Month: Integer): string;
begin
  Result := Copy(MonthName(Month), 1, 3);
end;

function DateToText(Year, Month, Day: Integer): string;
begin
  Result := IntToStr(Year) + '-' +
            PadLeft(IntToStr(Month), 2, '0') + '-' +
            PadLeft(IntToStr(Day), 2, '0');
end;

function DateDiffDays(Y1, M1, D1, Y2, M2, D2: Integer): Int64;
begin
  Result := DateToSerial(Y2, M2, D2) - DateToSerial(Y1, M1, D1);
end;

function AddDays(Y, M, D: Integer; Days: Integer; var OY, OM, OD: Integer): Boolean;
var
  Serial: Int64;
begin
  Result := False;
  if not IsValidDate(Y, M, D) then
      Exit;
  Serial := DateToSerial(Y, M, D) + Days;
  if (Serial < 0) or (Serial > 73048) then
      Exit;
  SerialToDate(Serial, OY, OM, OD);
  Result := True;
end;

function IsValidDate(Year, Month, Day: Integer): Boolean;
begin
  Result := False;
  if (Year < 1900) or (Year > 2099) then
      Exit;
  if (Month < 1) or (Month > 12) then
      Exit;
  if (Day < 1) or (Day > DaysInMonth(Year, Month)) then
      Exit;
  Result := True;
end;

end.
