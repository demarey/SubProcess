cmake_minimum_required(VERSION 3.16)
project(subprocess_shim C)

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_C_VISIBILITY_PRESET hidden)

if(WIN32)
  set(BACKEND src/spx_win32.c)
else()
  set(BACKEND src/spx_posix.c)
endif()
set(SOURCES ${BACKEND} src/spx_common.c)

if(MSVC)
  add_compile_options(/W4 /WX /D_CRT_SECURE_NO_WARNINGS)
else()
  add_compile_options(-Wall -Wextra -Werror)
endif()

# The library the Pharo image loads. On Windows it is named subprocess_shim.dll, without "lib".
add_library(subprocess_shim SHARED ${SOURCES})
target_include_directories(subprocess_shim PUBLIC include)
if(WIN32)
  set_target_properties(subprocess_shim PROPERTIES PREFIX "")
endif()

# The tests compile the backend in, so that they also run where the library is not on the search path.
add_executable(spx_test_helper test/spx_test_helper.c)
add_executable(spx_tests test/spx_tests.c test/spx_fixture.c test/spx_process_tests.c test/spx_stream_tests.c
               test/spx_program_tests.c ${SOURCES})
target_include_directories(spx_tests PRIVATE include test)

enable_testing()
add_test(NAME shim COMMAND spx_tests $<TARGET_FILE:spx_test_helper>)
