unit FileSplit.Plans;

interface

uses
  FileSplit.Parts,
  System.Classes;

const
  // A guard against a forgotten unit, as in `-s 100` for a large file
  MaxPartCount = 100000;

// Each function returns the sizes of the parts in order. Their sum is the size of the file and
// none of them is empty. An empty file has no parts. EFileSplit is raised when the file cannot
// be split that way.

// Parts of PartSize bytes; the last one may be smaller.
function PlanBySize(const FileSize, PartSize: Int64): TArray<Int64>;

// Count parts of the same size; when it does not divide evenly, the first ones are a byte larger.
function PlanByCount(const FileSize, Count: Int64): TArray<Int64>;

// A part up to each position (which must be ascending and inside the file) and one with the rest.
function PlanByPositions(const FileSize: Int64; const Positions: TArray<Int64>): TArray<Int64>;

// Parts of LineCount lines, which end with LF. Source is read from its position to its end.
function PlanByLines(
  const Source: TStream;
  const LineCount: Int64;
  BufferSize: Integer = DefaultBufferSize
): TArray<Int64>;

implementation

uses
  System.Generics.Collections,
  System.SysUtils;

procedure CheckPartCount(const Count: Int64);
begin
  if Count > MaxPartCount then
    raise EFileSplit.CreateFmt('more than %d parts would be created', [MaxPartCount]);
end;

function PlanBySize(const FileSize, PartSize: Int64): TArray<Int64>;
begin
  if PartSize < 1 then
    raise EArgumentOutOfRangeException.Create('PartSize must be at least 1');
  var Count := FileSize div PartSize;
  var Rest := FileSize mod PartSize;
  if Rest > 0 then
    Inc(Count);
  CheckPartCount(Count);
  SetLength(Result, Integer(Count));
  for var I := 0 to High(Result) do
    Result[I] := PartSize;
  if Rest > 0 then
    Result[High(Result)] := Rest;
end;

function PlanByCount(const FileSize, Count: Int64): TArray<Int64>;
begin
  if Count < 1 then
    raise EArgumentOutOfRangeException.Create('Count must be at least 1');
  CheckPartCount(Count);
  if FileSize < Count then
    raise EFileSplit.CreateFmt('cannot split %d bytes into %d parts', [FileSize, Count]);
  SetLength(Result, Integer(Count));
  for var I := 0 to High(Result) do
  begin
    Result[I] := FileSize div Count;
    if I < FileSize mod Count then
      Inc(Result[I]);
  end;
end;

function PlanByPositions(const FileSize: Int64; const Positions: TArray<Int64>): TArray<Int64>;
begin
  CheckPartCount(Length(Positions) + 1);
  SetLength(Result, Length(Positions) + 1);
  var Start: Int64 := 0;
  for var I := 0 to High(Positions) do
  begin
    if (Positions[I] < 1) or (Positions[I] >= FileSize) then
      raise EFileSplit.CreateFmt(
        'position %d is not inside the file of %d bytes',
        [Positions[I], FileSize]
      );
    if Positions[I] <= Start then
      raise EFileSplit.CreateFmt(
        'position %d is not after the previous one (%d)',
        [Positions[I], Start]
      );
    Result[I] := Positions[I] - Start;
    Start := Positions[I];
  end;
  Result[High(Result)] := FileSize - Start;
end;

function PlanByLines(
  const Source: TStream;
  const LineCount: Int64;
  BufferSize: Integer
): TArray<Int64>;
begin
  if LineCount < 1 then
    raise EArgumentOutOfRangeException.Create('LineCount must be at least 1');
  var Sizes := TList<Int64>.Create;
  try
    var Buffer: TBytes;
    SetLength(Buffer, BufferSize);
    var PartSize: Int64 := 0;
    var Lines: Int64 := 0;
    var Count := Source.Read(Buffer, BufferSize);
    while Count > 0 do
    begin
      // Where the bytes not yet in PartSize start
      var Start := 0;
      for var I := 0 to Count - 1 do
        if Buffer[I] = 10 then
        begin
          Inc(Lines);
          if Lines = LineCount then
          begin
            Sizes.Add(PartSize + (I + 1 - Start));
            CheckPartCount(Sizes.Count);
            PartSize := 0;
            Lines := 0;
            Start := I + 1;
          end;
        end;
      Inc(PartSize, Count - Start);
      Count := Source.Read(Buffer, BufferSize);
    end;
    if PartSize > 0 then
      Sizes.Add(PartSize);
    CheckPartCount(Sizes.Count);
    Result := Sizes.ToArray;
  finally
    Sizes.Free;
  end;
end;

end.
