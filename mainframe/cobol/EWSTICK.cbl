       IDENTIFICATION DIVISION.
       PROGRAM-ID. EWSTICK.
      *================================================================*
      * EWSTICK - SIMULATE ONE BUSINESS DAY OF THE BANK                *
      *                                                                *
      *   PARM='YYYYMMDD'  THE DAY TO SIMULATE. IT MUST BE THE DAY     *
      *                    AFTER THE CLOCK, SO A DAY CANNOT BE SKIPPED *
      *                    OR RUN TWICE. NO PARM = THE NEXT DAY.       *
      *                                                                *
      *   CLOCKIN  EWS.SIMCLOCK       CLOCKOUT EWS.SIMCLOCK.NEW        *
      *   SIMIN    EWS.SIMSTATE       SIMOUT   EWS.SIMSTATE.NEW        *
      *   LOANIN   EWS.LOANMAST       LOANOUT  EWS.LOANMAST.NEW        *
      *   SCENIN   EWS.PARMLIB(SCENARIO)                               *
      *   REPAYOUT TODAY'S REPAYHST RECORDS (APPENDED BY THE NEXT STEP)*
      *   TXNOUT   TXNSUMM RECORDS, ONLY ON THE LAST DAY OF A MONTH    *
      *   DAYOUT   EWS.DAYTXN(+1)  EVERY ACCOUNT EVENT OF THE DAY      *
      *                                                                *
      *   SIMSTATE AND LOANMAST ARE IN CUSTOMER ORDER; LOANS OF        *
      *   CUSTOMERS NOT IN SIMSTATE AND INVALID LOANS ARE COPIED       *
      *   UNCHANGED. THE RANDOM SEED OF DAY N IS CK-SEED + N, SO A     *
      *   DAY RUN AGAIN FROM THE SAME FILES GIVES THE SAME RESULT.     *
      *                                                                *
      *   PER CUSTOMER AND DAY (RULES OF ML/GENERATE_DATA.PY, DAILY):  *
      *     SALARY ON PAYDAY (STOPPED OR CUT IN AN INCOME SHOCK OR A   *
      *     JOBLOSS SCENARIO, LATE IN A SALDELAY SCENARIO), SOMETIMES  *
      *     ANOTHER CREDIT, DAILY SPENDING THAT DRIFTS UP 90 DAYS      *
      *     BEFORE A STRESS EPISODE, EMIS DUE TODAY PAID ON TIME,      *
      *     LATE, PARTLY, BOUNCED OR MISSED. 3 MISSED EMIS IN A ROW    *
      *     MAKE THE LOAN D (DEFAULT). ON THE LAST DAY OF THE MONTH    *
      *     THE MONTH-TO-DATE TOTALS BECOME A TXNSUMM RECORD.          *
      *                                                                *
      *   RETURN CODE  0 OK   8 WRONG DATE   16 FILE ERROR             *
      *================================================================*
       ENVIRONMENT DIVISION.
       INPUT-OUTPUT SECTION.
       FILE-CONTROL.
           SELECT CLOCK-IN  ASSIGN TO CLOCKIN  FILE STATUS IS WS-FS.
           SELECT CLOCK-OUT ASSIGN TO CLOCKOUT FILE STATUS IS WS-FS.
           SELECT SIM-IN    ASSIGN TO SIMIN    FILE STATUS IS WS-FS.
           SELECT SIM-OUT   ASSIGN TO SIMOUT   FILE STATUS IS WS-FS.
           SELECT LOAN-IN   ASSIGN TO LOANIN   FILE STATUS IS WS-FS.
           SELECT LOAN-OUT  ASSIGN TO LOANOUT  FILE STATUS IS WS-FS.
           SELECT SCEN-IN   ASSIGN TO SCENIN   FILE STATUS IS WS-FS.
           SELECT REPAY-OUT ASSIGN TO REPAYOUT FILE STATUS IS WS-FS.
           SELECT TXN-OUT   ASSIGN TO TXNOUT   FILE STATUS IS WS-FS.
           SELECT DAY-OUT   ASSIGN TO DAYOUT   FILE STATUS IS WS-FS.

       DATA DIVISION.
       FILE SECTION.
       FD  CLOCK-IN  RECORDING MODE F.
       01  CLOCK-IN-REC              PIC X(80).
       FD  CLOCK-OUT RECORDING MODE F.
           COPY CLOCKREC.
       FD  SIM-IN    RECORDING MODE F.
       01  SIM-IN-REC                PIC X(160).
       FD  SIM-OUT   RECORDING MODE F.
           COPY SIMREC.
       FD  LOAN-IN   RECORDING MODE F.
       01  LOAN-IN-REC               PIC X(80).
       FD  LOAN-OUT  RECORDING MODE F.
           COPY LOANREC.
       FD  SCEN-IN   RECORDING MODE F.
       01  SCEN-LINE                 PIC X(80).
       FD  REPAY-OUT RECORDING MODE F.
           COPY REPAYREC.
       FD  TXN-OUT   RECORDING MODE F.
           COPY TXNREC.
       FD  DAY-OUT   RECORDING MODE F.
           COPY DAYTXN.

       WORKING-STORAGE SECTION.
       01  WS-FS                     PIC XX.
       01  WS-FILE                   PIC X(8).
       01  WS-SIM-EOF                PIC X     VALUE 'N'.
           88  SIM-EOF                         VALUE 'Y'.
       01  WS-LOAN-EOF               PIC X     VALUE 'N'.
           88  LOAN-EOF                        VALUE 'Y'.
       01  WS-SIM-KEY                PIC X(8).
       01  WS-LOAN-KEY               PIC X(8).
       01  WS-SAVE-LOAN              PIC X(80).

      *    CALENDAR
       01  WS-TODAY                  PIC 9(8).
       01  WS-TODAY-INT              PIC S9(9) COMP.
       01  WS-TOMORROW               PIC 9(8).
       01  WS-DAYNO                  PIC S9(9) COMP.
       01  WS-SEED                   PIC 9(9).
       01  WS-YYYYMM                 PIC 9(6).
       01  WS-DOM                    PIC 99.
       01  WS-MONTH-END              PIC X.
           88  MONTH-END                       VALUE 'Y'.
       01  WS-MI                     PIC S9(9) COMP.
       01  WS-LMI                    PIC S9(9) COMP.
       01  WS-Y                      PIC S9(9) COMP.
       01  WS-T                      PIC S9(9) COMP.
       01  WS-MM                     PIC S9(9) COMP.
       01  WS-DATE                   PIC 9(8).

      *    SCENARIOS FROM PARMLIB(SCENARIO)
       01  WS-NSCEN                  PIC S9(4) COMP VALUE 0.
       01  WS-SX                     PIC S9(4) COMP.
       01  WS-SCENARIOS.
           05  WS-SCN OCCURS 20.
               10  SC-TYPE           PIC X(8).
               10  SC-FROM           PIC 9(5).
               10  SC-TO             PIC 9(5).
               10  SC-FKEY           PIC X(4).
               10  SC-FVAL           PIC X(20).
               10  SC-STRENGTH       PIC 9(3)V99.
       01  WS-SCN-LINE.
           05  SL-TYPE               PIC X(8).
           05  FILLER                PIC X.
           05  SL-FROM               PIC X(5).
           05  FILLER                PIC X.
           05  SL-TO                 PIC X(5).
           05  FILLER                PIC X.
           05  SL-FKEY               PIC X(4).
           05  FILLER                PIC X.
           05  SL-FVAL               PIC X(20).
           05  FILLER                PIC X.
           05  SL-STRENGTH           PIC X(6).
           05  FILLER                PIC X(28).
       01  WS-SCN-EOF                PIC X.
       01  WS-MATCH                  PIC X.
       01  WS-ACTIVE                 PIC X.
       01  WS-RATEHIKE               COMP-2.
       01  WS-SPENDUP                COMP-2.
       01  WS-SCN-TAG                PIC X(8).

      *    LOANS OF THE CURRENT CUSTOMER
       01  WS-NLOANS                 PIC S9(4) COMP.
       01  WS-LX                     PIC S9(4) COMP.
       01  WS-SEQ                    PIC S9(4) COMP.
       01  WS-LOANS.
           05  WS-LOAN-SLOT OCCURS 5.
               10  WS-LOAN-DATA      PIC X(80).
               10  WS-LOAN-OK        PIC X.

      *    RANDOM, MONEY, DAY STATE
       01  WS-R                      COMP-2.
       01  WS-ILO                    PIC S9(9) COMP.
       01  WS-IHI                    PIC S9(9) COMP.
       01  WS-RI                     PIC S9(9) COMP.
       01  WS-BAL                    COMP-2.
       01  WS-INCOME                 COMP-2.
       01  WS-FRAG                   COMP-2.
       01  WS-RAMP                   COMP-2.
       01  WS-SHOCK                  PIC X.
           88  IN-SHOCK                        VALUE 'Y'.
       01  WS-SD                     PIC S9(9) COMP.
       01  WS-INCF                   COMP-2.
       01  WS-AMT                    COMP-2.
       01  WS-SURGE                  COMP-2.
       01  WS-SPEND                  COMP-2.
       01  WS-RISK                   COMP-2.
       01  WS-PAID                   COMP-2.
       01  WS-DPD                    PIC S9(9) COMP.
       01  WS-STAT                   PIC X.
       01  WS-INST                   PIC S9(9) COMP.
       01  WS-INT                    COMP-2.
       01  WS-OUTST                  COMP-2.
       01  WS-CC                     COMP-2.
       01  WS-EV-TYPE                PIC X(3).
       01  WS-EV-LOAN                PIC X(10).
       01  WS-EV-AMT                 COMP-2.
       01  WS-EV-STATUS              PIC X.
       01  WS-EV-DPD                 PIC S9(9) COMP.

       01  WS-COUNTS.
           05  WS-N-CUST             PIC 9(9)  VALUE 0.
           05  WS-N-EMI              PIC 9(9)  VALUE 0.
           05  WS-N-PAID             PIC 9(9)  VALUE 0.
           05  WS-N-LATE             PIC 9(9)  VALUE 0.
           05  WS-N-BOUNCE           PIC 9(9)  VALUE 0.
           05  WS-N-MISSED           PIC 9(9)  VALUE 0.
           05  WS-N-SALARY           PIC 9(9)  VALUE 0.
           05  WS-N-NOSAL            PIC 9(9)  VALUE 0.
           05  WS-N-EVENTS           PIC 9(9)  VALUE 0.
           05  WS-N-TXN              PIC 9(9)  VALUE 0.
           05  WS-N-STRESS           PIC 9(9)  VALUE 0.
           05  WS-N-SCNHIT           PIC 9(9)  VALUE 0.
           05  WS-N-DEFAULT          PIC 9(9)  VALUE 0.
           05  WS-N-PASS             PIC 9(9)  VALUE 0.

       LINKAGE SECTION.
       01  PARM-AREA.
           05  PARM-LEN              PIC S9(4) COMP.
           05  PARM-DATA             PIC X(20).

       PROCEDURE DIVISION USING PARM-AREA.
       0000-MAIN.
           PERFORM 1000-INIT
           PERFORM 2000-READ-SIM
           PERFORM 2100-READ-LOAN
           PERFORM UNTIL SIM-EOF
               PERFORM 3000-CUSTOMER
               PERFORM 2000-READ-SIM
           END-PERFORM
      *    LOANS AFTER THE LAST CUSTOMER (E.G. ORPHANS) PASS THROUGH
           PERFORM UNTIL LOAN-EOF
               PERFORM 2200-PASS-LOAN
           END-PERFORM
           PERFORM 8000-CLOCK
           CLOSE CLOCK-IN CLOCK-OUT SIM-IN SIM-OUT LOAN-IN LOAN-OUT
                 REPAY-OUT TXN-OUT DAY-OUT
           DISPLAY 'EWSTICK DAY           ' WS-DAYNO ' ' WS-TODAY
           DISPLAY 'EWSTICK CUSTOMERS     ' WS-N-CUST
           DISPLAY 'EWSTICK IN STRESS     ' WS-N-STRESS
           DISPLAY 'EWSTICK SCENARIO HITS ' WS-N-SCNHIT
           DISPLAY 'EWSTICK SALARIES PAID ' WS-N-SALARY
           DISPLAY 'EWSTICK SALARY NOT PAID ' WS-N-NOSAL
           DISPLAY 'EWSTICK EMIS DUE      ' WS-N-EMI
           DISPLAY 'EWSTICK   ON TIME     ' WS-N-PAID
           DISPLAY 'EWSTICK   LATE/PARTIAL' WS-N-LATE
           DISPLAY 'EWSTICK   BOUNCED     ' WS-N-BOUNCE
           DISPLAY 'EWSTICK   MISSED      ' WS-N-MISSED
           DISPLAY 'EWSTICK NEW DEFAULTS  ' WS-N-DEFAULT
           DISPLAY 'EWSTICK EVENTS        ' WS-N-EVENTS
           DISPLAY 'EWSTICK MONTH RECORDS ' WS-N-TXN
           DISPLAY 'EWSTICK LOANS COPIED  ' WS-N-PASS
           MOVE 0 TO RETURN-CODE
           GOBACK.

      *----------------------------------------------------------------*
      * CLOCK, DATE CHECK, SEED, SCENARIOS, FILES                      *
      *----------------------------------------------------------------*
       1000-INIT.
           OPEN INPUT CLOCK-IN
           MOVE 'CLOCKIN' TO WS-FILE PERFORM 9900-CHECK-OPEN
      *    THE RECORD AREA OF AN FD EXISTS ONLY AFTER OPEN
           OPEN OUTPUT CLOCK-OUT
           MOVE 'CLOCKOUT' TO WS-FILE PERFORM 9900-CHECK-OPEN
           READ CLOCK-IN
               AT END
                   DISPLAY 'EWSTICK SIMCLOCK IS EMPTY - RUN EWSINIT'
                   MOVE 16 TO RETURN-CODE
                   STOP RUN
           END-READ
           MOVE CLOCK-IN-REC TO CLOCK-REC
           COMPUTE WS-TODAY-INT = FUNCTION INTEGER-OF-DATE(CK-DATE) + 1
           COMPUTE WS-TODAY = FUNCTION DATE-OF-INTEGER(WS-TODAY-INT)
           IF PARM-LEN >= 8 AND PARM-DATA(1:8) IS NUMERIC
               IF PARM-DATA(1:8) NOT = WS-TODAY
                   DISPLAY 'EWSTICK PARM ' PARM-DATA(1:8)
                           ' IS NOT THE NEXT DAY ' WS-TODAY
                           ' (CLOCK ' CK-DATE ')'
                   MOVE 8 TO RETURN-CODE
                   STOP RUN
               END-IF
           END-IF
           COMPUTE WS-DAYNO = CK-DAY + 1
           COMPUTE WS-SEED = CK-SEED + WS-DAYNO
           COMPUTE WS-R = FUNCTION RANDOM(WS-SEED)
           COMPUTE WS-YYYYMM = WS-TODAY / 100
           MOVE WS-TODAY(7:2) TO WS-DOM
           MOVE WS-TODAY TO WS-DATE
           PERFORM 9300-MONTH-INDEX
           COMPUTE WS-TOMORROW =
                   FUNCTION DATE-OF-INTEGER(WS-TODAY-INT + 1)
           IF WS-TOMORROW(7:2) = '01'
               MOVE 'Y' TO WS-MONTH-END
           ELSE
               MOVE 'N' TO WS-MONTH-END
           END-IF
           PERFORM 1100-SCENARIOS
           OPEN INPUT SIM-IN
           MOVE 'SIMIN' TO WS-FILE PERFORM 9900-CHECK-OPEN
           OPEN INPUT LOAN-IN
           MOVE 'LOANIN' TO WS-FILE PERFORM 9900-CHECK-OPEN
           OPEN OUTPUT SIM-OUT
           MOVE 'SIMOUT' TO WS-FILE PERFORM 9900-CHECK-OPEN
           OPEN OUTPUT LOAN-OUT
           MOVE 'LOANOUT' TO WS-FILE PERFORM 9900-CHECK-OPEN
           OPEN OUTPUT REPAY-OUT
           MOVE 'REPAYOUT' TO WS-FILE PERFORM 9900-CHECK-OPEN
           OPEN OUTPUT TXN-OUT
           MOVE 'TXNOUT' TO WS-FILE PERFORM 9900-CHECK-OPEN
           OPEN OUTPUT DAY-OUT
           MOVE 'DAYOUT' TO WS-FILE PERFORM 9900-CHECK-OPEN.

       1100-SCENARIOS.
           OPEN INPUT SCEN-IN
           IF WS-FS NOT = '00'
               DISPLAY 'EWSTICK NO SCENARIO MEMBER - NONE APPLIED'
               EXIT PARAGRAPH
           END-IF
           MOVE 'N' TO WS-SCN-EOF
           PERFORM UNTIL WS-SCN-EOF = 'Y'
               READ SCEN-IN
                   AT END MOVE 'Y' TO WS-SCN-EOF
                   NOT AT END PERFORM 1110-SCENARIO-LINE
               END-READ
           END-PERFORM
           CLOSE SCEN-IN.

       1110-SCENARIO-LINE.
           IF SCEN-LINE(1:1) = '*' OR SCEN-LINE = SPACES
           OR WS-NSCEN >= 20
               EXIT PARAGRAPH
           END-IF
           MOVE SCEN-LINE TO WS-SCN-LINE
           IF SL-FROM IS NOT NUMERIC OR SL-TO IS NOT NUMERIC
           OR FUNCTION TEST-NUMVAL(SL-STRENGTH) NOT = 0
           OR (SL-TYPE NOT = 'JOBLOSS' AND SL-TYPE NOT = 'SALDELAY'
               AND SL-TYPE NOT = 'RATEHIKE' AND SL-TYPE NOT = 'SPENDUP')
               DISPLAY 'EWSTICK SCENARIO LINE IGNORED: ' SCEN-LINE
               EXIT PARAGRAPH
           END-IF
           ADD 1 TO WS-NSCEN
           MOVE SL-TYPE TO SC-TYPE(WS-NSCEN)
           MOVE SL-FROM TO SC-FROM(WS-NSCEN)
           MOVE SL-TO   TO SC-TO(WS-NSCEN)
           MOVE SL-FKEY TO SC-FKEY(WS-NSCEN)
           MOVE FUNCTION UPPER-CASE(SL-FVAL) TO SC-FVAL(WS-NSCEN)
           COMPUTE SC-STRENGTH(WS-NSCEN) = FUNCTION NUMVAL(SL-STRENGTH)
           DISPLAY 'EWSTICK SCENARIO ' SL-TYPE ' DAYS ' SL-FROM '-'
                   SL-TO ' ' SL-FKEY ' ' SL-FVAL ' ' SL-STRENGTH.

      *----------------------------------------------------------------*
      * READING                                                        *
      *----------------------------------------------------------------*
       2000-READ-SIM.
           READ SIM-IN
               AT END
                   SET SIM-EOF TO TRUE
                   MOVE HIGH-VALUES TO WS-SIM-KEY
               NOT AT END
                   MOVE SIM-IN-REC TO SIM-REC
                   MOVE SM-CUST-ID TO WS-SIM-KEY
           END-READ.

       2100-READ-LOAN.
           READ LOAN-IN
               AT END
                   SET LOAN-EOF TO TRUE
                   MOVE HIGH-VALUES TO WS-LOAN-KEY
               NOT AT END
                   MOVE LOAN-IN-REC(11:8) TO WS-LOAN-KEY
           END-READ.

       2200-PASS-LOAN.
           MOVE LOAN-IN-REC TO LOAN-REC
           WRITE LOAN-REC
           MOVE 'LOANOUT' TO WS-FILE PERFORM 9910-CHECK-WRITE
           ADD 1 TO WS-N-PASS
           PERFORM 2100-READ-LOAN.

      *----------------------------------------------------------------*
      * ONE CUSTOMER                                                   *
      *----------------------------------------------------------------*
       3000-CUSTOMER.
           ADD 1 TO WS-N-CUST
      *    LOANS OF EARLIER (UNKNOWN) CUSTOMERS PASS THROUGH
           PERFORM UNTIL LOAN-EOF OR WS-LOAN-KEY >= WS-SIM-KEY
               PERFORM 2200-PASS-LOAN
           END-PERFORM
           MOVE 0 TO WS-NLOANS
           PERFORM UNTIL LOAN-EOF OR WS-LOAN-KEY NOT = WS-SIM-KEY
               IF WS-NLOANS < 5
                   ADD 1 TO WS-NLOANS
                   MOVE LOAN-IN-REC TO WS-LOAN-DATA(WS-NLOANS)
                   PERFORM 3010-CHECK-LOAN
                   PERFORM 2100-READ-LOAN
               ELSE
                   PERFORM 2200-PASS-LOAN
               END-IF
           END-PERFORM
           COMPUTE WS-BAL = SM-BALANCE
           COMPUTE WS-INCOME = SM-INCOME
           COMPUTE WS-FRAG = SM-FRAGILITY
           PERFORM 3100-NEW-MONTH
           PERFORM 3200-SCENARIO-DRAW
           PERFORM 3300-STRESS
           PERFORM 3400-SALARY
           PERFORM 3500-OTHER-CREDIT
           PERFORM 3600-SPENDING
           PERFORM VARYING WS-LX FROM 1 BY 1 UNTIL WS-LX > WS-NLOANS
               MOVE WS-LOAN-DATA(WS-LX) TO LOAN-REC
               IF WS-LOAN-OK(WS-LX) = 'Y' AND LN-STATUS = 'A'
               AND LN-DUE-DAY = WS-DOM
                   PERFORM 3700-EMI
                   MOVE LOAN-REC TO WS-LOAN-DATA(WS-LX)
               END-IF
           END-PERFORM
           IF IN-SHOCK
               PERFORM 9100-RAND
               IF WS-R < 0.01
                   ADD 1 TO SM-MTD-BOUNCES
               END-IF
           END-IF
           PERFORM 3800-END-OF-DAY
           PERFORM VARYING WS-LX FROM 1 BY 1 UNTIL WS-LX > WS-NLOANS
               MOVE WS-LOAN-DATA(WS-LX) TO LOAN-REC
               WRITE LOAN-REC
               MOVE 'LOANOUT' TO WS-FILE PERFORM 9910-CHECK-WRITE
           END-PERFORM
           WRITE SIM-REC
           MOVE 'SIMOUT' TO WS-FILE PERFORM 9910-CHECK-WRITE.

      *    A LOAN IS SIMULATED ONLY WHEN EVERY FIELD WE USE IS VALID
       3010-CHECK-LOAN.
           MOVE WS-LOAN-DATA(WS-NLOANS) TO LOAN-REC
           MOVE 'N' TO WS-LOAN-OK(WS-NLOANS)
           IF LN-TYPE-VALID AND LN-STATUS-VALID
           AND LN-TENURE IS NUMERIC AND LN-EMI-AMT IS NUMERIC
           AND LN-DUE-DAY IS NUMERIC AND LN-START-DATE IS NUMERIC
           AND LN-OUTSTANDING IS NUMERIC AND LN-INT-RATE IS NUMERIC
               IF LN-TENURE > 0 AND LN-EMI-AMT > 0
               AND LN-DUE-DAY >= 1 AND LN-DUE-DAY <= 28
               AND FUNCTION TEST-DATE-YYYYMMDD(LN-START-DATE) = 0
                   MOVE 'Y' TO WS-LOAN-OK(WS-NLOANS)
               END-IF
           END-IF.

      *    FIRST DAY OF A MONTH: START NEW MONTH-TO-DATE TOTALS
       3100-NEW-MONTH.
           IF SM-MTD-YYYYMM = WS-YYYYMM
               EXIT PARAGRAPH
           END-IF
           MOVE WS-YYYYMM TO SM-MTD-YYYYMM
           MOVE 0 TO SM-MTD-CREDITS SM-MTD-DEBITS SM-MTD-SALARY
                     SM-MTD-SUM-BAL SM-MTD-DAYS SM-MTD-BOUNCES
           MOVE SM-BALANCE TO SM-MTD-MIN-BAL
           MOVE 'N' TO SM-SAL-PAID
           MOVE SM-PAYDAY TO SM-SAL-DUE-DAY
           MOVE 'SALDELAY' TO WS-SCN-TAG
           PERFORM 9200-SCENARIO-ACTIVE
           IF WS-ACTIVE = 'Y'
               MOVE 5 TO WS-ILO  MOVE 15 TO WS-IHI
               PERFORM 9110-RAND-INT
               COMPUTE SM-SAL-DUE-DAY =
                       FUNCTION MIN(28, SM-PAYDAY + WS-RI)
           END-IF.

      *    DRAW ONCE PER CUSTOMER AND SCENARIO WHETHER IT HITS THEM
       3200-SCENARIO-DRAW.
           PERFORM VARYING WS-SX FROM 1 BY 1 UNTIL WS-SX > WS-NSCEN
               IF WS-DAYNO >= SC-FROM(WS-SX)
               AND (SC-TO(WS-SX) = 0 OR WS-DAYNO <= SC-TO(WS-SX))
                   EVALUATE SC-TYPE(WS-SX)
                       WHEN 'JOBLOSS'
                           IF SM-SCN-JOBLOSS = SPACE
                               PERFORM 3210-DRAW
                               MOVE WS-MATCH TO SM-SCN-JOBLOSS
                           END-IF
                       WHEN 'SALDELAY'
                           IF SM-SCN-SALDELAY = SPACE
                               PERFORM 3210-DRAW
                               MOVE WS-MATCH TO SM-SCN-SALDELAY
                           END-IF
                       WHEN 'RATEHIKE'
                           IF SM-SCN-RATEHIKE = SPACE
                               MOVE 'Y' TO SM-SCN-RATEHIKE
                           END-IF
                       WHEN 'SPENDUP'
                           IF SM-SCN-SPENDUP = SPACE
                               PERFORM 3210-DRAW
                               MOVE WS-MATCH TO SM-SCN-SPENDUP
                           END-IF
                   END-EVALUATE
               END-IF
           END-PERFORM.

      *    WS-MATCH = Y WHEN THE FILTER FITS AND THE DRAW HITS
       3210-DRAW.
           MOVE 'N' TO WS-MATCH
           EVALUATE SC-FKEY(WS-SX)
               WHEN 'CITY'
                   IF FUNCTION UPPER-CASE(SM-CITY) = SC-FVAL(WS-SX)
                       MOVE 'Y' TO WS-MATCH
                   END-IF
               WHEN 'EMP '
                   IF SM-EMP-TYPE = SC-FVAL(WS-SX)(1:1)
                       MOVE 'Y' TO WS-MATCH
                   END-IF
               WHEN OTHER
                   MOVE 'Y' TO WS-MATCH
           END-EVALUATE
           IF WS-MATCH = 'Y'
               PERFORM 9100-RAND
               IF WS-R >= SC-STRENGTH(WS-SX)
                   MOVE 'N' TO WS-MATCH
               ELSE
                   ADD 1 TO WS-N-SCNHIT
               END-IF
           END-IF.

      *    RAMP 0->1 OVER THE 90 DAYS BEFORE THE EPISODE, THEN SHOCK
       3300-STRESS.
           MOVE 0 TO WS-RAMP
           MOVE 'N' TO WS-SHOCK
           IF SM-STRESS-DAY > 0
               MOVE SM-STRESS-DAY TO WS-SD
               IF WS-DAYNO >= WS-SD - 90 AND WS-DAYNO < WS-SD
                   COMPUTE WS-RAMP = WS-DAYNO - WS-SD + 90
                   COMPUTE WS-RAMP = WS-RAMP / 90
               END-IF
               IF WS-DAYNO >= WS-SD
               AND WS-DAYNO < WS-SD + SM-STRESS-LEN
                   MOVE 1 TO WS-RAMP
                   MOVE 'Y' TO WS-SHOCK
                   ADD 1 TO WS-N-STRESS
               END-IF
           END-IF.

       3400-SALARY.
           IF SM-SAL-PAID = 'Y' OR WS-DOM < SM-SAL-DUE-DAY
               EXIT PARAGRAPH
           END-IF
           MOVE 'Y' TO SM-SAL-PAID
           MOVE 1 TO WS-INCF
           IF IN-SHOCK AND SM-STRESS-KIND NOT = 'E'
               PERFORM 9100-RAND
               IF SM-EMP-TYPE = 'S' AND WS-R < 0.65
                   MOVE 0 TO WS-INCF
               ELSE
                   PERFORM 9100-RAND
                   COMPUTE WS-INCF = 0.25 + 0.35 * WS-R
               END-IF
           END-IF
           MOVE 'JOBLOSS' TO WS-SCN-TAG
           PERFORM 9200-SCENARIO-ACTIVE
           IF WS-ACTIVE = 'Y'
               MOVE 0 TO WS-INCF
           END-IF
           COMPUTE WS-AMT = WS-INCOME * WS-INCF
           IF SM-EMP-TYPE NOT = 'S'
               PERFORM 9100-RAND
               COMPUTE WS-AMT = WS-AMT * (0.8 + 0.4 * WS-R)
           END-IF
           IF WS-AMT <= 0
               ADD 1 TO WS-N-NOSAL
               EXIT PARAGRAPH
           END-IF
           ADD 1 TO WS-N-SALARY
           COMPUTE WS-BAL = WS-BAL + WS-AMT
           COMPUTE SM-MTD-CREDITS ROUNDED = SM-MTD-CREDITS + WS-AMT
           COMPUTE SM-MTD-SALARY  ROUNDED = SM-MTD-SALARY + WS-AMT
           MOVE 'SAL' TO WS-EV-TYPE  MOVE SPACES TO WS-EV-LOAN
           MOVE WS-AMT TO WS-EV-AMT  MOVE SPACE TO WS-EV-STATUS
           MOVE 0 TO WS-EV-DPD
           PERFORM 9500-EVENT.

      *    ABOUT 3 OTHER CREDITS A MONTH, 4% OF INCOME ON AVERAGE
       3500-OTHER-CREDIT.
           PERFORM 9100-RAND
           IF WS-R >= 0.10
               EXIT PARAGRAPH
           END-IF
           PERFORM 9100-RAND
           COMPUTE WS-AMT = WS-INCOME * 0.027 * WS-R
           IF WS-AMT < 1
               EXIT PARAGRAPH
           END-IF
           COMPUTE WS-BAL = WS-BAL + WS-AMT
           COMPUTE SM-MTD-CREDITS ROUNDED = SM-MTD-CREDITS + WS-AMT
           MOVE 'CRD' TO WS-EV-TYPE  MOVE SPACES TO WS-EV-LOAN
           MOVE WS-AMT TO WS-EV-AMT  MOVE SPACE TO WS-EV-STATUS
           MOVE 0 TO WS-EV-DPD
           PERFORM 9500-EVENT.

       3600-SPENDING.
           MOVE 0 TO WS-SURGE
           IF SM-STRESS-KIND = 'E' OR SM-STRESS-KIND = 'B'
               COMPUTE WS-SURGE = 0.30 * WS-RAMP
               IF IN-SHOCK
                   COMPUTE WS-SURGE = WS-SURGE + 0.25
               END-IF
           END-IF
           PERFORM 9100-RAND
           COMPUTE WS-SPEND = WS-INCOME * SM-SPEND-RATE / 30
                 * (1 + 0.30 * WS-RAMP + WS-SURGE - 0.06 + 0.12 * WS-R)
           IF IN-SHOCK AND SM-STRESS-KIND NOT = 'E'
               COMPUTE WS-SPEND = WS-SPEND * 0.85
           END-IF
           MOVE 'SPENDUP' TO WS-SCN-TAG
           PERFORM 9200-SCENARIO-ACTIVE
           IF WS-ACTIVE = 'Y'
               COMPUTE WS-SPEND = WS-SPEND * (1 + WS-SPENDUP)
           END-IF
           COMPUTE WS-BAL = WS-BAL - WS-SPEND
           IF WS-BAL < 0 MOVE 0 TO WS-BAL END-IF
           COMPUTE SM-MTD-DEBITS ROUNDED = SM-MTD-DEBITS + WS-SPEND
           MOVE 'DEB' TO WS-EV-TYPE  MOVE SPACES TO WS-EV-LOAN
           MOVE WS-SPEND TO WS-EV-AMT  MOVE SPACE TO WS-EV-STATUS
           MOVE 0 TO WS-EV-DPD
           PERFORM 9500-EVENT.

      *----------------------------------------------------------------*
      * ONE EMI DUE TODAY (LOAN-REC HOLDS THE LOAN)                    *
      *----------------------------------------------------------------*
       3700-EMI.
           MOVE LN-START-DATE TO WS-DATE
           PERFORM 9300-MONTH-INDEX
           MOVE WS-MI TO WS-LMI
           MOVE WS-TODAY TO WS-DATE
           PERFORM 9300-MONTH-INDEX
           COMPUTE WS-INST = WS-MI - WS-LMI
           IF WS-INST < 1 OR WS-INST > LN-TENURE
               EXIT PARAGRAPH
           END-IF
           ADD 1 TO WS-N-EMI
           COMPUTE WS-AMT = LN-EMI-AMT
           MOVE 'RATEHIKE' TO WS-SCN-TAG
           PERFORM 9200-SCENARIO-ACTIVE
           IF WS-ACTIVE = 'Y'
      *        ROUGHLY 6% MORE EMI PER PERCENTAGE POINT OF RATE
               COMPUTE WS-AMT = WS-AMT * (1 + 0.06 * WS-RATEHIKE)
           END-IF
           IF IN-SHOCK
               COMPUTE WS-RISK = 0.008 + 0.03 * WS-FRAG + 0.30 * WS-RAMP
           ELSE
               COMPUTE WS-RISK = 0.008 + 0.03 * WS-FRAG
                               + 0.105 * WS-RAMP
           END-IF
           COMPUTE WS-SEQ = FUNCTION NUMVAL(LN-LOAN-ID(8:3))
           IF WS-SEQ < 1 OR WS-SEQ > 3
               MOVE 1 TO WS-SEQ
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
               PERFORM 3710-TROUBLE
           END-IF
           MOVE SPACES TO REPAY-REC
           MOVE LN-LOAN-ID TO RP-LOAN-ID
           MOVE SM-CUST-ID TO RP-CUST-ID
           MOVE WS-INST TO RP-INST-NO
           MOVE WS-TODAY TO RP-DUE-DATE
           COMPUTE RP-DUE-AMT ROUNDED = WS-AMT
           COMPUTE RP-PAID-AMT ROUNDED = WS-PAID
           MOVE WS-STAT TO RP-STATUS
           IF WS-STAT = 'M'
               MOVE 0 TO RP-PAID-DATE RP-DPD
               IF SM-LOAN-MISS(WS-SEQ) < 9
                   ADD 1 TO SM-LOAN-MISS(WS-SEQ)
               END-IF
               ADD 1 TO WS-N-MISSED
           ELSE
               COMPUTE RP-PAID-DATE =
                       FUNCTION DATE-OF-INTEGER(WS-TODAY-INT + WS-DPD)
               MOVE WS-DPD TO RP-DPD
               MOVE 0 TO SM-LOAN-MISS(WS-SEQ)
               EVALUATE WS-STAT
                   WHEN 'P'  ADD 1 TO WS-N-PAID
                   WHEN 'B'  ADD 1 TO WS-N-BOUNCE
                   WHEN OTHER ADD 1 TO WS-N-LATE
               END-EVALUATE
           END-IF
           WRITE REPAY-REC
           MOVE 'REPAYOUT' TO WS-FILE PERFORM 9910-CHECK-WRITE
           IF SM-LOAN-MISS(WS-SEQ) >= 3
               MOVE 'D' TO LN-STATUS
               ADD 1 TO WS-N-DEFAULT
           END-IF
      *    PAYMENT: BALANCE DOWN, OUTSTANDING DOWN BY THE PRINCIPAL PART
           COMPUTE WS-BAL = WS-BAL - WS-PAID
           IF WS-BAL < 0 MOVE 0 TO WS-BAL END-IF
           COMPUTE SM-MTD-DEBITS ROUNDED = SM-MTD-DEBITS + WS-PAID
           IF WS-PAID > 0
               COMPUTE WS-OUTST = LN-OUTSTANDING
               COMPUTE WS-INT = WS-OUTST * LN-INT-RATE / 1200
               COMPUTE WS-OUTST = WS-OUTST - (WS-PAID - WS-INT)
               IF WS-OUTST < 0 MOVE 0 TO WS-OUTST END-IF
               COMPUTE LN-OUTSTANDING ROUNDED = WS-OUTST
           END-IF
           IF WS-INST = LN-TENURE AND LN-STATUS = 'A'
               MOVE 'C' TO LN-STATUS
               MOVE 0 TO LN-OUTSTANDING
           END-IF
           EVALUATE WS-STAT
               WHEN 'B'  MOVE 'BNC' TO WS-EV-TYPE
                         ADD 1 TO SM-MTD-BOUNCES
               WHEN 'M'  MOVE 'MIS' TO WS-EV-TYPE
                         ADD 1 TO SM-MTD-BOUNCES
               WHEN OTHER MOVE 'EMI' TO WS-EV-TYPE
           END-EVALUATE
           MOVE LN-LOAN-ID TO WS-EV-LOAN
           MOVE WS-AMT TO WS-EV-AMT
           MOVE WS-STAT TO WS-EV-STATUS
           MOVE WS-DPD TO WS-EV-DPD
           PERFORM 9500-EVENT.

       3710-TROUBLE.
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
           AND NOT (IN-SHOCK AND SM-LOAN-MISS(WS-SEQ) >= 1)
               MOVE 'B' TO WS-STAT
               MOVE 6 TO WS-ILO  MOVE 40 TO WS-IHI
               PERFORM 9110-RAND-INT
               MOVE WS-RI TO WS-DPD
               MOVE WS-AMT TO WS-PAID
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
           END-IF.

      *----------------------------------------------------------------*
      * END OF DAY: BALANCE TOTALS; LAST DAY OF MONTH: TXNSUMM RECORD  *
      *----------------------------------------------------------------*
       3800-END-OF-DAY.
           IF MONTH-END AND WS-BAL > 4 * WS-INCOME
      *        SURPLUS SWEPT TO A FIXED DEPOSIT (NOT A SPENDING DEBIT)
               COMPUTE WS-BAL = WS-BAL - (WS-BAL - 4 * WS-INCOME) * 0.5
           END-IF
           IF WS-BAL > 999999999
               MOVE 999999999 TO WS-BAL
           END-IF
           COMPUTE SM-BALANCE ROUNDED = WS-BAL
           ADD 1 TO SM-MTD-DAYS
           COMPUTE SM-MTD-SUM-BAL = SM-MTD-SUM-BAL + SM-BALANCE
           IF SM-BALANCE < SM-MTD-MIN-BAL
               MOVE SM-BALANCE TO SM-MTD-MIN-BAL
           END-IF
           IF NOT MONTH-END
               EXIT PARAGRAPH
           END-IF
           PERFORM 9100-RAND
           COMPUTE WS-CC = SM-CC-BASE + 35 * WS-RAMP - 5 + 10 * WS-R
           IF WS-CC > 100 MOVE 100 TO WS-CC END-IF
           IF WS-CC < 0   MOVE 0   TO WS-CC END-IF
           MOVE SPACES TO TXN-REC
           MOVE SM-CUST-ID TO TX-CUST-ID
           MOVE WS-YYYYMM TO TX-YYYYMM
           COMPUTE TX-CREDITS = FUNCTION MIN(SM-MTD-CREDITS, 9999999.99)
           COMPUTE TX-DEBITS  = FUNCTION MIN(SM-MTD-DEBITS, 9999999.99)
           COMPUTE TX-SALARY  = FUNCTION MIN(SM-MTD-SALARY, 9999999.99)
           COMPUTE TX-MIN-BAL = FUNCTION MIN(SM-MTD-MIN-BAL, 9999999.99)
           COMPUTE TX-AVG-BAL ROUNDED = FUNCTION MIN(
                   SM-MTD-SUM-BAL / SM-MTD-DAYS, 9999999.99)
           COMPUTE TX-BOUNCES = FUNCTION MIN(SM-MTD-BOUNCES, 99)
           COMPUTE TX-CC-UTIL ROUNDED = WS-CC
           WRITE TXN-REC
           MOVE 'TXNOUT' TO WS-FILE PERFORM 9910-CHECK-WRITE
           ADD 1 TO WS-N-TXN.

       8000-CLOCK.
           MOVE WS-TODAY TO CK-DATE
           MOVE WS-DAYNO TO CK-DAY
           MOVE 'EWSTICK' TO CK-LAST-JOB
           MOVE 0 TO CK-LAST-RC
           WRITE CLOCK-REC
           MOVE 'CLOCKOUT' TO WS-FILE PERFORM 9910-CHECK-WRITE.

      *----------------------------------------------------------------*
      * HELPERS                                                        *
      *----------------------------------------------------------------*
       9100-RAND.
           COMPUTE WS-R = FUNCTION RANDOM.

       9110-RAND-INT.
           PERFORM 9100-RAND
           COMPUTE WS-RI = WS-ILO
                 + FUNCTION INTEGER(WS-R * (WS-IHI - WS-ILO + 1)).

      *    WS-ACTIVE = Y WHEN SCENARIO WS-SCN-TAG IS ON TODAY AND THIS
      *    CUSTOMER WAS HIT (RATEHIKE: AND THE LOAN TYPE FITS).
      *    WS-RATEHIKE / WS-SPENDUP GET THE STRENGTH.
       9200-SCENARIO-ACTIVE.
           MOVE 'N' TO WS-ACTIVE
           EVALUATE WS-SCN-TAG
               WHEN 'JOBLOSS'   IF SM-SCN-JOBLOSS  NOT = 'Y'
                                    EXIT PARAGRAPH
                                END-IF
               WHEN 'SALDELAY'  IF SM-SCN-SALDELAY NOT = 'Y'
                                    EXIT PARAGRAPH
                                END-IF
               WHEN 'RATEHIKE'  IF SM-SCN-RATEHIKE NOT = 'Y'
                                    EXIT PARAGRAPH
                                END-IF
               WHEN 'SPENDUP'   IF SM-SCN-SPENDUP  NOT = 'Y'
                                    EXIT PARAGRAPH
                                END-IF
           END-EVALUATE
           PERFORM VARYING WS-SX FROM 1 BY 1 UNTIL WS-SX > WS-NSCEN
               IF SC-TYPE(WS-SX) = WS-SCN-TAG
               AND WS-DAYNO >= SC-FROM(WS-SX)
               AND (SC-TO(WS-SX) = 0 OR WS-DAYNO <= SC-TO(WS-SX))
                   IF WS-SCN-TAG NOT = 'RATEHIKE'
                   OR SC-FKEY(WS-SX) NOT = 'LTYP'
                   OR SC-FVAL(WS-SX)(1:1) = LN-LOAN-TYPE
                       MOVE 'Y' TO WS-ACTIVE
                       MOVE SC-STRENGTH(WS-SX) TO WS-RATEHIKE
                       MOVE SC-STRENGTH(WS-SX) TO WS-SPENDUP
                   END-IF
               END-IF
           END-PERFORM.

      *    WS-DATE -> WS-MI (YEAR * 12 + MONTH - 1)
       9300-MONTH-INDEX.
           COMPUTE WS-Y = WS-DATE / 10000
           COMPUTE WS-T = WS-DATE / 100
           COMPUTE WS-MM = FUNCTION MOD(WS-T, 100)
           COMPUTE WS-MI = WS-Y * 12 + WS-MM - 1.

      *    ONE DAYTXN EVENT FROM WS-EV-*
       9500-EVENT.
           MOVE SPACES TO DAY-TXN
           MOVE WS-TODAY TO DT-DATE
           MOVE SM-CUST-ID TO DT-CUST-ID
           MOVE WS-EV-TYPE TO DT-TYPE
           MOVE WS-EV-LOAN TO DT-LOAN-ID
           COMPUTE DT-AMOUNT ROUNDED = FUNCTION MIN(WS-EV-AMT,
                                       9999999.99)
           COMPUTE DT-BAL-AFTER ROUNDED = FUNCTION MIN(WS-BAL,
                                          999999999.99)
           MOVE WS-EV-STATUS TO DT-STATUS
           MOVE WS-EV-DPD TO DT-DPD
           MOVE SPACES TO DT-SCENARIO
           IF SM-SCN-FLAGS NOT = SPACES
               STRING 'SCN:' SM-SCN-FLAGS DELIMITED BY SIZE
                   INTO DT-SCENARIO
           END-IF
           WRITE DAY-TXN
           MOVE 'DAYOUT' TO WS-FILE PERFORM 9910-CHECK-WRITE
           ADD 1 TO WS-N-EVENTS.

       9900-CHECK-OPEN.
           IF WS-FS NOT = '00'
               DISPLAY 'EWSTICK OPEN ERROR ' WS-FILE ' FS ' WS-FS
               MOVE 16 TO RETURN-CODE
               STOP RUN
           END-IF.

       9910-CHECK-WRITE.
           IF WS-FS NOT = '00'
               DISPLAY 'EWSTICK WRITE ERROR ' WS-FILE ' FS ' WS-FS
               MOVE 16 TO RETURN-CODE
               STOP RUN
           END-IF.
