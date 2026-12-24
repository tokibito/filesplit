unit FileSplit.Sizes;

interface

// Reads a size in bytes: a number with an optional unit, or the name of a medium. K, M, G and T
// (also KiB, MiB, ...) are powers of 1024 and KB, MB, GB and TB are powers of 1000, as in
// split(1). The names are fd, cd, dvd, bd and fat32. The case does not matter. Returns False
// when Text is not a size of at least 1 byte.
function TryParseSize(const Text: string; out Size: Int64): Boolean;

// Whether TryParseSize can read Text.
function IsSize(const Text: string): Boolean;

// Checks a comma separated list of positions, each a size or a percentage from 1% to 99%.
function IsPositionList(const Text: string): Boolean;

// The positions of a list in a file of FileSize bytes, in the order of the list. Raises
// EArgumentException when Text is not such a list.
function ParsePositions(const Text: string; const FileSize: Int64): TArray<Int64>;

implementation

uses
  System.SysUtils;

function TryParseDigits(const Text: string; out Value: Int64): Boolean;
begin
  Value := 0;
  if Text = '' then
    Exit(False);
  for var C in Text do
    if (C < '0') or (C > '9') then
      Exit(False);
  Result := Int64.TryParse(Text, Value);
end;

function TryMediumSize(const Name: string; out Size: Int64): Boolean;
begin
  Size := 0;
  Result := True;
  if Name = 'FD' then
    // The data area of a 1.44 MB floppy disk with FAT12
    Size := 1457664
  else if Name = 'CD' then
    // A 700 MB CD-R, less some room for the file system
    Size := 700 * 1024 * 1024
  else if Name = 'DVD' then
    Size := 4700000000
  else if Name = 'BD' then
    Size := 25000000000
  else if Name = 'FAT32' then
    // The largest file FAT32 can hold
    Size := 4294967295
  else
    Result := False;
end;

function TryUnitSize(const Name: string; out Size: Int64): Boolean;
begin
  Size := 1;
  if (Name = '') or (Name = 'B') then
    Exit(True);
  var Power := Pos(Name.Substring(0, 1), 'KMGT');
  if Power = 0 then
    Exit(False);
  var Base: Int64 := 1024;
  var Suffix := Name.Substring(1);
  if Suffix = 'B' then
    Base := 1000
  else if (Suffix <> '') and (Suffix <> 'IB') then
    Exit(False);
  for var I := 1 to Power do
    Size := Size * Base;
  Result := True;
end;

function TryParseSize(const Text: string; out Size: Int64): Boolean;
begin
  var Upper := Text.Trim.ToUpper;
  if TryMediumSize(Upper, Size) then
    Exit(True);

  var Digits := 0;
  while (Digits < Upper.Length) and (Upper.Chars[Digits] >= '0') and (Upper.Chars[Digits] <= '9') do
    Inc(Digits);
  var Number: Int64;
  var UnitSize: Int64;
  Result := TryParseDigits(Upper.Substring(0, Digits), Number) and
      TryUnitSize(Upper.Substring(Digits).Trim, UnitSize) and
      (Number >= 1) and
      (Number <= High(Int64) div UnitSize);
  if Result then
    Size := Number * UnitSize
  else
    Size := 0;
end;

function IsSize(const Text: string): Boolean;
begin
  var Size: Int64;
  Result := TryParseSize(Text, Size) and (Size >= 1);
end;

function TryParsePosition(
  const Text: string;
  const FileSize: Int64;
  out Position: Int64
): Boolean;
begin
  var Trimmed := Text.Trim;
  if not Trimmed.EndsWith('%') then
    Exit(TryParseSize(Trimmed, Position));
  var Percent: Int64;
  Result := TryParseDigits(Trimmed.Substring(0, Trimmed.Length - 1), Percent) and
      (Percent >= 1) and
      (Percent <= 99);
  if Result then
    // Divided first, so that the product cannot overflow
    Position := FileSize div 100 * Percent + FileSize mod 100 * Percent div 100
  else
    Position := 0;
end;

function IsPositionList(const Text: string): Boolean;
begin
  var Position: Int64;
  for var Item in Text.Split([',']) do
    if not TryParsePosition(Item, 0, Position) or (Position < 0) then
      Exit(False);
  Result := Text <> '';
end;

function ParsePositions(const Text: string; const FileSize: Int64): TArray<Int64>;
begin
  Result := [];
  for var Item in Text.Split([',']) do
  begin
    var Position: Int64;
    if not TryParsePosition(Item, FileSize, Position) then
      raise EArgumentException.Create('invalid position: ' + Item);
    Result := Result + [Position];
  end;
end;

end.
