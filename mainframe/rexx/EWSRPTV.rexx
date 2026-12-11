/* REXX ************************************************************/
/* EWSRPTV - OPTION 7: RECONCILIATION, REJECTS & RISKRPT VIEWER    */
/*******************************************************************/
address ISPEXEC
"CONTROL ERRORS RETURN"
"VGET (EWSHLQ) PROFILE"
if ewshlq = "" then ewshlq = userid()".EWS"

call load_reports
do forever
  "TBDISPL RPTTBL PANEL(EWSRPTV)"
  if rc >= 8 then leave
  parse upper var zcmd verb .
  select
    when verb = "RPT" then call brw ewshlq".RISKRPT"
    when verb = "REJ" then call brw ewshlq".REJECTS"
    when verb = "EXC" then call brw ewshlq".EXCEPT"
    otherwise call load_reports
  end
  zcmd = ""
end
"TBEND RPTTBL"
exit 0

brw:
  parse arg ds
  ewstgt = ds
  if sysdsn("'"ds"'") = "OK" then "BROWSE DATASET('"ds"')"
  else "SETMSG MSG(EWS042)"
  return

load_reports:
  "TBEND RPTTBL"
  "TBCREATE RPTTBL NAMES(RSEC RKEY RSRC RVAL) NOWRITE"
  rasof = "-"; rmode = "-"; rstat = "NO RUNCTL"; rfeat = "-"
  call read_runctl
  call count_rejs ewshlq".REJECTS", "REJECT"
  call count_rejs ewshlq".EXCEPT",  "EXCEPT"
  "TBTOP RPTTBL"
  return

read_runctl:
  ds = "'"ewshlq".RUNCTL'"
  if sysdsn(ds) <> "OK" then return
  address TSO "ALLOC FI(EWSRC) DA("ds") SHR REUSE"
  if rc <> 0 then return
  address TSO "EXECIO * DISKR EWSRC (STEM rc. FINIS"
  address TSO "FREE FI(EWSRC)"
  do i = 1 to rc.0
    parse var rc.i k '=' v
    k = strip(k); v = strip(v)
    if k = "ASOF"     then rasof = v
    if k = "MODE"     then rmode = v
    if k = "STATUS"   then rstat = v
    if k = "FEATURES" then rfeat = v
    rsec = "RUNCTL"
    rkey = left(k, 20)
    rsrc = "EWSRECON"
    rval = left(v, 33)
    "TBADD RPTTBL"
  end
  return

count_rejs:
  parse arg dsn, sec
  if sysdsn("'"dsn"'") <> "OK" then return
  address TSO "ALLOC FI(EWSRJ) DA('"dsn"') SHR REUSE"
  if rc <> 0 then return
  address TSO "EXECIO * DISKR EWSRJ (STEM rj. FINIS"
  address TSO "FREE FI(EWSRJ)"
  cnt. = 0; src. = ""; keys = ""
  do i = 1 to rj.0
    s = strip(substr(rj.i, 1, 8))
    c = strip(substr(rj.i, 19, 4))
    if c = "" then iterate
    if wordpos(c, keys) = 0 then do
      keys = keys c
      src.c = s
    end
    cnt.c = cnt.c + 1
  end
  do i = 1 to words(keys)
    c = word(keys, i)
    rsec = left(sec, 12)
    rkey = left(c, 20)
    rsrc = left(src.c, 8)
    rval = right(cnt.c, 8)" records"
    "TBADD RPTTBL"
  end
  return
