/* REXX ************************************************************/
/* EWSALRT - OPTION A: ALERT CENTER                                */
/*   VIEWS   TODAY   NEWEST GENERATION OF EWS.ALERTHST (DEFAULT)   */
/*           ALL     EWS.ALERTKS, LAST ALERT PER CUSTOMER + TYPE   */
/*                   (COPIED WITH TSO REPRO, NEWEST FIRST)         */
/*           HIGH    ALL, ONLY TIER HIGH                           */
/*           QUEUED  ALL, ONLY MAILS WAITING (STATUS Q)            */
/*   OUTBOX  BROWSE EWS.MAILOUT (SMTP MESSAGES OF THE LATEST DAY)  */
/*   RESEND  SUBMIT EWSALRTJ: MAILOUT TO CSSMTP (ONLY EMAIL=Y)     */
/*   LINE    V  SHOW THE MAIL OF THIS ALERT (FROM MAILOUT)         */
/*           S  TSO SEND THE ALERT TO THE RELATIONSHIP MANAGER     */
/*           C  OPEN THE CUSTOMER IN OPTION 8 (EWSVSAM)            */
/*   ALERTREC: CUST 1-8 TYPE 9-12 DATE 13-20 TIER 21-26 PROB 27-31 */
/*   REASONS 32-40 CHANNEL 41-44 STATUS 45 RETRIES 46-47 COUNT     */
/*   48-51 EMAIL 52-111 SUBJECT 112-171 RM 172-179                 */
/*******************************************************************/
address ISPEXEC
"CONTROL ERRORS RETURN"
"VGET (EWSHLQ EWSJCLS) PROFILE"
if ewshlq  = "" then ewshlq  = userid()".EWS"
if ewsjcls = "" then ewsjcls = "7"

call read_cfg
aemail = translate(left(cfg("EMAIL", "N"), 1))
if aemail = "Y" then aemlst = "ON (CSSMTP)"
else aemlst = "OFF - MAILS QUEUED"
aview = "TODAY"
mailread = 0
parse upper arg action .
if action = "STATUS" then do          /* USED BY EWSIVP IN BATCH */
  do v = 1 to 4
    aview = word("TODAY ALL HIGH QUEUED", v)
    call load
    say "EWSALRT" left(aview, 6) "ALERTS" anum "ESC" anesc "DUE" andue,
        "MISS" anmiss "QUEUED" anq "SENT" ans
  end
  "TBEND ALRTTBL"
  exit 0
end
call load
do forever
  "TBDISPL ALRTTBL PANEL(EWSALRT)"
  if rc >= 8 then leave
  do while ztdsels > 0
    select
      when asel = "V" then call view_mail
      when asel = "S" then call send_rm
      when asel = "C" then "SELECT CMD(%EWSVSAM" acust")"
      otherwise nop
    end
    if ztdsels > 1 then "TBDISPL ALRTTBL"
    else ztdsels = 0
  end
  asel = " "
  parse upper var zcmd verb .
  zcmd = ""
  select
    when wordpos(verb, "TODAY ALL HIGH QUEUED") > 0 then do
      aview = verb
      call load
    end
    when verb = "OUTBOX" then call browse_outbox
    when verb = "RESEND" then call resend
    otherwise nop
  end
end
"TBEND ALRTTBL"
exit 0

/*-----------------------------------------------------------------*/
load:
  "TBEND ALRTTBL"
  "TBCREATE ALRTTBL NAMES(ACUST ATYP ADT ATIER APROB ACHN AS ACNT",
    "ASUBJ ARM AREAS) NOWRITE"
  anum = 0; anesc = 0; andue = 0; anmiss = 0; anq = 0; ans = 0
  rd.0 = 0
  if aview = "TODAY" then do
    g = gdg_latest(ewshlq".ALERTHST")
    if g <> "" then call readds g
  end
  else call read_ksds
  do i = 1 to rd.0
    r = rd.i
    atier = substr(r, 21, 6)
    as    = substr(r, 45, 1)
    if aview = "HIGH"   & strip(atier) <> "HIGH" then iterate
    if aview = "QUEUED" & as <> "Q" then iterate
    acust = substr(r, 1, 8)
    atyp  = substr(r, 9, 4)
    adt   = substr(r, 13, 8)
    p     = substr(r, 27, 5)
    if datatype(p, 'W') then aprob = format(p / 10000, 1, 4)
    else aprob = "-"
    achn  = substr(r, 41, 4)
    acnt  = substr(r, 48, 4) + 0
    asubj = strip(substr(r, 112, 60))
    arm   = strip(substr(r, 172, 8))
    areas = substr(r, 32, 9)
    if strip(asubj) = "" then asubj = "(RM only) reasons" areas
    anum = anum + 1
    select
      when strip(atyp) = "ESC" then anesc = anesc + 1
      when strip(atyp) = "DUE" then andue = andue + 1
      otherwise anmiss = anmiss + 1
    end
    if as = "Q" then anq = anq + 1
    if as = "S" then ans = ans + 1
    "TBADD ALRTTBL"
  end
  if aview <> "TODAY" then "TBSORT ALRTTBL FIELDS(ADT,C,D,ACUST,C,A)"
  "TBTOP ALRTTBL"
  if anum = 0 then "SETMSG MSG(EWS073)"
  return

/* ALERTKS -> TEMPORARY SEQUENTIAL COPY -> STEM RD. */
read_ksds:
  rd.0 = 0
  if sysdsn("'"ewshlq".ALERTKS'") <> "OK" then return
  address TSO "ALLOC FI(EWSAKO) NEW REUSE SPACE(15,15) TRACKS",
    "RECFM(F B) LRECL(200) BLKSIZE(0) DSORG(PS)"
  if rc <> 0 then return
  x = outtrap('rp.')
  address TSO "REPRO INDATASET('"ewshlq".ALERTKS') OUTFILE(EWSAKO)"
  rrc = rc
  x = outtrap('OFF')
  if rrc <= 4 then address TSO "EXECIO * DISKR EWSAKO (STEM rd. FINIS"
  address TSO "FREE FI(EWSAKO)"
  return

readds: procedure expose rd.
  parse arg dsn
  rd.0 = 0
  address TSO "ALLOC FI(EWSRDD) DA('"dsn"') SHR REUSE"
  if rc <> 0 then return
  address TSO "EXECIO * DISKR EWSRDD (STEM rd. FINIS"
  address TSO "FREE FI(EWSRDD)"
  return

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
/* V: THE MAIL OF THIS ALERT, FOUND BY ITS X-EWS-ALERT HEADER      */
/*-----------------------------------------------------------------*/
view_mail:
  if \mailread then do
    ml.0 = 0
    ds = ewshlq".MAILOUT"
    if sysdsn("'"ds"'") = "OK" then do
      address TSO "ALLOC FI(EWSMLI) DA('"ds"') SHR REUSE"
      address TSO "EXECIO * DISKR EWSMLI (STEM ml. FINIS"
      address TSO "FREE FI(EWSMLI)"
    end
    mailread = 1
  end
  want = "X-EWS-Alert:" acust strip(atyp) adt
  hit = 0
  do i = 1 to ml.0
    if left(ml.i, length(want)) = want then do
      hit = i
      leave
    end
  end
  if hit = 0 then do
    "SETMSG MSG(EWS070)"
    return
  end
  do s = hit by -1 to 1 while left(ml.s, 4) <> "HELO"
  end
  do e = hit to ml.0 while strip(ml.e) <> "QUIT"
  end
  n = 0
  do i = max(s, 1) to min(e, ml.0)
    n = n + 1
    mv.n = ml.i
  end
  mv.0 = n
  address TSO "ALLOC FI(EWSMV) NEW REUSE SPACE(1,1) TRACKS",
    "RECFM(F B) LRECL(80) BLKSIZE(0) DSORG(PS)"
  address TSO "EXECIO" n "DISKW EWSMV (STEM mv. FINIS"
  "LMINIT DATAID(MVID) DDNAME(EWSMV)"
  if rc = 0 then do
    "BROWSE DATAID("mvid")"
    "LMFREE DATAID("mvid")"
  end
  address TSO "FREE FI(EWSMV)"
  return

/* S: SEND THE ALERT TO THE RELATIONSHIP MANAGER NOW */
send_rm:
  if arm = "" then arm = userid()
  msg = "EWS910W" strip(atyp) acust strip(atier) aprob
  x = outtrap('sn.')
  address TSO "SEND '"msg"' USER("arm")"
  erc = rc
  x = outtrap('OFF')
  "SETMSG MSG(EWS071)"
  return

browse_outbox:
  ds = ewshlq".MAILOUT"
  if sysdsn("'"ds"'") <> "OK" then do
    ewstgt = ds
    "SETMSG MSG(EWS012)"
    return
  end
  "BROWSE DATASET('"ds"')"
  return

/* RESEND: THE OUTBOX TO THE CSSMTP EXTERNAL WRITER (EWSALRTJ) */
resend:
  if aemail <> "Y" then do
    "SETMSG MSG(EWS072)"
    return
  end
  sysuid = userid()
  pcls = ewsjcls
  psmtpcls = cfg("SMTPCLS", "B")
  psmtpwtr = cfg("SMTPWTR", "CSSMTP")
  "FTOPEN TEMP"
  if rc <> 0 then return
  "FTINCL EWSALRTJ"
  "FTCLOSE"
  "VGET (ZTEMPF) SHARED"
  x = outtrap('sub.')
  address TSO "SUBMIT '"ztempf"'"
  x = outtrap('OFF')
  ewsmsg = ""
  do i = 1 to sub.0
    if pos("SUBMITTED", sub.i) > 0 then ewsmsg = strip(sub.i)
  end
  ewsjnam = "EWSALRTJ"
  "SETMSG MSG(EWS020)"
  return

read_cfg:
  cl.0 = 0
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
