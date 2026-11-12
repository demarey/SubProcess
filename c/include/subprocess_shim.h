/* Subprocess shim: spawn Child Processes and talk to their Streams without ever blocking. */
#ifndef SUBPROCESS_SHIM_H
#define SUBPROCESS_SHIM_H

#ifdef _WIN32
#define SP_API __declspec(dllexport)
#else
#define SP_API __attribute__((visibility("default")))
#endif

#ifdef __cplusplus
extern "C" {
#endif

/* Changes whenever a signature or a constant of this header changes. */
#define SP_ABI_VERSION 1
SP_API int sp_abi_version(void);

/* A Child Process that was spawned by the shim. */
typedef struct sp_child sp_child;

/* Outcomes shared by all calls. */
#define SP_OK 0
#define SP_WOULD_BLOCK -1 /* nothing can be transferred right now; try again later */
#define SP_EOF -2         /* the Stream has ended */
#define SP_ERROR -3       /* the operating-system error code is reported separately */

/* Streams of a Child Process. */
#define SP_STDIN 0
#define SP_STDOUT 1
#define SP_STDERR 2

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
 * On SP_OK `*out` is the new Child Process; on SP_ERROR `*os_error` says why. */
SP_API int sp_spawn(const char *program, const char *const argv[], const char *const envp[],
                    const char *cwd, int stdin_wiring, int stdout_wiring, int stderr_wiring,
                    int flags, sp_child **out, int *os_error);

/* Reads up to `capacity` bytes from SP_STDOUT or SP_STDERR. Never waits.
 * Answers the number of bytes read (> 0), SP_WOULD_BLOCK, SP_EOF or SP_ERROR. */
SP_API int sp_read(sp_child *child, int stream, void *bytes, int capacity);

/* Writes up to `count` bytes to stdin. Never waits.
 * Answers the number of bytes accepted (> 0), SP_WOULD_BLOCK or SP_ERROR. */
SP_API int sp_write(sp_child *child, const void *bytes, int count);

/* Ends the Child Process's stdin. Answers SP_WOULD_BLOCK while bytes accepted by sp_write
 * are still on their way (Windows only): try again later. */
SP_API int sp_close_stdin(sp_child *child);

/* Reports whether the Child Process has ended, and how. Never waits. */
SP_API int sp_poll_exit(sp_child *child, int *exited, int *exit_code, int *term_signal);

/* Asks the Child Process to stop (SIGTERM; forced on Windows). Harmless once it has ended. */
SP_API int sp_terminate(sp_child *child);

/* Forces the Child Process to stop. Harmless once it has ended. */
SP_API int sp_kill(sp_child *child);

/* Sends a signal to the Child Process. POSIX only: answers SP_ERROR on Windows. */
SP_API int sp_signal(sp_child *child, int signal_number);

/* The operating-system identifier of the Child Process. */
SP_API long sp_pid(sp_child *child);

/* The operating-system error code of the last call on this Child Process that answered SP_ERROR. */
SP_API int sp_os_error(sp_child *child);

/* Writes the UTF-8, NUL-terminated description of an operating-system error code into `message`. */
SP_API int sp_error_message(int os_error, char *message, int capacity);

/* Gives up the Child Process without stopping it: its Streams are closed and the handle is freed. */
SP_API void sp_release(sp_child *child);

#ifdef __cplusplus
}
#endif

#endif
