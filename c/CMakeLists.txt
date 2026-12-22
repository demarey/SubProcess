# CMake 3.10 is enough. The policies are those of 3.16 where they are known: CMP0091, of 3.15, is what makes
# CMAKE_MSVC_RUNTIME_LIBRARY count.
cmake_minimum_required(VERSION 3.10...3.16)
project(spx_subprocess C)

# The project builds on its own, or inside another build (the Pharo VM) with add_subdirectory.
if(CMAKE_SOURCE_DIR STREQUAL CMAKE_CURRENT_SOURCE_DIR)
  set(SPX_TOP_LEVEL ON)
else()
  set(SPX_TOP_LEVEL OFF)
endif()

option(SPX_BUILD_TESTS "Build the C tests (spx_tests)" ${SPX_TOP_LEVEL})
option(SPX_BUILD_TEST_HELPER "Build the program the tests spawn (spx_test_helper)" ${SPX_BUILD_TESTS})

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_C_VISIBILITY_PRESET hidden)

if(WIN32)
  set(BACKEND src/spx_win32.c)
else()
  set(BACKEND src/spx_posix.c)
endif()
set(SOURCES ${BACKEND} src/spx_common.c)

# The C runtime is linked into the library: Windows does not come with VCRUNTIME140.dll, and without it
# the library cannot be loaded. A machine with Visual Studio, such as those of the CI, never shows it.
if(MSVC)
  if(CMAKE_VERSION VERSION_LESS 3.15)
    message(FATAL_ERROR "With Visual Studio, CMake 3.15 is needed to link the C runtime into the library")
  endif()
  set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")
endif()

# Before glibc 2.34, dlsym and pthread_sigmask are in libraries of their own.
if(NOT WIN32)
  find_package(Threads REQUIRED)
  set(SYSTEM_LIBRARIES Threads::Threads ${CMAKE_DL_LIBS})
endif()

# Warnings are errors only in a standalone build: a parent build decides its own policy.
if(MSVC)
  add_compile_options(/W4 /D_CRT_SECURE_NO_WARNINGS)
  if(SPX_TOP_LEVEL)
    add_compile_options(/WX)
  endif()
else()
  add_compile_options(-Wall -Wextra)
  if(SPX_TOP_LEVEL)
    add_compile_options(-Werror)
  endif()
endif()

# The library the Pharo image loads. On Windows it is named spx_subprocess.dll, without "lib".
# Its runtime file has no output directory of its own, so that a parent build puts it where it packages it;
# its import library (Windows), which nothing links against, stays in this build directory.
add_library(spx_subprocess SHARED ${SOURCES})
target_include_directories(spx_subprocess PUBLIC include)
target_link_libraries(spx_subprocess PRIVATE ${SYSTEM_LIBRARIES})
set_target_properties(spx_subprocess PROPERTIES ARCHIVE_OUTPUT_DIRECTORY ${CMAKE_CURRENT_BINARY_DIR})
if(WIN32)
  set_target_properties(spx_subprocess PROPERTIES PREFIX "")
endif()

# The test programs stay in this build directory, never in a parent's output directory.
if(SPX_BUILD_TEST_HELPER)
  add_executable(spx_test_helper test/spx_test_helper.c)
  set_target_properties(spx_test_helper PROPERTIES RUNTIME_OUTPUT_DIRECTORY ${CMAKE_CURRENT_BINARY_DIR})
endif()

# The tests compile the backend in, so that they also run where the library is not on the search path.
if(SPX_BUILD_TESTS)
  add_executable(spx_tests test/spx_tests.c test/spx_fixture.c test/spx_process_tests.c test/spx_stream_tests.c
                 test/spx_program_tests.c ${SOURCES})
  target_include_directories(spx_tests PRIVATE include test)
  target_link_libraries(spx_tests PRIVATE ${SYSTEM_LIBRARIES})
  set_target_properties(spx_tests PROPERTIES RUNTIME_OUTPUT_DIRECTORY ${CMAKE_CURRENT_BINARY_DIR})
endif()

if(SPX_TOP_LEVEL AND SPX_BUILD_TESTS AND SPX_BUILD_TEST_HELPER)
  enable_testing()
  add_test(NAME shim COMMAND spx_tests $<TARGET_FILE:spx_test_helper>)
endif()
