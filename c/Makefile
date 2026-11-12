# Local development build for macOS and Linux. CI and Windows use CMake.
CFLAGS ?= -std=c11 -Wall -Wextra -Werror -O2 -fPIC -Iinclude
BUILD = ../build
UNAME := $(shell uname)
LIB = $(BUILD)/libsubprocess_shim.$(if $(filter Darwin,$(UNAME)),dylib,so)
SOURCES = src/sp_posix.c src/sp_common.c

test: $(BUILD)/sp_tests $(BUILD)/sp_test_helper
	$(BUILD)/sp_tests $(BUILD)/sp_test_helper

lib: $(LIB)

$(LIB): $(SOURCES) include/subprocess_shim.h
	$(CC) $(CFLAGS) -shared -o $@ $(SOURCES)

$(BUILD)/sp_tests: test/sp_tests.c test/sp_test.h $(SOURCES) include/subprocess_shim.h
	$(CC) $(CFLAGS) -Itest -o $@ test/sp_tests.c $(SOURCES)

$(BUILD)/sp_test_helper: test/sp_test_helper.c
	$(CC) $(CFLAGS) -o $@ test/sp_test_helper.c

clean:
	rm -f $(BUILD)/*

.PHONY: test lib clean
