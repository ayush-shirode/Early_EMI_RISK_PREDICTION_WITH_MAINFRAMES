# Implementation Plan: Mainframe-Native EWS (Simulation, Scoring, Alerts)

**Status:** approved 2026-12-02. Phases 0-8 implemented and run on IBM Z Xplore (section 7). Phase 9 (MQ, CICS, Db2, RACF) open. Scaled down on 2026-12-02 after a resource notice from IBM Z Xplore (see MAINFRAME_NATIVE.md section 10). The user guide is [MAINFRAME_NATIVE.md](MAINFRAME_NATIVE.md).
**Goal:** run the whole Early Warning System on z/OS: input, processing and output.
Data is **simulated on the mainframe** day by day, scored by **COBOL**, and customers
at risk are **alerted through mainframe technology** (CSSMTP email, TSO SEND, console WTO).
Operators drive everything from the **ISPF application** (`EWSSTART`) in a 3270 emulator.

**Not used at run time:** Python, z/OSMF, Zowe, FastAPI, Next.js, `ewsagent.py`.
The existing Python and web parts stay in the repository as an optional *legacy / off-host* path.

---

## 1. Decisions taken (change any before approval)

| # | Topic | Decision |
|---|---|---|
| D1 | Scoring | **Logistic regression trained and scored in COBOL** (`EWSTRAIN`, `EWSSCORE`), with 3 reason codes per customer in place of SHAP. XGBoost stays as an optional off-host comparison. |
| D2 | Data generator | **COBOL** (`EWSGEN` for the starting population, `EWSTICK` for each simulated day), seeded with `FUNCTION RANDOM` so runs can be repeated. |
| D3 | Alerts | Alert **outbox** first, then delivery channels: **CSSMTP email** (if available), **TSO SEND** to the relationship manager, **console WTO**. IBM MQ is optional and off. |
| D4 | Safety | The simulator generates only `@example.com` addresses. An `ALERTTO` override sends **every** email to one test inbox. Customers without consent are never emailed. |
| D5 | Frontend | **ISPF only.** New Option `9` (Simulator) and Option `A` (Alert Center). CICS is optional, later, and only if a region is available. |
| D6 | Getting code onto z/OS | **One installer file**: a JCL job with in-stream `IEBUPDTE` steps, built locally by a shell script, transferred once with **IND$FILE (x3270)** or **FTP**, then submitted from ISPF. |
| D7 | Existing record layouts | **Unchanged.** `EWSVCUST`, `EWSVLOAN`, `EWSMATCH`, `EWSSUPD`, `EWSRPT` and `EWSRECON` keep working. The 10 spare bytes in `SCOREREC` hold the three reason codes. |

---

## 2. Target architecture

```
 3270 emulator ──► ISPF  EWSSTART / EWSPRIM
                    │  0 Config   4 Pipeline   9 Simulator   A Alert Center ...
                    ▼  (File Tailoring + SUBMIT)
 ┌────────────────────────── once ──────────────────────────┐
 │ EWSINST  allocate libs, unpack members (IEBUPDTE)         │
 │ EWSCOMP  compile all COBOL                                │
 │ EWSINIT  define GDGs + VSAM, EWSGEN seeds 18 months       │
 │ EWSTRNJ  EWSMATCH TRAIN ─► EWSTRAIN ─► PARMLIB(MODEL)     │
 └───────────────────────────────────────────────────────────┘
 ┌───────────── EWSDAILY: one simulated business day ────────┐
 │ STEP010 EWSTICK   advance clock, post today's EMI/salary/ │
 │                   bounces, apply SCENARIO shocks          │
 │ STEP020 SORT/MERGE today's events into REPAYHST/TXNSUMM   │
 │ STEP030-070  existing validate + VSAM + EWSMATCH SCORE    │
 │ STEP080 EWSSCORE  probability, tier, action, reasons      │
 │ STEP090 EWSSUPD   update SCORKSDS (prev tier, history)    │
 │ STEP100 EWSALERT  choose who to alert, cool-down, outbox  │
 │ STEP110 EWSMAIL   outbox ─► SYSOUT=(B,CSSMTP)  (email)    │
 │ STEP120 TSO SEND / WTO for the relationship manager       │
 │ STEP130 EWSRPT + EWSRECON  report and reconciliation      │
 └───────────────────────────────────────────────────────────┘
 EWSRUN.rexx: submit day N, wait (SDSF REXX), check RC, submit day N+1
```

---

## 3. Phases

Each phase ends with something that runs on z/OS and can be checked from ISPF.

### Phase 0: Check what the system has (`EWSPROBE.rexx`, about 0.5 day)

A REXX exec, reachable from Option 1, that reports:

| Check | How |
|---|---|
| CSSMTP running | console `D A,CSSMTP` (via `SDSF ISFSLASH`), else look for a CSSMTP job in SDSF `DA` |
| CSSMTP external writer name and class | operator input in Option 0; defaults `CSSMTP` / `B` |
| Batch TSO SEND works | `IKJEFT1B` + `SEND 'EWS900I TEST' USER(&SYSUID)` |
| WTO from batch | COBOL `DISPLAY ... UPON CONSOLE` in a one-step test job |
| GDG define allowed | `IDCAMS DEFINE GDG` on a test base, then delete |
| `FUNCTION RANDOM` / `FUNCTION EXP` | tiny COBOL test compile |
| MQ / CICS present (optional) | `SYSDSN('CSQ*.SCSQAUTH')`, `D A,DFHSIP*`; information only |

**Result:** decides which alert channels are switched on. On IBM Z Xplore we expect
CSSMTP to be **missing or without internet relay**. Then email messages are still built
and kept in the outbox and shown in Option `A`, and TSO SEND / WTO do the live alerting.

### Phase 1: Data model and libraries (about 1 day)

New copybooks (`mainframe/copybooks/`), all `FB`, sized for the 3270-friendly tools:

| Copybook | Dataset | LRECL | Content |
|---|---|---|---|
| `CONTREC` | `EWS.CONTACT` | 120 | cust id, email (60), mobile (15), preferred channel `E/S/N`, consent `Y/N`, RM user id (8) |
| `SIMREC` | `EWS.SIMSTATE` | 120 | per customer: persona, stress start day, current balance, month-to-date credits/debits/salary/min/sum balance, bounces, CC use |
| `DAYTXN` | `EWS.DAYTXN(+1)` (GDG) | 80 | one record per event: date, cust, type `SAL/EMI/DEB/CRD/BNC`, amount, balance after |
| `ALERTREC` | `EWS.ALERTKS` (VSAM KSDS, key cust id) + `EWS.ALERTHST(+1)` (GDG) | 200 | last alert date, type, tier, channel, status `Q/S/F/X`, retries, subject, first message line |
| `MODELREC` | `EWS.PARMLIB(MODEL)` | 80 | intercept, per-feature mean, standard deviation, coefficient, reason code |

New datasets: `EWS.PARMLIB` (PDS-E: `SCENARIO`, `MODEL`, `ALERTCFG`, `REASONS`, `MAILTPL`),
`EWS.SIMCLOCK` (current simulated date + day count), `EWS.MAILOUT`, `EWS.SCOREHST` (GDG).

`SCOREREC` change: the 10-byte `FILLER` becomes `SC-REASONS PIC X(9)` (`R04R01R11`) + 1 filler.
Record length stays 80, so existing programs and the Python reader do not break.

### Phase 2: Data simulator (about 3 days)

**`EWSGEN.cbl`**: builds the starting population.
- `PARM='SEED,COUNT,STARTDATE'` (for example `PARM='4711,2000,20250101'`).
- Writes `CUSTMAST`, `LOANMAST`, `REPAYHST`, `TXNSUMM` in the existing layouts, plus
  `CONTACT` and `SIMSTATE`. Generates 18 months of history before the start date, so
  `EWSMATCH TRAIN` has labels from day 1.
- Personas from `earlier_python_implementation/ml/generate_data.py`: stable, slowly slipping, sudden salary loss,
  over-borrowed, seasonal self-employed. Same proportions, so results are comparable.
- A small share of bad records on purpose (bad dates, unknown employment type,
  duplicate ids) so `REJECTS` / `EXCEPT` keep working.

**`EWSTICK.cbl`**: one simulated day.
- Reads `SIMCLOCK`, `SIMSTATE`, `LOANMAST` (both sorted by cust id), and `PARMLIB(SCENARIO)`.
- Seed for the day is `base seed + day number`, so any day can be re-run with the same result.
- For each customer: salary on payday (unless salary loss), random debits, and for every
  EMI due today the outcome `P/L/R/B/M` chosen from balance and persona stress.
- Writes `DAYTXN(+1)`, today's new `REPAYHST` records, and the updated `SIMSTATE`.
  On the last day of a month it also writes that month's `TXNSUMM` record from the
  month-to-date totals.
- Advances `SIMCLOCK` by one day.

**Scenarios (`PARMLIB(SCENARIO)`)**, one per line, applied from a start day:
```
* TYPE     FROM-DAY  FILTER            STRENGTH
JOBLOSS    30        CITY=PUNE         0.15
RATEHIKE   45        LOANTYPE=H        2.00
SALDELAY   60        EMP=E             0.30
```

### Phase 3: Scoring on z/OS (about 3 days)

**`EWSTRAIN.cbl`**: logistic regression in COBOL.
- Input: `FEATURES` from `EWSMATCH` in `TRAIN` mode (`FT-LABEL`).
- Standardises each feature (mean and standard deviation computed in a first pass), then
  batch gradient descent with `COMP-2` floating point and `FUNCTION EXP`, with L2
  regularisation. Holds up to 20,000 rows in memory; iterations and learning rate come from `PARM`.
- Splits the data by time (oldest 80% for training, newest 20% for testing) and prints AUC,
  precision and recall at the HIGH threshold to `SYSOUT`, so it can be compared with the old XGBoost numbers.
- Writes `PARMLIB(MODEL)`.

**`EWSSCORE.cbl`**: daily scoring.
- Reads `FEATURES` (SCORE mode) and `PARMLIB(MODEL)`.
- `p = 1 / (1 + exp(-(b0 + Σ wᵢ·zᵢ)))`, then tier HIGH/MEDIUM/LOW, action, and `SC-TOP-FACTOR`.
- **Reason codes:** each feature contributes `wᵢ·zᵢ`. The three largest positive
  contributions become `SC-REASONS`, with plain-language text from `PARMLIB(REASONS)`, e.g.
  `R04 SALARY CREDIT MISSING`, `R01 EMI BOUNCED IN LAST 6 MONTHS`. For a linear model this is exact.
- Writes `SCORES` in the existing layout, so `SRTSCORE`, `EWSSUPD` and `EWSRPT` work unchanged.

### Phase 4: Alerts (about 3 days)

**`EWSALERT.cbl`**: who gets alerted.
- Reads `SCORKSDS` (current and previous tier), `CONTACT`, `ALERTKS`, `PARMLIB(ALERTCFG)`.
- Alert types:
  | Type | Rule | To |
  |---|---|---|
  | `ESC` | tier rose to HIGH, or probability went up by at least `JUMP` | customer and relationship manager |
  | `DUE` | HIGH/MEDIUM customer with an EMI due in `DUEDAYS` days | customer |
  | `MISS` | EMI missed today (from `DAYTXN`) | relationship manager |
- **Cool-down:** no second alert of the same type within `COOLDOWN` days (`ALERTKS`).
- **Consent:** customers with `N` consent or channel `N` go to the relationship manager only.
- Writes `ALERTKS` (random update by key), `ALERTHST(+1)`, and the outbox `MAILOUT`.
- Customer-facing text is supportive, not alarming ("you may be eligible for EMI
  restructuring"), filled from `PARMLIB(MAILTPL)` with `&NAME`, `&AMOUNT`, `&DUEDATE`.

**Delivery:**
- **Email via CSSMTP**, step `EWSMAIL`: `IEBGENER` copies `MAILOUT` to
  `SYSOUT=(&ACLASS,&AWRITER)`. Each message is a full SMTP conversation:
  ```
  HELO ZOSHOST
  MAIL FROM:<ews-alerts@example.com>
  RCPT TO:<&ALERTTO or customer email>
  DATA
  From: EWS Alerts <ews-alerts@example.com>
  To: ...
  Subject: Important: your EMI due on 15-Jan
  ...body...
  .
  QUIT
  ```
  Phase 0 checks whether this CSSMTP accepts several messages in one spool file. If not,
  `EWSALERT` writes one small job per message to the internal reader (`INTRDR`),
  limited by `MAXMAIL` per day.
- **TSO SEND** (step `IKJEFT1B`): `SEND 'EWS910W CUST C0001234 HIGH 0.81 R04' USER(rm) LOGON`,
  so the relationship manager sees it on the 3270 screen or at next logon.
- **Console WTO**: `DISPLAY 'EWS911W ...' UPON CONSOLE` summary (`n alerts, m HIGH`).
- **MQ (optional, off):** an `EWSMQPUT` program that puts each alert on `EWS.ALERT.QUEUE`;
  built only if Phase 0 finds MQ.
- Email delivery status is set to `S` (handed to CSSMTP) or `F`. A delivery failure
  bounce ends up in the CSSMTP undeliverable mail queue, not in our files; this is documented as a limit.

### Phase 5: Orchestration (about 2 days)

New ISPF File Tailoring skeletons (`mainframe/skels/`), each with matching JCL in `mainframe/jcl/`:

| Skeleton | Steps |
|---|---|
| `EWSINIT` | delete old data, `DEFINE GDG` bases, `DEFINE CLUSTER` for `ALERTKS`, run `EWSGEN`, set `SIMCLOCK` |
| `EWSTRNJ` | `EWSMATCH TRAIN` at an as-of date 90 days before the clock, then `EWSTRAIN` |
| `EWSDAILY` | the 13 steps in section 2, chained with `IF (RC <= 4) THEN` |
| `EWSALRTJ` | resend: re-run only `EWSMAIL` / SEND for selected outbox entries |

`EWSBATCH` and `EWSRPTJ` stay for one-off runs; `EWSDAILY` reuses their steps.

**`EWSRUN.rexx`** runs N days: submit `EWSDAILY` → `ISFEXEC ST` until the job is in OUTPUT →
check the highest RC → write to `OPLOG` → next day. It stops on RC > 4 or when the
operator presses ATTN. Progress is shown with `CONTROL DISPLAY LOCK` + a progress panel.

### Phase 6: ISPF changes (about 3 days)

| Panel / exec | Change |
|---|---|
| `EWSPRIM` | add `9 SIMULATOR` and `A ALERTS`; remove ML Bridge text |
| **`EWSSIM` + `EWSSIM.rexx`** (new) | Option 9: seed, customers, start date, scenario (edit `PARMLIB(SCENARIO)` in ISPF EDIT), days to run; actions `I` Init, `T` Train, `R` Run N days, `1` one day; shows clock, last RC, population and tier counts |
| **`EWSALRT` + `EWSALRT.rexx`** (new) | Option A: `)MODEL` table from `ALERTKS` (cust, type, tier, channel, status, date); line commands `V` view message (popup `EWSALRTV`), `R` resend, `X` suppress; primary commands `HIGH`, `FAILED`, `ALL` |
| `EWSALRTV` (new popup) | shows the email exactly as it was sent |
| `EWSCFG` | add alert settings: `ALERTTO`, from address, CSSMTP class/writer, thresholds, `COOLDOWN`, channels `E/S/W`. Saved to the profile **and** written to `PARMLIB(ALERTCFG)` so batch jobs read the same values |
| `EWSPIPE` + rexx | actions become `1 COMPILE 2 INIT 3 TRAIN 4 DAILY 5 REPORT 6 RUN N DAYS`; ML Bridge removed |
| `EWSSYS.rexx` | replace `ewsagent.py` / `curl` with REXX `SYSCALLS` + `MVSVAR`; show `EWSPROBE` results |
| `EWSVSAM` | add `ALERTKS` to the cluster list and the keyed lookup |
| `EWSRPTV` | add reason code counts and alerts sent today |
| `EWS00` messages | new `EWS043`–`EWS060` for simulator, training and alerts |
| `EWSTUTOR` | document options 9 and A |

### Phase 7: Install without z/OSMF (about 1.5 days)

- **`tools/mkinstall.sh`** (plain `sh`, no Python): builds `build/EWSINST.jcl`, one FB 80
  JCL job:
  ```
  //EWSINST  JOB ...
  //ALLOC    EXEC PGM=IEFBR14         allocate all PDS-E libraries
  //COBOL    EXEC PGM=IEBUPDTE,PARM=NEW
  //SYSUT2   DD DSN=&SYSUID..CBL,DISP=SHR
  //SYSIN    DD DATA,DLM=@@
  ./ ADD NAME=EWSGEN
  ...source lines...
  @@
  ...one IEBUPDTE step per library (COPYLIB, REXX, PANELS, MSGS, SKELS, JCL, PARMLIB, SORTCNTL)
  ```
  It checks that every line is at most 80 columns and ASCII, and that no source line starts with `@@`.
- **Transfer once**, either:
  - x3270 / c3270: `File → Transfer` (IND$FILE, `ASCII CRLF`, `FB 80`) to `Z72230.EWS.INSTALL`, or
  - `ftp` to the z/OS FTP server: `ascii`, `quote site recfm=fb lrecl=80`, `put build/EWSINST.jcl 'Z72230.EWS.INSTALL'`.
- On z/OS: `TSO SUBMIT 'Z72230.EWS.INSTALL'`, then `EX 'Z72230.EWS.REXX(EWSSTART)'`
  → Option 4 → `1 COMPILE` → Option 9 → `I` Init → `T` Train → `R` Run.

### Phase 8: Tests and documentation (about 2 days)

- **Static checks (developer machine, pytest; not needed on z/OS):** extend `tests/test_layouts.py` and
  `tests/test_ispf.py` for the new copybooks, panels, skeletons and messages (column limits, ASCII,
  name cross-references, every panel option has a controller, every `MSG(EWSnnn)` exists).
  A test checks that `mkinstall.sh` output contains every source member.
- **Golden checks on z/OS:** `EWSTICK` with a fixed seed run twice must produce identical
  `DAYTXN` (compare with `ISRSUPC`); `EWSRECON` record counts must balance every day.
- **Optional local COBOL:** if GnuCOBOL (`cobc`) is installed, compile `EWSGEN`/`EWSTICK`/`EWSSCORE`
  locally for quick logic tests. Not required.
- **Docs:** new `docs/SIMULATION.md`, `docs/ALERTS.md`, `docs/SCORING_COBOL.md`; update
  `docs/ISPF_PANELS.md`, `docs/MAINFRAME_DATASETS.md`, `docs/BATCH_JOBS.md`, and **`README.md`**
  (new "Mainframe-native quick start": build installer → transfer → submit → ISPF →
  init → train → simulate N days → see alerts), with the Python/web path moved to a
  "Legacy / off-host" section.

### Phase 9 (optional, later)

- CICS inquiry transaction `EWSI` (BMS map: score, reasons, alert history), only if a CICS region is available.
- MQ alert queue (`EWSMQPUT`).
- Db2 tables for score and alert history.
- RACF profiles for `CONTACT` and `ALERTKS` (personal data).

---

## 4. New and changed files (summary)

| Area | New | Changed |
|---|---|---|
| COBOL | `EWSGEN`, `EWSTICK`, `EWSTRAIN`, `EWSSCORE`, `EWSALERT` (+ `EWSMQPUT` optional) | — |
| Copybooks | `CONTREC`, `SIMREC`, `DAYTXN`, `ALERTREC`, `MODELREC` | `SCOREREC` (filler → reasons) |
| JCL / skels | `EWSINIT`, `EWSTRNJ`, `EWSDAILY`, `EWSALRTJ` | `EWSCOMP` (5 new programs) |
| REXX | `EWSSIM`, `EWSALRT`, `EWSRUN`, `EWSPROBE` | `EWSPIPE`, `EWSSYS`, `EWSCFG` handling, `EWSVSAM`, `EWSRPTV`, `EWSSTART` (PARMLIB) |
| Panels | `EWSSIM`, `EWSALRT`, `EWSALRTV`, `EWSRUNP` (progress) | `EWSPRIM`, `EWSCFG`, `EWSPIPE`, `EWSTUTOR`, `EWSVSAM`, `EWSRPTV` |
| PARMLIB | `SCENARIO`, `MODEL` (generated), `ALERTCFG`, `REASONS`, `MAILTPL` | — |
| Tools | `tools/mkinstall.sh` | `Makefile` (`make install-jcl`) |
| Docs | `SIMULATION.md`, `ALERTS.md`, `SCORING_COBOL.md` | `README.md`, `ISPF_PANELS.md`, `MAINFRAME_DATASETS.md`, `BATCH_JOBS.md` |

---

## 5. Risks and how they are handled

| Risk | Handling |
|---|---|
| CSSMTP missing or no internet relay (likely on Xplore) | Outbox design; TSO SEND + WTO + Option A always work; email switches on by config only |
| Sending email to real people | `@example.com` only, `ALERTTO` override on by default, consent flag, `MAXMAIL` per day |
| COBOL logistic regression gives a weaker model than XGBoost | `EWSTRAIN` prints AUC; compared in `SCORING_COBOL.md`; good features from `EWSMATCH` matter more than the algorithm |
| Memory for training (20k rows × 26 features × 8 bytes ≈ 4 MB) | `REGION=0M` on the step; row limit from `PARM` |
| Long multi-day runs tie up the TSO session | `EWSRUN` runs N days per call; it can also be submitted as one batch job (`IKJEFT1B` + `EWSRUN`) |
| No way to test without a z/OS connection | static tests locally; Phase 0 probe and golden re-runs on z/OS |
| `SCOREREC` filler reuse | record length unchanged; Python reader ignores the field |

---

## 6. Order of work and checkpoints

1. Phase 0 + 1, **checkpoint:** probe report seen in Option 1, datasets allocated.
2. Phase 2, **checkpoint:** Init + 30 simulated days, `EWSRECON` balanced every day.
3. Phase 3, **checkpoint:** `EWSTRAIN` AUC printed; daily scores with reason codes in Option 7/8.
4. Phase 4, **checkpoint:** a JOBLOSS scenario produces ESC alerts; TSO SEND received; email
   in outbox (and in the test inbox if CSSMTP works).
5. Phase 5 + 6, **checkpoint:** everything driven from ISPF options 9 and A.
6. Phase 7 + 8, **checkpoint:** clean install from one transferred file; README walk-through works end to end.

Estimated total: about 19 working days.

---

## 7. Progress

### Phases 0 + 1: done in the repository (2026-12-02), not yet run on z/OS

| Item | Files |
|---|---|
| COBOL runtime probe: `RANDOM` repeatability and spread, `EXP` + `COMP-2`, date functions, WTO | `cobol/EWSPRBC.cbl` (added to `EWSCOMP` JCL + skeleton and to `PROGRAMS`) |
| Batch probe: COBOL checks, TSO SEND from batch, GDG define / generation / delete, optional CSSMTP test mail | `skels/EWSPROBJ`, `jcl/EWSPROBJ.jcl` |
| Foreground probe: SDSF DA, `D A,CSSMTP`, MQ (`ssidMSTR` + `ssidCHIN`), CICS regions, TSO SEND, USS, email settings; saved to profile and `PARMLIB(PROBE)` | `rexx/EWSPROBE.rexx` |
| Option 1 shows the probe; commands `PROBE`, `PROBEJ`, `DEFS`; `ewsagent.py` and ML Bridge removed from it | `panels/EWSSYS`, `rexx/EWSSYS.rexx` |
| New record layouts | `copybooks/CONTREC`, `SIMREC`, `CLOCKREC`, `DAYTXN`, `ALERTREC`, `MODELREC`; `SCOREREC` filler → `SC-REASONS` (+ `earlier_python_implementation/ml/layouts.py`) |
| PARMLIB with safe defaults (email off, `OVERRIDE=Y`, `@example.com`) | `parmlib/ALERTCFG`, `REASONS`, `MAILTPL`, `SCENARIO` |
| Data set definitions: PARMLIB, CONTACT, SIMSTATE, SIMCLOCK, MAILOUT, GDGs DAYTXN / SCOREHST / ALERTHST, KSDS ALERTKS | `skels/EWSDEFS`, `jcl/EWSDEFS.jcl` |
| Deploy path until Phase 7 (development only): PARMLIB library, new names | `earlier_python_implementation/pipeline/config.py`, `earlier_python_implementation/pipeline/actions.py` |
| Tests | `tests/test_parmlib.py` (new), `tests/test_layouts.py`, `tests/test_ispf.py` |

Changes not in the original plan:
- `CLOCKREC` copybook added for `EWS.SIMCLOCK`.
- Reason codes are `H`/`L` + feature number (`H22` = salary missing is high), so
  `MODELREC` needs no reason column and `PARMLIB(REASONS)` holds the 54 texts.
- `ALERTKS` key is customer id **+ alert type** (12 bytes), so the cool-down applies per type.

Two existing bugs fixed along the way:
- ISPF finds message `EWSnnn` in member `EWSnn`. All messages were in `EWS00`, so
  `EWS010`–`EWS042` could not be found. Split into `EWS00`–`EWS04` (+ new `EWS05`).
- Skeletons use `&SYSUID..EWS...`, which File Tailoring treats as an ISPF variable
  that was never set. `EWSPIPE` (and the new controllers) now set `sysuid = userid()`.

**To check on z/OS (checkpoint 1):** upload (`make` setup / upload as before), compile,
then `EX 'Z72230.EWS.REXX(EWSSTART)'` → Option 1 → `DEFS` → `PROBEJ`. Read
`EWSPROBJ` in SDSF (`EWSPRBC CHECK 1..5`, the `EWS901I` SEND, GDG steps RC 0) and
the CSSMTP line on Option 1. Those results decide the email channel for Phase 4.

### Phases 2-8: done and run on z/OS (2026-12-02)

| Phase | Result on IBM Z Xplore (Z72230, 2,000 customers) |
|---|---|
| 2 Simulator | `EWSINIT`/`EWSGEN` CC 0000: 3,152 loans, 36,656 repayments, 36,000 month records, 370 bad records on purpose, 385 future stress episodes. `EWSTICK` about 2,460 events and 70-80 EMIs a day |
| 3 Model | `EWSTRNJ`/`EWSTRAIN`: 4,436 rows at 3 as-of dates, **test AUC 0.85**; `EWSSCORE` scores about 1,416 active customers a day with reason codes |
| 4 Alerts | `EWSALERT`: day 1 199 ESC + 38 DUE + 5 MISS (the initial intervention list), day 2 1 ESC + 34 DUE + 4 MISS, 2 held by cool-down. Outbox, TSO SEND and WTO verified |
| 5 Orchestration | `EWSDAILY` (24 steps) CC 0004 (expected rejects) in about 45 s; `EWSRUN` runs N days through SDSF REXX |
| 6 ISPF | options 0, 1, 4, 8, 9, A; `EWSIVP` processes every panel, message and skeleton in batch ISPF: 0 failures |
| 7 Install | `tools/mkinstall.sh` → one `EWSINST` job (allocate, 103 members via IEBUPDTE, CC 0000), which submits `EWSCOMP` through INTRDR (12 programs, CC 0000). The listings are off because one job for everything hit S722 (output limit) |
| Long run | 31 simulated days in January 2026 by `EWSRUN`: Pune job loss hit 15 customers on day 30; the first month end wrote 2,000 `TXNSUMM` records; HIGH went from 199 to 216; 912 alerts in total (241 ESC, 617 DUE, 54 MISS) |
| 8 Tests/docs | `tests/test_native.py` and others (122 checks); `MAINFRAME_NATIVE.md`, README |

Changes against the plan:
- `SIMREC` grew to 160 bytes (city, employment type, fragility, salary timing, scenario flags, missed-EMI counters), so `EWSTICK` needs no other file.
- Email: CSSMTP is not active on Xplore (`D A,CSSMTP` → NOT FOUND). The outbox and `EWSALRTJ` are built and switched on by `EMAIL=Y`. TSO SEND works only for logged-on users (no broadcast mail directory for `LOGON`).
- IBM MQ (`CSQ9`) and CICS (`CICSTS62`) are active on Xplore, so Phase 9 is possible there.
- Option A reads `ALERTKS` through a TSO `REPRO` copy. `ALERTKS` is keyed by customer + type.
- An installation verification job (`EWSIVP`, batch ISPF) was added. It found and fixed 7 faults in the existing ISPF application, listed in `ISPF_PANELS.md`.
- One template per job (`tools/jcltpl`) generates the JCL and the skeleton.
