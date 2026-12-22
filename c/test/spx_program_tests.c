/* Which program runs, with which arguments, environment and working directory. */
#include "spx_fixture.h"

#ifdef __GLIBC__
#include <gnu/libc-version.h>
#endif

/* Linux: a child can be given a working directory since glibc 2.29. */
static int can_set_a_working_directory(void) {
#ifdef __GLIBC__
    int major = 0, minor = 0;
    sscanf(gnu_get_libc_version(), "%d.%d", &major, &minor);
    return major > 2 || (major == 2 && minor >= 29);
#else
    return 1;
#endif
}

TEST child_runs_in_the_given_working_directory(void) {
    if (!can_set_a_working_directory()) SKIPm("needs glibc 2.29");
    ASSERT_STR_EQ(ROOT_DIRECTORY, stdout_of(spawn_with((spawn_options){.args = {"cwd"}, .cwd = ROOT_DIRECTORY})));
    PASS();
}

TEST working_directory_that_cannot_be_set_fails_the_spawn(void) {
    if (can_set_a_working_directory()) SKIPm("this system can set it");
    const char *output = test_file("spx-kept"), *argv[] = {helper, "cwd", NULL}, *paths[] = {NULL, output, NULL};
    char message[512];
    spx_id process = 0, streams[3];
    int os_error = 0;
    write_test_file(output, "kept");
    ASSERT_INT(SPX_ERROR, spx_spawn(helper, argv, NULL, ROOT_DIRECTORY, SPX_NULL, SPX_FILE, SPX_NULL, paths, 0,
                                    &process, streams, &os_error));
    ASSERT_INT(SPX_CWD_UNSUPPORTED, os_error);
    spx_error_message(os_error, message, sizeof message);
    ASSERTm(message, strstr(message, "working directory") && strstr(message, "glibc 2.29") && strstr(message, "this system has"));
    ASSERT_STR_EQ("kept", contents_of(output));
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
    int outcome = spx_spawn(program, argv, NULL, NULL, SPX_NULL, SPX_NULL, SPX_NULL, NULL, 0, &process, streams, &os_error);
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
    RUN_TEST(working_directory_that_cannot_be_set_fails_the_spawn);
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
