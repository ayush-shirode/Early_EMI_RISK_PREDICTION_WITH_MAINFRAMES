/* REXX ************************************************************/
/* EWSPIPE - OPTION 4: BATCH PIPELINE AND FILE TAILORING         */
/*******************************************************************/
address ISPEXEC
"CONTROL ERRORS RETURN"
"VGET (EWSHLQ EWSASOF EWSMODE EWSJCLS EWSLAST) PROFILE"
if ewshlq  = "" then ewshlq  = userid()".EWS"
if ewsasof = "" then ewsasof = "20260930"
if ewsmode = "" then ewsmode = "SCORE"
if ewsjcls = "" then ewsjcls = "7"

call isfcalls 'ON'
call load_recent
do forever
  "TBDISPL PIPETBL PANEL(EWSPIPE)"
  if rc >= 8 then leave
  parse upper var zcmd cmd .
  select
    when cmd = "1" | cmd = "COMPILE" then call sub_skel "EWSCOMP"
    when cmd = "2" | cmd = "BATCH"   then call run_batch
    when cmd = "3" | cmd = "TRAIN"   then "SELECT CMD(%EWSSIM TRAIN)"
    when cmd = "4" | cmd = "REPORT"  then call sub_skel "EWSRPTJ"
    when cmd = "5" | cmd = "DAY"     then "SELECT CMD(%EWSRUN 1)"
    otherwise nop
  end
  do while ztdsels > 0
    if zsel = "S" then "SELECT CMD(%EWSJQUE)"
    if ztdsels > 1 then "TBDISPL PIPETBL"
    else ztdsels = 0
  end
  call load_recent
  zcmd = ""
end
"TBEND PIPETBL"
call isfcalls 'OFF'
exit 0

load_recent:
  sdate = "NONE"
  if sysdsn("'"ewshlq".SIMCLOCK'") = "OK" then do
    address TSO "ALLOC FI(EWSCLKD) DA('"ewshlq".SIMCLOCK') SHR REUSE"
    address TSO "EXECIO 1 DISKR EWSCLKD (STEM ck. FINIS"
    address TSO "FREE FI(EWSCLKD)"
    if ck.0 > 0 then sdate = left(ck.1, 8)
  end
  "TBEND PIPETBL"
  "TBCREATE PIPETBL NAMES(PJOB PJID PSTAT PRC PINFO) NOWRITE"
  isfprefix = "EWS*"
  isfowner  = userid()
  address SDSF "ISFEXEC ST"
  if rc = 0 then do
    do i = 1 to min(jname.0, 25)
      pjob  = left(jname.i, 8)
      pjid  = left(jobid.i, 8)
      pstat = left(queue.i, 9)
      prc   = left(retcode.i, 12)
      pinfo = left(phase.i, 31)
      "TBADD PIPETBL"
    end
  end
  "TBTOP PIPETBL"
  return

run_batch:
  pactname = "EWSBATCH (DFSORT + COBOL + VSAM + REXX)"
  pasof = ewsasof
  pmode = ewsmode
  pcls  = ewsjcls
  "ADDPOP ROW(5) COLUMN(10)"
  "DISPLAY PANEL(EWSPIPEP)"
  drc = rc
  "REMPOP"
  if drc <> 0 then do
    "SETMSG MSG(EWS022)"
    return
  end
  ewsasof = pasof
  ewsmode = pmode
  ewsjcls = pcls
  "VPUT (EWSASOF EWSMODE EWSJCLS) PROFILE"
  call sub_skel "EWSBATCH"
  return

sub_skel:
  parse arg skel
  /* SKELETONS WRITE &SYSUID..EWS...: FILE TAILORING REPLACES      */
  /* &SYSUID WITH THIS VARIABLE (NOT DEFINED BY ISPF ITSELF)       */
  sysuid = userid()
  pcls  = ewsjcls
  pasof = ewsasof
  pmode = ewsmode
  "FTOPEN TEMP"
  if rc <> 0 then return
  "FTINCL "skel
  "FTCLOSE"
  "VGET (ZTEMPF) SHARED"
  x = outtrap('sub.')
  address TSO "SUBMIT '"ztempf"'"
  src = rc
  x = outtrap('OFF')
  ewsmsg = ""
  do i = 1 to sub.0
    if pos("SUBMITTED", sub.i) > 0 then ewsmsg = strip(sub.i)
  end
  ewsjnam = skel
  ewslast = skel "ASOF" ewsasof
  "VPUT (EWSLAST) PROFILE"
  call log_evt "RUN", "I", "EWS200I", skel "SUBMIT RC="src ewsmsg
  "SETMSG MSG(EWS020)"
  return

log_evt: procedure expose ewshlq
  parse arg chn, lvl, mid, msg
  ds = "'"ewshlq".OPLOG'"
  if sysdsn(ds) <> "OK" then do
    address TSO "ALLOC FI(EWSLOGD) DA("ds") NEW CATALOG",
      "SPACE(2,1) TRACKS DSORG(PS) RECFM(F B) LRECL(80) BLKSIZE(0)"
    if rc <> 0 then return
    address TSO "FREE FI(EWSLOGD)"
  end
  ts = date('S') time()
  ln = left(ts, 19)" "left(chn, 4)" "left(lvl, 1)" "left(mid, 7)
  ln = left(ln" "msg, 80)
  line.1 = ln
  address TSO "ALLOC FI(EWSLOGD) DA("ds") MOD REUSE"
  if rc = 0 then do
    address TSO "EXECIO 1 DISKW EWSLOGD (STEM line. FINIS"
    address TSO "FREE FI(EWSLOGD)"
  end
  return
