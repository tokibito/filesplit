# filesplit

[![Puy](https://github.com/tokibito/filesplit/actions/workflows/puy.yml/badge.svg)](https://github.com/tokibito/filesplit/actions/workflows/puy.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

A command line tool that splits files into numbered parts of a fixed size,
written in [Puy](https://github.com/puy-lang/puy), an Object Pascal
implementation modeled on Delphi.

## Installation

Download the zip file for your computer from
[Releases](https://github.com/tokibito/filesplit/releases) and put the
executable in it on your `PATH`. There are builds for Linux, Windows and macOS,
x64 and Arm64 each.

## Usage

```
$ filesplit -s 1000000 data.bin
Split size: 1000000
Target file: data.bin
Creating data.bin.000...
Creating data.bin.001...
Creating data.bin.002...
```

| Argument | Meaning |
| --- | --- |
| `-s SIZE`, `--size SIZE` | Size of each part in bytes (1 or more). Required. |
| `FILE...` | One or more files to split. |
| `-h`, `--help` | Print help. |

The parts are written next to the original file, which is left as it is.
Existing files with the same names are overwritten. An empty file has no parts.
Joining the parts in order gives the original file back:

```
$ cat data.bin.* > joined.bin
```

With more than 1000 parts the numbers grow to four digits (`.999`, `.1000`), so
join them in numeric order (`ls -v`) instead.

| Exit code | Meaning |
| --- | --- |
| 0 | Every file was split. |
| 1 | One or more files could not be split. The others are still processed. |
| 2 | The arguments are not valid. |

## Development

Install Puy 0.2.0, the version pinned by `toolchain` in `puy.toml` and
`PUY_VERSION` in `puy.yml` and `release.yml`:

```
$ curl -fsSL https://github.com/puy-lang/puy/releases/download/v0.2.0/install.sh | sh
```

The script puts `puy` in `~/.puy/bin`. From the repository root:

```
$ puy run bin/filesplit.pas -- -s 1000000 data.bin
$ puy test
$ puy fmt
$ puy build
```

`puy build` writes a single executable under `dist/` (`dist/linux-x64/filesplit`
on x64 Linux).

| Path | Contents |
| --- | --- |
| `bin/filesplit.pas` | The program. |
| `src/FileSplit/App.pas` | The arguments and the messages (`FileSplit.App`). |
| `src/FileSplit/Splitter.pas` | The splitting itself (`FileSplit.Splitter`). |
| `tests/` | The tests, run by `puy test`. |

GitHub Actions checks the format, runs the tests and builds the executable on
every push. Publishing a release on GitHub runs `release.yml`, which builds the
executables for every platform and attaches them to the release as zip files.

## License

MIT License. See [LICENSE](LICENSE).
