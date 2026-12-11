/* REXX ************************************************************/
/* EWSRUN - SIMULATE N DAYS: ONE EWSDAILY JOB PER DAY              */
/*   SELECT CMD(%EWSRUN N)  (OPTION 9 RUN / DAY, OPTION 4 DAY)     */
/*   FOR EACH DAY                                                  */
/*     1  READ EWS.SIMCLOCK; THE DAY TO RUN = CLOCK + 1            */
/*     2  TAILOR SKELETON EWSDAILY (&PASOF, &PEMAIL FROM ALERTCFG) */
/*     3  SUBMIT, THEN WAIT WITH SDSF REXX (ISFEXEC ST) UNTIL THE  */
/*        JOB IS ON THE OUTPUT QUEUE (AT MOST 15 MINUTES)          */
/*     4  CC 0000 / CC 0004 = OK, ANYTHING ELSE STOPS THE RUN      */
/*     5  ONE LINE IN &EWSHLQ..OPLOG                               */
/*   A POP-UP (EWSRUNP) SHOWS THE PROGRESS WITHOUT WAITING FOR     */
/*   INPUT (CONTROL DISPLAY LOCK).                                 */
/*******************************************************************/
parse arg ndays .
if \datatype(ndays, 'W') then ndays = 1
if ndays > 7 then ndays = 7          /* SHARED SYSTEM: A WEEK AT MOST */
address ISPEXEC
"CONTROL ERRORS RETURN"
"VGET (EWSHLQ EWSJCLS) PROFILE"
if ewshlq  = "" then ewshlq  = userid()".EWS"
if ewsjcls = "" then ewsjcls = "7"
sysuid = userid()
pcls   = ewsjcls

call read_cfg
pemail   = translate(left(cfg("EMAIL", "N"), 1))
psmtpcls = cfg("SMTPCLS", "B")
psmtpwtr = cfg("SMTPWTR", "CSSMTP")

if isfcalls('ON') <> 0 then do
  ewsmsg = "ISFCALLS ON FAILED"
  "SETMSG MSG(EWS023)"
  exit 8
end
call syscalls 'ON'

rtot = ndays
sndays = ndays
sndone = 0
ewsjnam = "EWSDAILY"
ewsmsg = ""
popped = 0
do d = 1 to ndays
  clock = read_clock()
  if clock = "" then do
    "SETMSG MSG(EWS063)"
    leave
  end
  next = date('S', date('B', clock, 'S') + 1, 'B')
  pasof = next
  sdate = clock
  rnow = d; rdate = next; rjob = "EWSDAILY"; rjid = ""
  rstat = "TAILORING AND SUBMITTING"
  call show
  jobid = submit_day()
  if jobid = "" then do
    ewsmsg = "NOT SUBMITTED" ewsmsg
    "SETMSG MSG(EWS062)"
    leave
  end
  rjid = jobid
  ret = wait_job(jobid)
  call log_evt "SIM", "I", "EWS060I",,
    "DAY" next "EWSDAILY("jobid") ENDED" ret
  ewsmsg = jobid ret
  if ret = "TIMEOUT" then do
    "SETMSG MSG(EWS066)"
    leave
  end
  if ret <> "CC 0000" & ret <> "CC 0004" then do
    "SETMSG MSG(EWS062)"
    leave
  end
  sndone = d
  sdate = next
end
if popped then "REMPOP"
call isfcalls 'OFF'
if sndone = ndays then "SETMSG MSG(EWS061)"
exit 0

/*-----------------------------------------------------------------*/
show:
  if sysvar('SYSENV') <> "FORE" then do
    say "EWSRUN DAY" rnow "OF" rtot rdate rjob rjid rstat
    return
  end
  if \popped then do
    "ADDPOP ROW(6) COLUMN(8)"
    popped = (rc = 0)
  end
  "CONTROL DISPLAY LOCK"
  "DISPLAY PANEL(EWSRUNP)"
  return

read_clock:
  ds = "'"ewshlq".SIMCLOCK'"
  if sysdsn(ds) <> "OK" then return ""
  address TSO "ALLOC FI(EWSCLKD) DA("ds") SHR REUSE"
  if rc <> 0 then return ""
  address TSO "EXECIO 1 DISKR EWSCLKD (STEM ck. FINIS"
  address TSO "FREE FI(EWSCLKD)"
  if ck.0 < 1 then return ""
  return substr(ck.1, 1, 8)

submit_day:
  "FTOPEN TEMP"
  if rc <> 0 then return ""
  "FTINCL EWSDAILY"
  frc = rc
  "FTCLOSE"
  if frc <> 0 then do
    ewsmsg = "FTINCL RC="frc
    return ""
  end
  "VGET (ZTEMPF) SHARED"
  x = outtrap('sub.')
  address TSO "SUBMIT '"ztempf"'"
  x = outtrap('OFF')
  do i = 1 to sub.0
    if pos("SUBMITTED", sub.i) > 0 then do
      parse var sub.i . "(" jid ")" .
      return jid
    end
  end
  return ""

/* POLL SDSF EVERY 15 SECONDS UNTIL THE JOB IS ON THE OUTPUT QUEUE */
wait_job:
  parse arg jid
  isfprefix = "EWSDAILY"
  isfowner  = userid()
  do t = 1 to 60
    address SYSCALL "sleep 15"
    address SDSF "ISFEXEC ST"
    if rc <> 0 then iterate
    do i = 1 to jname.0
      if jobid.i <> jid then iterate
      rstat = strip(queue.i) "(" t * 15 "SECONDS )"
      if strip(queue.i) = "PRINT" & strip(retcode.i) <> "" then
        return strip(retcode.i)
    end
    call show
  end
  return "TIMEOUT"

read_cfg:
  ck.0 = 0; cl.0 = 0
  ds = "'"ewshlq".PARMLIB(ALERTCFG)'"
  if sysdsn(ds) <> "OK" then return
  address TSO "ALLOC FI(EWSCFGD) DA("ds") SHR REUSE"
  if rc <> 0 then return
  address TSO "EXECIO * DISKR EWSCFGD (STEM cl. FINIS"
  address TSO "FREE FI(EWSCFGD)"
  return

cfg: procedure expose cl.
  parse arg key, default
  do i = 1 to cl.0
    l = strip(left(cl.i, 72))
    if left(l, 1) = "*" then iterate
    parse var l k "=" v
    if translate(strip(k)) = key then return strip(v)
  end
  return default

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
  line.1 = left(ln" "msg, 80)
  address TSO "ALLOC FI(EWSLOGD) DA("ds") MOD REUSE"
  if rc = 0 then do
    address TSO "EXECIO 1 DISKW EWSLOGD (STEM line. FINIS"
    address TSO "FREE FI(EWSLOGD)"
  end
  return
