program fpm_cmake_cli
    use fpm, only: build_model, fpm_model_t
    use fpm_command_line, only: fpm_build_settings
    use fpm_manifest, only: get_package_data, package_config_t
    use fpm_error, only: error_t
    use fpm_cmake_writer, only: write_cmake_lists
    implicit none

    type(package_config_t) :: package
    type(fpm_model_t) :: model
    type(fpm_build_settings) :: settings
    type(error_t), allocatable :: error
    character(len=256) :: arg, out_file
    integer :: i, nargs

    out_file = "CMakeLists.txt"
    nargs = command_argument_count()
    i = 1
    do while (i <= nargs)
        call get_command_argument(i, arg)
        select case (trim(arg))
        case ("-o", "--output")
            if (i + 1 <= nargs) then
                call get_command_argument(i + 1, out_file)
                i = i + 1
            else
                error stop "Missing filename after -o/--output"
            end if
        case ("-h", "--help")
            print '(a)', "Usage: fpm cmake [-o <output_file>]"
            stop 0
        case default
            error stop "Unknown argument: " // trim(arg)
        end select
        i = i + 1
    end do

    call get_package_data(package, "fpm.toml", error, apply_defaults=.true.)
    if (allocated(error)) error stop error%message

    settings%build_tests = .true.
    settings%build_apps = .true.
    settings%build_examples = .true.
    call build_model(model, settings, package, error)
    if (allocated(error)) error stop error%message

    call write_cmake_lists(model, trim(out_file))
    print '(a)', "Generated " // trim(out_file) // " for package: " // model%package_name
end program fpm_cmake_cli
