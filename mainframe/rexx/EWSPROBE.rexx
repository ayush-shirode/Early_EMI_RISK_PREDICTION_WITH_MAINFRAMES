/* REXX ************************************************************/
/* EWSPROBE - PHASE 0: WHAT CAN THIS Z/OS DO FOR THE NATIVE EWS?   */
/*   RUN FROM OPTION 1 (EWSSYS):                                   */
/*     PROBE   FOREGROUND CHECKS ONLY                              */
/*     PROBEJ  CHECKS + SUBMIT BATCH PROBE JOB EWSPROBJ            */
/*   RESULTS GO TO THE ISPF PROFILE (SHOWN ON EWSSYS) AND TO       */
/*   &EWSHLQ..PARMLIB(PROBE) SO BATCH STEPS AND PEOPLE CAN READ IT.*/
/*   CHECKS: SDSF REXX, CSSMTP ACTIVE, MQ / CICS REGIONS SEEN,     */
/*   TSO SEND, USS SHELL, EMAIL SETTINGS IN PARMLIB(ALERTCFG).     */
/*******************************************************************/
parse upper arg mode .
address ISPEXEC
"CONTROL ERRORS RETURN"
"VGET (EWSHLQ EWSJCLS) PROFILE"
if ewshlq  = "" then ewshlq  = userid()".EWS"
if ewsjcls = "" then ewsjcls = "7"

call read_cfg
call chk_sdsf
call chk_send
call chk_uss
call chk_mail_cfg
prbdate = date('S') time()
"VPUT (PRBDATE PRBSDSF PRBSMTP PRBSEND PRBMQ PRBCICS PRBMAIL",
  "PRBUSS) PROFILE"
call write_member
if mode = "JOB" then call submit_job
else "SETMSG MSG(EWS050)"
exit 0

/*-----------------------------------------------------------------*/
/* PARMLIB(ALERTCFG): KEYWORD=VALUE LINES, '*' = COMMENT           */
/*-----------------------------------------------------------------*/
read_cfg:
  ck.0 = 0
  ds = "'"ewshlq".PARMLIB(ALERTCFG)'"
  cfgfound = (sysdsn(ds) = "OK")
  if \cfgfound then return
  address TSO "ALLOC FI(EWSCFGD) DA("ds") SHR REUSE"
  if rc <> 0 then do
    cfgfound = 0
    return
  end
  address TSO "EXECIO * DISKR EWSCFGD (STEM cl. FINIS"
  address TSO "FREE FI(EWSCFGD)"
  n = 0
  do i = 1 to cl.0
    l = strip(left(cl.i, 72))
    if l = "" | left(l, 1) = "*" then iterate
    parse var l k "=" v
    n = n + 1
    ck.n = translate(strip(k))
    cv.n = strip(v)
  end
  ck.0 = n
  return

cfg: procedure expose ck. cv.
  parse arg key, default
  do i = 1 to ck.0
    if ck.i = key then return cv.i
  end
  return default

/*-----------------------------------------------------------------*/
/* SDSF: ACTIVE TASKS (DA) AND THE CONSOLE COMMAND D A,CSSMTP      */
/* DA ONLY SHOWS WHAT YOUR SDSF AUTHORITY ALLOWS, SO "NOT SEEN"    */
/* MEANS NOT VISIBLE TO YOU, NOT NECESSARILY NOT RUNNING.          */
/*-----------------------------------------------------------------*/
chk_sdsf:
  prbsdsf = "NOT AVAILABLE"
  prbsmtp = "UNKNOWN"
  prbmq   = "NOT SEEN"
  prbcics = "NOT SEEN"
  if isfcalls('ON') <> 0 then return
  isfprefix = "*"
  isfowner  = "*"
  address SDSF "ISFEXEC DA"
  if rc <> 0 then do
    prbsdsf = "DA FAILED RC="rc
    call isfcalls 'OFF'
    return
  end
  prbsdsf = "OK, DA SHOWS" jname.0 "TASKS"
  all = ""
  do i = 1 to jname.0
    all = all strip(jname.i)
  end
  smtp = ""
  cics = ""
  mq   = ""
  do i = 1 to words(all)
    j = word(all, i)
    if pos("SMTP", j) > 0 then smtp = smtp j
    if left(j, 4) = "CICS" | left(j, 3) = "DFH" then cics = cics j
    /* AN MQ QUEUE MANAGER RUNS AS SSIDMSTR + SSIDCHIN; DB2 HAS    */
    /* SSIDMSTR TOO, SO ONLY COUNT IT WHEN THE CHIN TASK EXISTS.   */
    if length(j) > 4 & right(j, 4) = "MSTR" then do
      ssid = left(j, length(j) - 4)
      if wordpos(ssid"CHIN", all) > 0 then mq = mq ssid
    end
  end
  if smtp <> "" then prbsmtp = "ACTIVE:"strip(smtp)
  else prbsmtp = "NOT SEEN IN DA"
  if mq   <> "" then prbmq   = "QMGR"strip(mq)
  if cics <> "" then prbcics = "REGIONS"left(strip(cics), 20)

  /* CONSOLE COMMAND NEEDS OPERATOR AUTHORITY; IGNORE IF REFUSED   */
  address SDSF "ISFSLASH 'D A,CSSMTP' (WAIT)"
  if rc = 0 then do
    found = 0
    gone  = 0
    do i = 1 to isfulog.0
      if pos("NOT FOUND", isfulog.i) > 0 then gone = 1
      else if pos("CSSMTP", isfulog.i) > 0 then found = 1
    end
    if gone then prbsmtp = "NOT ACTIVE (D A,CSSMTP)"
    else if found then prbsmtp = "ACTIVE (D A,CSSMTP)"
  end
  call isfcalls 'OFF'
  return

/*-----------------------------------------------------------------*/
/* TSO SEND TO OURSELVES (THE BATCH VERSION IS IN EWSPROBJ)        */
/*-----------------------------------------------------------------*/
chk_send:
  x = outtrap('snd.')
  address TSO "SEND 'EWS900I EWS PROBE: TSO SEND WORKS'",
    "USER("userid()")"
  src = rc
  x = outtrap('OFF')
  if src = 0 then prbsend = "OK (FOREGROUND)"
  else prbsend = "FAILED RC="src
  return

/*-----------------------------------------------------------------*/
/* USS SHELL REACHABLE (NO PYTHON NEEDED ANY MORE)                 */
/*-----------------------------------------------------------------*/
chk_uss:
  drop out. err.
  out.0 = 0
  err.0 = 0
  urc = bpxwunix("uname -srv", , out., err.)
  if urc = 0 & out.0 > 0 then prbuss = left(strip(out.1), 50)
  else prbuss = "USS NOT REACHABLE RC="urc
  return

/*-----------------------------------------------------------------*/
/* EMAIL SETTINGS: OFF UNTIL ALERTTO IS A REAL TEST INBOX          */
/*-----------------------------------------------------------------*/
chk_mail_cfg:
  email   = translate(cfg("EMAIL", "N"))
  alertto = cfg("ALERTTO", "")
  if \cfgfound then do
    prbmail = "PARMLIB(ALERTCFG) MISSING"
    return
  end
  if alertto = "" | pos("CHANGE.ME", translate(alertto)) > 0 then
    prbmail = "EMAIL="email", SET ALERTTO IN ALERTCFG"
  else prbmail = "EMAIL="email", TO" left(alertto, 30)
  return

/*-----------------------------------------------------------------*/
/* &EWSHLQ..PARMLIB(PROBE)                                         */
/*-----------------------------------------------------------------*/
write_member:
  ds = "'"ewshlq".PARMLIB(PROBE)'"
  if sysdsn("'"ewshlq".PARMLIB'") <> "OK" then return
  pl.1 = "* EWS.PARMLIB(PROBE) - WRITTEN BY EWSPROBE" prbdate
  pl.2 = "SDSF="prbsdsf
  pl.3 = "CSSMTP="prbsmtp
  pl.4 = "TSOSEND="prbsend
  pl.5 = "MQ="prbmq
  pl.6 = "CICS="prbcics
  pl.7 = "USS="prbuss
  pl.8 = "MAILCFG="prbmail
  pl.0 = 8
  address TSO "ALLOC FI(EWSPRBD) DA("ds") SHR REUSE"
  if rc <> 0 then return
  address TSO "EXECIO" pl.0 "DISKW EWSPRBD (STEM pl. FINIS"
  address TSO "FREE FI(EWSPRBD)"
  return

/*-----------------------------------------------------------------*/
/* BATCH PROBE EWSPROBJ; THE MAIL STEP ONLY WITH EMAIL=Y + ALERTTO */
/*-----------------------------------------------------------------*/
submit_job:
  sysuid   = userid()
  pcls     = ewsjcls
  pmail    = "N"
  if email = "Y" & pos("@", alertto) > 0 &,
     pos("CHANGE.ME", translate(alertto)) = 0 then pmail = "Y"
  palertto = alertto
  pfrom    = cfg("MAILFROM", "EWS-ALERTS@EXAMPLE.COM")
  phelo    = cfg("HELO", "ZOSHOST")
  psmcls   = cfg("SMTPCLS", "B")
  psmwtr   = cfg("SMTPWTR", "CSSMTP")
  "FTOPEN TEMP"
  if rc <> 0 then return
  "FTINCL EWSPROBJ"
  "FTCLOSE"
  "VGET (ZTEMPF) SHARED"
  x = outtrap('sub.')
  address TSO "SUBMIT '"ztempf"'"
  x = outtrap('OFF')
  ewsmsg = "MAIL TEST="pmail
  do i = 1 to sub.0
    if pos("SUBMITTED", sub.i) > 0 then ewsmsg = strip(sub.i)
  end
  ewsjnam = "EWSPROBJ"
  "SETMSG MSG(EWS051)"
  return
