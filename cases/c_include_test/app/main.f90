    program main
        use iso_c_binding, only: c_int
        implicit none
	character(len=*),parameter :: all='(*(g0,1x))'
        interface
            integer(c_int) function triple_plus_scale(x) bind(c, name="triple_plus_scale")
                import :: c_int
                integer(c_int), value :: x
            end function triple_plus_scale
        end interface
        print all, "res =", triple_plus_scale(5)
    end program main
