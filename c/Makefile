# Local development build for macOS and Linux. CI and Windows use CMake.
CFLAGS ?= -std=c11 -Wall -Wextra -Werror -O2 -fPIC -Iinclude
BUILD = ../build
UNAME := $(shell uname)
LIB = $(BUILD)/libsubprocess_shim.$(if $(filter Darwin,$(UNAME)),dylib,so)
SOURCES = src/spx_posix.c src/spx_common.c

test: $(BUILD)/spx_tests $(BUILD)/spx_test_helper
	$(BUILD)/spx_tests $(BUILD)/spx_test_helper

lib: $(LIB)

$(LIB): $(SOURCES) include/subprocess_shim.h
	$(CC) $(CFLAGS) -shared -o $@ $(SOURCES)

$(BUILD)/spx_tests: test/spx_tests.c test/greatest.h $(SOURCES) include/subprocess_shim.h
	$(CC) $(CFLAGS) -Itest -o $@ test/spx_tests.c $(SOURCES)

$(BUILD)/spx_test_helper: test/spx_test_helper.c
	$(CC) $(CFLAGS) -o $@ test/spx_test_helper.c

clean:
	rm -f $(BUILD)/*

.PHONY: test lib clean
