/* Subprocess shim: spawn Child Processes and talk to their Streams without ever blocking.
 *
 * The shim is stateless: it keeps nothing between two calls. Spawning hands the caller a process
 * identifier and a stream identifier per piped Stream; the caller holds them and passes them back.
 * So it is also the caller who must not use an identifier again once it was released or closed,
 * and who must not poll or signal a process whose exit was already reported (see spx_poll_exit).
 * A process identifier that spx_spawn cannot have answered (0, a negative one, or one outside the range
 * of the platform's process identifiers) is refused with SPX_ERROR: EINVAL on POSIX,
 * ERROR_INVALID_HANDLE on Windows. On POSIX it would otherwise reach every process or a process group. */
#ifndef SPX_SUBPROCESS_H
#define SPX_SUBPROCESS_H

#include <stdint.h>

#ifdef _WIN32
#define SPX_API __declspec(dllexport)
#else
#define SPX_API __attribute__((visibility("default")))
#endif

#ifdef __cplusplus
extern "C" {
#endif

/* Changes whenever a signature or a constant of this header changes. */
#define SPX_ABI_VERSION 1
SPX_API int spx_abi_version(void);

/* What the shim identifies a Child Process or one of its Streams by. Always 64 bits wide, so that
 * the same foreign-function signatures fit every platform. */
typedef int64_t spx_id;

/* Outcomes shared by all calls. */
#define SPX_OK 0
#define SPX_WOULD_BLOCK -1 /* nothing can be transferred right now; try again later */
#define SPX_EOF -2         /* the Stream has ended */
#define SPX_ERROR -3       /* `*os_error` holds the operating-system error code, or the one below */

/* The error code of spx_spawn where the system cannot give a child a working directory: Linux before
 * glibc 2.29. No operating-system error code is negative. */
#define SPX_CWD_UNSUPPORTED -1

/* Streams of a Child Process, also the indexes into the `streams` of spx_spawn. */
#define SPX_STDIN 0
#define SPX_STDOUT 1
#define SPX_STDERR 2

/* The stream identifier of a Stream that is not piped to the caller. */
#define SPX_NO_STREAM ((spx_id)-1)

/* Stream Wiring. */
#define SPX_PIPE 0    /* connected to the caller through spx_read / spx_write */
#define SPX_INHERIT 1 /* the caller's own stream */
#define SPX_NULL 2    /* connected to nowhere */
#define SPX_FILE 3    /* a file, named in `paths`: read from for stdin; replaced, or created, for stdout and stderr */

/* Spawn flags. */
#define SPX_MERGE_STDERR 1 /* stderr joins stdout; the stderr wiring is ignored */
#define SPX_SHOW_CONSOLE 2 /* Windows: let the child open a console window; ignored elsewhere */
/* Windows: join argv[1..] into the command line as they are, without quoting them for the C runtime.
 * For programs that parse their command line by rules of their own, such as cmd.exe. Ignored elsewhere. */
#define SPX_VERBATIM_ARGUMENTS 4

/* Spawns `program` with the NULL-terminated `argv` (argv[0] included).
 * A `program` without a directory part is searched in PATH; a relative one is relative to the caller's
 * working directory, whatever `cwd` is. `envp` is the complete NULL-terminated environment ("NAME=value"),
 * or NULL to inherit the caller's. `cwd` is the child's working directory, or NULL to inherit it.
 * `paths[SPX_STDIN..SPX_STDERR]` names the file of each Stream wired to SPX_FILE, and is ignored for the
 * others; `paths` itself may be NULL when no Stream is. A relative path is relative to the caller's working
 * directory, whatever `cwd` is. A file that cannot be opened fails the spawn: nothing is started.
 * All strings are UTF-8.
 * On SPX_OK `*process` identifies the new Child Process and `streams[SPX_STDIN..SPX_STDERR]` its piped
 * Streams, SPX_NO_STREAM for the others. The caller owns them: each stream must be closed with spx_close
 * and the process given up with spx_release. */
SPX_API int spx_spawn(const char *program, const char *const argv[], const char *const envp[],
                    const char *cwd, int stdin_wiring, int stdout_wiring, int stderr_wiring,
                    const char *const paths[3], int flags, spx_id *process, spx_id streams[3], int *os_error);

/* Reads up to `capacity` bytes from a stdout or stderr stream. Never waits.
 * Answers the number of bytes read (> 0), SPX_WOULD_BLOCK, SPX_EOF or SPX_ERROR. */
SPX_API int spx_read(spx_id stream, void *bytes, int capacity, int *os_error);

/* How many bytes of memory writing to one stdin stream needs between calls; 0 where it needs none.
 * The caller allocates that much per stdin stream, filled with zeros, at an address that never
 * changes, passes it as `write_state` to spx_write and spx_close, and frees it after spx_close. */
SPX_API int spx_write_state_size(void);

/* Writes up to `count` bytes to a stdin stream. Never waits.
 * Answers the number of bytes accepted (> 0), SPX_WOULD_BLOCK or SPX_ERROR. */
SPX_API int spx_write(spx_id stream, void *write_state, const void *bytes, int count, int *os_error);

/* Closes a stream. For a stdin stream pass its `write_state`, for the others NULL.
 * Answers SPX_WOULD_BLOCK while bytes accepted by spx_write are still on their way, unless `force`
 * is not 0: then they are dropped. After SPX_OK the stream identifier must not be used again. */
SPX_API int spx_close(spx_id stream, void *write_state, int force, int *os_error);

/* Reports whether the Child Process has ended, and how. Never waits.
 * The exit is reported once: after `*exited` was set, the caller must not poll or signal this
 * process again, because the operating system may give its identifier to an unrelated process. */
SPX_API int spx_poll_exit(spx_id process, int *exited, int *exit_code, int *term_signal, int *os_error);

/* Asks the Child Process to stop (SIGTERM; forced on Windows). */
SPX_API int spx_terminate(spx_id process, int *os_error);

/* Forces the Child Process to stop. */
SPX_API int spx_kill(spx_id process, int *os_error);

/* Sends a signal to the Child Process. POSIX only: answers SPX_ERROR on Windows. */
SPX_API int spx_signal(spx_id process, int signal_number, int *os_error);

/* The operating-system identifier of the Child Process. */
SPX_API long spx_pid(spx_id process);

/* Gives up the process identifier, without stopping the Child Process. Call it once per spawn.
 * On POSIX a child whose exit was never reported stays a zombie until it is polled: release it
 * only after spx_poll_exit reported its exit, or keep polling it. */
SPX_API void spx_release(spx_id process);

/* Writes the UTF-8, NUL-terminated description of an operating-system error code into `message`. */
SPX_API int spx_error_message(int os_error, char *message, int capacity);

#ifdef __cplusplus
}
#endif

#endif
