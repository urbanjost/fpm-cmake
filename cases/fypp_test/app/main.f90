program main
   use calc, only: compute
   character(len=*),parameter :: all='(*(g0,1x))'
   print all, "compute(4) =", compute(4)
end program main
