program fpm_cmake_cli
   use fpm, only: build_model
   use fpm_model, only: fpm_model_t
   use fpm_command_line, only: fpm_build_settings
   use fpm_manifest, only: get_package_data, package_config_t
   use fpm_error, only: error_t
   use fpm_strings, only: string_t, split, lower
   use fpm_cmake_writer, only: write_cmake_lists
   use M_CLI2, only: set_args, sget, lget
   implicit none

   type(package_config_t)        :: package
   type(fpm_model_t)             :: model
   type(fpm_build_settings)      :: settings
   type(error_t), allocatable    :: error
   character(len=:), allocatable :: out_file, compiler, profile, features, root_fypp_flags
   character(len=256)            :: env_val
   character(len=:), allocatable :: feat_list(:)
   integer                       :: i, j, env_len
   logical                       :: ran_fypp_scan

   call set_args( &
      '--output:o "CMakeLists.txt" --compiler:C " " --c-compiler " " --cxx-compiler " " ' // &
      '--profile:p "debug" --features " " --flag " " --cflag " " --cxxflag " " --ldflag " " --verbose:v F', &
      help_text=[character(len=80) :: &
      'NAME', &
      '   fpm-cmake(1) - generate a CMakeLists.txt from an fpm project', &
      '', &
      'SYNOPSIS', &
      '   fpm cmake [OPTIONS]', &
      '', &
      'DESCRIPTION', &
      '   Reads fpm.toml in the current directory, resolves all fpm', &
      '   dependencies, mixed Fortran/C/C++ sources, and fypp preprocessing', &
      '   rules, and writes a standalone CMakeLists.txt.', &
      '', &
      'OPTIONS', &
      '   -o, --output FILE       Output CMake file path (default: CMakeLists.txt)', &
      '   -C, --compiler NAME     Fortran compiler name (default: $FPM_FC, $FC, or gfortran)', &
      '       --c-compiler NAME   C compiler name (default: $FPM_CC or $CC)', &
      '       --cxx-compiler NAME C++ compiler name (default: $FPM_CXX or $CXX)', &
      '   -p, --profile NAME      Build profile: debug or release (default: debug)', &
      '       --features LIST     Comma-separated list of fpm features to activate', &
      '       --flag FLAGS        Extra Fortran compiler flags', &
      '       --cflag FLAGS       Extra C compiler flags', &
      '       --cxxflag FLAGS     Extra C++ compiler flags', &
      '       --ldflag FLAGS      Extra linker flags', &
      '   -v, --verbose           Print verbose diagnostic output', &
      '       --help              Display this help text and exit', &
      '       --version           Display version information and exit', &
      '' &
      ], &
      version_text=[character(len=80) :: &
      'PROGRAM:     fpm-cmake', &
      'VERSION:     0.1.0', &
      'DESCRIPTION: CMakeLists.txt generator plugin for fpm', &
      '' &
      ])

   out_file = trim(sget('output'))
   compiler = trim(sget('compiler'))
   profile  = trim(sget('profile'))
   features = trim(sget('features'))

   if (len_trim(compiler) == 0) then
      call get_environment_variable("FPM_FC", env_val, length=env_len)
      if (env_len == 0) call get_environment_variable("FC", env_val, length=env_len)
      if (env_len > 0) then
         compiler = trim(env_val)
      else
         compiler = "gfortran"
      end if
   end if

   settings%working_dir    = "."
   settings%path_to_config = ""
   settings%build_dir      = "build"
   settings%compiler       = compiler
   settings%c_compiler     = trim(sget('c-compiler'))
   settings%cxx_compiler   = trim(sget('cxx-compiler'))
   settings%archiver       = ""
   settings%profile        = profile
   settings%flag           = trim(sget('flag'))
   settings%cflag          = trim(sget('cflag'))
   settings%cxxflag        = trim(sget('cxxflag'))
   settings%ldflag         = trim(sget('ldflag'))
   settings%build_tests    = .true.
   settings%verbose        = lget('verbose')
   settings%list           = .false.
   settings%show_model     = .false.
   settings%prune          = .false.

   if (len_trim(features) > 0) then
      call split(features, feat_list, delimiters=',')
      allocate(settings%features(size(feat_list)))
      do i = 1, size(feat_list)
         settings%features(i)%s = trim(adjustl(feat_list(i)))
      end do
   end if

   call get_package_data(package, "fpm.toml", error, apply_defaults=.true.)
   if (allocated(error)) error stop error%message

   ! Collect root package fypp macros and pre-generate stub module files for scanning
   ran_fypp_scan = .false.
   root_fypp_flags = ""
   if (allocated(package%preprocess)) then
      do i = 1, size(package%preprocess)
         if (package%preprocess(i)%is_fypp()) then
            if (allocated(package%preprocess(i)%macros)) then
               do j = 1, size(package%preprocess(i)%macros)
                  root_fypp_flags = root_fypp_flags // " -D" // trim(package%preprocess(i)%macros(j)%s)
               end do
            end if
            if (.not. ran_fypp_scan) then
               call pre_run_fypp_for_scan(package)
               ran_fypp_scan = .true.
            end if
         end if
      end do
   end if

   call build_model(model, settings, package, error)
   if (allocated(error)) then
      if (ran_fypp_scan) call cleanup_fypp_scan()
      error stop error%message
   end if

   ! Ensure release flags (-O3) are present when --profile release is requested
   if (trim(profile) == "release" .and. index(model%fortran_compile_flags, "-O3") == 0) then
      model%fortran_compile_flags = trim(model%fortran_compile_flags) // " -O3 -funroll-loops"
   end if

   call write_cmake_lists(model, out_file, root_fypp_flags)

   if (ran_fypp_scan) call cleanup_fypp_scan()
   print '(a)', "Generated " // out_file // " for package: " // model%package_name

contains

   subroutine pre_run_fypp_for_scan(pkg)
      use fpm_filesystem, only: list_files, delete_file
      type(package_config_t), intent(in) :: pkg
      type(string_t), allocatable        :: files(:)
      character(len=512)                 :: line, word1, word2
      character(len=:), allocatable      :: fname, outname, ext
      integer                            :: k, src_u, out_u, ios, p, stat
      logical                            :: wrote_module

      call list_files("src", files, recurse=.true.)
      if (.not. allocated(files)) return

      do k = 1, size(files)
         fname = trim(files(k)%s)
         p = index(fname, ".", back=.true.)
         if (p <= 1) cycle
         ext = lower(fname(p:))
         if (ext /= ".fypp" .and. ext /= ".fpp") cycle

         outname = fname(1:p-1) // ".fypp_scan.f90"
         open(newunit=src_u, file=fname, status="old", action="read", iostat=ios)
         if (ios /= 0) cycle
         open(newunit=out_u, file=outname, status="replace", action="write", iostat=ios)
         if (ios /= 0) then
            close(src_u)
            cycle
         end if

         wrote_module = .false.
         do
            read(src_u, '(a)', iostat=ios) line
            if (ios /= 0) exit
            line = adjustl(line)
            if (len_trim(line) < 8) cycle
            read(line, *, iostat=stat) word1, word2
            if (stat == 0) then
               if (lower(trim(word1)) == "module" .and. &
                   lower(trim(word2)) /= "procedure") then
                  write(out_u, '(a)') "module " // trim(word2)
                  write(out_u, '(a)') "end module " // trim(word2)
                  wrote_module = .true.
               end if
            end if
         end do

         close(src_u)
         close(out_u)
         if (.not. wrote_module) call delete_file(outname)
      end do
   end subroutine pre_run_fypp_for_scan

   subroutine cleanup_fypp_scan()
      use fpm_filesystem, only: list_files, delete_file
      type(string_t), allocatable   :: files(:)
      character(len=:), allocatable :: fname
      integer                       :: k, n

      call list_files("src", files, recurse=.true.)
      if (.not. allocated(files)) return
      do k = 1, size(files)
         fname = trim(files(k)%s)
         n = len(fname)
         if (n >= 14) then
            if (fname(n-13:n) == ".fypp_scan.f90") call delete_file(fname)
         end if
      end do
   end subroutine cleanup_fypp_scan

end program fpm_cmake_cli
