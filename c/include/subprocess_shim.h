/* Subprocess shim: spawn Child Processes and talk to their Streams without ever blocking.
 *
 * The shim is stateless: it keeps nothing between two calls. Spawning hands the caller a process
 * identifier and a stream identifier per piped Stream; the caller holds them and passes them back.
 * So it is also the caller who must not use an identifier again once it was released or closed,
 * and who must not poll or signal a process whose exit was already reported (see sp_poll_exit). */
#ifndef SUBPROCESS_SHIM_H
#define SUBPROCESS_SHIM_H

#include <stdint.h>

#ifdef _WIN32
#define SP_API __declspec(dllexport)
#else
#define SP_API __attribute__((visibility("default")))
#endif

#ifdef __cplusplus
extern "C" {
#endif

/* Changes whenever a signature or a constant of this header changes. */
#define SP_ABI_VERSION 2
SP_API int sp_abi_version(void);

/* What the shim identifies a Child Process or one of its Streams by. Always 64 bits wide, so that
 * the same foreign-function signatures fit every platform. */
typedef int64_t sp_id;

/* Outcomes shared by all calls. */
#define SP_OK 0
#define SP_WOULD_BLOCK -1 /* nothing can be transferred right now; try again later */
#define SP_EOF -2         /* the Stream has ended */
#define SP_ERROR -3       /* `*os_error` holds the operating-system error code */

/* Streams of a Child Process, also the indexes into the `streams` of sp_spawn. */
#define SP_STDIN 0
#define SP_STDOUT 1
#define SP_STDERR 2

/* The stream identifier of a Stream that is not piped to the caller. */
#define SP_NO_STREAM ((sp_id)-1)

/* Stream Wiring. */
#define SP_PIPE 0    /* connected to the caller through sp_read / sp_write */
#define SP_INHERIT 1 /* the caller's own stream */
#define SP_NULL 2    /* connected to nowhere */

/* Spawn flags. */
#define SP_MERGE_STDERR 1 /* stderr joins stdout; the stderr wiring is ignored */
#define SP_SHOW_CONSOLE 2 /* Windows: let the child open a console window; ignored elsewhere */

/* Spawns `program` with the NULL-terminated `argv` (argv[0] included).
 * A `program` without a directory part is searched in PATH; a relative one is relative to the caller's
 * working directory, whatever `cwd` is. `envp` is the complete NULL-terminated environment ("NAME=value"),
 * or NULL to inherit the caller's. `cwd` is the child's working directory, or NULL to inherit it.
 * All strings are UTF-8.
 * On SP_OK `*process` identifies the new Child Process and `streams[SP_STDIN..SP_STDERR]` its piped
 * Streams, SP_NO_STREAM for the others. The caller owns them: each stream must be closed with sp_close
 * and the process given up with sp_release. */
SP_API int sp_spawn(const char *program, const char *const argv[], const char *const envp[],
                    const char *cwd, int stdin_wiring, int stdout_wiring, int stderr_wiring,
                    int flags, sp_id *process, sp_id streams[3], int *os_error);

/* Reads up to `capacity` bytes from a stdout or stderr stream. Never waits.
 * Answers the number of bytes read (> 0), SP_WOULD_BLOCK, SP_EOF or SP_ERROR. */
SP_API int sp_read(sp_id stream, void *bytes, int capacity, int *os_error);

/* How many bytes of memory writing to one stdin stream needs between calls; 0 where it needs none.
 * The caller allocates that much per stdin stream, filled with zeros, at an address that never
 * changes, passes it as `write_state` to sp_write and sp_close, and frees it after sp_close. */
SP_API int sp_write_state_size(void);

/* Writes up to `count` bytes to a stdin stream. Never waits.
 * Answers the number of bytes accepted (> 0), SP_WOULD_BLOCK or SP_ERROR. */
SP_API int sp_write(sp_id stream, void *write_state, const void *bytes, int count, int *os_error);

/* Closes a stream. For a stdin stream pass its `write_state`, for the others NULL.
 * Answers SP_WOULD_BLOCK while bytes accepted by sp_write are still on their way, unless `force`
 * is not 0: then they are dropped. After SP_OK the stream identifier must not be used again. */
SP_API int sp_close(sp_id stream, void *write_state, int force, int *os_error);

/* Reports whether the Child Process has ended, and how. Never waits.
 * The exit is reported once: after `*exited` was set, the caller must not poll or signal this
 * process again, because the operating system may give its identifier to an unrelated process. */
SP_API int sp_poll_exit(sp_id process, int *exited, int *exit_code, int *term_signal, int *os_error);

/* Asks the Child Process to stop (SIGTERM; forced on Windows). */
SP_API int sp_terminate(sp_id process, int *os_error);

/* Forces the Child Process to stop. */
SP_API int sp_kill(sp_id process, int *os_error);

/* Sends a signal to the Child Process. POSIX only: answers SP_ERROR on Windows. */
SP_API int sp_signal(sp_id process, int signal_number, int *os_error);

/* The operating-system identifier of the Child Process. */
SP_API long sp_pid(sp_id process);

/* Gives up the process identifier, without stopping the Child Process. Call it once per spawn.
 * On POSIX a child whose exit was never reported stays a zombie until it is polled: release it
 * only after sp_poll_exit reported its exit, or keep polling it. */
SP_API void sp_release(sp_id process);

/* Writes the UTF-8, NUL-terminated description of an operating-system error code into `message`. */
SP_API int sp_error_message(int os_error, char *message, int capacity);

#ifdef __cplusplus
}
#endif

#endif
