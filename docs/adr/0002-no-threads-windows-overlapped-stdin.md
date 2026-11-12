# No threads in the shim: Windows stdin is an overlapped named pipe

Windows anonymous pipes have no non-blocking mode. Rather than add a helper thread per Stream, or accept stdin writes that can freeze the image, the Windows backend reads stdout/stderr with `PeekNamedPipe` and makes stdin a named pipe opened for overlapped I/O. A write copies the caller's bytes into a shim-owned buffer and reports "would block" while a previous write is still pending.

This is why the stdin pipe is created differently from the other two on Windows, and why the shim copies written bytes there but not on POSIX.
