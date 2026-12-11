# Documentation: Early Warning Credit Risk & EMI Stress Prediction (z/OS + ML)

This folder documents what was built in `CP/`, how its parts connect, and how to run and extend it.

| Document | What it answers |
|---|---|
| [MAINFRAME_NATIVE.md](MAINFRAME_NATIVE.md) | **Mainframe-native EWS**: simulated bank, COBOL model, alerts (TSO SEND, WTO, CSSMTP outbox), ISPF options 9 and A, installer, IVP |
| [MAINFRAME_NATIVE_PLAN.md](MAINFRAME_NATIVE_PLAN.md) | The plan for the mainframe-native version and its progress |
| [ARCHITECTURE.md](ARCHITECTURE.md) | What the components are, how data flows end to end, and why it is built this way |
| [MAINFRAME_CONNECTION.md](../earlier_python_implementation/docs/MAINFRAME_CONNECTION.md) | **How the software connects to the mainframe**: our z/OSMF REST client, the SSH channel and the z/OS agent, credentials, every call that is made |
| [MAINFRAME_DATASETS.md](MAINFRAME_DATASETS.md) | **What kind of "database" is used on z/OS**: data set organisations, every data set, record layouts byte by byte, encoding |
| [BATCH_JOBS.md](BATCH_JOBS.md) | The JCL jobs and every step: DFSORT/ICETOOL, the four COBOL programs, the REXX exec, return codes, reason codes |
| [ML_MODEL.md](../earlier_python_implementation/docs/ML_MODEL.md) | Features, labels, training, evaluation, SHAP explanations and scoring |
| [BACKEND_AND_DATABASE.md](../earlier_python_implementation/docs/BACKEND_AND_DATABASE.md) | The FastAPI backend, the action runner, the local SQLite database and the full API reference |
| [FRONTEND.md](../earlier_python_implementation/docs/FRONTEND.md) | The Next.js dashboard: pages, what each shows, which API it calls |
| [TUI.md](../earlier_python_implementation/docs/TUI.md) | The operator console: 3270-style terminal UI, every panel, commands, message IDs |
| [ISPF_PANELS.md](ISPF_PANELS.md) | **Native z/OS ISPF panels**: complete replacement for the Python TUI (`EWS.PANELS`, `MSGS`, `SKELS`, `REXX`, `EWSKSDSV`) with file-by-file reference |
| [TUI_DEMO.md](../earlier_python_implementation/docs/TUI_DEMO.md) | **Operator console demo**: the 10 options in one line each, and a step-by-step demo script |
| [DEMO.md](../earlier_python_implementation/docs/DEMO.md) | **Step-by-step demo**: preparation, a timed click-by-click script with talking points, expected results, fallback plan, likely questions |
| [OPERATIONS.md](OPERATIONS.md) | Install, run, test, troubleshooting, security |
| [IMPLEMENTATION_PLAN.md](IMPLEMENTATION_PLAN.md) | The original plan, with notes on where the implementation differs |

## In one paragraph

Customer, loan, repayment and account data live on **IBM z/OS** (IBM Z Xplore) as **sequential data sets** in fixed-width EBCDIC records described by **COBOL copybooks**. A **JCL batch job** sorts and checks them with **DFSORT/ICETOOL**, validates them with **COBOL**, matches all four files and computes 26 early-warning features with a **COBOL balanced-line match**, converts the result to CSV with **DFSORT**, loads the valid customers into a **VSAM KSDS** with **IDCAMS**, and reconciles every record count with **REXX** (including the KSDS, from `LISTCAT`). A **Python** backend drives all of this through its own client for the **z/OSMF REST API**, downloads the features, scores every customer with an **XGBoost** model, explains each score with **SHAP**, writes the scores **back to the mainframe**, where a COBOL program keeps each customer's latest and previous score in a second **VSAM KSDS** (keyed `READ`/`REWRITE`), and runs a COBOL job that prints the **early intervention list** on z/OS with names read by key from VSAM. A **Next.js** dashboard serves bank staff (every mainframe step is a button there), and a 3270-style **operator console** in the terminal monitors the z/OSMF and SSH connections and runs the same steps.

## Quick start

```bash
cd ~/mainframes/CP
make install      # once: Python venv + dashboard packages
make dev          # backend on 127.0.0.1:8000, dashboard on http://localhost:3000
```

Open http://localhost:3000/mainframe and follow the five-step checklist (connect, set up, generate data, train, run batch). Before that, log on once with `make login` and `make login-ssh` (credentials go to the OS keyring). The operator console starts with `make tui`.

## Verified results (2026-10-25, user Z72230 on IBM Z Xplore, z/OS 3.1)

| Check | Result |
|---|---|
| Compile of all 5 COBOL programs (Enterprise COBOL 6.5) | CC 0000 |
| EWSBATCH on 1,500 customers / 77,243 records | CC 0004 (expected: deliberately bad records rejected), all 7 REXX balancing checks OK |
| Mainframe features vs Python reference rules | identical on all 28 fields for every customer (`tests/test_mainframe_golden.py`) |
| Model on held-out snapshot (2026-06-30) | ROC-AUC 0.825, PR-AUC 0.537, High-tier precision 74% (base rate 10.6%) |
| Full scoring run from the browser | ~70 s: batch, download, score 1,023 customers, write back, COBOL report |
| VSAM (2026-10-29) | CUSTKSDS 1,475 records, `CHK_VSAM=OK`; SCORKSDS loaded with 1,054 on the first run, 1,023 updated in place on the next (49 changed tier); 1,023 names read by key |
| Automated tests | 45 passed (incl. the mainframe golden test) |
