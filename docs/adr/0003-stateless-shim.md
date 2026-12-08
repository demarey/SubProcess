# The shim is stateless: the image holds the identifiers

The shim first handed out an opaque pointer per Child Process and kept its descriptors, cached exit status, last error and a list of released pids behind it. We replaced that by a shim that keeps nothing between two calls: `spx_spawn` answers a process identifier and one stream identifier per piped Stream as plain 64-bit numbers, every call takes the identifiers it needs and returns its own error code, and the image holds them in the objects they belong to: the process identifier in `SPXChildProcess`, each stream identifier in its `SPXChildInput` or `SPXChildOutput`.

We chose this because a pointer into C memory whose lifetime the image must manage is the kind of state that crashes a VM when it goes wrong, while a wrong number gets an error back; and because everything about a child is then visible in the image. The price is that three rules the shim used to enforce are now the caller's: never poll or signal a process whose exit was already reported, close each stream once, and keep polling released children so they do not stay zombies. Each rule has one owner: `SPXChildProcess` the first, the stream objects the second, `SPXSubprocessLibrary` the third; the fake backend of the unit tests signals an error when one is broken.

We first kept the identifiers together in one handle object per child. That duplicated what the domain objects already knew — exit seen, stdin closed, output ended — so it was removed.

One piece of state cannot disappear: on Windows an overlapped write to stdin needs memory at a fixed address until it completes (see ADR 0002). The caller allocates it — `spx_write_state_size` bytes per stdin stream, outside the Pharo heap — and passes it to `spx_write` and `spx_close`. It is an FFI matter, so `SPXSubprocessLibrary` keeps it privately, in a table from stdin identifier to memory, and the domain objects never see it. On macOS and Linux that size is 0.

## Considered options

- **Keep the opaque handle.** Less for the caller to get right, but C memory with a lifetime, and hidden state.
- **Stateless with `PIPE_NOWAIT` on Windows.** No write memory at all, but Microsoft documents that pipe mode as deprecated.
- **Stateless except for a shim-owned Windows writer object.** Smallest change, but two kinds of identifiers and the lifetime problem again for one of them.
