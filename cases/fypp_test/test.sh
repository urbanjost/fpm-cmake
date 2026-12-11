#!/usr/bin/env bash
################################################################################
set -euo pipefail
echo ">>>>>>>>>>>>>>> $(pwd)"
rm -rf build build-cmake CMakeLists.txt

fpm cmake
cmake -B build-cmake
cmake --build build-cmake -j"$(nproc 2>/dev/null || echo 2)"
./build-cmake/fypp_test.exe | grep -F "compute(4) = 40"
################################################################################
exit
################################################################################
Installing fypp

Method I:
mkdir -p ~/.local/bin
curl -fsSL https://github.com/aradi/fypp/src/fypp.py -o ~/.local/bin/fypp
chmod +x ~/.local/bin/fypp
fypp --version

Method II:
git clone https://github.com/aradi/fypp

Method III:
rm -rf /tmp/fypp
git clone --depth 1 --branch 3.2 https://github.com/aradi/fypp /tmp/fypp
cp /tmp/fypp/bin/fypp ~/.local/bin/fypp
chmod +x ~/.local/bin/fypp
#rm -rf /tmp/fypp
fypp --version
################################################################################
