      *----------------------------------------------------------------*
      * FEATVEC  - THE 27 MODEL INPUTS OF ONE FEATURE RECORD (FEATREC) *
      *            FILLED BY 8500-FEATURE-VECTOR (COPY FEATLOAD).      *
      *            1-25 THE NUMERIC FEATREC FIELDS IN RECORD ORDER,    *
      *            26 = 1 IF SELF-EMPLOYED (E), 27 = 1 IF BUSINESS (B).*
      *            THE NUMBER IS ALSO THE ONE IN THE REASON CODES.     *
      *----------------------------------------------------------------*
       01  WS-NFEAT                  PIC S9(4) COMP VALUE 27.
       01  WS-FV-TABLE.
           05  WS-FV                 COMP-2 OCCURS 27.
       01  WS-DE                     PIC S9(9)V9(6).
       01  WS-FEATURE-NAMES.
           05  FILLER PIC X(48) VALUE
               'AGE             INCOME          CREDIT-SCORE    '.
           05  FILLER PIC X(48) VALUE
               'ACTIVE-LOANS    TOTAL-EMI       EMI-TO-INCOME   '.
           05  FILLER PIC X(48) VALUE
               'TENURE-REM      INST-DUE-12M    LATE-3M         '.
           05  FILLER PIC X(48) VALUE
               'LATE-12M        MISSED-12M      PARTIAL-12M     '.
           05  FILLER PIC X(48) VALUE
               'EMI-BOUNCE-6M   TXN-BOUNCE-6M   MAX-DPD-12M     '.
           05  FILLER PIC X(48) VALUE
               'AVG-DPD-6M      DPD-TREND       AVG-BAL-3M      '.
           05  FILLER PIC X(48) VALUE
               'MIN-BAL-3M      BAL-TREND-PCT   SAVINGS-TO-EMI  '.
           05  FILLER PIC X(48) VALUE
               'SALARY-MISS-6M  DEBIT-CREDIT-3M SPEND-TREND-PCT '.
           05  FILLER PIC X(48) VALUE
               'CC-UTIL-3M      EMP-SELF        EMP-BUSINESS    '.
       01  FILLER REDEFINES WS-FEATURE-NAMES.
           05  WS-FEATURE-NAME       PIC X(16) OCCURS 27.
