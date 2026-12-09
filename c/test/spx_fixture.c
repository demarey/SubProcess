#include "spx_fixture.h"

const char *helper;

/* --- children ---------------------------------------------------------- */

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

static void release_spawned(void) {
    for (int i = 0; i < MAX_CHILDREN; i++)
        if (spawned[i]) {
            release(spawned[i]);
            spawned[i] = NULL;
        }
}

test_child *spawn_with(spawn_options options) {
    const char *program = options.program ? options.program : helper;
    const char *argv[] = {program, options.args[0], options.args[1], options.args[2], options.args[3], NULL};
    test_child *child = calloc(1, sizeof *child);
    if (spx_spawn(program, argv, options.envp, options.cwd, options.wirings[SPX_STDIN], options.wirings[SPX_STDOUT],
                 options.wirings[SPX_STDERR], options.paths, options.flags, &child->process, child->streams, &child->os_error) != SPX_OK) {
        free(child);
        return NULL;
    }
    child->write_state = calloc(1, (size_t)spx_write_state_size() + 1);
    track(child);
    return child;
}

test_child *spawn_helper(const char *mode, const char *arg) {
    return spawn_with((spawn_options){.args = {mode, arg}});
}

int close_stdin(test_child *child) {
    int outcome = spx_close(child->streams[SPX_STDIN], child->write_state, 0, &child->os_error);
    if (outcome == SPX_OK) child->streams[SPX_STDIN] = SPX_NO_STREAM;
    return outcome;
}

void sleep_ms(int ms) {
#ifdef _WIN32
    Sleep((DWORD)ms);
#else
    usleep((useconds_t)ms * 1000);
#endif
}

int wait_for_exit(test_child *child, int *exit_code, int *term_signal) {
    for (int idle_ms = 0; idle_ms < MAX_IDLE_MS; idle_ms++) {
        int exited = 0;
        if (spx_poll_exit(child->process, &exited, exit_code, term_signal, &child->os_error) != SPX_OK) return 0;
        if (exited) return 1;
        sleep_ms(1);
    }
    return 0;
}

long read_until_end(test_child *child, int stream, char *into, long capacity) {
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

const char *stdout_of(test_child *child) {
    static char bytes[4096];
    memset(bytes, 0, sizeof bytes);
    if (!child) return "<not spawned>";
    if (read_until_end(child, SPX_STDOUT, bytes, sizeof bytes - 1) < 0) return "<not ended>";
    return bytes;
}

int drain_outputs(test_child *child, long *stdout_count, long *stderr_count) {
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

/* --- files ------------------------------------------------------------ */

#define MAX_TEST_FILES 4
#define TEST_FILE_PATH_SIZE 1024
static char test_files[MAX_TEST_FILES][TEST_FILE_PATH_SIZE];

static const char *temporary_directory(void) {
#ifdef _WIN32
    static char directory[MAX_PATH];
    if (!*directory) GetTempPathA(MAX_PATH, directory);
    return directory;
#else
    const char *directory = getenv("TMPDIR");
    return directory && *directory ? directory : "/tmp/";
#endif
}

const char *test_file(const char *name) {
    const char *directory = temporary_directory();
    size_t length = strlen(directory);
    const char *separator = length && strchr(PATH_SEPARATORS, directory[length - 1]) ? "" : PATH_SEPARATORS;
    for (int i = 0; i < MAX_TEST_FILES; i++)
        if (!*test_files[i]) {
            snprintf(test_files[i], TEST_FILE_PATH_SIZE, "%s%.1s%s", directory, separator, name);
            remove(test_files[i]);
            return test_files[i];
        }
    return NULL;
}

void write_test_file(const char *path, const char *contents) {
    FILE *file = fopen(path, "wb");
    if (!file) return;
    fputs(contents, file);
    fclose(file);
}

const char *contents_of(const char *path) {
    static char bytes[4096];
    memset(bytes, 0, sizeof bytes);
    FILE *file = fopen(path, "rb");
    if (!file) return "<no file>";
    size_t count = fread(bytes, 1, sizeof bytes - 1, file);
    bytes[count] = '\0';
    fclose(file);
    return bytes;
}

static void remove_test_files(void) {
    for (int i = 0; i < MAX_TEST_FILES; i++) {
        if (*test_files[i]) remove(test_files[i]);
        *test_files[i] = '\0';
    }
}

/* --- environment of the test program ----------------------------------- */

void set_own_env(const char *name, const char *value) {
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

/* --- batch files ------------------------------------------------------- */

#ifdef _WIN32
static const wchar_t *const batch_files[] = {L"spx-only-batch.bat", L"spx-only-batch.cmd"};

const wchar_t *batch_directory(void) {
    static wchar_t directory[MAX_PATH];
    if (!*directory) {
        GetTempPathW(MAX_PATH, directory);
        wcscat(directory, L"spx-batch-test");
    }
    return directory;
}

void batch_file_path(const wchar_t *name, wchar_t path[MAX_PATH]) {
    _snwprintf(path, MAX_PATH, L"%ls\\%ls", batch_directory(), name);
}

void create_batch_files(void) {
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
    release_spawned();
    remove_test_files();
    restore_own_path();
#ifdef _WIN32
    remove_batch_files();
#endif
}

void use_fixture(void) {
    SET_SETUP(set_up, NULL);
    SET_TEARDOWN(tear_down, NULL);
}
