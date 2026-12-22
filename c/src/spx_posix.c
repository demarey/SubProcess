/* POSIX backend (macOS, Linux). A process identifier is the pid, a stream identifier the file descriptor. */
#define _GNU_SOURCE
#include "spx_subprocess.h"

#include <dlfcn.h>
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
#ifdef __GLIBC__
#include <gnu/libc-version.h>
#endif

extern char **environ;

#define STREAM_COUNT 3
#define NO_FD -1
#define FIRST_FD_ABOVE_STANDARD_STREAMS 3
#define MERGED_INTO_STDOUT -1 /* internal Stream Wiring of stderr under SPX_MERGE_STDERR */

/* Both ends of one Stream while a spawn is being prepared. */
typedef struct {
    int child_end;
    int image_end;
} stream_ends;

static int fail(int *os_error, int error) {
    *os_error = error;
    return SPX_ERROR;
}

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
    int child_reads = stream == SPX_STDIN;
    ends->child_end = fds[child_reads ? 0 : 1];
    ends->image_end = fds[child_reads ? 1 : 0];
    int error = 0;
    if (!error) error = move_above_standard_streams(&ends->child_end);
    if (!error) error = move_above_standard_streams(&ends->image_end);
    if (!error) error = keep_out_of_other_children(ends->child_end);
    if (!error) error = keep_out_of_other_children(ends->image_end);
    if (!error) error = never_wait_on(ends->image_end);
    if (!error && stream == SPX_STDIN) error = never_raise_sigpipe_on(ends->image_end);
    return error;
}

static int open_nowhere(stream_ends *ends) {
    ends->child_end = open("/dev/null", O_RDWR | O_CLOEXEC);
    if (ends->child_end < 0) return errno;
    return move_above_standard_streams(&ends->child_end);
}

#define CREATED_FILE_PERMISSIONS 0666 /* narrowed by the umask, as a shell's ">" does */

/* stdin reads the file; stdout and stderr replace it, creating it if needed. */
static int open_file(int stream, const char *path, stream_ends *ends) {
    if (!path) return EINVAL;
    int mode = stream == SPX_STDIN ? O_RDONLY : O_WRONLY | O_CREAT | O_TRUNC;
    ends->child_end = open(path, mode | O_CLOEXEC, CREATED_FILE_PERMISSIONS);
    if (ends->child_end < 0) return errno;
    return move_above_standard_streams(&ends->child_end);
}

static int open_stream(int stream, int wiring, const char *path, stream_ends *ends) {
    switch (wiring) {
    case SPX_PIPE: return open_pipe(stream, ends);
    case SPX_NULL: return open_nowhere(ends);
    case SPX_FILE: return open_file(stream, path, ends);
    case SPX_INHERIT:
    case MERGED_INTO_STDOUT: return 0;
    default: return EINVAL;
    }
}

static int open_streams(const int wirings[STREAM_COUNT], const char *const paths[STREAM_COUNT],
                        stream_ends ends[STREAM_COUNT]) {
    for (int stream = 0; stream < STREAM_COUNT; stream++) {
        int error = open_stream(stream, wirings[stream], paths ? paths[stream] : NULL, &ends[stream]);
        if (error) return error;
    }
    return 0;
}

/* The image's other descriptors (the VM opens files and sockets without close-on-exec) must not
 * reach the child: only its three Streams do. */
#ifdef POSIX_SPAWN_CLOEXEC_DEFAULT
/* macOS: the child gets only the descriptors the file actions name. */
#define SPAWN_FLAGS_KEEPING_DESCRIPTORS_OUT POSIX_SPAWN_CLOEXEC_DEFAULT

static int keep_other_descriptors_out(posix_spawn_file_actions_t *actions) {
    (void)actions;
    return 0;
}

static int keep_inherited(posix_spawn_file_actions_t *actions, int stream) {
    return posix_spawn_file_actions_addinherit_np(actions, stream);
}
#else
/* Linux: an older glibc has no "close from" file action, so each descriptor is closed by name. */
#include <dirent.h>
#define SPAWN_FLAGS_KEEPING_DESCRIPTORS_OUT 0

static int is_closed_on_exec(int fd) {
    int flags = fcntl(fd, F_GETFD);
    return flags < 0 || (flags & FD_CLOEXEC);
}

static int keep_other_descriptors_out(posix_spawn_file_actions_t *actions) {
    DIR *descriptors = opendir("/proc/self/fd");
    if (!descriptors) return errno;
    int listing = dirfd(descriptors), error = 0;
    for (struct dirent *entry; !error && (entry = readdir(descriptors));) {
        if (entry->d_name[0] == '.') continue;
        int fd = atoi(entry->d_name);
        if (fd < FIRST_FD_ABOVE_STANDARD_STREAMS || fd == listing || is_closed_on_exec(fd)) continue;
        error = posix_spawn_file_actions_addclose(actions, fd);
    }
    closedir(descriptors);
    return error;
}

static int keep_inherited(posix_spawn_file_actions_t *actions, int stream) {
    (void)actions;
    (void)stream;
    return 0;
}
#endif

/* Stream numbers double as the child's descriptor numbers, so stdout must be connected before stderr merges into it. */
static int connect_streams(posix_spawn_file_actions_t *actions, const int wirings[STREAM_COUNT],
                           const stream_ends ends[STREAM_COUNT]) {
    for (int stream = 0; stream < STREAM_COUNT; stream++) {
        int source = wirings[stream] == MERGED_INTO_STDOUT ? SPX_STDOUT : ends[stream].child_end;
        int error = source == NO_FD ? keep_inherited(actions, stream)
                                    : posix_spawn_file_actions_adddup2(actions, source, stream);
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

typedef int (*add_chdir_function)(posix_spawn_file_actions_t *, const char *);

#ifdef __APPLE__
static add_chdir_function find_add_chdir(void) {
    return posix_spawn_file_actions_addchdir_np;
}
#else
/* glibc has it since 2.29. It is looked up by name, because a library that named it could neither be built
 * nor loaded with an older glibc, not even to spawn without a working directory. */
static add_chdir_function find_add_chdir(void) {
    return (add_chdir_function)dlsym(RTLD_DEFAULT, "posix_spawn_file_actions_addchdir_np");
}
#endif

static int enter_working_directory(posix_spawn_file_actions_t *actions, const char *cwd) {
    if (!cwd) return 0;
    add_chdir_function add_chdir = find_add_chdir();
    return add_chdir ? add_chdir(actions, cwd) : SPX_CWD_UNSUPPORTED;
}

/* The image may ignore SIGPIPE; a child must start with the default so that pipelines behave. */
static int restore_default_signals(posix_spawnattr_t *attributes) {
    sigset_t defaults;
    sigemptyset(&defaults);
    sigaddset(&defaults, SIGPIPE);
    return posix_spawnattr_setsigdefault(attributes, &defaults);
}

static int set_spawn_flags(posix_spawnattr_t *attributes) {
    return posix_spawnattr_setflags(attributes, POSIX_SPAWN_SETSIGDEF | SPAWN_FLAGS_KEEPING_DESCRIPTORS_OUT);
}

/* Hands the caller's ends of the Streams over to the caller. */
static void hand_over_streams(stream_ends ends[STREAM_COUNT], spx_id streams[STREAM_COUNT]) {
    for (int stream = 0; stream < STREAM_COUNT; stream++) {
        streams[stream] = ends[stream].image_end == NO_FD ? SPX_NO_STREAM : ends[stream].image_end;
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
                            const char *const paths[STREAM_COUNT], stream_ends ends[STREAM_COUNT], pid_t *pid) {
    char absolute_program[PATH_MAX];
    char *const *environment = envp ? (char *const *)envp : environ;
    int error = 0;
    program = pin_program_path(program, cwd, absolute_program, &error);
    if (!error) error = restore_default_signals(&setup->attributes);
    if (!error) error = set_spawn_flags(&setup->attributes);
    /* Before the Streams: a spawn that is refused must not have emptied the files they write to. */
    if (!error) error = enter_working_directory(&setup->actions, cwd);
    if (!error) error = open_streams(wirings, paths, ends);
    if (!error) error = keep_other_descriptors_out(&setup->actions);
    if (!error) error = connect_streams(&setup->actions, wirings, ends);
    if (!error) error = posix_spawnp(pid, program, &setup->actions, &setup->attributes, (char *const *)argv, environment);
    return error;
}

int spx_spawn(const char *program, const char *const argv[], const char *const envp[],
             const char *cwd, int stdin_wiring, int stdout_wiring, int stderr_wiring,
             const char *const paths[3], int flags, spx_id *process, spx_id streams[3], int *os_error) {
    const int wirings[STREAM_COUNT] = {stdin_wiring, stdout_wiring,
                                       flags & SPX_MERGE_STDERR ? MERGED_INTO_STDOUT : stderr_wiring};
    stream_ends ends[STREAM_COUNT] = {{NO_FD, NO_FD}, {NO_FD, NO_FD}, {NO_FD, NO_FD}};
    spawn_setup setup;
    pid_t pid = 0;

    int error = init_setup(&setup);
    if (!error) {
        error = spawn_with_setup(&setup, program, argv, envp, cwd, wirings, paths, ends, &pid);
        destroy_setup(&setup);
    }
    if (error) {
        close_ends(ends);
        return fail(os_error, error);
    }
    *process = pid;
    hand_over_streams(ends, streams);
    close_ends(ends);
    return SPX_OK;
}

/* Answers the transfer outcome for a failed read() or write(). */
static int transfer_failure(int *os_error) {
    return errno == EAGAIN || errno == EWOULDBLOCK ? SPX_WOULD_BLOCK : fail(os_error, errno);
}

int spx_read(spx_id stream, void *bytes, int capacity, int *os_error) {
    for (;;) {
        ssize_t count = read((int)stream, bytes, (size_t)capacity);
        if (count > 0) return (int)count;
        if (count == 0) return SPX_EOF;
        if (errno != EINTR) return transfer_failure(os_error);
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

/* A pipe needs no memory between two writes. */
int spx_write_state_size(void) {
    return 0;
}

int spx_write(spx_id stream, void *write_state, const void *bytes, int count, int *os_error) {
    (void)write_state;
    for (;;) {
        ssize_t written = write_without_sigpipe((int)stream, bytes, (size_t)count);
        if (written >= 0) return (int)written;
        if (errno != EINTR) return transfer_failure(os_error);
    }
}

/* Nothing accepted by spx_write is ever still on its way: closing never has to wait. */
int spx_close(spx_id stream, void *write_state, int force, int *os_error) {
    (void)write_state;
    (void)force;
    return close((int)stream) < 0 ? fail(os_error, errno) : SPX_OK;
}

/* Only a positive pid names one process: -1 means every process, 0 and below a process group. An
 * identifier outside the range of pid_t would become one of those once truncated. */
static int is_process_id(spx_id process) {
    return process > 0 && process <= INT_MAX;
}

int spx_poll_exit(spx_id process, int *exited, int *exit_code, int *term_signal, int *os_error) {
    if (!is_process_id(process)) return fail(os_error, EINVAL);
    int status;
    pid_t reaped = waitpid((pid_t)process, &status, WNOHANG);
    if (reaped < 0) return fail(os_error, errno);
    *exited = reaped != 0;
    if (*exited) {
        *exit_code = WIFEXITED(status) ? WEXITSTATUS(status) : 0;
        *term_signal = WIFSIGNALED(status) ? WTERMSIG(status) : 0;
    }
    return SPX_OK;
}

int spx_signal(spx_id process, int signal_number, int *os_error) {
    if (!is_process_id(process)) return fail(os_error, EINVAL);
    return kill((pid_t)process, signal_number) < 0 ? fail(os_error, errno) : SPX_OK;
}

int spx_terminate(spx_id process, int *os_error) {
    return spx_signal(process, SIGTERM, os_error);
}

int spx_kill(spx_id process, int *os_error) {
    return spx_signal(process, SIGKILL, os_error);
}

long spx_pid(spx_id process) {
    return (long)process;
}

/* A pid is only a number: there is nothing to give back. */
void spx_release(spx_id process) {
    (void)process;
}

static const char *glibc_version(void) {
#ifdef __GLIBC__
    return gnu_get_libc_version();
#else
    return "of an unknown version";
#endif
}

int spx_error_message(int os_error, char *message, int capacity) {
    if (os_error == SPX_CWD_UNSUPPORTED)
        snprintf(message, (size_t)capacity, "setting a working directory needs glibc 2.29 or later, this system has glibc %s",
                 glibc_version());
    else
        snprintf(message, (size_t)capacity, "%s", strerror(os_error));
    return SPX_OK;
}
