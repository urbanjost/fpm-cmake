program tester
    use, intrinsic :: iso_fortran_env, only: error_unit
    use testdrive, only: run_testsuite, error_type, check
    use stress_test, only: shout
    implicit none
    integer :: stat

    stat = 0
    call run_testsuite(collect_suite, error_unit, stat)
    if (stat > 0) error stop 1

contains
    subroutine collect_suite(testsuite)
        use testdrive, only: unittest_type, new_unittest
        type(unittest_type), allocatable, intent(out) :: testsuite(:)
        testsuite = [new_unittest("shout", test_shout)]
    end subroutine collect_suite

    subroutine test_shout(error)
        type(error_type), allocatable, intent(out) :: error
        call check(error, shout("hello") == "HELLO", "Expected HELLO")
    end subroutine test_shout
end program tester
