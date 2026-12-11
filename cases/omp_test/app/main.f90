    program main
        use omp_lib
        print *, "Max threads:", omp_get_max_threads()
    end program main
