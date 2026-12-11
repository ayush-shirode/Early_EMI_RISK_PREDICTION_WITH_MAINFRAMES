/* REXX ************************************************************/
/* EWSSYS - OPTION 1: Z/OS ENVIRONMENT, DATASETS, NATIVE PROBE     */
/*   REFRESH  RECHECK SYSTEM VARIABLES AND DATA SETS               */
/*   PROBE    RUN EWSPROBE (SDSF, CSSMTP, MQ, CICS, SEND, USS)     */
/*   PROBEJ   PROBE + SUBMIT BATCH PROBE JOB EWSPROBJ              */
/*   DEFS     SUBMIT EWSDEFS (NEW DATA SETS, GDG BASES, ALERTKS)   */
/*******************************************************************/
address ISPEXEC
"CONTROL ERRORS RETURN"
"VGET (EWSHLQ EWSJCLS) PROFILE"
if ewshlq  = "" then ewshlq  = userid()".EWS"
if ewsjcls = "" then ewsjcls = "7"

call gather
do forever
  "DISPLAY PANEL(EWSSYS)"
  if rc >= 8 then leave
  parse upper var zcmd verb rest
  zcmd = ""
  select
    when verb = "PROBE"  then "SELECT CMD(%EWSPROBE)"
    when verb = "PROBEJ" then "SELECT CMD(%EWSPROBE JOB)"
    when verb = "DEFS"   then call sub_defs
    otherwise nop
  end
  call gather
end
exit 0

gather:
  sysname = mvsvar('SYSNAME')
  sysplex = mvsvar('SYSPLEX')
  zosrel  = mvsvar('SYSOPSYS')
  "VGET (ZISPFV) SHARED"
  uid = userid()
  stjcl   = chkds("'"ewshlq".JCL'")
  stcpy   = chkds("'"ewshlq".CPY'")
  stcntl  = chkds("'"ewshlq".CNTL'")
  strexx  = chkds("'"ewshlq".REXX'")
  stcbl   = chkds("'"uid".CBL'")
  stload  = chkds("'"uid".LOAD'")
  stpan   = chkds("'"ewshlq".PANELS'")
  stparm  = chkds("'"ewshlq".PARMLIB'")
  stcont  = chkds("'"ewshlq".CONTACT'")
  stcustk = chkds("'"ewshlq".CUSTKSDS'")
  stscork = chkds("'"ewshlq".SCORKSDS'")
  stalrtk = chkds("'"ewshlq".ALERTKS'")
  "VGET (PRBDATE PRBSDSF PRBSMTP PRBSEND PRBMQ PRBCICS PRBMAIL",
    "PRBUSS) PROFILE"
  if prbdate = "" then prbdate = "NEVER - ENTER PROBE"
  return

chkds: procedure
  parse arg dsn
  if sysdsn(dsn) = "OK" then return "OK"
  return "MISSING"

sub_defs:
  sysuid = userid()
  pcls   = ewsjcls
  "FTOPEN TEMP"
  if rc <> 0 then return
  "FTINCL EWSDEFS"
  "FTCLOSE"
  "VGET (ZTEMPF) SHARED"
  x = outtrap('sub.')
  address TSO "SUBMIT '"ztempf"'"
  x = outtrap('OFF')
  ewsmsg = ""
  do i = 1 to sub.0
    if pos("SUBMITTED", sub.i) > 0 then ewsmsg = strip(sub.i)
  end
  ewsjnam = "EWSDEFS"
  "SETMSG MSG(EWS020)"
  return
