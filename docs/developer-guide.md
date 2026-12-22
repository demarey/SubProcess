# Developer guide

How to build, test and change Subprocess. Read [how it works](how-it-works.md) first; the vocabulary
is in [CONTEXT.md](../CONTEXT.md).

## Layout

```
c/include/spx_subprocess.h   the whole C interface
c/src/spx_posix.c              macOS and Linux backend
c/src/spx_win32.c              Windows backend
c/src/spx_common.c             what the backends share
c/test/spx_tests.c             runs the tests of the C interface
c/test/spx_*_tests.c           the tests, one file per suite
c/test/spx_fixture.c           what the tests share: spawning, reading, the fixture
c/test/spx_test_helper.c       the program the tests spawn
c/test/greatest.h              the test framework (greatest 1.5.0, vendored)
c/Makefile                    local build, macOS and Linux
c/CMakeLists.txt              build for all platforms and for CI
src/Subprocess/               the Pharo code (Tonel)
src/Subprocess-Tests/         its tests
src/BaselineOfSubprocess/     how to load it
scripts/run-pharo-tests.st    runs the Pharo tests from the command line
.github/workflows/build.yml   CI: build, test, release binaries
docs/adr/                     decisions that are hard to reverse
```

## How the classes are grouped

Each package groups its classes in tags:

| Package | Tag | What is in it |
|---|---|---|
| `Subprocess` | Commands | what you describe and what you get back: `SPXCommand`, the Stream Wirings, `SPXResult`, `SPXExitStatus` |
| | Children | a running child and its Streams: `SPXChildProcess`, `SPXChildInput`, `SPXChildOutput`, text reading, sinks, the callback queue |
| | Servicing | what keeps children up to date: `SPXSpawner`, `SPXPoller`, `SPXMonitor` |
| | Backend | the binding to the C library: `SPXSubprocessLibrary`, its spawn arguments, its installer, system versions |
| | Errors | `SPXError` and its subclasses |
| `Subprocess-Tests` | Tests | the test classes |
| | Fakes | what tests use in place of the real thing: `SPXFakeBackend`, `SPXFakeChild`, `SPXFakeStream`, `SPXFakePlatform`, `SPXSteppedPoller` |

The extensions of the platform classes (`OSPlatform` and its subclasses) have no tag.

## Building the shim

On macOS and Linux, with only a C compiler:

```bash
make -C c test lib
```

That builds into `build/`, runs the C tests, and produces `libspx_subprocess.dylib` or `.so`.

On any platform with CMake 3.10 or later, 3.15 with Visual Studio (the only way on Windows):

```bash
cmake -S c -B build && cmake --build build && ctest --test-dir build --output-on-failure
```

From macOS or Linux, the Windows backend can at least be compiled with MinGW, which catches most
mistakes before CI does:

```bash
x86_64-w64-mingw32-gcc -std=c11 -Wall -Wextra -Werror -Ic/include -shared -o build/spx_subprocess.dll c/src/spx_win32.c c/src/spx_common.c
```

Warnings are errors in every standalone build.

The CMake project can also be built inside another one with `add_subdirectory(c)`, as the Pharo VM
does. There, warnings are not errors, the library goes to the parent's output directory, and two
options choose what else is built: `SPX_BUILD_TESTS` builds `spx_tests` (default ON on its own, OFF
as a subproject) and `SPX_BUILD_TEST_HELPER` builds `spx_test_helper` (default: `SPX_BUILD_TESTS`).
The test programs always stay in the project's own build directory.

## Running the tests

**C tests.** `make -C c test`, or directly:

```bash
build/spx_tests build/spx_test_helper
```

The first argument is the path of the helper program. The options of
[greatest](https://github.com/silentbicycle/greatest) come after it: `-v` names every test, `-s
streams` runs one suite (`processes`, `streams`, `programs_and_arguments`), `-t bare_program` the tests
whose name contains that text, `-l` lists them. A failed check prints what was expected and what came;
the exit code is non-zero if any test failed.

**Pharo tests.** The library must be next to the image, and `SPX_TEST_HELPER` must hold the path of
the helper, otherwise the end-to-end tests are skipped:

```bash
cp build/libspx_subprocess.dylib /path/to/image/directory/
SPX_TEST_HELPER=$PWD/build/spx_test_helper pharo /path/to/Pharo.image st scripts/run-pharo-tests.st
```

The copy next to the image wins over a library the VM ships (`SPXSubprocessLibrary>>libraryNamed:`);
without one, the image loads the VM's.

The script loads the code from the working directory (or from `SPX_REPOSITORY`), runs every test and
does not save the image. In the image itself, run the `Subprocess-Tests` package from the test
runner; start Pharo with `SPX_TEST_HELPER` set to include the end-to-end tests.

| Test class | Tests | Needs the library |
|---|---|---|
| `SPXExitStatusTest`, `SPXResultTest`, `SPXCommandTest` | the value objects and the Command | no |
| `SPXChildProcessTest` | a Child Process against a fake backend, stepped by hand | no |
| `SPXRunningCommandTest` | `run`, `runChecked`, `runWithTimeout:`, `runCheckedWithTimeout:` against a fake backend | no |
| `SPXPollerTest` | the Poller running by itself, against a fake backend | no |
| `SPXLibraryInstallerTest` | download names and locations, in a memory file system | no |
| `SPXShimIntegrationTest` | real children through the real library | yes |

## How we work

**Test first.** Write one failing test, make it pass with the least code, tidy up, repeat. No
production code without a test that needed it, in C as in Pharo.

**Test at the agreed seams, not inside.**

- *C:* the functions of `spx_subprocess.h`. Tests spawn the helper program and observe it only
  through that interface. Static functions are never tested directly. Every test runs between the
  setup and teardown of one fixture: the teardown gives up every child spawned with `spawn_with`,
  puts `PATH` back and removes the batch files of the Windows tests, also when an assertion ended the
  test early. So a test does not clean up after itself; it only has to undo, before its first
  assertion, what would disturb the report, such as a redirected stdout.
- *Pharo, without a child:* the twelve process backend messages (listed in [how it works](how-it-works.md)).
  `SPXFakeBackend` spawns `SPXFakeChild` objects that a test scripts — `writeStdout:`, `exitWith:`,
  `acceptAtMost:`, `breakStdin`, `postponeClosingStdin:` — and `SPXSteppedPoller` only moves when the
  test sends `tick`. This makes every interleaving reproducible: partial writes, output after exit,
  a close that must be retried. The fake is strict: it signals an error when a child is asked for
  its exit twice, signalled after its exit, or when a stream is used after it was closed.
- *Pharo, end to end:* `SPXCommand` and `SPXChildProcess` against the real library.

A new behaviour usually gets a C test, a fake backend test for the Pharo logic, and one end-to-end test
that the two fit together.

**Keep the code small and named after the domain.** One job per function or class. Use the words of
`CONTEXT.md` and add to it when a new concept appears. Prefer a new class to a flag: Stream wirings
and output sinks are class hierarchies, not `ifTrue:` chains. Platform differences belong on Pharo's
own `OSPlatform` classes as extension methods prefixed `subprocess`, and library file names in
`SPXSubprocessLibrary`, where `FFILibrary` expects them.

**Record decisions that are hard to reverse** as a short ADR in `docs/adr/`.

## The test helper

`spx_test_helper <mode> [argument]` is a child that does one predictable thing, so that no test
depends on a shell or on programs that differ between systems.

| Mode | Does |
|---|---|
| `exit N` | exits with code N |
| `echo` | copies stdin to stdout until stdin ends |
| `out N`, `err N`, `both N` | writes N bytes (`o` to stdout, `e` to stderr) |
| `sleep MS` | sleeps |
| `cwd` | prints its working directory |
| `env NAME` | prints that environment variable, or `<unset>` |
| `args ...` | prints each argument in brackets |
| `sigpipe` | prints whether SIGPIPE is `ignored` or `default` (not on Windows) |

Add a mode when a test needs a child behaviour that none of these gives.

## Changing the C interface

1. Write the failing C test.
2. Declare the function in `spx_subprocess.h`, with a comment that says what each outcome means.
3. Implement it in **both** backends. If one platform cannot do it, it still exists there and answers
   `SPX_ERROR`, like `spx_signal` on Windows.
4. Keep it stateless: a function takes the identifiers it needs and reports its error through an
   `os_error` argument. No static variables, nothing allocated that outlives the call.
5. Bump `SPX_ABI_VERSION` in the header and `SPXSubprocessLibrary class>>abiVersion` together whenever a
   signature or a constant changes. The image refuses a library with another version instead of
   crashing in it.
6. Bind it in `SPXSubprocessLibrary`: one `sp_...` method holding the `ffiCall:`, and a process backend message that turns
   outcomes into objects and errors. Identifiers are `int64` in the signatures. Add the same message
   to `SPXFakeBackend`.

Rules the backends follow:

- **Never wait.** No blocking read, write or wait, on any path.
- **Every error path releases what it acquired.** Spawning opens up to six descriptors before it can
  fail.
- **A child inherits only its own three Streams.**
- **No state between calls**, and no threads.

And the rules the caller follows. Each has one owner in Pharo, and the fake backend checks them:

- **Never poll or signal a process whose exit was reported** — `SPXChildProcess`.
- **Close each stream once** — `SPXChildInput` and `SPXChildOutput`, each for its own.
- **Keep polling released processes** until they have ended — `SPXSubprocessLibrary`.

## Releasing

The Pharo code downloads the binary of the release named by `SPXSubprocessLibrary class>>releaseVersion`.

1. Set `releaseVersion` to the new version, for example `'1.1.0'`, and name it in the loading instructions of
   the README and the user guide.
2. Commit, push `main` and wait for its build to pass, then tag `v1.1.0` and push the tag.
3. CI builds and tests each platform and attaches the binaries to the release, named
   `spx_subprocess-<family>-<processor>.<extension>` — for example `spx_subprocess-unix-x64.so`,
   where the family is Pharo's `OSPlatform current family` in lower case.

The binaries must run on the oldest systems the documentation names, not only on those of the CI. So the
Linux one is built on Ubuntu 18.04, the macOS ones for macOS 10.15 (11.0 on arm64, the first there is), and
`scripts/check-minimum-system.sh` fails the build if a library needs a newer system.

The tag and `releaseVersion` must agree, or loading the baseline looks for binaries that do not
exist.

Each push to `main` that passes the build also publishes its binaries, under the same names, to the
prerelease `latest-dev`: its tag is moved to that commit and its files are replaced. They can be
downloaded from `https://github.com/pharo-project/SubProcess/releases/download/latest-dev/<name>`.

## What has been run, and what has not

| | State |
|---|---|
| macOS arm64 and x64, Linux x64, Windows x64 | CI runs the C tests and the Pharo tests on each push |
| Ubuntu 18.04 (glibc 2.27) | CI runs the C tests on each push |
| Linux arm64 | not run and no binary released: there is no stable Pharo 14 VM for it to test with |

## When something goes wrong

- **A Pharo test run hangs.** A waiting Pharo Process that spins instead of sleeping, at a priority
  above the test runner, hangs the whole VM. Run the script under a time limit
  (`perl -e 'alarm 90; exec @ARGV' pharo ...`) and print each test's name before running it to find
  which one.
- **`External module not found`** or **`Could not find symbol`.** The library is not next to the
  image, or was built for another processor than the VM (`file` on both tells).
- **`SPXUnsupportedSystem`.** The library could not be loaded and the system is below the minimum its
  platform class answers in `subprocessMinimumSystem`. Raise those minimums when the C code starts
  using a newer system function, or when the released binaries are built on a newer system. A function that
  only some calls need can be looked up by name instead, like the one that sets a working directory on Linux.
- **The VM crashes in an FFI call.** Check that the `ffiCall:` signature in `SPXSubprocessLibrary` still matches
  the header, and that `abiVersion` was bumped with it.
- **A C test fails only sometimes.** Suspect the test's own waiting first: the fixtures give a child
  that makes no progress five seconds (`MAX_IDLE_MS`).
