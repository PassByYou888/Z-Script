unit URandom;
{ A portable linear congruential generator. The state is passed by the caller
  so the unit stays stateless, which also makes runs reproducible. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

uses UVector;

procedure RandSeed(var State: Int64; Seed: Integer);
function RandNext(var State: Int64): Integer;
function RandRange(var State: Int64; Low, High: Integer): Integer;
procedure RandFill(var V: TVector; N, Low, High: Integer; var State: Int64);
function RandShuffle(var V: TVector; N: Integer; var State: Int64): Integer;
function RandDice(var State: Int64; Faces, Rolls: Integer): Integer;

implementation

const
  RAND_A = 1103515245;
  RAND_C = 12345;
  RAND_M = 2147483647;

procedure RandSeed(var State: Int64; Seed: Integer);
begin
  State := Seed;
  if State <= 0 then
      State := 1;
end;

function RandNext(var State: Int64): Integer;
begin
  { Constants are written inline: the tree walker resolves unit level const
    declarations lazily, and a literal keeps the generator deterministic. }
  State := (State * 1103515245 + 12345) mod 2147483647;
  if State < 0 then
      State := State + 2147483647;
  Result := State;
end;

function RandRange(var State: Int64; Low, High: Integer): Integer;
begin
  if High <= Low then
    begin
      Result := Low;
      Exit;
    end;
  Result := Low + RandNext(State) mod (High - Low + 1);
end;

procedure RandFill(var V: TVector; N, Low, High: Integer; var State: Int64);
var
  I: Integer;
begin
  for I := 0 to N - 1 do
      V[I] := RandRange(State, Low, High);
end;

function RandShuffle(var V: TVector; N: Integer; var State: Int64): Integer;
var
  I, J, T: Integer;
begin
  for I := N - 1 downto 1 do
    begin
      J := RandRange(State, 0, I);
      T := V[I];
      V[I] := V[J];
      V[J] := T;
    end;
  Result := N;
end;

function RandDice(var State: Int64; Faces, Rolls: Integer): Integer;
var
  I, Acc: Integer;
begin
  Acc := 0;
  for I := 1 to Rolls do
      Acc := Acc + RandRange(State, 1, Faces);
  Result := Acc;
end;

end.
