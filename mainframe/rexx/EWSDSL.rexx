/* REXX ************************************************************/
/* EWSDSL - OPTION 2: DATA SET LIST UTILITY (LMDINIT/LMDLIST)      */
/*   LINE CMDS: B=BROWSE  E=EDIT  C=COUNT  I=INFO                  */
/*   PRIMARY  : L <PATTERN>                                        */
/*******************************************************************/
address ISPEXEC
"CONTROL ERRORS RETURN"
"VGET (EWSHLQ) PROFILE"
if ewshlq = "" then ewshlq = userid()".EWS"
dspat = ewshlq".**"

call load_list
tdtop = 1
do forever
  "TBDISPL DSLST PANEL(EWSDSL) POSITION(CRP)"
  if rc >= 8 then leave
  parse upper var zcmd verb arg1 .
  if verb = "L" & arg1 <> "" then do
    dspat = strip(arg1, 'B', "'")
    call load_list
    tdtop = 1
    iterate
  end
  do while ztdsels > 0
    call handle_line
    if ztdsels > 1 then "TBDISPL DSLST"
    else ztdsels = 0
  end
  if zcmd = "" & verb = "" then nop
  zcmd = ""
end
"TBEND DSLST"
exit 0

load_list:
  "TBEND DSLST"
  "TBCREATE DSLST NAMES(DSN ORG RFM LRCL VOL) NOWRITE"
  "LMDINIT LISTID(LID) LEVEL("dspat")"
  dscnt = 0
  if rc = 0 then do
    do forever
      "LMDLIST LISTID("LID") OPTION(LIST) DATASET(DSN) STATS(YES)"
      if rc <> 0 then leave
      org  = left(zdlorg, 4)
      rfm  = left(zdlrecfm, 5)
      lrcl = right(strip(zdllrecl), 5)
      vol  = left(zdlvol, 6)
      "TBADD DSLST"
      dscnt = dscnt + 1
    end
    "LMDFREE LISTID("LID")"
  end
  "TBTOP DSLST"
  if dscnt = 0 then "SETMSG MSG(EWS013)"
  return

handle_line:
  ewstgt = strip(dsn)
  select
    when zsel = "B" then do
      "BROWSE DATASET('"ewstgt"')"
      if rc <= 4 then "SETMSG MSG(EWS010)"
      else "SETMSG MSG(EWS012)"
    end
    when zsel = "E" then do
      "EDIT DATASET('"ewstgt"')"
    end
    when zsel = "C" then do
      ewscnt = count_ds(ewstgt, strip(org))
      "SETMSG MSG(EWS011)"
    end
    when zsel = "I" then do
      call show_info ewstgt, strip(org)
    end
    otherwise nop
  end
  zsel = " "
  return

count_ds: procedure
  parse arg ds, dsorg
  if left(dsorg, 2) = "VS" then do
    x = outtrap('lc.')
    address TSO "LISTCAT ENTRIES('"ds"') ALL"
    x = outtrap('OFF')
    do i = 1 to lc.0
      p = pos('REC-TOTAL', lc.i)
      if p > 0 then
        return strip(word(substr(lc.i, p + 9), 1), 'L', '-') + 0
    end
    return 0
  end
  if left(dsorg, 2) = "PO" then do
    x = outtrap('lm.')
    address TSO "LISTDS '"ds"' MEMBERS"
    x = outtrap('OFF')
    return max(0, lm.0 - 6)
  end
  dd = "EWSC"random(1, 999)
  address TSO "ALLOC FI("dd") DA('"ds"') SHR REUSE"
  if rc <> 0 then return 0
  n = 0
  do forever
    address TSO "EXECIO 2000 DISKR "dd" (STEM r."
    erc = rc
    n = n + r.0
    if erc <> 0 then leave
  end
  address TSO "EXECIO 0 DISKR "dd" (FINIS"
  address TSO "FREE FI("dd")"
  return n

show_info:
  parse arg idsn, dorg
  x = listdsi("'"idsn"'")
  idsorg = sysdsorg
  irecfm = sysrecfm
  ilrecl = syslrecl
  iblkSz = sysblksize
  ivol   = sysvolume
  iunit  = sysunit
  ialloc = sysprimary sysunits
  iused  = sysused
  iext   = sysextents
  icdate = syscreate
  irdate = sysrefdate
  imemb  = sysmembers
  irecs  = count_ds(idsn, dorg)
  "ADDPOP ROW(4) COLUMN(8)"
  "DISPLAY PANEL(EWSDSI)"
  "REMPOP"
  return
