unit FileSplit.Splitter;

interface

uses
  System.SysUtils;

const
  DefaultBufferSize = 1024 * 1024;

// The name of a part: the original name followed by a number of at least three digits, from
// `.000`.
function PartFileName(const FileName: string; PartNumber: Integer): string;

// Splits a file into parts of PartSize bytes (the last one may be smaller), next to the
// original, and returns the number of parts. Existing parts are overwritten. An empty file has
// no parts. OnCreatePart is called with the name of each part before it is created.
function SplitFile(
  const FileName: string;
  PartSize: Int64;
  const OnCreatePart: TProc<string> = nil;
  BufferSize: Integer = DefaultBufferSize
): Integer;

implementation

uses
  System.Classes,
  System.Math;

function PartFileName(const FileName: string; PartNumber: Integer): string;
begin
  Result := Format('%s.%.3d', [FileName, PartNumber]);
end;

procedure CopyPart(
  const Source: TStream;
  const PartName: string;
  const PartSize: Int64;
  var Buffer: TBytes
);
begin
  var Part := TFileStream.Create(PartName, fmCreate);
  try
    var Remaining := PartSize;
    while Remaining > 0 do
    begin
      var Count := Integer(Min(Remaining, Int64(Length(Buffer))));
      Source.ReadBuffer(Buffer, Count);
      Part.WriteBuffer(Buffer, Count);
      Dec(Remaining, Count);
    end;
  finally
    Part.Close;
  end;
end;

function SplitFile(
  const FileName: string;
  PartSize: Int64;
  const OnCreatePart: TProc<string>;
  BufferSize: Integer
): Integer;
begin
  if PartSize < 1 then
    raise EArgumentOutOfRangeException.Create('PartSize must be at least 1');
  if BufferSize < 1 then
    raise EArgumentOutOfRangeException.Create('BufferSize must be at least 1');

  Result := 0;
  var Source := TFileStream.Create(FileName, fmOpenRead);
  try
    var Buffer: TBytes;
    SetLength(Buffer, BufferSize);
    var Remaining := Source.Size;
    while Remaining > 0 do
    begin
      var PartName := PartFileName(FileName, Result);
      if Assigned(OnCreatePart) then
        OnCreatePart(PartName);
      var Count := Min(Remaining, PartSize);
      CopyPart(Source, PartName, Count, Buffer);
      Dec(Remaining, Count);
      Inc(Result);
    end;
  finally
    Source.Close;
  end;
end;

end.
