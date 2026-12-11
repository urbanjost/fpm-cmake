#!/bin/bash

################################################################################
SKIP(){
gh repo delete fpm-cmake 
}
gh repo create fpm-cmake --public --source=. --push

################################################################################
# push an existing repository from the command line

git remote add origin https://github.com/urbanjost/fpm-cmake.git
git branch -M main
git push -u origin main
################################################################################
sleep 10
sync
gh repo edit --add-topic "fortran-package-manager"
sleep 10
sync
gh repo edit --add-topic "cmake"
sleep 10
sync
gh repo edit --add-topic "build-tools"
sleep 10
sync
gh repo edit --add-topic "fortran"
sleep 10
sync
gh repo edit --description "An fpm(1) plug-in for creating CMake files"
sync
################################################################################
