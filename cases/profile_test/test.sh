#!/usr/bin/env bash
set -euo pipefail
echo ">>>>>>>>>>>>>>> $(pwd)"
rm -rf build build-cmake CMakeLists.txt CustomCMake.txt

fpm cmake --profile release -o CustomCMake.txt
grep -F -- "-O3" CustomCMake.txt
mv CustomCMake.txt CMakeLists.txt
cmake -B build-cmake
cmake --build build-cmake -j"$(nproc 2>/dev/null || echo 2)"
./build-cmake/profile_test.exe | grep -F "release build ok"
