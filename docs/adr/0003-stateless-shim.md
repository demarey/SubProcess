# The shim is stateless: the image holds the identifiers

The shim first handed out an opaque pointer per Child Process and kept its descriptors, cached exit status, last error and a list of released pids behind it. We replaced that by a shim that keeps nothing between two calls: `sp_spawn` answers a process identifier and one stream identifier per piped Stream as plain 64-bit numbers, every call takes the identifiers it needs and returns its own error code, and the image holds them in an `SPShimHandle`.

We chose this because a pointer into C memory whose lifetime the image must manage is the kind of state that crashes a VM when it goes wrong, while a wrong number gets an error back; and because everything about a child is then visible in the image. The price is that three rules the shim used to enforce are now the caller's: never poll or signal a process whose exit was already reported, close each stream once, and keep polling released children so they do not stay zombies. `SPLibrary` enforces all three.

One piece of state cannot disappear: on Windows an overlapped write to stdin needs memory at a fixed address until it completes (see ADR 0002). The caller allocates it — `sp_write_state_size` bytes per stdin stream, outside the Pharo heap — and passes it to `sp_write` and `sp_close`. On macOS and Linux that size is 0.

## Considered options

- **Keep the opaque handle.** Less for the caller to get right, but C memory with a lifetime, and hidden state.
- **Stateless with `PIPE_NOWAIT` on Windows.** No write memory at all, but Microsoft documents that pipe mode as deprecated.
- **Stateless except for a shim-owned Windows writer object.** Smallest change, but two kinds of identifiers and the lifetime problem again for one of them.
