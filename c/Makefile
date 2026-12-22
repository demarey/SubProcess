# Local development build for macOS and Linux. CI and Windows use CMake.
CFLAGS ?= -std=c11 -Wall -Wextra -Werror -O2 -fPIC -Iinclude
# Before glibc 2.34, dlsym and pthread_sigmask are in libraries of their own.
LDLIBS = -lpthread -ldl
BUILD = ../build
UNAME := $(shell uname)
LIB = $(BUILD)/libspx_subprocess.$(if $(filter Darwin,$(UNAME)),dylib,so)
SOURCES = src/spx_posix.c src/spx_common.c

test: $(BUILD)/spx_tests $(BUILD)/spx_test_helper
	$(BUILD)/spx_tests $(BUILD)/spx_test_helper

lib: $(LIB)

$(LIB): $(SOURCES) include/spx_subprocess.h
	$(CC) $(CFLAGS) -shared -o $@ $(SOURCES) $(LDLIBS)

TESTS = test/spx_tests.c test/spx_fixture.c test/spx_process_tests.c test/spx_stream_tests.c test/spx_program_tests.c

$(BUILD)/spx_tests: $(TESTS) test/spx_fixture.h test/greatest.h $(SOURCES) include/spx_subprocess.h
	$(CC) $(CFLAGS) -Itest -o $@ $(TESTS) $(SOURCES) $(LDLIBS)

$(BUILD)/spx_test_helper: test/spx_test_helper.c
	$(CC) $(CFLAGS) -o $@ test/spx_test_helper.c

clean:
	rm -f $(BUILD)/*

.PHONY: test lib clean
