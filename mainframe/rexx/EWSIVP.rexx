/* REXX ************************************************************/
/* EWSIVP - INSTALLATION VERIFICATION OF THE EWS ISPF APPLICATION  */
/*   RUNS UNDER ISPF, IN BATCH (JOB EWSIVP) OR FROM OPTION 6:      */
/*     1  EVERY PANEL IN EWS.PANELS IS PROCESSED (DISPLAY; IN      */
/*        BATCH ISPF ONLY SYNTAX ERRORS MATTER)                    */
/*     2  EVERY MESSAGE ID IN EWS.MSGS IS FOUND (SETMSG)           */
/*     3  EVERY SKELETON IN EWS.SKELS IS TAILORED (FTINCL)         */
/*     4  THE LOAD MODULES AND KEY DATA SETS EXIST                 */
/*     5  OPTIONS 0, 9 AND A READ THEIR DATA (ARGUMENT STATUS)     */
/*   ARGUMENT RUNN (E.G. RUN3): ALSO SIMULATE N DAYS WITH EWSRUN.  */
/*   RC 0 = ALL CHECKS PASSED, 8 = SEE THE LINES MARKED FAIL.      */
/*******************************************************************/
parse upper arg verb .
ndays = ""
if left(verb, 3) = "RUN" then do
  ndays = substr(verb, 4)
  verb = "RUN"
end
address ISPEXEC
"CONTROL ERRORS RETURN"
hlq = userid()
ews = hlq".EWS"
fails = 0
say "EWSIVP EWS INSTALLATION VERIFICATION" date('S') time()

/* 1 PANELS: A SYNTAX ERROR GIVES RC 20 AND AN ISPP MESSAGE */
call members ews".PANELS"
do i = 1 to mem.0
  "DISPLAY PANEL("mem.i")"
  drc = rc
  /* ISPP331 = REQUIRED FIELD EMPTY, REDISPLAY IMPOSSIBLE IN BATCH */
  if drc >= 12 & left(zerrmsg, 4) = "ISPP" & zerrmsg <> "ISPP331" then
    call result "FAIL", "PANEL" mem.i "RC="drc zerrmsg zerrlm
  else call result "OK", "PANEL" mem.i "RC="drc
end

/* 2 MESSAGES */
call members ews".MSGS"
do i = 1 to mem.0
  call readds ews".MSGS("mem.i")"
  do j = 1 to rd.0
    if \abbrev(rd.j, "EWS") then iterate
    mid = word(rd.j, 1)
    "SETMSG MSG("mid")"
    if rc <> 0 then call result "FAIL", "MESSAGE" mid "RC="rc
    else call result "OK", "MESSAGE" mid
  end
end

/* 3 SKELETONS WITH EVERY VARIABLE THE CONTROLLERS SET */
sysuid = userid()
pcls = "7"; pasof = "20260101"; pmode = "SCORE"
pasof1 = "20250331"; pasof2 = "20250630"; pasof3 = "20250930"
piter = 400; plr = "0.5"; pl2 = "0.001"
pseed = 4711; pcust = 2000; pstart = "20260101"
pemail = "N"; pmail = "N"; psmtpcls = "B"; psmtpwtr = "CSSMTP"
psmcls = "B"; psmwtr = "CSSMTP"; phelo = "ZOSHOST"
pfrom = "A@EXAMPLE.COM"; palertto = "B@EXAMPLE.COM"
call members ews".SKELS"
do i = 1 to mem.0
  "FTOPEN TEMP"
  "FTINCL" mem.i
  frc = rc
  "FTCLOSE"
  if frc <> 0 then call result "FAIL", "SKELETON" mem.i "FTINCL RC="frc,
    zerrmsg zerrlm
  else call result "OK", "SKELETON" mem.i
end

/* 4 LOAD MODULES AND DATA SETS */
progs = "EWSVCUST EWSVLOAN EWSMATCH EWSRPT EWSSUPD EWSKSDSV EWSPRBC",
        "EWSGEN EWSTICK EWSTRAIN EWSSCORE EWSALERT EWSRECON EWSNEXT"
do i = 1 to words(progs)
  p = word(progs, i)
  if sysdsn("'"hlq".LOAD("p")'") = "OK" then call result "OK", "LOAD" p
  else call result "FAIL", "LOAD" p "NOT IN" hlq".LOAD"
end
dsns = "PARMLIB PARMLIB(ALERTCFG) PARMLIB(REASONS) PARMLIB(MAILTPL)",
       "PARMLIB(SCENARIO) CNTL CPY JCL REXX PANELS MSGS SKELS TABLES"
do i = 1 to words(dsns)
  d = ews"."word(dsns, i)
  if sysdsn("'"d"'") = "OK" then call result "OK", "DATA SET" d
  else call result "FAIL", "DATA SET" d "MISSING"
end

/* 5 THE DATA LOGIC OF OPTIONS 0, 9 AND A (NO DISPLAY) */
do i = 1 to 3
  ex = word("EWSCFG EWSSIM EWSALRT", i)
  "SELECT CMD(%"ex "STATUS)"
  if rc <> 0 then call result "FAIL", "EXEC" ex "STATUS RC="rc
  else call result "OK", "EXEC" ex "STATUS"
end

if verb = "RUN" then do
  if \datatype(ndays, 'W') then ndays = 1
  if ndays > 7 then ndays = 7
  say "EWSIVP SIMULATING" ndays "DAY(S) WITH EWSRUN"
  "SELECT CMD(%EWSRUN" ndays")"
  say "EWSIVP EWSRUN RC="rc
end

say "EWSIVP DONE," fails "FAILED CHECK(S)"
/* ISPSTART ENDS WITH ZISPFRC AS ITS RETURN CODE */
if fails > 0 then zispfrc = 8
else zispfrc = 0
"VPUT (ZISPFRC) SHARED"
exit zispfrc

result:
  parse arg st, text
  if st = "FAIL" then fails = fails + 1
  say left(st, 5) text
  return

members:
  parse arg lib
  mem.0 = 0
  "LMINIT DATAID(LID) DATASET('"lib"') ENQ(SHR)"
  if rc <> 0 then return
  "LMOPEN DATAID("lid")"
  n = 0
  mname = ""
  do forever
    "LMMLIST DATAID("lid") OPTION(LIST) MEMBER(MNAME)"
    if rc <> 0 then leave
    n = n + 1
    mem.n = strip(mname)
  end
  mem.0 = n
  "LMMLIST DATAID("lid") OPTION(FREE)"
  "LMCLOSE DATAID("lid")"
  "LMFREE DATAID("lid")"
  return

readds:
  parse arg dsn
  rd.0 = 0
  address TSO "ALLOC FI(EWSRDD) DA('"dsn"') SHR REUSE"
  if rc <> 0 then return
  address TSO "EXECIO * DISKR EWSRDD (STEM rd. FINIS"
  address TSO "FREE FI(EWSRDD)"
  return
