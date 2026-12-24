unit FileSplit.Joiner;

interface

uses
  FileSplit.Parts,
  System.SysUtils;

// Whether the split of BaseName wrote its checksums.
function HasChecksums(const BaseName: string): Boolean;

// Joins the parts of BaseName into OutputName and returns its size. The file gets its name only
// when it is complete. With Verify, the parts and the whole are compared with the checksums,
// which must exist. EFileSplit is raised when they differ, when a part is missing, or when
// OutputName exists and Force is not set. OnPart is called before each part is read.
function JoinFile(
  const BaseName, OutputName: string;
  Force, Verify: Boolean;
  const OnPart: TProc<string> = nil;
  BufferSize: Integer = DefaultBufferSize
): Int64;

// Compares the parts of BaseName and the whole they make with the checksums, without writing
// anything, and returns the size of the whole. Raises EFileSplit when they differ.
function VerifyParts(
  const BaseName: string;
  const OnPart: TProc<string> = nil;
  BufferSize: Integer = DefaultBufferSize
): Int64;

implementation

uses
  System.Classes,
  System.Hash,
  System.IOUtils;

function HasChecksums(const BaseName: string): Boolean;
begin
  Result := FileExists(BaseName + ChecksumSuffix);
end;

// The hashes of the parts in order, then the one of the whole. They are matched by position, not
// by name, so that renamed parts can still be checked.
function ReadChecksums(const BaseName: string; PartCount: Integer): TArray<string>;
begin
  var FileName := BaseName + ChecksumSuffix;
  if not FileExists(FileName) then
    raise EFileSplit.CreateFmt('%s does not exist', [FileName]);
  var Count := 0;
  SetLength(Result, PartCount + 1);
  for var Line in TFile.ReadAllLines(FileName) do
    if Line <> '' then
    begin
      if (Line.Length < 67) or (Line.Substring(64, 2) <> '  ') then
        raise EFileSplit.CreateFmt('%s is not a valid checksum file', [FileName]);
      if Count <= PartCount then
        Result[Count] := Line.Substring(0, 64).ToLower;
      Inc(Count);
    end;
  if Count <> PartCount + 1 then
    raise EFileSplit.CreateFmt(
      'found %d parts, but %s lists %d',
      [PartCount, FileName, Count - 1]
    );
end;

// Reads the parts, writes them to Output unless it is nil, and checks them against Sums unless
// it is empty
function ReadParts(
  const PartNames, Sums: TArray<string>;
  const Output: TStream;
  const OnPart: TProc<string>;
  BufferSize: Integer
): Int64;
begin
  Result := 0;
  var Verify := Length(Sums) > 0;
  var Whole := THashSHA2.Create;
  var Buffer: TBytes;
  SetLength(Buffer, BufferSize);
  for var I := 0 to High(PartNames) do
  begin
    if Assigned(OnPart) then
      OnPart(PartNames[I]);
    var Hash := THashSHA2.Create;
    var Part := TFileStream.Create(PartNames[I], fmOpenRead);
    try
      var Count := Part.Read(Buffer, BufferSize);
      while Count > 0 do
      begin
        if Verify then
        begin
          Hash.Update(Buffer, Count);
          Whole.Update(Buffer, Count);
        end;
        if Output <> nil then
          Output.WriteBuffer(Buffer, Count);
        Inc(Result, Count);
        Count := Part.Read(Buffer, BufferSize);
      end;
    finally
      Part.Close;
    end;
    if Verify and (Hash.HashAsString <> Sums[I]) then
      raise EFileSplit.CreateFmt('%s is damaged: its checksum does not match', [PartNames[I]]);
  end;
  if Verify and (Whole.HashAsString <> Sums[High(Sums)]) then
    raise EFileSplit.Create('the checksum of the joined file does not match');
end;

function JoinFile(
  const BaseName, OutputName: string;
  Force, Verify: Boolean;
  const OnPart: TProc<string>;
  BufferSize: Integer
): Int64;
begin
  var PartNames := FindParts(BaseName);
  var Sums: TArray<string> := [];
  if Verify then
    Sums := ReadChecksums(BaseName, Length(PartNames));
  for var PartName in PartNames do
    if SamePath(PartName, OutputName) then
      raise EFileSplit.CreateFmt('%s is one of the parts', [OutputName]);
  if TDirectory.Exists(OutputName) then
    raise EFileSplit.CreateFmt('%s is a directory', [OutputName]);
  if FileExists(OutputName) and not Force then
    raise EFileSplit.CreateFmt('%s already exists (use --force to replace)', [OutputName]);

  var TempName := OutputName + TempSuffix;
  try
    var Output := TFileStream.Create(TempName, fmCreate);
    try
      Result := ReadParts(PartNames, Sums, Output, OnPart, BufferSize);
    finally
      Output.Close;
    end;
    if FileExists(OutputName) then
      TFile.Delete(OutputName);
    TFile.Move(TempName, OutputName);
  except
    DeleteFile(TempName);
    raise;
  end;
end;

function VerifyParts(
  const BaseName: string;
  const OnPart: TProc<string>;
  BufferSize: Integer
): Int64;
begin
  var PartNames := FindParts(BaseName);
  Result := ReadParts(
    PartNames,
    ReadChecksums(BaseName, Length(PartNames)),
    nil,
    OnPart,
    BufferSize
  );
end;

end.
