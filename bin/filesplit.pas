program Main;

uses
  FileSplit.App,
  Puy.CommandLine;

begin
  // Parse writes the help or the usage errors and ends the program by itself
  ExitCode := RunFileSplit(TCommandLine.Parse<TFileSplitArgs>);
end.
