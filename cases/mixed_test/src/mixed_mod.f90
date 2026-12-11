    module mixed_mod
        use iso_c_binding, only: c_int
        implicit none
        interface
            integer(c_int) function add_nums(a, b) bind(c, name="add_nums")
                import :: c_int
                integer(c_int), value :: a, b
            end function add_nums
        end interface
    end module mixed_mod
