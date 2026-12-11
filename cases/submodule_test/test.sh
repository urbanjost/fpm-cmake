#!/usr/bin/env bash
set -euo pipefail
echo ">>>>>>>>>>>>>>> $(pwd)"
rm -rf build build-cmake CMakeLists.txt

fpm cmake
cmake -B build-cmake
cmake --build build-cmake -j"$(nproc 2>/dev/null || echo 2)"
./build-cmake/submodule_test.exe | grep -E "square\(6\) =[[:space:]]+36"
exit
