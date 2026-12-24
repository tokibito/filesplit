unit FileSplit.Sizes_test;

interface

implementation

uses
  FileSplit.Sizes,
  Puy.Testing,
  System.SysUtils;

[TestCase('1', 1)]
[TestCase('1000000', 1000000)]
[TestCase('10b', 10)]
[TestCase('3K', 3072)]
[TestCase('3kib', 3072)]
[TestCase('3KB', 3000)]
[TestCase('10 MB', 10000000)]
[TestCase('10M', 10485760)]
[TestCase('fd', 1457664)]
[TestCase('CD', 734003200)]
procedure ReadsSizes(const Text: string; Expected: Integer);
begin
  var Size: Int64;
  Assert(TryParseSize(Text, Size));
  Assert(Size = Expected);
end;

[Test]
procedure ReadsLargeSizes;
begin
  var Size: Int64;
  Assert(TryParseSize('fat32', Size));
  Assert(Size = 4294967295);
  Assert(TryParseSize('2T', Size));
  Assert(Size = 2199023255552);
  Assert(TryParseSize('9223372036854775807', Size));
  Assert(Size = High(Int64));
end;

[TestCase('')]
[TestCase('0')]
[TestCase('-1')]
[TestCase('M')]
[TestCase('1.5M')]
[TestCase('10X')]
[TestCase('10MX')]
[TestCase('10%')]
[TestCase('9223372036854775808')]
[TestCase('8388608T')]
procedure RejectsSizes(const Text: string);
begin
  Assert(not IsSize(Text));
end;

[Test]
procedure ReadsPositions;
begin
  var Positions := ParsePositions('10%, 1K,50%', 9999);
  Assert(Length(Positions) = 3);
  Assert(Positions[0] = 999);
  Assert(Positions[1] = 1024);
  Assert(Positions[2] = 4999);
  // A product that would not fit in Int64
  Assert(ParsePositions('50%', High(Int64))[0] = High(Int64) div 2);
end;

[TestCase('')]
[TestCase('10,')]
[TestCase('0%')]
[TestCase('100%')]
[TestCase('-5')]
procedure RejectsPositions(const Text: string);
begin
  Assert(not IsPositionList(Text));
end;

end.
