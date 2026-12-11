#!/usr/bin/env bash
set -euo pipefail
echo ">>>>>>>>>>>>>>> $(pwd)"
rm -rf build build-cmake CMakeLists.txt

fpm cmake
cmake -B build-cmake
cmake --build build-cmake -j"$(nproc 2>/dev/null || echo 2)"
ctest --test-dir build-cmake --output-on-failure
./build-cmake/testit | grep -F "Hello, testit!"

# Testing |cmake --install rules

cmake --install build-cmake --prefix "$PWD/install-test"
test -f install-test/bin/testit || test -f install-test/bin/testit
test -f install-test/lib/libtestit.a
test -f install-test/include/testit.mod
 
####################################################
