/* REXX ************************************************************/
/* EWSJQUE - OPTION 3: SDSF JOB QUEUE & STEP/SPOOL VIEWER          */
/*   USES SDSF REXX API (ISFEXEC ST, ISFACT, ISFBROWSE).           */
/*******************************************************************/
address ISPEXEC
"CONTROL ERRORS RETURN"
jpre = "EWS*"
jown = userid()

rc = isfcalls('ON')
if rc <> 0 then do
  ewsmsg = "ISFCALLS RC="rc
  "SETMSG MSG(EWS023)"
  exit 0
end

call load_jobs
do forever
  "TBDISPL JQUETBL PANEL(EWSJQUE)"
  if rc >= 8 then leave
  parse upper var zcmd verb arg1 .
  if verb = "PRE" & arg1 <> "" then do
    jpre = arg1
    call load_jobs
    iterate
  end
  if verb = "OWNER" & arg1 <> "" then do
    jown = arg1
    call load_jobs
    iterate
  end
  do while ztdsels > 0
    select
      when zsel = "S" then call show_job
      when zsel = "P" then call purge_job
      when zsel = "J" then "SELECT PGM(ISFISP) PARM(ST "jpre")"
      otherwise nop
    end
    if ztdsels > 1 then "TBDISPL JQUETBL"
    else ztdsels = 0
  end
  if zcmd = "" & zsel = "" then call load_jobs
  zcmd = ""
end
"TBEND JQUETBL"
call isfcalls 'OFF'
exit 0

load_jobs:
  "TBEND JQUETBL"
  "TBCREATE JQUETBL NAMES(JNAME JID JOWNER JQUEUE C JRC JPHASE JTOK)",
    "NOWRITE"
  isfprefix = jpre
  isfowner  = jown
  address SDSF "ISFEXEC ST"
  if rc = 0 then do
    do i = 1 to jname.0
      jid    = left(jobid.i, 8)
      jowner = left(ownerid.i, 8)
      jqueue = left(queue.i, 9)
      c      = left(jclass.i, 1)
      jrc    = left(retcode.i, 12)
      jphase = left(phase.i, 16)
      jtok   = token.i
      jname  = left(jname.i, 8)
      "TBADD JQUETBL"
    end
  end
  "TBTOP JQUETBL"
  return

purge_job:
  confttl = "PURGE JES JOB"
  confmsg   = "Purge "strip(jname)" ("strip(jid)") from JES2?"
  "ADDPOP ROW(6) COLUMN(10)"
  "DISPLAY PANEL(EWSCONF)"
  drc = rc
  "REMPOP"
  if drc = 0 & left(confans, 1) = "Y" then do
    address SDSF "ISFACT ST TOKEN('"jtok"') PARM(NP P)"
    "SETMSG MSG(EWS021)"
    call load_jobs
  end
  else "SETMSG MSG(EWS022)"
  return

show_job:
  "TBEND STEPTBL"
  "TBCREATE STEPTBL NAMES(SSTEP SPROC SDD SREC STOK) NOWRITE"
  jflow = ""
  address SDSF "ISFACT ST TOKEN('"jtok"') PARM(NP '?')"
  if rc = 0 then do
    do k = 1 to ddname.0
      sstep = left(stepname.k, 8)
      sproc = left(procstep.k, 8)
      sdd   = left(ddname.k, 8)
      srec  = right(strip(recnt.k), 10)
      stok  = token.k
      "TBADD STEPTBL"
      if strip(ddname.k) = "JESYSMSG" then jflow = parse_rc(stok)
    end
  end
  if jflow = "" then jflow = "NO STEP RC SUMMARY"
  "TBTOP STEPTBL"
  do forever
    "TBDISPL STEPTBL PANEL(EWSJSTEP)"
    if rc >= 8 then leave
    do while ztdsels > 0
      if zsel = "B" | zsel = "S" then do
        address SDSF "ISFBROWSE ST TOKEN('"stok"')"
      end
      if ztdsels > 1 then "TBDISPL STEPTBL"
      else ztdsels = 0
    end
  end
  "TBEND STEPTBL"
  return

parse_rc: procedure
  parse arg tok
  address SDSF "ISFEXEC ST TOKEN('"tok"') (PREFIX JMSG_"
  flow = ""
  address SDSF "ISFACT ST TOKEN('"tok"') PARM(NP SA)"
  if rc <> 0 then return ""
  do d = 1 to isfline.0
    ln = isfline.d
    if pos("IEF142I", ln) > 0 then do
      parse var ln . "IEF142I" . stepn . "COND CODE" code .
      flow = flow strip(stepn)":"strip(code)
    end
  end
  return strip(left(flow, 60))
