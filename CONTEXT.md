# Subprocess

Spawning and talking to operating-system child processes from a Pharo image, through a small C library.

## Language

**Command**:
A description of what to run, built and run on the spot: program, arguments, working directory, environment and stream wiring.
_Avoid_: Process spec, launch config

**Spawn**:
To start a Child Process from a Command.
_Avoid_: Fork, launch, exec

**Child Process**:
An operating-system process that was spawned from a Command, running or finished.
_Avoid_: Process, subprocess, task

**Pharo Process**:
A green thread inside the Pharo image. Always written in full, never shortened to "process".
_Avoid_: Process, thread

**Stream**:
One of the three byte channels of a Child Process: stdin, stdout or stderr.
_Avoid_: Pipe, channel, handle

**Stream Wiring**:
Where a Stream of a Child Process is connected: a pipe to the image, the image's own stream (inherit), nowhere (null), or a file.
_Avoid_: Redirection, stdio mode

**Exit Status**:
How a Child Process ended: an exit code, or the signal that terminated it.
_Avoid_: Return code, exit value

**Result**:
The Exit Status of a finished Child Process together with everything it wrote to stdout and stderr.
_Avoid_: Output, response

**Terminate**:
To ask a Child Process to stop. Graceful on POSIX, forced on Windows.
_Avoid_: Stop, cancel

**Kill**:
To force a Child Process to stop immediately.
_Avoid_: Abort, destroy

**Release**:
To give up a Child Process: its Streams are closed and it is forgotten, but it is not stopped.
_Avoid_: Close, free, dispose

**Poller**:
The single Pharo Process that services every live Child Process.
_Avoid_: Watcher, scheduler, event loop

**Shim**:
The C library that performs the operating-system calls on behalf of the image.
_Avoid_: Plugin, native library, wrapper

**Process Backend**:
What the image asks to spawn a **Child Process** and to reach it afterwards. In a running image it is the **Shim**; in tests it is a scripted stand-in.
_Avoid_: Shim (for the role), driver, system
