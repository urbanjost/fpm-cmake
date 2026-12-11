submodule (parent_mod) child_submod
   implicit none
contains
   module procedure square_val
      square_val = x * x
   end procedure square_val
end submodule child_submod
