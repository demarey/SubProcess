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
| `SP_WOULD_BLOCK` | `-1` | nothing can be done right now, ask again later |
| `SP_EOF` | `-2` | the Stream has ended |
| `SP_ERROR` | `-3` | it failed; the operating-system error code is kept separately |

"Ask again later" is the job of the **Poller**, a Pharo Process that comes back regularly. Waiting is
then done in Pharo, with ordinary monitors, and suspends only the Pharo Process that waits.

```
 Pharo image                                              operating system
┌──────────────────────────────────────────────┐
│ SPCommand ──spawn──▶ SPSystem                 │
│                        │ creates              │
│                        ▼                      │
│ your code ◀──wait── SPChildProcess ◀─service─ SPPoller (one Pharo Process)
│                        │  stdin / stdout / stderr          │
│                        ▼                                   ▼
│                     SPLibrary  ── UFFI, same thread ──▶ subprocess_shim ──▶ pipes, child
└──────────────────────────────────────────────┘
```

The two decisions that are hard to reverse are recorded as ADRs:
[polling instead of a VM semaphore](adr/0001-polling-not-vm-semaphore.md) and
[no threads on Windows](adr/0002-no-threads-windows-overlapped-stdin.md).

## The C interface

The whole interface is [subprocess_shim.h](../c/include/subprocess_shim.h): thirteen functions around
an opaque handle, `sp_child *`.

| Function | Purpose |
|---|---|
| `sp_spawn` | start a Child Process, answer its handle |
| `sp_read` | read from stdout or stderr |
| `sp_write`, `sp_close_stdin` | write to stdin, end it |
| `sp_poll_exit` | has it ended, and how |
| `sp_terminate`, `sp_kill`, `sp_signal` | stop it |
| `sp_pid` | its operating-system identifier |
| `sp_os_error`, `sp_error_message` | why the last call failed |
| `sp_release` | close the Streams and free the handle, without stopping the child |
| `sp_abi_version` | the version of this interface |

Signatures are identical on all platforms. Strings are UTF-8 everywhere; the Windows backend converts
to UTF-16. The Shim only moves bytes: text decoding, merging environment variables and timeouts are
done in Pharo.

## Spawning on macOS and Linux

[sp_posix.c](../c/src/sp_posix.c) uses `posix_spawnp`, not `fork` + `exec`: forking a process the size
of a Pharo VM is slow, and `posix_spawn` reports a missing program directly as an error code.

1. **Open the Streams.** For each Stream wired as a pipe, a pipe is created. Both ends are marked
   close-on-exec, so no *other* child inherits them. The image's end is made non-blocking. If a pipe
   end happens to be numbered 0, 1 or 2 it is moved higher, because those numbers are about to be
   reassigned in the child. A Stream wired to *null* gets `/dev/null`; an *inherited* one gets nothing.
2. **Describe the child's setup** as `posix_spawn` file actions: `dup2` each child end onto 0, 1, 2
   (this also clears close-on-exec for the copy), `dup2(1, 2)` when stderr is merged, then change
   directory.
3. **Pin the program path.** The directory change happens before the program is looked up, so a
   relative program path is made absolute first. Otherwise it would be resolved against the child's
   directory and not the image's.
4. **Reset SIGPIPE.** The VM may ignore SIGPIPE, and ignored signals are inherited. A child that
   ignores SIGPIPE breaks shell pipelines, so it is reset to the default.
5. **Spawn**, then close the child's ends in the image.

### Exit and zombies

`sp_poll_exit` calls `waitpid(pid, WNOHANG)` on that one pid — never on `-1`, which would steal the
exit status of processes spawned by other code in the VM. Once reaped, the status is cached in the
handle and the pid is never used again: after reaping, the pid may belong to an unrelated process, so
`sp_kill` on an ended child does nothing.

A child released while still running would become a zombie when it ends, since nobody waits for it.
`sp_release` therefore remembers its pid in a small list, and every later `sp_spawn` or `sp_release`
collects the ones that have ended.

### Broken pipes

Writing to a pipe whose reader is gone raises SIGPIPE, which would kill the VM. On macOS the stdin
pipe is marked `F_SETNOSIGPIPE`. Linux has no such flag for pipes, so `sp_write` blocks SIGPIPE for
the calling thread, writes, and discards the pending signal if the write failed with `EPIPE`. Either
way the caller just gets `SP_ERROR`.

## Spawning on Windows

[sp_win32.c](../c/src/sp_win32.c) uses `CreateProcessW`. Windows differs in four ways that shape the
code.

- **No argument array.** A process receives one command-line string. The Shim builds it from the
  argument array with the quoting rules of the Microsoft C runtime, so that the child parses back
  exactly what was given.
- **Program lookup.** `CreateProcess` would also search the current directory, a classic security
  surprise. The Shim resolves the program itself: a name without a directory part is searched in
  `PATH` only, trying each extension of `PATHEXT`.
- **Handle inheritance.** By default a child inherits every inheritable handle of the VM. The Shim
  passes an explicit list (`PROC_THREAD_ATTRIBUTE_HANDLE_LIST`) holding only the three Stream handles.
- **No non-blocking pipes.**
  - *Output:* `PeekNamedPipe` says how many bytes are waiting, and exactly that many are read.
  - *Input:* stdin is a named pipe opened for overlapped I/O. `sp_write` copies the bytes into a
    buffer the Shim owns and starts one overlapped write. The bytes count as accepted immediately;
    until that write completes, further writes answer `SP_WOULD_BLOCK`, and so does
    `sp_close_stdin` — closing earlier would cancel the write and lose data.

Windows has no signals: `sp_terminate` and `sp_kill` both call `TerminateProcess`, `sp_signal` fails,
and an Exit Status never has a terminating signal. A child is created without a console window unless
`SP_SHOW_CONSOLE` is given. The environment block is sorted, as Windows expects.

## The Pharo side

### One call path

`SPCommand>>spawn` asks an `SPSystem`, which holds the three things spawning needs: the Shim
(`SPLibrary`), the Poller, and the environment variables of the image. The system asks the Shim for a
handle, wraps it in an `SPChildProcess`, and hands that to the Poller.

`SPLibrary` is the only class that knows the C functions. Everything else talks to "a shim" through
ten messages (`spawn:environment:`, `read:of:`, `write:startingAt:to:`, `closeStdin:`,
`exitStatusOf:`, `terminate:`, `kill:`, `signal:to:`, `pidOf:`, `release:`). That is the seam the unit
tests use: `SPFakeShim` answers the same messages with scripted children.

### What the Poller does

The Poller is one Pharo Process at `lowIOPriority`, above the UI, so that a busy image still services
its children. Each *tick* it sends `service` to every live child, which:

1. asks the Shim whether the child has ended;
2. writes pending stdin bytes, or closes stdin if that was requested and everything is sent;
3. reads stdout, then stderr, until there is nothing more right now.

Reading is capped at 16 reads of 64 KiB per Stream and tick, so a child that never stops writing
cannot keep the Poller to itself.

Between ticks the Poller sleeps: 1 ms after a tick in which something happened, doubling up to 50 ms
while nothing does. It starts with the first child and ends when no child is left, so an image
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
     │ detached, status unknown │   waiting or stopping signals SPInvalidHandle
     └──────────────────────────┘
```

A child can end before its output does: bytes may still sit in the pipe, or a grandchild may still
hold it open. So the Poller keeps servicing an ended child until both outputs have ended, and only
then releases the handle. From then on the `SPChildProcess` is plain Pharo data — its Exit Status and
collected output stay readable.

Because the Poller holds every attached child, a running child can never be garbage-collected. There
is no finalizer: the handle is released when the child completes, or when `release` is sent.

### Waiting and callbacks

`SPChildProcess`, `SPChildOutput` and `SPChildInput` each own a monitor. `waitForExit`, `upToEnd` and
`nextPutAll:` wait on it; the Poller signals it after a tick that changed something.

Callbacks (`onStdout:`, `onStderr:`, `onExit:`) do not run in the Poller. Each child has an
`SPDeliveryQueue`, a Pharo Process that exists only while there is something to deliver. A slow
callback therefore delays neither the Poller nor other children, and one child's callbacks run in
order: the exit callback is scheduled after the last output.

Where collected bytes go is a strategy object: an `SPCollectingSink` keeps them for reading, an
`SPCallbackSink` schedules the callback. That is why output given to a callback cannot be read too.

### Saving and restarting the image

A handle is a C pointer into the memory of one VM process. After the image is saved and started
again it points nowhere. `SPSystem` is registered with the session manager; at image start it tells
every child of the old session to forget its handle *without calling the Shim*, and drops the default
system. Those children answer `SPInvalidHandle`; new spawns work normally.

### Who owns which memory

| Memory | Owner | Lifetime |
|---|---|---|
| program, argument and environment strings | `SPSpawnArguments`, C heap | freed right after `sp_spawn` returns |
| read buffer (64 KiB) | `SPLibrary`, Pharo heap | reused; bytes are copied out after each read |
| written bytes | Pharo heap | POSIX writes them during the call; Windows copies them first |
| handle | the Shim | until `sp_release` |

All FFI calls are made on the VM thread and none of them can call back into Pharo, so a `ByteArray`
passed to a call cannot move while the call runs.

## Limits

- Latency: up to 50 ms before an idle child's first output or its exit is noticed.
- Collected output is unbounded.
- No process groups: stopping a child does not stop its own children.
- No pseudo-terminal: a child sees pipes, not a terminal, and may buffer or format its output
  differently.
- On Windows `.bat` and `.cmd` files cannot be spawned directly.
