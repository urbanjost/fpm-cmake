module fpm_cmake_writer
    use fpm_model, only: fpm_model_t, package_t, srcfile_t, &
                         FPM_SCOPE_LIB, FPM_SCOPE_DEP, FPM_SCOPE_APP, &
                         FPM_SCOPE_TEST, FPM_SCOPE_EXAMPLE
    use fpm_targets, only: build_target_t, build_target_ptr, build_target_list, &
                           FPM_TARGET_EXECUTABLE, FPM_TARGET_ARCHIVE
    implicit none
    private
    public :: write_cmake_lists

contains

    subroutine write_cmake_lists(model, filename)
        type(fpm_model_t), intent(inout), target :: model
        character(len=*), intent(in) :: filename

        type(build_target_ptr), allocatable :: targets(:)
        integer :: unit, i
        logical :: has_c, has_cxx, has_fypp

        ! Resolve exact build targets and dependency DAG
        call build_target_list(targets, model)

        ! Detect languages and fypp across all packages
        call scan_features(model, has_c, has_cxx, has_fypp)

        open(newunit=unit, file=filename, status="replace", action="write")

        ! --- 1. Project Header ---
        write(unit, '(a)') "cmake_minimum_required(VERSION 3.18)"
        write(unit, '(a)', advance="no") "project(" // sanitize_name(model%package_name) // " LANGUAGES Fortran"
        if (has_c)   write(unit, '(a)', advance="no") " C"
        if (has_cxx) write(unit, '(a)', advance="no") " CXX"
        write(unit, '(a)') ")"
        write(unit, '(a)') ""

        ! --- 2. Global Language Compile Flags from fpm ---
        call write_global_flags(unit, model, has_c, has_cxx)

        ! --- 3. Fypp Helper Function (if needed anywhere in dependency tree) ---
        if (has_fypp) then
            call write_fypp_helper(unit)
        end if

        ! --- 4. Emit Library Targets for Root Package and All fpm Dependencies ---
        do i = 1, size(model%packages)
            call write_package_library(unit, model, model%packages(i), targets)
        end do

        ! --- 5. Emit Executables, Examples, and Tests ---
        call write_executables_and_tests(unit, targets, has_cxx)

        close(unit)
    end subroutine write_cmake_lists

    subroutine scan_features(model, has_c, has_cxx, has_fypp)
        type(fpm_model_t), intent(in) :: model
        logical, intent(out) :: has_c, has_cxx, has_fypp
        integer :: i, j
        character(:), allocatable :: ext

        has_c = .false.
        has_cxx = .false.
        has_fypp = .false.

        do i = 1, size(model%packages)
            if (.not. allocated(model%packages(i)%sources)) cycle
            do j = 1, size(model%packages(i)%sources)
                ext = get_extension(model%packages(i)%sources(j)%file_name)
                select case (ext)
                case (".c")
                    has_c = .true.
                case (".cpp", ".cxx", ".cc")
                    has_cxx = .true.
                case (".fypp", ".fpp")
                    has_fypp = .true.
                end select
            end do
        end do
    end subroutine scan_features

    subroutine write_global_flags(unit, model, has_c, has_cxx)
        integer, intent(in) :: unit
        type(fpm_model_t), intent(in) :: model
        logical, intent(in) :: has_c, has_cxx

        if (allocated(model%fortran_compile_flags)) then
            if (len_trim(model%fortran_compile_flags) > 0) then
                write(unit, '(a)') "set(FPM_FORTRAN_FLAGS """ // trim(adjustl(model%fortran_compile_flags)) // """)"
                write(unit, '(a)') "separate_arguments(FPM_FORTRAN_FLAGS)"
                write(unit, '(a)') "add_compile_options($<$<COMPILE_LANGUAGE:Fortran>:${FPM_FORTRAN_FLAGS}>)"
            end if
        end if

        if (has_c .and. allocated(model%c_compile_flags)) then
            if (len_trim(model%c_compile_flags) > 0) then
                write(unit, '(a)') "set(FPM_C_FLAGS """ // trim(adjustl(model%c_compile_flags)) // """)"
                write(unit, '(a)') "separate_arguments(FPM_C_FLAGS)"
                write(unit, '(a)') "add_compile_options($<$<COMPILE_LANGUAGE:C>:${FPM_C_FLAGS}>)"
            end if
        end if

        if (has_cxx .and. allocated(model%cxx_compile_flags)) then
            if (len_trim(model%cxx_compile_flags) > 0) then
                write(unit, '(a)') "set(FPM_CXX_FLAGS """ // trim(adjustl(model%cxx_compile_flags)) // """)"
                write(unit, '(a)') "separate_arguments(FPM_CXX_FLAGS)"
                write(unit, '(a)') "add_compile_options($<$<COMPILE_LANGUAGE:CXX>:${FPM_CXX_FLAGS}>)"
            end if
        end if
        write(unit, '(a)') ""
    end subroutine write_global_flags

    subroutine write_fypp_helper(unit)
        integer, intent(in) :: unit
        write(unit, '(a)') "find_program(FYPP_EXECUTABLE fypp REQUIRED)"
        write(unit, '(a)') "function(fpm_preprocess_fypp out_var pkg_tag flags)"
        write(unit, '(a)') "  set(generated_files)"
        write(unit, '(a)') "  separate_arguments(fypp_flag_list UNIX_COMMAND ""${flags}"")"
        write(unit, '(a)') "  foreach(src IN LISTS ARGN)"
        write(unit, '(a)') "    get_filename_component(src_name ""${src}"" NAME_WE)"
        write(unit, '(a)') "    get_filename_component(src_dir ""${src}"" DIRECTORY)"
        write(unit, '(a)') "    set(out_file ""${CMAKE_CURRENT_BINARY_DIR}/fypp/${pkg_tag}/${src_name}.f90"")"
        write(unit, '(a)') "    add_custom_command("
        write(unit, '(a)') "      OUTPUT ""${out_file}"""
        write(unit, '(a)') "      COMMAND ${CMAKE_COMMAND} -E make_directory ""${CMAKE_CURRENT_BINARY_DIR}/fypp/${pkg_tag}"""
        write(unit, '(a)') "      COMMAND ""${FYPP_EXECUTABLE}"" -I""${src_dir}"" ${fypp_flag_list} ""${src}"" ""${out_file}"""
        write(unit, '(a)') "      DEPENDS ""${src}"""
        write(unit, '(a)') "      VERBATIM"
        write(unit, '(a)') "    )"
        write(unit, '(a)') "    list(APPEND generated_files ""${out_file}"")"
        write(unit, '(a)') "  endforeach()"
        write(unit, '(a)') "  set(${out_var} ""${generated_files}"" PARENT_SCOPE)"
        write(unit, '(a)') "endfunction()"
        write(unit, '(a)') ""
    end subroutine write_fypp_helper

    subroutine write_package_library(unit, model, pkg, targets)
        integer, intent(in) :: unit
        type(fpm_model_t), intent(in) :: model
        type(package_t), intent(in) :: pkg
        type(build_target_ptr), intent(in) :: targets(:)

        character(:), allocatable :: tgt_name, cmake_path, ext, fypp_flags
        character(:), allocatable :: dep_pkgs(:), ext_libs(:)
        integer :: j, k, n_std, n_fypp

        if (.not. allocated(pkg%sources)) return

        n_std = 0
        n_fypp = 0
        do j = 1, size(pkg%sources)
            if (is_lib_scope(pkg%sources(j)%unit_scope)) then
                ext = get_extension(pkg%sources(j)%file_name)
                if (ext == ".fypp" .or. ext == ".fpp") then
                    n_fypp = n_fypp + 1
                else
                    n_std = n_std + 1
                end if
            end if
        end do

        if (n_std + n_fypp == 0) return

        tgt_name = sanitize_name(pkg%name)
        write(unit, '(a)') "# Package: " // pkg%name

        ! --- Preprocess .fypp files with package-specific macros ---
        if (n_fypp > 0) then
            fypp_flags = collect_fypp_flags(pkg)
            write(unit, '(a)') "fpm_preprocess_fypp(FYPP_OUT_" // tgt_name // " """ // tgt_name // """ """ // fypp_flags // """"
            do j = 1, size(pkg%sources)
                if (is_lib_scope(pkg%sources(j)%unit_scope)) then
                    ext = get_extension(pkg%sources(j)%file_name)
                    if (ext == ".fypp" .or. ext == ".fpp") then
                        cmake_path = to_cmake_path(pkg%sources(j)%file_name)
                        write(unit, '(a)') "  ""${CMAKE_CURRENT_SOURCE_DIR}/" // cmake_path // """"
                    end if
                end if
            end do
            write(unit, '(a)') ")"
        end if

        ! --- Static Library Target ---
        write(unit, '(a)') "add_library(" // tgt_name // " STATIC"
        do j = 1, size(pkg%sources)
            if (is_lib_scope(pkg%sources(j)%unit_scope)) then
                ext = get_extension(pkg%sources(j)%file_name)
                if (ext /= ".fypp" .and. ext /= ".fpp") then
                    cmake_path = to_cmake_path(pkg%sources(j)%file_name)
                    write(unit, '(a)') "  ""${CMAKE_CURRENT_SOURCE_DIR}/" // cmake_path // """"
                end if
            end if
        end do
        if (n_fypp > 0) then
            write(unit, '(a)') "  ${FYPP_OUT_" // tgt_name // "}"
        end if
        write(unit, '(a)') ")"

        ! --- Isolated Module Directory & Include Paths ---
        write(unit, '(a)') "set_target_properties(" // tgt_name // " PROPERTIES"
        write(unit, '(a)') "  Fortran_MODULE_DIRECTORY ""${CMAKE_BINARY_DIR}/mod/" // tgt_name // """"
        write(unit, '(a)') ")"
        write(unit, '(a)') "target_include_directories(" // tgt_name // " PUBLIC"
        write(unit, '(a)') "  ""${CMAKE_BINARY_DIR}/mod/" // tgt_name // """"

        if (allocated(model%include_dirs)) then
            do k = 1, size(model%include_dirs)
                cmake_path = to_cmake_path(model%include_dirs(k)%s)
                write(unit, '(a)') "  ""${CMAKE_CURRENT_SOURCE_DIR}/" // cmake_path // """"
            end do
        end if
        write(unit, '(a)') ")"

        ! --- Exact Direct Package Dependencies from build_target_t DAG ---
        call get_package_direct_deps(pkg%name, model, targets, dep_pkgs, ext_libs)
        do j = 1, size(dep_pkgs)
            write(unit, '(a)') "target_link_libraries(" // tgt_name // " PUBLIC " // & sanitize_name(dep_pkgs(j)) // ")"
        end do

        ! --- Native External Libraries for this Package ---
        do j = 1, size(ext_libs)

write(unit, '(a)') "target_link_libraries(" // tgt_name // " PUBLIC " //
trim(ext_libs(j)) // ")"
end do 
write(unit, '(a)') ""
end subroutine write_package_library 
subroutine write_executables_and_tests(unit, targets, has_cxx)
integer, intent(in) :: unit
type(build_target_ptr), intent(in) :: targets(:)
logical, intent(in) :: has_cxx 
integer :: i, j
character(:), allocatable :: exe_name, cmake_path
character(:), allocatable :: dep_pkgs(:), ext_libs(:)
logical :: has_tests 
has_tests = .false. 
do i = 1, size(targets)
if (.not. associated(targets(i)%ptr)) cycle
if (targets(i)%ptr%target_type /= FPM_TARGET_EXECUTABLE) cycle 
exe_name = sanitize_name(get_stem(targets(i)%ptr%output_name))
write(unit, '(a)') "add_executable(" // exe_name 
if (allocated(targets(i)%ptr%sources)) then
do j = 1, size(targets(i)%ptr%sources)
cmake_path = to_cmake_path(targets(i)%ptr%sources(j)%file_name)
write(unit, '(a)') " ""${CMAKE_CURRENT_SOURCE_DIR}/" // cmake_path // """"
end do
end if
write(unit, '(a)') ")" 
if (has_cxx) then
write(unit, '(a)') "set_property(TARGET " // exe_name // " PROPERTY
LINKER_LANGUAGE Fortran)"
end if 
! Link only the exact fpm libraries & native libs resolved for this target
call get_target_direct_deps(targets(i)%ptr, dep_pkgs, ext_libs)
do j = 1, size(dep_pkgs)
write(unit, '(a)') "target_link_libraries(" // exe_name // " PRIVATE " // &
sanitize_name(dep_pkgs(j)) // ")"
end do
do j = 1, size(ext_libs)
write(unit, '(a)') "target_link_libraries(" // exe_name // " PRIVATE
" // trim(ext_libs(j)) // ")"
end do 
! Register tests with CTest
if (allocated(targets(i)%ptr%sources)) then
if (size(targets(i)%ptr%sources) > 0) then
if (targets(i)%ptr%sources(1)%unit_scope == FPM_SCOPE_TEST) then
if (.not. has_tests) then
write(unit, '(a)') "enable_testing()"
has_tests = .true.
end if
write(unit, '(a)') "add_test(NAME " // exe_name // " COMMAND " //
exe_name // ")"
end if
end if
end if 
write(unit, '(a)') ""
end do
end subroutine write_executables_and_tests 
!> Collect -DMACRO flags from package preprocess config and source macros
function collect_fypp_flags(pkg) result(flags)
type(package_t), intent(in) :: pkg
character(:), allocatable :: flags
integer :: i, j 
flags = ""
if (allocated(pkg%preprocess)) then
do i = 1, size(pkg%preprocess)
if (allocated(pkg%preprocess(i)%macros)) then
do j = 1, size(pkg%preprocess(i)%macros)
flags = flags // " -D" // trim(pkg%preprocess(i)%macros(j)%s)
end do
end if
end do
end if
flags = trim(adjustl(flags))
end function collect_fypp_flags 
!> Find all unique package names and native libraries depended upon by
pkg_name
subroutine get_package_direct_deps(pkg_name, model, targets, dep_pkgs,
ext_libs)
character(len=*), intent(in) :: pkg_name
type(fpm_model_t), intent(in) :: model
type(build_target_ptr), intent(in) :: targets(:)
character(:), allocatable, intent(out) :: dep_pkgs(:), ext_libs(:) 
integer :: i, j
character(:), allocatable :: dname 
allocate(character(len=128) :: dep_pkgs(0))
allocate(character(len=128) :: ext_libs(0)) 
! Inspect all object/archive build targets belonging to pkg_name
do i = 1, size(targets)
if (.not. associated(targets(i)%ptr)) cycle
if (targets(i)%ptr%target_type == FPM_TARGET_EXECUTABLE) cycle
if (targets(i)%ptr%package_name /= pkg_name) cycle 
if (allocated(targets(i)%ptr%dependencies)) then
do j = 1, size(targets(i)%ptr%dependencies)
if (.not. associated(targets(i)%ptr%dependencies(j)%ptr)) cycle
dname = targets(i)%ptr%dependencies(j)%ptr%package_name
if (dname /= pkg_name) call push_unique(dep_pkgs, dname)
end do
end if 
if (allocated(targets(i)%ptr%link_libraries)) then
do j = 1, size(targets(i)%ptr%link_libraries)
call push_unique(ext_libs, targets(i)%ptr%link_libraries(j)%s)
end do
end if
end do 
if (allocated(model%link_libraries)) then
do j = 1, size(model%link_libraries)
call push_unique(ext_libs, model%link_libraries(j)%s)
end do
end if
end subroutine get_package_direct_deps 
!> Find direct package and native library dependencies for an
executable/test target
subroutine get_target_direct_deps(tgt, dep_pkgs, ext_libs)
type(build_target_t), intent(in) :: tgt
character(:), allocatable, intent(out) :: dep_pkgs(:), ext_libs(:)
integer :: j
character(:), allocatable :: dname 
allocate(character(len=128) :: dep_pkgs(0))
allocate(character(len=128) :: ext_libs(0)) 
if (allocated(tgt%dependencies)) then
do j = 1, size(tgt%dependencies)
if (.not. associated(tgt%dependencies(j)%ptr)) cycle
dname = tgt%dependencies(j)%ptr%package_name
call push_unique(dep_pkgs, dname)
end do
end if 
if (allocated(tgt%link_libraries)) then
do j = 1, size(tgt%link_libraries)
call push_unique(ext_libs, tgt%link_libraries(j)%s)
end do
end if
end subroutine get_target_direct_deps 
subroutine push_unique(list, item)
character(:), allocatable, intent(inout) :: list(:)
character(len=*), intent(in) :: item
character(:), allocatable :: tmp(:)
integer :: i, n 
if (len_trim(item) == 0) return
n = size(list)
do i = 1, n
if (trim(list(i)) == trim(item)) return
end do
allocate(character(len=128) :: tmp(n + 1))
if (n > 0) tmp(1:n) = list(1:n)
tmp(n + 1) = trim(item)
call move_alloc(tmp, list)
end subroutine push_unique 
logical function is_lib_scope(scope)
integer, intent(in) :: scope
is_lib_scope = (scope == FPM_SCOPE_LIB .or. scope == FPM_SCOPE_DEP)
end function is_lib_scope 
function sanitize_name(str) result(out)
character(len=*), intent(in) :: str
character(:), allocatable :: out
integer :: i
out = str
do i = 1, len(out)
if (out(i:i) == "-" .or. out(i:i) == "." .or. out(i:i) == "/") out(i:i)
= "_"
end do
end function sanitize_name 
function to_cmake_path(path) result(out)
character(len=*), intent(in) :: path
character(:), allocatable :: out
integer :: i
out = path
do i = 1, len(out)
if (out(i:i) == "") out(i:i) = "/"
end do
end function to_cmake_path 
function get_extension(path) result(ext)
character(len=*), intent(in) :: path
character(:), allocatable :: ext
integer :: dot_pos
dot_pos = index(path, ".", back=.true.)
if (dot_pos > 0) then
ext = to_lower(path(dot_pos:))
else
ext = ""
end if
end function get_extension 

function get_stem(path) result(stem)
character(len=*), intent(in) :: path
character(:), allocatable :: stem
integer :: slash_pos, dot_pos
slash_pos = max(index(path, "/", back=.true.), index(path, "", back=.true.))
dot_pos = index(path, ".", back=.true.)
if (dot_pos <= slash_pos + 1) dot_pos = len(path) + 1
stem = path(slash_pos + 1 : dot_pos - 1)
end function get_stem 
function to_lower(str) result(out)
character(len=*), intent(in) :: str
character(len=len(str)) :: out
integer :: i, c
out = str
do i = 1, len(str)
c = iachar(str(i:i))
if (c >= iachar('A') .and. c <= iachar('Z')) out(i:i) = achar(c + 32)
end do
end function to_lower 
end module fpm_cmake_writer 
