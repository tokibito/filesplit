# filesplit

[![Puy](https://github.com/tokibito/filesplit/actions/workflows/puy.yml/badge.svg)](https://github.com/tokibito/filesplit/actions/workflows/puy.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

A command line tool that splits files into numbered parts, by size, number of
parts, position or lines, and joins them again. It is written in [Puy](https://github.com/puy-lang/puy), an Object Pascal
implementation modeled on Delphi.

## Installation

Download the zip file for your computer from
[Releases](https://github.com/tokibito/filesplit/releases) and put the
executable in it on your `PATH`. There are builds for Linux, Windows and macOS,
x64 and Arm64 each.

## Usage

```
$ filesplit split -s 1MB data.bin
data.bin: 2500000 bytes, 3 parts
Creating data.bin.000 (1000000 bytes)
Creating data.bin.001 (1000000 bytes)
Creating data.bin.002 (500000 bytes)
$ filesplit join data.bin.000 -o joined.bin
```

| Command | Meaning |
| --- | --- |
| `filesplit split` | Split files into parts. |
| `filesplit join` | Join parts into the original file. |
| `filesplit verify` | Check parts against their checksums without joining them. |

`filesplit COMMAND --help` prints the options of a command.

### split

Give one of these to choose how to split:

| Option | Parts |
| --- | --- |
| `-s SIZE`, `--size SIZE` | Parts of this size; the last one may be smaller. |
| `-n NUMBER`, `--number NUMBER` | This number of parts of the same size (`-n 2` halves the file). |
| `--at POS` | Two parts, split at a position: a size or a percentage (`--at 10M`, `--at 30%`). More positions separated by commas make more parts (`--at 1K,50%`). |
| `-l LINES`, `--lines LINES` | Parts of this number of lines, for text files. |

A size is a number of bytes with an optional unit, or the name of a medium:

| Size | Bytes |
| --- | --- |
| `K`, `M`, `G`, `T` (or `KiB`, `MiB`, ...) | Powers of 1024. |
| `KB`, `MB`, `GB`, `TB` | Powers of 1000. |
| `fd` | 1457664, a 1.44 MB floppy disk. |
| `cd` | 734003200, a 700 MB CD-R. |
| `dvd`, `bd` | 4700000000 and 25000000000, a single layer DVD or Blu-ray disc. |
| `fat32` | 4294967295, the largest file FAT32 can hold. |

| Other option | Meaning |
| --- | --- |
| `-o DIR`, `--output DIR` | Write the parts to this directory, which is created if needed. The default is next to the file. |
| `--start NUMBER` | Number of the first part, 0 (default) or 1. |
| `-c`, `--checksum` | Also write the SHA-256 of the parts and of the file to `data.bin.parts.sha256`, in the format of `sha256sum`. |
| `--script KIND` | Also write a script that joins the parts where filesplit is not installed: `sh` (`data.bin.join.sh`), `bat` (`data.bin.join.bat`, for Windows) or `all`. |
| `-r`, `--resume` | Continue an interrupted split. Parts that have the right contents already are kept. |
| `-f`, `--force` | Replace the files of an earlier split of the same file, and delete the ones no longer needed. |
| `--dry-run` | Only show the parts that would be created. |
| `-q`, `--quiet` | Print errors only. |

The original file is left as it is. Existing parts are an error without
`--force` or `--resume`. The numbers have three digits, or more when there are
more parts, so that the names always sort in the order of the parts. An empty
file has no parts, and at most 100000 parts are created.

### join and verify

```
$ filesplit split -n 3 -c data.bin
$ filesplit verify data.bin
data.bin: OK (2500000 bytes)
$ filesplit join data.bin -o joined.bin
```

Both take any part or the name of the original file, and find the other parts
by themselves. A missing part is an error, but without checksums a missing last
part cannot be noticed.

| Option of `join` | Meaning |
| --- | --- |
| `-o PATH`, `--output PATH` | File or existing directory to write to. The default is the original name, next to the parts. |
| `-f`, `--force` | Replace an existing file. |
| `--no-verify` | Do not check the checksums. They are checked when `data.bin.parts.sha256` exists. |
| `-q`, `--quiet` | Print errors only. `verify` has it too. |

The parts are plain pieces of the file, so other tools can join them as well:

```
$ cat data.bin.[0-9]* > joined.bin
```

### Exit codes

| Exit code | Meaning |
| --- | --- |
| 0 | Every file was processed. |
| 1 | One or more files failed. The others are still processed. |
| 2 | The arguments are not valid. |

### Changes from 0.1.0

- There are commands now. `filesplit -s 1000000 data.bin` still works and means
  `filesplit split -s 1000000 data.bin`.
- Existing parts are no longer overwritten without `--force`.
- With more than 1000 parts, all numbers have four digits or more (`.0000`
  instead of `.000`). `join` reads the old names too.

## Development

Install Puy 0.3.0, the version pinned by `toolchain` in `puy.toml` and
`PUY_VERSION` in `puy.yml` and `release.yml`:

```
$ curl -fsSL https://github.com/puy-lang/puy/releases/download/v0.3.0/install.sh | sh
```

The script puts `puy` in `~/.puy/bin`. From the repository root:

```
$ puy run bin/filesplit.pas -- split -s 1MB data.bin
$ puy test
$ puy fmt
$ puy build
```

`puy build` writes a single executable under `dist/` (`dist/linux-x64/filesplit`
on x64 Linux).

| Path | Contents |
| --- | --- |
| `bin/filesplit.pas` | The program. |
| `src/FileSplit/App.pas` | The commands, their arguments and the messages. |
| `src/FileSplit/Sizes.pas` | Reading sizes and positions. |
| `src/FileSplit/Plans.pas` | The sizes of the parts for each way to split. |
| `src/FileSplit/Parts.pas` | Naming and finding parts. |
| `src/FileSplit/Splitter.pas` | Writing the parts. |
| `src/FileSplit/Joiner.pas` | Joining and verifying them. |
| `src/FileSplit/Scripts.pas` | The scripts that join the parts. |
| `tests/` | The tests, run by `puy test`. |

GitHub Actions checks the format, runs the tests and builds the executable on
every push. Publishing a release on GitHub runs `release.yml`, which builds the
executables for every platform and attaches them to the release as zip files.

## License

MIT License. See [LICENSE](LICENSE).
