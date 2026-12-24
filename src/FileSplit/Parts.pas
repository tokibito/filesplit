unit FileSplit.Parts;

interface

uses
  System.SysUtils;

const
  DefaultBufferSize = 1024 * 1024;
  MinDigits = 3;
  // The suffixes of the files written along with the parts, and of a file not yet complete
  ChecksumSuffix = '.parts.sha256';
  ShellScriptSuffix = '.join.sh';
  BatchScriptSuffix = '.join.bat';
  TempSuffix = '.filesplit-tmp';
  ExtraSuffixes: array[0..2] of string = (ChecksumSuffix, ShellScriptSuffix, BatchScriptSuffix);

type
  // An error the user can do something about; the message is shown as it is
  EFileSplit = class(Exception);

// The name of a part: BaseName followed by a number of at least Digits digits, as `.000`.
function PartFileName(
  const BaseName: string;
  PartNumber: Integer;
  Digits: Integer = MinDigits
): string;

// The names of Count parts numbered from First. All numbers have the same length, so that the
// names sort in the order of the parts.
function PartFileNames(const BaseName: string; Count, First: Integer): TArray<string>;

// The existing parts of BaseName that an earlier split left: the ones numbered without a gap
// from 0 or 1.
function FindOldParts(const BaseName: string): TArray<string>;

// The parts of BaseName in order. Raises EFileSplit when there are none, or when one is missing
// before the last one.
function FindParts(const BaseName: string): TArray<string>;

// The name of the original file, given that name, or the name of one of its parts or of a file
// written along with them.
function BaseNameOf(const FileName: string): string;

// Whether both names stand for the same path. Links are not followed.
function SamePath(const Left, Right: string): Boolean;

implementation

uses
  System.Generics.Collections,
  System.IOUtils;

const
  MaxDigits = 9;

function PartFileName(const BaseName: string; PartNumber: Integer; Digits: Integer): string;
begin
  Result := BaseName + '.' + PartNumber.ToString.PadLeft(Digits, '0');
end;

function PartFileNames(const BaseName: string; Count, First: Integer): TArray<string>;
begin
  var Digits := (First + Count - 1).ToString.Length;
  if Digits < MinDigits then
    Digits := MinDigits;
  SetLength(Result, Count);
  for var I := 0 to Count - 1 do
    Result[I] := PartFileName(BaseName, First + I, Digits);
end;

function FindOldParts(const BaseName: string): TArray<string>;
begin
  var Names := TList<string>.Create;
  try
    for var Digits := MinDigits to MaxDigits do
    begin
      var Number := 0;
      if not FileExists(PartFileName(BaseName, 0, Digits)) then
        Number := 1;
      while FileExists(PartFileName(BaseName, Number, Digits)) do
      begin
        Names.Add(PartFileName(BaseName, Number, Digits));
        Inc(Number);
      end;
    end;
    Result := Names.ToArray;
  finally
    Names.Free;
  end;
end;

// The number of a suffix such as `.012`, or -1
function PartNumberOf(const Suffix: string): Integer;
begin
  if (Suffix.Length <= MinDigits) or (Suffix.Length > MaxDigits + 1) or
      (Suffix.Chars[0] <> '.') then
    Exit(-1);
  Result := 0;
  for var I := 1 to Suffix.Length - 1 do
  begin
    if (Suffix.Chars[I] < '0') or (Suffix.Chars[I] > '9') then
      Exit(-1);
    Result := Result * 10 + (Ord(Suffix.Chars[I]) - Ord('0'));
  end;
end;

function SameName(const Left, Right: string): Boolean;
begin
  if TPath.DirectorySeparatorChar = '\' then
    Result := SameText(Left, Right)
  else
    Result := Left = Right;
end;

function SamePath(const Left, Right: string): Boolean;
begin
  Result := SameName(TPath.GetFullPath(Left), TPath.GetFullPath(Right));
end;

function FindParts(const BaseName: string): TArray<string>;
begin
  var Directory := TPath.GetDirectoryName(BaseName);
  var Name := TPath.GetFileName(BaseName);
  var Listed := Directory;
  if Listed = '' then
    Listed := '.';

  var Parts := TDictionary<Integer, string>.Create;
  try
    var Last := -1;
    if TDirectory.Exists(Listed) then
      for var Path in TDirectory.GetFiles(Listed) do
      begin
        var FileName := TPath.GetFileName(Path);
        if (FileName.Length <= Name.Length) or
            not SameName(FileName.Substring(0, Name.Length), Name) then
          Continue;
        var Number := PartNumberOf(FileName.Substring(Name.Length));
        if Number < 0 then
          Continue;
        if Parts.ContainsKey(Number) then
          raise EFileSplit.CreateFmt(
            'two files have the same part number: %s and %s',
            [Parts[Number], FileName]
          );
        Parts.Add(Number, FileName);
        if Number > Last then
          Last := Number;
      end;
    if Last < 0 then
      raise EFileSplit.Create('no parts found');

    var First := 0;
    if not Parts.ContainsKey(0) then
      First := 1;
    var Names := TList<string>.Create;
    try
      for var Number := First to Last do
      begin
        if not Parts.ContainsKey(Number) then
          raise EFileSplit.CreateFmt('part number %d is missing', [Number]);
        Names.Add(TPath.Combine(Directory, Parts[Number]));
      end;
      Result := Names.ToArray;
    finally
      Names.Free;
    end;
  finally
    Parts.Free;
  end;
end;

function BaseNameOf(const FileName: string): string;
begin
  // The original name may itself end like a part, as `log.2024` does
  if Length(FindOldParts(FileName)) > 0 then
    Exit(FileName);
  for var Extra in ExtraSuffixes do
    if FileName.EndsWith(Extra) then
      Exit(FileName.Substring(0, FileName.Length - Extra.Length));
  var Suffix := TPath.GetExtension(FileName);
  if PartNumberOf(Suffix) >= 0 then
    Result := FileName.Substring(0, FileName.Length - Suffix.Length)
  else
    Result := FileName;
end;

end.
