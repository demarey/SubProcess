/* Minimal test harness: each test is a function; a failed assertion ends that test. */
#ifndef SPX_TEST_H
#define SPX_TEST_H

#include <stdio.h>
#include <string.h>

extern int spx_test_failed;

#define ASSERT(condition) \
    do { \
        if (!(condition)) { \
            printf("    FAILED %s:%d: %s\n", __FILE__, __LINE__, #condition); \
            spx_test_failed = 1; \
            return; \
        } \
    } while (0)

#define ASSERT_INT(expected, actual) \
    do { \
        long spx_expected = (long)(expected), spx_actual = (long)(actual); \
        if (spx_expected != spx_actual) { \
            printf("    FAILED %s:%d: %s: expected %ld, got %ld\n", __FILE__, __LINE__, #actual, spx_expected, spx_actual); \
            spx_test_failed = 1; \
            return; \
        } \
    } while (0)

#define RUN(test) spx_run_test(#test, test)

void spx_run_test(const char *name, void (*test)(void));
int spx_test_summary(void);

#endif
