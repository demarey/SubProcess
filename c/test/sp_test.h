/* Minimal test harness: each test is a function; a failed assertion ends that test. */
#ifndef SP_TEST_H
#define SP_TEST_H

#include <stdio.h>
#include <string.h>

extern int sp_test_failed;

#define ASSERT(condition) \
    do { \
        if (!(condition)) { \
            printf("    FAILED %s:%d: %s\n", __FILE__, __LINE__, #condition); \
            sp_test_failed = 1; \
            return; \
        } \
    } while (0)

#define ASSERT_INT(expected, actual) \
    do { \
        long sp_expected = (long)(expected), sp_actual = (long)(actual); \
        if (sp_expected != sp_actual) { \
            printf("    FAILED %s:%d: %s: expected %ld, got %ld\n", __FILE__, __LINE__, #actual, sp_expected, sp_actual); \
            sp_test_failed = 1; \
            return; \
        } \
    } while (0)

#define RUN(test) sp_run_test(#test, test)

void sp_run_test(const char *name, void (*test)(void));
int sp_test_summary(void);

#endif
