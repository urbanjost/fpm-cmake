### Metapackage Test (|omp_test|)

Checks how |fpm-cmake| currently handles |[dependencies] openmp = "*"|
(which we will likely want to map to CMake's |find_package(OpenMP
REQUIRED)| + |OpenMP::OpenMP_Fortran|): 
