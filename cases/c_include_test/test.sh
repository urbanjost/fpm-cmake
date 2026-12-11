#!/usr/bin/env bash
set -euo pipefail
echo ">>>>>>>>>>>>>>> $(pwd)"
rm -rf build build-cmake CMakeLists.txt

fpm cmake
cmake -B build-cmake
cmake --build build-cmake -j"$(nproc 2>/dev/null || echo 2)"
./build-cmake/c_include_test.exe | grep -F "res = 22"
