/* Tests of the C interface, run with greatest (greatest.h, vendored from
 * https://github.com/silentbicycle/greatest, v1.5.0).
 *
 *   spx_tests <path to spx_test_helper> [greatest options: -v, -s SUITE, -t TEST, -l, -h]
 *
 * Every test runs between the setup and the teardown of one fixture: whatever a test spawned or changed
 * is undone even when an assertion ends it early. */
#include "greatest.h"

#include <errno.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include "subprocess_shim.h"

#ifdef _WIN32
#include <windows.h>
#define ROOT_DIRECTORY "C:\\"
#define IS_BROKEN_PIPE(os_error) ((os_error) == ERROR_BROKEN_PIPE || (os_error) == ERROR_NO_DATA)
#define PATH_SEPARATORS "\\/"
static void sleep_ms(int ms) { Sleep((DWORD)ms); }
#else
#include <fcntl.h>
#include <signal.h>
#include <sys/wait.h>
#include <unistd.h>
#define ROOT_DIRECTORY "/"
#define IS_BROKEN_PIPE(os_error) ((os_error) == EPIPE)
#define PATH_SEPARATORS "/"
static void sleep_ms(int ms) { usleep((useconds_t)ms * 1000); }
#endif

#define MAX_IDLE_MS 5000 /* how long a test waits for a child that makes no progress */

/* Compares two integers, each evaluated once, and shows both when they differ. */
#define ASSERT_INTm(message, expected, actual)                                  \
    do {                                                                       \
        long spx_expected = (long)(expected), spx_actual = (long)(actual);     \
        ASSERT_EQ_FMTm(message, spx_expected, spx_actual, "%ld");              \
    } while (0)
#define ASSERT_INT(expected, actual) ASSERT_INTm(#actual, expected, actual)

static const char *helper;

/* --- children ---------------------------------------------------------- */

/* Everything a test may vary when spawning; zero means "the default". */
typedef struct {
    const char *program; /* default: the test helper */
    const char *args[4];
    const char *const *envp;
    const char *cwd;
    int wirings[3];
    int flags;
} spawn_options;

/* A Child Process as the caller of the shim holds it: the shim itself keeps nothing between calls. */
typedef struct {
    spx_id process;
    spx_id streams[3];
    void *write_state; /* the memory spx_write needs for stdin, owned by the caller */
    int os_error;      /* of the last call that answered SPX_ERROR */
} test_child;

/* The children of the running test, given up by the teardown. */
#define MAX_CHILDREN 8
static test_child *spawned[MAX_CHILDREN];

static void track(test_child *child) {
    for (int i = 0; i < MAX_CHILDREN; i++)
        if (!spawned[i]) {
            spawned[i] = child;
            return;
        }
}

/* Gives the child up: closes what is still open and forgets it, without stopping it. */
static void release(test_child *child) {
    for (int stream = SPX_STDIN; stream <= SPX_STDERR; stream++)
        if (child->streams[stream] != SPX_NO_STREAM) spx_close(child->streams[stream], child->write_state, 1, &child->os_error);
    spx_release(child->process);
    free(child->write_state);
    free(child);
}

static test_child *spawn_with(spawn_options options) {
    const char *program = options.program ? options.program : helper;
    const char *argv[] = {program, options.args[0], options.args[1], options.args[2], options.args[3], NULL};
    test_child *child = calloc(1, sizeof *child);
    if (spx_spawn(program, argv, options.envp, options.cwd, options.wirings[SPX_STDIN], options.wirings[SPX_STDOUT],
                 options.wirings[SPX_STDERR], options.flags, &child->process, child->streams, &child->os_error) != SPX_OK) {
        free(child);
        return NULL;
    }
    child->write_state = calloc(1, (size_t)spx_write_state_size() + 1);
    track(child);
    return child;
}

static test_child *spawn_helper(const char *mode, const char *arg) {
    return spawn_with((spawn_options){.args = {mode, arg}});
}

static int close_stdin(test_child *child) {
    int outcome = spx_close(child->streams[SPX_STDIN], child->write_state, 0, &child->os_error);
    if (outcome == SPX_OK) child->streams[SPX_STDIN] = SPX_NO_STREAM;
    return outcome;
}

static int wait_for_exit(test_child *child, int *exit_code, int *term_signal) {
    for (int idle_ms = 0; idle_ms < MAX_IDLE_MS; idle_ms++) {
        int exited = 0;
        if (spx_poll_exit(child->process, &exited, exit_code, term_signal, &child->os_error) != SPX_OK) return 0;
        if (exited) return 1;
        sleep_ms(1);
    }
    return 0;
}

/* Reads `stream` until it ends; answers the byte count, or -1 on error or if it never ends. */
static long read_until_end(test_child *child, int stream, char *into, long capacity) {
    long total = 0;
    for (int idle_ms = 0; idle_ms < MAX_IDLE_MS;) {
        int n = spx_read(child->streams[stream], into + total, (int)(capacity - total), &child->os_error);
        if (n == SPX_EOF) return total;
        if (n == SPX_WOULD_BLOCK) { sleep_ms(1); idle_ms++; continue; }
        if (n <= 0) return -1;
        total += n;
    }
    return -1;
}

/* Everything the child writes to stdout until it ends. Valid until the next call. */
static const char *stdout_of(test_child *child) {
    static char bytes[4096];
    memset(bytes, 0, sizeof bytes);
    if (!child) return "<not spawned>";
    if (read_until_end(child, SPX_STDOUT, bytes, sizeof bytes - 1) < 0) return "<not ended>";
    return bytes;
}

/* Reads both output Streams side by side until both end, counting the bytes of each. */
static int drain_outputs(test_child *child, long *stdout_count, long *stderr_count) {
    static char chunk[65536];
    long *counts[] = {NULL, stdout_count, stderr_count};
    int ended[] = {1, 0, 0};
    *stdout_count = *stderr_count = 0;
    for (int idle_ms = 0; idle_ms < MAX_IDLE_MS && !(ended[SPX_STDOUT] && ended[SPX_STDERR]);) {
        int progressed = 0;
        for (int stream = SPX_STDOUT; stream <= SPX_STDERR; stream++) {
            if (ended[stream]) continue;
            int n = spx_read(child->streams[stream], chunk, sizeof chunk, &child->os_error);
            if (n == SPX_EOF) ended[stream] = 1;
            else if (n > 0) { *counts[stream] += n; progressed = 1; }
            else if (n != SPX_WOULD_BLOCK) return 0;
        }
        if (!progressed) { sleep_ms(1); idle_ms++; }
    }
    return ended[SPX_STDOUT] && ended[SPX_STDERR];
}

/* --- environment of the test program ----------------------------------- */

/* Sets an environment variable of the test program itself. */
static void set_own_env(const char *name, const char *value) {
#ifdef _WIN32
    _putenv_s(name, value);
#else
    setenv(name, value, 1);
#endif
}

/* The tests look programs up in the real PATH, cmd.exe for instance, so a test that changes it gets it
 * back. On Windows the wide one is kept, which a narrow copy could garble. */
#ifdef _WIN32
static wchar_t *saved_path;

static void save_own_path(void) {
    const wchar_t *path = _wgetenv(L"PATH");
    saved_path = _wcsdup(path ? path : L"");
}

static void restore_own_path(void) {
    _wputenv_s(L"PATH", saved_path);
    free(saved_path);
}
#else
static char *saved_path;

static void save_own_path(void) {
    const char *path = getenv("PATH");
    if (!path) path = "";
    saved_path = malloc(strlen(path) + 1);
    strcpy(saved_path, path);
}

static void restore_own_path(void) {
    setenv("PATH", saved_path, 1);
    free(saved_path);
}
#endif

#ifdef _WIN32
/* A batch file runs under cmd.exe, which parses its command line by rules of its own: arguments
 * quoted for the C runtime could then inject commands. Batch files go through shellCommand: only. */
static const wchar_t *const batch_files[] = {L"spx-only-batch.bat", L"spx-only-batch.cmd"};

static const wchar_t *batch_directory(void) {
    static wchar_t directory[MAX_PATH];
    if (!*directory) {
        GetTempPathW(MAX_PATH, directory);
        wcscat(directory, L"spx-batch-test");
    }
    return directory;
}

static void batch_file_path(const wchar_t *name, wchar_t path[MAX_PATH]) {
    _snwprintf(path, MAX_PATH, L"%ls\\%ls", batch_directory(), name);
}

static void create_batch_files(void) {
    CreateDirectoryW(batch_directory(), NULL);
    for (int i = 0; i < 2; i++) {
        wchar_t path[MAX_PATH];
        batch_file_path(batch_files[i], path);
        FILE *file = _wfopen(path, L"w");
        if (file) {
            fputs("@echo ran\r\n", file);
            fclose(file);
        }
    }
}

static void remove_batch_files(void) {
    for (int i = 0; i < 2; i++) {
        wchar_t path[MAX_PATH];
        batch_file_path(batch_files[i], path);
        DeleteFileW(path);
    }
    RemoveDirectoryW(batch_directory());
}
#endif

/* --- fixture ----------------------------------------------------------- */

static void set_up(void *unused) {
    (void)unused;
    save_own_path();
}

/* Runs after every test, also after a failed assertion ended it. */
static void tear_down(void *unused) {
    (void)unused;
    for (int i = 0; i < MAX_CHILDREN; i++)
        if (spawned[i]) {
            release(spawned[i]);
            spawned[i] = NULL;
        }
    restore_own_path();
#ifdef _WIN32
    remove_batch_files();
#endif
}

/* greatest forgets the setup and teardown when a suite ends: each suite starts with this. */
static void use_fixture(void) {
    SET_SETUP(set_up, NULL);
    SET_TEARDOWN(tear_down, NULL);
}

/* --- processes --------------------------------------------------------- */

TEST child_exit_code_is_reported(void) {
    test_child *child = spawn_helper("exit", "7");
    ASSERT(child != NULL);
    int exit_code = -1, term_signal = -1;
    ASSERT(wait_for_exit(child, &exit_code, &term_signal));
    ASSERT_INT(7, exit_code);
    ASSERT_INT(0, term_signal);
    PASS();
}

TEST spawning_a_missing_program_fails_with_the_os_error(void) {
    const char *argv[] = {"/no/such/program", NULL};
    spx_id process = 0, streams[3];
    int os_error = 0;
    ASSERT_INT(SPX_ERROR, spx_spawn(argv[0], argv, NULL, NULL, SPX_PIPE, SPX_PIPE, SPX_PIPE, 0, &process, streams, &os_error));
    ASSERT_INT(ENOENT, os_error);
    PASS();
}

TEST running_child_is_not_reported_as_exited(void) {
    test_child *child = spawn_helper("sleep", "200");
    ASSERT(child != NULL);
    int exited = 1, exit_code = -1, term_signal = -1;
    ASSERT_INT(SPX_OK, spx_poll_exit(child->process, &exited, &exit_code, &term_signal, &child->os_error));
    ASSERT(!exited);
    ASSERT(wait_for_exit(child, &exit_code, &term_signal));
    PASS();
}

/* What ending a child with each stop request looks like on this platform. */
#ifdef _WIN32
#define ASSERT_STOPPED(exit_code, term_signal, signal_number) ASSERT((exit_code) != 0)
#else
#define ASSERT_STOPPED(exit_code, term_signal, signal_number) ASSERT_INT(signal_number, term_signal)
#endif

TEST terminated_child_ends(void) {
    test_child *child = spawn_helper("sleep", "10000");
    ASSERT(child != NULL);
    ASSERT_INT(SPX_OK, spx_terminate(child->process, &child->os_error));
    int exit_code = -1, term_signal = -1;
    ASSERT(wait_for_exit(child, &exit_code, &term_signal));
    ASSERT_STOPPED(exit_code, term_signal, 15);
    PASS();
}

TEST killed_child_ends(void) {
    test_child *child = spawn_helper("sleep", "10000");
    ASSERT(child != NULL);
    ASSERT_INT(SPX_OK, spx_kill(child->process, &child->os_error));
    int exit_code = -1, term_signal = -1;
    ASSERT(wait_for_exit(child, &exit_code, &term_signal));
    ASSERT_STOPPED(exit_code, term_signal, 9);
    PASS();
}

TEST child_has_a_pid(void) {
    test_child *child = spawn_helper("exit", "0");
    ASSERT(child != NULL);
    ASSERT(spx_pid(child->process) > 0);
    PASS();
}

TEST os_errors_have_a_message(void) {
    char message[256] = {0};
    ASSERT_INT(SPX_OK, spx_error_message(ENOENT, message, sizeof message));
    ASSERT(strlen(message) > 0);
    PASS();
}

TEST shim_reports_its_abi_version(void) {
    ASSERT_INT(1, spx_abi_version());
    PASS();
}

#ifdef _WIN32
TEST sending_a_signal_is_not_supported(void) {
    test_child *child = spawn_helper("sleep", "100");
    ASSERT(child != NULL);
    ASSERT_INT(SPX_ERROR, spx_signal(child->process, 2, &child->os_error));
    PASS();
}
#else
TEST child_ends_with_the_given_signal(void) {
    test_child *child = spawn_helper("sleep", "10000");
    ASSERT(child != NULL);
    ASSERT_INT(SPX_OK, spx_signal(child->process, SIGINT, &child->os_error));
    int exit_code = -1, term_signal = -1;
    ASSERT(wait_for_exit(child, &exit_code, &term_signal));
    ASSERT_INT(SIGINT, term_signal);
    PASS();
}

TEST child_does_not_inherit_an_ignored_sigpipe(void) {
    void (*previous)(int) = signal(SIGPIPE, SIG_IGN);
    test_child *child = spawn_helper("sigpipe", "");
    signal(SIGPIPE, previous);
    ASSERT_STR_EQ("default", stdout_of(child));
    PASS();
}
#endif

/* Identifiers spx_spawn never answers. On POSIX they would reach every process (-1), the image's own
 * process group (0, or 2^32 once truncated to a pid), or reap any child (waitpid(-1)); on Windows
 * (HANDLE)-1 is the image's own process. Only calls that cannot harm anything are tried here: a
 * regression must not make the test kill every process of the user. */
static const spx_id bad_process_ids[] = {0, -1, -2, (spx_id)1 << 32, ((spx_id)1 << 32) - 1};
#define BAD_PROCESS_ID_COUNT (sizeof bad_process_ids / sizeof *bad_process_ids)

#ifdef _WIN32
#define BAD_PROCESS_ID_ERROR ERROR_INVALID_HANDLE
#else
#define BAD_PROCESS_ID_ERROR EINVAL
#endif

/* Names the identifier in the message of a failed assertion. */
static const char *describe(const char *call, spx_id process) {
    static char description[64];
    snprintf(description, sizeof description, "%s %lld", call, (long long)process);
    return description;
}

TEST polling_a_bad_process_identifier_is_refused(void) {
    test_child *running = spawn_helper("sleep", "2000"); /* so that waitpid(-1) would have a child to look at */
    ASSERT(running != NULL);
    for (size_t i = 0; i < BAD_PROCESS_ID_COUNT; i++) {
        int exited = 0, exit_code = 0, term_signal = 0, os_error = 0;
        int outcome = spx_poll_exit(bad_process_ids[i], &exited, &exit_code, &term_signal, &os_error);
        ASSERT_INTm(describe("polling", bad_process_ids[i]), SPX_ERROR, outcome);
        ASSERT_INTm(describe("polling", bad_process_ids[i]), BAD_PROCESS_ID_ERROR, os_error);
    }
    PASS();
}

#ifndef _WIN32
TEST signalling_a_bad_process_identifier_is_refused(void) {
    for (size_t i = 0; i < BAD_PROCESS_ID_COUNT; i++) {
        int os_error = 0;
        int outcome = spx_signal(bad_process_ids[i], 0, &os_error); /* signal 0 only checks; it delivers nothing */
        ASSERT_INTm(describe("signalling", bad_process_ids[i]), SPX_ERROR, outcome);
        ASSERT_INTm(describe("signalling", bad_process_ids[i]), EINVAL, os_error);
    }
    PASS();
}
#endif

SUITE(processes) {
    use_fixture();
    RUN_TEST(child_exit_code_is_reported);
    RUN_TEST(spawning_a_missing_program_fails_with_the_os_error);
    RUN_TEST(running_child_is_not_reported_as_exited);
    RUN_TEST(terminated_child_ends);
    RUN_TEST(killed_child_ends);
    RUN_TEST(child_has_a_pid);
    RUN_TEST(os_errors_have_a_message);
    RUN_TEST(shim_reports_its_abi_version);
#ifdef _WIN32
    RUN_TEST(sending_a_signal_is_not_supported);
#else
    RUN_TEST(child_ends_with_the_given_signal);
    RUN_TEST(child_does_not_inherit_an_ignored_sigpipe);
    RUN_TEST(signalling_a_bad_process_identifier_is_refused);
#endif
    RUN_TEST(polling_a_bad_process_identifier_is_refused);
}

/* --- streams ----------------------------------------------------------- */

TEST stdout_of_child_can_be_read_until_its_end(void) {
    ASSERT_STR_EQ("ooooo", stdout_of(spawn_helper("out", "5")));
    PASS();
}

TEST reading_a_silent_running_child_would_block(void) {
    test_child *child = spawn_helper("sleep", "200");
    ASSERT(child != NULL);
    char byte;
    ASSERT_INT(SPX_WOULD_BLOCK, spx_read(child->streams[SPX_STDOUT], &byte, 1, &child->os_error));
    PASS();
}

TEST stderr_of_child_can_be_read_until_its_end(void) {
    test_child *child = spawn_helper("err", "4");
    ASSERT(child != NULL);
    char bytes[16] = {0};
    ASSERT_INT(4, read_until_end(child, SPX_STDERR, bytes, sizeof bytes));
    ASSERT_STR_EQ("eeee", bytes);
    PASS();
}

TEST large_output_on_both_streams_is_fully_delivered(void) {
    test_child *child = spawn_helper("both", "1048576");
    ASSERT(child != NULL);
    long stdout_count, stderr_count;
    ASSERT(drain_outputs(child, &stdout_count, &stderr_count));
    ASSERT_INT(1048576, stdout_count);
    ASSERT_INT(1048576, stderr_count);
    PASS();
}

TEST merged_stderr_arrives_on_stdout(void) {
    test_child *child = spawn_with((spawn_options){.args = {"both", "3"}, .flags = SPX_MERGE_STDERR});
    ASSERT(child != NULL);
    ASSERT_STR_EQ("oooeee", stdout_of(child));
    char byte;
    ASSERT_INT(SPX_ERROR, spx_read(child->streams[SPX_STDERR], &byte, 1, &child->os_error));
    PASS();
}

TEST merged_stderr_is_not_handed_to_the_caller(void) {
    test_child *child = spawn_with((spawn_options){.args = {"exit", "0"}, .flags = SPX_MERGE_STDERR});
    ASSERT(child != NULL);
    ASSERT(child->streams[SPX_STDERR] == SPX_NO_STREAM);
    PASS();
}

TEST bytes_written_to_stdin_reach_the_child(void) {
    test_child *child = spawn_helper("echo", "");
    ASSERT(child != NULL);
    ASSERT_INT(5, spx_write(child->streams[SPX_STDIN], child->write_state, "hello", 5, &child->os_error));
    ASSERT_INT(SPX_OK, close_stdin(child));
    ASSERT_STR_EQ("hello", stdout_of(child));
    PASS();
}

TEST writing_more_than_the_child_accepts_would_block(void) {
    test_child *child = spawn_helper("sleep", "300");
    ASSERT(child != NULL);
    static char chunk[65536];
    int outcome = 0;
    for (int attempt = 0; attempt < 1000 && outcome >= 0; attempt++) outcome = spx_write(child->streams[SPX_STDIN], child->write_state, chunk, sizeof chunk, &child->os_error);
    ASSERT_INT(SPX_WOULD_BLOCK, outcome);
    PASS();
}

TEST writing_to_an_exited_child_reports_a_broken_pipe(void) {
    test_child *child = spawn_helper("exit", "0");
    ASSERT(child != NULL);
    int exit_code, term_signal;
    ASSERT(wait_for_exit(child, &exit_code, &term_signal));
    ASSERT_INT(SPX_ERROR, spx_write(child->streams[SPX_STDIN], child->write_state, "x", 1, &child->os_error));
    ASSERT(IS_BROKEN_PIPE(child->os_error));
    PASS();
}

TEST writing_after_stdin_was_closed_is_an_error(void) {
    test_child *child = spawn_helper("echo", "");
    ASSERT(child != NULL);
    ASSERT_INT(SPX_OK, close_stdin(child));
    ASSERT_INT(SPX_ERROR, spx_write(child->streams[SPX_STDIN], child->write_state, "x", 1, &child->os_error));
    PASS();
}

TEST closing_an_output_stream_makes_it_unreadable(void) {
    test_child *child = spawn_helper("sleep", "100");
    ASSERT(child != NULL);
    spx_id closed = child->streams[SPX_STDOUT];
    child->streams[SPX_STDOUT] = SPX_NO_STREAM; /* so that the teardown does not close it again */
    ASSERT_INT(SPX_OK, spx_close(closed, NULL, 0, &child->os_error));
    char byte;
    ASSERT_INT(SPX_ERROR, spx_read(closed, &byte, 1, &child->os_error));
    PASS();
}

TEST null_wired_streams_are_not_readable_and_do_not_stall_the_child(void) {
    test_child *child = spawn_with((spawn_options){.args = {"both", "200000"}, .wirings = {SPX_NULL, SPX_NULL, SPX_NULL}});
    ASSERT(child != NULL);
    char byte;
    ASSERT_INT(SPX_ERROR, spx_read(child->streams[SPX_STDOUT], &byte, 1, &child->os_error));
    ASSERT_INT(SPX_ERROR, spx_read(child->streams[SPX_STDERR], &byte, 1, &child->os_error));
    int exit_code = -1, term_signal = -1;
    ASSERT(wait_for_exit(child, &exit_code, &term_signal));
    ASSERT_INT(0, exit_code);
    PASS();
}

TEST null_wired_stdin_is_already_at_its_end(void) {
    ASSERT_STR_EQ("", stdout_of(spawn_with((spawn_options){.args = {"echo"}, .wirings = {SPX_NULL, SPX_PIPE, SPX_PIPE}})));
    PASS();
}

TEST only_piped_streams_are_handed_to_the_caller(void) {
    test_child *child = spawn_with((spawn_options){.args = {"exit", "0"}, .wirings = {SPX_NULL, SPX_PIPE, SPX_INHERIT}});
    ASSERT(child != NULL);
    ASSERT(child->streams[SPX_STDIN] == SPX_NO_STREAM);
    ASSERT(child->streams[SPX_STDOUT] != SPX_NO_STREAM);
    ASSERT(child->streams[SPX_STDERR] == SPX_NO_STREAM);
    PASS();
}

TEST a_child_does_not_hold_the_streams_of_another(void) {
    test_child *echoing = spawn_helper("echo", "");
    test_child *bystander = spawn_helper("sleep", "2000");
    ASSERT(echoing != NULL && bystander != NULL);
    ASSERT_INT(SPX_OK, close_stdin(echoing));
    int exit_code = -1, term_signal = -1;
    for (int attempt = 0, exited = 0; attempt < 1000 && !exited; attempt++) {
        spx_poll_exit(echoing->process, &exited, &exit_code, &term_signal, &echoing->os_error);
        sleep_ms(1);
    }
    ASSERT_INT(0, exit_code); /* it only ends once every writer of its stdin is gone */
    PASS();
}

#ifdef _WIN32
/* The image may write from one native thread and close from another. A write in flight stays pending
 * while the thread that started it lives, so the forced close must cancel it from any thread. */
typedef struct {
    test_child *child;
    HANDLE filled;   /* set once a write is in flight */
    HANDLE finished; /* set by the test: the writing thread may end */
    int outcome;
} stdin_job;

static DWORD WINAPI fill_stdin_and_stay(LPVOID argument) {
    stdin_job *job = argument;
    static char chunk[65536];
    int outcome = 0;
    for (int attempt = 0; attempt < 1000 && outcome >= 0; attempt++)
        outcome = spx_write(job->child->streams[SPX_STDIN], job->child->write_state, chunk, sizeof chunk, &job->child->os_error);
    job->outcome = outcome;
    SetEvent(job->filled);
    WaitForSingleObject(job->finished, INFINITE);
    return 0;
}

static DWORD WINAPI force_close_stdin(LPVOID argument) {
    stdin_job *job = argument;
    job->outcome = spx_close(job->child->streams[SPX_STDIN], job->child->write_state, 1, &job->child->os_error);
    return 0;
}

/* The threads are joined before any assertion: they use the child, which the teardown frees. */
TEST forced_close_cancels_a_write_started_by_another_thread(void) {
    stdin_job job = {spawn_helper("sleep", "5000"), CreateEventW(NULL, TRUE, FALSE, NULL), CreateEventW(NULL, TRUE, FALSE, NULL), 0};
    ASSERT(job.child != NULL);
    HANDLE writer = CreateThread(NULL, 0, fill_stdin_and_stay, &job, 0, NULL);
    WaitForSingleObject(job.filled, INFINITE);
    int write_outcome = job.outcome;
    HANDLE closer = CreateThread(NULL, 0, force_close_stdin, &job, 0, NULL);
    int closed_in_time = WaitForSingleObject(closer, 2000) == WAIT_OBJECT_0;
    SetEvent(job.finished);
    WaitForSingleObject(closer, INFINITE);
    WaitForSingleObject(writer, INFINITE);
    job.child->streams[SPX_STDIN] = SPX_NO_STREAM;
    CloseHandle(writer);
    CloseHandle(closer);
    CloseHandle(job.filled);
    CloseHandle(job.finished);
    ASSERT_INT(SPX_WOULD_BLOCK, write_outcome);
    ASSERT(closed_in_time);
    ASSERT_INT(SPX_OK, job.outcome);
    PASS();
}
#else
/* The output of the child goes to the stdout of this program, which is redirected meanwhile: it is put
 * back before any assertion, or greatest would report into the pipe. */
TEST inherited_stdout_is_the_stdout_of_the_spawner(void) {
    int capture[2], saved_stdout;
    fflush(stdout);
    ASSERT(pipe(capture) == 0);
    saved_stdout = dup(STDOUT_FILENO);
    dup2(capture[1], STDOUT_FILENO);
    test_child *child = spawn_with((spawn_options){.args = {"out", "3"}, .wirings = {SPX_PIPE, SPX_INHERIT, SPX_PIPE}});
    int exit_code = -1, term_signal = -1;
    int ended = child && wait_for_exit(child, &exit_code, &term_signal);
    dup2(saved_stdout, STDOUT_FILENO);
    close(saved_stdout);
    close(capture[1]);
    char bytes[8] = {0};
    long count = read(capture[0], bytes, sizeof bytes - 1);
    close(capture[0]);
    ASSERT(ended);
    ASSERT_INT(3, count);
    ASSERT_STR_EQ("ooo", bytes);
    PASS();
}

/* The VM opens its files and sockets without close-on-exec: a child must not get them. */
TEST child_does_not_inherit_the_other_descriptors_of_the_spawner(void) {
    int own = open("/dev/null", O_RDONLY);
    ASSERT(own >= 0);
    char number[16];
    snprintf(number, sizeof number, "%d", own);
    test_child *child = spawn_helper("fd", number);
    close(own);
    ASSERT_STR_EQ("closed", stdout_of(child));
    PASS();
}
#endif

SUITE(streams) {
    use_fixture();
    RUN_TEST(stdout_of_child_can_be_read_until_its_end);
    RUN_TEST(reading_a_silent_running_child_would_block);
    RUN_TEST(stderr_of_child_can_be_read_until_its_end);
    RUN_TEST(large_output_on_both_streams_is_fully_delivered);
    RUN_TEST(merged_stderr_arrives_on_stdout);
    RUN_TEST(merged_stderr_is_not_handed_to_the_caller);
    RUN_TEST(bytes_written_to_stdin_reach_the_child);
    RUN_TEST(writing_more_than_the_child_accepts_would_block);
    RUN_TEST(writing_to_an_exited_child_reports_a_broken_pipe);
    RUN_TEST(writing_after_stdin_was_closed_is_an_error);
    RUN_TEST(closing_an_output_stream_makes_it_unreadable);
    RUN_TEST(null_wired_streams_are_not_readable_and_do_not_stall_the_child);
    RUN_TEST(null_wired_stdin_is_already_at_its_end);
    RUN_TEST(only_piped_streams_are_handed_to_the_caller);
    RUN_TEST(a_child_does_not_hold_the_streams_of_another);
#ifdef _WIN32
    RUN_TEST(forced_close_cancels_a_write_started_by_another_thread);
#else
    RUN_TEST(inherited_stdout_is_the_stdout_of_the_spawner);
    RUN_TEST(child_does_not_inherit_the_other_descriptors_of_the_spawner);
#endif
}

/* --- programs, arguments and environment ------------------------------- */

TEST child_runs_in_the_given_working_directory(void) {
    ASSERT_STR_EQ(ROOT_DIRECTORY, stdout_of(spawn_with((spawn_options){.args = {"cwd"}, .cwd = ROOT_DIRECTORY})));
    PASS();
}

TEST child_inherits_the_environment_by_default(void) {
    set_own_env("SPX_TEST_INHERITED", "from-parent");
    ASSERT_STR_EQ("from-parent", stdout_of(spawn_helper("env", "SPX_TEST_INHERITED")));
    PASS();
}

TEST given_environment_replaces_the_inherited_one(void) {
    const char *const envp[] = {"SPX_TEST_GIVEN=hello", NULL};
    set_own_env("SPX_TEST_INHERITED", "from-parent");
    ASSERT_STR_EQ("hello", stdout_of(spawn_with((spawn_options){.args = {"env", "SPX_TEST_GIVEN"}, .envp = envp})));
    ASSERT_STR_EQ("<unset>", stdout_of(spawn_with((spawn_options){.args = {"env", "SPX_TEST_INHERITED"}, .envp = envp})));
    PASS();
}

TEST arguments_reach_the_child_unchanged(void) {
    spawn_options options = {.args = {"args", "two words", "", "quote\"and\\backslash"}};
    ASSERT_STR_EQ("[two words][][quote\"and\\backslash]", stdout_of(spawn_with(options)));
    PASS();
}

TEST arguments_with_backslashes_and_quotes_reach_the_child_unchanged(void) {
    spawn_options options = {.args = {"args", "ends with backslash\\", "back\\\\\"slash-quote", "a\tb"}};
    ASSERT_STR_EQ("[ends with backslash\\][back\\\\\"slash-quote][a\tb]", stdout_of(spawn_with(options)));
    PASS();
}

/* On Windows the arguments are joined into the command line as they are, and the child's C runtime splits
 * it again; elsewhere a program receives its arguments one by one, so the flag changes nothing. */
TEST verbatim_arguments_are_not_quoted(void) {
    spawn_options options = {.args = {"args", "\"two words\"", "plain"}, .flags = SPX_VERBATIM_ARGUMENTS};
#ifdef _WIN32
    ASSERT_STR_EQ("[two words][plain]", stdout_of(spawn_with(options)));
#else
    ASSERT_STR_EQ("[\"two words\"][plain]", stdout_of(spawn_with(options)));
#endif
    PASS();
}

TEST bare_program_name_is_searched_in_path(void) {
    char directory[4096], name[256];
    const char *last_separator = helper;
    for (const char *c = helper; *c; c++) if (strchr(PATH_SEPARATORS, *c)) last_separator = c;
    ASSERT(last_separator != helper);
    snprintf(directory, sizeof directory, "%.*s", (int)(last_separator - helper), helper);
    snprintf(name, sizeof name, "%s", last_separator + 1);
    set_own_env("PATH", directory);
    ASSERT_STR_EQ("[found]", stdout_of(spawn_with((spawn_options){.program = name, .args = {"args", "found"}})));
    PASS();
}

#ifdef _WIN32
TEST program_is_found_without_its_extension(void) {
    char without_extension[4096];
    snprintf(without_extension, sizeof without_extension, "%s", helper);
    char *extension = strrchr(without_extension, '.');
    ASSERT(extension != NULL);
    *extension = '\0';
    ASSERT_STR_EQ("[found]", stdout_of(spawn_with((spawn_options){.program = without_extension, .args = {"args", "found"}})));
    PASS();
}

/* The shim takes UTF-8, whatever the ANSI code page of the system. */
static void to_utf8(const wchar_t *wide, char *utf8, int capacity) {
    WideCharToMultiByte(CP_UTF8, 0, wide, -1, utf8, capacity, NULL, NULL);
}

static enum greatest_test_res spawn_fails_with(const char *program, int expected_error) {
    const char *argv[] = {program, NULL};
    spx_id process = 0, streams[3];
    int os_error = 0;
    int outcome = spx_spawn(program, argv, NULL, NULL, SPX_NULL, SPX_NULL, SPX_NULL, 0, &process, streams, &os_error);
    if (outcome == SPX_OK) spx_release(process);
    ASSERT_INTm(program, SPX_ERROR, outcome);
    ASSERT_INTm(program, expected_error, os_error);
    PASS();
}

TEST program_searched_in_path_is_never_a_batch_file(void) {
    create_batch_files();
    _wputenv_s(L"PATH", batch_directory());
    CHECK_CALL(spawn_fails_with("spx-only-batch", ERROR_FILE_NOT_FOUND));
    PASS();
}

TEST batch_file_named_explicitly_is_refused(void) {
    const wchar_t *names[] = {L"spx-only-batch.bat", L"spx-only-batch.CMD", L"spx-only-batch.bat. ."};
    create_batch_files();
    for (int i = 0; i < 3; i++) {
        wchar_t path[MAX_PATH];
        static char program[MAX_PATH * 3]; /* outlives the call: a failure message points into it */
        batch_file_path(names[i], path);
        to_utf8(path, program, sizeof program);
        CHECK_CALL(spawn_fails_with(program, ERROR_NOT_SUPPORTED));
    }
    PASS();
}

/* cmd.exe parses its command line by rules of its own: an argument quoted for the C runtime reaches it
 * with backslashes before its quotes. With /s it runs what follows /c once the outer quotes are removed. */
TEST cmd_runs_a_command_line_given_verbatim(void) {
    spawn_options options = {.program = "cmd.exe", .args = {"/d", "/s", "/c", "\"echo \"x y\"\""},
                             .flags = SPX_VERBATIM_ARGUMENTS};
    ASSERT_STR_EQ("\"x y\"\r\n", stdout_of(spawn_with(options)));
    PASS();
}
#endif

SUITE(programs_and_arguments) {
    use_fixture();
    RUN_TEST(child_runs_in_the_given_working_directory);
    RUN_TEST(child_inherits_the_environment_by_default);
    RUN_TEST(given_environment_replaces_the_inherited_one);
    RUN_TEST(arguments_reach_the_child_unchanged);
    RUN_TEST(arguments_with_backslashes_and_quotes_reach_the_child_unchanged);
    RUN_TEST(verbatim_arguments_are_not_quoted);
    RUN_TEST(bare_program_name_is_searched_in_path);
#ifdef _WIN32
    RUN_TEST(program_is_found_without_its_extension);
    RUN_TEST(program_searched_in_path_is_never_a_batch_file);
    RUN_TEST(batch_file_named_explicitly_is_refused);
    RUN_TEST(cmd_runs_a_command_line_given_verbatim);
#endif
}

GREATEST_MAIN_DEFS();

/* The path of the helper comes first; greatest reads the options after it. */
int main(int argc, char **argv) {
    if (argc < 2 || argv[1][0] == '-') {
        printf("usage: spx_tests <path to spx_test_helper> [-v] [-s SUITE] [-t TEST] [-l] [-h]\n");
        return 2;
    }
    helper = argv[1];
    argv[1] = argv[0];
    argc--;
    argv++;
    GREATEST_MAIN_BEGIN();
    RUN_SUITE(processes);
    RUN_SUITE(streams);
    RUN_SUITE(programs_and_arguments);
    GREATEST_MAIN_END();
}
