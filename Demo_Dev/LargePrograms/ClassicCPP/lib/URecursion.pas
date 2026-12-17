unit URecursion;
{ Recursive classics: Tower of Hanoi move count, permutation count,
  binomial coefficients, fast integer power and Ackermann for tiny inputs. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

function HanoiMoves(N: Integer): Integer;
function PermCount(N: Integer): Integer;
function Binom(N, K: Integer): Integer;
function FastPow(Base, Exp: Integer): Integer;
function Ackermann(M, N: Integer): Integer;

implementation

function HanoiMoves(N: Integer): Integer;
begin
  if N <= 0 then
    begin
      Result := 0;
      Exit;
    end;
  Result := HanoiMoves(N - 1) * 2 + 1;
end;

function PermCount(N: Integer): Integer;
begin
  if N <= 1 then
      Result := 1
  else
      Result := N * PermCount(N - 1);
end;

function Binom(N, K: Integer): Integer;
begin
  if (K = 0) or (K = N) then
    begin
      Result := 1;
      Exit;
    end;
  if (K < 0) or (K > N) then
    begin
      Result := 0;
      Exit;
    end;
  Result := Binom(N - 1, K - 1) + Binom(N - 1, K);
end;

function FastPow(Base, Exp: Integer): Integer;
var
  R, B, E: Integer;
begin
  R := 1;
  B := Base;
  E := Exp;
  while E > 0 do
    begin
      if (E mod 2) = 1 then
          R := R * B;
      B := B * B;
      E := E div 2;
    end;
  Result := R;
end;

function Ackermann(M, N: Integer): Integer;
begin
  if M = 0 then
      Result := N + 1
  else if N = 0 then
      Result := Ackermann(M - 1, 1)
  else
      Result := Ackermann(M - 1, Ackermann(M, N - 1));
end;

end.
