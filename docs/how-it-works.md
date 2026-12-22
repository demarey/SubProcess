# How Subprocess works

This explains the design from the operating system up to the Pharo objects. For how to use the
library see the [user guide](user-guide.md); for how to work on it see the
[developer guide](developer-guide.md). The words *Command*, *Child Process*, *Stream*, *Poller* and
*Shim* are defined in [CONTEXT.md](../CONTEXT.md).

## The one constraint behind everything

The Pharo VM runs the whole image on a single operating-system thread. If a C function called through
FFI waits — for a child to exit, for a pipe to have data — every Pharo Process waits with it and the
image is frozen.

So the Shim never waits. Every function returns at once and says one of four things:

| Outcome | Value | Meaning |
|---|---|---|
| a count | `> 0` | that many bytes were read or accepted |
| `SPX_WOULD_BLOCK` | `-1` | nothing can be done right now, ask again later |
| `SPX_EOF` | `-2` | the Stream has ended |
| `SPX_ERROR` | `-3` | it failed; the operating-system error code is kept separately |

"Ask again later" is the job of the **Poller**, a Pharo Process that comes back regularly. Waiting is
then done in Pharo, with ordinary monitors, and suspends only the Pharo Process that waits.

```
 Pharo image                                              operating system
┌──────────────────────────────────────────────┐
│ SPXCommand ──spawn──▶ SPXSpawner              │
│                        │ creates              │
│                        ▼                      │
│ your code ◀──wait── SPXChildProcess ◀─service─ SPXPoller (one Pharo Process)
│                        │  stdin / stdout / stderr          │
│                        ▼                                   ▼
│                     SPXSubprocessLibrary  ── UFFI, same thread ──▶ spx_subprocess ──▶ pipes, child
└──────────────────────────────────────────────┘
```

The decisions that are hard to reverse are recorded as ADRs:
[polling instead of a VM semaphore](adr/0001-polling-not-vm-semaphore.md),
[no threads on Windows](adr/0002-no-threads-windows-overlapped-stdin.md) and
[a stateless shim](adr/0003-stateless-shim.md).

## The C interface

The whole interface is [spx_subprocess.h](../c/include/spx_subprocess.h): thirteen functions.

| Function | Purpose |
|---|---|
| `spx_spawn` | start a Child Process; answer its process identifier and its stream identifiers |
| `spx_read` | read from a stdout or stderr stream |
| `spx_write` | write to a stdin stream |
| `spx_write_state_size` | how much memory a stdin stream needs between two writes |
| `spx_close` | close a stream |
| `spx_poll_exit` | has the process ended, and how |
| `spx_terminate`, `spx_kill`, `spx_signal` | stop it |
| `spx_pid` | its operating-system identifier |
| `spx_release` | give up the process identifier, without stopping the child |
| `spx_error_message` | the text of an operating-system error code |
| `spx_abi_version` | the version of this interface |

Signatures are identical on all platforms. Strings are UTF-8 everywhere; the Windows backend converts
to UTF-16. The Shim only moves bytes: text decoding, merging environment variables and timeouts are
done in Pharo.

### The shim is stateless

The Shim keeps nothing between two calls: no table of children, no cached status, no last error.
`spx_spawn` answers plain 64-bit numbers (`spx_id`) — one for the process, one for each Stream piped to
the image, `SPX_NO_STREAM` for the others — and every later call takes the numbers it needs and writes
its own error code into an `os_error` argument. On macOS and Linux the numbers are the pid and the
file descriptors; on Windows they are handles.

The image holds them, each in the object it belongs to: `SPXChildProcess` holds the process
identifier, `SPXChildInput` and `SPXChildOutput` each hold the identifier of their own stream. So the
image also carries three rules that nothing in C enforces any more
(see [ADR 0003](adr/0003-stateless-shim.md)):

- **An exit is reported once.** After `spx_poll_exit` said the process has ended, it must not be polled
  or signalled again: the operating system may give its pid to an unrelated process.
- **A stream is closed once**, and its number not used afterwards.
- **A released process must still be polled** until it has ended, or it stays a zombie.

Each rule has one owner. `SPXChildProcess` already knows whether it has seen the exit, and asks or
signals only before. A stream object closes its own identifier and forgets it in the same step.
`SPXSubprocessLibrary` keeps polling the processes that were released while running. The fake backend used in the
unit tests signals an error when any of the three is broken, so every unit test checks them.

## Spawning on macOS and Linux

[spx_posix.c](../c/src/spx_posix.c) uses `posix_spawnp`, not `fork` + `exec`: forking a process the size
of a Pharo VM is slow, and `posix_spawn` reports a missing program directly as an error code.

1. **Open the Streams.** For each Stream wired as a pipe, a pipe is created. Both ends are marked
   close-on-exec, so no *other* child inherits them. The image's end is made non-blocking. If a pipe
   end happens to be numbered 0, 1 or 2 it is moved higher, because those numbers are about to be
   reassigned in the child. A Stream wired to *null* gets `/dev/null`; one wired to a *file* gets that file, opened close-on-exec
   by the Shim itself, read-only for stdin and truncated or created for output, so a relative path is
   relative to the image; an *inherited* one gets nothing.
2. **Describe the child's setup** as `posix_spawn` file actions: `dup2` each child end onto 0, 1, 2
   (this also clears close-on-exec for the copy), `dup2(1, 2)` when stderr is merged, and change
   directory. glibc has the latter only since 2.29, so on Linux the function is looked up by name: with an
   older one the library still loads, and only a spawn that sets a working directory is refused, before any
   file is opened. The VM opens its own files and sockets without close-on-exec, and the child must not
   get them: on macOS the `POSIX_SPAWN_CLOEXEC_DEFAULT` flag passes only the descriptors the file
   actions name (an *inherited* Stream is named with `addinherit_np`); on Linux, where an older glibc has
   no "close from" action, every descriptor above 2 listed in `/proc/self/fd` and not close-on-exec
   gets a close action.
3. **Pin the program path.** The directory change happens before the program is looked up, so a
   relative program path is made absolute first. Otherwise it would be resolved against the child's
   directory and not the image's.
4. **Reset SIGPIPE.** The VM may ignore SIGPIPE, and ignored signals are inherited. A child that
   ignores SIGPIPE breaks shell pipelines, so it is reset to the default.
5. **Spawn**, then close the child's ends in the image.

### Exit and zombies

`spx_poll_exit` calls `waitpid(pid, WNOHANG)` on that one pid — never on `-1`, which would steal the
exit status of processes spawned by other code in the VM. That call *reaps* the process: its status
is delivered exactly once and its pid is free for reuse. The Shim does not remember that it happened;
`SPXChildProcess` does — it has the Exit Status — and stops asking and signalling from then on.

The Shim trusts the identifiers it is given, with one exception. A pid of `-1` given to `kill` reaches
every process of the user, and `0` or below reaches a process group, the image's own included. So
`spx_poll_exit` and `spx_signal` (and with it `spx_terminate` and `spx_kill`) refuse with `EINVAL` any
identifier that is not a positive `pid_t`, including those that would become `0` or `-1` once truncated
to 32 bits. On Windows a negative handle is a pseudo-handle, `-1` being the image's own process, and is
refused with `ERROR_INVALID_HANDLE`.

A child released while still running would become a zombie when it ends, since nobody waits for it.
`SPXSubprocessLibrary` therefore keeps the process identifiers of released children and polls them on every later
spawn or release, dropping the ones that have ended.

### Broken pipes

Writing to a pipe whose reader is gone raises SIGPIPE, which would kill the VM. On macOS the stdin
pipe is marked `F_SETNOSIGPIPE`. Linux has no such flag for pipes, so `spx_write` blocks SIGPIPE for
the calling thread, writes, and discards the pending signal if the write failed with `EPIPE`. Either
way the caller just gets `SPX_ERROR`.

## Spawning on Windows

[spx_win32.c](../c/src/spx_win32.c) uses `CreateProcessW`. Windows differs in four ways that shape the
code.

- **No argument array.** A process receives one command-line string. The Shim builds it from the
  argument array with the quoting rules of the Microsoft C runtime, so that the child parses back
  exactly what was given. `cmd.exe` does not follow those rules: it would see a backslash before every
  quote. With `SPX_VERBATIM_ARGUMENTS` the arguments after the program name are joined as they are;
  `shellCommand:` uses it to hand `cmd.exe /d /s /c "<line>"` the line unchanged. `/s` makes it run
  what follows `/c` once the outer quotes are removed; `/d` keeps AutoRun commands of the registry out.
- **Program lookup.** `CreateProcess` would also search the current directory, a classic security
  surprise. The Shim resolves the program itself: a name without a directory part is searched in
  `PATH` only, trying each extension of `PATHEXT`.
- **No batch files.** `CreateProcess` runs a `.bat` or `.cmd` file under `cmd.exe`, which parses the
  command line by rules of its own: arguments quoted for the C runtime could inject commands. The
  Shim refuses a program that names a batch file (`ERROR_NOT_SUPPORTED`, trailing dots and spaces
  ignored as Windows does) and skips batch files when it searches `PATH`. They run through
  `shellCommand:`, where the caller sees that a shell parses the line.
- **Files.** A Stream wired to a file gets a handle from `CreateFileW`, inheritable, shared for
  reading, writing and deleting: `OPEN_EXISTING` for stdin, `CREATE_ALWAYS` for output.
- **Handle inheritance.** By default a child inherits every inheritable handle of the VM. The Shim
  passes an explicit list (`PROC_THREAD_ATTRIBUTE_HANDLE_LIST`) holding only the three Stream handles.
- **No non-blocking pipes.**
  - *Output:* `PeekNamedPipe` says how many bytes are waiting, and exactly that many are read.
  - *Input:* stdin is a named pipe opened for overlapped I/O. `spx_write` copies the bytes and starts
    one overlapped write. The bytes count as accepted immediately; until that write completes,
    further writes answer `SPX_WOULD_BLOCK`, and so does `spx_close` — closing earlier would cancel the
    write and lose data — unless it is told to force.

    A write in flight needs memory that outlives the call and never moves: the operating system
    writes its progress there. This is the one piece of state a stateless shim cannot avoid, so the
    caller provides it: `spx_write_state_size()` bytes per stdin stream (about 64 KiB on Windows, 0
    elsewhere), allocated by `SPXSubprocessLibrary` outside the Pharo heap and freed when stdin is closed.

Windows has no signals: `spx_terminate` and `spx_kill` both call `TerminateProcess`, `spx_signal` fails,
and an Exit Status never has a terminating signal. A child is created without a console window unless
`SPX_SHOW_CONSOLE` is given. The environment block is sorted, as Windows expects.

## The Pharo side

### One call path

`SPXCommand>>spawn` asks an `SPXSpawner`, which holds the three things spawning needs: a process
backend (`SPXSubprocessLibrary`), the Poller, and the environment variables of the image. The spawner
asks the backend to spawn, builds an `SPXChildProcess` from the identifiers it answers, and hands that to the Poller.

`SPXSubprocessLibrary` is the only class that knows the C functions of the Shim. Everything else talks
to "a process backend" through twelve messages, each taking the identifier it acts on:

| Message | Answers |
|---|---|
| `spawn:environment:` | the identifiers of the process and of its piped Streams, `nil` for the others |
| `read:` a stream | bytes; none for "nothing now"; `nil` at the end |
| `write:startingAt:to:` a stream | how many bytes were accepted; 0 for "not now" |
| `close:` a stream | whether it is closed now; false means bytes are still on their way, ask again |
| `closeNow:` a stream | closes at once |
| `exitStatusOf:` a process | the Exit Status, or `nil` while it runs |
| `terminate:`, `kill:`, `signal:to:` a process | — |
| `pidOf:` a process | its pid |
| `forget:` a process | gives the identifier back, after its exit was reported |
| `release:` a process | gives up one that may still run; the backend keeps polling it |

That is the seam the unit tests use: `SPXFakeBackend` answers the same messages with scripted children.
The identifiers are opaque to everything but the backend: integers from `SPXSubprocessLibrary`, objects of its own
from the fake.

### What the Poller does

The Poller is one Pharo Process at `lowIOPriority`, above the UI, so that a busy image still services
its children. Each *tick* it sends `service` to every live child, which:

1. asks the Shim whether the child has ended;
2. writes pending stdin bytes, or closes stdin if that was requested and everything is sent;
3. reads stdout, then stderr, until there is nothing more right now.

Reading is capped at 16 reads of 64 KiB per Stream and tick, so a child that never stops writing
cannot keep the Poller to itself.

Between ticks the Poller sleeps: 1 ms after a tick in which something happened, doubling up to 50 ms
while nothing does.

That sleep only delays what a child does *by itself* — writing output, ending — because nothing tells
the image about those. What the image asks of a child need not wait: spawning, writing to stdin and
closing stdin wake the Poller (`SPXPoller>>wake`), which ticks at once. The Poller sleeps on a
semaphore with a timeout rather than on a plain delay, so that is also where a signal from the
operating system could arrive one day (see [ADR 0001](adr/0001-polling-not-vm-semaphore.md)). It starts with the first child and ends when no child is left, so an image
without Child Processes has no Poller running.

Output is collected **eagerly**: bytes move from the pipe into the image as soon as they exist,
whether or not anybody reads them. That is what makes `run` safe — a child writing megabytes to
stderr can never stall because the image was only reading stdout. The price is that unread output
uses memory without limit.

### Life of a Child Process

```
        spawn
          │
          ▼
     ┌──────────┐  exit observed   ┌─────────┐  outputs ended,     ┌───────────┐
     │ running  │ ───────────────▶ │  ended  │  stdin done         │ complete  │
     │ attached │                  │attached │ ──────────────────▶ │ detached  │
     └──────────┘                  └─────────┘   (automatic)       └───────────┘
          │  release, or image restart
          ▼
     ┌──────────────────────────┐
     │ detached, status unknown │   waiting or stopping signals SPXInvalidHandle
     └──────────────────────────┘
```

A child can end before its output does: bytes may still sit in the pipe, or a grandchild may still
hold it open. So the Poller keeps servicing an ended child until both outputs have ended, and only
then closes what is still open and gives the process identifier back. From then on the `SPXChildProcess` is plain Pharo data — its Exit Status and
collected output stay readable.

Because the Poller holds every attached child, a running child can never be garbage-collected. There
is no finalizer: the identifiers are given back when the child completes, or when `release` is sent.

### Waiting and callbacks

Your code and the Poller are different Pharo Processes touching the same child, so its state is
guarded. One monitor guards everything about a child: `SPXChildProcess` creates it and shares it with
its `SPXChildInput` and its two `SPXChildOutput`s. A tick of the Poller is one critical section;
`waitForExit`, `upToEnd` and `nextPutAll:` wait on the monitor and are woken when a tick changed
something.

A Pharo monitor gives itself up only one level when it waits. Waiting while it is entered twice would
keep it taken, and the Poller could never service that child again. `SPXMonitor` signals an error in
that case, so such a mistake fails at once instead of hanging.

The Poller's own list of children, and each delivery queue, are guarded by a plain mutex: there
nobody waits for a condition.

The monitor of a child does not cover what all children share: `SPXSubprocessLibrary` keeps one error holder,
one read buffer, the list of released processes and the table of write memory. Each of its process backend
messages therefore runs inside one mutex of its own, so that the Poller cannot slip in between a
call to the Shim and the reading of its outcome.

The places the Shim writes its answers to (the error code, the three answers of an exit poll, the
bytes read) are kept by `SPXSubprocessLibrary` and reused for every call; the mutex makes that safe. A fresh one
per call was measured about a third slower, because a byte array handed to C gets pinned. One per
child was rejected: no faster, and it would lean on the child's monitor and put an FFI detail in the
domain objects. The class comment of `SPXSubprocessLibrary` records this.

An error while servicing one child does not stop the Poller. That child is given up, as `release` gives
one up: its piped streams are closed, and its process is released, or forgotten if its exit was
already reported, so that it stays neither a zombie nor a set of open pipes in the image. A step the
Shim refuses is skipped, and the image detaches from the child anyway. The reason is kept in the
message of the `SPXInvalidHandle` it signals from then on. The other children carry on. Only the
children of an earlier image session are detached without touching the Shim, because their
identifiers then belong to someone else.

Callbacks (`onStdout:`, `onStdoutLine:`, `onExit:` …) do not run in the Poller. Each child has an
`SPXDeliveryQueue`, a Pharo Process that exists only while there is something to deliver. A slow
callback therefore delays neither the Poller nor other children, and one child's callbacks run in
order: the exit callback is scheduled after the last output.

Where collected bytes go is a strategy object: an `SPXCollectingSink` keeps them for reading, an
`SPXCallbackSink` schedules the callback, an `SPXLineCallbackSink` once per line. That is why output given to a callback cannot be read too.

### Saving and restarting the image

Identifiers are only valid in the VM process that spawned the child. After the image
is saved and started again they mean nothing, or worse, something else. `SPXSpawner` is registered with the session manager; at image start it tells
every child of the old session to forget its identifiers *without calling the Shim*, drops the default
spawner, and has `SPXSubprocessLibrary` forget the released children it was still polling and its write memory. Those children answer `SPXInvalidHandle`; new spawns work normally.

### Who owns which memory

| Memory | Owner | Lifetime |
|---|---|---|
| program, argument and environment strings | `SPXSpawnArguments`, C heap | freed right after `spx_spawn` returns |
| read buffer (64 KiB) | `SPXSubprocessLibrary`, Pharo heap | reused; bytes are copied out after each read |
| written bytes | Pharo heap | POSIX writes them during the call; Windows copies them first |
| write state (Windows only) | `SPXSubprocessLibrary`, C heap, one per piped stdin | from spawn until that stdin is closed |
| process identifier | `SPXChildProcess` | until the child completes or is released |
| stream identifiers | `SPXChildInput`, `SPXChildOutput` | until the stream is closed |

All FFI calls are made on the VM thread and none of them can call back into Pharo, so a `ByteArray`
passed to a call cannot move while the call runs.

## Limits

- Latency: up to 50 ms before an idle child's first output or its exit is noticed. Requests from the
  image (spawn, write, close) are not delayed.
- Collected output is unbounded.
- No process groups: stopping a child does not stop its own children.
- No pseudo-terminal: a child sees pipes, not a terminal, and may buffer or format its output
  differently.
- On Windows `.bat` and `.cmd` files cannot be spawned directly: spawning one fails, and the search in
  `PATH` skips them.
