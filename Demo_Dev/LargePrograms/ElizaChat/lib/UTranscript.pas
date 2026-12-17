unit UTranscript;
{ Bounded transcript log with a fixed number of lines. }

{$I ..\..\..\..\src\ZS.Define.inc}
interface

type
  TTranscript = record
    Count: Integer;
    Lines: array[0..127] of string;
  end;

procedure TranscriptClear(var T: TTranscript);
procedure TranscriptAdd(var T: TTranscript; const Line: string);
function TranscriptGet(const T: TTranscript; AIndex: Integer): string;
function TranscriptCount(const T: TTranscript): Integer;
function TranscriptLast(const T: TTranscript): string;

implementation

procedure TranscriptClear(var T: TTranscript);
begin
  T.Count := 0;
end;

procedure TranscriptAdd(var T: TTranscript; const Line: string);
begin
  if T.Count >= 128 then
      Exit;
  T.Lines[T.Count] := Line;
  T.Count := T.Count + 1;
end;

function TranscriptGet(const T: TTranscript; AIndex: Integer): string;
begin
  if (AIndex < 0) or (AIndex >= T.Count) then
      Result := ''
  else
      Result := T.Lines[AIndex];
end;

function TranscriptCount(const T: TTranscript): Integer;
begin
  Result := T.Count;
end;

function TranscriptLast(const T: TTranscript): string;
begin
  if T.Count = 0 then
      Result := ''
  else
      Result := T.Lines[T.Count - 1];
end;

end.
