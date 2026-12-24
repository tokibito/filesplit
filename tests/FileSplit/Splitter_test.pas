unit FileSplit.Splitter_test;

interface

implementation

uses
  FileSplit.Joiner,
  FileSplit.Parts,
  FileSplit.Plans,
  FileSplit.Splitter,
  Puy.Testing,
  System.IOUtils,
  System.SysUtils;

// Runs Proc on an empty file system in memory
procedure InMemory(const Proc: TProc);
begin
  TFileSystem.Install(TMemoryFileSystem.Create('/work'));
  try
    Proc();
  finally
    TFileSystem.Uninstall;
  end;
end;

procedure Split(
  const Content: string;
  PartSize: Integer;
  const Options: TSplitOptions;
  BufferSize: Integer = DefaultBufferSize
);
begin
  TFile.WriteAllText('data.txt', Content);
  SplitFile('data.txt', 'data.txt', PlanBySize(Content.Length, PartSize), Options, BufferSize);
end;

procedure CheckFails(const Proc: TProc);
begin
  AssertRaises<EFileSplit>(
    procedure
    begin
      Proc();
    end
  );
end;

function Contents(const Names: TArray<string>): string;
begin
  Result := '';
  for var I := 0 to High(Names) do
  begin
    if I > 0 then
      Result := Result + '|';
    Result := Result + TFile.ReadAllText(Names[I]);
  end;
end;

[TestCase(0, 'dummy.000')]
[TestCase(12, 'dummy.012')]
[TestCase(1000, 'dummy.1000')]
procedure NamesParts(PartNumber: Integer; const Expected: string);
begin
  Assert(PartFileName('dummy', PartNumber) = Expected);
end;

[Test]
procedure NamesHaveTheSameLength;
begin
  Assert(PartFileNames('a', 1000, 0)[999] = 'a.999');
  Assert(PartFileNames('a', 1000, 1)[0] = 'a.0001');
  Assert(PartFileNames('a', 1001, 0)[1000] = 'a.1000');
end;

[TestCase('abcdefgh', 3, 1024, 'abc|def|gh')]
[TestCase('abc', 1, 1024, 'a|b|c')]
// Parts larger than the buffer, a multiple of it or not
[TestCase('abcdefghij', 4, 2, 'abcd|efgh|ij')]
[TestCase('abcdefghij', 5, 3, 'abcde|fghij')]
procedure SplitsAndJoins(
  const Content: string;
  PartSize, BufferSize: Integer;
  const Expected: string
);
begin
  InMemory(
    procedure
    begin
      var Options := Default(TSplitOptions);
      Options.Checksum := True;
      Split(Content, PartSize, Options, BufferSize);
      Assert(Contents(FindParts('data.txt')) = Expected);
      Assert(TFile.ReadAllText('data.txt') = Content);
      Assert(VerifyParts('data.txt', nil, BufferSize) = Content.Length);
      Assert(JoinFile('data.txt', 'joined.txt', False, True, nil, BufferSize) = Content.Length);
      Assert(TFile.ReadAllText('joined.txt') = Content);
    end
  );
end;

[Test]
procedure ReplacesOldPartsOnlyWithForce;
begin
  InMemory(
    procedure
    begin
      var Options := Default(TSplitOptions);
      Options.Checksum := True;
      Split('abcdef', 2, Options);
      // Not a part of the set
      TFile.WriteAllText('data.txt.2024', 'log');
      Options.Checksum := False;
      CheckFails(
        procedure
        begin
          Split('ABCDEF', 3, Options);
        end
      );
      Assert(TFile.ReadAllText('data.txt.000') = 'ab');
      Options.Force := True;
      Split('ABCDEF', 3, Options);
      Assert(TFile.ReadAllText('data.txt.001') = 'DEF');
      Assert(not FileExists('data.txt.002'));
      Assert(not HasChecksums('data.txt'));
      Assert(FileExists('data.txt.2024'));
    end
  );
end;

[Test]
procedure ResumesWithTheMissingParts;
begin
  InMemory(
    procedure
    begin
      var Options := Default(TSplitOptions);
      Split('abcdef', 2, Options);
      TFile.Delete('data.txt.001');
      var Log := '';
      Options.Resume := True;
      Options.Checksum := True;
      Options.OnPart :=
          procedure(const PartName: string; const Size: Int64; Kept: Boolean)
          begin
            Log := Log + PartName + ' ' + Kept.ToString + ';';
          end;
      Split('abcdef', 2, Options);
      Assert(Log.ToLower = 'data.txt.000 true;data.txt.001 false;data.txt.002 true;');
      Assert(VerifyParts('data.txt') = 6);

      // Another file with the same name: the old parts are not complete parts of it
      CheckFails(
        procedure
        begin
          Split('abcdXf', 2, Options);
        end
      );
      Options.Force := True;
      Split('abcdXf', 2, Options);
      Assert(Contents(FindParts('data.txt')) = 'ab|cd|Xf');
    end
  );
end;

[Test]
procedure DoesNotReplaceInputs;
begin
  InMemory(
    procedure
    begin
      TFile.WriteAllText('data.txt.000', 'input');
      var Options := Default(TSplitOptions);
      Options.Force := True;
      Options.Inputs := ['data.txt', './data.txt.000'];
      CheckFails(
        procedure
        begin
          Split('abcdef', 2, Options);
        end
      );
      Assert(TFile.ReadAllText('data.txt.000') = 'input');
    end
  );
end;

[Test]
procedure WritesScripts;
begin
  InMemory(
    procedure
    begin
      var Options := Default(TSplitOptions);
      Options.ShellScript := True;
      Options.BatchScript := True;
      Split('abcd', 2, Options);
      Assert(TFile.ReadAllText('data.txt.join.sh').Contains('cat ''./data.txt.001'' >> "$tmp"'));
      Assert(TFile.ReadAllText('data.txt.join.bat').Contains('+"data.txt.001" "'));
    end
  );
end;

[Test]
procedure DetectsDamagedAndMissingParts;
begin
  InMemory(
    procedure
    begin
      var Options := Default(TSplitOptions);
      Options.Checksum := True;
      Split('abcdef', 2, Options);
      var Join: TProc :=
          procedure
          begin
            JoinFile('data.txt', 'joined.txt', False, True);
          end;
      TFile.WriteAllText('data.txt.001', 'cX');
      CheckFails(Join);
      Assert(not FileExists('joined.txt'));
      Assert(not FileExists('joined.txt' + TempSuffix));
      TFile.WriteAllText('data.txt.001', 'cd');
      TFile.Delete('data.txt.002');
      CheckFails(Join);
      TFile.WriteAllText('data.txt.002', 'ef');
      TFile.Delete('data.txt.001');
      CheckFails(Join);
      TFile.WriteAllText('data.txt.001', 'cd');
      Join();
      // The output exists now
      CheckFails(Join);
    end
  );
end;

[Test]
procedure FindsBaseNames;
begin
  InMemory(
    procedure
    begin
      Assert(BaseNameOf('data.txt') = 'data.txt');
      Assert(BaseNameOf('data.txt.012') = 'data.txt');
      Assert(BaseNameOf('data.txt.12') = 'data.txt.12');
      Assert(BaseNameOf('data.txt.parts.sha256') = 'data.txt');
      Assert(BaseNameOf('log.2024') = 'log');
      TFile.WriteAllText('log.2024.000', 'a');
      Assert(BaseNameOf('log.2024') = 'log.2024');
    end
  );
end;

end.
