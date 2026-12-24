unit FileSplit.App;

interface

uses
  Puy.CommandLine,
  Puy.Serialization;

type
  TSplitCommand = class;
  TJoinCommand = class;
  TVerifyCommand = class;

  [Help('Split files into numbered parts and join them again.')]
  [Version('0.2.0')]
  [SerialSubtypes(TSplitCommand, TJoinCommand, TVerifyCommand)]
  TFileSplitCommand = class(TRefObject)
  public
    // Runs the command and returns the exit code of the program: 0 when all files were processed,
    // 1 when one or more failed, 2 when the arguments are not valid.
    function Run: Integer; virtual;
  end;

  // What the script that joins the parts runs on
  TScriptKind = (sh, bat, all);

  [Help('Split files by size (-s), number of parts (-n), position (--at) or lines (-l).')]
  [SerialTypeName('split')]
  TSplitCommand = class(TFileSplitCommand)
  public
    [Short('s'), Help('Size of each part: bytes, 10M, 700MB, fd, cd, dvd, bd or fat32.')]
    Size: Nullable<string>;
    [Short('n'), Help('Number of parts, all of the same size.')]
    Number: Nullable<Int64>;
    [ValueName('POS'), Help('Split in two at a position: 10M or 50%. More positions: 10%,50%.')]
    At: Nullable<string>;
    [Short('l'), Help('Number of lines in each part.')]
    Lines: Nullable<Int64>;
    [Short('o'), ValueName('DIR'), Help('Directory for the parts (default: next to the file).')]
    Output: string;
    [ValueName('NUMBER'), Help('Number of the first part, 0 or 1 (default: 0).')]
    Start: Integer;
    [Short('c'), Help('Also write SHA-256 checksums, which join and verify use.')]
    Checksum: Boolean;
    [ValueName('KIND'), Help('Also write a script that joins the parts: sh, bat or all.')]
    Script: Nullable<TScriptKind>;
    [Short('r'), Help('Continue an interrupted split: keep the parts that are complete.')]
    Resume: Boolean;
    [Short('f'), Help('Replace the files of an earlier split.')]
    Force: Boolean;
    [Help('Only show the parts that would be created.')]
    DryRun: Boolean;
    [Short('q'), Help('Print errors only.')]
    Quiet: Boolean;
    [Positional, Required, ArgName('file'), Help('Files to split.')]
    Files: TArray<string>;
    function Run: Integer; override;
  private
    function CheckArguments: string;
    function PlanParts(const FileName: string): TArray<Int64>;
    procedure Split(const FileName: string);
  end;

  [Help('Join parts into the original file, checking them when there are checksums.')]
  [SerialTypeName('join')]
  TJoinCommand = class(TFileSplitCommand)
  public
    [
      Short('o'),
      ValueName('PATH'),
      Help('File or directory to write to (default: next to the parts).')
    ]
    Output: string;
    [Short('f'), Help('Replace an existing file.')]
    Force: Boolean;
    [Help('Do not check the checksums.')]
    NoVerify: Boolean;
    [Short('q'), Help('Print errors only.')]
    Quiet: Boolean;
    [Positional, Required, ArgName('file'), Help('Any part, or the name of the original file.')]
    Files: TArray<string>;
    function Run: Integer; override;
  private
    procedure Join(const BaseName: string);
  end;

  [Help('Check parts against the checksums of split --checksum, without joining them.')]
  [SerialTypeName('verify')]
  TVerifyCommand = class(TFileSplitCommand)
  public
    [Short('q'), Help('Print errors only.')]
    Quiet: Boolean;
    [Positional, Required, ArgName('file'), Help('Any part, or the name of the original file.')]
    Files: TArray<string>;
    function Run: Integer; override;
  end;

// Adds the split command to arguments that start with an option of it, as in version 0.1.0
// (`filesplit -s 1000 data.bin`).
function WithDefaultCommand(const Arguments: TArray<string>): TArray<string>;

implementation

uses
  FileSplit.Joiner,
  FileSplit.Parts,
  FileSplit.Plans,
  FileSplit.Sizes,
  FileSplit.Splitter,
  System.Classes,
  System.IOUtils,
  System.SysUtils;

function WithDefaultCommand(const Arguments: TArray<string>): TArray<string>;
begin
  Result := Arguments;
  if (Length(Arguments) = 0) or not Arguments[0].StartsWith('-') then
    Exit;
  var First := Arguments[0];
  if (First <> '-h') and (First <> '--help') and (First <> '-V') and (First <> '--version') then
    Result := ['split'] + Arguments;
end;

procedure PrintError(const Message: string);
begin
  WriteLn(ErrOutput, 'error: ', Message);
end;

function UsageError(const Message: string): Integer;
begin
  PrintError(Message);
  Result := 2;
end;

// Calls Proc for each file. One that fails does not keep the others from being processed.
function ForEachFile(const Files: TArray<string>; const Proc: TProc<string>): Integer;
begin
  Result := 0;
  for var FileName in Files do
    try
      Proc(FileName);
    except
      on E: Exception do
      begin
        PrintError(FileName + ': ' + E.Message);
        Result := 1;
      end;
    end;
end;

// The original names for the given parts, each of them once, so that `data.bin.*` can be given
function BaseNames(const Files: TArray<string>): TArray<string>;
begin
  Result := [];
  for var FileName in Files do
  begin
    var BaseName := BaseNameOf(FileName);
    var Known := False;
    for var Name in Result do
      Known := Known or SamePath(Name, BaseName);
    if not Known then
      Result := Result + [BaseName];
  end;
end;

{ TFileSplitCommand }

function TFileSplitCommand.Run: Integer;
begin
  WriteLn(ErrOutput, TCommandLine.Help<TFileSplitCommand>);
  Result := 2;
end;

{ TSplitCommand }

// The message for arguments that are not valid, or an empty string
function TSplitCommand.CheckArguments: string;
begin
  var Methods := 0;
  var Given: TArray<Boolean> := [Size.HasValue, Number.HasValue, At.HasValue, Lines.HasValue];
  for var IsGiven in Given do
    if IsGiven then
      Inc(Methods);
  if Methods <> 1 then
    Exit('give one of --size, --number, --at and --lines');

  if Size.HasValue and not IsSize(Size.Value) then
    Exit('invalid --size: ' + Size.Value);
  if Number.HasValue and ((Number.Value < 1) or (Number.Value > MaxPartCount)) then
    Exit(Format('--number must be from 1 to %d', [MaxPartCount]));
  if At.HasValue and not IsPositionList(At.Value) then
    Exit('invalid --at: ' + At.Value);
  if Lines.HasValue and (Lines.Value < 1) then
    Exit('--lines must be at least 1');
  if (Start < 0) or (Start > 1) then
    Exit('--start must be 0 or 1');
  Result := '';
end;

function TSplitCommand.PlanParts(const FileName: string): TArray<Int64>;
begin
  var FileSize := TFile.GetSize(FileName);
  if Size.HasValue then
  begin
    var PartSize: Int64;
    TryParseSize(Size.Value, PartSize);
    Exit(PlanBySize(FileSize, PartSize));
  end;
  if Number.HasValue then
    Exit(PlanByCount(FileSize, Number.Value));
  if At.HasValue then
    Exit(PlanByPositions(FileSize, ParsePositions(At.Value, FileSize)));
  var Source := TFileStream.Create(FileName, fmOpenRead);
  try
    Result := PlanByLines(Source, Lines.Value);
  finally
    Source.Close;
  end;
end;

procedure TSplitCommand.Split(const FileName: string);
begin
  if not FileExists(FileName) then
    raise EFileSplit.Create('file does not exist');
  var BaseName := FileName;
  if Output <> '' then
    BaseName := TPath.Combine(Output, TPath.GetFileName(FileName));

  var Sizes := PlanParts(FileName);
  if DryRun or not Quiet then
    WriteLn(FileName, ': ', TFile.GetSize(FileName), ' bytes, ', Length(Sizes), ' parts');
  if DryRun then
  begin
    var Names := PartFileNames(BaseName, Length(Sizes), Start);
    for var I := 0 to High(Names) do
      WriteLn('  ', Names[I], ' (', Sizes[I], ' bytes)');
    Exit;
  end;

  if Output <> '' then
    ForceDirectories(Output);
  var Options := Default(TSplitOptions);
  Options.First := Start;
  Options.Force := Force;
  Options.Resume := Resume;
  Options.Checksum := Checksum;
  if Script.HasValue then
  begin
    Options.ShellScript := Script.Value <> TScriptKind.bat;
    Options.BatchScript := Script.Value <> TScriptKind.sh;
  end;
  Options.Inputs := Files;
  if not Quiet then
    Options.OnPart :=
        procedure(const PartName: string; const Size: Int64; Kept: Boolean)
        begin
          if Kept then
            WriteLn('Keeping ', PartName, ' (', Size, ' bytes)')
          else
            WriteLn('Creating ', PartName, ' (', Size, ' bytes)');
        end;
  SplitFile(FileName, BaseName, Sizes, Options);
end;

function TSplitCommand.Run: Integer;
begin
  var Message := CheckArguments;
  if Message <> '' then
    Exit(UsageError(Message));
  if Output <> '' then
    for var I := 0 to High(Files) do
      for var J := I + 1 to High(Files) do
        if SamePath(
          TPath.Combine(Output, TPath.GetFileName(Files[I])),
          TPath.Combine(Output, TPath.GetFileName(Files[J]))
        ) then
          Exit(UsageError('two files have the same name: ' + Files[I] + ' and ' + Files[J]));
  Result := ForEachFile(
    Files,
    procedure(FileName: string)
    begin
      Split(FileName);
    end
  );
end;

{ TJoinCommand }

procedure TJoinCommand.Join(const BaseName: string);
begin
  var OutputName := BaseName;
  if Output <> '' then
  begin
    OutputName := Output;
    if TDirectory.Exists(Output) then
      OutputName := TPath.Combine(Output, TPath.GetFileName(BaseName));
  end;
  var Verify := HasChecksums(BaseName) and not NoVerify;
  var OnPart: TProc<string> := nil;
  if not Quiet then
    OnPart :=
        procedure(PartName: string)
        begin
          WriteLn('Reading ', PartName);
        end;
  var Size := JoinFile(BaseName, OutputName, Force, Verify, OnPart);
  if not Quiet then
  begin
    var Note := '';
    if Verify then
      Note := ', verified';
    WriteLn('Created ', OutputName, ' (', Size, ' bytes', Note, ')');
  end;
end;

function TJoinCommand.Run: Integer;
begin
  var Names := BaseNames(Files);
  if (Length(Names) > 1) and (Output <> '') and not TDirectory.Exists(Output) then
    Exit(UsageError('--output must be an existing directory to join more than one file'));
  Result := ForEachFile(
    Names,
    procedure(BaseName: string)
    begin
      Join(BaseName);
    end
  );
end;

{ TVerifyCommand }

function TVerifyCommand.Run: Integer;
begin
  Result := ForEachFile(
    BaseNames(Files),
    procedure(BaseName: string)
    begin
      var Size := VerifyParts(BaseName);
      if not Quiet then
        WriteLn(BaseName, ': OK (', Size, ' bytes)');
    end
  );
end;

end.
