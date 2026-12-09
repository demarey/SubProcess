/* Windows backend. A process identifier is the process HANDLE, a stream identifier the pipe HANDLE.
 * No threads: output is read after peeking how much is available, and stdin is an overlapped named
 * pipe whose write in flight lives in memory the caller provides
 * (see docs/adr/0002-no-threads-windows-overlapped-stdin.md). */
#ifndef _WIN32_WINNT
#define _WIN32_WINNT 0x0600
#endif
#include "spx_subprocess.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <wchar.h>
#include <windows.h>

#define STREAM_COUNT 3
#define NO_HANDLE NULL
#define MERGED_INTO_STDOUT -1 /* internal Stream Wiring of stderr under SPX_MERGE_STDERR */
#define STDIN_PIPE_BUFFER_SIZE 65536
#define FORCED_EXIT_CODE 1 /* the exit code of a Child Process stopped by spx_terminate or spx_kill */

/* What one stdin stream needs between two calls. The caller provides it, filled with zeros, at an
 * address that never changes: the operating system writes into it while a write is in flight. */
typedef struct {
    OVERLAPPED overlapped;
    int in_flight;
    char bytes[STDIN_PIPE_BUFFER_SIZE]; /* the bytes of the write in flight */
} write_state;

/* Both ends of one Stream while a spawn is being prepared. */
typedef struct {
    HANDLE child_end;
    HANDLE image_end;
} stream_ends;

/* --- small helpers ----------------------------------------------------- */

static HANDLE as_handle(spx_id id) {
    return (HANDLE)(intptr_t)id;
}

static spx_id as_id(HANDLE handle) {
    return (spx_id)(intptr_t)handle;
}

static void close_handle(HANDLE *handle) {
    if (*handle != NO_HANDLE && *handle != INVALID_HANDLE_VALUE) CloseHandle(*handle);
    *handle = NO_HANDLE;
}

static void close_ends(stream_ends ends[STREAM_COUNT]) {
    for (int stream = 0; stream < STREAM_COUNT; stream++) {
        close_handle(&ends[stream].child_end);
        close_handle(&ends[stream].image_end);
    }
}

static int fail(int *os_error, DWORD error) {
    *os_error = (int)error;
    return SPX_ERROR;
}

static SECURITY_ATTRIBUTES inheritable(void) {
    SECURITY_ATTRIBUTES attributes = {sizeof attributes, NULL, TRUE};
    return attributes;
}

/* Answers a newly allocated UTF-16 copy of a UTF-8 string, or NULL. */
static wchar_t *to_wide(const char *utf8) {
    int length = MultiByteToWideChar(CP_UTF8, 0, utf8, -1, NULL, 0);
    if (length <= 0) return NULL;
    wchar_t *wide = malloc((size_t)length * sizeof *wide);
    if (wide) MultiByteToWideChar(CP_UTF8, 0, utf8, -1, wide, length);
    return wide;
}

/* --- a growing UTF-16 string ------------------------------------------- */

typedef struct {
    wchar_t *characters;
    size_t length, capacity;
    int out_of_memory;
} wide_buffer;

static void append_character(wide_buffer *buffer, wchar_t character) {
    if (buffer->length == buffer->capacity) {
        size_t capacity = buffer->capacity ? buffer->capacity * 2 : 256;
        wchar_t *grown = realloc(buffer->characters, capacity * sizeof *grown);
        if (!grown) {
            buffer->out_of_memory = 1;
            return;
        }
        buffer->characters = grown;
        buffer->capacity = capacity;
    }
    buffer->characters[buffer->length++] = character;
}

static void append_repeated(wide_buffer *buffer, wchar_t character, size_t count) {
    while (count--) append_character(buffer, character);
}

static void append_wide(wide_buffer *buffer, const wchar_t *text) {
    while (*text) append_character(buffer, *text++);
}

/* --- command line ------------------------------------------------------ */

static int needs_quotes(const wchar_t *argument) {
    return *argument == L'\0' || wcspbrk(argument, L" \t\n\v\"") != NULL;
}

/* Quotes one argument so that the Microsoft C runtime of the child parses it back unchanged:
 * backslashes are literal unless they precede a double quote, where each must be doubled. */
static void append_quoted_argument(wide_buffer *line, const wchar_t *argument) {
    if (!needs_quotes(argument)) {
        append_wide(line, argument);
        return;
    }
    append_character(line, L'"');
    for (const wchar_t *c = argument;; c++) {
        size_t backslashes = 0;
        while (*c == L'\\') {
            backslashes++;
            c++;
        }
        if (*c == L'\0') {
            append_repeated(line, L'\\', backslashes * 2); /* they precede the closing quote */
            break;
        }
        if (*c == L'"') append_repeated(line, L'\\', backslashes * 2 + 1);
        else append_repeated(line, L'\\', backslashes);
        append_character(line, *c);
    }
    append_character(line, L'"');
}

/* Answers the newly allocated command line for `argv`, or NULL. The program name is always quoted;
 * with `verbatim` the arguments are not. */
static wchar_t *build_command_line(const char *const argv[], int verbatim) {
    wide_buffer line = {0};
    for (int i = 0; argv[i]; i++) {
        wchar_t *argument = to_wide(argv[i]);
        if (!argument) line.out_of_memory = 1;
        else {
            if (i > 0) append_character(&line, L' ');
            if (i > 0 && verbatim) append_wide(&line, argument);
            else append_quoted_argument(&line, argument);
            free(argument);
        }
    }
    append_character(&line, L'\0');
    if (line.out_of_memory) {
        free(line.characters);
        return NULL;
    }
    return line.characters;
}

/* --- environment block ------------------------------------------------- */

static int compare_variables(const void *left, const void *right) {
    return _wcsicmp(*(wchar_t *const *)left, *(wchar_t *const *)right);
}

/* Answers the newly allocated environment block for `envp`: its variables sorted, each ended by a
 * NUL, the block ended by one more. Answers NULL when out of memory. */
static wchar_t *build_environment_block(const char *const envp[]) {
    size_t count = 0;
    while (envp[count]) count++;
    wchar_t **variables = calloc(count + 1, sizeof *variables);
    wide_buffer block = {0};
    if (!variables) return NULL;
    for (size_t i = 0; i < count; i++) {
        variables[i] = to_wide(envp[i]);
        if (!variables[i]) block.out_of_memory = 1;
    }
    if (!block.out_of_memory) {
        qsort(variables, count, sizeof *variables, compare_variables);
        for (size_t i = 0; i < count; i++) {
            append_wide(&block, variables[i]);
            append_character(&block, L'\0');
        }
        if (count == 0) append_character(&block, L'\0');
        append_character(&block, L'\0');
    }
    for (size_t i = 0; i < count; i++) free(variables[i]);
    free(variables);
    if (block.out_of_memory) {
        free(block.characters);
        return NULL;
    }
    return block.characters;
}

/* --- finding the program ----------------------------------------------- */

static int is_file(const wchar_t *path) {
    DWORD attributes = GetFileAttributesW(path);
    return attributes != INVALID_FILE_ATTRIBUTES && !(attributes & FILE_ATTRIBUTE_DIRECTORY);
}

/* CreateProcessW runs a batch file under cmd.exe, which parses the command line by rules of its own:
 * arguments quoted for the C runtime could inject commands. So batch files are never spawned directly;
 * they go through cmd.exe /c, where the caller sees the shell. Windows ignores trailing dots and
 * spaces in a file name, so "run.bat. " is a batch file too. */
static int is_batch_file(const wchar_t *path) {
    size_t length = wcslen(path);
    while (length > 0 && (path[length - 1] == L'.' || path[length - 1] == L' ')) length--;
    static const wchar_t *const batch_extensions[] = {L".bat", L".cmd"};
    for (int i = 0; i < 2; i++) {
        size_t extension_length = wcslen(batch_extensions[i]);
        if (length >= extension_length &&
            _wcsnicmp(path + length - extension_length, batch_extensions[i], extension_length) == 0)
            return 1;
    }
    return 0;
}

static int is_spawnable(const wchar_t *path) {
    return !is_batch_file(path) && is_file(path);
}

static int has_directory_part(const wchar_t *program) {
    return wcspbrk(program, L"\\/:") != NULL;
}

/* Answers a newly allocated copy of the environment variable `name`, or of `fallback` if it is unset. */
static wchar_t *environment_variable(const wchar_t *name, const wchar_t *fallback) {
    DWORD size = GetEnvironmentVariableW(name, NULL, 0);
    if (size == 0) return _wcsdup(fallback);
    wchar_t *value = malloc(size * sizeof *value);
    if (value) GetEnvironmentVariableW(name, value, size);
    return value;
}

/* Tries `directory`\`program` as it is, then with each extension of PATHEXT (";"-separated).
 * Writes the first that is a file other than a batch file into `found` and answers whether there is one. */
static int find_with_extensions(const wchar_t *directory, const wchar_t *program, const wchar_t *extensions,
                                wchar_t found[MAX_PATH]) {
    const wchar_t *separator = *directory ? L"\\" : L"";
    if (_snwprintf(found, MAX_PATH, L"%ls%ls%ls", directory, separator, program) > 0 && is_spawnable(found)) return 1;
    for (const wchar_t *extension = extensions; *extension;) {
        size_t length = wcscspn(extension, L";");
        if (length > 0 &&
            _snwprintf(found, MAX_PATH, L"%ls%ls%ls%.*ls", directory, separator, program, (int)length, extension) > 0 &&
            is_spawnable(found))
            return 1;
        extension += length;
        if (*extension == L';') extension++;
    }
    return 0;
}

/* Looks `program` up in each directory of `path` (";"-separated). Never in the current directory. */
static int find_in_path(const wchar_t *path, const wchar_t *program, const wchar_t *extensions,
                        wchar_t found[MAX_PATH]) {
    wchar_t directory[MAX_PATH];
    for (const wchar_t *entry = path; *entry;) {
        size_t length = wcscspn(entry, L";");
        if (length > 0 && length < MAX_PATH) {
            wmemcpy(directory, entry, length);
            directory[length] = L'\0';
            if (find_with_extensions(directory, program, extensions, found)) return 1;
        }
        entry += length;
        if (*entry == L';') entry++;
    }
    return 0;
}

/* Writes the file to execute for `program` into `found`. Answers 0 or an OS error code. */
static DWORD find_program(const wchar_t *program, wchar_t found[MAX_PATH]) {
    if (is_batch_file(program)) return ERROR_NOT_SUPPORTED;
    wchar_t *extensions = environment_variable(L"PATHEXT", L".COM;.EXE;.BAT;.CMD");
    wchar_t *path = environment_variable(L"PATH", L"");
    int is_found = 0;
    if (extensions && path) {
        is_found = has_directory_part(program) ? find_with_extensions(L"", program, extensions, found)
                                               : find_in_path(path, program, extensions, found);
    }
    free(extensions);
    free(path);
    return is_found ? 0 : ERROR_FILE_NOT_FOUND;
}

/* --- streams ----------------------------------------------------------- */

static DWORD open_output_pipe(stream_ends *ends) {
    SECURITY_ATTRIBUTES attributes = inheritable();
    if (!CreatePipe(&ends->image_end, &ends->child_end, &attributes, 0)) return GetLastError();
    if (!SetHandleInformation(ends->image_end, HANDLE_FLAG_INHERIT, 0)) return GetLastError();
    return 0;
}

/* stdin must accept writes without waiting, which only an overlapped named pipe can. */
static DWORD open_input_pipe(stream_ends *ends) {
    static LONG pipes_created;
    SECURITY_ATTRIBUTES attributes = inheritable();
    wchar_t name[128];
    _snwprintf(name, sizeof name / sizeof *name, L"\\\\.\\pipe\\subprocess-shim-%lu-%ld",
               (unsigned long)GetCurrentProcessId(), (long)InterlockedIncrement(&pipes_created));
    ends->image_end = CreateNamedPipeW(name, PIPE_ACCESS_OUTBOUND | FILE_FLAG_OVERLAPPED | FILE_FLAG_FIRST_PIPE_INSTANCE,
                                       PIPE_TYPE_BYTE | PIPE_WAIT | PIPE_REJECT_REMOTE_CLIENTS, 1,
                                       STDIN_PIPE_BUFFER_SIZE, STDIN_PIPE_BUFFER_SIZE, 0, NULL);
    if (ends->image_end == INVALID_HANDLE_VALUE) {
        ends->image_end = NO_HANDLE;
        return GetLastError();
    }
    ends->child_end = CreateFileW(name, GENERIC_READ, 0, &attributes, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL);
    if (ends->child_end == INVALID_HANDLE_VALUE) {
        ends->child_end = NO_HANDLE;
        return GetLastError();
    }
    return 0;
}

static DWORD open_nowhere(stream_ends *ends) {
    SECURITY_ATTRIBUTES attributes = inheritable();
    ends->child_end = CreateFileW(L"NUL", GENERIC_READ | GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE,
                                  &attributes, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, NULL);
    if (ends->child_end == INVALID_HANDLE_VALUE) {
        ends->child_end = NO_HANDLE;
        return GetLastError();
    }
    return 0;
}

/* The image's own stream, as a handle the child may inherit. An image without that stream
 * (a windowed application) gives the child nowhere instead. */
static DWORD open_inherited(int stream, stream_ends *ends) {
    static const DWORD standard_handles[STREAM_COUNT] = {STD_INPUT_HANDLE, STD_OUTPUT_HANDLE, STD_ERROR_HANDLE};
    HANDLE own = GetStdHandle(standard_handles[stream]);
    HANDLE process = GetCurrentProcess();
    if (own == NULL || own == INVALID_HANDLE_VALUE) return open_nowhere(ends);
    if (!DuplicateHandle(process, own, process, &ends->child_end, 0, TRUE, DUPLICATE_SAME_ACCESS)) {
        ends->child_end = NO_HANDLE;
        return open_nowhere(ends);
    }
    return 0;
}

/* stdin reads the file; stdout and stderr replace it, creating it if needed. Others may still read,
 * write, rename or delete it meanwhile, as they could a file opened by the C runtime. */
static DWORD open_file(int stream, const char *path, stream_ends *ends) {
    if (!path) return ERROR_INVALID_PARAMETER;
    wchar_t *wide_path = to_wide(path);
    if (!wide_path) return ERROR_NOT_ENOUGH_MEMORY;
    SECURITY_ATTRIBUTES attributes = inheritable();
    int reads = stream == SPX_STDIN;
    ends->child_end = CreateFileW(wide_path, reads ? GENERIC_READ : GENERIC_WRITE,
                                  FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, &attributes,
                                  reads ? OPEN_EXISTING : CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, NULL);
    DWORD error = ends->child_end == INVALID_HANDLE_VALUE ? GetLastError() : 0;
    free(wide_path);
    if (error) ends->child_end = NO_HANDLE;
    return error;
}

static DWORD open_stream(int stream, int wiring, const char *path, stream_ends *ends) {
    switch (wiring) {
    case SPX_PIPE: return stream == SPX_STDIN ? open_input_pipe(ends) : open_output_pipe(ends);
    case SPX_NULL: return open_nowhere(ends);
    case SPX_FILE: return open_file(stream, path, ends);
    case SPX_INHERIT: return open_inherited(stream, ends);
    case MERGED_INTO_STDOUT: return 0;
    default: return ERROR_INVALID_PARAMETER;
    }
}

static DWORD open_streams(const int wirings[STREAM_COUNT], const char *const paths[STREAM_COUNT],
                          stream_ends ends[STREAM_COUNT]) {
    for (int stream = 0; stream < STREAM_COUNT; stream++) {
        DWORD error = open_stream(stream, wirings[stream], paths ? paths[stream] : NULL, &ends[stream]);
        if (error) return error;
    }
    return 0;
}

/* --- spawning ---------------------------------------------------------- */

/* The startup information of a child that inherits exactly the handles of its three Streams. */
typedef struct {
    STARTUPINFOEXW info;
    HANDLE inherited[STREAM_COUNT];
    DWORD inherited_count;
} spawn_setup;

static void inherit_once(spawn_setup *setup, HANDLE handle) {
    for (DWORD i = 0; i < setup->inherited_count; i++)
        if (setup->inherited[i] == handle) return; /* a handle listed twice makes the spawn fail */
    setup->inherited[setup->inherited_count++] = handle;
}

static DWORD init_setup(spawn_setup *setup, const int wirings[STREAM_COUNT], const stream_ends ends[STREAM_COUNT]) {
    SIZE_T size = 0;
    memset(setup, 0, sizeof *setup);
    setup->info.StartupInfo.cb = sizeof setup->info;
    setup->info.StartupInfo.dwFlags = STARTF_USESTDHANDLES;
    setup->info.StartupInfo.hStdInput = ends[SPX_STDIN].child_end;
    setup->info.StartupInfo.hStdOutput = ends[SPX_STDOUT].child_end;
    setup->info.StartupInfo.hStdError =
        wirings[SPX_STDERR] == MERGED_INTO_STDOUT ? ends[SPX_STDOUT].child_end : ends[SPX_STDERR].child_end;
    inherit_once(setup, setup->info.StartupInfo.hStdInput);
    inherit_once(setup, setup->info.StartupInfo.hStdOutput);
    inherit_once(setup, setup->info.StartupInfo.hStdError);

    InitializeProcThreadAttributeList(NULL, 1, 0, &size);
    setup->info.lpAttributeList = malloc(size);
    if (!setup->info.lpAttributeList) return ERROR_NOT_ENOUGH_MEMORY;
    if (!InitializeProcThreadAttributeList(setup->info.lpAttributeList, 1, 0, &size)) {
        DWORD error = GetLastError();
        free(setup->info.lpAttributeList);
        setup->info.lpAttributeList = NULL;
        return error;
    }
    if (!UpdateProcThreadAttribute(setup->info.lpAttributeList, 0, PROC_THREAD_ATTRIBUTE_HANDLE_LIST, setup->inherited,
                                   setup->inherited_count * sizeof(HANDLE), NULL, NULL))
        return GetLastError();
    return 0;
}

static void destroy_setup(spawn_setup *setup) {
    if (!setup->info.lpAttributeList) return;
    DeleteProcThreadAttributeList(setup->info.lpAttributeList);
    free(setup->info.lpAttributeList);
}

/* The strings of a spawn, converted for the operating system. */
typedef struct {
    wchar_t program[MAX_PATH];
    wchar_t *command_line;
    wchar_t *environment; /* NULL: inherit */
    wchar_t *cwd;         /* NULL: inherit */
} spawn_strings;

static void free_strings(spawn_strings *strings) {
    free(strings->command_line);
    free(strings->environment);
    free(strings->cwd);
}

static DWORD convert_strings(spawn_strings *strings, const char *program, const char *const argv[],
                             const char *const envp[], const char *cwd, int flags) {
    memset(strings, 0, sizeof *strings);
    wchar_t *wide_program = to_wide(program);
    if (!wide_program) return ERROR_NOT_ENOUGH_MEMORY;
    DWORD error = find_program(wide_program, strings->program);
    free(wide_program);
    if (error) return error;
    strings->command_line = build_command_line(argv, flags & SPX_VERBATIM_ARGUMENTS);
    if (envp) strings->environment = build_environment_block(envp);
    if (cwd) strings->cwd = to_wide(cwd);
    if (!strings->command_line || (envp && !strings->environment) || (cwd && !strings->cwd))
        return ERROR_NOT_ENOUGH_MEMORY;
    return 0;
}

static DWORD create_process(const spawn_strings *strings, spawn_setup *setup, int flags, PROCESS_INFORMATION *process) {
    DWORD creation = EXTENDED_STARTUPINFO_PRESENT | CREATE_UNICODE_ENVIRONMENT;
    if (!(flags & SPX_SHOW_CONSOLE)) creation |= CREATE_NO_WINDOW;
    if (!CreateProcessW(strings->program, strings->command_line, NULL, NULL, TRUE, creation, strings->environment,
                        strings->cwd, &setup->info.StartupInfo, process))
        return GetLastError();
    return 0;
}

/* Hands the caller's ends of the Streams over to the caller. */
static void hand_over_streams(stream_ends ends[STREAM_COUNT], spx_id streams[STREAM_COUNT]) {
    for (int stream = 0; stream < STREAM_COUNT; stream++) {
        streams[stream] = ends[stream].image_end == NO_HANDLE ? SPX_NO_STREAM : as_id(ends[stream].image_end);
        ends[stream].image_end = NO_HANDLE;
    }
}

int spx_spawn(const char *program, const char *const argv[], const char *const envp[],
             const char *cwd, int stdin_wiring, int stdout_wiring, int stderr_wiring,
             const char *const paths[3], int flags, spx_id *process, spx_id streams[3], int *os_error) {
    const int wirings[STREAM_COUNT] = {stdin_wiring, stdout_wiring,
                                       flags & SPX_MERGE_STDERR ? MERGED_INTO_STDOUT : stderr_wiring};
    stream_ends ends[STREAM_COUNT] = {{NO_HANDLE, NO_HANDLE}, {NO_HANDLE, NO_HANDLE}, {NO_HANDLE, NO_HANDLE}};
    spawn_strings strings;
    spawn_setup setup;
    PROCESS_INFORMATION created = {0};

    memset(&setup, 0, sizeof setup);
    DWORD error = convert_strings(&strings, program, argv, envp, cwd, flags);
    if (!error) error = open_streams(wirings, paths, ends);
    if (!error) error = init_setup(&setup, wirings, ends);
    if (!error) error = create_process(&strings, &setup, flags, &created);
    destroy_setup(&setup);
    free_strings(&strings);

    if (error) {
        close_ends(ends);
        return fail(os_error, error);
    }
    CloseHandle(created.hThread);
    *process = as_id(created.hProcess);
    hand_over_streams(ends, streams);
    close_ends(ends);
    return SPX_OK;
}

/* --- reading and writing ----------------------------------------------- */

static int is_end_of_pipe(DWORD os_error) {
    return os_error == ERROR_BROKEN_PIPE || os_error == ERROR_HANDLE_EOF;
}

int spx_read(spx_id stream, void *bytes, int capacity, int *os_error) {
    HANDLE pipe = as_handle(stream);
    DWORD available = 0, count = 0;
    if (stream == SPX_NO_STREAM) return fail(os_error, ERROR_INVALID_HANDLE);
    if (!PeekNamedPipe(pipe, NULL, 0, NULL, &available, NULL))
        return is_end_of_pipe(GetLastError()) ? SPX_EOF : fail(os_error, GetLastError());
    if (available == 0) return SPX_WOULD_BLOCK;
    if (available > (DWORD)capacity) available = (DWORD)capacity;
    if (!ReadFile(pipe, bytes, available, &count, NULL))
        return is_end_of_pipe(GetLastError()) ? SPX_EOF : fail(os_error, GetLastError());
    return (int)count;
}

int spx_write_state_size(void) {
    return (int)sizeof(write_state);
}

/* Answers SPX_OK once no write is in flight, SPX_WOULD_BLOCK while one is, SPX_ERROR if it failed. */
static int settle_write_in_flight(HANDLE pipe, write_state *state, int *os_error) {
    DWORD written;
    if (!state->in_flight) return SPX_OK;
    if (!GetOverlappedResult(pipe, &state->overlapped, &written, FALSE)) {
        DWORD error = GetLastError();
        if (error == ERROR_IO_INCOMPLETE) return SPX_WOULD_BLOCK;
        state->in_flight = 0;
        return fail(os_error, error);
    }
    state->in_flight = 0;
    return SPX_OK;
}

/* The caller's bytes may move or vanish once this call returns, so the write works on a copy. */
static int start_write(HANDLE pipe, write_state *state, const void *bytes, DWORD count, int *os_error) {
    DWORD written;
    memcpy(state->bytes, bytes, count);
    memset(&state->overlapped, 0, sizeof state->overlapped);
    if (WriteFile(pipe, state->bytes, count, &written, &state->overlapped)) return (int)count;
    if (GetLastError() != ERROR_IO_PENDING) return fail(os_error, GetLastError());
    state->in_flight = 1;
    return (int)count; /* accepted: the operating system delivers them from the copy */
}

int spx_write(spx_id stream, void *write_state_memory, const void *bytes, int count, int *os_error) {
    HANDLE pipe = as_handle(stream);
    write_state *state = write_state_memory;
    if (stream == SPX_NO_STREAM) return fail(os_error, ERROR_INVALID_HANDLE);
    if (!state) return fail(os_error, ERROR_INVALID_PARAMETER);
    int settled = settle_write_in_flight(pipe, state, os_error);
    if (settled != SPX_OK) return settled;
    if (count <= 0) return 0;
    if (count > STDIN_PIPE_BUFFER_SIZE) count = STDIN_PIPE_BUFFER_SIZE;
    return start_write(pipe, state, bytes, (DWORD)count, os_error);
}

/* Stops the write in flight and waits until the operating system no longer uses its memory.
 * CancelIo would only cancel a write started by the calling thread: the image may close from another. */
static void drop_write_in_flight(HANDLE pipe, write_state *state) {
    DWORD written;
    CancelIoEx(pipe, &state->overlapped);
    GetOverlappedResult(pipe, &state->overlapped, &written, TRUE);
    state->in_flight = 0;
}

int spx_close(spx_id stream, void *write_state_memory, int force, int *os_error) {
    HANDLE pipe = as_handle(stream);
    write_state *state = write_state_memory;
    int ignored_error;
    if (stream == SPX_NO_STREAM) return fail(os_error, ERROR_INVALID_HANDLE);
    if (state && settle_write_in_flight(pipe, state, &ignored_error) == SPX_WOULD_BLOCK) {
        if (!force) return SPX_WOULD_BLOCK;
        drop_write_in_flight(pipe, state);
    }
    return CloseHandle(pipe) ? SPX_OK : fail(os_error, GetLastError());
}

/* --- exit and stopping ------------------------------------------------- */

/* spx_spawn only answers real handles. A negative one is a pseudo-handle: (HANDLE)-1 is the image's
 * own process, which spx_kill would terminate. */
static int is_process_handle(spx_id process) {
    return process > 0;
}

int spx_poll_exit(spx_id process, int *exited, int *exit_code, int *term_signal, int *os_error) {
    if (!is_process_handle(process)) return fail(os_error, ERROR_INVALID_HANDLE);
    DWORD code;
    DWORD state = WaitForSingleObject(as_handle(process), 0);
    if (state == WAIT_TIMEOUT) {
        *exited = 0;
        return SPX_OK;
    }
    if (state != WAIT_OBJECT_0 || !GetExitCodeProcess(as_handle(process), &code)) return fail(os_error, GetLastError());
    *exited = 1;
    *exit_code = (int)code;
    *term_signal = 0; /* Windows has no signals */
    return SPX_OK;
}

static int has_ended(HANDLE process) {
    return WaitForSingleObject(process, 0) == WAIT_OBJECT_0;
}

/* Windows cannot ask a process without a window to stop: terminating is always forced. */
int spx_kill(spx_id process, int *os_error) {
    if (!is_process_handle(process)) return fail(os_error, ERROR_INVALID_HANDLE);
    if (TerminateProcess(as_handle(process), FORCED_EXIT_CODE)) return SPX_OK;
    DWORD error = GetLastError();
    return has_ended(as_handle(process)) ? SPX_OK : fail(os_error, error); /* it may have ended by itself */
}

int spx_terminate(spx_id process, int *os_error) {
    return spx_kill(process, os_error);
}

int spx_signal(spx_id process, int signal_number, int *os_error) {
    (void)process;
    (void)signal_number;
    return fail(os_error, ERROR_NOT_SUPPORTED);
}

long spx_pid(spx_id process) {
    return (long)GetProcessId(as_handle(process));
}

void spx_release(spx_id process) {
    CloseHandle(as_handle(process));
}

int spx_error_message(int os_error, char *message, int capacity) {
    wchar_t wide[512];
    DWORD length = FormatMessageW(FORMAT_MESSAGE_FROM_SYSTEM | FORMAT_MESSAGE_IGNORE_INSERTS, NULL, (DWORD)os_error, 0,
                                  wide, sizeof wide / sizeof *wide, NULL);
    while (length > 0 && (wide[length - 1] == L'\r' || wide[length - 1] == L'\n' || wide[length - 1] == L' ')) length--;
    wide[length] = L'\0';
    if (length == 0 || !WideCharToMultiByte(CP_UTF8, 0, wide, -1, message, capacity, NULL, NULL))
        snprintf(message, (size_t)capacity, "Windows error %d", os_error);
    return SPX_OK;
}
