unit FileSplit.Plans_test;

interface

implementation

uses
  FileSplit.Parts,
  FileSplit.Plans,
  Puy.Testing,
  System.Classes,
  System.IOUtils,
  System.SysUtils;

function Joined(const Sizes: TArray<Int64>): string;
begin
  Result := '';
  for var Size in Sizes do
  begin
    if Result <> '' then
      Result := Result + ',';
    Result := Result + Size.ToString;
  end;
end;

[TestCase(8, 3, '3,3,2')]
[TestCase(6, 3, '3,3')]
[TestCase(3, 10, '3')]
[TestCase(0, 3, '')]
procedure PlansBySize(FileSize, PartSize: Integer; const Expected: string);
begin
  Assert(Joined(PlanBySize(FileSize, PartSize)) = Expected);
end;

[TestCase(10, 2, '5,5')]
[TestCase(11, 3, '4,4,3')]
[TestCase(3, 3, '1,1,1')]
[TestCase(5, 1, '5')]
procedure PlansByCount(FileSize, Count: Integer; const Expected: string);
begin
  Assert(Joined(PlanByCount(FileSize, Count)) = Expected);
end;

[Test]
procedure PlansByPositions;
begin
  Assert(Joined(PlanByPositions(10, [3])) = '3,7');
  Assert(Joined(PlanByPositions(10, [1, 9])) = '1,8,1');
end;

[TestCase('a'#10'bb'#10'ccc'#10, 2, '5,4')]
[TestCase('a'#10'bb'#10'ccc', 1, '2,3,3')]
[TestCase(#10#10#10, 2, '2,1')]
[TestCase('abc', 5, '3')]
[TestCase('', 1, '')]
procedure PlansByLines(const Content: string; LineCount: Integer; const Expected: string);
begin
  TFileSystem.Install(TMemoryFileSystem.Create('/work'));
  try
    TFile.WriteAllText('data.txt', Content);
    // Lines inside, across and at the end of a buffer
    for var BufferSize := 1 to 6 do
    begin
      var Source := TFile.OpenRead('data.txt');
      try
        Assert(Joined(PlanByLines(Source, LineCount, BufferSize)) = Expected);
      finally
        Source.Close;
      end;
    end;
  finally
    TFileSystem.Uninstall;
  end;
end;

[Test]
procedure RejectsImpossiblePlans;
begin
  AssertRaises<EFileSplit>(
    procedure
    begin
      PlanByCount(2, 3);
    end
  );
  AssertRaises<EFileSplit>(
    procedure
    begin
      PlanBySize(MaxPartCount + 1, 1);
    end
  );
  AssertRaises<EFileSplit>(
    procedure
    begin
      PlanByPositions(10, [10]);
    end
  );
  AssertRaises<EFileSplit>(
    procedure
    begin
      PlanByPositions(10, [5, 5]);
    end
  );
end;

end.
