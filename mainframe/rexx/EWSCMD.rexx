/* REXX ************************************************************/
/* EWSCMD - OPTION 6: TSO / USS / CONSOLE COMMAND SHELL            */
/*******************************************************************/
address ISPEXEC
"CONTROL ERRORS RETURN"
ecmdin   = ""
elastcmd = "NONE"
echan    = "-"
erc      = "-"
elines   = "0"

do forever
  "DISPLAY PANEL(EWSCMD)"
  if rc >= 8 then leave
  cmd = strip(ecmdin)
  if cmd = "" then cmd = strip(zcmd)
  if cmd = "" then iterate
  elastcmd = left(cmd, 52)
  ecmdin = ""
  zcmd = ""
  call run_cmd cmd
end
exit 0

run_cmd:
  parse arg cmd
  up = translate(cmd)
  drop out. err.
  out.0 = 0; err.0 = 0
  select
    when left(up, 4) = "TSO " then do
      echan = "TSO"
      tcmd = strip(substr(cmd, 5))
      x = outtrap('out.')
      address TSO tcmd
      erc = rc
      x = outtrap('OFF')
    end
    when left(cmd, 1) = "/" then do
      echan = "CONSOLE"
      ccmd = strip(substr(cmd, 2))
      env = "export PATH=/usr/lpp/IBM/zoautil/bin:/z/bin:/bin:$PATH;"
      env = env "export LIBPATH=/usr/lpp/IBM/zoautil/lib:$LIBPATH;"
      erc = bpxwunix(env 'opercmd "'ccmd'"', , out., err.)
    end
    otherwise do
      echan = "USS"
      env = "export PATH=/usr/lpp/IBM/zoautil/bin:/z/bin:/bin:$PATH;"
      env = env "export LIBPATH=/usr/lpp/IBM/zoautil/lib:$LIBPATH;"
      env = env "export _BPXK_AUTOCVT=ON;"
      erc = bpxwunix(env cmd, , out., err.)
    end
  end
  tot = out.0 + err.0
  elines = tot
  dd = "EWSOUT"random(10, 99)
  address TSO "ALLOC FI("dd") NEW DELETE SPACE(5,5) TRACKS",
    "DSORG(PS) RECFM(V B) LRECL(255) BLKSIZE(0) UNIT(SYSALLDA)"
  if rc = 0 then do
    k = 0
    k = k + 1; buf.k = "COMMAND: "cmd"   ("echan" RC="erc")"
    k = k + 1; buf.k = copies("-", 72)
    do i = 1 to out.0
      k = k + 1; buf.k = out.i
    end
    if err.0 > 0 then do
      k = k + 1; buf.k = "--- STDERR ---"
      do i = 1 to err.0
        k = k + 1; buf.k = err.i
      end
    end
    address TSO "EXECIO "k" DISKW "dd" (STEM buf. FINIS"
    "LMINIT DATAID(DID) DDNAME("dd")"
    if rc = 0 then do
      "BROWSE DATAID("DID")"
      "LMFREE DATAID("DID")"
    end
    address TSO "FREE FI("dd")"
  end
  "SETMSG MSG(EWS030)"
  return
