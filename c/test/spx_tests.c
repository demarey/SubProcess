#include "spx_test.h"

#include <errno.h>
#include <stdint.h>
#include <stdlib.h>
#include "subprocess_shim.h"

int spx_test_failed;
static int tests_run, tests_failed;
static const char *helper;

void spx_run_test(const char *name, void (*test)(void)) {
    spx_test_failed = 0;
    test();
    tests_run++;
    tests_failed += spx_test_failed;
    printf("%s %s\n", spx_test_failed ? "FAIL" : "ok  ", name);
}

int spx_test_summary(void) {
    printf("%d tests, %d failed\n", tests_run, tests_failed);
    return tests_failed ? 1 : 0;
}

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

/* --- fixtures ---------------------------------------------------------- */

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
    return child;
}

static int close_stdin(test_child *child) {
    int outcome = spx_close(child->streams[SPX_STDIN], child->write_state, 0, &child->os_error);
    if (outcome == SPX_OK) child->streams[SPX_STDIN] = SPX_NO_STREAM;
    return outcome;
}

/* Gives the child up: closes what is still open and forgets it. */
static void release(test_child *child) {
    for (int stream = SPX_STDIN; stream <= SPX_STDERR; stream++)
        if (child->streams[stream] != SPX_NO_STREAM) spx_close(child->streams[stream], child->write_state, 1, &child->os_error);
    spx_release(child->process);
    free(child->write_state);
    free(child);
}

static test_child *spawn_helper(const char *mode, const char *arg) {
    return spawn_with((spawn_options){.args = {mode, arg}});
}

/* Sets an environment variable of the test program itself. */
static void set_own_env(const char *name, const char *value) {
#ifdef _WIN32
    _putenv_s(name, value);
#else
    setenv(name, value, 1);
#endif
}

/* A test that changes PATH puts it back before it asserts: the tests after it look programs up in
 * the real one, cmd.exe for instance. On Windows the wide one is kept, which a narrow copy could garble. */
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

static int wait_for_exit(test_child *child, int *exit_code, int *term_signal) {
    for (int idle_ms = 0; idle_ms < MAX_IDLE_MS; idle_ms++) {
        int exited = 0;
        if (spx_poll_exit(child->process, &exited, exit_code, term_signal, &child->os_error) != SPX_OK) return 0;
        if (exited) return 1;
        sleep_ms(1);
    }
    return 0;
}

/* --- tests ------------------------------------------------------------- */

static void child_exit_code_is_reported(void) {
    test_child *child = spawn_helper("exit", "7");
    ASSERT(child != NULL);
    int exit_code = -1, term_signal = -1;
    ASSERT(wait_for_exit(child, &exit_code, &term_signal));
    ASSERT_INT(7, exit_code);
    ASSERT_INT(0, term_signal);
    release(child);
}

static void spawning_a_missing_program_fails_with_the_os_error(void) {
    const char *argv[] = {"/no/such/program", NULL};
    spx_id process = 0, streams[3];
    int os_error = 0;
    ASSERT_INT(SPX_ERROR, spx_spawn(argv[0], argv, NULL, NULL, SPX_PIPE, SPX_PIPE, SPX_PIPE, 0, &process, streams, &os_error));
    ASSERT_INT(ENOENT, os_error);
}

static void running_child_is_not_reported_as_exited(void) {
    test_child *child = spawn_helper("sleep", "200");
    ASSERT(child != NULL);
    int exited = 1, exit_code = -1, term_signal = -1;
    ASSERT_INT(SPX_OK, spx_poll_exit(child->process, &exited, &exit_code, &term_signal, &child->os_error));
    ASSERT(!exited);
    ASSERT(wait_for_exit(child, &exit_code, &term_signal));
    release(child);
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

static void stdout_of_child_can_be_read_until_its_end(void) {
    test_child *child = spawn_helper("out", "5");
    ASSERT(child != NULL);
    char bytes[16] = {0};
    ASSERT_INT(5, read_until_end(child, SPX_STDOUT, bytes, sizeof bytes));
    ASSERT(!strcmp("ooooo", bytes));
    release(child);
}

static void reading_a_silent_running_child_would_block(void) {
    test_child *child = spawn_helper("sleep", "200");
    ASSERT(child != NULL);
    char byte;
    ASSERT_INT(SPX_WOULD_BLOCK, spx_read(child->streams[SPX_STDOUT], &byte, 1, &child->os_error));
    release(child);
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

static void stderr_of_child_can_be_read_until_its_end(void) {
    test_child *child = spawn_helper("err", "4");
    ASSERT(child != NULL);
    char bytes[16] = {0};
    ASSERT_INT(4, read_until_end(child, SPX_STDERR, bytes, sizeof bytes));
    ASSERT(!strcmp("eeee", bytes));
    release(child);
}

static void large_output_on_both_streams_is_fully_delivered(void) {
    test_child *child = spawn_helper("both", "1048576");
    ASSERT(child != NULL);
    long stdout_count, stderr_count;
    ASSERT(drain_outputs(child, &stdout_count, &stderr_count));
    ASSERT_INT(1048576, stdout_count);
    ASSERT_INT(1048576, stderr_count);
    release(child);
}

static void merged_stderr_arrives_on_stdout(void) {
    test_child *child = spawn_with((spawn_options){.args = {"both", "3"}, .flags = SPX_MERGE_STDERR});
    ASSERT(child != NULL);
    char bytes[16] = {0};
    ASSERT_INT(6, read_until_end(child, SPX_STDOUT, bytes, sizeof bytes));
    ASSERT(!strcmp("oooeee", bytes));
    char byte;
    ASSERT_INT(SPX_ERROR, spx_read(child->streams[SPX_STDERR], &byte, 1, &child->os_error));
    release(child);
}

static void bytes_written_to_stdin_reach_the_child(void) {
    test_child *child = spawn_helper("echo", "");
    ASSERT(child != NULL);
    ASSERT_INT(5, spx_write(child->streams[SPX_STDIN], child->write_state, "hello", 5, &child->os_error));
    ASSERT_INT(SPX_OK, close_stdin(child));
    char bytes[16] = {0};
    ASSERT_INT(5, read_until_end(child, SPX_STDOUT, bytes, sizeof bytes));
    ASSERT(!strcmp("hello", bytes));
    release(child);
}

static void writing_more_than_the_child_accepts_would_block(void) {
    test_child *child = spawn_helper("sleep", "300");
    ASSERT(child != NULL);
    static char chunk[65536];
    int outcome = 0;
    for (int attempt = 0; attempt < 1000 && outcome >= 0; attempt++) outcome = spx_write(child->streams[SPX_STDIN], child->write_state, chunk, sizeof chunk, &child->os_error);
    ASSERT_INT(SPX_WOULD_BLOCK, outcome);
    release(child);
}

static void writing_to_an_exited_child_reports_a_broken_pipe(void) {
    test_child *child = spawn_helper("exit", "0");
    ASSERT(child != NULL);
    int exit_code, term_signal;
    ASSERT(wait_for_exit(child, &exit_code, &term_signal));
    ASSERT_INT(SPX_ERROR, spx_write(child->streams[SPX_STDIN], child->write_state, "x", 1, &child->os_error));
    ASSERT(IS_BROKEN_PIPE(child->os_error));
    release(child);
}

static void writing_after_stdin_was_closed_is_an_error(void) {
    test_child *child = spawn_helper("echo", "");
    ASSERT(child != NULL);
    ASSERT_INT(SPX_OK, close_stdin(child));
    ASSERT_INT(SPX_ERROR, spx_write(child->streams[SPX_STDIN], child->write_state, "x", 1, &child->os_error));
    release(child);
}

/* Runs the child to its end and checks what it wrote to stdout. */
static int stdout_equals(test_child *child, const char *expected) {
    char bytes[4096] = {0};
    if (!child) return 0;
    long count = read_until_end(child, SPX_STDOUT, bytes, sizeof bytes - 1);
    release(child);
    if (count < 0 || strcmp(expected, bytes)) {
        printf("    stdout was \"%s\", expected \"%s\"\n", bytes, expected);
        return 0;
    }
    return 1;
}

static void child_runs_in_the_given_working_directory(void) {
    ASSERT(stdout_equals(spawn_with((spawn_options){.args = {"cwd"}, .cwd = ROOT_DIRECTORY}), ROOT_DIRECTORY));
}

static void child_inherits_the_environment_by_default(void) {
    set_own_env("SPX_TEST_INHERITED", "from-parent");
    ASSERT(stdout_equals(spawn_helper("env", "SPX_TEST_INHERITED"), "from-parent"));
}

static void given_environment_replaces_the_inherited_one(void) {
    const char *const envp[] = {"SPX_TEST_GIVEN=hello", NULL};
    set_own_env("SPX_TEST_INHERITED", "from-parent");
    ASSERT(stdout_equals(spawn_with((spawn_options){.args = {"env", "SPX_TEST_GIVEN"}, .envp = envp}), "hello"));
    ASSERT(stdout_equals(spawn_with((spawn_options){.args = {"env", "SPX_TEST_INHERITED"}, .envp = envp}), "<unset>"));
}

static void arguments_reach_the_child_unchanged(void) {
    spawn_options options = {.args = {"args", "two words", "", "quote\"and\\backslash"}};
    ASSERT(stdout_equals(spawn_with(options), "[two words][][quote\"and\\backslash]"));
}

static void bare_program_name_is_searched_in_path(void) {
    char directory[4096], name[256];
    const char *last_separator = helper;
    for (const char *c = helper; *c; c++) if (strchr(PATH_SEPARATORS, *c)) last_separator = c;
    ASSERT(last_separator != helper);
    snprintf(directory, sizeof directory, "%.*s", (int)(last_separator - helper), helper);
    snprintf(name, sizeof name, "%s", last_separator + 1);
    save_own_path();
    set_own_env("PATH", directory);
    int found = stdout_equals(spawn_with((spawn_options){.program = name, .args = {"args", "found"}}), "[found]");
    restore_own_path();
    ASSERT(found);
}

static void null_wired_streams_are_not_readable_and_do_not_stall_the_child(void) {
    test_child *child = spawn_with((spawn_options){.args = {"both", "200000"}, .wirings = {SPX_NULL, SPX_NULL, SPX_NULL}});
    ASSERT(child != NULL);
    char byte;
    ASSERT_INT(SPX_ERROR, spx_read(child->streams[SPX_STDOUT], &byte, 1, &child->os_error));
    ASSERT_INT(SPX_ERROR, spx_read(child->streams[SPX_STDERR], &byte, 1, &child->os_error));
    int exit_code = -1, term_signal = -1;
    ASSERT(wait_for_exit(child, &exit_code, &term_signal));
    ASSERT_INT(0, exit_code);
    release(child);
}

static void null_wired_stdin_is_already_at_its_end(void) {
    ASSERT(stdout_equals(spawn_with((spawn_options){.args = {"echo"}, .wirings = {SPX_NULL, SPX_PIPE, SPX_PIPE}}), ""));
}

#ifndef _WIN32
static void inherited_stdout_is_the_stdout_of_the_spawner(void) {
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
    ASSERT(!strcmp("ooo", bytes));
    release(child);
}
#endif

static void a_child_does_not_hold_the_streams_of_another(void) {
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
    release(echoing);
    release(bystander);
}

/* What ending a child with each stop request looks like on this platform. */
#ifdef _WIN32
#define EXPECT_STOPPED(exit_code, term_signal, signal_number) ASSERT((exit_code) != 0)
#else
#define EXPECT_STOPPED(exit_code, term_signal, signal_number) ASSERT_INT(signal_number, term_signal)
#endif

static void terminated_child_ends(void) {
    test_child *child = spawn_helper("sleep", "10000");
    ASSERT(child != NULL);
    ASSERT_INT(SPX_OK, spx_terminate(child->process, &child->os_error));
    int exit_code = -1, term_signal = -1;
    ASSERT(wait_for_exit(child, &exit_code, &term_signal));
    EXPECT_STOPPED(exit_code, term_signal, 15);
    release(child);
}

static void killed_child_ends(void) {
    test_child *child = spawn_helper("sleep", "10000");
    ASSERT(child != NULL);
    ASSERT_INT(SPX_OK, spx_kill(child->process, &child->os_error));
    int exit_code = -1, term_signal = -1;
    ASSERT(wait_for_exit(child, &exit_code, &term_signal));
    EXPECT_STOPPED(exit_code, term_signal, 9);
    release(child);
}

static void child_has_a_pid(void) {
    test_child *child = spawn_helper("exit", "0");
    ASSERT(child != NULL);
    ASSERT(spx_pid(child->process) > 0);
    release(child);
}

static void os_errors_have_a_message(void) {
    char message[256] = {0};
    ASSERT_INT(SPX_OK, spx_error_message(ENOENT, message, sizeof message));
    ASSERT(strlen(message) > 0);
}

static void shim_reports_its_abi_version(void) {
    ASSERT_INT(1, spx_abi_version());
}

#ifndef _WIN32
static void child_ends_with_the_given_signal(void) {
    test_child *child = spawn_helper("sleep", "10000");
    ASSERT(child != NULL);
    ASSERT_INT(SPX_OK, spx_signal(child->process, SIGINT, &child->os_error));
    int exit_code = -1, term_signal = -1;
    ASSERT(wait_for_exit(child, &exit_code, &term_signal));
    ASSERT_INT(SIGINT, term_signal);
    release(child);
}

static void child_does_not_inherit_an_ignored_sigpipe(void) {
    void (*previous)(int) = signal(SIGPIPE, SIG_IGN);
    test_child *child = spawn_helper("sigpipe", "");
    signal(SIGPIPE, previous);
    ASSERT(stdout_equals(child, "default"));
}

/* The VM opens its files and sockets without close-on-exec: a child must not get them. */
static void child_does_not_inherit_the_other_descriptors_of_the_spawner(void) {
    int own = open("/dev/null", O_RDONLY);
    ASSERT(own >= 0);
    char number[16];
    snprintf(number, sizeof number, "%d", own);
    test_child *child = spawn_helper("fd", number);
    close(own);
    ASSERT(stdout_equals(child, "closed"));
}
#endif

static void arguments_with_backslashes_and_quotes_reach_the_child_unchanged(void) {
    spawn_options options = {.args = {"args", "ends with backslash\\", "back\\\\\"slash-quote", "a\tb"}};
    ASSERT(stdout_equals(spawn_with(options), "[ends with backslash\\][back\\\\\"slash-quote][a\tb]"));
}

/* On Windows the arguments are joined into the command line as they are, and the child's C runtime splits
 * it again; elsewhere a program receives its arguments one by one, so the flag changes nothing. */
static void verbatim_arguments_are_not_quoted(void) {
    spawn_options options = {.args = {"args", "\"two words\"", "plain"}, .flags = SPX_VERBATIM_ARGUMENTS};
#ifdef _WIN32
    ASSERT(stdout_equals(spawn_with(options), "[two words][plain]"));
#else
    ASSERT(stdout_equals(spawn_with(options), "[\"two words\"][plain]"));
#endif
}

#ifdef _WIN32
static void program_is_found_without_its_extension(void) {
    char without_extension[4096];
    snprintf(without_extension, sizeof without_extension, "%s", helper);
    char *extension = strrchr(without_extension, '.');
    ASSERT(extension != NULL);
    *extension = '\0';
    ASSERT(stdout_equals(spawn_with((spawn_options){.program = without_extension, .args = {"args", "found"}}), "[found]"));
}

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

/* The shim takes UTF-8, whatever the ANSI code page of the system. */
static void to_utf8(const wchar_t *wide, char *utf8, int capacity) {
    WideCharToMultiByte(CP_UTF8, 0, wide, -1, utf8, capacity, NULL, NULL);
}

static int spawn_fails_with(const char *program, int expected_error) {
    const char *argv[] = {program, NULL};
    spx_id process = 0, streams[3];
    int os_error = 0;
    int outcome = spx_spawn(program, argv, NULL, NULL, SPX_NULL, SPX_NULL, SPX_NULL, 0, &process, streams, &os_error);
    if (outcome == SPX_OK) spx_release(process);
    if (outcome != SPX_ERROR || os_error != expected_error) {
        printf("    spawning %s answered %d with error %d, expected error %d\n", program, outcome, os_error, expected_error);
        return 0;
    }
    return 1;
}

/* Each test removes its files before asserting: a failed assertion returns at once. */
static void program_searched_in_path_is_never_a_batch_file(void) {
    create_batch_files();
    save_own_path();
    _wputenv_s(L"PATH", batch_directory());
    int refused = spawn_fails_with("spx-only-batch", ERROR_FILE_NOT_FOUND);
    restore_own_path();
    remove_batch_files();
    ASSERT(refused);
}

static void batch_file_named_explicitly_is_refused(void) {
    const wchar_t *names[] = {L"spx-only-batch.bat", L"spx-only-batch.CMD", L"spx-only-batch.bat. ."};
    int refused = 1;
    create_batch_files();
    for (int i = 0; i < 3; i++) {
        wchar_t path[MAX_PATH];
        char program[MAX_PATH * 3];
        batch_file_path(names[i], path);
        to_utf8(path, program, sizeof program);
        refused = spawn_fails_with(program, ERROR_NOT_SUPPORTED) && refused;
    }
    remove_batch_files();
    ASSERT(refused);
}

/* cmd.exe parses its command line by rules of its own: an argument quoted for the C runtime reaches it
 * with backslashes before its quotes. With /s it runs what follows /c once the outer quotes are removed. */
static void cmd_runs_a_command_line_given_verbatim(void) {
    spawn_options options = {.program = "cmd.exe", .args = {"/d", "/s", "/c", "\"echo \"x y\"\""},
                             .flags = SPX_VERBATIM_ARGUMENTS};
    ASSERT(stdout_equals(spawn_with(options), "\"x y\"\r\n"));
}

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

static void forced_close_cancels_a_write_started_by_another_thread(void) {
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
    release(job.child);
    CloseHandle(writer);
    CloseHandle(closer);
    CloseHandle(job.filled);
    CloseHandle(job.finished);
    ASSERT_INT(SPX_WOULD_BLOCK, write_outcome);
    ASSERT(closed_in_time);
    ASSERT_INT(SPX_OK, job.outcome);
}

static void sending_a_signal_is_not_supported(void) {
    test_child *child = spawn_helper("sleep", "100");
    ASSERT(child != NULL);
    ASSERT_INT(SPX_ERROR, spx_signal(child->process, 2, &child->os_error));
    release(child);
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

static void polling_a_bad_process_identifier_is_refused(void) {
    test_child *running = spawn_helper("sleep", "2000"); /* so that waitpid(-1) would have a child to look at */
    ASSERT(running != NULL);
    int refused = 1;
    for (size_t i = 0; i < BAD_PROCESS_ID_COUNT; i++) {
        int exited = 0, exit_code = 0, term_signal = 0, os_error = 0;
        int outcome = spx_poll_exit(bad_process_ids[i], &exited, &exit_code, &term_signal, &os_error);
        if (outcome != SPX_ERROR || os_error != BAD_PROCESS_ID_ERROR) {
            printf("    polling %lld answered %d with error %d\n", (long long)bad_process_ids[i], outcome, os_error);
            refused = 0;
        }
    }
    spx_kill(running->process, &running->os_error);
    release(running);
    ASSERT(refused);
}

#ifndef _WIN32
static void signalling_a_bad_process_identifier_is_refused(void) {
    int refused = 1;
    for (size_t i = 0; i < BAD_PROCESS_ID_COUNT; i++) {
        int os_error = 0;
        int outcome = spx_signal(bad_process_ids[i], 0, &os_error); /* signal 0 only checks; it delivers nothing */
        if (outcome != SPX_ERROR || os_error != EINVAL) {
            printf("    signalling %lld answered %d with error %d\n", (long long)bad_process_ids[i], outcome, os_error);
            refused = 0;
        }
    }
    ASSERT(refused);
}
#endif

static void only_piped_streams_are_handed_to_the_caller(void) {
    test_child *child = spawn_with((spawn_options){.args = {"exit", "0"}, .wirings = {SPX_NULL, SPX_PIPE, SPX_INHERIT}});
    ASSERT(child != NULL);
    ASSERT(child->streams[SPX_STDIN] == SPX_NO_STREAM);
    ASSERT(child->streams[SPX_STDOUT] != SPX_NO_STREAM);
    ASSERT(child->streams[SPX_STDERR] == SPX_NO_STREAM);
    release(child);
}

static void merged_stderr_is_not_handed_to_the_caller(void) {
    test_child *child = spawn_with((spawn_options){.args = {"exit", "0"}, .flags = SPX_MERGE_STDERR});
    ASSERT(child != NULL);
    ASSERT(child->streams[SPX_STDERR] == SPX_NO_STREAM);
    release(child);
}

static void closing_an_output_stream_makes_it_unreadable(void) {
    test_child *child = spawn_helper("sleep", "100");
    ASSERT(child != NULL);
    ASSERT_INT(SPX_OK, spx_close(child->streams[SPX_STDOUT], NULL, 0, &child->os_error));
    char byte;
    ASSERT_INT(SPX_ERROR, spx_read(child->streams[SPX_STDOUT], &byte, 1, &child->os_error));
    child->streams[SPX_STDOUT] = SPX_NO_STREAM;
    release(child);
}

int main(int argc, char **argv) {
    if (argc < 2) { printf("usage: spx_tests <path to spx_test_helper>\n"); return 2; }
    helper = argv[1];
    RUN(child_exit_code_is_reported);
    RUN(spawning_a_missing_program_fails_with_the_os_error);
    RUN(running_child_is_not_reported_as_exited);
    RUN(stdout_of_child_can_be_read_until_its_end);
    RUN(reading_a_silent_running_child_would_block);
    RUN(stderr_of_child_can_be_read_until_its_end);
    RUN(large_output_on_both_streams_is_fully_delivered);
    RUN(merged_stderr_arrives_on_stdout);
    RUN(bytes_written_to_stdin_reach_the_child);
    RUN(writing_more_than_the_child_accepts_would_block);
    RUN(writing_to_an_exited_child_reports_a_broken_pipe);
    RUN(writing_after_stdin_was_closed_is_an_error);
    RUN(child_runs_in_the_given_working_directory);
    RUN(child_inherits_the_environment_by_default);
    RUN(given_environment_replaces_the_inherited_one);
    RUN(arguments_reach_the_child_unchanged);
    RUN(bare_program_name_is_searched_in_path);
    RUN(null_wired_streams_are_not_readable_and_do_not_stall_the_child);
    RUN(null_wired_stdin_is_already_at_its_end);
    RUN(a_child_does_not_hold_the_streams_of_another);
    RUN(terminated_child_ends);
    RUN(killed_child_ends);
    RUN(child_has_a_pid);
    RUN(os_errors_have_a_message);
    RUN(shim_reports_its_abi_version);
    RUN(arguments_with_backslashes_and_quotes_reach_the_child_unchanged);
    RUN(verbatim_arguments_are_not_quoted);
#ifdef _WIN32
    RUN(program_is_found_without_its_extension);
    RUN(sending_a_signal_is_not_supported);
    RUN(cmd_runs_a_command_line_given_verbatim);
    RUN(forced_close_cancels_a_write_started_by_another_thread);
    RUN(program_searched_in_path_is_never_a_batch_file);
    RUN(batch_file_named_explicitly_is_refused);
#else
    RUN(inherited_stdout_is_the_stdout_of_the_spawner);
    RUN(child_ends_with_the_given_signal);
    RUN(child_does_not_inherit_an_ignored_sigpipe);
    RUN(child_does_not_inherit_the_other_descriptors_of_the_spawner);
#endif
    RUN(polling_a_bad_process_identifier_is_refused);
#ifndef _WIN32
    RUN(signalling_a_bad_process_identifier_is_refused);
#endif
    RUN(only_piped_streams_are_handed_to_the_caller);
    RUN(merged_stderr_is_not_handed_to_the_caller);
    RUN(closing_an_output_stream_makes_it_unreadable);
    return spx_test_summary();
}
