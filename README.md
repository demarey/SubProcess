# Subprocess

Spawn operating-system child processes from [Pharo](https://pharo.org) 14 — wait for them, read their
output, feed their input — on macOS, Linux and Windows, without ever freezing the image.

It is made of a small C library (the *shim*, in `c/`) and a Pharo object API on top of it (in `src/`).

- [User guide](docs/user-guide.md) — everything you can do with it
- [How it works](docs/how-it-works.md) — the design, from the operating system up
- [Developer guide](docs/developer-guide.md) — building, testing and changing it

The vocabulary used in the code is defined in [CONTEXT.md](CONTEXT.md); the decisions that shape the
design are recorded in [docs/adr](docs/adr).

## Using it

```smalltalk
"Run to the end and get everything back"
result := SPXCommand run: #('git' 'status' '--short').
result isSuccess.
result stdoutString.

"Get only its text, or an error if it fails"
SPXCommand outputOf: #('git' 'rev-parse' 'HEAD').

"Give it something to read"
((SPXCommand program: 'sort') input: 'b
a
'; run) stdoutString.

"Signal an error on a non-zero exit, when it takes too long, or both"
SPXCommand runChecked: #('make').
(SPXCommand program: 'make') runWithTimeout: 30 seconds.
(SPXCommand program: 'make') runCheckedWithTimeout: 30 seconds.

"Talk to a running child"
child := SPXCommand spawn: #('sort').
child stdin nextPutAllText: 'b
a
'; close.
child stdout text upToEnd.   "'a
b
'"
child waitForExit.           "exit code 0"

"Follow it line by line, then check how it ended"
child := SPXCommand spawn: #('make').
child stdout text linesDo: [ :line | Transcript show: line; cr ].
child result isSuccess.

"Or be called back"
child := (SPXCommand program: 'ping') arguments: #('-c' '3' 'pharo.org'); spawn.
child onStdoutLine: [ :line | Transcript show: line; cr ].
child onExit: [ :status | Transcript show: status printString; cr ].
```

`SPXCommand run:`, `runChecked:`, `outputOf:` and `spawn:` take the program followed by its arguments; for more
control, start from `SPXCommand program: 'git'` and configure it with a cascade of `arguments:`,
`workingDirectory:`, `environmentAt:put:`, `withoutInheritedEnvironment`, `stdin:` / `stdout:` / `stderr:`
(with `SPXStreamWiring pipe`, `inherit` or `null`), `input:` for a text to read, `stdinFrom:` / `stdoutTo:` / `stderrTo:` for files,
`mergeStderr` and `showConsole`; send `copy` for a
variant that leaves the original alone. `SPXCommand runShellCommand: 'ls | wc -l'`
runs a command line through `/bin/sh` or `cmd.exe` (`shellCommand:` for a Command to configure first);
such a command is not portable.

A `SPXChildProcess` can be stopped with `terminate` (graceful on macOS and Linux, forced on Windows),
`kill`, or `signal:` (not on Windows), and given up without stopping it with `release`.

Things to know:

- Waiting (`run`, `waitForExit`, `upToEnd`, `nextPutAll:` …) suspends only the Pharo process that waits.
- Output is collected in the image as soon as the child writes it, without limit: a child that writes a
  lot and is never read uses memory.
- Children that are still running when the image is saved cannot be reached after it is restarted; using
  them signals `SPXInvalidHandle`.
- On Windows a child ends with an exit code only, never with a signal, and `.bat` / `.cmd` files must be
  run through `shellCommand:`.

## Installing

```smalltalk
Metacello new
	baseline: 'Subprocess';
	repository: 'github://pharo-project/SubProcess:v1.0.0/src';
	load.
```

Loading downloads the shim for your platform from the releases of this repository and puts it next to the
image, unless a library is already there. To build it yourself instead, see below and copy
`libspx_subprocess.dylib`, `libspx_subprocess.so` or `spx_subprocess.dll` next to the image.

## Building and testing the shim

With CMake, on any platform:

```bash
cmake -S c -B build && cmake --build build && ctest --test-dir build --output-on-failure
```

Without CMake, on macOS and Linux:

```bash
make -C c test lib
```

The Pharo tests run with the library next to the image:

```bash
SPX_TEST_HELPER=$PWD/build/spx_test_helper pharo Pharo.image st scripts/run-pharo-tests.st
```

Minimum systems: macOS 10.15, Linux with glibc 2.24 (2.29 to set a working directory), Windows 10.

## Licence

MIT, see [LICENSE](LICENSE).
