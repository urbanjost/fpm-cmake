# fpm-cmake test on a rudimentary fpm project

```bash
fpm new testit
cd testit
fpm cmake
```
should generate a CMakeLists.txt file similar to this

```cmake
cmake_minimum_required(VERSION 3.18)
project(testit_proj LANGUAGES Fortran)


# Package: testit
add_library(testit_lib STATIC
  "${CMAKE_CURRENT_SOURCE_DIR}/src/testit.f90"
)
set_target_properties(testit_lib PROPERTIES
  OUTPUT_NAME "testit"
  Fortran_MODULE_DIRECTORY "${CMAKE_BINARY_DIR}/mod/testit"
)
target_include_directories(testit_lib PUBLIC
  "${CMAKE_BINARY_DIR}/mod/testit"
)

add_executable(testit
 "${CMAKE_CURRENT_SOURCE_DIR}/app/main.f90"
)
target_link_libraries(testit PRIVATE testit_lib)

add_executable(check
 "${CMAKE_CURRENT_SOURCE_DIR}/test/check.f90"
)
target_link_libraries(check PRIVATE testit_lib)
enable_testing()
add_test(NAME check COMMAND check)

```
```bash
cmake -B build
cmake --build build 
ctest --test-dir build --output-on-failure
```
```text
-- Configuring done (0.1s)
-- Generating done (1.6s)
-- Build files have been written to: /cygdrive/d/stick/plugins/testit/build
[ 33%] Built target testit_lib
[ 66%] Built target testit
[100%] Built target check
Test project /cygdrive/d/stick/plugins/testit/build
    Start 1: check
1/1 Test #1: check ............................   Passed    0.11 sec

100% tests passed, 0 tests failed out of 1

Total Test time (real) =   0.25 sec
```
