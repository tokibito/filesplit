unit FileSplit.Scripts;

interface

// Scripts that join the parts without filesplit. They work in their own directory, do not
// overwrite an existing file, and take the names without a directory.

// For sh, on Linux and macOS.
function ShellScript(const Name: string; const PartNames: TArray<string>): string;

// For cmd, on Windows. Raises EFileSplit when a name cannot be written in a batch file.
function BatchScript(const Name: string; const PartNames: TArray<string>): string;

implementation

uses
  FileSplit.Parts,
  System.SysUtils;

function ShellQuote(const Name: string): string;
begin
  // `./` keeps a name that starts with `-` from being an option
  Result := '''./' + Name.Replace('''', '''\''''') + '''';
end;

function ShellScript(const Name: string; const PartNames: TArray<string>): string;
begin
  var Script := TStringBuilder.Create;
  try
    Script.Append('#!/bin/sh'#10);
    Script.Append('set -e'#10);
    Script.Append('cd "$(dirname "$0")"'#10);
    Script.Append('out=' + ShellQuote(Name) + #10);
    Script.Append('tmp=' + ShellQuote(Name + TempSuffix) + #10);
    Script.Append('if [ -e "$out" ]; then'#10);
    Script.Append('  echo "error: $out already exists" >&2'#10);
    Script.Append('  exit 1'#10);
    Script.Append('fi'#10);
    Script.Append('trap ''rm -f "$tmp"'' EXIT'#10);
    Script.Append(': > "$tmp"'#10);
    for var PartName in PartNames do
      Script.Append('cat ' + ShellQuote(PartName) + ' >> "$tmp"'#10);
    Script.Append('mv "$tmp" "$out"'#10);
    Script.Append('echo "Created $out"'#10);
    Result := Script.ToString;
  finally
    Script.Free;
  end;
end;

function BatchQuote(const Name: string): string;
begin
  for var C in Name do
    if (C = '"') or (C < ' ') then
      raise EFileSplit.Create('the file name cannot be used in a batch file');
  Result := '"' + Name.Replace('%', '%%') + '"';
end;

function IsAscii(const Text: string): Boolean;
begin
  for var C in Text do
    if Ord(C) > 127 then
      Exit(False);
  Result := True;
end;

function BatchScript(const Name: string; const PartNames: TArray<string>): string;
begin
  var Target := BatchQuote(Name);
  var Temp := BatchQuote(Name + TempSuffix);
  var Script := TStringBuilder.Create;
  try
    Script.Append('@echo off'#13#10);
    if not IsAscii(Name) then
      // The file is in UTF-8
      Script.Append('chcp 65001 >nul'#13#10);
    Script.Append('pushd "%~dp0"'#13#10);
    Script.Append('if exist ' + Target + ' goto exists'#13#10);
    for var I := 0 to High(PartNames) do
    begin
      var Source := BatchQuote(PartNames[I]);
      // Without this, copy skips a missing file of a `+` list and reports success
      Script.Append('if not exist ' + Source + ' goto failed'#13#10);
      if I > 0 then
        Source := Temp + '+' + Source;
      Script.Append('copy /y /b ' + Source + ' ' + Temp + ' >nul || goto failed'#13#10);
    end;
    Script.Append('move ' + Temp + ' ' + Target + ' >nul || goto failed'#13#10);
    Script.Append('echo Created ' + Target + #13#10);
    Script.Append('popd'#13#10);
    Script.Append('exit /b 0'#13#10);
    Script.Append(':exists'#13#10);
    Script.Append('echo error: ' + Target + ' already exists 1>&2'#13#10);
    Script.Append('popd'#13#10);
    Script.Append('exit /b 1'#13#10);
    Script.Append(':failed'#13#10);
    Script.Append('if exist ' + Temp + ' del ' + Temp + #13#10);
    Script.Append('echo error: could not join the parts of ' + Target + ' 1>&2'#13#10);
    Script.Append('popd'#13#10);
    Script.Append('exit /b 1'#13#10);
    Result := Script.ToString;
  finally
    Script.Free;
  end;
end;

end.
