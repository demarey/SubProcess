/* Spawning, observing and stopping a Child Process, and identifiers the shim must refuse. */
#include "spx_fixture.h"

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
    ASSERT_INT(SPX_ERROR, spx_spawn(argv[0], argv, NULL, NULL, SPX_PIPE, SPX_PIPE, SPX_PIPE, NULL, 0, &process, streams, &os_error));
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
