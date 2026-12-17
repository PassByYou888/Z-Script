unit UProgram;
{ Source programs for the TinyLang demonstrations. They are single-line
  strings because the script runtime has no escape sequences for newlines. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

function ProgramSum: string;
function ProgramIf: string;
function ProgramNested: string;
function ProgramFactorial: string;
function ProgramFibonacci: string;
function ProgramPrimes: string;
function ProgramBroken: string;

implementation

function ProgramSum: string;
begin
  Result := 'x = 1; sum = 0; while x < 11 do begin sum = sum + x; x = x + 1; end print sum;';
end;

function ProgramIf: string;
begin
  Result := 'score = 73; if score > 90 then print 1 else if score > 60 then print 2 else print 3;';
end;

function ProgramNested: string;
begin
  Result := 'a = 2; b = 3; total = 0; while a < 10 do begin while b < 6 do begin total = total + a * b; b = b + 1; end b = 0; a = a + 1; end print total;';
end;

function ProgramFactorial: string;
begin
  Result := 'n = 1; f = 1; while n < 11 do begin f = f * n; n = n + 1; end print f;';
end;

function ProgramFibonacci: string;
begin
  Result := 'a = 0; b = 1; n = 0; while n < 15 do begin print a; t = a + b; a = b; b = t; n = n + 1; end';
end;

function ProgramPrimes: string;
begin
  Result := 'n = 2; found = 0; while n < 40 do begin d = 2; isprime = 1; while d * d < n + 1 do begin if n / d = n / d then if n = d * (n / d) then isprime = 0; d = d + 1; end if isprime = 1 then begin print n; found = found + 1; end n = n + 1; end print found;';
end;

function ProgramBroken: string;
begin
  Result := 'x = ; print 1;';
end;

end.
