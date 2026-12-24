unit FileSplit.App_test;

interface

implementation

uses
  FileSplit.App,
  Puy.CommandLine,
  Puy.Testing,
  System.IOUtils,
  System.SysUtils;

// Runs the program with the arguments, separated by spaces, and returns its exit code
function Run(const Line: string): Integer;
begin
  var Arguments: TArray<string> := [];
  if Line <> '' then
    Arguments := Line.Split([' ']);
  var Command: TFileSplitCommand;
  var Res: TCommandLineResult;
  if TCommandLine.TryParse<TFileSplitCommand>(WithDefaultCommand(Arguments), Command, Res) then
    Result := Command.Run
  else
    Result := Res.ExitCode;
end;

[TestCase('')]
[TestCase('unknown a.txt')]
[TestCase('split a.txt')]
[TestCase('split -s 3')]
[TestCase('split -s 0 a.txt')]
[TestCase('split -s 3 -n 2 a.txt')]
[TestCase('split -n 0 a.txt')]
[TestCase('split -l 0 a.txt')]
[TestCase('split --at 100% a.txt')]
[TestCase('split -n 2 --start 2 a.txt')]
[TestCase('split -n 2 --script zsh a.txt')]
[TestCase('split -n 2 -o out x/a.txt y/a.txt')]
[TestCase('join a.000 b.000 -o joined')]
[TestCase('verify')]
procedure RejectsArguments(const Line: string);
begin
  Assert(Run(Line) = 2);
end;

[TestCase('--help')]
[TestCase('--version')]
[TestCase('split -h')]
procedure ShowsHelp(const Line: string);
begin
  Assert(Run(Line) = 0);
end;

[TestCase('split -s 4 a.txt', 'abcd|efgh|ij')]
[TestCase('split -n 3 a.txt', 'abcd|efg|hij')]
[TestCase('split --at 20% a.txt', 'ab|cdefghij')]
[TestCase('split --at 1,50% a.txt', 'a|bcde|fghij')]
[TestCase('split -l 1 a.txt', 'abcdefghij')]
[TestCase('-s 5 a.txt', 'abcde|fghij')]
procedure Splits(const Line, Expected: string);
begin
  TFileSystem.Install(TMemoryFileSystem.Create('/work'));
  try
    TFile.WriteAllText('a.txt', 'abcdefghij');
    Assert(Run(Line + ' --dry-run') = 0);
    Assert(not FileExists('a.txt.000'));
    Assert(Run(Line) = 0);
    var Parts := Expected.Split(['|']);
    for var I := 0 to High(Parts) do
      Assert(TFile.ReadAllText('a.txt.00' + I.ToString) = Parts[I]);
    Assert(not FileExists('a.txt.00' + Length(Parts).ToString));
  finally
    TFileSystem.Uninstall;
  end;
end;

[Test]
procedure SplitsVerifiesAndJoins;
begin
  TFileSystem.Install(TMemoryFileSystem.Create('/work'));
  try
    TFile.WriteAllText('a.txt', 'abcdefghij');
    Assert(Run('split -n 3 -c --start 1 -o out/parts a.txt') = 0);
    Assert(TFile.ReadAllText('out/parts/a.txt.001') = 'abcd');
    Assert(Run('verify out/parts/a.txt.002') = 0);
    // All parts of one file, as a shell expands `a.txt.*`
    Assert(
      Run(
        'join out/parts/a.txt.001 out/parts/a.txt.002 out/parts/a.txt.003 out/parts/a.txt.parts.sha256'
      ) = 0
    );
    Assert(TFile.ReadAllText('out/parts/a.txt') = 'abcdefghij');
    Assert(Run('join out/parts/a.txt') = 1);
    Assert(Run('join -f out/parts/a.txt') = 0);
    Assert(Run('join -o out out/parts/a.txt') = 0);
    Assert(TFile.ReadAllText('out/a.txt') = 'abcdefghij');
  finally
    TFileSystem.Uninstall;
  end;
end;

[Test]
procedure ContinuesAfterFailedFile;
begin
  TFileSystem.Install(TMemoryFileSystem.Create('/work'));
  try
    TFile.WriteAllText('b.txt', 'abc');
    Assert(Run('split -s 2 missing.txt b.txt') = 1);
    Assert(TFile.ReadAllText('b.txt.000') = 'ab');
    Assert(TFile.ReadAllText('b.txt.001') = 'c');
  finally
    TFileSystem.Uninstall;
  end;
end;

end.
