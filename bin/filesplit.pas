program Main;

uses
  FileSplit.App,
  Puy.CommandLine;

begin
  // Parse writes the help or the usage errors and ends the program by itself
  var Command := TCommandLine.Parse<TFileSplitCommand>(WithDefaultCommand(TCommandLine.Arguments));
  ExitCode := Command.Run;
end.
