# Early Warning Credit Risk & EMI Stress Prediction — IBM z/OS + Machine Learning

Predicts which borrowers are likely to run into EMI repayment stress in the next 90 days, **before** a payment is missed, and explains why.

There are two ways to run it:

1. **Mainframe-native (recommended):** everything runs on z/OS and is operated from ISPF in a 3270 terminal. A COBOL simulator generates the bank's data day by day; DFSORT, COBOL, IDCAMS and REXX process it; a logistic regression **trained and scored in COBOL** ranks every customer with reason codes; VSAM keeps scores and alerts. Alerts go out as **TSO SEND**, **console messages (WTO)** and an **email outbox for CSSMTP**. No Python, z/OSMF or Zowe is needed. Full guide: [docs/MAINFRAME_NATIVE.md](docs/MAINFRAME_NATIVE.md).
2. **Off-host (optional):** the original Python + Next.js path, where a backend drives the mainframe over z/OSMF and scores with XGBoost/SHAP. See [Off-host path](#off-host-path-optional-python--web) below.

## Mainframe-native quick start

### What you need

* A z/OS user ID with TSO/ISPF, Enterprise COBOL (the `IGYWCL` procedure), DFSORT, IDCAMS and SDSF. All of these exist on IBM Z Xplore.
* A TN3270 emulator: `c3270`/`x3270` on Linux, or any other emulator, for example CryptoTerm on Windows.
* On your workstation: only `sh` and `awk`, to build the installer, plus a way to send one file (IND$FILE in the emulator, or `ftp`).

In the examples below the user ID (HLQ) is `Z72230`; replace it with yours.

### 1. Build the installer (workstation)

```sh
make installer           # or: sh tools/mkinstall.sh
                         # -> build/EWSINST.jcl: every COBOL, copybook, REXX, panel, message,
                         #    skeleton, JCL and PARMLIB member + compile steps, in one job
```

Before building, set your test inbox in `mainframe/parmlib/ALERTCFG` (`ALERTTO=`) if you want it in the first install. You can also change it later in Option 0. `sh tools/mkinstall.sh --keep-parmlib` leaves your PARMLIB edits on z/OS alone when you reinstall.

### 2. Send it to z/OS (once)

Send it as a sequential data set, **RECFM FB, LRECL 80**, in text (ASCII → EBCDIC) mode. Either:

* **x3270 / c3270 (IND$FILE):** log on to TSO, leave ISPF (READY prompt), then *File → Transfer File*:
  send, host file `'Z72230.EWS.INSTALL'`, local file `build/EWSINST.jcl`, ASCII, CR/LF removed, record format *Fixed*, LRECL 80.
  In `c3270`: `Transfer(Direction=send,HostFile='Z72230.EWS.INSTALL',LocalFile=build/EWSINST.jcl,Host=tso,Mode=ascii,Cr=remove,Recfm=fixed,Lrecl=80)`.
* **FTP:**
  ```
  ftp <zos-host>
  ascii
  quote site recfm=fb lrecl=80 blksize=0 tracks primary=150 secondary=50
  put build/EWSINST.jcl 'Z72230.EWS.INSTALL'
  ```

### 3. Install (z/OS)

In TSO (READY, or ISPF option 6):

```
SUBMIT 'Z72230.EWS.INSTALL'
```

The job allocates `Z72230.CBL`, `Z72230.LOAD` and `Z72230.EWS.{CPY,CNTL,REXX,JCL,PANELS,MSGS,SKELS,TABLES,PARMLIB}` where they are missing, and unpacks all 106 members with IEBUPDTE. It then submits **`EWSCOMP`** as a separate job, which compiles all 14 COBOL programs. It's separate because one job doing both would exceed the job output limit (S722) on IBM Z Xplore. Both jobs should end with CC 0000. To recompile later: `SUBMIT 'Z72230.EWS.JCL(EWSCOMP)'`, or Option 4 → 1.

Check the installation in batch: `SUBMIT 'Z72230.EWS.JCL(EWSIVP)'`. `SYSTSPRT` then has one `OK`/`FAIL` line per panel, message, skeleton, load module and data set, and the job ends with RC 0 when everything passes.

### 4. Start the ISPF application

```
EX 'Z72230.EWS.REXX(EWSSTART)'
```

```
 0 CONFIG   HLQ, job class, alert channels and thresholds (PARMLIB(ALERTCFG))
 1 SYSTEM   libraries, data sets; PROBE (what this z/OS supports), DEFS
 2 DSLIST   3 SDSF   4 PIPELINE   5 SYSLOG   6 COMMAND   7 REPORTS   8 VSAM
 9 SIMULATE the simulated bank: INIT, TRAIN, RUN, DAY, SCEN, EVENTS, REPORT
 A ALERTS   alert center: TODAY / ALL / HIGH / QUEUED, V view mail, S send to RM
```

### 5. Simulate the bank and watch the alerts

| Step | Where | What happens |
|---|---|---|
| a | Option **1**, command `PROBE` | Checks SDSF, CSSMTP, MQ, CICS, TSO SEND and USS; tells you whether email can be delivered on this system |
| b | Option **9**, command `INIT` (seed, customers, first day) | Job `EWSINIT`: deletes any old bank, defines the GDGs and `ALERTKS`, then `EWSGEN` writes 500 customers (at most 2,000) with loans, contacts and 18 months of history |
| c | Option **9**, command `TRAIN` | Job `EWSTRNJ`: features at 3 past dates, then `EWSTRAIN` fits the model in COBOL and prints the test AUC (≈ 0.85) into `PARMLIB(MODEL)` |
| d | Option **9**, `RUN` with *Simulate ===> 3* (at most 7) | `EWSRUN` submits one `EWSDAILY` job per day and waits for each (about 45 s a day): simulate, validate, features, score, VSAM, report, alerts |
| e | Option **A** | Alerts of the latest day; `V` shows the email exactly as written, `S` sends it to the relationship manager by TSO SEND; `ALL` / `HIGH` / `QUEUED` |
| f | Option **9**, `SCEN` | Add a stress scenario (job loss in a city, salary delays, rate hike, spending surge), `RUN` more days, see the HIGH count and alerts rise |
| g | Options **7** / **8** / **3** | Risk report and reconciliation, a customer's scores by key, every job's steps and spool |

You can also run the whole simulation **without ISPF or REXX**, with JCL and COBOL only:

```
SUBMIT 'Z72230.EWS.JCL(EWSINIT)'     build the bank
SUBMIT 'Z72230.EWS.JCL(EWSTRNJ)'     train the model
SUBMIT 'Z72230.EWS.JCL(EWSRUNJ)'     simulate DAYS days (SET DAYS=3 at the top, 1-7)
```

`EWSRUNJ` runs the COBOL program `EWSNEXT`, which reads the clock, copies `EWS.JCL(EWSDAILY)` with the next date and submits it through the internal reader. Each day's job ends by submitting the next day, only when all its steps ended with RC ≤ 4. The batch jobs contain no REXX; TSO is used only for the `TSO SEND` step.

### Use a shared system lightly

IBM Z Xplore is a shared system for learning, and its operators ask users to keep resource use low. The project is set up for that:

* **History:** every GDG keeps at most 7 generations.
* **Bank size:** the default bank has 500 customers, and a `RUN` covers at most 7 days.
* **Work files:** each daily and training job deletes its work files at the end (step `CLN900`).
* **Job output:** jobs use `MSGLEVEL=(1,0)`, and compiles print errors only.
* **Polling:** `EWSRUN` checks SDSF every 15 seconds.

For a demo, `INIT` once, `TRAIN` once and `RUN` 2–3 days. That gives alerts to show. Don't run long simulations, and purge old job output in SDSF (Option 3, line command `P`).

### Email alerts

Every email is built in `EWS.MAILOUT` as a complete SMTP message for the z/OS **CSSMTP** external writer. When `EMAIL=Y`, step `ALR120` of the daily job writes the outbox to `SYSOUT=(B,CSSMTP)`.

* **Safe defaults:** the simulator only creates `@example.com` addresses, and `OVERRIDE=Y` sends **every** mail to your `ALERTTO` inbox.
* **On IBM Z Xplore CSSMTP is not running** (`D A,CSSMTP` → NOT FOUND), so keep `EMAIL=N` there. Mails stay queued and can be read in Option A, and the relationship manager is alerted by TSO SEND and console messages.
* **On a system with CSSMTP:** set `EMAIL=Y` and your inbox in Option 0. Then use `PROBEJ` in Option 1, which sends one test mail first.

### Repository layout (mainframe-native)

| Folder | Content |
|---|---|
| `mainframe/cobol`, `copybooks` | 14 COBOL programs and their record layouts |
| `mainframe/jcl`, `skels` | the jobs (plain JCL) and the same jobs as ISPF skeletons |
| `mainframe/rexx`, `panels`, `msgs` | the ISPF application |
| `mainframe/parmlib` | settings, mail templates, reason texts, scenarios |
| `mainframe/sortcntl` | DFSORT/ICETOOL statements |
| `tools/mkinstall.sh` | builds the one-file installer |
| `tools/jcltpl`, `tools/jclgen.py` | developer only: one template per job → JCL + skeleton (`make jcl`) |
| `tests/` | static checks of everything above (`make test`) |

---

## Off-host path (optional, Python + web)

The original version of this project, still working. All of it now lives in [`earlier_python_implementation/`](earlier_python_implementation/); the Makefile targets below run from there. A Python backend drives the mainframe over z/OSMF and SSH, and scores with XGBoost/SHAP.

* **Mainframe (IBM z/OS via z/OSMF and SSH):** the data lives in z/OS data sets. A JCL batch job sorts and checks it with DFSORT/ICETOOL, validates it with COBOL, matches all files and computes the early-warning features with COBOL, converts them to CSV with DFSORT, and reconciles every record count with REXX. IDCAMS loads the valid customers into a VSAM KSDS; scores are written back, a COBOL program updates a score KSDS in place by key, and a COBOL job prints the early intervention list with names read by key from VSAM.
* **ML (Python):** XGBoost classifier, time-based evaluation, SHAP explanation for every customer.
* **Dashboard (Next.js):** for bank staff. Every mainframe step (setup, upload, compile, batch, job output, reports, training) is a button; the risk pages show the scored customers.
* **Operator console (terminal):** for the mainframe operator. ISPF/SDSF-style panels to monitor both connections, browse/upload/download data sets, follow jobs and the batch pipeline, read the operator log and run USS, TSO and console commands.

```
make install     # once
make login       # once: z/OS host, user ID, password (password -> OS keyring)
make login-ssh   # once: trust the SSH host key, install the EWS agent on USS
make dev         # then open http://localhost:3000/mainframe
make tui         # operator console in the terminal (replaced by the ISPF application)
make test-earlier  # its unit tests
```

| Folder | Content |
|---|---|
| `mainframe/` | COBOL programs, copybooks, JCL, DFSORT/ICETOOL statements, REXX: everything that runs on z/OS |
| `earlier_python_implementation/pipeline/` | our z/OSMF REST client and SSH channel, the Control Center actions, background runner, SQLite |
| `earlier_python_implementation/tui/` | the operator console: a 3270-style terminal UI for the mainframe side |
| `earlier_python_implementation/ml/` | record layouts, data generator, reference rules, training, scoring |
| `earlier_python_implementation/api/` | FastAPI backend |
| `earlier_python_implementation/dashboard/` | Next.js frontend |
| `earlier_python_implementation/uss/` | the EWS agent the SSH channel installs on USS |
| `earlier_python_implementation/tests/` | layout, rules, API and mainframe golden tests (`make test-earlier`) |
| `earlier_python_implementation/docs/` | docs of this path: z/OSMF connection, backend, frontend, ML, TUI, demo |
| `docs/` | **full documentation, start at [docs/README.md](docs/README.md)** |
