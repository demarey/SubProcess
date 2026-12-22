# User guide

Subprocess runs other programs from a Pharo 14 image: you describe what to run as a **Command**,
spawn it to get a **Child Process**, and read, write and wait on it. The image keeps running
meanwhile.

- [Installing](#installing)
- [Running a program to its end](#running-a-program-to-its-end)
- [Describing what to run](#describing-what-to-run)
- [Talking to a running child](#talking-to-a-running-child)
- [Callbacks](#callbacks)
- [Stopping and releasing](#stopping-and-releasing)
- [Errors](#errors)
- [Things that surprise people](#things-that-surprise-people)
- [Differences between platforms](#differences-between-platforms)

## Installing

```smalltalk
Metacello new
	baseline: 'Subprocess';
	repository: 'github://pharo-project/SubProcess:v1.0.0/src';
	load.
```

Subprocess needs a small C library next to the image: `libspx_subprocess.dylib` on macOS,
`libspx_subprocess.so` on Linux, `spx_subprocess.dll` on Windows. Loading the baseline downloads
the one for your machine from the releases of the repository. If that fails — no network, no release
for your platform — loading still succeeds and tells you so; build the library yourself (see the
[developer guide](developer-guide.md#building-the-shim)) and copy it next to the image.

A library that is already next to the image is never replaced, and it is used in place of one the VM
ships: copy a library you built next to the image to try it.

The library needs macOS 10.15, Linux with glibc 2.24, or Windows 10, or later. On an older system
it cannot be loaded, and the first spawn signals `SPXUnsupportedSystem` with what is needed and what is
there, for example "it needs glibc 2.24 or later, this system has glibc 2.17".

On Linux with a glibc older than 2.29, such as Ubuntu 18.04 or RHEL 8, everything works except
`workingDirectory:`: a Command that sets it is not started, and signals `SPXSpawnFailed` saying why.

Load only the code without the tests with `load: 'core'`.

## Running a program to its end

```smalltalk
result := SPXCommand run: #( 'git' 'status' '--short' ).

result isSuccess.          "true if the exit code is 0"
result exitCode.           "0, or nil if a signal ended it"
result exitStatus.         "exit code 0, or the signal"
result stdoutString.       "what it wrote to stdout, as text"
result stderrString.
result stdout.             "the same as a ByteArray"
```

The Array is the program followed by its arguments; a program without arguments can be given
alone, `SPXCommand run: 'ls'`. A string is never split into words: `'git status'` names a program
called `git status`.

When you only want what a program answers, `outputOf:` gives its stdout as text, without the last line
end. It signals `SPXNonZeroExit` if the program does not exit with 0, so a failure is never taken for an
empty answer:

```smalltalk
commit := SPXCommand outputOf: #( 'git' 'rev-parse' 'HEAD' ).
```

To use pipes, redirections or wildcards, run a command line through the shell instead:

```smalltalk
result := SPXCommand runShellCommand: 'ls *.st | wc -l'.
```

It answers the same kind of result. The shell is `/bin/sh` on macOS and Linux and `cmd.exe` on
Windows, so such a line is not portable; see [Shell commands](#describing-what-to-run).

The shell splits the line into words at spaces: an argument or a path that contains spaces must be
quoted, `'ls "My Documents"'` (and `'dir "C:\Program Files"'` on Windows), or it reaches the program as
several arguments. With `run:` and an Array there is nothing to quote: each element reaches the
program as one argument, spaces included.

`SPXCommand run:`, `runChecked:`, `outputOf:`, `runShellCommand:` and `spawn:` are shortcuts for the full form, which you need as soon
as the working directory, the environment or the wiring of the streams matter:

```smalltalk
(SPXCommand program: 'git')
	arguments: #( 'status' '--short' );
	workingDirectory: '/my/repo';
	run.
```

When there is nothing but arguments to give, `SPXCommand program: 'git' arguments: #( 'status' )` is a shorter
way to write it.

Give the child something to read with `input:`, a string or a ByteArray:

```smalltalk
result := (SPXCommand program: 'sort') input: 'pear
apple
'; run.
result stdoutString.       "'apple
pear
'"
```

That is all it can read: its stdin is closed after it, or at once without `input:`. A child that ends
without reading everything, as `head` does, is no error.

Three variants signal an error instead of leaving the check to you:

```smalltalk
SPXCommand runChecked: #( 'make' ).                      "SPXNonZeroExit unless it exits with 0"
(SPXCommand program: 'make') runWithTimeout: 30 seconds. "kills it and signals SPXTimeout"
(SPXCommand program: 'make') runCheckedWithTimeout: 30 seconds. "both"
```

The message of `SPXNonZeroExit` ends with the last lines of stderr, and it carries the whole result
(`error result stderrString`). `SPXTimeout` carries what the
child had written until then (`error stdout`, `error stderr`). The time covers the output too: if the
child has ended but left a background process that keeps its stdout or stderr open, `SPXTimeout` is
signalled as well, and that process is not killed.

If you interrupt any of these while it waits — you terminate its Pharo Process, or press the interrupt key
and close the debugger — the child is killed. A child you started with `spawn` is left running.

A program that cannot be started at all — not found, not executable, no such working directory — signals `SPXSpawnFailed`
from any of these, with the reason given by the operating system.

## Describing what to run

A Command is built and run on the spot. Each message below changes it, so they go in a cascade:

```smalltalk
command := SPXCommand program: 'npm'.
command
	arguments: #( 'run' 'build' );
	workingDirectory: '/my/project'.
```

| Message | Effect |
|---|---|
| `arguments: #('a' 'b')` | the arguments, each passed as is — no quoting needed, spaces are safe; file references can be given too |
| `workingDirectory: aPathOrFileReference` | where the child runs; default: where the image runs. It must exist, or the spawn signals `SPXSpawnFailed` naming it. On Linux it needs glibc 2.29 |
| `environmentAt: 'NAME' put: 'value'` | add or replace one environment variable; its value can be a file reference too |
| `withoutEnvironmentVariable: 'NAME'` | leave out one environment variable of the image |
| `withoutInheritedEnvironment` | start from an empty environment instead of the image's |
| `stdin:` / `stdout:` / `stderr:` | where each Stream goes, see below |
| `input: 'text'` | all the child can read from stdin: a string, written as UTF-8, or a ByteArray |
| `stdinFrom:` / `stdoutTo:` / `stderrTo:` | read stdin from a file, or write stdout or stderr to one, see below |
| `mergeStderr` | stderr arrives on stdout, in the order written |
| `showConsole` | Windows only: let the child open a console window |
| `passArgumentsVerbatim` | Windows only: put the arguments on the command line as they are, unquoted, for programs such as `cmd.exe` that parse it by rules of their own |

To run variants of one Command, change a `copy`: the original stays as it was.

```smalltalk
lint := command copy arguments: #( 'run' 'lint' ); yourself.
test := command copy arguments: #( 'test' ); yourself.
```

**Strings and file references.** The program, the arguments and the values of environment variables can
be either. A file reference is passed as its absolute path. Anything else, such as `nil` or a number,
is an error where it is given: write `'5'`, not `5`.

```smalltalk
SPXCommand run: { 'head'. '-n'. '5'. FileLocator home / 'notes.txt' }.
```

**The program.** A name without a directory (`'git'`) is searched in `PATH`. A relative path
(`'./tool'`) is relative to the image's working directory, whatever `workingDirectory:` says.

The `PATH` searched is the one of the image. Setting `PATH` with `environmentAt:put:` changes what the child sees, not
where the program is found: give the path of the program instead.

**The home directory.** `~` is replaced by the shell, not by programs, so it means nothing in an argument, a program or a
working directory. Give a file reference instead:

```smalltalk
(SPXCommand program: 'ls') workingDirectory: FileLocator home / 'dev'; run.
```

**Stream wiring.** Each of the three Streams is connected to one of:

- `SPXStreamWiring pipe` (the default) — the image: you read or write it;
- `SPXStreamWiring inherit` — the image's own stream, typically the terminal Pharo was started from;
- `SPXStreamWiring null` — nowhere: reads end at once, writes are discarded;
- `SPXStreamWiring file: aFileReferenceOrPath` — a file, more simply set with `stdinFrom:`,
  `stdoutTo:` and `stderrTo:`.

```smalltalk
quiet := (SPXCommand program: 'make') stderr: SPXStreamWiring null; yourself.
```

**Files.** The operating system connects the child to the file directly: the bytes never pass through
the image, so a Stream wired to a file is empty in the `SPXResult`.

```smalltalk
(SPXCommand program: 'sort') stdinFrom: 'names.txt'; stdoutTo: 'sorted.txt'; run.
(SPXCommand program: 'make') stdoutTo: 'build.log'; mergeStderr; run.   "> build.log 2>&1"
```

- An output file is replaced, or created if it is missing. Its directory must exist.
- A relative path is relative to the image's working directory, whatever `workingDirectory:` says.
- A file that cannot be opened — a missing stdin file, a missing directory, no permission — means
  nothing is started: `SPXSpawnFailed` is signalled, naming the file.
- For stdout and stderr in one file, use `stdoutTo:` with `mergeStderr`: giving both the same file
  opens it twice, and they overwrite each other.

**Shell commands.** To use pipes, redirections or wildcards, run a shell:

```smalltalk
SPXCommand runShellCommand: 'ls *.st | wc -l'.     "runs it at once"
(SPXCommand shellCommand: 'ls *.st | wc -l') run. "the same Command, to configure first"
```

This runs `/bin/sh -c` on macOS and Linux and `cmd.exe /d /s /c` on Windows. On Windows the
command line reaches `cmd.exe` exactly as written, quotes included. The two shells have different
syntax, so a shell command is not portable. Never build one from text you do not control: use
`arguments:` instead, which involves no shell.

On Windows the shell first runs `chcp 65001`, so that `dir` and the other tools that follow the code
page of their console write UTF-8. With `showConsole` the child may share the console of the VM, whose
code page then changes too.

## Talking to a running child

`spawn:` (or `spawn` on a Command) answers at once, while the child runs:

```smalltalk
child := SPXCommand spawn: #( 'sort' ).

child stdin nextPutAllText: 'pear
apple
'.
child stdin close.

child stdout text upToEnd.   "'apple
pear
'"
child waitForExit.           "exit code 0"
```

### Reading

`child stdout` and `child stderr` are the child's output as bytes:

| Message | Answers | Waits? |
|---|---|---|
| `upToEnd` | all remaining bytes | until the Stream ends |
| `upToLineEnd` | the bytes of the next line, its line end included; none at the end | until the line is complete |
| `nextAvailable` | the bytes collected since the last read, possibly none | never |
| `atEnd` | whether nothing is left and nothing more will come | never |

`child stdout text` reads the same Stream as text (see [Text and encodings](#text-and-encodings)), with `upToEnd`, `nextAvailable`,
`nextLine` and `linesDo:`. `nextLine` waits for a complete line and answers it without its line end, or `nil` at the
end. `linesDo:` evaluates a block with each line as soon as it is complete, until the end. A character cut in two by a read is decoded once its second half arrives. Bytes that cannot be
decoded never signal an error.

```smalltalk
child := (SPXCommand program: 'ping') arguments: #( '-c' '3' 'pharo.org' ); spawn.
child stdout text linesDo: [ :line | Transcript show: line; cr ].
child result isSuccess.
```

This is the simplest way to follow a child line by line and then check how it ended: after `linesDo:`
every line has been seen, and `result` still holds the Exit Status and stderr.

### Writing

`child stdin` takes `nextPutAll: aByteArray`, `nextPutAllText: aString` (written as UTF-8) and
`close`.

Writing waits until the child has accepted everything. `close` does not wait; it ends the child's
input once everything written before it has been accepted. Many programs — `sort`, `cat`, `wc` —
produce their output only after their input ended, so do not forget it.

### Waiting

| Message | Answers |
|---|---|
| `waitForExit` | the Exit Status, once the child has ended |
| `waitForExitFor: 5 seconds` | the Exit Status, or `nil` if it is still running; the child keeps running |
| `result` | an `SPXResult` like `run` does, once the child and its output have ended |
| `resultWithin: 5 seconds` | the same, or `nil` if they have not ended by then; the child keeps running |
| `isRunning`, `exitStatus`, `pid`, `isAttached`, `wasStopped` | the state right now, without waiting, see below |

The `SPXResult` holds the output that was not read before. It can be asked for again: the child keeps it
and answers the same one, while its Streams are then empty.

An Exit Status answers `isSuccess`, `exitCode`, and — if the child was ended by a signal —
`wasTerminatedBySignal` and `terminationSignal`; `exitCode` is then `nil`.

### Checking its state

None of these messages wait. They answer what the image knows right now.

| Message | Answers |
|---|---|
| `pid` | the operating-system process identifier, from the spawn on, even after the end |
| `isRunning` | `true` until the image has noticed the end |
| `exitStatus` | `nil` while running, then the Exit Status |
| `isAttached` | whether the image still follows the child: reads its output, notices its end, can stop it |
| `wasStopped` | whether the image asked it to stop, see [Stopping and releasing](#stopping-and-releasing) |

A child that runs to its end:

```smalltalk
child := (SPXCommand program: 'sleep') arguments: #( '1' ); spawn.
child pid.          "41237"
child isRunning.    "true"
child exitStatus.   "nil"
child isAttached.   "true"

child waitForExit.
child isRunning.    "false"
child exitStatus.   "exit code 0"
child exitStatus isSuccess. "true"
child isAttached.   "false, once everything it wrote has been collected"
```

The end is noticed by the Poller, so `isRunning` may still answer `true` for a short while after
the child has ended, up to about 50 ms when it was quiet. Use `waitForExit` or `waitForExitFor:` rather than looping on `isRunning`.

A child that was stopped:

```smalltalk
child := (SPXCommand program: 'sleep') arguments: #( '60' ); spawn.
child terminate.
child waitForExit.
child wasStopped.                 "true"
child exitStatus isSuccess.       "false"
child exitStatus wasTerminatedBySignal. "true on macOS and Linux; on Windows it exits with code 1"
```

A child that was released keeps running, but the image no longer follows it:

```smalltalk
server := (SPXCommand program: 'python3') arguments: #( '-m' 'http.server' ); spawn.
server release.
server isAttached.  "false"
server isRunning.   "true: the image will never notice its end"
server exitStatus.  "nil, for good"
server pid.         "still known, to find the process outside the image"
server waitForExit. "signals SPXInvalidHandle"
```

`isAttached` is also `false` for a child spawned before the image was saved and restarted, and for a
child the Poller had to give up after an error; waiting on it then signals `SPXInvalidHandle` with the
reason.

## Callbacks

Instead of reading, you can be called as things happen:

```smalltalk
child := (SPXCommand program: 'make') spawn.
child onStdoutLine: [ :line | Transcript show: line; cr ].
child onStderrLine: [ :line | Transcript show: line; cr ].
child onExit: [ :status | Transcript show: 'done: ' , status printString; cr ].
```

- The blocks run in a Pharo Process of their own, one per child, in order. The exit block runs after
  the last output block. `waitForExit` does not wait for the blocks: do what needs all the output in the
  exit block, or read with [`linesDo:`](#reading) instead.
- `onStdoutLine:` and `onStderrLine:` give whole lines, as text without their line end (see
  [Text and encodings](#text-and-encodings)). Text without a line end, such as a prompt or a progress
  bar, arrives only once the line is finished or the output ends.
- `onStdout:` and `onStderr:` give the bytes as they arrive, in chunks of arbitrary size. A chunk can end
  in the middle of a character, so do not decode one by itself.
- Each Stream has one callback: setting a second one signals an error.
- Output given to a callback can no longer be read from `stdout` / `stderr`; trying signals an error.
- A callback set late still receives what was collected before, and `onExit:` set after the end is
  still called.
- To touch the UI from a callback, go through `UIManager default defer: [ ... ]`.

## Stopping and releasing

| Message | Effect |
|---|---|
| `terminate` | asks the child to stop (SIGTERM); it may clean up, or ignore it |
| `kill` | stops it at once |
| `signal: 2` | sends that signal; not on Windows |
| `release` | gives the child up: it keeps running, the image forgets it |

Stopping a child that has already ended does nothing. Stopping does not wait: follow it with
`waitForExit` if you need the child to be gone.

`wasStopped` tells whether the image asked the child to stop while it was running. The Exit Status
cannot tell: on Windows a stopped child exits with code 1, like a child that fails, and on macOS and
Linux a signal may come from the child itself or another process. `wasStopped` says that a stop was
asked, not that it ended the child, which may have exited by itself just after.

After `release`, reading answers what was collected so far and then the end; waiting or stopping
signals `SPXInvalidHandle`. You rarely need it: a child that ends is cleaned up by itself.

## Errors

All are subclasses of `SPXError`.

| Error | When |
|---|---|
| `SPXSpawnFailed` | the program could not be started |
| `SPXNonZeroExit` | `runChecked`, `runCheckedWithTimeout:` or `outputOf:`, and the exit code was not 0 |
| `SPXTimeout` | `runWithTimeout:` or `runCheckedWithTimeout:`, and the time was up before the child and its output had ended |
| `SPXBrokenPipe` | writing to a stdin the child no longer reads, or that was closed |
| `SPXInvalidHandle` | waiting on or stopping a child that was released, or spawned before the image was restarted |
| `SPXLibraryNotFound` | no C library can be loaded: none next to the image and none shipped with the VM, or the one found cannot be opened |
| `SPXLibraryVersionMismatch` | the C library found is not the version this code expects |
| `SPXUnsupportedSystem` | the C library cannot be loaded and the operating system is older than it needs, or of another kind |

## Text and encodings

A child chooses the encoding of what it writes, and nothing announces it. `stdoutString`,
`stderrString`, `child stdout text` and the line callbacks read UTF-8. A byte that is not valid UTF-8 becomes `�` on macOS
and Linux. On Windows, where many tools do not write UTF-8, it is read in the ANSI code page of the
system (`cp1252` in Western Europe and the US), if Pharo has an encoder for it.

| A Windows program writes | The text you get |
|---|---|
| ASCII or UTF-8 | correct |
| the ANSI code page | correct |
| the console code page (`cp850`, `cp437`), as many system tools do | correct through `shellCommand:`, which switches the console to UTF-8; started directly, accented letters are wrong |
| UTF-16 | wrong: decode the bytes yourself |

`nextPutAllText:` and `input:` always write a string as UTF-8.

When you know the encoding, work on the bytes with Pharo's own conversions:

```smalltalk
result stdout decodeWith: 'cp850'.
child stdout upToLineEnd decodeWith: 'cp850'.     "one line at a time"
child stdout upToEnd decodeWith: 'utf16le'.
child stdin nextPutAll: ('café' encodeWith: 'cp1252').
command input: ('café' encodeWith: 'cp1252').
```

- `decodeWith:` signals `ZnCharacterEncodingError` on a byte the encoding does not define. With
  `'cp1252' asZnCharacterEncoder beLenient` as argument, such a byte is kept as the character of the
  same number.
- `encodeWith:` signals the same error for a character the encoding cannot express, before anything
  is written.
- Pharo treats an encoding name it does not know as UTF-8, without an error: check the spelling.
- `upToLineEnd` ends a line at the byte 10. Do not use it for UTF-16, where that cuts a character in two.
- `nextAvailable` can cut a character of a multi-byte encoding in two. Single-byte encodings are safe.

## Things that surprise people

**Waiting in the UI process freezes the UI.** Waiting suspends the Pharo Process that waits. Evaluate
`aCommand run` in a Playground and that Process is the UI: windows stop responding until the child
ends, although the rest of the image keeps running. For anything that takes time, fork or use
callbacks:

```smalltalk
[ result := command run.
  UIManager default defer: [ self show: result ] ] fork.
```

**Output is kept until you read it.** Everything a child writes is collected in the image at once.
That is why `run` can never deadlock, but a child that writes gigabytes you never read will use
gigabytes. Read as you go, use a callback, or wire the Stream to `SPXStreamWiring null` or to a file.

**`upToEnd` can outlast the child.** A Stream ends when *every* process holding it has closed it. If
your child starts a background process of its own that keeps stdout open, `upToEnd`, `result` and
`run` wait for that one too. `waitForExit` does not, and `runWithTimeout:` gives up when the time is up.

**Children do not see a terminal.** Connected to pipes, many programs change behaviour: no colours,
no progress bars, output held back in large blocks. If you need lines as they are produced, look for
the program's own option to flush or unbuffer.

**Children do not survive in the image.** Save the image with a child running and start it again:
the child may still be running, but the image can no longer reach it and answers `SPXInvalidHandle`.

**Stopping a child does not stop its children.** `kill` on a shell leaves the programs the shell
started running.

**One reader per Stream.** Two Pharo Processes reading the same output each get part of it.

## Differences between platforms

| | macOS, Linux | Windows |
|---|---|---|
| `terminate` | polite (SIGTERM) | same as `kill` |
| `signal:` | works | signals an error |
| Exit Status | exit code, or terminating signal | exit code only; 1 when stopped by `terminate` or `kill` |
| `shellCommand:` | `/bin/sh -c` | `cmd.exe /d /s /c`, the line as written, with the console in UTF-8 |
| batch files | — | `.bat` / `.cmd` need `shellCommand:`; spawning one directly signals `SPXSpawnFailed` |
| program lookup | `PATH` | `PATH` with the extensions of `PATHEXT`; never the current directory |
| text output | line ends are `lf` | line ends are usually `crlf`; `nextLine` and the line callbacks remove both |
| text that is not UTF-8 | becomes `�` | read in the ANSI code page of the system |
| console window | — | hidden unless `showConsole` |

Minimum systems: macOS 10.15, Linux with glibc 2.24 (2.29 to set a working directory), Windows 10.
