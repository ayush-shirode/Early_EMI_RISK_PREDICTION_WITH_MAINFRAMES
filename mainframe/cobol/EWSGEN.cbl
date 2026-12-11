       IDENTIFICATION DIVISION.
       PROGRAM-ID. EWSGEN.
      *================================================================*
      * EWSGEN - BUILD THE SIMULATED BANK: CUSTOMERS, LOANS AND 18     *
      *          MONTHS OF REPAYMENT AND ACCOUNT HISTORY, PLUS THE     *
      *          STATE THAT EWSTICK CONTINUES DAY BY DAY.              *
      *                                                                *
      *   PARM='SEED,COUNT,STARTDATE'   E.G. PARM='4711,500,20260101'  *
      *     SEED       ANY NUMBER; THE SAME SEED GIVES THE SAME BANK   *
      *     COUNT      CUSTOMERS, 10-2000 (SHARED SYSTEM: KEEP SMALL) *
      *     STARTDATE  FIRST SIMULATED DAY, MUST BE THE 1ST OF A MONTH *
      *                HISTORY COVERS THE 18 MONTHS BEFORE IT          *
      *                                                                *
      *   CUSTOUT  EWS.CUSTMAST  CUSTREC  FB 100                       *
      *   LOANOUT  EWS.LOANMAST  LOANREC  FB 80  (CUSTOMER, LOAN ORDER)*
      *   REPAYOUT EWS.REPAYHST  REPAYREC FB 80                        *
      *   TXNOUT   EWS.TXNSUMM   TXNREC   FB 80                        *
      *   CONTOUT  EWS.CONTACT   CONTREC  FB 120 (CUSTOMER ORDER)      *
      *   SIMOUT   EWS.SIMSTATE  SIMREC   FB 160 (CUSTOMER ORDER)      *
      *   CLOCKOUT EWS.SIMCLOCK  CLOCKREC FB 80                        *
      *                                                                *
      *   THE MODEL FOLLOWS ML/GENERATE_DATA.PY: A LATENT FRAGILITY    *
      *   DRIVES CREDIT SCORE, EMI BURDEN AND THE CHANCE OF A STRESS   *
      *   EPISODE (INCOME SHOCK AND/OR SPENDING SURGE). SPENDING AND   *
      *   BALANCES DRIFT 3 MONTHS BEFORE PAYMENTS FAIL. EPISODES THAT  *
      *   START AFTER STARTDATE ARE HANDED TO EWSTICK IN SIMSTATE.     *
      *   ABOUT 1-2% BAD RECORDS ARE WRITTEN ON PURPOSE SO THE         *
      *   VALIDATION STEPS OF EWSBATCH HAVE SOMETHING TO CATCH.        *
      *   ALL EMAIL ADDRESSES ARE @EXAMPLE.COM.                        *
      *                                                                *
      *   RETURN CODE  0 OK   12 BAD PARM   16 FILE ERROR              *
      *================================================================*
       ENVIRONMENT DIVISION.
       INPUT-OUTPUT SECTION.
       FILE-CONTROL.
           SELECT CUST-OUT  ASSIGN TO CUSTOUT  FILE STATUS IS WS-FS.
           SELECT LOAN-OUT  ASSIGN TO LOANOUT  FILE STATUS IS WS-FS.
           SELECT REPAY-OUT ASSIGN TO REPAYOUT FILE STATUS IS WS-FS.
           SELECT TXN-OUT   ASSIGN TO TXNOUT   FILE STATUS IS WS-FS.
           SELECT CONT-OUT  ASSIGN TO CONTOUT  FILE STATUS IS WS-FS.
           SELECT SIM-OUT   ASSIGN TO SIMOUT   FILE STATUS IS WS-FS.
           SELECT CLOCK-OUT ASSIGN TO CLOCKOUT FILE STATUS IS WS-FS.

       DATA DIVISION.
       FILE SECTION.
       FD  CUST-OUT  RECORDING MODE F.
           COPY CUSTREC.
       FD  LOAN-OUT  RECORDING MODE F.
           COPY LOANREC.
       FD  REPAY-OUT RECORDING MODE F.
           COPY REPAYREC.
       FD  TXN-OUT   RECORDING MODE F.
           COPY TXNREC.
       FD  CONT-OUT  RECORDING MODE F.
           COPY CONTREC.
       FD  SIM-OUT   RECORDING MODE F.
           COPY SIMREC.
       FD  CLOCK-OUT RECORDING MODE F.
           COPY CLOCKREC.

       WORKING-STORAGE SECTION.
       01  WS-FS                     PIC XX.
       01  WS-FILE                   PIC X(8).

      *    NAME TABLES (SAME LISTS AS ML/GENERATE_DATA.PY)
       01  WS-FIRST-NAMES.
           05  FILLER PIC X(30) VALUE 'Aarav     Vivaan    Aditya    '.
           05  FILLER PIC X(30) VALUE 'Arjun     Sai       Reyansh   '.
           05  FILLER PIC X(30) VALUE 'Ishaan    Kabir     Rohan     '.
           05  FILLER PIC X(30) VALUE 'Karan     Ananya    Diya      '.
           05  FILLER PIC X(30) VALUE 'Priya     Isha      Kavya     '.
           05  FILLER PIC X(30) VALUE 'Meera     Neha      Pooja     '.
           05  FILLER PIC X(30) VALUE 'Riya      Sneha     Rahul     '.
           05  FILLER PIC X(30) VALUE 'Vikram    Amit      Suresh    '.
           05  FILLER PIC X(30) VALUE 'Deepak    Nikhil    Sanjay    '.
           05  FILLER PIC X(30) VALUE 'Anjali    Lakshmi   Fatima    '.
           05  FILLER PIC X(30) VALUE 'Imran     Farhan    Gurpreet  '.
           05  FILLER PIC X(30) VALUE 'Harpreet  Joseph    Maria     '.
           05  FILLER PIC X(30) VALUE 'Tanvi     Yash      Om        '.
           05  FILLER PIC X(10) VALUE 'Zoya      '.
       01  FILLER REDEFINES WS-FIRST-NAMES.
           05  WS-FIRST              PIC X(10) OCCURS 40.
       01  WS-LAST-NAMES.
           05  FILLER PIC X(30) VALUE 'Sharma    Verma     Patel     '.
           05  FILLER PIC X(30) VALUE 'Shah      Nair      Iyer      '.
           05  FILLER PIC X(30) VALUE 'Reddy     Rao       Kulkarni  '.
           05  FILLER PIC X(30) VALUE 'Deshpande Joshi     Gupta     '.
           05  FILLER PIC X(30) VALUE 'Agarwal   Singh     Kaur      '.
           05  FILLER PIC X(30) VALUE 'Khan      Sheikh    Das       '.
           05  FILLER PIC X(30) VALUE 'Bose      Mukherjee Menon     '.
           05  FILLER PIC X(30) VALUE 'Pillai    Pawar     Patil     '.
           05  FILLER PIC X(30) VALUE 'Shirode   Jain      Mehta     '.
           05  FILLER PIC X(30) VALUE 'Chopra    Kapoor    Fernandes '.
       01  FILLER REDEFINES WS-LAST-NAMES.
           05  WS-LAST               PIC X(10) OCCURS 30.
       01  WS-CITY-NAMES.
           05  FILLER PIC X(24) VALUE 'Mumbai      Pune        '.
           05  FILLER PIC X(24) VALUE 'Bengaluru   Hyderabad   '.
           05  FILLER PIC X(24) VALUE 'Chennai     Delhi       '.
           05  FILLER PIC X(24) VALUE 'Kolkata     Ahmedabad   '.
           05  FILLER PIC X(24) VALUE 'Jaipur      Lucknow     '.
           05  FILLER PIC X(24) VALUE 'Nagpur      Indore      '.
           05  FILLER PIC X(24) VALUE 'Kochi       Surat       '.
           05  FILLER PIC X(24) VALUE 'Nashik      Coimbatore  '.
       01  FILLER REDEFINES WS-CITY-NAMES.
           05  WS-CITY               PIC X(12) OCCURS 16.
       01  WS-TENURES.
           05  FILLER PIC X(27) VALUE '012024036048060084120180240'.
       01  FILLER REDEFINES WS-TENURES.
           05  WS-TENURE-OPT         PIC 9(3) OCCURS 9.

      *    PARM
       01  WS-PARM-SEED              PIC X(10).
       01  WS-PARM-COUNT             PIC X(6).
       01  WS-PARM-START             PIC X(10).
       01  WS-SEED                   PIC 9(9).
       01  WS-COUNT                  PIC 9(5).
       01  WS-START                  PIC 9(8).

      *    CALENDAR
       01  WS-START-INT              PIC S9(9) COMP.
       01  WS-END-INT                PIC S9(9) COMP.
       01  WS-END-DATE               PIC 9(8).
       01  WS-HS-DATE                PIC 9(8).
       01  WS-HS-IDX                 PIC S9(9) COMP.
       01  WS-END-IDX                PIC S9(9) COMP.
       01  WS-MI                     PIC S9(9) COMP.
       01  WS-Y                      PIC S9(9) COMP.
       01  WS-MM                     PIC S9(9) COMP.
       01  WS-DD                     PIC S9(9) COMP.
       01  WS-T                      PIC S9(9) COMP.
       01  WS-DATE                   PIC 9(8).
       01  WS-DUE-DATE               PIC 9(8).
       01  WS-DUE-INT                PIC S9(9) COMP.
       01  WS-PAID-INT               PIC S9(9) COMP.
       01  WS-PAID-DATE              PIC 9(8).

      *    RANDOM NUMBERS
       01  WS-R                      COMP-2.
       01  WS-N                      COMP-2.
       01  WS-ILO                    PIC S9(9) COMP.
       01  WS-IHI                    PIC S9(9) COMP.
       01  WS-RI                     PIC S9(9) COMP.
       01  WS-K                      PIC S9(4) COMP.

      *    ONE CUSTOMER
       01  WS-CI                     PIC 9(4).
       01  WS-CUST-ID                PIC X(8).
       01  WS-FIRST-NAME             PIC X(10).
       01  WS-LAST-NAME              PIC X(10).
       01  WS-CITY-NAME              PIC X(12).
       01  WS-EMP                    PIC X.
       01  WS-AGE                    PIC 9(3).
       01  WS-INCOME                 COMP-2.
       01  WS-FRAG                   COMP-2.
       01  WS-CREDIT                 COMP-2.
       01  WS-SPEND-RATIO            COMP-2.
       01  WS-BAL                    COMP-2.
       01  WS-CC-BASE                COMP-2.
       01  WS-EP                     PIC X.
           88  HAS-EPISODE                     VALUE 'Y'.
       01  WS-EP-START               PIC S9(4) COMP.
       01  WS-EP-LEN                 PIC S9(4) COMP.
       01  WS-EP-KIND                PIC X.
       01  WS-PAYDAY                 PIC 99.

      *    LOANS OF THE CUSTOMER
       01  WS-NLOANS                 PIC S9(4) COMP.
       01  WS-LX                     PIC S9(4) COMP.
       01  WS-LOANS.
           05  WS-LOAN OCCURS 3.
               10  L-ID              PIC X(10).
               10  L-TYPE            PIC X.
               10  L-PRIN            COMP-2.
               10  L-RATE            COMP-2.
               10  L-TENURE          PIC S9(4) COMP.
               10  L-START           PIC 9(8).
               10  L-START-IDX       PIC S9(9) COMP.
               10  L-EMI             COMP-2.
               10  L-DUE             PIC 99.
               10  L-STATUS          PIC X.
               10  L-CMISS           PIC S9(4) COMP.
               10  L-PAID-CNT        PIC S9(4) COMP.
       01  WS-TARGET-EMI             COMP-2.
       01  WS-SHARE                  COMP-2.
       01  WS-MAXTEN                 PIC S9(4) COMP.
       01  WS-RLO                    COMP-2.
       01  WS-RHI                    COMP-2.
       01  WS-RM                     COMP-2.
       01  WS-POW                    COMP-2.
       01  WS-OUTST                  COMP-2.
       01  WS-ELAPSED                PIC S9(9) COMP.

      *    ONE HISTORY MONTH
       01  WS-M                      PIC S9(4) COMP.
       01  WS-RAMP                   COMP-2.
       01  WS-SHOCK                  PIC X.
           88  IN-SHOCK                        VALUE 'Y'.
       01  WS-INCF                   COMP-2.
       01  WS-SALARY                 COMP-2.
       01  WS-OTHER                  COMP-2.
       01  WS-CREDITS                COMP-2.
       01  WS-SURGE                  COMP-2.
       01  WS-SPEND                  COMP-2.
       01  WS-START-BAL              COMP-2.
       01  WS-LOW                    COMP-2.
       01  WS-BOUNCES                PIC S9(4) COMP.
       01  WS-EMI-PAID               COMP-2.
       01  WS-INST                   PIC S9(9) COMP.
       01  WS-AMT                    COMP-2.
       01  WS-RISK                   COMP-2.
       01  WS-PAID                   COMP-2.
       01  WS-DPD                    PIC S9(9) COMP.
       01  WS-STAT                   PIC X.
       01  WS-CC                     COMP-2.

      *    COUNTS AND DEFECTS
       01  WS-COUNTS.
           05  WS-N-CUST             PIC 9(9)  VALUE 0.
           05  WS-N-LOAN             PIC 9(9)  VALUE 0.
           05  WS-N-REPAY            PIC 9(9)  VALUE 0.
           05  WS-N-TXN              PIC 9(9)  VALUE 0.
           05  WS-N-DEFECT           PIC 9(9)  VALUE 0.
           05  WS-N-EPISODE          PIC 9(9)  VALUE 0.
           05  WS-N-FUTURE           PIC 9(9)  VALUE 0.
       01  WS-DEF-CUST               PIC S9(4) COMP VALUE 0.
       01  WS-DEF-LOAN               PIC S9(4) COMP VALUE 0.
       01  WS-FIRST-LOAN             PIC X(80) VALUE SPACES.
       01  WS-FIRST-TXN              PIC X(80) VALUE SPACES.
       01  WS-SEQ                    PIC 9(3).
       01  WS-EMAIL-NO               PIC 9(4).
       01  WS-MOBILE                 PIC 9(9).

       LINKAGE SECTION.
       01  PARM-AREA.
           05  PARM-LEN              PIC S9(4) COMP.
           05  PARM-DATA             PIC X(40).

       PROCEDURE DIVISION USING PARM-AREA.
       0000-MAIN.
           PERFORM 1000-INIT
           PERFORM VARYING WS-CI FROM 1 BY 1 UNTIL WS-CI > WS-COUNT
               PERFORM 2000-CUSTOMER
           END-PERFORM
           PERFORM 7000-ORPHANS
           PERFORM 7500-CLOCK
           CLOSE CUST-OUT LOAN-OUT REPAY-OUT TXN-OUT CONT-OUT
                 SIM-OUT CLOCK-OUT
           DISPLAY 'EWSGEN CUSTOMERS     ' WS-N-CUST
           DISPLAY 'EWSGEN LOANS         ' WS-N-LOAN
           DISPLAY 'EWSGEN REPAYMENTS    ' WS-N-REPAY
           DISPLAY 'EWSGEN MONTH RECORDS ' WS-N-TXN
           DISPLAY 'EWSGEN BAD RECORDS   ' WS-N-DEFECT
           DISPLAY 'EWSGEN EPISODES      ' WS-N-EPISODE
           DISPLAY 'EWSGEN STILL TO COME ' WS-N-FUTURE
           DISPLAY 'EWSGEN HISTORY       ' WS-HS-DATE ' - '
                   WS-END-DATE
           MOVE 0 TO RETURN-CODE
           GOBACK.

      *----------------------------------------------------------------*
      * PARM, CALENDAR, FILES, SEED                                    *
      *----------------------------------------------------------------*
       1000-INIT.
           MOVE SPACES TO WS-PARM-SEED WS-PARM-COUNT WS-PARM-START
           IF PARM-LEN > 0
               UNSTRING PARM-DATA(1:PARM-LEN) DELIMITED BY ','
                   INTO WS-PARM-SEED WS-PARM-COUNT WS-PARM-START
               END-UNSTRING
           END-IF
           IF FUNCTION TEST-NUMVAL(WS-PARM-SEED) NOT = 0
           OR FUNCTION TEST-NUMVAL(WS-PARM-COUNT) NOT = 0
           OR WS-PARM-START(1:8) IS NOT NUMERIC
               DISPLAY 'EWSGEN PARM MUST BE SEED,COUNT,YYYYMMDD'
               MOVE 12 TO RETURN-CODE
               STOP RUN
           END-IF
           COMPUTE WS-SEED  = FUNCTION NUMVAL(WS-PARM-SEED)
           COMPUTE WS-COUNT = FUNCTION NUMVAL(WS-PARM-COUNT)
           MOVE WS-PARM-START(1:8) TO WS-START
           IF WS-COUNT < 10 OR WS-COUNT > 2000
           OR WS-START(7:2) NOT = '01'
           OR FUNCTION TEST-DATE-YYYYMMDD(WS-START) NOT = 0
               DISPLAY 'EWSGEN COUNT 10-2000, START = 1ST OF A MONTH'
               MOVE 12 TO RETURN-CODE
               STOP RUN
           END-IF
           COMPUTE WS-START-INT = FUNCTION INTEGER-OF-DATE(WS-START)
           COMPUTE WS-END-INT = WS-START-INT - 1
           COMPUTE WS-END-DATE = FUNCTION DATE-OF-INTEGER(WS-END-INT)
           MOVE WS-START TO WS-DATE
           PERFORM 9300-MONTH-INDEX
           COMPUTE WS-HS-IDX  = WS-MI - 18
           COMPUTE WS-END-IDX = WS-MI - 1
           MOVE WS-HS-IDX TO WS-MI
           MOVE 1 TO WS-DD
           PERFORM 9310-INDEX-DATE
           MOVE WS-DATE TO WS-HS-DATE
           COMPUTE WS-R = FUNCTION RANDOM(WS-SEED)
           OPEN OUTPUT CUST-OUT
           MOVE 'CUSTOUT' TO WS-FILE PERFORM 9900-CHECK-OPEN
           OPEN OUTPUT LOAN-OUT
           MOVE 'LOANOUT' TO WS-FILE PERFORM 9900-CHECK-OPEN
           OPEN OUTPUT REPAY-OUT
           MOVE 'REPAYOUT' TO WS-FILE PERFORM 9900-CHECK-OPEN
           OPEN OUTPUT TXN-OUT
           MOVE 'TXNOUT' TO WS-FILE PERFORM 9900-CHECK-OPEN
           OPEN OUTPUT CONT-OUT
           MOVE 'CONTOUT' TO WS-FILE PERFORM 9900-CHECK-OPEN
           OPEN OUTPUT SIM-OUT
           MOVE 'SIMOUT' TO WS-FILE PERFORM 9900-CHECK-OPEN
           OPEN OUTPUT CLOCK-OUT
           MOVE 'CLOCKOUT' TO WS-FILE PERFORM 9900-CHECK-OPEN.

      *----------------------------------------------------------------*
      * ONE CUSTOMER: PROFILE, LOANS, 18 MONTHS, MASTER RECORDS        *
      *----------------------------------------------------------------*
       2000-CUSTOMER.
           STRING 'CUST' WS-CI DELIMITED BY SIZE INTO WS-CUST-ID
           PERFORM 2100-PROFILE
           PERFORM 2200-LOANS
           PERFORM VARYING WS-M FROM 0 BY 1 UNTIL WS-M > 17
               PERFORM 3000-MONTH
           END-PERFORM
           PERFORM 4000-WRITE-CUSTOMER
           PERFORM 4100-WRITE-LOANS
           PERFORM 4200-WRITE-CONTACT
           PERFORM 4300-WRITE-SIMSTATE.

       2100-PROFILE.
           MOVE 1 TO WS-ILO  MOVE 40 TO WS-IHI  PERFORM 9110-RAND-INT
           MOVE WS-FIRST(WS-RI) TO WS-FIRST-NAME
           MOVE 30 TO WS-IHI  PERFORM 9110-RAND-INT
           MOVE WS-LAST(WS-RI) TO WS-LAST-NAME
           MOVE 16 TO WS-IHI  PERFORM 9110-RAND-INT
           MOVE WS-CITY(WS-RI) TO WS-CITY-NAME
           PERFORM 9100-RAND
           EVALUATE TRUE
               WHEN WS-R < 0.70  MOVE 'S' TO WS-EMP
               WHEN WS-R < 0.90  MOVE 'E' TO WS-EMP
               WHEN OTHER        MOVE 'B' TO WS-EMP
           END-EVALUATE
           MOVE 23 TO WS-ILO  MOVE 62 TO WS-IHI  PERFORM 9110-RAND-INT
           MOVE WS-RI TO WS-AGE
      *    LOG-NORMAL INCOME, MEDIAN ABOUT 54,000 A MONTH
           PERFORM 9120-NORMAL
           COMPUTE WS-INCOME = FUNCTION EXP(10.9 + 0.45 * WS-N)
           IF WS-INCOME < 18000  MOVE 18000  TO WS-INCOME END-IF
           IF WS-INCOME > 600000 MOVE 600000 TO WS-INCOME END-IF
           COMPUTE WS-INCOME = FUNCTION INTEGER(WS-INCOME / 100) * 100
      *    FRAGILITY 0-1, MOSTLY LOW (MEAN ABOUT 0.28)
           PERFORM 9100-RAND
           MOVE WS-R TO WS-FRAG
           PERFORM 9100-RAND
           COMPUTE WS-FRAG = WS-FRAG + WS-R
           PERFORM 9100-RAND
           COMPUTE WS-FRAG = ((WS-FRAG + WS-R) / 3) ** 2
           PERFORM 9120-NORMAL
           COMPUTE WS-CREDIT = 790 - 260 * WS-FRAG + 35 * WS-N
           IF WS-CREDIT < 300 MOVE 300 TO WS-CREDIT END-IF
           IF WS-CREDIT > 900 MOVE 900 TO WS-CREDIT END-IF
           PERFORM 9100-RAND
           COMPUTE WS-SPEND-RATIO = 0.40 + 0.22 * WS-R + 0.12 * WS-FRAG
           PERFORM 9100-RAND
           COMPUTE WS-BAL = WS-INCOME * (0.6 + 2.4 * WS-R)
                          * (1.2 - WS-FRAG)
           PERFORM 9100-RAND
           COMPUTE WS-CC-BASE = 8 + 37 * WS-R + 25 * WS-FRAG
           MOVE 'N' TO WS-EP
           MOVE 0 TO WS-EP-START WS-EP-LEN
           MOVE SPACE TO WS-EP-KIND
           PERFORM 9100-RAND
           IF WS-R < 0.18 + 0.45 * WS-FRAG
               MOVE 'Y' TO WS-EP
               ADD 1 TO WS-N-EPISODE
      *        MONTH INDEX FROM HISTORY START; 18 AND LATER = FUTURE
               MOVE 2 TO WS-ILO  MOVE 26 TO WS-IHI
               PERFORM 9110-RAND-INT
               MOVE WS-RI TO WS-EP-START
               MOVE 4 TO WS-ILO  MOVE 10 TO WS-IHI
               PERFORM 9110-RAND-INT
               MOVE WS-RI TO WS-EP-LEN
               PERFORM 9100-RAND
               EVALUATE TRUE
                   WHEN WS-R < 0.3334 MOVE 'I' TO WS-EP-KIND
                   WHEN WS-R < 0.6667 MOVE 'E' TO WS-EP-KIND
                   WHEN OTHER         MOVE 'B' TO WS-EP-KIND
               END-EVALUATE
           END-IF
           IF WS-EMP = 'S'
               MOVE 1 TO WS-ILO  MOVE 7 TO WS-IHI
           ELSE
               MOVE 1 TO WS-ILO  MOVE 28 TO WS-IHI
           END-IF
           PERFORM 9110-RAND-INT
           MOVE WS-RI TO WS-PAYDAY.

      *----------------------------------------------------------------*
      * 1-3 LOANS; TOTAL EMI = A SHARE OF INCOME THAT GROWS WITH       *
      * FRAGILITY. START DATES SPREAD AROUND THE HISTORY WINDOW.       *
      *----------------------------------------------------------------*
       2200-LOANS.
           PERFORM 9100-RAND
           EVALUATE TRUE
               WHEN WS-R < 0.55  MOVE 1 TO WS-NLOANS
               WHEN WS-R < 0.88  MOVE 2 TO WS-NLOANS
               WHEN OTHER        MOVE 3 TO WS-NLOANS
           END-EVALUATE
           PERFORM 9100-RAND
           COMPUTE WS-TARGET-EMI = WS-INCOME
                 * (0.12 + 0.26 * WS-R + 0.25 * WS-FRAG)
           PERFORM VARYING WS-LX FROM 1 BY 1 UNTIL WS-LX > WS-NLOANS
               PERFORM 2210-ONE-LOAN
           END-PERFORM.

       2210-ONE-LOAN.
           PERFORM 9100-RAND
           EVALUATE TRUE
               WHEN WS-R < 0.30
                   MOVE 'H' TO L-TYPE(WS-LX)  MOVE 240 TO WS-MAXTEN
                   MOVE 8.5 TO WS-RLO         MOVE 9.5 TO WS-RHI
               WHEN WS-R < 0.60
                   MOVE 'C' TO L-TYPE(WS-LX)  MOVE 60 TO WS-MAXTEN
                   MOVE 9.0 TO WS-RLO         MOVE 11.0 TO WS-RHI
               WHEN WS-R < 0.90
                   MOVE 'P' TO L-TYPE(WS-LX)  MOVE 36 TO WS-MAXTEN
                   MOVE 11.5 TO WS-RLO        MOVE 16.0 TO WS-RHI
               WHEN OTHER
                   MOVE 'E' TO L-TYPE(WS-LX)  MOVE 84 TO WS-MAXTEN
                   MOVE 9.5 TO WS-RLO         MOVE 12.0 TO WS-RHI
           END-EVALUATE
      *    TENURE: ONE OF THE STANDARD TENURES UP TO THE TYPE MAXIMUM
           MOVE 0 TO WS-K
           PERFORM VARYING WS-T FROM 1 BY 1 UNTIL WS-T > 9
               IF WS-TENURE-OPT(WS-T) <= WS-MAXTEN
                   ADD 1 TO WS-K
               END-IF
           END-PERFORM
           MOVE 1 TO WS-ILO  MOVE WS-K TO WS-IHI
           PERFORM 9110-RAND-INT
           MOVE WS-TENURE-OPT(WS-RI) TO L-TENURE(WS-LX)
           PERFORM 9100-RAND
           COMPUTE L-RATE(WS-LX) ROUNDED =
                   WS-RLO + (WS-RHI - WS-RLO) * WS-R
           IF WS-LX = WS-NLOANS
               MOVE WS-TARGET-EMI TO WS-SHARE
           ELSE
               PERFORM 9100-RAND
               COMPUTE WS-SHARE = WS-TARGET-EMI * (0.3 + 0.4 * WS-R)
           END-IF
           COMPUTE WS-TARGET-EMI = WS-TARGET-EMI - WS-SHARE
           IF WS-SHARE < 1500 MOVE 1500 TO WS-SHARE END-IF
      *    PRINCIPAL THAT THIS EMI REPAYS, ROUNDED TO 1000
           COMPUTE WS-RM  = L-RATE(WS-LX) / 1200
           COMPUTE WS-POW = (1 + WS-RM) ** L-TENURE(WS-LX)
           COMPUTE L-PRIN(WS-LX) = FUNCTION INTEGER(
                   WS-SHARE * (WS-POW - 1) / (WS-RM * WS-POW) / 1000
                   + 0.5) * 1000
           IF L-PRIN(WS-LX) < 25000
               MOVE 25000 TO L-PRIN(WS-LX)
           END-IF
           COMPUTE L-EMI(WS-LX) ROUNDED =
                   L-PRIN(WS-LX) * WS-RM * WS-POW / (WS-POW - 1)
      *    START: UP TO 60 MONTHS BEFORE HISTORY START, OR INSIDE IT
           COMPUTE WS-ILO = 0 - FUNCTION MIN(L-TENURE(WS-LX) - 6, 60)
           MOVE 20 TO WS-IHI
           PERFORM 9110-RAND-INT
           COMPUTE L-START-IDX(WS-LX) = WS-HS-IDX + WS-RI
           MOVE 1 TO WS-ILO  MOVE 28 TO WS-IHI  PERFORM 9110-RAND-INT
           MOVE WS-RI TO WS-DD
           MOVE L-START-IDX(WS-LX) TO WS-MI
           PERFORM 9310-INDEX-DATE
           MOVE WS-DATE TO L-START(WS-LX)
           PERFORM 9110-RAND-INT
           MOVE WS-RI TO L-DUE(WS-LX)
           MOVE WS-LX TO WS-SEQ
           STRING 'LN0' WS-CI WS-SEQ DELIMITED BY SIZE
               INTO L-ID(WS-LX)
           MOVE 'A' TO L-STATUS(WS-LX)
           MOVE 0 TO L-CMISS(WS-LX) L-PAID-CNT(WS-LX).

      *----------------------------------------------------------------*
      * ONE HISTORY MONTH (WS-M = 0..17 FROM HISTORY START)            *
      *----------------------------------------------------------------*
       3000-MONTH.
           COMPUTE WS-MI = WS-HS-IDX + WS-M
           PERFORM 3100-STRESS
           COMPUTE WS-SALARY = WS-INCOME * WS-INCF
           IF WS-EMP NOT = 'S'
               PERFORM 9100-RAND
               COMPUTE WS-SALARY = WS-SALARY * (0.8 + 0.4 * WS-R)
           END-IF
           PERFORM 9100-RAND
           COMPUTE WS-OTHER = WS-INCOME * 0.08 * WS-R
           COMPUTE WS-CREDITS = WS-SALARY + WS-OTHER
           MOVE 0 TO WS-SURGE
           IF HAS-EPISODE AND WS-EP-KIND NOT = 'I'
               COMPUTE WS-SURGE = 0.30 * WS-RAMP
               IF IN-SHOCK
                   COMPUTE WS-SURGE = WS-SURGE + 0.25
               END-IF
           END-IF
           PERFORM 9100-RAND
           COMPUTE WS-SPEND = WS-INCOME * WS-SPEND-RATIO
                 * (1 + 0.30 * WS-RAMP + WS-SURGE
                      - 0.06 + 0.12 * WS-R)
           IF IN-SHOCK AND WS-INCF < 0.5
               COMPUTE WS-SPEND = WS-SPEND * 0.85
           END-IF
           MOVE WS-BAL TO WS-START-BAL
           COMPUTE WS-BAL = WS-BAL + WS-CREDITS
           MOVE WS-BAL TO WS-LOW
           COMPUTE WS-BAL = WS-BAL - WS-SPEND * 0.5
           IF WS-BAL < WS-LOW MOVE WS-BAL TO WS-LOW END-IF
           MOVE 0 TO WS-BOUNCES WS-EMI-PAID
           PERFORM VARYING WS-LX FROM 1 BY 1 UNTIL WS-LX > WS-NLOANS
               PERFORM 3200-EMI
           END-PERFORM
           COMPUTE WS-BAL = WS-BAL - WS-SPEND * 0.5
           IF WS-BAL < 0 MOVE 0 TO WS-BAL END-IF
           IF WS-BAL > 4 * WS-INCOME
               COMPUTE WS-BAL = WS-BAL - (WS-BAL - 4 * WS-INCOME) * 0.5
           END-IF
           IF WS-BAL < WS-LOW MOVE WS-BAL TO WS-LOW END-IF
           IF WS-LOW < 0 MOVE 0 TO WS-LOW END-IF
           IF IN-SHOCK
               PERFORM 9100-RAND
               IF WS-R < 0.3 ADD 1 TO WS-BOUNCES END-IF
           END-IF
           PERFORM 9100-RAND
           COMPUTE WS-CC = WS-CC-BASE + 35 * WS-RAMP - 5 + 10 * WS-R
           IF WS-CC > 100 MOVE 100 TO WS-CC END-IF
           IF WS-CC < 0   MOVE 0   TO WS-CC END-IF
           PERFORM 3300-WRITE-TXN.

      *    PRE-WARNING RAMP 3 MONTHS BEFORE THE SHOCK, THEN THE SHOCK
       3100-STRESS.
           MOVE 0 TO WS-RAMP
           MOVE 'N' TO WS-SHOCK
           MOVE 1 TO WS-INCF
           IF HAS-EPISODE
               IF WS-M >= WS-EP-START - 3 AND WS-M < WS-EP-START
                   COMPUTE WS-RAMP = WS-M - WS-EP-START + 4
                   COMPUTE WS-RAMP = WS-RAMP / 3
               END-IF
               IF WS-M >= WS-EP-START
               AND WS-M < WS-EP-START + WS-EP-LEN
                   MOVE 1 TO WS-RAMP
                   MOVE 'Y' TO WS-SHOCK
                   IF WS-EP-KIND NOT = 'E'
                       PERFORM 9100-RAND
                       IF WS-EMP = 'S' AND WS-R < 0.65
                           MOVE 0 TO WS-INCF
                       ELSE
                           PERFORM 9100-RAND
                           COMPUTE WS-INCF = 0.25 + 0.35 * WS-R
                       END-IF
                   END-IF
               END-IF
           END-IF.

      *    ONE EMI OF ONE LOAN IN THIS MONTH (SAME RULES AS PYTHON)
       3200-EMI.
           COMPUTE WS-INST = WS-MI - L-START-IDX(WS-LX)
           IF WS-INST < 1 OR WS-INST > L-TENURE(WS-LX)
               EXIT PARAGRAPH
           END-IF
           MOVE L-DUE(WS-LX) TO WS-DD
           PERFORM 9310-INDEX-DATE
           MOVE WS-DATE TO WS-DUE-DATE
           IF WS-DUE-DATE > WS-END-DATE
               EXIT PARAGRAPH
           END-IF
           COMPUTE WS-DUE-INT = FUNCTION INTEGER-OF-DATE(WS-DUE-DATE)
           MOVE L-EMI(WS-LX) TO WS-AMT
           IF IN-SHOCK
               COMPUTE WS-RISK = 0.008 + 0.03 * WS-FRAG + 0.30 * WS-RAMP
           ELSE
               COMPUTE WS-RISK = 0.008 + 0.03 * WS-FRAG
                               + 0.105 * WS-RAMP
           END-IF
           PERFORM 9100-RAND
           IF WS-BAL >= WS-AMT AND WS-R > WS-RISK
               MOVE 'P' TO WS-STAT  MOVE 0 TO WS-DPD
               MOVE WS-AMT TO WS-PAID
               PERFORM 9100-RAND
               IF WS-R < 0.02 + 0.30 * WS-RAMP
                   MOVE 'L' TO WS-STAT
                   MOVE 1 TO WS-ILO  MOVE 9 TO WS-IHI
                   PERFORM 9110-RAND-INT
                   MOVE WS-RI TO WS-DPD
               END-IF
           ELSE
               PERFORM 3210-TROUBLE
           END-IF
           IF WS-STAT = 'M'
               ADD 1 TO L-CMISS(WS-LX)
               MOVE 0 TO WS-PAID-DATE
               COMPUTE WS-DPD = FUNCTION MIN(999,
                                WS-END-INT - WS-DUE-INT)
           ELSE
               MOVE 0 TO L-CMISS(WS-LX)
               COMPUTE WS-PAID-INT = WS-DUE-INT + WS-DPD
               IF WS-PAID-INT > WS-END-INT
                   MOVE 0 TO WS-PAID-DATE  MOVE 0 TO WS-PAID
                   MOVE 'M' TO WS-STAT
                   COMPUTE WS-DPD = WS-END-INT - WS-DUE-INT
               ELSE
                   COMPUTE WS-PAID-DATE =
                           FUNCTION DATE-OF-INTEGER(WS-PAID-INT)
               END-IF
           END-IF
           IF L-CMISS(WS-LX) >= 3
               MOVE 'D' TO L-STATUS(WS-LX)
           END-IF
           IF WS-STAT NOT = 'M'
               ADD 1 TO L-PAID-CNT(WS-LX)
           END-IF
           COMPUTE WS-BAL = WS-BAL - WS-PAID
           COMPUTE WS-EMI-PAID = WS-EMI-PAID + WS-PAID
           IF WS-BAL < WS-LOW MOVE WS-BAL TO WS-LOW END-IF
           PERFORM 3220-WRITE-REPAY.

       3210-TROUBLE.
           PERFORM 9100-RAND
           IF WS-BAL >= WS-AMT * 0.5 AND WS-R < 0.35
               MOVE 'R' TO WS-STAT
               MOVE 10 TO WS-ILO  MOVE 45 TO WS-IHI
               PERFORM 9110-RAND-INT
               MOVE WS-RI TO WS-DPD
               IF WS-BAL < WS-AMT
                   COMPUTE WS-PAID = WS-BAL * 0.9
               ELSE
                   COMPUTE WS-PAID = WS-AMT * 0.6
               END-IF
               EXIT PARAGRAPH
           END-IF
           PERFORM 9100-RAND
           IF WS-R < 0.55
           AND NOT (IN-SHOCK AND L-CMISS(WS-LX) >= 1)
               MOVE 'B' TO WS-STAT
               MOVE 6 TO WS-ILO  MOVE 40 TO WS-IHI
               PERFORM 9110-RAND-INT
               MOVE WS-RI TO WS-DPD
               MOVE WS-AMT TO WS-PAID
               ADD 1 TO WS-BOUNCES
               EXIT PARAGRAPH
           END-IF
           IF WS-BAL >= WS-AMT
               MOVE 'L' TO WS-STAT
               MOVE 10 TO WS-ILO  MOVE 35 TO WS-IHI
               PERFORM 9110-RAND-INT
               MOVE WS-RI TO WS-DPD
               MOVE WS-AMT TO WS-PAID
           ELSE
               MOVE 'M' TO WS-STAT  MOVE 0 TO WS-DPD  MOVE 0 TO WS-PAID
               ADD 1 TO WS-BOUNCES
           END-IF.

       3220-WRITE-REPAY.
           MOVE SPACES             TO REPAY-REC
           MOVE L-ID(WS-LX)        TO RP-LOAN-ID
           MOVE WS-CUST-ID         TO RP-CUST-ID
           MOVE WS-INST            TO RP-INST-NO
           MOVE WS-DUE-DATE        TO RP-DUE-DATE
           MOVE WS-PAID-DATE       TO RP-PAID-DATE
           COMPUTE RP-DUE-AMT  ROUNDED = WS-AMT
           COMPUTE RP-PAID-AMT ROUNDED = WS-PAID
           MOVE WS-DPD             TO RP-DPD
           MOVE WS-STAT            TO RP-STATUS
           ADD 1 TO WS-N-REPAY
      *    EVERY 250TH REPAYMENT GETS A NON-NUMERIC AMOUNT (DFSORT S01)
           IF FUNCTION MOD(WS-N-REPAY, 250) = 0
               MOVE '12A45O000' TO REPAY-REC(47:9)
               ADD 1 TO WS-N-DEFECT
           END-IF
           WRITE REPAY-REC
           MOVE 'REPAYOUT' TO WS-FILE PERFORM 9910-CHECK-WRITE.

       3300-WRITE-TXN.
           MOVE SPACES TO TXN-REC
           MOVE WS-CUST-ID TO TX-CUST-ID
           PERFORM 9320-INDEX-YYYYMM
           MOVE WS-T TO TX-YYYYMM
           COMPUTE TX-CREDITS ROUNDED = FUNCTION MIN(WS-CREDITS,
                                        9999999.99)
           COMPUTE TX-DEBITS  ROUNDED = FUNCTION MIN(
                   WS-SPEND + WS-EMI-PAID, 9999999.99)
           COMPUTE TX-SALARY  ROUNDED = FUNCTION MIN(WS-SALARY,
                                        9999999.99)
           COMPUTE TX-MIN-BAL ROUNDED = FUNCTION MIN(WS-LOW,
                                        9999999.99)
           COMPUTE TX-AVG-BAL ROUNDED = FUNCTION MIN(
                   (WS-START-BAL + WS-BAL) / 2, 9999999.99)
           COMPUTE TX-BOUNCES = FUNCTION MIN(WS-BOUNCES, 99)
           COMPUTE TX-CC-UTIL ROUNDED = WS-CC
           ADD 1 TO WS-N-TXN
           IF WS-FIRST-TXN = SPACES
               MOVE TXN-REC TO WS-FIRST-TXN
           END-IF
      *    EVERY 250TH MONTH RECORD GETS NON-NUMERIC DEBITS (S02)
           IF FUNCTION MOD(WS-N-TXN, 250) = 0
               MOVE 'N/A      ' TO TXN-REC(24:9)
               ADD 1 TO WS-N-DEFECT
           END-IF
           WRITE TXN-REC
           MOVE 'TXNOUT' TO WS-FILE PERFORM 9910-CHECK-WRITE.

      *----------------------------------------------------------------*
      * MASTER RECORDS AFTER THE HISTORY                               *
      *----------------------------------------------------------------*
       4000-WRITE-CUSTOMER.
           MOVE SPACES TO CUST-REC
           MOVE WS-CUST-ID TO CU-CUST-ID
           STRING FUNCTION TRIM(WS-FIRST-NAME) ' '
                  FUNCTION TRIM(WS-LAST-NAME)
                  DELIMITED BY SIZE INTO CU-CUST-NAME
           MOVE WS-CITY-NAME TO CU-CITY
           MOVE WS-EMP TO CU-EMP-TYPE
           MOVE WS-AGE TO CU-AGE
           COMPUTE CU-MONTHLY-INCOME ROUNDED = WS-INCOME
           COMPUTE CU-CREDIT-SCORE = FUNCTION INTEGER(WS-CREDIT)
           MOVE 2012 TO WS-ILO  MOVE 2023 TO WS-IHI
           PERFORM 9110-RAND-INT
           MOVE WS-RI TO WS-Y
           MOVE 1 TO WS-ILO  MOVE 12 TO WS-IHI  PERFORM 9110-RAND-INT
           MOVE WS-RI TO WS-MM
           MOVE 28 TO WS-IHI  PERFORM 9110-RAND-INT
           COMPUTE CU-OPEN-DATE = WS-Y * 10000 + WS-MM * 100 + WS-RI
           PERFORM 9100-RAND
           IF WS-R > 0.01
               MOVE 'A' TO CU-STATUS
           ELSE
               MOVE 'C' TO CU-STATUS
           END-IF
      *    ONE CUSTOMER IN 60 GETS A BAD FIELD (EWSVCUST C02-C08)
           IF FUNCTION MOD(WS-CI, 60) = 7
               ADD 1 TO WS-DEF-CUST  WS-N-DEFECT
               EVALUATE FUNCTION MOD(WS-DEF-CUST, 7)
                   WHEN 1  MOVE '4A2'       TO CUST-REC(60:3)
                   WHEN 2  MOVE '017'       TO CUST-REC(60:3)
                   WHEN 3  MOVE '000000000' TO CUST-REC(63:9)
                   WHEN 4  MOVE '950'       TO CUST-REC(72:3)
                   WHEN 5  MOVE '20231345'  TO CUST-REC(75:8)
                   WHEN 6  MOVE 'X'         TO CUST-REC(59:1)
                   WHEN OTHER MOVE 'Z'      TO CUST-REC(83:1)
               END-EVALUATE
           END-IF
           WRITE CUST-REC
           MOVE 'CUSTOUT' TO WS-FILE PERFORM 9910-CHECK-WRITE
           ADD 1 TO WS-N-CUST
      *    ONE IN 400 IS WRITTEN TWICE (ICETOOL DROPS THE DUPLICATE)
           IF FUNCTION MOD(WS-CI, 400) = 123
               MOVE 'DUPLICATE ENTRY' TO CU-CUST-NAME
               WRITE CUST-REC
               MOVE 'CUSTOUT' TO WS-FILE PERFORM 9910-CHECK-WRITE
               ADD 1 TO WS-N-DEFECT
           END-IF.

       4100-WRITE-LOANS.
           PERFORM VARYING WS-LX FROM 1 BY 1 UNTIL WS-LX > WS-NLOANS
               COMPUTE WS-ELAPSED = WS-END-IDX - L-START-IDX(WS-LX)
               IF WS-ELAPSED < 0 MOVE 0 TO WS-ELAPSED END-IF
               IF WS-ELAPSED > L-TENURE(WS-LX)
                   MOVE L-TENURE(WS-LX) TO WS-ELAPSED
               END-IF
               IF L-PAID-CNT(WS-LX) > 0
                   COMPUTE WS-OUTST = L-PRIN(WS-LX) * 1.02
                         * (1 - WS-ELAPSED / L-TENURE(WS-LX))
               ELSE
                   MOVE L-PRIN(WS-LX) TO WS-OUTST
               END-IF
               IF L-STATUS(WS-LX) NOT = 'D'
               AND L-START-IDX(WS-LX) + L-TENURE(WS-LX) <= WS-END-IDX
                   MOVE 'C' TO L-STATUS(WS-LX)
               END-IF
               MOVE SPACES TO LOAN-REC
               MOVE L-ID(WS-LX)      TO LN-LOAN-ID
               MOVE WS-CUST-ID       TO LN-CUST-ID
               MOVE L-TYPE(WS-LX)    TO LN-LOAN-TYPE
               COMPUTE LN-PRINCIPAL ROUNDED = L-PRIN(WS-LX)
               COMPUTE LN-INT-RATE  ROUNDED = L-RATE(WS-LX)
               MOVE L-TENURE(WS-LX)  TO LN-TENURE
               MOVE L-START(WS-LX)   TO LN-START-DATE
               COMPUTE LN-EMI-AMT   ROUNDED = L-EMI(WS-LX)
               MOVE L-DUE(WS-LX)     TO LN-DUE-DAY
               COMPUTE LN-OUTSTANDING ROUNDED = WS-OUTST
               MOVE L-STATUS(WS-LX)  TO LN-STATUS
               ADD 1 TO WS-N-LOAN
               IF WS-FIRST-LOAN = SPACES
                   MOVE LOAN-REC TO WS-FIRST-LOAN
               END-IF
      *        ONE LOAN IN 80 GETS A BAD FIELD (EWSVLOAN L02-L08)
               IF FUNCTION MOD(WS-N-LOAN, 80) = 40
                   ADD 1 TO WS-DEF-LOAN  WS-N-DEFECT
                   EVALUATE FUNCTION MOD(WS-DEF-LOAN, 5)
                       WHEN 1  MOVE '000000000' TO LOAN-REC(46:9)
                       WHEN 2  MOVE '000'       TO LOAN-REC(35:3)
                       WHEN 3  MOVE '20250231'  TO LOAN-REC(38:8)
                       WHEN 4  MOVE 'Q'         TO LOAN-REC(19:1)
                       WHEN OTHER MOVE 'Z'      TO LOAN-REC(68:1)
                   END-EVALUATE
               END-IF
               WRITE LOAN-REC
               MOVE 'LOANOUT' TO WS-FILE PERFORM 9910-CHECK-WRITE
           END-PERFORM.

       4200-WRITE-CONTACT.
           MOVE SPACES TO CONT-REC
           MOVE WS-CUST-ID TO CO-CUST-ID
           MOVE WS-CI TO WS-EMAIL-NO
           STRING FUNCTION LOWER-CASE(FUNCTION TRIM(WS-FIRST-NAME))
                  '.'
                  FUNCTION LOWER-CASE(FUNCTION TRIM(WS-LAST-NAME))
                  '.' WS-EMAIL-NO '@example.com'
                  DELIMITED BY SIZE INTO CO-EMAIL
           PERFORM 9100-RAND
           COMPUTE WS-MOBILE = 600000000 + FUNCTION INTEGER(
                   WS-R * 399999999)
           STRING '+91 9' WS-MOBILE DELIMITED BY SIZE INTO CO-MOBILE
           PERFORM 9100-RAND
           EVALUATE TRUE
               WHEN WS-R < 0.70  MOVE 'E' TO CO-CHANNEL
               WHEN WS-R < 0.90  MOVE 'S' TO CO-CHANNEL
               WHEN OTHER        MOVE 'N' TO CO-CHANNEL
           END-EVALUATE
           PERFORM 9100-RAND
           IF WS-R < 0.85
               MOVE 'Y' TO CO-CONSENT
           ELSE
               MOVE 'N' TO CO-CONSENT
           END-IF
           MOVE SPACES TO CO-RM-USER
           MOVE WS-END-DATE TO CO-UPD-DATE
           WRITE CONT-REC
           MOVE 'CONTOUT' TO WS-FILE PERFORM 9910-CHECK-WRITE.

      *    STATE FOR EWSTICK. EPISODE MONTHS 18+ LIE AFTER STARTDATE.
       4300-WRITE-SIMSTATE.
           MOVE SPACES TO SIM-REC
           MOVE WS-CUST-ID TO SM-CUST-ID
           MOVE WS-EMP TO SM-EMP-TYPE
           MOVE WS-CITY-NAME TO SM-CITY
           COMPUTE SM-FRAGILITY ROUNDED = WS-FRAG
           COMPUTE SM-INCOME ROUNDED = WS-INCOME
           MOVE WS-PAYDAY TO SM-PAYDAY SM-SAL-DUE-DAY
           COMPUTE SM-SPEND-RATE ROUNDED = WS-SPEND-RATIO
           COMPUTE SM-CC-BASE ROUNDED = WS-CC-BASE
           MOVE 0 TO SM-STRESS-DAY SM-STRESS-LEN
           MOVE SPACE TO SM-STRESS-KIND
           IF HAS-EPISODE AND WS-EP-START + WS-EP-LEN > 18
               ADD 1 TO WS-N-FUTURE
               MOVE WS-EP-KIND TO SM-STRESS-KIND
               IF WS-EP-START >= 18
                   MOVE 1 TO WS-ILO  MOVE 30 TO WS-IHI
                   PERFORM 9110-RAND-INT
                   COMPUTE SM-STRESS-DAY = (WS-EP-START - 18) * 30
                                         + WS-RI
                   COMPUTE SM-STRESS-LEN = WS-EP-LEN * 30
               ELSE
                   MOVE 1 TO SM-STRESS-DAY
                   COMPUTE SM-STRESS-LEN =
                           (WS-EP-START + WS-EP-LEN - 18) * 30
               END-IF
           END-IF
           EVALUATE TRUE
               WHEN SM-STRESS-KIND = 'I'  MOVE 'L' TO SM-PERSONA
               WHEN SM-STRESS-KIND = 'E'  MOVE 'O' TO SM-PERSONA
               WHEN SM-STRESS-KIND = 'B'  MOVE 'D' TO SM-PERSONA
               WHEN WS-EMP = 'S'          MOVE 'S' TO SM-PERSONA
               WHEN OTHER                 MOVE 'V' TO SM-PERSONA
           END-EVALUATE
           COMPUTE SM-BALANCE ROUNDED = WS-BAL
           COMPUTE SM-MTD-YYYYMM = WS-START / 100
           MOVE 0 TO SM-MTD-CREDITS SM-MTD-DEBITS SM-MTD-SALARY
                     SM-MTD-SUM-BAL SM-MTD-DAYS SM-MTD-BOUNCES
           COMPUTE SM-MTD-MIN-BAL ROUNDED = WS-BAL
           MOVE 'N' TO SM-SAL-PAID
           MOVE SPACES TO SM-SCN-FLAGS
           MOVE 0 TO SM-LOAN-MISS(1) SM-LOAN-MISS(2) SM-LOAN-MISS(3)
           PERFORM VARYING WS-LX FROM 1 BY 1 UNTIL WS-LX > WS-NLOANS
               COMPUTE SM-LOAN-MISS(WS-LX) =
                       FUNCTION MIN(L-CMISS(WS-LX), 9)
           END-PERFORM
           WRITE SIM-REC
           MOVE 'SIMOUT' TO WS-FILE PERFORM 9910-CHECK-WRITE.

      *----------------------------------------------------------------*
      * RECORDS WITHOUT A CUSTOMER (EWSMATCH M01 / M03), WRITTEN LAST  *
      *----------------------------------------------------------------*
       7000-ORPHANS.
           MOVE WS-FIRST-LOAN TO LOAN-REC
           MOVE 'LNX9999001' TO LN-LOAN-ID
           MOVE 'CUSTX999'   TO LN-CUST-ID
           WRITE LOAN-REC
           MOVE 'LOANOUT' TO WS-FILE PERFORM 9910-CHECK-WRITE
           MOVE WS-FIRST-TXN TO TXN-REC
           MOVE 'CUSTX998' TO TX-CUST-ID
           WRITE TXN-REC
           MOVE 'TXNOUT' TO WS-FILE PERFORM 9910-CHECK-WRITE
           ADD 2 TO WS-N-DEFECT.

       7500-CLOCK.
           MOVE SPACES TO CLOCK-REC
           MOVE WS-END-DATE TO CK-DATE
           MOVE 0 TO CK-DAY
           MOVE WS-SEED TO CK-SEED
           MOVE WS-START TO CK-START
           MOVE WS-COUNT TO CK-CUSTOMERS
           MOVE 'EWSGEN' TO CK-LAST-JOB
           MOVE 0 TO CK-LAST-RC
           WRITE CLOCK-REC
           MOVE 'CLOCKOUT' TO WS-FILE PERFORM 9910-CHECK-WRITE.

      *----------------------------------------------------------------*
      * HELPERS                                                        *
      *----------------------------------------------------------------*
       9100-RAND.
           COMPUTE WS-R = FUNCTION RANDOM.

      *    WS-RI = RANDOM INTEGER WS-ILO..WS-IHI
       9110-RAND-INT.
           PERFORM 9100-RAND
           COMPUTE WS-RI = WS-ILO
                 + FUNCTION INTEGER(WS-R * (WS-IHI - WS-ILO + 1)).

      *    WS-N = STANDARD NORMAL (SUM OF 12 UNIFORMS - 6)
       9120-NORMAL.
           MOVE -6 TO WS-N
           PERFORM 12 TIMES
               PERFORM 9100-RAND
               COMPUTE WS-N = WS-N + WS-R
           END-PERFORM.

      *    WS-DATE -> WS-MI (YEAR * 12 + MONTH - 1)
       9300-MONTH-INDEX.
           COMPUTE WS-Y = WS-DATE / 10000
           COMPUTE WS-T = WS-DATE / 100
           COMPUTE WS-MM = FUNCTION MOD(WS-T, 100)
           COMPUTE WS-MI = WS-Y * 12 + WS-MM - 1.

      *    WS-MI + DAY WS-DD -> WS-DATE
       9310-INDEX-DATE.
           COMPUTE WS-Y = WS-MI / 12
           COMPUTE WS-MM = WS-MI - WS-Y * 12 + 1
           COMPUTE WS-DATE = WS-Y * 10000 + WS-MM * 100 + WS-DD.

      *    WS-MI -> WS-T = YYYYMM
       9320-INDEX-YYYYMM.
           COMPUTE WS-Y = WS-MI / 12
           COMPUTE WS-T = WS-Y * 100 + WS-MI - WS-Y * 12 + 1.

       9900-CHECK-OPEN.
           IF WS-FS NOT = '00'
               DISPLAY 'EWSGEN OPEN ERROR ' WS-FILE ' FS ' WS-FS
               MOVE 16 TO RETURN-CODE
               STOP RUN
           END-IF.

       9910-CHECK-WRITE.
           IF WS-FS NOT = '00'
               DISPLAY 'EWSGEN WRITE ERROR ' WS-FILE ' FS ' WS-FS
               MOVE 16 TO RETURN-CODE
               STOP RUN
           END-IF.
