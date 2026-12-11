/* REXX ************************************************************/
/* EWSSIM - OPTION 9: THE SIMULATED BANK                           */
/*   SHOWS THE CLOCK (EWS.SIMCLOCK), THE MODEL (PARMLIB(MODEL)),   */
/*   THE TIERS OF THE LATEST SCORES AND THE ACTIVE SCENARIOS.      */
/*   COMMANDS                                                      */
/*     INIT    TAILOR + SUBMIT EWSINIT (NEW BANK, AFTER CONFIRM)   */
/*     TRAIN   TAILOR + SUBMIT EWSTRNJ AT 3 AS-OF DATES 91 DAYS    */
/*             APART, THE LAST ONE 91 DAYS BEFORE THE CLOCK        */
/*     RUN     EWSRUN: N DAYS, ONE EWSDAILY JOB PER DAY            */
/*     DAY     EWSRUN: 1 DAY                                       */
/*     SCEN    EDIT PARMLIB(SCENARIO)                              */
/*     EVENTS  BROWSE THE LATEST DAYTXN GENERATION                 */
/*     REPORT  BROWSE EWS.RISKRPT                                  */
/*   ARGUMENT TRAIN (OPTION 4): ONLY SUBMIT EWSTRNJ AND RETURN.    */
/*   ARGUMENT STATUS (EWSIVP): PRINT THE STATUS LINES AND RETURN.  */
/*******************************************************************/
parse upper arg action .
address ISPEXEC
"CONTROL ERRORS RETURN"
"VGET (EWSHLQ EWSJCLS) PROFILE"
if ewshlq  = "" then ewshlq  = userid()".EWS"
if ewsjcls = "" then ewsjcls = "7"

if action = "TRAIN" then do
  call gather
  call do_train
  exit 0
end
if action = "STATUS" then do          /* USED BY EWSIVP IN BATCH */
  call gather
  say "EWSSIM CLOCK" sdate "DAY" sday "CUSTOMERS" scusts "SEED" sseedc
  say "EWSSIM MODEL" smodel "AUC" smauc "ROWS" smrows
  say "EWSSIM SCORED" sscored "HIGH" shigh "MEDIUM" smed "LOW" slow
  say "EWSSIM ALERTS" salerts
  say "EWSSIM SCENARIO" strip(scn1)
  exit 0
end

iseed = "4711"; icust = "500"; istart = "20260101"; idays = "3"
call gather
do forever
  "DISPLAY PANEL(EWSSIM)"
  if rc >= 8 then leave
  parse upper var zcmd verb .
  zcmd = ""
  select
    when verb = "INIT"   then call do_init
    when verb = "TRAIN"  then call do_train
    when verb = "RUN"    then call do_run idays
    when verb = "DAY"    then call do_run 1
    when verb = "SCEN"   then,
      "EDIT DATASET('"ewshlq".PARMLIB(SCENARIO)')"
    when verb = "EVENTS" then call browse_latest "DAYTXN"
    when verb = "REPORT" then call browse_ds ewshlq".RISKRPT"
    otherwise nop
  end
  call gather
end
exit 0

/*-----------------------------------------------------------------*/
/* STATUS FOR THE PANEL                                            */
/*-----------------------------------------------------------------*/
gather:
  sdate = "NONE"; sday = "-"; scusts = "-"; sseedc = "-"
  sstartc = "-"; slastj = "-"
  call readds ewshlq".SIMCLOCK", 1
  if rd.0 > 0 then do
    r = rd.1
    sdate   = substr(r, 1, 8)
    sday    = substr(r, 9, 5) + 0
    sseedc  = substr(r, 14, 9) + 0
    sstartc = substr(r, 23, 8)
    scusts  = substr(r, 31, 7) + 0
    slastj  = strip(substr(r, 38, 8))
  end
  smodel = "NOT TRAINED - ENTER TRAIN"; smauc = "-"; smrows = "-"
  call readds ewshlq".PARMLIB(MODEL)", 1
  if rd.0 > 0 then if left(rd.1, 3) = "HDR" then do
    smodel = strip(substr(rd.1, 6, 16))
    smrows = signed(substr(rd.1, 26, 14)) % 1
    smauc  = format(signed(substr(rd.1, 41, 14)), 1, 4)
  end
  sscored = 0; shigh = 0; smed = 0; slow = 0
  call readds ewshlq".SCORES", "*"
  do i = 1 to rd.0
    sscored = sscored + 1
    select
      when substr(rd.i, 22, 4) = "HIGH" then shigh = shigh + 1
      when substr(rd.i, 22, 3) = "MED"  then smed  = smed + 1
      otherwise slow = slow + 1
    end
  end
  salerts = "-"
  g = gdg_latest(ewshlq".ALERTHST")
  if g <> "" then do
    call readds g, "*"
    salerts = rd.0 "("right(g, 8)")"
  end
  scn1 = "NONE - ENTER SCEN TO ADD ONE"; scn2 = ""; scn3 = ""
  call readds ewshlq".PARMLIB(SCENARIO)", "*"
  n = 0
  do i = 1 to rd.0
    if left(rd.i, 1) = "*" | strip(rd.i) = "" then iterate
    n = n + 1
    if n <= 3 then call value "SCN"n, left(rd.i, 72)
  end
  return

/* MD-MEAN / MD-STD: SIGN + 13 DIGITS WITH 6 DECIMALS */
signed: procedure
  parse arg f
  v = substr(f, 2) / 1000000
  if left(f, 1) = "-" then v = -v
  return v

readds: procedure expose rd.
  parse arg dsn, cnt
  rd.0 = 0
  if sysdsn("'"dsn"'") <> "OK" then return
  address TSO "ALLOC FI(EWSRDD) DA('"dsn"') SHR REUSE"
  if rc <> 0 then return
  address TSO "EXECIO" cnt "DISKR EWSRDD (STEM rd. FINIS"
  address TSO "FREE FI(EWSRDD)"
  return

/* NAME OF THE NEWEST GENERATION OF A GDG, "" IF NONE */
gdg_latest: procedure
  parse arg base
  x = outtrap('lc.')
  address TSO "LISTCAT LEVEL('"base"')"
  x = outtrap('OFF')
  last = ""
  do i = 1 to lc.0
    parse var lc.i kind . name .
    if kind = "NONVSAM" & pos(".G", name) > 0 then last = name
  end
  return last

/*-----------------------------------------------------------------*/
/* ACTIONS                                                         */
/*-----------------------------------------------------------------*/
do_init:
  if iseed = "" then iseed = 4711
  if icust = "" then icust = 500
  if istart = "" then istart = 20260101
  if icust < 10 | icust > 2000 | right(istart, 2) <> "01" then do
    ewsmsg = "Customers 10-2000; start must be the 1st of a month."
    "SETMSG MSG(EWS065)"
    return
  end
  confttl = "REBUILD THE SIMULATED BANK?"
  confmsg = "Deletes bank, scores, alerts. Seed" iseed","
  confmsg = confmsg icust "customers, from" istart
  "ADDPOP ROW(6) COLUMN(10)"
  "DISPLAY PANEL(EWSCONF)"
  drc = rc
  "REMPOP"
  if drc <> 0 | left(confans, 1) <> "Y" then do
    "SETMSG MSG(EWS022)"
    return
  end
  pseed = iseed; pcust = icust; pstart = istart
  call sub_skel "EWSINIT"
  return

/* AS-OF DATES: CLOCK-91, -182, -273 DAYS (EACH NEEDS 90 DAYS AFTER) */
do_train:
  if sdate = "NONE" then do
    "SETMSG MSG(EWS063)"
    return
  end
  b = date('B', sdate, 'S')
  pasof3 = date('S', b - 91, 'B')
  pasof2 = date('S', b - 182, 'B')
  pasof1 = date('S', b - 273, 'B')
  piter = 400; plr = "0.5"; pl2 = "0.001"
  call sub_skel "EWSTRNJ"
  return

do_run:
  parse arg n
  if sdate = "NONE" then do
    "SETMSG MSG(EWS063)"
    return
  end
  if sysdsn("'"ewshlq".PARMLIB(MODEL)'") <> "OK" then do
    "SETMSG MSG(EWS064)"
    return
  end
  if \datatype(n, 'W') then n = 1
  /* SHARED SYSTEM: AT MOST A WEEK PER RUN KEEPS THE LOAD SMALL */
  if n < 1 | n > 7 then do
    ewsmsg = "Days must be 1-7 per RUN (shared system)."
    "SETMSG MSG(EWS065)"
    return
  end
  "SELECT CMD(%EWSRUN" n")"
  return

browse_latest:
  parse arg q
  g = gdg_latest(ewshlq"."q)
  if g = "" then do
    ewstgt = ewshlq"."q
    "SETMSG MSG(EWS012)"
    return
  end
  call browse_ds g
  return

browse_ds:
  parse arg dsn
  if sysdsn("'"dsn"'") <> "OK" then do
    ewstgt = dsn
    "SETMSG MSG(EWS012)"
    return
  end
  "BROWSE DATASET('"dsn"')"
  return

/* FILE TAILORING + SUBMIT; SKELETONS USE &SYSUID AND &PCLS */
sub_skel:
  parse arg skel
  sysuid = userid()
  pcls = ewsjcls
  "FTOPEN TEMP"
  if rc <> 0 then return
  "FTINCL" skel
  if rc <> 0 then do
    ewsmsg = "FTINCL" skel "RC="rc
    "FTCLOSE"
    "SETMSG MSG(EWS065)"
    return
  end
  "FTCLOSE"
  "VGET (ZTEMPF) SHARED"
  x = outtrap('sub.')
  address TSO "SUBMIT '"ztempf"'"
  x = outtrap('OFF')
  ewsmsg = ""
  do i = 1 to sub.0
    if pos("SUBMITTED", sub.i) > 0 then ewsmsg = strip(sub.i)
  end
  ewsjnam = skel
  ewslast = skel date('S')
  "VPUT (EWSLAST) PROFILE"
  "SETMSG MSG(EWS020)"
  return
