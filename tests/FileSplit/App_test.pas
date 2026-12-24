unit FileSplit.App_test;

interface

implementation

uses
  FileSplit.App,
  Puy.CommandLine,
  Puy.Testing,
  System.IOUtils,
  System.SysUtils;

[Test]
procedure ParsesSizeAndFiles;
begin
  var Args: TFileSplitArgs;
  var Res: TCommandLineResult;
  Assert(TCommandLine.TryParse<TFileSplitArgs>(['-s', '1000', 'a.bin', 'b.bin'], Args, Res));
  Assert(Res.Outcome = TCommandLineOutcome.coOk);
  Assert(Args.Size = 1000);
  Assert(Length(Args.Files) = 2);
  Assert(Args.Files[0] = 'a.bin');
  Assert(Args.Files[1] = 'b.bin');
end;

procedure CheckRejected(const Arguments: TArray<string>);
begin
  var Args: TFileSplitArgs;
  var Res: TCommandLineResult;
  Assert(not TCommandLine.TryParse<TFileSplitArgs>(Arguments, Args, Res));
  Assert(Res.Outcome = TCommandLineOutcome.coError);
  Assert(Res.ExitCode = 2);
  Assert(Length(Args.Files) = 0);
end;

[Test]
procedure RejectsBadArguments;
begin
  CheckRejected([]);
  CheckRejected(['a.bin']);
  CheckRejected(['-s', '1000']);
  CheckRejected(['-s', 'abc', 'a.bin']);
  CheckRejected(['--unknown', '-s', '1000', 'a.bin']);
end;

function Run(const Size: Int64; const Files: TArray<string>): Integer;
begin
  var Args := Default(TFileSplitArgs);
  Args.Size := Size;
  Args.Files := Files;
  Result := RunFileSplit(Args);
end;

[Test]
procedure SplitsEveryFile;
begin
  TFileSystem.Install(TMemoryFileSystem.Create('/work'));
  try
    TFile.WriteAllText('a.txt', 'abc');
    TFile.WriteAllText('b.txt', 'de');
    Assert(Run(2, ['a.txt', 'b.txt']) = 0);
    Assert(TFile.ReadAllText('a.txt.000') = 'ab');
    Assert(TFile.ReadAllText('a.txt.001') = 'c');
    Assert(TFile.ReadAllText('b.txt.000') = 'de');
  finally
    TFileSystem.Uninstall;
  end;
end;

[Test]
procedure ContinuesAfterMissingFile;
begin
  TFileSystem.Install(TMemoryFileSystem.Create('/work'));
  try
    TFile.WriteAllText('b.txt', 'de');
    Assert(Run(2, ['missing.txt', 'b.txt']) = 1);
    Assert(TFile.ReadAllText('b.txt.000') = 'de');
  finally
    TFileSystem.Uninstall;
  end;
end;

[Test]
procedure RejectsZeroSize;
begin
  Assert(Run(0, ['a.txt']) = 2);
end;

end.
