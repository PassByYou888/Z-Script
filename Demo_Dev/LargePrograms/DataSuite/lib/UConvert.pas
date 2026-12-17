unit UConvert;
{ Unit conversion helpers. Results use fixed point scaling where the exact
  answer is fractional, mirroring the integer-only style of the suite. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UStr;

function CelsiusToFahrenheit(C: Integer): Integer;
function FahrenheitToCelsius(F: Integer): Integer;
function KmToMiles100(Meters: Int64): Int64;
function MilesToKm100(Miles: Int64): Int64;
function KgToPounds100(Grams: Int64): Int64;
function PoundsToKg100(Pounds: Int64): Int64;
function LitersToGallons100(Liters: Int64): Int64;
function GallonsToLiters100(Gallons: Int64): Int64;
function BytesToKiB(Bytes: Int64): Int64;
function KiBToBytes(KiB: Int64): Int64;
function SecondsToHMS(TotalSeconds: Int64): string;
function HMSToSeconds(const Text: string): Int64;
function PercentOf(Value, Percent: Int64): Int64;
function PercentChange(OldValue, NewValue: Int64): Int64;
function ClampInt(Value, Low, High: Integer): Integer;

implementation

function CelsiusToFahrenheit(C: Integer): Integer;
begin
  Result := (C * 9) div 5 + 32;
end;

function FahrenheitToCelsius(F: Integer): Integer;
begin
  Result := ((F - 32) * 5) div 9;
end;

function KmToMiles100(Meters: Int64): Int64;
begin
  { 1 km = 0.621371 miles, scaled by 100. }
  Result := (Meters * 621371) div 10000000;
end;

function MilesToKm100(Miles: Int64): Int64;
begin
  Result := (Miles * 1609344) div 100000;
end;

function KgToPounds100(Grams: Int64): Int64;
begin
  Result := (Grams * 220462) div 100000;
end;

function PoundsToKg100(Pounds: Int64): Int64;
begin
  Result := (Pounds * 453592) div 100000;
end;

function LitersToGallons100(Liters: Int64): Int64;
begin
  Result := (Liters * 264172) div 1000000;
end;

function GallonsToLiters100(Gallons: Int64): Int64;
begin
  Result := (Gallons * 378541) div 100000;
end;

function BytesToKiB(Bytes: Int64): Int64;
begin
  Result := Bytes div 1024;
end;

function KiBToBytes(KiB: Int64): Int64;
begin
  Result := KiB * 1024;
end;

function SecondsToHMS(TotalSeconds: Int64): string;
var
  H, M, S: Int64;
begin
  H := TotalSeconds div 3600;
  M := (TotalSeconds mod 3600) div 60;
  S := TotalSeconds mod 60;
  Result := IntToStr(H) + 'h ' +
            PadLeft(IntToStr(M), 2, '0') + 'm ' +
            PadLeft(IntToStr(S), 2, '0') + 's';
end;

function HMSToSeconds(const Text: string): Int64;
var
  H, M, S: Int64;
  P1, P2: Integer;
  Rest: string;
begin
  P1 := Pos('h', Text);
  P2 := Pos('m', Text);
  if (P1 = 0) or (P2 = 0) then
    begin
      Result := 0;
      Exit;
    end;
  H := StrToInt(Copy(Text, 1, P1 - 1));
  Rest := Copy(Text, P1 + 1, P2 - P1 - 1);
  M := StrToInt(Rest);
  Rest := Copy(Text, P2 + 1, Length(Text) - P2);
  P1 := Pos('s', Rest);
  if P1 > 0 then
      Rest := Copy(Rest, 1, P1 - 1);
  S := StrToInt(Rest);
  Result := H * 3600 + M * 60 + S;
end;

function PercentOf(Value, Percent: Int64): Int64;
begin
  Result := (Value * Percent) div 100;
end;

function PercentChange(OldValue, NewValue: Int64): Int64;
begin
  if OldValue = 0 then
    begin
      Result := 0;
      Exit;
    end;
  Result := ((NewValue - OldValue) * 100) div OldValue;
end;

function ClampInt(Value, Low, High: Integer): Integer;
begin
  if Value < Low then
      Result := Low
  else if Value > High then
      Result := High
  else
      Result := Value;
end;

end.
