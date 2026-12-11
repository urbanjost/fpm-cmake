module parent_mod
   implicit none
   interface
      module integer function square_val(x)
      integer, intent(in) :: x
   end function square_val
end interface
end module parent_mod
