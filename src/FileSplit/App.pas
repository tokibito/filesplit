unit FileSplit.App;

interface

uses
  Puy.CommandLine,
  Puy.Serialization;

type
  [Help('Split files into numbered parts of a fixed size.')]
  TFileSplitArgs = record
    [Short('s'), Required, Help('Size of each part in bytes.')]
    Size: Int64;
    [Positional, Required, ArgName('file'), Help('Files to split.')]
    Files: TArray<string>;
  end;

// Splits every file of Args and returns the exit code of the program: 0 when all of them were
// split, 1 when one or more failed, 2 when the size is not positive.
function RunFileSplit(const Args: TFileSplitArgs): Integer;

implementation

uses
  FileSplit.Splitter,
  System.SysUtils;

function RunFileSplit(const Args: TFileSplitArgs): Integer;
begin
  if Args.Size < 1 then
  begin
    WriteLn(ErrOutput, 'error: --size must be at least 1');
    Exit(2);
  end;

  Result := 0;
  for var FileName in Args.Files do
  begin
    WriteLn('Split size: ', Args.Size);
    WriteLn('Target file: ', FileName);
    if not FileExists(FileName) then
    begin
      WriteLn(ErrOutput, 'error: ', FileName, ': target file does not exist');
      Result := 1;
      Continue;
    end;
    try
      SplitFile(
        FileName,
        Args.Size,
        procedure(PartName: string)
        begin
          WriteLn('Creating ', PartName, '...');
        end
      );
    except
      on E: Exception do
      begin
        WriteLn(ErrOutput, 'error: ', FileName, ': ', E.Message);
        Result := 1;
      end;
    end;
  end;
end;

end.
