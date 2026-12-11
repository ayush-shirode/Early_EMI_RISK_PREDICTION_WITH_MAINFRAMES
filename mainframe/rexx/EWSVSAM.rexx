/* REXX ************************************************************/
/* EWSVSAM - OPTION 8: VSAM KSDS STATS, BROWSE & KEYED LOOKUP      */
/*   SELECT CMD(%EWSVSAM CUSTID) OPENS WITH THAT CUSTOMER LOOKED UP */
/*   USES COBOL ISPLINK MODULE EWSKSDSV WHEN AVAILABLE, WITH       */
/*   NATIVE REXX IDCAMS PRINT HEX + X2C FALLBACK.                  */
/*******************************************************************/
address ISPEXEC
"CONTROL ERRORS RETURN"
"VGET (EWSHLQ) PROFILE"
if ewshlq = "" then ewshlq = userid()".EWS"
parse upper arg vinit .
call clear_fields
vcustid = ""

call load_clusters
if vinit <> "" then do
  vcustid = left(vinit, 8)
  call lookup_key vcustid
end
do forever
  "TBDISPL VSTBL PANEL(EWSVSAM)"
  if rc >= 8 then leave
  do while ztdsels > 0
    if zsel = "B" | zsel = "S" then call browse_ksds strip(cldsn)
    if ztdsels > 1 then "TBDISPL VSTBL"
    else ztdsels = 0
  end
  zsel = " "
  parse upper var zcmd cmd arg1 .
  key = ""
  if cmd = "KEY" | cmd = "K" then key = arg1
  else if cmd <> "" & length(cmd) = 8 then key = cmd
  else if strip(vcustid) <> "" then key = strip(vcustid)
  if key <> "" then do
    vcustid = left(translate(key), 8)
    call lookup_key vcustid
  end
  else call load_clusters
  zcmd = ""
end
"TBEND VSTBL"
exit 0

clear_fields:
  vname = "-"; vcity = "-"; vemp = "-"; vage = "-"; vcscr = "-"
  vinc  = "-"; vstat = "-"; vprob = "-"; vtier = "-"; vpprob = "-"
  vcnt  = "-"; vasof = "-"; vfact = "-"; vmode = "-"
  vrawc = "(enter a customer ID above)"
  vraws = ""
  return

load_clusters:
  "TBEND VSTBL"
  "TBCREATE VSTBL NAMES(CLDSN CLTOT CLUPD CLCIS CLVOL CLSTAT) NOWRITE"
  call add_cluster ewshlq".CUSTKSDS"
  call add_cluster ewshlq".SCORKSDS"
  call add_cluster ewshlq".ALERTKS"
  "TBTOP VSTBL"
  return

add_cluster:
  parse arg dsn
  cldsn = left(dsn, 28)
  cltot = "-"; clupd = "-"; clcis = "-"; clvol = "-"; clstat = "MISSING"
  x = outtrap('lc.')
  address TSO "LISTCAT ENTRIES('"dsn"') ALL"
  lrc = rc
  x = outtrap('OFF')
  if lrc = 0 then do
    clstat = "ACTIVE"
    do i = 1 to lc.0
      ln = lc.i
      if pos("REC-TOTAL", ln) > 0 then
        cltot = right(lcval(ln, "REC-TOTAL"), 8)
      if pos("REC-UPDATED", ln) > 0 then
        clupd = right(lcval(ln, "REC-UPDATED"), 8)
      if pos("SPLITS-CI", ln) > 0 then
        clcis = right(lcval(ln, "SPLITS-CI"), 6)
      if pos("VOLSER", ln) > 0 then
        clvol = left(lcval(ln, "VOLSER"), 6)
    end
  end
  "TBADD VSTBL"
  return

lcval: procedure
  parse arg ln, tag
  p = pos(tag, ln)
  if p = 0 then return "-"
  return strip(word(substr(ln, p + length(tag)), 1), 'L', '-')

lookup_key:
  parse arg key
  call clear_fields
  if length(key) <> 8 | datatype(key, 'A') = 0 then do
    "SETMSG MSG(EWS002)"
    return
  end
  if try_cobol(key) = 0 then return
  vmode = "REXX/IDCAMS"
  vrawc = idcams_one(ewshlq".CUSTKSDS", key)
  vraws = idcams_one(ewshlq".SCORKSDS", key)
  if vrawc <> "" then call fmt_cust vrawc
  if vraws <> "" then call fmt_scor vraws
  if vrawc = "" & vraws = "" then "SETMSG MSG(EWS041)"
  else "SETMSG MSG(EWS040)"
  return

try_cobol:
  parse arg key
  c_ds = "'"ewshlq".CUSTKSDS'"
  s_ds = "'"ewshlq".SCORKSDS'"
  if sysdsn(c_ds) <> "OK" then return 8
  address TSO "ALLOC FI(CUSTKS) DA("c_ds") SHR REUSE"
  if rc <> 0 then return 8
  has_s = (sysdsn(s_ds) = "OK")
  if has_s then address TSO "ALLOC FI(SCOREKS) DA("s_ds") SHR REUSE"
  "VPUT (VCUSTID) SHARED"
  "SELECT PGM(EWSKSDSV)"
  src = rc
  address TSO "FREE FI(CUSTKS)"
  if has_s then address TSO "FREE FI(SCOREKS)"
  if src > 4 then return src
  "VGET (VNAME VCITY VEMP VAGE VCSCR VINC VSTAT",
       "VPROB VTIER VPPROB VCNT VASOF VFACT VRAWC VRAWS) SHARED"
  vmode = "COBOL/ISPLINK"
  if strip(vrawc) = "" & strip(vraws) = "" then "SETMSG MSG(EWS041)"
  else "SETMSG MSG(EWS040)"
  return 0

idcams_one: procedure
  parse arg dsn, key
  if sysdsn("'"dsn"'") <> "OK" then return ""
  in.1 = " PRINT INDATASET("dsn") FROMKEY("key") TOKEY("key") HEX"
  address TSO "ALLOC FI(AMSIN) NEW DELETE SPACE(1,1) TRACKS",
    "RECFM(F B) LRECL(80) UNIT(SYSALLDA)"
  address TSO "ALLOC FI(AMSOUT) NEW DELETE SPACE(1,1) TRACKS",
    "RECFM(V B A) LRECL(133) UNIT(SYSALLDA)"
  address TSO "EXECIO 1 DISKW AMSIN (STEM in. FINIS"
  address TSO "CALL *(IDCAMS) 'MARGINS(2 72)'"
  arc = rc
  address TSO "EXECIO * DISKR AMSOUT (STEM out. FINIS"
  address TSO "FREE FI(AMSIN AMSOUT)"
  if arc <> 0 then return ""
  hex = ""
  inkey = 0
  do i = 1 to out.0
    ln = strip(substr(out.i, 2))
    if pos("KEY OF RECORD", ln) > 0 then do
      inkey = 1; iterate
    end
    if pos("IDC0005I", ln) > 0 then leave
    if inkey & ln <> "" then hex = hex || space(ln, 0)
  end
  if hex = "" then return ""
  return x2c(hex)

fmt_cust:
  parse arg r
  vname = strip(substr(r, 9, 30))
  vcity = strip(substr(r, 39, 20))
  vemp  = substr(r, 59, 1)
  vage  = substr(r, 60, 3) + 0
  vinc  = format(substr(r, 63, 9) / 100, , 2)
  vcscr = substr(r, 72, 3) + 0
  vstat = substr(r, 83, 1)
  return

fmt_scor:
  parse arg r
  vasof  = substr(r, 9, 8)
  vprob  = format(substr(r, 17, 5) / 100, , 2)"%"
  vtier  = strip(substr(r, 22, 6))
  vfact  = strip(substr(r, 32, 30))
  vpprob = format(substr(r, 79, 5) / 100, , 2)"%"
  vcnt   = substr(r, 90, 4) + 0
  return

browse_ksds:
  parse arg dsn
  in.1 = " PRINT INDATASET("dsn") COUNT(200) HEX"
  address TSO "ALLOC FI(AMSIN) NEW DELETE SPACE(1,1) TRACKS",
    "RECFM(F B) LRECL(80) UNIT(SYSALLDA)"
  address TSO "ALLOC FI(AMSOUT) NEW DELETE SPACE(5,5) TRACKS",
    "RECFM(V B A) LRECL(133) UNIT(SYSALLDA)"
  address TSO "ALLOC FI(EWSKBR) NEW DELETE SPACE(5,5) TRACKS",
    "RECFM(F B) LRECL(100) UNIT(SYSALLDA)"
  address TSO "EXECIO 1 DISKW AMSIN (STEM in. FINIS"
  address TSO "CALL *(IDCAMS) 'MARGINS(2 72)'"
  address TSO "EXECIO * DISKR AMSOUT (STEM out. FINIS"
  k = 0; hex = ""
  do i = 1 to out.0
    ln = strip(substr(out.i, 2))
    if pos("KEY OF RECORD", ln) > 0 | pos("IDC0005I", ln) > 0 then do
      if hex <> "" then do
        k = k + 1; rec.k = left(x2c(hex), 100); hex = ""
      end
      iterate
    end
    if ln <> "" & pos("PRINT INDATASET", ln) = 0 then
      hex = hex || space(ln, 0)
  end
  if k > 0 then do
    address TSO "EXECIO "k" DISKW EWSKBR (STEM rec. FINIS"
    "LMINIT DATAID(DID) DDNAME(EWSKBR)"
    if rc = 0 then do
      "BROWSE DATAID("DID")"
      "LMFREE DATAID("DID")"
    end
  end
  address TSO "FREE FI(AMSIN AMSOUT EWSKBR)"
  return
