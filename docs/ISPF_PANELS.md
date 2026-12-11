# Native Mainframe ISPF Panel Application (`EWS` on z/OS)

> **Update (2026-12-02):** options **9** (simulated bank) and **A** (alert center), the alert settings in option 0, the capability probe in option 1 and the installer / IVP are described in [MAINFRAME_NATIVE.md](MAINFRAME_NATIVE.md). The ML Bridge (off-host scoring from option 4) was removed: scoring now runs in COBOL on z/OS. Fixes found by `EWSIVP` on z/OS: field `CONFTITLE` was 9 characters (now `CONFTTL`), `VER(...,ALPHANUM)` is not an ISPF type (now `INCLUDE,ALPHA,NUM`), duplicate fields on `EWSPRIM`/`EWSJQUE`, two pop-ups wider than their window, skeletons broken by File Tailoring's `<|>!` characters (now `)DEFAULT )&?^{~}`), and `EWSKSDSV` did not compile (literal `ISPLINK` arguments).

This document describes the native **IBM z/OS ISPF Dialog Manager** implementation that replaces the Python Textual TUI (`earlier_python_implementation/tui/`) for mainframe operations, and explains the purpose of **every mainframe-related file** created for it.

## 1. Overview & How to Launch

Instead of simulating a 3270 console locally in Python, the native ISPF application runs directly inside **TSO/E + ISPF** on **IBM z/OS 3.1** and is accessed with any **TN3270 terminal emulator** (`c3270`/`x3270` on Linux, or `CryptoTerm` via `CryptoTerm_Setup.exe` on Windows).
qh
### Deployment from Local Machine
File Tailoring replaces `&SYSUID` in the skeletons with an ISPF variable, so every controller that submits a skeleton sets `sysuid = userid()` first (without it the JCL would read `DSN=.EWS...`).

All ISPF libraries are registered in [`earlier_python_implementation/pipeline/config.py`](../earlier_python_implementation/pipeline/config.py) (`Names`) and deployed automatically by [`earlier_python_implementation/pipeline/actions.py`](../earlier_python_implementation/pipeline/actions.py):
- `setup` (or `upload_sources`) allocates `&SYSUID..EWS.PANELS`, `EWS.MSGS`, `EWS.SKELS`, and `EWS.TABLES` (`FB 80` PDS-E) and uploads all members.
- `compile` (and `setup`) submits [`EWSCOMP.jcl`](../mainframe/jcl/EWSCOMP.jcl), compiling [`EWSKSDSV.cbl`](../mainframe/cobol/EWSKSDSV.cbl) into `&SYSUID..LOAD(EWSKSDSV)`.

### Launching in TSO / ISPF
From TSO `READY` or ISPF Option `6` (Command):

```text
EX 'Z72230.EWS.REXX(EWSSTART)'
```

`EWSSTART` uses dynamic `ISPEXEC LIBDEF` and `TSO ALTLIB` stacking, so **no system `LOGON PROC` modification is required**.

### Off-Host ML Scoring Bridge
`XGBoost` training and `SHAP` inference remain in Python (`earlier_python_implementation/ml/`). In Option `4` (`EWSPIPE`), action `3` (`SCORE`) optionally triggers the FastAPI backend (`POST /actions/run_batch`) from z/OS USS using `curl` via `BPXWUNIX` if `ML Bridge URL` is configured in Option `0` (`EWSCFG`). Otherwise, ISPF manages all mainframe steps (`EWSCOMP`, `EWSBATCH`, `EWSRPTJ`, `SDSF`, `DSLIST`, `REPORTS`, `VSAM`) while the FastAPI/Next.js tier handles ML training/scoring.

---

## 2. z/OS Libraries Created & Updated

| Local Folder | z/OS Library | DDNAME | RECFM / LRECL | Role |
|---|---|---|---|---|
| `mainframe/panels/` | `&SYSUID..EWS.PANELS` | `ISPPLIB` | `FB 80` | 15 native ISPF panel definitions (menus, tables, popups, help) |
| `mainframe/msgs/` | `&SYSUID..EWS.MSGS` | `ISPMLIB` | `FB 80` | ISPF short/long messages (`EWS000`–`EWS051`), one member per ten IDs |
| `mainframe/skels/` | `&SYSUID..EWS.SKELS` | `ISPSLIB` | `FB 80` | ISPF File Tailoring JCL skeletons (`EWSCOMP`, `EWSBATCH`, `EWSRPTJ`) |
| *(allocated empty)* | `&SYSUID..EWS.TABLES` | `ISPTLIB` / `ISPTABL` | `FB 80` | Persistent ISPF table/profile library |
| `mainframe/rexx/` | `&SYSUID..EWS.REXX` | `SYSEXEC` | `FB 80` | REXX ISPF dialog controllers (`EWSRECON` is now COBOL) |
| `mainframe/cobol/` | `&SYSUID..CBL` | `ISPLLIB` (`LOAD`) | `FB 80` / `U` | `EWSKSDSV.cbl` COBOL `ISPLINK` VSAM KSDS lookup subprogram |
| `mainframe/jcl/` | `&SYSUID..EWS.JCL` | — | `FB 80` | Updated `EWSCOMP.jcl` to compile and link `EWSKSDSV` |

---

## 3. Detailed File-by-File Reference

### 3.1 ISPF Panels (`mainframe/panels/` → `&SYSUID..EWS.PANELS`)

Every panel uses standard ISPF sections (`)ATTR`, `)BODY`, optional `)MODEL`, `)INIT`, `)PROC`, `)END`) and fits within 79 body columns so it renders cleanly on standard 24×80 (3270 Model 2) terminals.

| File | z/OS Member | Replaces TUI | Purpose & Behavior |
|---|---|---|---|
| [`EWSPRIM`](../mainframe/panels/EWSPRIM) | `EWS.PANELS(EWSPRIM)` | `MainMenu` | **Primary Option Menu.** Displays options `0`–`8` and `X`, current `ZUSER`, `ZJDATE`, `ZTIME`, `ZSYSID`, `EWSHLQ`, `EWSASOF`, and `EWSLAST`. Uses `ZSEL = TRANS(...)` to route to `EWSCFG` or REXX controllers (`CMD(%...)`), and binds PF1 to `EWSTUTOR`. |
| [`EWSCFG`](../mainframe/panels/EWSCFG) | `EWS.PANELS(EWSCFG)` | `LogonScreen` (settings part) | **Option 0 — Configuration & Profile.** Edits and validates (`VER`) `EWSHLQ` (`DSNAME`), `EWSASOF` (8 digits), `EWSMODE` (`SCORE`/`TRAIN`), `EWSJCLS` (JES2 class), and `EWSAPI` (optional ML Bridge URL), saving them to the ISPF `PROFILE` pool (`VPUT`). |
| [`EWSSYS`](../mainframe/panels/EWSSYS) | `EWS.PANELS(EWSSYS)` | `ConnScreen` | **Option 1 — System & Environment Monitor.** Displays MVS/TSO/ISPF system variables (`SYSNAME`, `SYSPLEX`, `SYSOPSYS`, `ZISPFV`), `SYSDSN` checks for the EWS libraries, `PARMLIB`, `CONTACT` and the VSAM clusters, and the last capability probe. Commands `PROBE` (run `EWSPROBE`), `PROBEJ` (probe + batch job `EWSPROBJ`) and `DEFS` (submit `EWSDEFS`). No Python agent or ML Bridge any more. |
| [`EWSDSL`](../mainframe/panels/EWSDSL) | `EWS.PANELS(EWSDSL)` | `DslistScreen` | **Option 2 — Data Set List Utility.** Scrollable `)MODEL` table driven by `EWSDLS`/`EWSDSL` displaying `DSN`, `ORG`, `RECFM`, `LRECL`, and `VOLSER`. Supports line commands `B` (Browse), `E` (Edit), `C` (Count records), `I` (Info), and primary command `L <pattern>`. |
| [`EWSDSI`](../mainframe/panels/EWSDSI) | `EWS.PANELS(EWSDSI)` | `DslistScreen` info | **Data Set Information Pop-Up (`WINDOW(62,14)`).** Displayed via `ADDPOP` when line command `I` is entered on `EWSDSL`; shows `LISTDSI` attributes (allocation, used space, extents, creation/reference dates, member/record counts). |
| [`EWSJQUE`](../mainframe/panels/EWSJQUE) | `EWS.PANELS(EWSJQUE)` | `SdsfScreen` | **Option 3 — SDSF Job Queue.** Scrollable `)MODEL` table of JES2 jobs (`JOBNAME`, `JOBID`, `OWNER`, `QUEUE`, `CLASS`, `RETCODE`, `PHASE`) with `PRE`/`OWNER` filters and line commands `S` (Steps & Spool), `P` (Purge), and `J` (launch native IBM SDSF `ISFISP`). |
| [`EWSJSTEP`](../mainframe/panels/EWSJSTEP) | `EWS.PANELS(EWSJSTEP)` | `JobScreen` | **Job Steps & Spool DDs.** Displays the job's step return-code summary parsed from `JESYSMSG` (`JFLOW`) and a `)MODEL` table of spool DD allocations (`STEPNAME`, `PROCSTEP`, `DDNAME`, `RECORDS`). Line command `B`/`S` opens the spool DD in `ISFBROWSE`. |
| [`EWSPIPE`](../mainframe/panels/EWSPIPE) | `EWS.PANELS(EWSPIPE)` | `PipelineScreen` | **Option 4 — Batch Pipeline & JCL Submission.** Provides actions `1 COMPILE`, `2 BATCH`, `3 SCORE` (ML Bridge), `4 REPORT`, and `5 RUNALL`, paired with a live `)MODEL` table of recent `EWS*` jobs from SDSF. |
| [`EWSPIPEP`](../mainframe/panels/EWSPIPEP) | `EWS.PANELS(EWSPIPEP)` | `PipelineScreen` form | **Batch Parameters Pop-Up (`WINDOW(58,12)`).** Displayed via `ADDPOP` before `EWSBATCH` submission; validates `PASOF` (8-digit date), `PMODE` (`SCORE`/`TRAIN`), and `PCLS` (JES2 class) used by ISPF File Tailoring. |
| [`EWSLOG`](../mainframe/panels/EWSLOG) | `EWS.PANELS(EWSLOG)` | `SyslogScreen` | **Option 5 — Operator Audit & System Log.** Scrollable `)MODEL` table reading either `&EWSHLQ..OPLOG` or z/OS `SYSLOG` (via SDSF `ISFLOG`). Supports primary filter commands `ERR`, `ALL`, `SYSLOG`, and `OPLOG`. |
| [`EWSCMD`](../mainframe/panels/EWSCMD) | `EWS.PANELS(EWSCMD)` | `ShellScreen` | **Option 6 — z/OS Command Shell.** Case-sensitive (`CAPS(OFF)`) command input supporting `TSO <cmd>`, `/<console cmd>`, and USS/ZOAU shell commands, displaying the last channel, return code, and line count while opening output in native `ISPF BROWSE`. |
| [`EWSRPTV`](../mainframe/panels/EWSRPTV) | `EWS.PANELS(EWSRPTV)` | `ReportsScreen` | **Option 7 — Batch Reports & Reconciliation.** Displays `RUNCTL` metadata (`ASOF`, `MODE`, `STATUS`, `FEATURES`) and a `)MODEL` table combining `RUNCTL` checks with grouped `REJECTS`/`EXCEPT` counts. Commands `RPT`, `REJ`, and `EXC` open full datasets in `ISPF BROWSE`. |
| [`EWSVSAM`](../mainframe/panels/EWSVSAM) | `EWS.PANELS(EWSVSAM)` | `VsamScreen` | **Option 8 — VSAM KSDS Clusters & Keyed Inspector.** Displays `LISTCAT` statistics in a `)MODEL` table (`B` browses cluster records) and an interactive `VCUSTID` lookup section showing decoded `CUSTKSDS` + `SCORKSDS` fields and both 100-byte raw records. |
| [`EWSCONF`](../mainframe/panels/EWSCONF) | `EWS.PANELS(EWSCONF)` | `ConfirmDialog` | **Confirmation Pop-Up (`WINDOW(56,10)`).** Reusable `YES`/`NO` prompt displayed via `ADDPOP` before destructive operations (such as purging a job in `EWSJQUE`). |
| [`EWSTUTOR`](../mainframe/panels/EWSTUTOR) | `EWS.PANELS(EWSTUTOR)` | Panel help dialogs | **PF1 Help Panel.** Concise ISPF tutorial documenting keyboard shortcuts, `=N` jump syntax, and options `0`–`8`. |

---

### 3.2 ISPF Messages (`mainframe/msgs/` → `&SYSUID..EWS.MSGS`)

| File | z/OS Member | Purpose |
|---|---|---|
| [`EWS00`](../mainframe/msgs/EWS00) … [`EWS05`](../mainframe/msgs/EWS05) | `EWS.MSGS(EWS00)` … `(EWS05)` | ISPF short/long message pairs with `.ALARM=YES/NO` and variable substitution (`&EWSHLQ`, `&EWSTGT`, `&EWSCNT`, `&VCUSTID`, `&ECHAN`, `&ERC`, etc.). ISPF looks up message `EWSnnn` in member `EWSnn` (the ID without its last digit), so `EWS020` must live in `EWS02`; `tests/test_ispf.py` enforces this. `EWS05` holds the capability-probe messages. |

---

### 3.3 ISPF File Tailoring Skeletons (`mainframe/skels/` → `&SYSUID..EWS.SKELS`)

| File | z/OS Member | Purpose |
|---|---|---|
| [`EWSCOMP`](../mainframe/skels/EWSCOMP) | `EWS.SKELS(EWSCOMP)` | File Tailoring skeleton for compiling all 6 COBOL programs (including `EWSKSDSV`) via `IGYWCL`, substituting `&PCLS` on the `JOB` card. |
| [`EWSBATCH`](../mainframe/skels/EWSBATCH) | `EWS.SKELS(EWSBATCH)` | File Tailoring skeleton for the 11-step `EWSBATCH` pipeline, substituting `&PCLS`, `&PASOF`, and `&PMODE` directly into `EWSMATCH` (`PARM='&PASOF.&PMODE'`) and the COBOL `EWSRECON` (`PARM='&PASOF &PMODE'`). |
| [`EWSRPTJ`](../mainframe/skels/EWSRPTJ) | `EWS.SKELS(EWSRPTJ)` | File Tailoring skeleton for `EWSRPTJ` (`SCORKSDS` define/update via `EWSSUPD`, `SRTSCORE` sort, and `EWSRPT` report generation), substituting `&PCLS`. |

---

### 3.4 REXX Dialog Controllers (`mainframe/rexx/` → `&SYSUID..EWS.REXX`)

All REXX execs adhere to `<= 72` columns and pure ASCII encoding (validated by `tests/test_layouts.py`).

| File | z/OS Member | Key ISPF / z/OS Services Used | Role |
|---|---|---|---|
| [`EWSSTART.rexx`](../mainframe/rexx/EWSSTART.rexx) | `EWS.REXX(EWSSTART)` | `LIBDEF` (`STACK`), `ALTLIB`, `VGET`/`VPUT PROFILE`, `SELECT PANEL(EWSPRIM) NEWAPPL(EWS)` | Entrypoint launcher. Allocates all EWS ISPF libraries dynamically, initializes profile defaults, opens `EWSPRIM`, and cleans up `LIBDEF`/`ALTLIB` on exit. |
| [`EWSSYS.rexx`](../mainframe/rexx/EWSSYS.rexx) | `EWS.REXX(EWSSYS)` | `MVSVAR`, `SYSDSN`, `SELECT CMD(%EWSPROBE)`, `FTINCL EWSDEFS`, `DISPLAY` | Controller for Option `1` (`EWSSYS`). Collects z/OS environment status, checks dataset allocation, shows the probe results and submits `EWSDEFS`. |
| [`EWSPROBE.rexx`](../mainframe/rexx/EWSPROBE.rexx) | `EWS.REXX(EWSPROBE)` | `ISFEXEC DA`, `ISFSLASH 'D A,CSSMTP'`, `SEND`, `BPXWUNIX uname`, `EXECIO`, `FTINCL EWSPROBJ` | Phase 0 capability probe: SDSF REXX, CSSMTP, MQ / CICS regions, TSO SEND, USS, email settings from `PARMLIB(ALERTCFG)`. Saves results to the profile and `PARMLIB(PROBE)`; with `JOB` also submits `EWSPROBJ`. |
| [`EWSDSL.rexx`](../mainframe/rexx/EWSDSL.rexx) | `EWS.REXX(EWSDSL)` | `LMDINIT`, `LMDLIST`, `TBCREATE`/`TBDISPL`, `BROWSE`, `EDIT`, `LISTDSI`, `EXECIO`, `OUTTRAP` + `LISTCAT` | Controller for Option `2` (`EWSDSL`). Lists cataloged `&EWSHLQ..**` datasets, handles `B`/`E`/`C`/`I` line commands, and drives the `EWSDSI` popup. |
| [`EWSJQUE.rexx`](../mainframe/rexx/EWSJQUE.rexx) | `EWS.REXX(EWSJQUE)` | `ISFCALLS`, `ISFEXEC ST`, `ISFACT`, `ISFBROWSE`, `TBDISPL`, `ADDPOP` (`EWSCONF`), `SELECT PGM(ISFISP)` | Controller for Option `3` (`EWSJQUE` & `EWSJSTEP`). Lists `EWS*` jobs, extracts step return codes from `JESYSMSG` (`IEF142I`), opens spool files via `ISFBROWSE`, and purges jobs after confirmation. |
| [`EWSPIPE.rexx`](../mainframe/rexx/EWSPIPE.rexx) | `EWS.REXX(EWSPIPE)` | `FTOPEN TEMP`, `FTINCL`, `FTCLOSE`, `VGET ZTEMPF`, `TSO SUBMIT`, `ISFEXEC ST`, `BPXWUNIX` (`curl`), `EXECIO DISKW` | Controller for Option `4` (`EWSPIPE`). Prompts parameters via `EWSPIPEP`, tailors and submits JCL skeletons, writes audit records to `&EWSHLQ..OPLOG`, and optionally invokes the off-host ML scoring API. |
| [`EWSLOG.rexx`](../mainframe/rexx/EWSLOG.rexx) | `EWS.REXX(EWSLOG)` | `EXECIO DISKR`, `ISFCALLS`, `ISFLOG READ TYPE(SYSLOG)`, `TBCREATE`/`TBDISPL` | Controller for Option `5` (`EWSLOG`). Displays `&EWSHLQ..OPLOG` or live MVS `SYSLOG` with `ERR`/`ALL` filtering. |
| [`EWSCMD.rexx`](../mainframe/rexx/EWSCMD.rexx) | `EWS.REXX(EWSCMD)` | `OUTTRAP` + `ADDRESS TSO`, `BPXWUNIX` (`opercmd` / USS shell + ZOAU `PATH`), `LMINIT`, `BROWSE` | Controller for Option `6` (`EWSCMD`). Executes TSO, operator console (`/`), or USS/ZOAU commands, writes output to a temporary `VB 255` dataset, and opens it in `ISPF BROWSE`. |
| [`EWSRPTV.rexx`](../mainframe/rexx/EWSRPTV.rexx) | `EWS.REXX(EWSRPTV)` | `EXECIO DISKR`, `TBCREATE`/`TBDISPL`, `BROWSE` | Controller for Option `7` (`EWSRPTV`). Summarizes `RUNCTL` checks plus `REJECTS` and `EXCEPT` reason counts, and browses `RISKRPT`, `REJECTS`, and `EXCEPT`. |
| [`EWSVSAM.rexx`](../mainframe/rexx/EWSVSAM.rexx) | `EWS.REXX(EWSVSAM)` | `OUTTRAP` + `LISTCAT`, `SELECT PGM(EWSKSDSV)`, `CALL *(IDCAMS)`, `X2C()`, `LMINIT` + `BROWSE` | Controller for Option `8` (`EWSVSAM`). Displays `LISTCAT` cluster stats, invokes COBOL `EWSKSDSV` (with automatic `IDCAMS PRINT ... HEX` + `X2C` fallback), and browses cluster records in key order. |

*(`STEP090` of `EWSBATCH` is the COBOL program [`EWSRECON`](../mainframe/cobol/EWSRECON.cbl); it replaced the REXX exec.)*

---

### 3.5 COBOL & JCL Additions (`mainframe/cobol/`, `mainframe/jcl/`)

| File | z/OS Target | Purpose |
|---|---|---|
| [`EWSKSDSV.cbl`](../mainframe/cobol/EWSKSDSV.cbl) | `&SYSUID..CBL(EWSKSDSV)` → `&SYSUID..LOAD(EWSKSDSV)` | Native Enterprise COBOL 6.5 ISPF dialog subprogram (`CBL DYNAM` for dynamic `ISPLINK` resolution). Reads `VCUSTID` from ISPF via `ISPLINK VCOPY`, performs random keyed `READ` against `CUSTKS` (`CUSTKSDS`, `CUSTREC`) and `SCOREKS` (`SCORKSDS`, `SCOREVS`), formats display fields, and pushes all variables + raw 100-byte records back via `ISPLINK VREPLACE`. |
| [`EWSCOMP.jcl`](../mainframe/jcl/EWSCOMP.jcl) | `&SYSUID..EWS.JCL(EWSCOMP)` | Updated with step `CKSDSV EXEC IGYWCL,SRC=EWSKSDSV` so `setup` and `compile` automatically compile and link `EWSKSDSV`. |

---

### 3.6 Python Pipeline & Test Integration

* **[`earlier_python_implementation/pipeline/config.py`](../earlier_python_implementation/pipeline/config.py):** Added `PANELS`, `MSGS`, `SKELS`, and `TABLES` properties and library descriptors to `Names` (all qualifiers $\le 8$ characters).
* **[`earlier_python_implementation/pipeline/actions.py`](../earlier_python_implementation/pipeline/actions.py):** Added `"EWSKSDSV"` to `PROGRAMS`, added `"panels"`, `"msgs"`, and `"skels"` to `SOURCE_STEPS` and `upload_sources()`, and added the four ISPF libraries to the preserved `keep` set in `reset_data()`.
* **[`tests/test_layouts.py`](../earlier_python_implementation/tests/test_layouts.py) & [`tests/test_ispf.py`](../tests/test_ispf.py):** Enforced `<= 80` column + ASCII checks for `panels`, `msgs`, and `skels`, `<= 79` column `)BODY` checks for 3270 Model 2 compatibility, cross-referenced panel/message/REXX/skeleton names, and verified pipeline integration (`52 passed` total).
