       IDENTIFICATION DIVISION.
       PROGRAM-ID. EWSRECON.
      *================================================================*
      * EWSRECON - RECONCILE THE CONTROL TOTALS OF THE BATCH           *
      *            (EWSBATCH, EWSDAILY STEP090). REPLACES THE REXX     *
      *            EXEC OF THE SAME NAME; RUNCTL IS UNCHANGED.         *
      *                                                                *
      *   PARM='YYYYMMDD MODE'   E.G. '20260930 SCORE'                 *
      *   COUNTED : CUSTIN LOANIN REPAYIN TXNIN  ORIGINAL INPUT FILES  *
      *             CUSTSRT CUSTDUP LOANSRT REPAYSRT TXNSRT  (DFSORT)  *
      *             FEATOUT  FEATURE RECORDS                           *
      *             CUSTKS   EWS.CUSTKSDS, READ SEQUENTIALLY           *
      *   READ    : REJECTS (REJREC)  CTLTOT (CTLREC, PROGRAM TOTALS)  *
      *   WRITTEN : RUNCTL - ONE KEY=VALUE PER LINE (OPTION 7).        *
      *             STATUS=OK: EVERY INPUT RECORD IS ACCOUNTED FOR     *
      *             AND THE FEATURES CAN BE SCORED.                    *
      *                                                                *
      *   RETURN CODE  0 IN BALANCE   8 OUT OF BALANCE   16 FILE ERROR *
      *================================================================*
       ENVIRONMENT DIVISION.
       INPUT-OUTPUT SECTION.
       FILE-CONTROL.
           SELECT CUST-IN    ASSIGN TO CUSTIN   FILE STATUS IS WS-FS.
           SELECT LOAN-IN    ASSIGN TO LOANIN   FILE STATUS IS WS-FS.
           SELECT REPAY-IN   ASSIGN TO REPAYIN  FILE STATUS IS WS-FS.
           SELECT TXN-IN     ASSIGN TO TXNIN    FILE STATUS IS WS-FS.
           SELECT CUST-SRT   ASSIGN TO CUSTSRT  FILE STATUS IS WS-FS.
           SELECT CUST-DUP   ASSIGN TO CUSTDUP  FILE STATUS IS WS-FS.
           SELECT LOAN-SRT   ASSIGN TO LOANSRT  FILE STATUS IS WS-FS.
           SELECT REPAY-SRT  ASSIGN TO REPAYSRT FILE STATUS IS WS-FS.
           SELECT TXN-SRT    ASSIGN TO TXNSRT   FILE STATUS IS WS-FS.
           SELECT FEAT-IN    ASSIGN TO FEATOUT  FILE STATUS IS WS-FS.
           SELECT REJ-IN     ASSIGN TO REJECTS  FILE STATUS IS WS-FS.
           SELECT CTL-IN     ASSIGN TO CTLTOT   FILE STATUS IS WS-FS.
           SELECT RUNCTL-OUT ASSIGN TO RUNCTL   FILE STATUS IS WS-FS.
           SELECT CUST-KS    ASSIGN TO CUSTKS
                  ORGANIZATION IS INDEXED
                  ACCESS MODE IS SEQUENTIAL
                  RECORD KEY IS KS-CUST-ID
                  FILE STATUS IS WS-FS-KS.

       DATA DIVISION.
       FILE SECTION.
      *    THE COUNTED FILES HAVE DIFFERENT LRECLS (80-200): RECORD
      *    CONTAINS 0 TAKES THE LENGTH FROM THE DATA SET LABEL.
       FD  CUST-IN    RECORDING MODE F RECORD CONTAINS 0 CHARACTERS.
       01  CUST-IN-REC               PIC X(400).
       FD  LOAN-IN    RECORDING MODE F RECORD CONTAINS 0 CHARACTERS.
       01  LOAN-IN-REC               PIC X(400).
       FD  REPAY-IN   RECORDING MODE F RECORD CONTAINS 0 CHARACTERS.
       01  REPAY-IN-REC              PIC X(400).
       FD  TXN-IN     RECORDING MODE F RECORD CONTAINS 0 CHARACTERS.
       01  TXN-IN-REC                PIC X(400).
       FD  CUST-SRT   RECORDING MODE F RECORD CONTAINS 0 CHARACTERS.
       01  CUST-SRT-REC              PIC X(400).
       FD  CUST-DUP   RECORDING MODE F RECORD CONTAINS 0 CHARACTERS.
       01  CUST-DUP-REC              PIC X(400).
       FD  LOAN-SRT   RECORDING MODE F RECORD CONTAINS 0 CHARACTERS.
       01  LOAN-SRT-REC              PIC X(400).
       FD  REPAY-SRT  RECORDING MODE F RECORD CONTAINS 0 CHARACTERS.
       01  REPAY-SRT-REC             PIC X(400).
       FD  TXN-SRT    RECORDING MODE F RECORD CONTAINS 0 CHARACTERS.
       01  TXN-SRT-REC               PIC X(400).
       FD  FEAT-IN    RECORDING MODE F RECORD CONTAINS 0 CHARACTERS.
       01  FEAT-IN-REC               PIC X(400).
       FD  REJ-IN     RECORDING MODE F.
           COPY REJREC.
       FD  CTL-IN     RECORDING MODE F.
       01  CTL-IN-REC                PIC X(80).
       FD  RUNCTL-OUT RECORDING MODE F.
       01  RUNCTL-REC                PIC X(80).
       FD  CUST-KS.
       01  KS-REC.
           05  KS-CUST-ID            PIC X(8).
           05  FILLER                PIC X(92).

       WORKING-STORAGE SECTION.
       01  WS-FS                     PIC XX.
       01  WS-FS-KS                  PIC XX.
       01  WS-FILE                   PIC X(8).
       01  WS-EOF                    PIC X     VALUE 'N'.
           88  AT-EOF                          VALUE 'Y'.
       01  WS-BAD                    PIC 9(3)  VALUE 0.
       01  WS-OK                     PIC X.
       01  WS-I                      PIC 9(3).
       01  WS-ASOF                   PIC X(8)  VALUE SPACES.
       01  WS-MODE                   PIC X(8)  VALUE SPACES.
       01  WS-NOW                    PIC X(21).
       01  WS-TS                     PIC X(17).

      *    RECORD COUNTS
       01  WS-COUNTS.
           05  WS-CUST-IN            PIC S9(9) VALUE 0.
           05  WS-LOAN-IN            PIC S9(9) VALUE 0.
           05  WS-REPAY-IN           PIC S9(9) VALUE 0.
           05  WS-TXN-IN             PIC S9(9) VALUE 0.
           05  WS-CUST-SRT           PIC S9(9) VALUE 0.
           05  WS-CUST-DUP           PIC S9(9) VALUE 0.
           05  WS-LOAN-SRT           PIC S9(9) VALUE 0.
           05  WS-REPAY-SRT          PIC S9(9) VALUE 0.
           05  WS-TXN-SRT            PIC S9(9) VALUE 0.
           05  WS-FEAT               PIC S9(9) VALUE 0.
      *    -1 WHEN THE CLUSTER CANNOT BE READ (FAILS CHK_VSAM)
           05  WS-VSAM               PIC S9(9) VALUE 0.

      *    REJECTS BY SOURCE FILE, AND BY REASON CODE IN THE ORDER
      *    THE CODES ARE FIRST SEEN
       01  WS-REJ-CUST               PIC S9(9) VALUE 0.
       01  WS-REJ-REPAY              PIC S9(9) VALUE 0.
       01  WS-REJ-TXN                PIC S9(9) VALUE 0.
       01  WS-CODES.
           05  WS-CODE-N             PIC 9(3)  VALUE 0.
           05  WS-CODE-ENT           OCCURS 50 TIMES.
               10  WS-CODE           PIC X(4).
               10  WS-CODE-CNT       PIC S9(9).

      *    CONTROL TOTALS OF THE COBOL PROGRAMS (THE LAST ONE WINS)
       01  WS-CTL.
           05  WS-VC-VALID           PIC S9(9) VALUE 0.
           05  WS-VC-REJECTED        PIC S9(9) VALUE 0.
           05  WS-VL-VALID           PIC S9(9) VALUE 0.
           05  WS-VL-REJECTED        PIC S9(9) VALUE 0.
           05  WS-MA-CUST-READ       PIC S9(9) VALUE 0.
           05  WS-MA-LOAN-READ       PIC S9(9) VALUE 0.
           05  WS-MA-REPAY-READ      PIC S9(9) VALUE 0.
           05  WS-MA-TXN-READ        PIC S9(9) VALUE 0.
           05  WS-MA-FEATURES        PIC S9(9) VALUE 0.
           05  WS-MA-EXCEPTIONS      PIC S9(9) VALUE 0.
           05  WS-MA-EXCL-CLOSED     PIC S9(9) VALUE 0.
           05  WS-MA-EXCL-NO-LOAN    PIC S9(9) VALUE 0.
           05  WS-MA-EXCL-DEFAULT    PIC S9(9) VALUE 0.
           05  WS-MA-LABEL-POS       PIC S9(9) VALUE 0.
           COPY CTLREC.

      *    ONE RUNCTL LINE
       01  WS-PUT-KEY                PIC X(30).
       01  WS-PUT-NUM                PIC S9(9).
       01  WS-PUT-ED                 PIC -(9)9.
       01  WS-PUT-VAL                PIC X(40).

       LINKAGE SECTION.
       01  PARM-AREA.
           05  PARM-LEN              PIC S9(4) COMP.
           05  PARM-DATA             PIC X(40).

       PROCEDURE DIVISION USING PARM-AREA.
       0000-MAIN.
           IF PARM-LEN > 0 AND PARM-LEN <= 40
               UNSTRING PARM-DATA(1:PARM-LEN) DELIMITED BY ALL SPACE
                   INTO WS-ASOF WS-MODE
               END-UNSTRING
           END-IF
           OPEN OUTPUT RUNCTL-OUT
           MOVE 'RUNCTL' TO WS-FILE
           PERFORM 9900-CHECK-OPEN

           MOVE FUNCTION CURRENT-DATE TO WS-NOW
           STRING WS-NOW(1:8) ' ' WS-NOW(9:2) ':' WS-NOW(11:2) ':'
                  WS-NOW(13:2) DELIMITED BY SIZE INTO WS-TS
           END-STRING
           MOVE 'ASOF'   TO WS-PUT-KEY
           MOVE WS-ASOF  TO WS-PUT-VAL
           PERFORM 8000-PUT-TEXT
           MOVE 'MODE'   TO WS-PUT-KEY
           MOVE WS-MODE  TO WS-PUT-VAL
           PERFORM 8000-PUT-TEXT
           MOVE 'RUN_TS' TO WS-PUT-KEY
           MOVE WS-TS    TO WS-PUT-VAL
           PERFORM 8000-PUT-TEXT

           PERFORM 1000-COUNT-FILES
           PERFORM 2000-READ-REJECTS
           PERFORM 3000-READ-CTLTOT
           PERFORM 4000-PUT-COUNTS
           PERFORM 5000-CHECKS

           MOVE 'STATUS' TO WS-PUT-KEY
           IF WS-BAD = 0
               MOVE 'OK' TO WS-PUT-VAL
           ELSE
               MOVE 'OUT_OF_BALANCE' TO WS-PUT-VAL
           END-IF
           PERFORM 8000-PUT-TEXT
           CLOSE RUNCTL-OUT
           IF WS-BAD = 0
               MOVE 0 TO RETURN-CODE
           ELSE
               MOVE 8 TO RETURN-CODE
           END-IF
           GOBACK.

      *----------------------------------------------------------------*
      * 1. RECORD COUNTS OF EVERY INPUT AND INTERMEDIATE FILE          *
      *----------------------------------------------------------------*
       1000-COUNT-FILES.
           MOVE 'CUSTIN' TO WS-FILE
           OPEN INPUT CUST-IN
           PERFORM 9900-CHECK-OPEN
           MOVE 'N' TO WS-EOF
           PERFORM UNTIL AT-EOF
               READ CUST-IN
                   AT END SET AT-EOF TO TRUE
                   NOT AT END ADD 1 TO WS-CUST-IN
               END-READ
               PERFORM 9910-CHECK-READ
           END-PERFORM
           CLOSE CUST-IN

           MOVE 'LOANIN' TO WS-FILE
           OPEN INPUT LOAN-IN
           PERFORM 9900-CHECK-OPEN
           MOVE 'N' TO WS-EOF
           PERFORM UNTIL AT-EOF
               READ LOAN-IN
                   AT END SET AT-EOF TO TRUE
                   NOT AT END ADD 1 TO WS-LOAN-IN
               END-READ
               PERFORM 9910-CHECK-READ
           END-PERFORM
           CLOSE LOAN-IN

           MOVE 'REPAYIN' TO WS-FILE
           OPEN INPUT REPAY-IN
           PERFORM 9900-CHECK-OPEN
           MOVE 'N' TO WS-EOF
           PERFORM UNTIL AT-EOF
               READ REPAY-IN
                   AT END SET AT-EOF TO TRUE
                   NOT AT END ADD 1 TO WS-REPAY-IN
               END-READ
               PERFORM 9910-CHECK-READ
           END-PERFORM
           CLOSE REPAY-IN

           MOVE 'TXNIN' TO WS-FILE
           OPEN INPUT TXN-IN
           PERFORM 9900-CHECK-OPEN
           MOVE 'N' TO WS-EOF
           PERFORM UNTIL AT-EOF
               READ TXN-IN
                   AT END SET AT-EOF TO TRUE
                   NOT AT END ADD 1 TO WS-TXN-IN
               END-READ
               PERFORM 9910-CHECK-READ
           END-PERFORM
           CLOSE TXN-IN

           MOVE 'CUSTSRT' TO WS-FILE
           OPEN INPUT CUST-SRT
           PERFORM 9900-CHECK-OPEN
           MOVE 'N' TO WS-EOF
           PERFORM UNTIL AT-EOF
               READ CUST-SRT
                   AT END SET AT-EOF TO TRUE
                   NOT AT END ADD 1 TO WS-CUST-SRT
               END-READ
               PERFORM 9910-CHECK-READ
           END-PERFORM
           CLOSE CUST-SRT

           MOVE 'CUSTDUP' TO WS-FILE
           OPEN INPUT CUST-DUP
           PERFORM 9900-CHECK-OPEN
           MOVE 'N' TO WS-EOF
           PERFORM UNTIL AT-EOF
               READ CUST-DUP
                   AT END SET AT-EOF TO TRUE
                   NOT AT END ADD 1 TO WS-CUST-DUP
               END-READ
               PERFORM 9910-CHECK-READ
           END-PERFORM
           CLOSE CUST-DUP

           MOVE 'LOANSRT' TO WS-FILE
           OPEN INPUT LOAN-SRT
           PERFORM 9900-CHECK-OPEN
           MOVE 'N' TO WS-EOF
           PERFORM UNTIL AT-EOF
               READ LOAN-SRT
                   AT END SET AT-EOF TO TRUE
                   NOT AT END ADD 1 TO WS-LOAN-SRT
               END-READ
               PERFORM 9910-CHECK-READ
           END-PERFORM
           CLOSE LOAN-SRT

           MOVE 'REPAYSRT' TO WS-FILE
           OPEN INPUT REPAY-SRT
           PERFORM 9900-CHECK-OPEN
           MOVE 'N' TO WS-EOF
           PERFORM UNTIL AT-EOF
               READ REPAY-SRT
                   AT END SET AT-EOF TO TRUE
                   NOT AT END ADD 1 TO WS-REPAY-SRT
               END-READ
               PERFORM 9910-CHECK-READ
           END-PERFORM
           CLOSE REPAY-SRT

           MOVE 'TXNSRT' TO WS-FILE
           OPEN INPUT TXN-SRT
           PERFORM 9900-CHECK-OPEN
           MOVE 'N' TO WS-EOF
           PERFORM UNTIL AT-EOF
               READ TXN-SRT
                   AT END SET AT-EOF TO TRUE
                   NOT AT END ADD 1 TO WS-TXN-SRT
               END-READ
               PERFORM 9910-CHECK-READ
           END-PERFORM
           CLOSE TXN-SRT

           MOVE 'FEATOUT' TO WS-FILE
           OPEN INPUT FEAT-IN
           PERFORM 9900-CHECK-OPEN
           MOVE 'N' TO WS-EOF
           PERFORM UNTIL AT-EOF
               READ FEAT-IN
                   AT END SET AT-EOF TO TRUE
                   NOT AT END ADD 1 TO WS-FEAT
               END-READ
               PERFORM 9910-CHECK-READ
           END-PERFORM
           CLOSE FEAT-IN

           PERFORM 1100-COUNT-CUSTKS.

      *    A CLUSTER THAT HAS NEVER HELD A RECORD MAY NOT OPEN (FS 35):
      *    IT HOLDS 0 RECORDS. ANY OTHER ERROR GIVES -1.
       1100-COUNT-CUSTKS.
           MOVE 0 TO WS-VSAM
           OPEN INPUT CUST-KS
           EVALUATE WS-FS-KS
               WHEN '00'
               WHEN '97'
                   CONTINUE
               WHEN '35'
                   DISPLAY 'EWSRECON CUSTKS IS EMPTY'
                   EXIT PARAGRAPH
               WHEN OTHER
                   DISPLAY 'EWSRECON CUSTKS OPEN ERROR FS ' WS-FS-KS
                   MOVE -1 TO WS-VSAM
                   EXIT PARAGRAPH
           END-EVALUATE
           MOVE 'N' TO WS-EOF
           PERFORM UNTIL AT-EOF
               READ CUST-KS NEXT RECORD
                   AT END SET AT-EOF TO TRUE
                   NOT AT END ADD 1 TO WS-VSAM
               END-READ
               IF WS-FS-KS NOT = '00' AND WS-FS-KS NOT = '10'
                   DISPLAY 'EWSRECON CUSTKS READ ERROR FS ' WS-FS-KS
                   MOVE -1 TO WS-VSAM
                   SET AT-EOF TO TRUE
               END-IF
           END-PERFORM
           CLOSE CUST-KS.

      *----------------------------------------------------------------*
      * 2. REJECTS BY SOURCE FILE AND BY REASON CODE                   *
      *----------------------------------------------------------------*
       2000-READ-REJECTS.
           MOVE 'REJECTS' TO WS-FILE
           OPEN INPUT REJ-IN
           PERFORM 9900-CHECK-OPEN
           MOVE 'N' TO WS-EOF
           PERFORM UNTIL AT-EOF
               READ REJ-IN
                   AT END SET AT-EOF TO TRUE
                   NOT AT END PERFORM 2100-ONE-REJECT
               END-READ
               PERFORM 9910-CHECK-READ
           END-PERFORM
           CLOSE REJ-IN.

       2100-ONE-REJECT.
           EVALUATE RJ-SOURCE
               WHEN 'CUSTMAST' ADD 1 TO WS-REJ-CUST
               WHEN 'REPAYHST' ADD 1 TO WS-REJ-REPAY
               WHEN 'TXNSUMM'  ADD 1 TO WS-REJ-TXN
               WHEN OTHER      CONTINUE
           END-EVALUATE
           IF RJ-REASON-CODE = SPACES
               EXIT PARAGRAPH
           END-IF
           PERFORM VARYING WS-I FROM 1 BY 1
                   UNTIL WS-I > WS-CODE-N
                      OR WS-CODE(WS-I) = RJ-REASON-CODE
               CONTINUE
           END-PERFORM
           IF WS-I > WS-CODE-N
               IF WS-CODE-N >= 50
                   EXIT PARAGRAPH
               END-IF
               ADD 1 TO WS-CODE-N
               MOVE WS-CODE-N TO WS-I
               MOVE RJ-REASON-CODE TO WS-CODE(WS-I)
               MOVE 0 TO WS-CODE-CNT(WS-I)
           END-IF
           ADD 1 TO WS-CODE-CNT(WS-I).

      *----------------------------------------------------------------*
      * 3. CONTROL TOTALS WRITTEN BY THE COBOL PROGRAMS                *
      *----------------------------------------------------------------*
       3000-READ-CTLTOT.
           MOVE 'CTLTOT' TO WS-FILE
           OPEN INPUT CTL-IN
           PERFORM 9900-CHECK-OPEN
           MOVE 'N' TO WS-EOF
           PERFORM UNTIL AT-EOF
               READ CTL-IN
                   AT END SET AT-EOF TO TRUE
                   NOT AT END PERFORM 3100-ONE-TOTAL
               END-READ
               PERFORM 9910-CHECK-READ
           END-PERFORM
           CLOSE CTL-IN.

       3100-ONE-TOTAL.
           MOVE CTL-IN-REC TO CTL-REC
           IF CT-VALUE IS NOT NUMERIC
               DISPLAY 'EWSRECON CTLTOT VALUE NOT NUMERIC: ' CTL-IN-REC
               EXIT PARAGRAPH
           END-IF
           EVALUATE CT-PROGRAM ALSO CT-KEY
               WHEN 'EWSVCUST' ALSO 'CUST-VALID'
                   MOVE CT-VALUE TO WS-VC-VALID
               WHEN 'EWSVCUST' ALSO 'CUST-REJECTED'
                   MOVE CT-VALUE TO WS-VC-REJECTED
               WHEN 'EWSVLOAN' ALSO 'LOAN-VALID'
                   MOVE CT-VALUE TO WS-VL-VALID
               WHEN 'EWSVLOAN' ALSO 'LOAN-REJECTED'
                   MOVE CT-VALUE TO WS-VL-REJECTED
               WHEN 'EWSMATCH' ALSO 'CUST-READ'
                   MOVE CT-VALUE TO WS-MA-CUST-READ
               WHEN 'EWSMATCH' ALSO 'LOAN-READ'
                   MOVE CT-VALUE TO WS-MA-LOAN-READ
               WHEN 'EWSMATCH' ALSO 'REPAY-READ'
                   MOVE CT-VALUE TO WS-MA-REPAY-READ
               WHEN 'EWSMATCH' ALSO 'TXN-READ'
                   MOVE CT-VALUE TO WS-MA-TXN-READ
               WHEN 'EWSMATCH' ALSO 'FEATURES-WRITTEN'
                   MOVE CT-VALUE TO WS-MA-FEATURES
               WHEN 'EWSMATCH' ALSO 'EXCEPTIONS'
                   MOVE CT-VALUE TO WS-MA-EXCEPTIONS
               WHEN 'EWSMATCH' ALSO 'EXCL-CLOSED'
                   MOVE CT-VALUE TO WS-MA-EXCL-CLOSED
               WHEN 'EWSMATCH' ALSO 'EXCL-NO-LOAN'
                   MOVE CT-VALUE TO WS-MA-EXCL-NO-LOAN
               WHEN 'EWSMATCH' ALSO 'EXCL-DEFAULT'
                   MOVE CT-VALUE TO WS-MA-EXCL-DEFAULT
               WHEN 'EWSMATCH' ALSO 'LABEL-POSITIVE'
                   MOVE CT-VALUE TO WS-MA-LABEL-POS
               WHEN OTHER
                   CONTINUE
           END-EVALUATE.

      *----------------------------------------------------------------*
      * 4. THE TOTALS, SAME KEYS AND ORDER AS BEFORE                   *
      *----------------------------------------------------------------*
       4000-PUT-COUNTS.
           MOVE 'CUSTMAST_IN'      TO WS-PUT-KEY
           MOVE WS-CUST-IN         TO WS-PUT-NUM
           PERFORM 8100-PUT-NUM
           MOVE 'CUST_DUPLICATES'  TO WS-PUT-KEY
           MOVE WS-CUST-DUP        TO WS-PUT-NUM
           PERFORM 8100-PUT-NUM
           MOVE 'CUST_VALID'       TO WS-PUT-KEY
           MOVE WS-VC-VALID        TO WS-PUT-NUM
           PERFORM 8100-PUT-NUM
           MOVE 'CUST_REJECTED'    TO WS-PUT-KEY
           MOVE WS-VC-REJECTED     TO WS-PUT-NUM
           PERFORM 8100-PUT-NUM
           MOVE 'LOANMAST_IN'      TO WS-PUT-KEY
           MOVE WS-LOAN-IN         TO WS-PUT-NUM
           PERFORM 8100-PUT-NUM
           MOVE 'LOAN_VALID'       TO WS-PUT-KEY
           MOVE WS-VL-VALID        TO WS-PUT-NUM
           PERFORM 8100-PUT-NUM
           MOVE 'LOAN_REJECTED'    TO WS-PUT-KEY
           MOVE WS-VL-REJECTED     TO WS-PUT-NUM
           PERFORM 8100-PUT-NUM
           MOVE 'REPAYHST_IN'      TO WS-PUT-KEY
           MOVE WS-REPAY-IN        TO WS-PUT-NUM
           PERFORM 8100-PUT-NUM
           MOVE 'REPAY_REJECTED'   TO WS-PUT-KEY
           MOVE WS-REJ-REPAY       TO WS-PUT-NUM
           PERFORM 8100-PUT-NUM
           MOVE 'TXNSUMM_IN'       TO WS-PUT-KEY
           MOVE WS-TXN-IN          TO WS-PUT-NUM
           PERFORM 8100-PUT-NUM
           MOVE 'TXN_REJECTED'     TO WS-PUT-KEY
           MOVE WS-REJ-TXN         TO WS-PUT-NUM
           PERFORM 8100-PUT-NUM
           MOVE 'MATCH_CUSTOMERS'  TO WS-PUT-KEY
           MOVE WS-MA-CUST-READ    TO WS-PUT-NUM
           PERFORM 8100-PUT-NUM
           MOVE 'MATCH_EXCEPTIONS' TO WS-PUT-KEY
           MOVE WS-MA-EXCEPTIONS   TO WS-PUT-NUM
           PERFORM 8100-PUT-NUM
           MOVE 'EXCL_CLOSED'      TO WS-PUT-KEY
           MOVE WS-MA-EXCL-CLOSED  TO WS-PUT-NUM
           PERFORM 8100-PUT-NUM
           MOVE 'EXCL_NO_LOAN'     TO WS-PUT-KEY
           MOVE WS-MA-EXCL-NO-LOAN TO WS-PUT-NUM
           PERFORM 8100-PUT-NUM
           MOVE 'EXCL_DEFAULT'     TO WS-PUT-KEY
           MOVE WS-MA-EXCL-DEFAULT TO WS-PUT-NUM
           PERFORM 8100-PUT-NUM
           MOVE 'FEATURES'         TO WS-PUT-KEY
           MOVE WS-FEAT            TO WS-PUT-NUM
           PERFORM 8100-PUT-NUM
           MOVE 'CUSTKSDS_RECORDS' TO WS-PUT-KEY
           MOVE WS-VSAM            TO WS-PUT-NUM
           PERFORM 8100-PUT-NUM
           MOVE 'LABEL_POSITIVE'   TO WS-PUT-KEY
           MOVE WS-MA-LABEL-POS    TO WS-PUT-NUM
           PERFORM 8100-PUT-NUM
           PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-CODE-N
               MOVE SPACES TO WS-PUT-KEY
               STRING 'REJECT_' WS-CODE(WS-I) DELIMITED BY SPACE
                   INTO WS-PUT-KEY
               END-STRING
               MOVE WS-CODE-CNT(WS-I) TO WS-PUT-NUM
               PERFORM 8100-PUT-NUM
           END-PERFORM.

      *----------------------------------------------------------------*
      * 5. BALANCING RULES - EVERY INPUT RECORD MUST BE ACCOUNTED FOR  *
      *----------------------------------------------------------------*
       5000-CHECKS.
           MOVE 'CHK_CUST_SORT' TO WS-PUT-KEY
           IF WS-CUST-IN = WS-CUST-SRT + WS-CUST-DUP
               MOVE 'Y' TO WS-OK
           ELSE
               MOVE 'N' TO WS-OK
           END-IF
           PERFORM 8200-PUT-CHECK

           MOVE 'CHK_CUST_VALID' TO WS-PUT-KEY
           IF WS-CUST-SRT = WS-VC-VALID + WS-VC-REJECTED
              AND WS-VC-REJECTED = WS-REJ-CUST
               MOVE 'Y' TO WS-OK
           ELSE
               MOVE 'N' TO WS-OK
           END-IF
           PERFORM 8200-PUT-CHECK

           MOVE 'CHK_LOAN' TO WS-PUT-KEY
           IF WS-LOAN-IN = WS-LOAN-SRT
              AND WS-LOAN-SRT = WS-VL-VALID + WS-VL-REJECTED
               MOVE 'Y' TO WS-OK
           ELSE
               MOVE 'N' TO WS-OK
           END-IF
           PERFORM 8200-PUT-CHECK

           MOVE 'CHK_REPAY' TO WS-PUT-KEY
           IF WS-REPAY-IN = WS-REPAY-SRT + WS-REJ-REPAY
              AND WS-REPAY-SRT = WS-MA-REPAY-READ
               MOVE 'Y' TO WS-OK
           ELSE
               MOVE 'N' TO WS-OK
           END-IF
           PERFORM 8200-PUT-CHECK

           MOVE 'CHK_TXN' TO WS-PUT-KEY
           IF WS-TXN-IN = WS-TXN-SRT + WS-REJ-TXN
              AND WS-TXN-SRT = WS-MA-TXN-READ
               MOVE 'Y' TO WS-OK
           ELSE
               MOVE 'N' TO WS-OK
           END-IF
           PERFORM 8200-PUT-CHECK

           MOVE 'CHK_MATCH' TO WS-PUT-KEY
           IF WS-MA-CUST-READ = WS-VC-VALID
              AND WS-MA-LOAN-READ = WS-VL-VALID
               MOVE 'Y' TO WS-OK
           ELSE
               MOVE 'N' TO WS-OK
           END-IF
           PERFORM 8200-PUT-CHECK

           MOVE 'CHK_VSAM' TO WS-PUT-KEY
           IF WS-VSAM = WS-VC-VALID
               MOVE 'Y' TO WS-OK
           ELSE
               MOVE 'N' TO WS-OK
           END-IF
           PERFORM 8200-PUT-CHECK

           MOVE 'CHK_FEATURES' TO WS-PUT-KEY
           IF WS-FEAT = WS-MA-FEATURES
              AND WS-FEAT = WS-MA-CUST-READ - WS-MA-EXCL-CLOSED
                          - WS-MA-EXCL-NO-LOAN - WS-MA-EXCL-DEFAULT
               MOVE 'Y' TO WS-OK
           ELSE
               MOVE 'N' TO WS-OK
           END-IF
           PERFORM 8200-PUT-CHECK.

      *----------------------------------------------------------------*
      * RUNCTL LINES: KEY=TEXT, KEY=NUMBER, KEY=OK/FAIL                *
      *----------------------------------------------------------------*
       8000-PUT-TEXT.
           MOVE SPACES TO RUNCTL-REC
           STRING FUNCTION TRIM(WS-PUT-KEY) '='
                  FUNCTION TRIM(WS-PUT-VAL)
                  DELIMITED BY SIZE INTO RUNCTL-REC
           END-STRING
           WRITE RUNCTL-REC
           DISPLAY RUNCTL-REC.

       8100-PUT-NUM.
           MOVE WS-PUT-NUM TO WS-PUT-ED
           MOVE WS-PUT-ED  TO WS-PUT-VAL
           PERFORM 8000-PUT-TEXT.

       8200-PUT-CHECK.
           IF WS-OK = 'Y'
               MOVE 'OK' TO WS-PUT-VAL
           ELSE
               MOVE 'FAIL' TO WS-PUT-VAL
               ADD 1 TO WS-BAD
           END-IF
           PERFORM 8000-PUT-TEXT.

      *----------------------------------------------------------------*
      * FILE ERRORS STOP THE STEP WITH RC 16                           *
      *----------------------------------------------------------------*
       9900-CHECK-OPEN.
           IF WS-FS(1:1) NOT = '0'
               DISPLAY 'EWSRECON OPEN ERROR ' WS-FILE ' FS ' WS-FS
               MOVE 16 TO RETURN-CODE
               STOP RUN
           END-IF.

       9910-CHECK-READ.
           IF WS-FS(1:1) NOT = '0' AND WS-FS NOT = '10'
               DISPLAY 'EWSRECON READ ERROR ' WS-FILE ' FS ' WS-FS
               MOVE 16 TO RETURN-CODE
               STOP RUN
           END-IF.
