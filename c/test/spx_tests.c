/* Runs the tests of the C interface with greatest (greatest.h, vendored from
 * https://github.com/silentbicycle/greatest, v1.5.0).
 *
 *   spx_tests <path to spx_test_helper> [greatest options: -v, -s SUITE, -t TEST, -l, -h]
 *
 * The suites are in spx_*_tests.c; what they share, the fixture included, is in spx_fixture.c. */
#include "spx_fixture.h"

SUITE_EXTERN(processes);
SUITE_EXTERN(streams);
SUITE_EXTERN(programs_and_arguments);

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
