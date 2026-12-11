#!/bin/bash
cmake -B build -DCMAKE_Fortran_COMPILER=gfortran -DCMAKE_Fortran_FLAGS="-fcoarray=single -Wall -fcheck=all" 
cmake --build build  -- -k 
ctest --test-dir build --output-on-failure
