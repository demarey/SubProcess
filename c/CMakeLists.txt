cmake_minimum_required(VERSION 3.16)
project(subprocess_shim C)

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_C_VISIBILITY_PRESET hidden)

if(WIN32)
  set(BACKEND src/sp_win32.c)
else()
  set(BACKEND src/sp_posix.c)
endif()
set(SOURCES ${BACKEND} src/sp_common.c)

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
add_executable(sp_test_helper test/sp_test_helper.c)
add_executable(sp_tests test/sp_tests.c ${SOURCES})
target_include_directories(sp_tests PRIVATE include test)

enable_testing()
add_test(NAME shim COMMAND sp_tests $<TARGET_FILE:sp_test_helper>)
