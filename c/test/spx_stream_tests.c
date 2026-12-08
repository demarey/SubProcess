/* Reading, writing and closing the Streams of a Child Process, and how they are wired. */
#include "spx_fixture.h"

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
