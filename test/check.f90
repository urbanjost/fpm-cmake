program check
   implicit none
   integer :: exitstat, cmdstat
   character(len=256) :: cmdmsg
   if(cmd('SKIP_SLOW=1 bash scripts/cases.sh'))then
      write(*,*)'OK'
   else
      stop 4
   endif
contains
   elemental impure function cmd(command)
      ! a functional interface for calling system commands
      use, intrinsic :: iso_fortran_env, only : &
      & stderr=>ERROR_UNIT, stdout=>OUTPUT_UNIT
      character(len=*),intent(in) :: command
      logical                     :: cmd
      logical                     :: wait
      integer                     :: exitstat
      integer                     :: cmdstat
      character(len=256)          :: cmdmsg
      wait=.false.
      exitstat=0
      cmdstat=0
      call execute_command_line(command=command,wait=wait, &
      & exitstat=exitstat,cmdstat=cmdstat,cmdmsg=cmdmsg)
      if(cmdstat.ne.0)then
         flush(stdout)
         write(stderr,'(a)')trim(cmdmsg)
         flush(stderr)
      endif
      if(exitstat.ne.0)then
         flush(stdout)
         write(stderr,'(*(g0))')'exitstat=',exitstat,':',trim(command)
         flush(stderr)
      endif
      cmd=merge(.true.,.false.,exitstat==0)
   end function cmd

end program check
