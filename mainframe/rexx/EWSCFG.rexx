/* REXX ************************************************************/
/* EWSCFG - OPTION 0: ISPF PROFILE + ALERT SETTINGS                */
/*   PROFILE : EWSHLQ EWSASOF EWSMODE EWSJCLS (ISPF PROFILE POOL)  */
/*   ALERTS  : &EWSHLQ..PARMLIB(ALERTCFG), KEYWORD=VALUE LINES,    */
/*             READ BY EWSSCORE / EWSALERT / EWSTRAIN IN BATCH.    */
/*             ONLY THE KEYWORDS ON THE PANEL ARE CHANGED; OTHER   */
/*             LINES AND COMMENTS OF THE MEMBER ARE KEPT.          */
/*******************************************************************/
address ISPEXEC
"CONTROL ERRORS RETURN"
"VGET (EWSHLQ EWSASOF EWSMODE EWSJCLS) PROFILE"
if ewshlq = "" then ewshlq = userid()".EWS"
member = "'"ewshlq".PARMLIB(ALERTCFG)'"

call read_cfg
aemail = cfg("EMAIL", "N")
asend  = cfg("SEND", "Y")
awto   = cfg("WTO", "Y")
aovr   = cfg("OVERRIDE", "Y")
ato    = cfg("ALERTTO", "CHANGE.ME@EXAMPLE.COM")
afrom  = cfg("MAILFROM", "EWS-ALERTS@EXAMPLE.COM")
ahigh  = cfg("HIGHPROB", "0.60")
amed   = cfg("MEDPROB", "0.30")
ajump  = cfg("JUMP", "0.15")
adue   = cfg("DUEDAYS", "3")
acool  = cfg("COOLDOWN", "7")
arm    = cfg("RMUSER", "")

parse upper arg action .
if action = "STATUS" then do          /* USED BY EWSIVP IN BATCH */
  say "EWSCFG EMAIL" aemail "SEND" asend "WTO" awto "OVERRIDE" aovr,
      "TO" ato
  say "EWSCFG HIGH" ahigh "MEDIUM" amed "JUMP" ajump "DUE" adue,
      "COOLDOWN" acool "RM" arm
  say "EWSCFG CHECK" word(check() "OK", 1)
  exit 0
end
do forever
  "DISPLAY PANEL(EWSCFG)"
  if rc >= 8 then exit 0
  ewsmsg = check()
  if ewsmsg = "" then leave
  "SETMSG MSG(EWS065)"
end

"VPUT (EWSHLQ EWSASOF EWSMODE EWSJCLS) PROFILE"
member = "'"ewshlq".PARMLIB(ALERTCFG)'"
call set_cfg "EMAIL",    aemail
call set_cfg "SEND",     asend
call set_cfg "WTO",      awto
call set_cfg "OVERRIDE", aovr
call set_cfg "ALERTTO",  strip(ato)
call set_cfg "MAILFROM", strip(afrom)
call set_cfg "HIGHPROB", strip(ahigh)
call set_cfg "MEDPROB",  strip(amed)
call set_cfg "JUMP",     strip(ajump)
call set_cfg "DUEDAYS",  strip(adue)
call set_cfg "COOLDOWN", strip(acool)
call set_cfg "RMUSER",   strip(arm)
ewsmsg = write_cfg()
"SETMSG MSG(EWS074)"
exit 0

/* RULES THE PANEL VER STATEMENTS CANNOT EXPRESS */
check:
  if ahigh <= 0 | ahigh >= 1 | amed <= 0 | amed >= 1 then
    return "HIGH and MEDIUM must be probabilities between 0 and 1."
  if amed >= ahigh then
    return "MEDIUM must be lower than HIGH."
  if ajump <= 0 | ajump >= 1 then
    return "Jump must be between 0 and 1."
  if aemail = "Y" & pos("@", ato) = 0 & aovr = "Y" then
    return "Set a test inbox before switching email on."
  if adue > 28 | acool > 365 then
    return "Due in days must be 0-28 and cool-down 0-365."
  return ""

/* THE MEMBER IN STEM LN., KEYWORD POSITIONS IN KEY. */
read_cfg:
  ln.0 = 0
  if sysdsn(member) <> "OK" then return
  address TSO "ALLOC FI(EWSCFGD) DA("member") SHR REUSE"
  if rc <> 0 then return
  address TSO "EXECIO * DISKR EWSCFGD (STEM ln. FINIS"
  address TSO "FREE FI(EWSCFGD)"
  return

cfg: procedure expose ln.
  parse arg key, default
  do i = 1 to ln.0
    l = strip(ln.i)
    if left(l, 1) = "*" then iterate
    parse var l k "=" v
    if translate(strip(k)) = key then return strip(v)
  end
  return default

set_cfg: procedure expose ln.
  parse arg key, val
  do i = 1 to ln.0
    l = strip(ln.i)
    if left(l, 1) = "*" then iterate
    parse var l k "=" .
    if translate(strip(k)) = key then do
      ln.i = key"="val
      return
    end
  end
  n = ln.0 + 1
  ln.n = key"="val
  ln.0 = n
  return

write_cfg:
  if sysdsn("'"ewshlq".PARMLIB'") <> "OK" then
    return "PARMLIB MISSING - RUN DEFS IN OPTION 1"
  address TSO "ALLOC FI(EWSCFGD) DA("member") SHR REUSE"
  if rc <> 0 then return "ALLOC RC="rc
  address TSO "EXECIO" ln.0 "DISKW EWSCFGD (STEM ln. FINIS"
  wrc = rc
  address TSO "FREE FI(EWSCFGD)"
  return ln.0 "LINES, RC="wrc
