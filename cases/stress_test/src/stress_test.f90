module stress_test
   !use stdlib_string_type, only : string_type, assignment(=), operator(==), to_upper
   use stdlib_ascii, only: to_upper
   implicit none
   private
   public :: shout
contains

   function shout(msg) result(out)
      character(len=*), intent(in) :: msg
      character(len=:), allocatable :: out
      out = to_upper(msg)
   end function shout

end module stress_test
