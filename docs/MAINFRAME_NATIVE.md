# Mainframe-native EWS: simulation, scoring and alerts on z/OS

Everything in this document runs on **z/OS** and is operated from **ISPF** in a 3270 terminal
emulator. No Python, z/OSMF, Zowe, FastAPI or Next.js is involved at run time. The Python and
web parts of the repository remain as an optional off-host path (see the README).

| Part | z/OS technology |
|---|---|
| Input | A simulated bank. `EWSGEN` builds customers, loans, contacts and 18 months of history; `EWSTICK` moves it forward one business day at a time (COBOL) |
| Processing | The existing DFSORT/ICETOOL + COBOL + IDCAMS batch (`EWSVCUST`, `EWSVLOAN`, `EWSMATCH`, `EWSRECON`) |
| Model | Logistic regression **trained in COBOL** (`EWSTRAIN`) and **scored in COBOL** (`EWSSCORE`), with 3 reason codes per customer |
| Storage | Sequential data sets, GDGs (one generation per day), VSAM KSDS (`CUSTKSDS`, `SCORKSDS`, `ALERTKS`), a PDS-E of settings (`PARMLIB`) |
| Output | Risk report (`EWSRPT`), alert outbox in SMTP format for **CSSMTP**, **TSO SEND** to the relationship manager, **console WTO** |
| Front end | ISPF: options 0-9 and A (`EWSSTART`) |
| Install | One JCL job (`EWSINST`) built by a shell script, transferred once by IND$FILE or FTP; it submits `EWSCOMP` for the compile |

---

## 1. How one simulated day flows

```
EWS.SIMCLOCK ─┐
EWS.SIMSTATE ─┼─► EWSTICK ──► DAYTXN(+1)        every account event of the day
EWS.LOANMAST ─┤      │    ──► REPAYHST (append)  EMIs due today, paid/late/partial/bounced/missed
PARMLIB       ┘      │    ──► TXNSUMM  (append)  one record per customer at month end
 (SCENARIO)          └──► new SIMSTATE, LOANMAST, SIMCLOCK
                              │
        EWSBATCH steps ◄──────┘  sort, validate, CUSTKSDS, EWSMATCH (features as of today), EWSRECON
                              │
PARMLIB(MODEL) ──► EWSSCORE ──► EWS.SCORES + SCOREHST(+1)   probability, tier, action, reasons
                              │
                   EWSSUPD  ──► SCORKSDS   today's and the previous score per customer
                   EWSRPT   ──► RISKRPT    early intervention list
                              │
CONTACT, LOANMAST, DAYTXN ──► EWSALERT ──► ALERTKS / ALERTHST(+1)   who was alerted, when, how
PARMLIB(ALERTCFG, MAILTPL)         ├────► MAILOUT    outbox: one SMTP conversation per mail
                                   ├────► SEND cmds  IKJEFT1B step: TSO SEND to the RM
                                   └────► WTO        EWS910W / EWS911W / EWS912I on the console
                              │
                   (EMAIL=Y)  IEBGENER MAILOUT ──► SYSOUT=(B,CSSMTP) ──► SMTP relay
```

All of this is **one job, `EWSDAILY`**. Each step runs only while every earlier step ended with
RC ≤ 4. `EWSRUN` (Option 9 RUN) submits one `EWSDAILY` per day and waits for each one through SDSF
REXX before it submits the next.

## 2. The simulated bank

### Building it: `EWSINIT` → `EWSGEN`

`PARM='SEED,COUNT,STARTDATE'`: the same seed always gives the same bank. The rules follow
`earlier_python_implementation/ml/generate_data.py`:

- A latent **fragility** (0–1, mostly low) drives the credit score, the EMI burden and the chance
  of a **stress episode**: an income shock, a spending surge, or both.
- Spending and balances drift for **3 months before** payments start failing. This is the
  early-warning signal the model learns.
- 1–3 loans per customer (home, car, personal, education) with real EMI arithmetic.
- About 1–2 % **bad records on purpose**, so the validation and reject paths are exercised:
  non-numeric and invalid fields, duplicate customers, orphans.
- **Contacts**: `first.last.NNNN@example.com`, mobile, channel (email 70 %, SMS 20 %,
  none 10 %), consent (85 %).
- Episodes that start after the start date are written into `SIMSTATE` for `EWSTICK`.

### Running it: `EWSDAILY` → `EWSTICK`

For each customer and day:

- Salary arrives on payday. In an income shock it is stopped or cut, and the scenarios can stop
  or delay it.
- About 3 other credits arrive per month.
- Spending happens daily and rises during the 90 days before an episode.
- Every EMI due today is paid on time, late, partly, bounced or missed. Three missed EMIs in a row
  put the loan into default (`D`).
- On the last day of the month, the month-to-date totals become a `TXNSUMM` record.
- The seed of day N is `CK-SEED + N`, so any day can be rerun with the same result. A day can't
  be skipped or run twice, because `EWSTICK` checks its PARM against the clock.

### Stress scenarios: `PARMLIB(SCENARIO)`

Edit them with Option 9 → `SCEN`. Columns are fixed:

```
*--+----1----+----2----+----3----+----4----+----5---
JOBLOSS  00030 00000 CITY PUNE                 000.15    15 % of Pune customers lose salary from day 30
SALDELAY 00060 00090 EMP  E                    000.30    30 % of self-employed paid 5-15 days late, days 60-90
RATEHIKE 00045 00000 LTYP H                    002.00    home loan EMIs +2 % points (about +12 % EMI)
SPENDUP  00020 00000 ALL                       000.20    20 % of everyone spend 20 % more
```

Whether a scenario hits a customer is drawn once per customer, and the result is stored in
`SIMSTATE`. The daily `EWSTICK` output shows how many customers were hit.

## 3. The model, trained and scored in COBOL

**Training: `EWSTRNJ` → `EWSTRAIN`**

- `EWSMATCH` runs in `TRAIN` mode at three as-of dates, 91 days apart, the last one 91 days
  before the clock. The label is 1 when the customer missed or bounced an EMI, or was 30+ days
  late, in the following 90 days.
- 27 inputs: the 25 numeric `FEATREC` fields plus self-employed and business flags. They are
  standardised, and z-scores are cut to ±5.
- Batch gradient descent with class weights (each class counts half) and L2
  (`PARM='400,0.5,0.001'`).
- **Time split**: trained on the older dates, tested on the latest date. The job prints the AUC,
  and the precision and recall at the HIGH and MEDIUM thresholds. It then refits on all rows and
  writes `PARMLIB(MODEL)`: a `HDR` record plus one mean/std/coefficient record per input.
- The model is plain text, so you can view it in ISPF (Option 2).

**Scoring: `EWSSCORE`**

- `p = 1 / (1 + e^-(b + Σ wⱼ·zⱼ))`.
- Tier: HIGH ≥ `HIGHPROB` > MEDIUM ≥ `MEDPROB` > LOW. Actions are `INTV`, `REVW` and `MON`, the
  same codes as the off-host model.
- **Reason codes** replace SHAP. Each input's contribution `wⱼ·zⱼ` is exact for a linear model.
  The three largest positive contributions become `SC-REASONS`, for example `H25H23L20`: credit
  card use high, spending more than income, balance falling. The first one's text from
  `PARMLIB(REASONS)` goes into `SC-TOP-FACTOR`, so the existing report and VSAM screens show it.

**Verified on IBM Z Xplore (2,000 customers):** test AUC **0.85**. At HIGH (0.60), 50 %
precision and 62 % recall; at MEDIUM (0.30), 84 % recall. The strongest signals are credit card
utilisation, debit/credit ratio, a falling balance and rising spending: the patterns that come
before payment failure.

## 4. Alerts

`EWSALERT` checks three alert types per scored customer, in key order:

| Type | When | Customer | Relationship manager |
|---|---|---|---|
| `DUE` | HIGH/MEDIUM customer with an EMI due in `DUEDAYS` days | reminder mail | – |
| `ESC` | tier became HIGH, or rose by `JUMP` while HIGH | "we can help" mail | TSO SEND + WTO |
| `MISS` | an EMI was missed or bounced today | – | TSO SEND + WTO |

**Rules**

- **Cool-down:** no second alert of the same type within `COOLDOWN` days. `ALERTKS` is keyed by
  customer + type.
- **Consent:** customers without consent, or with channel `N`, get no mail; only the RM channels
  apply.
- **SMS:** goes as an email to `<mobile>@sms.example.com`, the email-to-SMS gateway pattern.
- **Safety:** `OVERRIDE=Y` (the default) sends **every mail to `ALERTTO`**. The simulator only
  creates `@example.com` addresses.
- **Limits:** at most `MAXMAIL` mails are released per day; mails beyond that stay queued. At most
  10 SEND and 5 WTO messages per day, plus a summary `EWS912I`.

**Channels on z/OS**

| Channel | How | Notes |
|---|---|---|
| Email | `MAILOUT` holds complete SMTP conversations (`HELO`, `MAIL FROM`, `RCPT TO`, `DATA`, headers with `X-EWS-Alert`, body, `.`, `QUIT`). Step `ALR120` (only with `EMAIL=Y`) copies it to `SYSOUT=(B,CSSMTP)`, where the **CSSMTP** external writer delivers it | Needs CSSMTP running and an SMTP relay. **Not available on IBM Z Xplore** (`D A,CSSMTP` → NOT FOUND), so mails stay in the outbox with status `Q` and can be read in Option A |
| TSO SEND | `EWSALERT` writes `SEND '...' USER(rm)` commands, run by an `IKJEFT1B` step | Reaches the user only while logged on (`IKJ55072I` otherwise). `LOGON` would need a broadcast mail directory, which Xplore doesn't have |
| Console | `DISPLAY ... UPON CONSOLE` (WTO) | Visible in SYSLOG (Option 5) and to automation |
| IBM MQ | not built | Queue manager `CSQ9` is active on Xplore; an `MQPUT` program is the next step (plan, Phase 9) |

The mail text comes from `PARMLIB(MAILTPL)`. Its variables are `&NAME`, `&CUST`, `&LOAN`,
`&AMOUNT`, `&DUEDATE`, `&TIER`, `&PROB`, `&REASON` and `&BANK`. Lines longer than 79 columns
are wrapped.

## 5. Settings: `PARMLIB(ALERTCFG)`

Option 0 edits these and rewrites the member. Other lines and comments are kept.

| Key | Default | Meaning |
|---|---|---|
| `EMAIL` | `N` | Release mails to CSSMTP. Leave `N` until Option 1 PROBE shows CSSMTP |
| `SEND` / `WTO` / `MQ` | `Y` / `Y` / `N` | The other channels |
| `OVERRIDE` | `Y` | Every mail goes to `ALERTTO` |
| `ALERTTO` | `CHANGE.ME@EXAMPLE.COM` | Your test inbox |
| `MAILFROM`, `HELO`, `BANK` | example values | Envelope, headers, signature |
| `SMTPCLS`, `SMTPWTR` | `B`, `CSSMTP` | SYSOUT class and writer of the CSSMTP external writer |
| `MAXMAIL` | `50` | Mails released per day |
| `HIGHPROB`, `MEDPROB` | `0.60`, `0.30` | Tier thresholds (`EWSSCORE`, `EWSTRAIN` report) |
| `JUMP` | `0.15` | Rise in probability that counts as an escalation |
| `DUEDAYS` | `3` | Days before the due date for the reminder |
| `COOLDOWN` | `7` | Days before the same alert type is repeated |
| `RMUSER` | blank | Relationship manager user ID; blank = the job submitter |

## 6. ISPF: the operator's view

`EX 'hlq.EWS.REXX(EWSSTART)'`, then:

| Option | Panel / exec | What it does |
|---|---|---|
| 0 | `EWSCFG` | Profile (HLQ, job class) and the alert settings above |
| 1 | `EWSSYS` | Libraries and data sets; `PROBE` / `PROBEJ` (capability probe), `DEFS` (`EWSDEFS`) |
| 4 | `EWSPIPE` | 1 COMPILE, 2 BATCH, 3 TRAIN, 4 REPORT, 5 DAY |
| 7 | `EWSRPTV` | `RUNCTL` reconciliation, rejects, exceptions, `RISKRPT` |
| 8 | `EWSVSAM` | `CUSTKSDS`, `SCORKSDS`, `ALERTKS`; keyed customer lookup |
| **9** | `EWSSIM` | Clock, model (rows, test AUC), tiers of the latest day, alerts, scenarios. Commands `INIT` (default 500 customers, at most 2,000), `TRAIN`, `RUN` (1–7 days), `DAY`, `SCEN`, `EVENTS`, `REPORT` |
| **A** | `EWSALRT` | Alerts of the latest day (`TODAY`) or all (`ALL`, `HIGH`, `QUEUED`). Line commands `V` (the mail exactly as written), `S` (TSO SEND to the RM now), `C` (customer in Option 8). `OUTBOX`, `RESEND` (`EWSALRTJ`) |

Options 2, 3, 5 and 6 are unchanged (data sets, SDSF, log, command shell).

## 7. Data sets added

| Data set | Organisation | Written by | Content |
|---|---|---|---|
| `EWS.PARMLIB` | PDS-E FB 80 | install / Option 0 / `EWSTRAIN` / `EWSPROBE` | `ALERTCFG`, `MAILTPL`, `REASONS`, `SCENARIO`, `MODEL`, `PROBE` |
| `EWS.CONTACT` | PS FB 120 (`CONTREC`) | `EWSGEN` | email, mobile, channel, consent, RM |
| `EWS.SIMSTATE` | PS FB 160 (`SIMREC`) | `EWSGEN`, `EWSTICK` | simulator state per customer |
| `EWS.SIMCLOCK` | PS FB 80 (`CLOCKREC`) | `EWSGEN`, `EWSTICK` | simulated date, day, seed |
| `EWS.DAYTXN` | GDG(7), FB 80 (`DAYTXN`) | `EWSTICK` | account events of each day |
| `EWS.SCORES` / `EWS.SCOREHST` | PS / GDG(7) FB 80 (`SCOREREC`) | `EWSSCORE` | scores of the latest day / history |
| `EWS.ALERTKS` | VSAM KSDS key 12, 200 (`ALERTREC`) | `EWSALERT` | last alert per customer + type |
| `EWS.ALERTHST` | GDG(7) FB 200 (`ALERTREC`) | `EWSALERT` | every alert of each day |
| `EWS.MAILOUT` | PS FB 80 | `EWSALERT` | the outbox (SMTP) of the latest day |

## 8. Programs, jobs and execs added

| Kind | Members |
|---|---|
| COBOL | `EWSGEN`, `EWSTICK`, `EWSTRAIN`, `EWSSCORE`, `EWSALERT`, `EWSPRBC` (probe), `EWSNEXT` (submits the next day), `EWSRECON` (reconciliation, was REXX). Fixed: `EWSKSDSV` (`ISPLINK` arguments must be data items) |
| Copybooks | `CONTREC`, `SIMREC`, `CLOCKREC`, `DAYTXN`, `ALERTREC`, `MODELREC`, `CFGWS` + `CFGREAD` (settings), `FEATVEC` + `FEATLOAD` (model inputs); `SCOREREC` gained `SC-REASONS` |
| Jobs (JCL + ISPF skeleton) | `EWSINIT`, `EWSTRNJ`, `EWSDAILY`, `EWSALRTJ`, `EWSDEFS`, `EWSPROBJ`, `EWSIVP`, `EWSCOMP` (14 programs), `EWSRUNJ` (N days, JCL + COBOL only) |
| REXX | `EWSSIM`, `EWSRUN`, `EWSALRT`, `EWSCFG`, `EWSPROBE`, `EWSIVP`; updated `EWSSYS`, `EWSPIPE`, `EWSVSAM`, `EWSSTART` |
| Panels | `EWSSIM`, `EWSALRT`, `EWSRUNP`; updated `EWSPRIM`, `EWSCFG`, `EWSSYS`, `EWSPIPE`, `EWSTUTOR` |
| Messages | `EWS05`–`EWS07` (`EWS050`–`EWS074`) |

The JCL and skeleton of each job are generated from one template in `tools/jcltpl`
(`make jcl`). A test fails when they drift apart. Skeletons begin with
`)DEFAULT )&?^{~}`: by default File Tailoring reads `<`, `|` and `>` as conditional text and
`!` as a tab, which breaks `IF (RC <= 4)`.

## 8a. Running without ISPF or REXX: `EWSRUNJ`

The batch pipeline is JCL + COBOL only. The ISPF screens (REXX) are a front end to it.

```
SUBMIT 'hlq.EWS.JCL(EWSINIT)'   bank        (EWSGEN)
SUBMIT 'hlq.EWS.JCL(EWSTRNJ)'   model       (EWSMATCH TRAIN x3, EWSTRAIN)
SUBMIT 'hlq.EWS.JCL(EWSRUNJ)'   DAYS days   (EWSNEXT -> EWSDAILY -> NXT950 -> EWSDAILY ...)
```

- `EWSNEXT` reads `SIMCLOCK`, copies `EWS.JCL(EWSDAILY)` with `ASOF` = clock + 1 and the `SMTPCLS` /
  `SMTPWTR` values of `ALERTCFG`, and writes it to `SYSOUT=(*,INTRDR)`. With `EMAIL=Y` it uncomments
  the optional mail step `ALR120`.
- With more days to go it appends step `NXT950` (`EWSNEXT`, one day fewer) under
  `IF (RC <= 4 & ABEND = FALSE)`, so a failed day stops the chain. `EWSTICK` still refuses a day that
  is skipped or run twice.
- The whole member is read and checked before anything is submitted: RC 8 bad `PARM` (1-7 days),
  12 `EWSDAILY` not as expected, 16 file error.
- TSO is used only for `TSO SEND` (step `ALR110`), because that is a TSO command.

## 9. Checking an installation: `EWSIVP`

`SUBMIT 'hlq.EWS.JCL(EWSIVP)'` runs ISPF in batch and checks:

- every panel is processed;
- every message ID is found;
- every skeleton can be tailored;
- every load module and data set exists.

With `SET IVPARG=RUN3` it also simulates 3 days through `EWSRUN`, the same path as Option 9 RUN.
The job ends with RC 0 when everything passes; each check is one line in `SYSTSPRT`.

## 10. Resource limits (shared system)

On 2026-12-02 IBM Z Xplore asked for fewer GDG generations and less compiler output, so the project now runs like this:

- **History:** `DAYTXN`, `SCOREHST` and `ALERTHST` keep at most 7 generations (`LIMIT(7)`).
- **Bank size:** 500 customers by default and 2,000 at most (`EWSGEN`). A `RUN` covers 1–7 days.
- **Work files:** `EWSDAILY` and `EWSTRNJ` delete their sorted and validated copies and the `.NEW` state files in a final step, `CLN900`.
- **Job output:** jobs use `MSGLEVEL=(1,0)`. Compiles use `NOSOURCE,NOXREF,NOMAP,NOOFFSET,FLAG(E,E)`, so they print errors only.
- **Allocations:** space is small (5–30 tracks primary).
- **Polling:** `EWSRUN` checks SDSF every 15 seconds.
- **Alerts:** at most 10 TSO SEND and 5 WTO messages a day.

`tests/test_native.py::test_jobs_stay_light_on_the_shared_system` fails if any of these limits is raised.

## 11. Troubleshooting

| Symptom | Cause / fix |
|---|---|
| `EWSTICK PARM ... IS NOT THE NEXT DAY` (RC 8) | A day was submitted twice or skipped; `EWSRUN` always takes clock + 1 |
| `EWSSCORE NO MODEL` (RC 12) | Run `TRAIN` (Option 9) once after `INIT` |
| `EWSTRAIN ONLY ONE CLASS` | Too few customers or the as-of dates are too early: use ≥ 500 customers |
| `IKJ55072I ... NOT LOGGED ON` in `ALR110` | TSO SEND reaches only logged-on users. Expected in batch |
| Mails never arrive | `EMAIL=N`, or no CSSMTP (Option 1 PROBE). They are in `EWS.MAILOUT` and Option A |
| `ISPP...` message on a panel | Run `EWSIVP`; it names the panel and the ISPF message |
