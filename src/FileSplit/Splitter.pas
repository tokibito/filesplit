unit FileSplit.Splitter;

interface

uses
  FileSplit.Parts,
  System.SysUtils;

type
  TPartEvent = reference to procedure(const PartName: string; const Size: Int64; Kept: Boolean);

  TSplitOptions = record
    // The number of the first part, 0 or 1
    First: Integer;
    // Replace the files of an earlier split. Without it they are an error
    Force: Boolean;
    // Keep the existing parts that have the right contents already
    Resume: Boolean;
    // Write the SHA-256 of the parts and of the original file
    Checksum: Boolean;
    ShellScript: Boolean;
    BatchScript: Boolean;
    // Files that must not be replaced or deleted
    Inputs: TArray<string>;
    // Called before each part is written, or after it is found to be complete
    OnPart: TPartEvent;
  end;

// Splits a file into parts of the given sizes, whose sum must be the size of the file. The files
// are named BaseName and a suffix; the directory must exist. A part gets its name only when it is
// complete. Returns the names of the parts.
function SplitFile(
  const FileName, BaseName: string;
  const PartSizes: TArray<Int64>;
  const Options: TSplitOptions;
  BufferSize: Integer = DefaultBufferSize
): TArray<string>;

implementation

uses
  FileSplit.Scripts,
  System.Classes,
  System.Generics.Collections,
  System.Hash,
  System.IOUtils,
  System.Math;

// Decides what happens to the files that exist already, before anything is written
procedure PrepareTargets(
  const BaseName: string;
  const PartNames: TArray<string>;
  const Options: TSplitOptions
);
begin
  var Extras: TArray<string> := [];
  if Options.Checksum then
    Extras := Extras + [BaseName + ChecksumSuffix];
  if Options.ShellScript then
    Extras := Extras + [BaseName + ShellScriptSuffix];
  if Options.BatchScript then
    Extras := Extras + [BaseName + BatchScriptSuffix];
  var Planned := TDictionary<string, Boolean>.Create;
  var Existing := TList<string>.Create;
  var Unwanted := TList<string>.Create;
  try
    for var Name in PartNames + Extras do
      Planned.Add(Name, True);

    // Also the old files that are not planned: they would be taken for a part of the new set
    for var Name in PartNames + Extras do
    begin
      if TDirectory.Exists(Name) then
        raise EFileSplit.CreateFmt('%s is a directory', [Name]);
      if FileExists(Name) then
        Existing.Add(Name);
    end;
    for var Name in FindOldParts(BaseName) do
      if not Planned.ContainsKey(Name) then
        Existing.Add(Name);
    for var Suffix in ExtraSuffixes do
      if FileExists(BaseName + Suffix) and not Planned.ContainsKey(BaseName + Suffix) then
        Existing.Add(BaseName + Suffix);

    for var Name in Existing do
    begin
      for var Input in Options.Inputs do
        if SamePath(Name, Input) then
          raise EFileSplit.CreateFmt('%s would be replaced, but it is a file to split', [Name]);
      if not (Options.Resume and Planned.ContainsKey(Name)) then
        Unwanted.Add(Name);
    end;
    if (Unwanted.Count > 0) and not Options.Force then
      raise EFileSplit.CreateFmt('%s already exists (use --force to replace)', [Unwanted[0]]);
    for var Name in Unwanted do
      TFile.Delete(Name);
  finally
    Unwanted.Free;
    Existing.Free;
    Planned.Free;
  end;
end;

// Adds Size bytes of Source to Whole and returns their own hash
function HashPart(
  const Source: TStream;
  const Size: Int64;
  var Whole: THashSHA2;
  var Buffer: TBytes
): string;
begin
  var Hash := THashSHA2.Create;
  var Remaining := Size;
  while Remaining > 0 do
  begin
    var Count := Integer(Min(Remaining, Int64(Length(Buffer))));
    Source.ReadBuffer(Buffer, Count);
    Hash.Update(Buffer, Count);
    Whole.Update(Buffer, Count);
    Dec(Remaining, Count);
  end;
  Result := Hash.HashAsString;
end;

// Whether the file has the Size bytes of Source from its position. Moves the position.
function HasContents(
  const FileName: string;
  const Source: TStream;
  const Size: Int64;
  var Buffer: TBytes
): Boolean;
begin
  if TFile.GetSize(FileName) <> Size then
    Exit(False);
  var Existing := TFileStream.Create(FileName, fmOpenRead);
  try
    // Comparing hashes is several times faster than comparing the bytes in a loop
    var Unused := THashSHA2.Create;
    Result := HashPart(Existing, Size, Unused, Buffer) = HashPart(Source, Size, Unused, Buffer);
  finally
    Existing.Close;
  end;
end;

procedure WritePart(
  const Source: TStream;
  const PartName: string;
  const Size: Int64;
  var Buffer: TBytes
);
begin
  var TempName := PartName + TempSuffix;
  try
    var Part := TFileStream.Create(TempName, fmCreate);
    try
      var Remaining := Size;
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
    if FileExists(PartName) then
      TFile.Delete(PartName);
    TFile.Move(TempName, PartName);
  except
    DeleteFile(TempName);
    raise;
  end;
end;

function SplitFile(
  const FileName, BaseName: string;
  const PartSizes: TArray<Int64>;
  const Options: TSplitOptions;
  BufferSize: Integer
): TArray<string>;
begin
  if BufferSize < 1 then
    raise EArgumentOutOfRangeException.Create('BufferSize must be at least 1');

  Result := PartFileNames(BaseName, Length(PartSizes), Options.First);
  if Length(Result) = 0 then
    Exit;

  var PlainNames: TArray<string> := [];
  SetLength(PlainNames, Length(Result));
  for var I := 0 to High(Result) do
    PlainNames[I] := TPath.GetFileName(Result[I]);
  // Made first: a name that cannot be written in a script is an error before any change
  var PlainBase := TPath.GetFileName(BaseName);
  var Shell := '';
  if Options.ShellScript then
    Shell := ShellScript(PlainBase, PlainNames);
  var Batch := '';
  if Options.BatchScript then
    Batch := BatchScript(PlainBase, PlainNames);

  var Source := TFileStream.Create(FileName, fmOpenRead);
  try
    PrepareTargets(BaseName, Result, Options);
    var Buffer: TBytes;
    SetLength(Buffer, BufferSize);
    var Whole := THashSHA2.Create;
    // A line for each part and one for the whole
    var Sums: TArray<string> := [];
    SetLength(Sums, Length(Result) + 1);
    var Start: Int64 := 0;
    for var I := 0 to High(Result) do
    begin
      var Keep := False;
      if FileExists(Result[I]) then
      begin
        Keep := HasContents(Result[I], Source, PartSizes[I], Buffer);
        Source.Seek(Start, TSeekOrigin.soBeginning);
        if not Keep and not Options.Force then
          raise EFileSplit.CreateFmt(
            '%s exists with other contents (use --force to replace)',
            [Result[I]]
          );
      end;
      if Assigned(Options.OnPart) then
        Options.OnPart(Result[I], PartSizes[I], Keep);
      if not Keep then
        WritePart(Source, Result[I], PartSizes[I], Buffer);
      if Options.Checksum then
      begin
        Source.Seek(Start, TSeekOrigin.soBeginning);
        Sums[I] := HashPart(Source, PartSizes[I], Whole, Buffer) + '  ' + PlainNames[I];
      end;
      Inc(Start, PartSizes[I]);
      Source.Seek(Start, TSeekOrigin.soBeginning);
    end;
    if Options.Checksum then
    begin
      Sums[High(Sums)] := Whole.HashAsString + '  ' + PlainBase;
      TFile.WriteAllText(BaseName + ChecksumSuffix, string.Join(#10, Sums) + #10);
    end;
    if Options.ShellScript then
      TFile.WriteAllText(BaseName + ShellScriptSuffix, Shell);
    if Options.BatchScript then
      TFile.WriteAllText(BaseName + BatchScriptSuffix, Batch);
  finally
    Source.Close;
  end;
end;

end.
