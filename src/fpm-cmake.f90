module fpm_cmake
  implicit none
  private

  public :: say_hello
contains
  subroutine say_hello
    print *, "Hello, fpm-cmake!"
  end subroutine say_hello
end module fpm_cmake
