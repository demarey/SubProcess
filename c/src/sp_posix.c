/* POSIX backend (macOS, Linux). */
#define _GNU_SOURCE
#include "subprocess_shim.h"

#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

#define STREAM_COUNT 3
#define NO_FD -1
#define FIRST_FD_ABOVE_STANDARD_STREAMS 3
#define MERGED_INTO_STDOUT -1 /* internal Stream Wiring of stderr under SP_MERGE_STDERR */

struct sp_child {
    pid_t pid;
    int stream_fds[STREAM_COUNT]; /* the image's end of each piped Stream, or NO_FD */
    int exited;
    int exit_code;
    int term_signal;
    int os_error;
};

/* Both ends of one Stream while a spawn is being prepared. */
typedef struct {
    int child_end;
    int image_end;
} stream_ends;

static void close_fd(int *fd) {
    if (*fd != NO_FD) close(*fd);
    *fd = NO_FD;
}

static void close_ends(stream_ends ends[STREAM_COUNT]) {
    for (int stream = 0; stream < STREAM_COUNT; stream++) {
        close_fd(&ends[stream].child_end);
        close_fd(&ends[stream].image_end);
    }
}

/* Children released while still running. They are collected on later calls so none stays a zombie. */
static pid_t *released_pids;
static size_t released_count, released_capacity;

static void collect_released_children(void) {
    size_t still_running = 0;
    for (size_t i = 0; i < released_count; i++) {
        if (waitpid(released_pids[i], NULL, WNOHANG) == 0) released_pids[still_running++] = released_pids[i];
    }
    released_count = still_running;
}

static void remember_released_child(pid_t pid) {
    if (released_count == released_capacity) {
        size_t capacity = released_capacity ? released_capacity * 2 : 8;
        pid_t *grown = realloc(released_pids, capacity * sizeof *grown);
        if (!grown) return; /* out of memory: this one child may stay a zombie */
        released_pids = grown;
        released_capacity = capacity;
    }
    released_pids[released_count++] = pid;
}

/* A descriptor numbered 0-2 would be clobbered while the child's standard streams are set up. */
static int move_above_standard_streams(int *fd) {
    if (*fd >= FIRST_FD_ABOVE_STANDARD_STREAMS) return 0;
    int moved = fcntl(*fd, F_DUPFD_CLOEXEC, FIRST_FD_ABOVE_STANDARD_STREAMS);
    if (moved < 0) return errno;
    close(*fd);
    *fd = moved;
    return 0;
}

static int keep_out_of_other_children(int fd) {
    return fcntl(fd, F_SETFD, FD_CLOEXEC) < 0 ? errno : 0;
}

static int never_wait_on(int fd) {
    return fcntl(fd, F_SETFL, O_NONBLOCK) < 0 ? errno : 0;
}

/* Writing to a Stream whose reader is gone must answer an error, not raise SIGPIPE in the image. */
static int never_raise_sigpipe_on(int fd) {
#ifdef F_SETNOSIGPIPE
    return fcntl(fd, F_SETNOSIGPIPE, 1) < 0 ? errno : 0;
#else
    (void)fd; /* handled around each write instead, see write_without_sigpipe */
    return 0;
#endif
}

static int open_pipe(int stream, stream_ends *ends) {
    int fds[2];
    if (pipe(fds) < 0) return errno;
    int child_reads = stream == SP_STDIN;
    ends->child_end = fds[child_reads ? 0 : 1];
    ends->image_end = fds[child_reads ? 1 : 0];
    int error = 0;
    if (!error) error = move_above_standard_streams(&ends->child_end);
    if (!error) error = move_above_standard_streams(&ends->image_end);
    if (!error) error = keep_out_of_other_children(ends->child_end);
    if (!error) error = keep_out_of_other_children(ends->image_end);
    if (!error) error = never_wait_on(ends->image_end);
    if (!error && stream == SP_STDIN) error = never_raise_sigpipe_on(ends->image_end);
    return error;
}

static int open_nowhere(stream_ends *ends) {
    ends->child_end = open("/dev/null", O_RDWR | O_CLOEXEC);
    if (ends->child_end < 0) return errno;
    return move_above_standard_streams(&ends->child_end);
}

static int open_stream(int stream, int wiring, stream_ends *ends) {
    switch (wiring) {
    case SP_PIPE: return open_pipe(stream, ends);
    case SP_NULL: return open_nowhere(ends);
    case SP_INHERIT:
    case MERGED_INTO_STDOUT: return 0;
    default: return EINVAL;
    }
}

static int open_streams(const int wirings[STREAM_COUNT], stream_ends ends[STREAM_COUNT]) {
    for (int stream = 0; stream < STREAM_COUNT; stream++) {
        int error = open_stream(stream, wirings[stream], &ends[stream]);
        if (error) return error;
    }
    return 0;
}

/* Stream numbers double as the child's descriptor numbers, so stdout must be connected before stderr merges into it. */
static int connect_streams(posix_spawn_file_actions_t *actions, const int wirings[STREAM_COUNT],
                           const stream_ends ends[STREAM_COUNT]) {
    for (int stream = 0; stream < STREAM_COUNT; stream++) {
        int source = wirings[stream] == MERGED_INTO_STDOUT ? SP_STDOUT : ends[stream].child_end;
        if (source == NO_FD) continue; /* inherited */
        int error = posix_spawn_file_actions_adddup2(actions, source, stream);
        if (error) return error;
    }
    return 0;
}

static int has_directory_part(const char *program) {
    return strchr(program, '/') != NULL;
}

/* The child's working directory is changed before the program is looked up, so a relative program
 * path must be pinned to the caller's working directory first. Answers the path to spawn. */
static const char *pin_program_path(const char *program, const char *cwd, char absolute[PATH_MAX], int *error) {
    if (!cwd || program[0] == '/' || !has_directory_part(program)) return program;
    if (!realpath(program, absolute)) {
        *error = errno;
        return program;
    }
    return absolute;
}

static int enter_working_directory(posix_spawn_file_actions_t *actions, const char *cwd) {
    return cwd ? posix_spawn_file_actions_addchdir_np(actions, cwd) : 0;
}

/* The image may ignore SIGPIPE; a child must start with the default so that pipelines behave. */
static int restore_default_signals(posix_spawnattr_t *attributes) {
    sigset_t defaults;
    sigemptyset(&defaults);
    sigaddset(&defaults, SIGPIPE);
    int error = posix_spawnattr_setsigdefault(attributes, &defaults);
    if (!error) error = posix_spawnattr_setflags(attributes, POSIX_SPAWN_SETSIGDEF);
    return error;
}

/* Hands the image's ends of the Streams over to the Child Process. */
static void adopt_streams(sp_child *child, stream_ends ends[STREAM_COUNT]) {
    for (int stream = 0; stream < STREAM_COUNT; stream++) {
        child->stream_fds[stream] = ends[stream].image_end;
        ends[stream].image_end = NO_FD;
    }
}

/* Everything posix_spawn needs besides the program and its arguments. */
typedef struct {
    posix_spawn_file_actions_t actions;
    posix_spawnattr_t attributes;
} spawn_setup;

static int init_setup(spawn_setup *setup) {
    int error = posix_spawn_file_actions_init(&setup->actions);
    if (error) return error;
    error = posix_spawnattr_init(&setup->attributes);
    if (error) posix_spawn_file_actions_destroy(&setup->actions);
    return error;
}

static void destroy_setup(spawn_setup *setup) {
    posix_spawnattr_destroy(&setup->attributes);
    posix_spawn_file_actions_destroy(&setup->actions);
}

static int spawn_with_setup(spawn_setup *setup, const char *program, const char *const argv[],
                            const char *const envp[], const char *cwd, const int wirings[STREAM_COUNT],
                            stream_ends ends[STREAM_COUNT], pid_t *pid) {
    char absolute_program[PATH_MAX];
    char *const *environment = envp ? (char *const *)envp : environ;
    int error = 0;
    program = pin_program_path(program, cwd, absolute_program, &error);
    if (!error) error = restore_default_signals(&setup->attributes);
    if (!error) error = open_streams(wirings, ends);
    if (!error) error = connect_streams(&setup->actions, wirings, ends);
    if (!error) error = enter_working_directory(&setup->actions, cwd);
    if (!error) error = posix_spawnp(pid, program, &setup->actions, &setup->attributes, (char *const *)argv, environment);
    return error;
}

int sp_spawn(const char *program, const char *const argv[], const char *const envp[],
             const char *cwd, int stdin_wiring, int stdout_wiring, int stderr_wiring,
             int flags, sp_child **out, int *os_error) {
    const int wirings[STREAM_COUNT] = {stdin_wiring, stdout_wiring,
                                       flags & SP_MERGE_STDERR ? MERGED_INTO_STDOUT : stderr_wiring};
    stream_ends ends[STREAM_COUNT] = {{NO_FD, NO_FD}, {NO_FD, NO_FD}, {NO_FD, NO_FD}};
    spawn_setup setup;
    sp_child *child = calloc(1, sizeof *child);

    collect_released_children();
    int error = child ? init_setup(&setup) : ENOMEM;
    if (!error) {
        error = spawn_with_setup(&setup, program, argv, envp, cwd, wirings, ends, &child->pid);
        destroy_setup(&setup);
    }
    if (error) {
        close_ends(ends);
        free(child);
        *os_error = error;
        return SP_ERROR;
    }
    adopt_streams(child, ends);
    close_ends(ends);
    *out = child;
    return SP_OK;
}

static int fail(sp_child *child, int os_error) {
    child->os_error = os_error;
    return SP_ERROR;
}

/* Answers the transfer outcome for a failed read() or write(). */
static int transfer_failure(sp_child *child) {
    return errno == EAGAIN || errno == EWOULDBLOCK ? SP_WOULD_BLOCK : fail(child, errno);
}

int sp_read(sp_child *child, int stream, void *bytes, int capacity) {
    for (;;) {
        ssize_t count = read(child->stream_fds[stream], bytes, (size_t)capacity);
        if (count > 0) return (int)count;
        if (count == 0) return SP_EOF;
        if (errno != EINTR) return transfer_failure(child);
    }
}

#ifdef F_SETNOSIGPIPE
static ssize_t write_without_sigpipe(int fd, const void *bytes, size_t count) {
    return write(fd, bytes, count);
}
#else
/* Linux cannot disable SIGPIPE per pipe: hold it back for this thread and discard the one a failed write raised. */
static ssize_t write_without_sigpipe(int fd, const void *bytes, size_t count) {
    sigset_t sigpipe, previous;
    sigemptyset(&sigpipe);
    sigaddset(&sigpipe, SIGPIPE);
    pthread_sigmask(SIG_BLOCK, &sigpipe, &previous);
    ssize_t written = write(fd, bytes, count);
    int write_error = errno;
    if (written < 0 && write_error == EPIPE && !sigismember(&previous, SIGPIPE)) {
        const struct timespec no_wait = {0, 0};
        sigtimedwait(&sigpipe, NULL, &no_wait);
    }
    pthread_sigmask(SIG_SETMASK, &previous, NULL);
    errno = write_error;
    return written;
}
#endif

int sp_write(sp_child *child, const void *bytes, int count) {
    for (;;) {
        ssize_t written = write_without_sigpipe(child->stream_fds[SP_STDIN], bytes, (size_t)count);
        if (written >= 0) return (int)written;
        if (errno != EINTR) return transfer_failure(child);
    }
}

int sp_close_stdin(sp_child *child) {
    close_fd(&child->stream_fds[SP_STDIN]);
    return SP_OK;
}

int sp_os_error(sp_child *child) {
    return child->os_error;
}

/* Collects the Exit Status once the Child Process has ended; afterwards the pid must not be used. */
static int reap_if_exited(sp_child *child) {
    if (child->exited) return SP_OK;
    int status;
    pid_t reaped = waitpid(child->pid, &status, WNOHANG);
    if (reaped < 0) return SP_ERROR;
    if (reaped == child->pid) {
        child->exited = 1;
        child->exit_code = WIFEXITED(status) ? WEXITSTATUS(status) : 0;
        child->term_signal = WIFSIGNALED(status) ? WTERMSIG(status) : 0;
    }
    return SP_OK;
}

int sp_poll_exit(sp_child *child, int *exited, int *exit_code, int *term_signal) {
    if (reap_if_exited(child) != SP_OK) return fail(child, errno);
    *exited = child->exited;
    if (child->exited) {
        *exit_code = child->exit_code;
        *term_signal = child->term_signal;
    }
    return SP_OK;
}

/* A reaped pid may already belong to an unrelated process, so only a child not yet reaped is signalled. */
int sp_signal(sp_child *child, int signal_number) {
    if (reap_if_exited(child) != SP_OK) return fail(child, errno);
    if (child->exited) return SP_OK;
    return kill(child->pid, signal_number) < 0 ? fail(child, errno) : SP_OK;
}

int sp_terminate(sp_child *child) {
    return sp_signal(child, SIGTERM);
}

int sp_kill(sp_child *child) {
    return sp_signal(child, SIGKILL);
}

long sp_pid(sp_child *child) {
    return (long)child->pid;
}

int sp_error_message(int os_error, char *message, int capacity) {
    snprintf(message, (size_t)capacity, "%s", strerror(os_error));
    return SP_OK;
}

void sp_release(sp_child *child) {
    for (int stream = 0; stream < STREAM_COUNT; stream++) close_fd(&child->stream_fds[stream]);
    collect_released_children();
    if (reap_if_exited(child) == SP_OK && !child->exited) remember_released_child(child->pid);
    free(child);
}
