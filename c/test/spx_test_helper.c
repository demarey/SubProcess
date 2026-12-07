/* A predictable child program for the test suites. Usage: spx_test_helper <mode> [args] */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#include <direct.h>
#include <fcntl.h>
#include <io.h>
#include <windows.h>
#define getcwd _getcwd
static void sleep_ms(long ms) { Sleep((DWORD)ms); }
static void use_binary_streams(void) {
    _setmode(_fileno(stdin), _O_BINARY);
    _setmode(_fileno(stdout), _O_BINARY);
    _setmode(_fileno(stderr), _O_BINARY);
}
#else
#include <fcntl.h>
#include <signal.h>
#include <unistd.h>
static void sleep_ms(long ms) { usleep((useconds_t)ms * 1000); }
static void use_binary_streams(void) {}
static int print_sigpipe_disposition(void) {
    struct sigaction current;
    sigaction(SIGPIPE, NULL, &current);
    fputs(current.sa_handler == SIG_IGN ? "ignored" : "default", stdout);
    return 0;
}
static int print_descriptor_state(int fd) {
    fputs(fcntl(fd, F_GETFD) < 0 ? "closed" : "open", stdout);
    return 0;
}
#endif

static void fill(FILE *stream, long count, char byte) {
    char block[4096];
    memset(block, byte, sizeof block);
    while (count > 0) {
        size_t size = count < (long)sizeof block ? (size_t)count : sizeof block;
        fwrite(block, 1, size, stream);
        count -= (long)size;
    }
    fflush(stream);
}

static int echo_stdin(void) {
    char buffer[4096];
    size_t n;
    while ((n = fread(buffer, 1, sizeof buffer, stdin)) > 0) fwrite(buffer, 1, n, stdout);
    return 0;
}

static int print_cwd(void) {
    char path[4096];
    if (!getcwd(path, sizeof path)) return 1;
    fputs(path, stdout);
    return 0;
}

static int print_env(const char *name) {
    const char *value = getenv(name);
    fputs(value ? value : "<unset>", stdout);
    return 0;
}

static int print_args(int count, char **args) {
    for (int i = 0; i < count; i++) printf("[%s]", args[i]);
    return 0;
}

int main(int argc, char **argv) {
    use_binary_streams();
    if (argc < 2) return 99;
    const char *mode = argv[1];
    const char *arg = argc > 2 ? argv[2] : "0";
    if (!strcmp(mode, "exit")) return atoi(arg);
    if (!strcmp(mode, "echo")) return echo_stdin();
    if (!strcmp(mode, "out")) { fill(stdout, atol(arg), 'o'); return 0; }
    if (!strcmp(mode, "err")) { fill(stderr, atol(arg), 'e'); return 0; }
    if (!strcmp(mode, "both")) { fill(stdout, atol(arg), 'o'); fill(stderr, atol(arg), 'e'); return 0; }
    if (!strcmp(mode, "sleep")) { sleep_ms(atol(arg)); return 0; }
    if (!strcmp(mode, "cwd")) return print_cwd();
    if (!strcmp(mode, "env")) return print_env(arg);
    if (!strcmp(mode, "args")) return print_args(argc - 2, argv + 2);
#ifndef _WIN32
    if (!strcmp(mode, "sigpipe")) return print_sigpipe_disposition();
    if (!strcmp(mode, "fd")) return print_descriptor_state(atoi(arg));
#endif
    return 98;
}
