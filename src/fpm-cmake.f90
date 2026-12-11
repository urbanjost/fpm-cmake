module fpm_cmake
   use fpm_model, only: fpm_model_t, package_t, srcfile_t, &
      FPM_SCOPE_LIB, FPM_SCOPE_DEP, FPM_SCOPE_APP, &
      FPM_SCOPE_TEST, FPM_SCOPE_EXAMPLE
   use fpm_targets, only: build_target_t, build_target_ptr, targets_from_sources, &
      FPM_TARGET_EXECUTABLE
   use fpm_filesystem, only: list_files
   use fpm_strings, only: string_t
   use fpm_error, only: error_t
   implicit none
   private
   public :: write_cmake_lists

contains

   subroutine write_cmake_lists(model, filename, root_fypp_flags)
      type(fpm_model_t), intent(inout), target :: model
      character(len=*), intent(in)             :: filename
      character(len=*), intent(in), optional   :: root_fypp_flags

      type(build_target_ptr), allocatable      :: targets(:)
      type(error_t), allocatable               :: error
      character(:), allocatable                :: built_libs(:), extra_fypp
      integer                                  :: unit, i
      logical                                  :: has_c, has_cxx, has_fypp, created

      extra_fypp = ""
      if (present(root_fypp_flags)) extra_fypp = trim(adjustl(root_fypp_flags))

      call targets_from_sources(targets, model, prune=.false., error=error)
      if (allocated(error)) error stop error%message

      call scan_features(model, has_c, has_cxx, has_fypp)

      open(newunit=unit, file=filename, status="replace", action="write")

      ! --- 1. Project Header ---
      write(unit, '(a)') "cmake_minimum_required(VERSION 3.18)"
      write(unit, '(a)', advance="no") "project(" // sanitize_name(model%package_name) // "_proj LANGUAGES Fortran"
      if (has_c)   write(unit, '(a)', advance="no") " C"
      if (has_cxx) write(unit, '(a)', advance="no") " CXX"
      write(unit, '(a)') ")"
      write(unit, '(a)') "include(GNUInstallDirs)"
      write(unit, '(a)') ""

      ! --- 2. Global Compile & Link Flags from fpm (includes -fopenmp, -O3, -cpp, etc.) ---
      call write_global_flags(unit, model, has_c, has_cxx)

      ! --- 3. Fypp Helper Function (if needed anywhere in dependency tree) ---
      if (has_fypp) then
         call write_fypp_helper(unit)
      end if

      ! --- 4. Emit Library Targets for Packages That Have Library Sources ---
      allocate(character(len=128) :: built_libs(0))
      do i = 1, size(model%packages)
         if (model%packages(i)%name == model%package_name) then
            call write_package_library(unit, model, model%packages(i), targets, created, extra_fypp)
         else
            call write_package_library(unit, model, model%packages(i), targets, created, "")
         end if
         if (created) call push_unique(built_libs, model%packages(i)%name)
      end do

      ! --- 5. Emit Executables, Examples, and Tests ---
      call write_executables_and_tests(unit, targets, built_libs, has_cxx)

      close(unit)
   end subroutine write_cmake_lists

   subroutine scan_features(model, has_c, has_cxx, has_fypp)
      type(fpm_model_t), intent(in) :: model
      logical, intent(out)          :: has_c, has_cxx, has_fypp
      type(string_t), allocatable   :: disk_files(:)
      integer                       :: i, j
      character(:), allocatable     :: ext

      has_c = .false.
      has_cxx = .false.
      has_fypp = .false.

      do i = 1, size(model%packages)
         if (model%packages(i)%preprocess%is_fypp()) has_fypp = .true.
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

      if (.not. has_fypp) then
         call list_files("src", disk_files, recurse=.true.)
         if (allocated(disk_files)) then
            do j = 1, size(disk_files)
               ext = get_extension(trim(disk_files(j)%s))
               if (ext == ".fypp" .or. ext == ".fpp") then
                  has_fypp = .true.
                  exit
               end if
            end do
         end if
      end if
   end subroutine scan_features

   subroutine write_global_flags(unit, model, has_c, has_cxx)
      integer, intent(in)           :: unit
      type(fpm_model_t), intent(in) :: model
      logical, intent(in)           :: has_c, has_cxx

      if (allocated(model%fortran_compile_flags)) then
         if (len_trim(model%fortran_compile_flags) > 0) then
            write(unit, '(a)') "set(CMAKE_Fortran_FLAGS ""${CMAKE_Fortran_FLAGS} " // &
               trim(adjustl(model%fortran_compile_flags)) // """)"
         end if
      end if

      if (has_c .and. allocated(model%c_compile_flags)) then
         if (len_trim(model%c_compile_flags) > 0) then
            write(unit, '(a)') "set(CMAKE_C_FLAGS ""${CMAKE_C_FLAGS} " // &
               trim(adjustl(model%c_compile_flags)) // """)"
         end if
      end if

      if (has_cxx .and. allocated(model%cxx_compile_flags)) then
         if (len_trim(model%cxx_compile_flags) > 0) then
            write(unit, '(a)') "set(CMAKE_CXX_FLAGS ""${CMAKE_CXX_FLAGS} " // &
               trim(adjustl(model%cxx_compile_flags)) // """)"
         end if
      end if

      if (allocated(model%link_flags)) then
         if (len_trim(model%link_flags) > 0) then
            write(unit, '(a)') "set(FPM_LINK_FLAGS """ // trim(adjustl(model%link_flags)) // """)"
            write(unit, '(a)') "separate_arguments(FPM_LINK_FLAGS)"
            write(unit, '(a)') "add_link_options(${FPM_LINK_FLAGS})"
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

   subroutine write_package_library(unit, model, pkg, targets, created, extra_fypp)
      integer, intent(in)                :: unit
      type(fpm_model_t), intent(in)      :: model
      type(package_t), intent(in)        :: pkg
      type(build_target_ptr), intent(in) :: targets(:)
      logical, intent(out)               :: created
      character(len=*), intent(in)       :: extra_fypp

      type(string_t), allocatable        :: disk_files(:)
      character(:), allocatable          :: fypp_files(:)
      character(:), allocatable          :: raw_name, lib_tgt, cmake_path, ext, fypp_flags
      character(:), allocatable          :: dep_pkgs(:), ext_libs(:)
      integer                            :: j, k, n_std, n_fypp

      created = .false.
      n_std = 0
      allocate(character(len=512) :: fypp_files(0))

      if (allocated(pkg%sources)) then
         do j = 1, size(pkg%sources)
            if (is_fypp_scan_temp(pkg%sources(j)%file_name)) cycle
            if (is_lib_scope(pkg%sources(j)%unit_scope)) then
               ext = get_extension(pkg%sources(j)%file_name)
               if (ext == ".fypp" .or. ext == ".fpp") then
                  if (has_fortran_program_unit(pkg%sources(j)%file_name)) then
                     call push_unique_str(fypp_files, pkg%sources(j)%file_name)
                  end if
               else
                  n_std = n_std + 1
               end if
            end if
         end do
      end if

      ! Discover any compilable .fypp/.fpp files in root src/ even if fpm ignored [preprocess.fypp]
      if (pkg%name == model%package_name .and. size(fypp_files) == 0) then
         call list_files("src", disk_files, recurse=.true.)
         if (allocated(disk_files)) then
            do j = 1, size(disk_files)
               ext = get_extension(trim(disk_files(j)%s))
               if (ext == ".fypp" .or. ext == ".fpp") then
                  if (has_fortran_program_unit(trim(disk_files(j)%s))) then
                     call push_unique_str(fypp_files, trim(disk_files(j)%s))
                  end if
               end if
            end do
         end if
      end if

      n_fypp = size(fypp_files)
      if (n_std + n_fypp == 0) return

      created  = .true.
      raw_name = sanitize_name(pkg%name)
      lib_tgt  = lib_target_name(pkg%name)
      write(unit, '(a)') "# Package: " // pkg%name

      ! --- Preprocess .fypp files with package-specific macros ---
      if (n_fypp > 0) then
         fypp_flags = collect_fypp_flags(pkg)
         if (len_trim(extra_fypp) > 0) then
            fypp_flags = trim(adjustl(fypp_flags // " " // trim(extra_fypp)))
         end if
         write(unit, '(a)') "fpm_preprocess_fypp(FYPP_OUT_" // raw_name // " """ // raw_name // """ """ // fypp_flags // """"
         do j = 1, n_fypp
            cmake_path = to_cmake_path(trim(fypp_files(j)))
            write(unit, '(a)') "  ""${CMAKE_CURRENT_SOURCE_DIR}/" // cmake_path // """"
         end do
         write(unit, '(a)') ")"
      end if

      ! --- Static Library Target ---
      write(unit, '(a)') "add_library(" // lib_tgt // " STATIC"
      if (allocated(pkg%sources)) then
         do j = 1, size(pkg%sources)
            if (is_fypp_scan_temp(pkg%sources(j)%file_name)) cycle
            if (is_lib_scope(pkg%sources(j)%unit_scope)) then
               ext = get_extension(pkg%sources(j)%file_name)
               if (ext /= ".fypp" .and. ext /= ".fpp") then
                  cmake_path = to_cmake_path(pkg%sources(j)%file_name)
                  write(unit, '(a)') "  ""${CMAKE_CURRENT_SOURCE_DIR}/" // cmake_path // """"
               end if
            end if
         end do
      end if
      if (n_fypp > 0) then
         write(unit, '(a)') "  ${FYPP_OUT_" // raw_name // "}"
      end if
      write(unit, '(a)') ")"

      ! --- Isolated Module Directory, Output Archive Name, & Include Paths ---
      write(unit, '(a)') "set_target_properties(" // lib_tgt // " PROPERTIES"
      write(unit, '(a)') "  OUTPUT_NAME """ // raw_name // """"
      write(unit, '(a)') "  Fortran_MODULE_DIRECTORY ""${CMAKE_BINARY_DIR}/mod/" // raw_name // """"
      write(unit, '(a)') ")"
      write(unit, '(a)') "target_include_directories(" // lib_tgt // " PUBLIC"
      write(unit, '(a)') "  ""${CMAKE_BINARY_DIR}/mod/" // raw_name // """"
      if (allocated(model%include_dirs)) then
         do k = 1, size(model%include_dirs)
            cmake_path = to_cmake_path(model%include_dirs(k)%s)
            write(unit, '(a)') "  ""${CMAKE_CURRENT_SOURCE_DIR}/" // cmake_path // """"
         end do
      end if
      write(unit, '(a)') ")"

      ! --- Exact Direct Library Dependencies (excluding test/example dev-deps) ---
      call get_package_direct_deps(pkg%name, model, targets, dep_pkgs, ext_libs)
      do j = 1, size(dep_pkgs)
         write(unit, '(a)') "target_link_libraries(" // lib_tgt // " PUBLIC " // &
            lib_target_name(trim(dep_pkgs(j))) // ")"
      end do

      ! --- Native External Libraries for this Package ---
      do j = 1, size(ext_libs)
         write(unit, '(a)') "target_link_libraries(" // lib_tgt // " PUBLIC " // &
            trim(ext_libs(j)) // ")"
      end do
      
      ! --- Install Rules for Library & Fortran Module Files ---
      write(unit, '(a)') "install(TARGETS " // lib_tgt // " ARCHIVE DESTINATION ${CMAKE_INSTALL_LIBDIR})"
      write(unit, '(a)') "install(DIRECTORY ""${CMAKE_BINARY_DIR}/mod/" // raw_name // "/"" " // &
         "DESTINATION ${CMAKE_INSTALL_INCLUDEDIR})"
      write(unit, '(a)') ""
   end subroutine write_package_library

   subroutine write_executables_and_tests(unit, targets, built_libs, has_cxx)
      integer, intent(in)                :: unit
      type(build_target_ptr), intent(in) :: targets(:)
      character(len=*), intent(in)       :: built_libs(:)
      logical, intent(in)                :: has_cxx

      integer                            :: i, j
      character(:), allocatable          :: exe_name, cmake_path
      character(:), allocatable          :: dep_pkgs(:), ext_libs(:), exe_srcs(:)
      logical                            :: has_tests, is_test, is_app

      has_tests = .false.

      do i = 1, size(targets)
         if (.not. associated(targets(i)%ptr)) cycle
         if (targets(i)%ptr%target_type /= FPM_TARGET_EXECUTABLE) cycle

         exe_name = sanitize_name(get_stem(targets(i)%ptr%output_name))
         call collect_exe_sources(targets(i)%ptr, exe_srcs, is_test, is_app)

         if (size(exe_srcs) == 0) cycle

         write(unit, '(a)') "add_executable(" // exe_name
         do j = 1, size(exe_srcs)
            cmake_path = to_cmake_path(trim(exe_srcs(j)))
            write(unit, '(a)') "  ""${CMAKE_CURRENT_SOURCE_DIR}/" // cmake_path // """"
         end do
         write(unit, '(a)') ")"

         if (has_cxx) then
            write(unit, '(a)') "set_property(TARGET " // exe_name // " PROPERTY LINKER_LANGUAGE Fortran)"
         end if

         ! Link only fpm libraries that actually exist in built_libs
         call get_target_direct_deps(targets(i)%ptr, dep_pkgs, ext_libs)
         if (in_list(built_libs, targets(i)%ptr%package_name)) then
            call push_unique(dep_pkgs, targets(i)%ptr%package_name)
         end if
         do j = 1, size(dep_pkgs)
            if (in_list(built_libs, dep_pkgs(j))) then
               write(unit, '(a)') "target_link_libraries(" // exe_name // " PRIVATE " // &
                  lib_target_name(trim(dep_pkgs(j))) // ")"
            end if
         end do
         do j = 1, size(ext_libs)
            write(unit, '(a)') "target_link_libraries(" // exe_name // " PRIVATE " // trim(ext_libs(j)) // ")"
         end do

         ! Install app executables into bin/ (skip tests and examples)
         if (is_app) then
            write(unit, '(a)') "install(TARGETS " // exe_name // " RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})"
         end if

         ! Register tests with CTest
         if (is_test) then
            if (.not. has_tests) then
               write(unit, '(a)') "enable_testing()"
               has_tests = .true.
            end if
            write(unit, '(a)') "add_test(NAME " // exe_name // " COMMAND " // exe_name // ")"
         end if

         write(unit, '(a)') ""
      end do
   end subroutine write_executables_and_tests

!> Check if a .fypp/.fpp file defines a Fortran program unit (vs macro- only include header)
   logical function has_fortran_program_unit(fname)
      character(len=*), intent(in) :: fname
      character(len=512)           :: line, word1, word2
      integer                      :: u, ios, stat
      has_fortran_program_unit = .false.
      open(newunit=u, file=trim(fname), status="old", action="read", iostat=ios)
      if (ios /= 0) return
      do
         read(u, '(a)', iostat=ios) line
         if (ios /= 0) exit
         line = adjustl(line)
         if (len_trim(line) == 0 .or. line(1:1) == "!" .or. line(1:1) == "#") cycle
         read(line, *, iostat=stat) word1, word2
         if (stat == 0) then
            select case (to_lower(trim(word1)))
             case ("module", "submodule", "program", "subroutine", "function")
               if (to_lower(trim(word2)) /= "procedure") then
                  has_fortran_program_unit = .true.
                  exit
               end if
            end select
         end if
      end do
      close(u)
   end function has_fortran_program_unit

   subroutine collect_exe_sources(tgt, exe_srcs, is_test, is_app)
      type(build_target_t), intent(in)       :: tgt
      character(:), allocatable, intent(out) :: exe_srcs(:)
      logical, intent(out)                   :: is_test, is_app
      integer                                :: j, sc

      allocate(character(len=512) :: exe_srcs(0))
      is_test = .false.
      is_app  = .false.

      if (allocated(tgt%source)) then
         call push_unique_str(exe_srcs, tgt%source%file_name)
         if (tgt%source%unit_scope == FPM_SCOPE_TEST) is_test = .true.
         if (tgt%source%unit_scope == FPM_SCOPE_APP)  is_app  = .true.
      end if

      if (allocated(tgt%dependencies)) then
         do j = 1, size(tgt%dependencies)
            if (.not. associated(tgt%dependencies(j)%ptr)) cycle
            if (.not. allocated(tgt%dependencies(j)%ptr%source)) cycle
            sc = tgt%dependencies(j)%ptr%source%unit_scope
            if (sc == FPM_SCOPE_APP .or. sc == FPM_SCOPE_TEST .or. sc == FPM_SCOPE_EXAMPLE) then
               call push_unique_str(exe_srcs, tgt%dependencies(j)%ptr%source%file_name)
               if (sc == FPM_SCOPE_TEST) is_test = .true.
               if (sc == FPM_SCOPE_APP)  is_app  = .true.
            end if
         end do
      end if
   end subroutine collect_exe_sources

   function collect_fypp_flags(pkg) result(flags)
      type(package_t), intent(in) :: pkg
      character(:), allocatable   :: flags
      integer                     :: j
      flags = ""
      if (allocated(pkg%preprocess%macros)) then
         do j = 1, size(pkg%preprocess%macros)
            flags = flags // " -D" // trim(pkg%preprocess%macros(j)%s)
         end do
      end if
      flags = trim(adjustl(flags))
   end function collect_fypp_flags

   subroutine get_package_direct_deps(pkg_name, model, targets, dep_pkgs, ext_libs)
      character(len=*), intent(in)           :: pkg_name
      type(fpm_model_t), intent(in)          :: model
      type(build_target_ptr), intent(in)     :: targets(:)
      character(:), allocatable, intent(out) :: dep_pkgs(:), ext_libs(:)
      integer                                :: i, j
      character(:), allocatable              :: dname
      allocate(character(len=128) :: dep_pkgs(0))
      allocate(character(len=128) :: ext_libs(0))
      do i = 1, size(targets)
         if (.not. associated(targets(i)%ptr)) cycle
         if (targets(i)%ptr%target_type == FPM_TARGET_EXECUTABLE) cycle
         if (targets(i)%ptr%package_name /= pkg_name) cycle
         if (allocated(targets(i)%ptr%source)) then
            if (.not. is_lib_scope(targets(i)%ptr%source%unit_scope)) cycle
         end if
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

   subroutine get_target_direct_deps(tgt, dep_pkgs, ext_libs)
      type(build_target_t), intent(in)       :: tgt
      character(:), allocatable, intent(out) :: dep_pkgs(:), ext_libs(:)
      integer                                :: j
      character(:), allocatable              :: dname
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

   logical function is_fypp_scan_temp(fname)
      character(len=*), intent(in) :: fname
      integer                      :: n
      n = len_trim(fname)
      is_fypp_scan_temp = .false.
      if (n >= 14) then
         if (fname(n-13:n) == ".fypp_scan.f90") is_fypp_scan_temp = .true.
      end if
   end function is_fypp_scan_temp

   logical function in_list(list, item)
      character(len=*), intent(in) :: list(:), item
      integer                      :: i
      in_list = .false.
      do i = 1, size(list)
         if (trim(list(i)) == trim(item)) then
            in_list = .true.
            return
         end if
      end do
   end function in_list

   subroutine push_unique(list, item)
      character(:), allocatable, intent(inout) :: list(:)
      character(len=*), intent(in)             :: item
      character(:), allocatable                :: tmp(:)
      integer                                  :: i, n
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

   subroutine push_unique_str(list, item)
      character(:), allocatable, intent(inout) :: list(:)
      character(len=*), intent(in)             :: item
      character(:), allocatable                :: tmp(:)
      integer                                  :: i, n
      if (len_trim(item) == 0) return
      n = size(list)
      do i = 1, n
         if (trim(list(i)) == trim(item)) return
      end do
      allocate(character(len=512) :: tmp(n + 1))
      if (n > 0) tmp(1:n) = list(1:n)
      tmp(n + 1) = trim(item)
      call move_alloc(tmp, list)
   end subroutine push_unique_str

   logical function is_lib_scope(scope)
      integer, intent(in) :: scope
      is_lib_scope = (scope == FPM_SCOPE_LIB .or. scope == FPM_SCOPE_DEP)
   end function is_lib_scope

   function lib_target_name(pkg_name) result(out)
      character(len=*), intent(in) :: pkg_name
      character(:), allocatable    :: out
      out = sanitize_name(pkg_name) // "_lib"
   end function lib_target_name

   function sanitize_name(str) result(out)
      character(len=*), intent(in) :: str
      character(:), allocatable    :: out
      integer                      :: i
      out = trim(str)
      do i = 1, len(out)
         if (out(i:i) == "-" .or. out(i:i) == "." .or. out(i:i) == "/") out(i:i) = "_"
      end do
   end function sanitize_name

   function to_cmake_path(path) result(out)
      character(len=*), intent(in) :: path
      character(:), allocatable    :: out
      integer                      :: i
      out = trim(path)
      do i = 1, len(out)
         if (out(i:i) == achar(92)) out(i:i) = "/"
      end do
      do while (len(out) > 2 .and. out(1:2) == "./")
         out = out(3:)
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
      character(:), allocatable    :: stem
      integer                      :: slash_pos, dot_pos
      slash_pos = max(index(path, "/", back=.true.), index(path, achar(92), back=.true.))
      dot_pos = index(path, ".", back=.true.)
      if (dot_pos <= slash_pos + 1) dot_pos = len(path) + 1
      stem = path(slash_pos + 1 : dot_pos - 1)
   end function get_stem

   function to_lower(str) result(out)
      character(len=*), intent(in) :: str
      character(len=len(str))      :: out
      integer                      :: i, c
      out = str
      do i = 1, len(str)
         c = iachar(str(i:i))
         if (c >= iachar('A') .and. c <= iachar('Z')) out(i:i) = achar(c + 32)
      end do
   end function to_lower

end module fpm_cmake
