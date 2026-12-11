module testit
  implicit none
  private

  public :: say_hello
contains
  subroutine say_hello
    print *, "Hello, testit!"
  end subroutine say_hello
end module testit
