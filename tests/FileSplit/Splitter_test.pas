unit FileSplit.Splitter_test;

interface

implementation

uses
  FileSplit.Splitter,
  Puy.Testing,
  System.IOUtils,
  System.SysUtils;

// Splits a file holding Content in memory and returns the contents of its parts, joined
// with '|'.
function SplitText(const Content: string; const PartSize: Int64; BufferSize: Integer): string;
begin
  Result := '';
  TFileSystem.Install(TMemoryFileSystem.Create('/work'));
  try
    TFile.WriteAllText('data.txt', Content);
    var Count := SplitFile('data.txt', PartSize, nil, BufferSize);
    for var I := 0 to Count - 1 do
    begin
      if I > 0 then
        Result := Result + '|';
      Result := Result + TFile.ReadAllText(PartFileName('data.txt', I));
    end;
    Assert(not FileExists(PartFileName('data.txt', Count)));
    Assert(TFile.ReadAllText('data.txt') = Content);
  finally
    TFileSystem.Uninstall;
  end;
end;

[TestCase(0, 'dummy.000')]
[TestCase(12, 'dummy.012')]
[TestCase(1000, 'dummy.1000')]
procedure NamesParts(PartNumber: Integer; const Expected: string);
begin
  Assert(PartFileName('dummy', PartNumber) = Expected);
end;

[TestCase('abcdefgh', 3, 1024, 'abc|def|gh')]
[TestCase('abcdef', 3, 1024, 'abc|def')]
[TestCase('abc', 10, 1024, 'abc')]
[TestCase('abc', 1, 1024, 'a|b|c')]
[TestCase('', 3, 1024, '')]
// Parts larger than the buffer, a multiple of it or not
[TestCase('abcdefghij', 4, 2, 'abcd|efgh|ij')]
[TestCase('abcdefghij', 5, 3, 'abcde|fghij')]
procedure SplitsContent(
  const Content: string;
  PartSize, BufferSize: Integer;
  const Expected: string
);
begin
  Assert(SplitText(Content, PartSize, BufferSize) = Expected);
end;

[Test]
procedure ReportsEachPart;
begin
  TFileSystem.Install(TMemoryFileSystem.Create('/work'));
  try
    TFile.WriteAllText('data.txt', 'abcde');
    var Names := '';
    var Count := SplitFile(
      'data.txt',
      2,
      procedure(PartName: string)
      begin
        Names := Names + PartName + ';';
      end
    );
    Assert(Count = 3);
    Assert(Names = 'data.txt.000;data.txt.001;data.txt.002;');
  finally
    TFileSystem.Uninstall;
  end;
end;

[TestCase(0)]
[TestCase(-1)]
procedure RejectsPartSize(PartSize: Integer);
begin
  AssertRaises<EArgumentOutOfRangeException>(
    procedure
    begin
      SplitFile('data.txt', PartSize);
    end
  );
end;

end.
