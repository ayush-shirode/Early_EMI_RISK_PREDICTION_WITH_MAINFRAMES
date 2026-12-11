/* REXX ************************************************************/
/* EWSLOG - OPTION 5: OPERATOR AUDIT LOG & Z/OS SYSLOG VIEWER      */
/*******************************************************************/
address ISPEXEC
"CONTROL ERRORS RETURN"
"VGET (EWSHLQ) PROFILE"
if ewshlq = "" then ewshlq = userid()".EWS"
logsrc = "OPLOG"
lfilt  = "ALL"

call load_log
do forever
  "TBDISPL LOGTBL PANEL(EWSLOG)"
  if rc >= 8 then leave
  parse upper var zcmd verb .
  select
    when verb = "ERR" | verb = "ERRORS" then lfilt = "ERR"
    when verb = "ALL"    then lfilt = "ALL"
    when verb = "SYSLOG" then logsrc = "SYSLOG"
    when verb = "OPLOG"  then logsrc = "OPLOG"
    otherwise nop
  end
  call load_log
  zcmd = ""
end
"TBEND LOGTBL"
exit 0

load_log:
  "TBEND LOGTBL"
  "TBCREATE LOGTBL NAMES(LTS LCH LL LMID LMSG) NOWRITE"
  if logsrc = "SYSLOG" then call read_syslog
  else call read_oplog
  "TBTOP LOGTBL"
  return

read_oplog:
  ds = "'"ewshlq".OPLOG'"
  if sysdsn(ds) <> "OK" then do
    lts = date('S') time(); lch = "RUN"; ll = "I"; lmid = "EWS000I"
    lmsg = "No entries in "ds" yet. Submit a job in Option 4."
    "TBADD LOGTBL"
    return
  end
  address TSO "ALLOC FI(EWSOPL) DA("ds") SHR REUSE"
  if rc <> 0 then return
  address TSO "EXECIO * DISKR EWSOPL (STEM ln. FINIS"
  address TSO "FREE FI(EWSOPL)"
  do i = ln.0 to 1 by -1
    parse var ln.i d1 t1 chn lvl mid msg
    if lfilt = "ERR" & lvl = "I" then iterate
    lts  = left(d1" "t1, 19)
    lch  = left(chn, 4)
    ll   = left(lvl, 3)
    lmid = left(mid, 7)
    lmsg = left(strip(msg), 40)
    "TBADD LOGTBL"
  end
  return

read_syslog:
  rc = isfcalls('ON')
  if rc <> 0 then do
    lts = date('S') time(); lch = "SDSF"; ll = "E"; lmid = "EWS023E"
    lmsg = "SDSF ISFLOG unavailable RC="rc
    "TBADD LOGTBL"
    return
  end
  address SDSF "ISFLOG READ TYPE(SYSLOG) (MAXLINES 150"
  if rc = 0 then do
    do i = isfline.0 to 1 by -1
      ln = strip(isfline.i)
      if lfilt = "ERR" & pos("E ", ln) = 0 then iterate
      lts  = left(word(ln, 2)" "word(ln, 3), 19)
      lch  = "MVS "
      ll   = "I  "
      lmid = left(word(ln, 4), 7)
      lmsg = left(subword(ln, 5), 40)
      "TBADD LOGTBL"
    end
  end
  call isfcalls 'OFF'
  return
