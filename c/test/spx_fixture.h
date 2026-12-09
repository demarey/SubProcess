/* What the test suites share: spawning the helper program, observing a child, and the fixture whose
 * teardown undoes whatever a test spawned or changed, even when an assertion ended it early. */
#ifndef SPX_FIXTURE_H
#define SPX_FIXTURE_H

#include "greatest.h"

#include <errno.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include "spx_subprocess.h"

#ifdef _WIN32
#include <windows.h>
#define ROOT_DIRECTORY "C:\\"
#define IS_BROKEN_PIPE(os_error) ((os_error) == ERROR_BROKEN_PIPE || (os_error) == ERROR_NO_DATA)
#define PATH_SEPARATORS "\\/"
#define IS_NO_SUCH_FILE(os_error) ((os_error) == ERROR_FILE_NOT_FOUND || (os_error) == ERROR_PATH_NOT_FOUND)
#define INVALID_ARGUMENT ERROR_INVALID_PARAMETER
#else
#include <fcntl.h>
#include <signal.h>
#include <sys/wait.h>
#include <unistd.h>
#define ROOT_DIRECTORY "/"
#define IS_BROKEN_PIPE(os_error) ((os_error) == EPIPE)
#define PATH_SEPARATORS "/"
#define IS_NO_SUCH_FILE(os_error) ((os_error) == ENOENT)
#define INVALID_ARGUMENT EINVAL
#endif

#define MAX_IDLE_MS 5000 /* how long a test waits for a child that makes no progress */

/* Compares two integers, each evaluated once, and shows both when they differ. */
#define ASSERT_INTm(message, expected, actual)                                  \
    do {                                                                       \
        long spx_expected = (long)(expected), spx_actual = (long)(actual);     \
        ASSERT_EQ_FMTm(message, spx_expected, spx_actual, "%ld");              \
    } while (0)
#define ASSERT_INT(expected, actual) ASSERT_INTm(#actual, expected, actual)

/* The path of the test helper program, given on the command line. */
extern const char *helper;

/* Everything a test may vary when spawning; zero means "the default". */
typedef struct {
    const char *program; /* default: the test helper */
    const char *args[4];
    const char *const *envp;
    const char *cwd;
    int wirings[3];
    const char *paths[3];
    int flags;
} spawn_options;

/* A Child Process as the caller of the shim holds it: the shim itself keeps nothing between calls. */
typedef struct {
    spx_id process;
    spx_id streams[3];
    void *write_state; /* the memory spx_write needs for stdin, owned by the caller */
    int os_error;      /* of the last call that answered SPX_ERROR */
} test_child;

/* NULL if the spawn failed. The teardown gives the child up. */
test_child *spawn_with(spawn_options options);
test_child *spawn_helper(const char *mode, const char *arg);

int close_stdin(test_child *child);
int wait_for_exit(test_child *child, int *exit_code, int *term_signal);

/* Reads `stream` until it ends; answers the byte count, or -1 on error or if it never ends. */
long read_until_end(test_child *child, int stream, char *into, long capacity);

/* Everything the child writes to stdout until it ends. Valid until the next call. */
const char *stdout_of(test_child *child);

/* Reads both output Streams side by side until both end, counting the bytes of each. */
int drain_outputs(test_child *child, long *stdout_count, long *stderr_count);

void sleep_ms(int ms);

/* The path of a file named `name` in the temporary directory, removed by the teardown. Valid until the
 * teardown. */
const char *test_file(const char *name);
void write_test_file(const char *path, const char *contents);

/* The contents of a file. Valid until the next call. */
const char *contents_of(const char *path);

/* Sets an environment variable of the test program itself. PATH is put back by the teardown. */
void set_own_env(const char *name, const char *value);

#ifdef _WIN32
/* A batch file runs under cmd.exe, which parses its command line by rules of its own: arguments
 * quoted for the C runtime could then inject commands. The teardown removes these files. */
const wchar_t *batch_directory(void);
void batch_file_path(const wchar_t *name, wchar_t path[MAX_PATH]);
void create_batch_files(void);
#endif

/* Every suite starts with this: greatest forgets the setup and teardown when a suite ends. */
void use_fixture(void);

#endif
