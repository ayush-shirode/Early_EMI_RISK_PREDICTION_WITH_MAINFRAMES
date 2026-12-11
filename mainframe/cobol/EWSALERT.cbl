       IDENTIFICATION DIVISION.
       PROGRAM-ID. EWSALERT.
      *================================================================*
      * EWSALERT - DECIDE WHO IS ALERTED TODAY AND PREPARE EVERY       *
      *            MESSAGE: EMAIL (OUTBOX), TSO SEND, CONSOLE (WTO)    *
      *                                                                *
      *   PARM='YYYYMMDD,USERID'  TODAY AND THE DEFAULT RELATIONSHIP   *
      *                           MANAGER (THE SUBMITTER)              *
      *                                                                *
      *   SCOREIN  EWS.SCORES       TODAY'S SCORES, CUSTOMER ORDER     *
      *   CONTIN   EWS.CONTACT      CONTREC, CUSTOMER ORDER            *
      *   LOANIN   EWS.LOANMAST     LOANREC, CUSTOMER ORDER            *
      *   DAYIN    EWS.DAYTXN(+1)   TODAY'S EVENTS, CUSTOMER ORDER     *
      *   SCOREKS  EWS.SCORKSDS     KSDS: TODAY'S AND PREVIOUS SCORE   *
      *   CUSTKS   EWS.CUSTKSDS     KSDS: CUSTOMER NAME                *
      *   ALERTKS  EWS.ALERTKS      KSDS: LAST ALERT PER CUST + TYPE   *
      *   CFGIN    PARMLIB(ALERTCFG)  TPLIN PARMLIB(MAILTPL)           *
      *   MAILOUT  EWS.MAILOUT      SMTP MESSAGES (THE OUTBOX)         *
      *   SENDOUT  TSO SEND COMMANDS FOR THE NEXT STEP (IKJEFT1B)      *
      *   HISTOUT  EWS.ALERTHST(+1) EVERY ALERT OF THE DAY (ALERTREC)  *
      *                                                                *
      *   ALERT TYPES (CHECKED IN KEY ORDER DUE, ESC, MISS):           *
      *   DUE  HIGH/MEDIUM CUSTOMER WITH AN EMI DUE IN DUEDAYS DAYS -> *
      *        REMINDER MAIL TO THE CUSTOMER                           *
      *   ESC  TIER BECAME HIGH, OR THE PROBABILITY ROSE BY JUMP OR    *
      *        MORE WHILE HIGH -> MAIL TO THE CUSTOMER, TSO SEND TO    *
      *        THE RELATIONSHIP MANAGER, WTO                           *
      *   MISS AN EMI WAS MISSED OR BOUNCED TODAY -> TSO SEND + WTO    *
      *   AN ALERT OF THE SAME TYPE WITHIN COOLDOWN DAYS IS SKIPPED.   *
      *   CUSTOMERS WITHOUT CONSENT GET NO MAIL (RM CHANNELS ONLY).    *
      *   OVERRIDE=Y SENDS EVERY MAIL TO ALERTTO (SAFE SIMULATION).    *
      *   EMAIL=N: MAILS STAY IN THE OUTBOX WITH STATUS Q (QUEUED).    *
      *                                                                *
      *   RETURN CODE  0 OK   12 BAD PARM   16 FILE ERROR              *
      *================================================================*
       ENVIRONMENT DIVISION.
       INPUT-OUTPUT SECTION.
       FILE-CONTROL.
           SELECT SCORE-IN  ASSIGN TO SCOREIN  FILE STATUS IS WS-FS.
           SELECT CONT-IN   ASSIGN TO CONTIN   FILE STATUS IS WS-FS.
           SELECT LOAN-IN   ASSIGN TO LOANIN   FILE STATUS IS WS-FS.
           SELECT DAY-IN    ASSIGN TO DAYIN    FILE STATUS IS WS-FS.
           SELECT SCORE-KS  ASSIGN TO SCOREKS
                  ORGANIZATION IS INDEXED ACCESS MODE IS RANDOM
                  RECORD KEY IS SV-CUST-ID FILE STATUS IS WS-FS-SK.
           SELECT CUST-KS   ASSIGN TO CUSTKS
                  ORGANIZATION IS INDEXED ACCESS MODE IS RANDOM
                  RECORD KEY IS CU-CUST-ID FILE STATUS IS WS-FS-CK.
           SELECT ALERT-KS  ASSIGN TO ALERTKS
                  ORGANIZATION IS INDEXED ACCESS MODE IS DYNAMIC
                  RECORD KEY IS AL-KEY FILE STATUS IS WS-FS-AK.
           SELECT CFG-IN    ASSIGN TO CFGIN    FILE STATUS IS WS-FS-CFG.
           SELECT TPL-IN    ASSIGN TO TPLIN    FILE STATUS IS WS-FS.
           SELECT MAIL-OUT  ASSIGN TO MAILOUT  FILE STATUS IS WS-FS.
           SELECT SEND-OUT  ASSIGN TO SENDOUT  FILE STATUS IS WS-FS.
           SELECT HIST-OUT  ASSIGN TO HISTOUT  FILE STATUS IS WS-FS.

       DATA DIVISION.
       FILE SECTION.
       FD  SCORE-IN  RECORDING MODE F.
           COPY SCOREREC.
       FD  CONT-IN   RECORDING MODE F.
           COPY CONTREC.
       FD  LOAN-IN   RECORDING MODE F.
           COPY LOANREC.
       FD  DAY-IN    RECORDING MODE F.
           COPY DAYTXN.
       FD  SCORE-KS.
           COPY SCOREVS.
       FD  CUST-KS.
           COPY CUSTREC.
       FD  ALERT-KS.
           COPY ALERTREC.
       FD  CFG-IN    RECORDING MODE F.
       01  CFG-LINE                  PIC X(80).
       FD  TPL-IN    RECORDING MODE F.
       01  TPL-LINE                  PIC X(80).
       FD  MAIL-OUT  RECORDING MODE F.
       01  MAIL-LINE                 PIC X(80).
       FD  SEND-OUT  RECORDING MODE F.
       01  SEND-LINE                 PIC X(80).
       FD  HIST-OUT  RECORDING MODE F.
       01  HIST-REC                  PIC X(200).

       WORKING-STORAGE SECTION.
           COPY CFGWS.
       01  WS-FS                     PIC XX.
       01  WS-FS-SK                  PIC XX.
       01  WS-FS-CK                  PIC XX.
       01  WS-FS-AK                  PIC XX.
       01  WS-FILE                   PIC X(8).
       01  WS-ALERT-LOAD             PIC X     VALUE 'N'.
           88  ALERT-LOAD-MODE                 VALUE 'Y'.

      *    PARM AND DATES
       01  WS-P-DATE                 PIC X(10).
       01  WS-P-USER                 PIC X(10).
       01  WS-TODAY                  PIC 9(8).
       01  WS-TODAY-INT              PIC S9(9) COMP.
       01  WS-USER                   PIC X(8).
       01  WS-TARGET                 PIC 9(8).
       01  WS-TARGET-INT             PIC S9(9) COMP.
       01  WS-TARGET-DD              PIC 99.
       01  WS-MI                     PIC S9(9) COMP.
       01  WS-LMI                    PIC S9(9) COMP.
       01  WS-Y                      PIC S9(9) COMP.
       01  WS-T                      PIC S9(9) COMP.
       01  WS-MM                     PIC S9(9) COMP.
       01  WS-DATE                   PIC 9(8).
       01  WS-INST                   PIC S9(9) COMP.

      *    SEQUENTIAL INPUTS
       01  WS-SCORE-EOF              PIC X     VALUE 'N'.
       01  WS-CONT-EOF               PIC X     VALUE 'N'.
       01  WS-LOAN-EOF               PIC X     VALUE 'N'.
       01  WS-DAY-EOF                PIC X     VALUE 'N'.
       01  WS-CONT-KEY               PIC X(8)  VALUE LOW-VALUES.
       01  WS-LOAN-KEY               PIC X(8)  VALUE LOW-VALUES.
       01  WS-DAY-KEY                PIC X(8)  VALUE LOW-VALUES.
       01  WS-CUST                   PIC X(8).
       01  WS-HAVE-CONT              PIC X.
       01  WS-CONT-SAVE              PIC X(120).
       01  WS-NAME                   PIC X(30).

      *    WHAT TODAY'S CUSTOMER NEEDS
       01  WS-DUE-FOUND              PIC X.
       01  WS-DUE-LOAN               PIC X(10).
       01  WS-DUE-AMT                PIC 9(7)V99.
       01  WS-MISS-FOUND             PIC X.
       01  WS-MISS-LOAN              PIC X(10).
       01  WS-MISS-AMT               PIC 9(7)V99.
       01  WS-PREV-TIER              PIC X(6).
       01  WS-PREV-PROB              PIC 9V9999.
       01  WS-TYPE                   PIC X(4).

      *    ONE ALERT
       01  WS-TO                     PIC X(60).
       01  WS-MAIL-OK                PIC X.
       01  WS-RM                     PIC X(8).
       01  WS-SUBJECT                PIC X(80).
       01  WS-MSG                    PIC X(70).
       01  WS-LOAN-VAR               PIC X(10).
       01  WS-AMT-VAR                PIC 9(7)V99.
       01  WS-AMT-EDIT               PIC Z,ZZZ,ZZ9.99.
       01  WS-PROB-EDIT              PIC 9.99.
       01  WS-PCT-EDIT               PIC ZZ9.
       01  WS-PCT                    PIC 999.
       01  WS-DATE-VAR               PIC X(10).

      *    TEMPLATES
       01  WS-NTPL                   PIC S9(4) COMP VALUE 0.
       01  WS-TPL-T.
           05  WS-TPL OCCURS 60.
               10  TP-TYPE           PIC X(4).
               10  TP-KIND           PIC X.
               10  TP-TEXT           PIC X(73).
       01  WS-TX                     PIC S9(4) COMP.
       01  WS-TPL-EOF                PIC X.

      *    TEMPLATE SUBSTITUTION
       01  WS-IN                     PIC X(73).
       01  WS-OUT                    PIC X(240).
       01  WS-OP                     PIC S9(4) COMP.
       01  WS-IP                     PIC S9(4) COMP.
       01  WS-TOK                    PIC X(10).
       01  WS-TL                     PIC S9(4) COMP.
       01  WS-CH                     PIC X.
       01  WS-VAL                    PIC X(60).
       01  WS-LEN                    PIC S9(4) COMP.
       01  WS-CUT                    PIC S9(4) COMP.
       01  WS-REST                   PIC X(240).

       01  WS-COUNTS.
           05  WS-N-SCORES           PIC 9(7)  VALUE 0.
           05  WS-N-ESC              PIC 9(7)  VALUE 0.
           05  WS-N-DUE              PIC 9(7)  VALUE 0.
           05  WS-N-MISS             PIC 9(7)  VALUE 0.
           05  WS-N-COOL             PIC 9(7)  VALUE 0.
           05  WS-N-MAIL             PIC 9(7)  VALUE 0.
           05  WS-N-SENT             PIC 9(7)  VALUE 0.
           05  WS-N-SEND             PIC 9(7)  VALUE 0.
           05  WS-N-WTO              PIC 9(7)  VALUE 0.
           05  WS-N-NOCONSENT        PIC 9(7)  VALUE 0.
       01  WS-MAX-SEND               PIC 9(7)  VALUE 10.
       01  WS-MAX-WTO                PIC 9(7)  VALUE 5.

       LINKAGE SECTION.
       01  PARM-AREA.
           05  PARM-LEN              PIC S9(4) COMP.
           05  PARM-DATA             PIC X(30).

       PROCEDURE DIVISION USING PARM-AREA.
       0000-MAIN.
           PERFORM 1000-INIT
           PERFORM 2000-READ-SCORE
           PERFORM UNTIL WS-SCORE-EOF = 'Y'
               PERFORM 3000-CUSTOMER
               PERFORM 2000-READ-SCORE
           END-PERFORM
           PERFORM 8000-SUMMARY
           CLOSE SCORE-IN CONT-IN LOAN-IN DAY-IN SCORE-KS CUST-KS
                 ALERT-KS MAIL-OUT SEND-OUT HIST-OUT
           MOVE 0 TO RETURN-CODE
           GOBACK.

      *----------------------------------------------------------------*
      * PARM, SETTINGS, TEMPLATES, FILES                               *
      *----------------------------------------------------------------*
       1000-INIT.
           MOVE SPACES TO WS-P-DATE WS-P-USER
           IF PARM-LEN > 0
               UNSTRING PARM-DATA(1:PARM-LEN) DELIMITED BY ','
                   INTO WS-P-DATE WS-P-USER
               END-UNSTRING
           END-IF
           IF WS-P-DATE(1:8) IS NOT NUMERIC
               DISPLAY 'EWSALERT PARM MUST BE YYYYMMDD,USERID'
               MOVE 12 TO RETURN-CODE
               STOP RUN
           END-IF
           MOVE WS-P-DATE(1:8) TO WS-TODAY
           MOVE WS-P-USER TO WS-USER
           COMPUTE WS-TODAY-INT = FUNCTION INTEGER-OF-DATE(WS-TODAY)
           PERFORM 8800-READ-CONFIG
           IF CF-RMUSER NOT = SPACES
               MOVE CF-RMUSER TO WS-USER
           END-IF
           COMPUTE WS-TARGET-INT = WS-TODAY-INT + CF-DUEDAYS
           COMPUTE WS-TARGET = FUNCTION DATE-OF-INTEGER(WS-TARGET-INT)
           MOVE WS-TARGET(7:2) TO WS-TARGET-DD
           PERFORM 1100-TEMPLATES
           OPEN INPUT SCORE-IN
           MOVE 'SCOREIN' TO WS-FILE PERFORM 9900-CHECK-OPEN
           OPEN INPUT CONT-IN
           MOVE 'CONTIN' TO WS-FILE PERFORM 9900-CHECK-OPEN
           OPEN INPUT LOAN-IN
           MOVE 'LOANIN' TO WS-FILE PERFORM 9900-CHECK-OPEN
           OPEN INPUT DAY-IN
           MOVE 'DAYIN' TO WS-FILE PERFORM 9900-CHECK-OPEN
           OPEN OUTPUT MAIL-OUT
           MOVE 'MAILOUT' TO WS-FILE PERFORM 9900-CHECK-OPEN
           OPEN OUTPUT SEND-OUT
           MOVE 'SENDOUT' TO WS-FILE PERFORM 9900-CHECK-OPEN
           OPEN OUTPUT HIST-OUT
           MOVE 'HISTOUT' TO WS-FILE PERFORM 9900-CHECK-OPEN
           OPEN INPUT SCORE-KS
           IF WS-FS-SK NOT = '00' AND WS-FS-SK NOT = '97'
               DISPLAY 'EWSALERT OPEN ERROR SCOREKS FS ' WS-FS-SK
               MOVE 16 TO RETURN-CODE
               STOP RUN
           END-IF
           OPEN INPUT CUST-KS
           IF WS-FS-CK NOT = '00' AND WS-FS-CK NOT = '97'
               DISPLAY 'EWSALERT OPEN ERROR CUSTKS FS ' WS-FS-CK
               MOVE 16 TO RETURN-CODE
               STOP RUN
           END-IF
      *    A CLUSTER THAT NEVER HELD A RECORD CANNOT BE OPENED I-O:
      *    LOAD IT (KEYS ARE WRITTEN IN ASCENDING ORDER ANYWAY)
           OPEN I-O ALERT-KS
           IF WS-FS-AK NOT = '00' AND WS-FS-AK NOT = '97'
               DISPLAY 'EWSALERT ALERTKS EMPTY OR NEW (FS ' WS-FS-AK
                       ') - LOADING'
               SET ALERT-LOAD-MODE TO TRUE
               OPEN OUTPUT ALERT-KS
               IF WS-FS-AK NOT = '00' AND WS-FS-AK NOT = '97'
                   DISPLAY 'EWSALERT OPEN ERROR ALERTKS FS ' WS-FS-AK
                   MOVE 16 TO RETURN-CODE
                   STOP RUN
               END-IF
           END-IF
           PERFORM 2100-READ-CONT
           PERFORM 2200-READ-LOAN
           PERFORM 2300-READ-DAY.

       1100-TEMPLATES.
           OPEN INPUT TPL-IN
           IF WS-FS NOT = '00'
               DISPLAY 'EWSALERT NO MAILTPL MEMBER - PLAIN MESSAGES'
               EXIT PARAGRAPH
           END-IF
           MOVE 'N' TO WS-TPL-EOF
           PERFORM UNTIL WS-TPL-EOF = 'Y'
               READ TPL-IN
                   AT END MOVE 'Y' TO WS-TPL-EOF
                   NOT AT END
                       IF TPL-LINE(1:1) NOT = '*'
                       AND TPL-LINE NOT = SPACES AND WS-NTPL < 60
                           ADD 1 TO WS-NTPL
                           MOVE TPL-LINE(1:4) TO TP-TYPE(WS-NTPL)
                           MOVE TPL-LINE(6:1) TO TP-KIND(WS-NTPL)
                           MOVE TPL-LINE(8:73) TO TP-TEXT(WS-NTPL)
                       END-IF
               END-READ
           END-PERFORM
           CLOSE TPL-IN.

      *----------------------------------------------------------------*
      * SEQUENTIAL READS                                               *
      *----------------------------------------------------------------*
       2000-READ-SCORE.
           READ SCORE-IN
               AT END MOVE 'Y' TO WS-SCORE-EOF
           END-READ.

       2100-READ-CONT.
           READ CONT-IN
               AT END
                   MOVE 'Y' TO WS-CONT-EOF
                   MOVE HIGH-VALUES TO WS-CONT-KEY
               NOT AT END
                   MOVE CO-CUST-ID TO WS-CONT-KEY
           END-READ.

       2200-READ-LOAN.
           READ LOAN-IN
               AT END
                   MOVE 'Y' TO WS-LOAN-EOF
                   MOVE HIGH-VALUES TO WS-LOAN-KEY
               NOT AT END
                   MOVE LN-CUST-ID TO WS-LOAN-KEY
           END-READ.

       2300-READ-DAY.
           READ DAY-IN
               AT END
                   MOVE 'Y' TO WS-DAY-EOF
                   MOVE HIGH-VALUES TO WS-DAY-KEY
               NOT AT END
                   MOVE DT-CUST-ID TO WS-DAY-KEY
           END-READ.

      *----------------------------------------------------------------*
      * ONE SCORED CUSTOMER                                            *
      *----------------------------------------------------------------*
       3000-CUSTOMER.
           ADD 1 TO WS-N-SCORES
           MOVE SC-CUST-ID TO WS-CUST
      *    CONTACT
           PERFORM UNTIL WS-CONT-KEY >= WS-CUST
               PERFORM 2100-READ-CONT
           END-PERFORM
           IF WS-CONT-KEY = WS-CUST
               MOVE 'Y' TO WS-HAVE-CONT
               MOVE CONT-REC TO WS-CONT-SAVE
           ELSE
               MOVE 'N' TO WS-HAVE-CONT
               MOVE SPACES TO WS-CONT-SAVE
           END-IF
      *    LOANS: AN EMI DUE ON THE TARGET DAY?
           MOVE 'N' TO WS-DUE-FOUND
           PERFORM UNTIL WS-LOAN-KEY >= WS-CUST
               PERFORM 2200-READ-LOAN
           END-PERFORM
           PERFORM UNTIL WS-LOAN-KEY NOT = WS-CUST
               PERFORM 3100-CHECK-DUE
               PERFORM 2200-READ-LOAN
           END-PERFORM
      *    TODAY'S EVENTS: A MISSED OR BOUNCED EMI?
           MOVE 'N' TO WS-MISS-FOUND
           PERFORM UNTIL WS-DAY-KEY >= WS-CUST
               PERFORM 2300-READ-DAY
           END-PERFORM
           PERFORM UNTIL WS-DAY-KEY NOT = WS-CUST
               IF (DT-MISSED OR DT-BOUNCE) AND WS-MISS-FOUND = 'N'
                   MOVE 'Y' TO WS-MISS-FOUND
                   MOVE DT-LOAN-ID TO WS-MISS-LOAN
                   MOVE DT-AMOUNT TO WS-MISS-AMT
               END-IF
               PERFORM 2300-READ-DAY
           END-PERFORM
      *    PREVIOUS SCORE (EWSSUPD HAS ALREADY STORED TODAY'S)
           MOVE SPACES TO WS-PREV-TIER
           MOVE 0 TO WS-PREV-PROB
           MOVE WS-CUST TO SV-CUST-ID
           READ SCORE-KS
               INVALID KEY CONTINUE
           END-READ
           IF WS-FS-SK = '00' AND SV-TIMES-SCORED > 1
               MOVE SV-PREV-TIER TO WS-PREV-TIER
               MOVE SV-PREV-PROB TO WS-PREV-PROB
           END-IF
      *    NAME
           MOVE 'Customer' TO WS-NAME
           MOVE WS-CUST TO CU-CUST-ID
           READ CUST-KS
               INVALID KEY CONTINUE
           END-READ
           IF WS-FS-CK = '00'
               MOVE CU-CUST-NAME TO WS-NAME
           END-IF
      *    THE THREE ALERT TYPES, IN KEY ORDER
           IF WS-DUE-FOUND = 'Y'
           AND (SC-HIGH OR SC-MEDIUM)
               MOVE 'DUE ' TO WS-TYPE
               PERFORM 4000-ALERT
           END-IF
           IF SC-HIGH
           AND (WS-PREV-TIER NOT = 'HIGH  '
                OR SC-PROB - WS-PREV-PROB >= CF-JUMP)
               MOVE 'ESC ' TO WS-TYPE
               PERFORM 4000-ALERT
           END-IF
           IF WS-MISS-FOUND = 'Y'
               MOVE 'MISS' TO WS-TYPE
               PERFORM 4000-ALERT
           END-IF.

       3100-CHECK-DUE.
           IF WS-DUE-FOUND = 'Y' OR LN-STATUS NOT = 'A'
           OR LN-DUE-DAY IS NOT NUMERIC OR LN-TENURE IS NOT NUMERIC
           OR LN-START-DATE IS NOT NUMERIC OR LN-EMI-AMT IS NOT NUMERIC
               EXIT PARAGRAPH
           END-IF
           IF LN-DUE-DAY NOT = WS-TARGET-DD
               EXIT PARAGRAPH
           END-IF
           MOVE LN-START-DATE TO WS-DATE
           PERFORM 9300-MONTH-INDEX
           MOVE WS-MI TO WS-LMI
           MOVE WS-TARGET TO WS-DATE
           PERFORM 9300-MONTH-INDEX
           COMPUTE WS-INST = WS-MI - WS-LMI
           IF WS-INST >= 1 AND WS-INST <= LN-TENURE
               MOVE 'Y' TO WS-DUE-FOUND
               MOVE LN-LOAN-ID TO WS-DUE-LOAN
               MOVE LN-EMI-AMT TO WS-DUE-AMT
           END-IF.

      *----------------------------------------------------------------*
      * ONE ALERT OF TYPE WS-TYPE FOR WS-CUST                          *
      *----------------------------------------------------------------*
       4000-ALERT.
      *    COOL-DOWN: SAME TYPE ALERTED LESS THAN COOLDOWN DAYS AGO?
           MOVE WS-CUST TO AL-CUST-ID
           MOVE WS-TYPE TO AL-TYPE
           MOVE '23' TO WS-FS-AK
           IF NOT ALERT-LOAD-MODE
               READ ALERT-KS
                   INVALID KEY CONTINUE
               END-READ
           END-IF
           IF WS-FS-AK = '00'
               IF WS-TODAY-INT - FUNCTION INTEGER-OF-DATE(AL-DATE)
                  < CF-COOLDOWN
                   ADD 1 TO WS-N-COOL
                   EXIT PARAGRAPH
               END-IF
               ADD 1 TO AL-COUNT
           ELSE
               MOVE SPACES TO ALERT-REC
               MOVE WS-CUST TO AL-CUST-ID
               MOVE WS-TYPE TO AL-TYPE
               MOVE 1 TO AL-COUNT
           END-IF
           EVALUATE WS-TYPE
               WHEN 'DUE '  ADD 1 TO WS-N-DUE
               WHEN 'ESC '  ADD 1 TO WS-N-ESC
               WHEN OTHER   ADD 1 TO WS-N-MISS
           END-EVALUATE
           MOVE WS-TODAY TO AL-DATE
           MOVE SC-TIER TO AL-TIER
           MOVE SC-PROB TO AL-PROB
           MOVE SC-REASONS TO AL-REASONS
           MOVE 0 TO AL-RETRIES
           MOVE SPACES TO AL-CHANNEL AL-EMAIL AL-SUBJECT
      *    RELATIONSHIP MANAGER
           MOVE WS-USER TO WS-RM
           IF WS-HAVE-CONT = 'Y'
               MOVE WS-CONT-SAVE TO CONT-REC
               IF CO-RM-USER NOT = SPACES
                   MOVE CO-RM-USER TO WS-RM
               END-IF
           END-IF
           MOVE WS-RM TO AL-RM-USER
      *    VALUES FOR THE TEMPLATES
           EVALUATE WS-TYPE
               WHEN 'DUE '
                   MOVE WS-DUE-LOAN TO WS-LOAN-VAR
                   MOVE WS-DUE-AMT TO WS-AMT-VAR
                   MOVE WS-TARGET TO WS-DATE
               WHEN 'MISS'
                   MOVE WS-MISS-LOAN TO WS-LOAN-VAR
                   MOVE WS-MISS-AMT TO WS-AMT-VAR
                   MOVE WS-TODAY TO WS-DATE
               WHEN OTHER
                   MOVE SPACES TO WS-LOAN-VAR
                   MOVE 0 TO WS-AMT-VAR
                   MOVE WS-TODAY TO WS-DATE
           END-EVALUATE
           STRING WS-DATE(7:2) '-' WS-DATE(5:2) '-' WS-DATE(1:4)
               DELIMITED BY SIZE INTO WS-DATE-VAR
      *    CUSTOMER MAIL (DUE, ESC) WHEN THERE IS CONSENT AND AN ADDRESS
           MOVE 'N' TO WS-MAIL-OK
           IF WS-TYPE NOT = 'MISS'
               PERFORM 4100-MAIL-ADDRESS
               IF WS-MAIL-OK = 'Y'
                   PERFORM 5000-WRITE-MAIL
                   MOVE 'E' TO AL-CHANNEL(1:1)
               ELSE
                   ADD 1 TO WS-N-NOCONSENT
               END-IF
           END-IF
      *    RELATIONSHIP MANAGER CHANNELS (ESC, MISS)
           IF WS-TYPE NOT = 'DUE '
               IF CF-SEND = 'Y' AND WS-N-SEND < WS-MAX-SEND
                   PERFORM 6000-WRITE-SEND
                   MOVE 'S' TO AL-CHANNEL(2:1)
               END-IF
               IF CF-WTO = 'Y' AND WS-N-WTO < WS-MAX-WTO
                   PERFORM 6100-WTO
                   MOVE 'W' TO AL-CHANNEL(3:1)
               END-IF
           END-IF
      *    STATUS
           EVALUATE TRUE
               WHEN WS-MAIL-OK = 'Y' AND CF-EMAIL = 'Y'
                AND WS-N-MAIL <= CF-MAXMAIL
                   MOVE 'S' TO AL-STATUS
                   ADD 1 TO WS-N-SENT
               WHEN WS-MAIL-OK = 'Y'
                   MOVE 'Q' TO AL-STATUS
               WHEN AL-CHANNEL NOT = SPACES
                   MOVE 'S' TO AL-STATUS
               WHEN OTHER
                   MOVE 'X' TO AL-STATUS
           END-EVALUATE
           PERFORM 4200-SAVE-ALERT.

      *    WS-TO = CUSTOMER ADDRESS, OR ALERTTO WHEN OVERRIDE=Y
       4100-MAIL-ADDRESS.
           IF WS-HAVE-CONT NOT = 'Y'
               EXIT PARAGRAPH
           END-IF
           MOVE WS-CONT-SAVE TO CONT-REC
           IF NOT CO-CONSENTED OR CO-NO-CHANNEL
               EXIT PARAGRAPH
           END-IF
           MOVE SPACES TO WS-TO
           IF CO-BY-SMS
      *        SMS THROUGH AN EMAIL-TO-SMS GATEWAY (EXAMPLE DOMAIN)
               STRING CO-MOBILE(5:10) '@sms.example.com'
                   DELIMITED BY SIZE INTO WS-TO
           ELSE
               MOVE CO-EMAIL TO WS-TO
           END-IF
           MOVE WS-TO TO AL-EMAIL
           IF CF-OVERRIDE = 'Y'
               MOVE CF-ALERTTO TO WS-TO
           END-IF
           IF WS-TO NOT = SPACES
               MOVE 'Y' TO WS-MAIL-OK
           END-IF.

       4200-SAVE-ALERT.
           IF ALERT-LOAD-MODE
               WRITE ALERT-REC
           ELSE
               IF AL-COUNT > 1
                   REWRITE ALERT-REC
               ELSE
                   WRITE ALERT-REC
               END-IF
           END-IF
           IF WS-FS-AK NOT = '00'
               DISPLAY 'EWSALERT ALERTKS WRITE FS ' WS-FS-AK
                       ' KEY ' AL-KEY
           END-IF
           MOVE ALERT-REC TO HIST-REC
           WRITE HIST-REC.

      *----------------------------------------------------------------*
      * THE OUTBOX: ONE COMPLETE SMTP CONVERSATION PER MESSAGE, AS THE *
      * CSSMTP EXTERNAL WRITER READS IT FROM JES SPOOL                 *
      *----------------------------------------------------------------*
       5000-WRITE-MAIL.
           ADD 1 TO WS-N-MAIL
           MOVE SPACES TO WS-SUBJECT
           PERFORM VARYING WS-TX FROM 1 BY 1 UNTIL WS-TX > WS-NTPL
               IF TP-TYPE(WS-TX) = WS-TYPE AND TP-KIND(WS-TX) = 'S'
                   MOVE TP-TEXT(WS-TX) TO WS-IN
                   PERFORM 7000-SUBSTITUTE
                   MOVE WS-OUT TO WS-SUBJECT
               END-IF
           END-PERFORM
           IF WS-SUBJECT = SPACES
               STRING 'EWS alert ' WS-TYPE ' for ' WS-CUST
                   DELIMITED BY SIZE INTO WS-SUBJECT
           END-IF
           MOVE WS-SUBJECT TO AL-SUBJECT
           MOVE SPACES TO MAIL-LINE
           STRING 'HELO ' FUNCTION TRIM(CF-HELO)
               DELIMITED BY SIZE INTO MAIL-LINE
           PERFORM 5900-PUT
           STRING 'MAIL FROM:<' FUNCTION TRIM(CF-MAILFROM) '>'
               DELIMITED BY SIZE INTO MAIL-LINE
           PERFORM 5900-PUT
           STRING 'RCPT TO:<' FUNCTION TRIM(WS-TO) '>'
               DELIMITED BY SIZE INTO MAIL-LINE
           PERFORM 5900-PUT
           MOVE 'DATA' TO MAIL-LINE
           PERFORM 5900-PUT
           STRING 'From: ' FUNCTION TRIM(CF-BANK) ' <'
                  FUNCTION TRIM(CF-MAILFROM) '>'
               DELIMITED BY SIZE INTO MAIL-LINE
           PERFORM 5900-PUT
           STRING 'To: <' FUNCTION TRIM(WS-TO) '>'
               DELIMITED BY SIZE INTO MAIL-LINE
           PERFORM 5900-PUT
           STRING 'Subject: ' WS-SUBJECT(1:71)
               DELIMITED BY SIZE INTO MAIL-LINE
           PERFORM 5900-PUT
           MOVE SC-PROB TO WS-PROB-EDIT
           STRING 'X-EWS-Alert: ' WS-CUST ' ' FUNCTION TRIM(WS-TYPE)
                  ' ' WS-TODAY ' ' FUNCTION TRIM(SC-TIER) ' '
                  WS-PROB-EDIT ' ' SC-REASONS
               DELIMITED BY SIZE INTO MAIL-LINE
           PERFORM 5900-PUT
           MOVE SPACES TO MAIL-LINE
           PERFORM 5900-PUT
           PERFORM VARYING WS-TX FROM 1 BY 1 UNTIL WS-TX > WS-NTPL
               IF TP-TYPE(WS-TX) = WS-TYPE AND TP-KIND(WS-TX) = 'B'
                   MOVE TP-TEXT(WS-TX) TO WS-IN
                   PERFORM 7000-SUBSTITUTE
                   PERFORM 5100-PUT-BODY
               END-IF
           END-PERFORM
           MOVE '.' TO MAIL-LINE
           PERFORM 5900-PUT
           MOVE 'QUIT' TO MAIL-LINE
           PERFORM 5900-PUT.

      *    BODY LINE, WRAPPED AT 79 COLUMNS ON A BLANK
       5100-PUT-BODY.
           PERFORM UNTIL WS-OUT(80:161) = SPACES
               MOVE 79 TO WS-CUT
               PERFORM UNTIL WS-CUT < 40 OR WS-OUT(WS-CUT:1) = SPACE
                   SUBTRACT 1 FROM WS-CUT
               END-PERFORM
               IF WS-CUT < 40 MOVE 79 TO WS-CUT END-IF
               MOVE WS-OUT(1:WS-CUT) TO MAIL-LINE
               PERFORM 5900-PUT
               MOVE WS-OUT(WS-CUT + 1:) TO WS-REST
               MOVE SPACES TO WS-OUT
               MOVE FUNCTION TRIM(WS-REST LEADING) TO WS-OUT
           END-PERFORM
           MOVE WS-OUT(1:80) TO MAIL-LINE
      *    A LINE THAT IS ONLY "." WOULD END THE MESSAGE: DOUBLE IT
           IF MAIL-LINE = '.'
               MOVE '..' TO MAIL-LINE
           END-IF
           PERFORM 5900-PUT.

       5900-PUT.
           WRITE MAIL-LINE
           MOVE 'MAILOUT' TO WS-FILE PERFORM 9910-CHECK-WRITE
           MOVE SPACES TO MAIL-LINE.

      *----------------------------------------------------------------*
      * RELATIONSHIP MANAGER: TSO SEND COMMAND AND CONSOLE MESSAGE     *
      *----------------------------------------------------------------*
       6000-WRITE-SEND.
           ADD 1 TO WS-N-SEND
           PERFORM 6200-SHORT-MESSAGE
           MOVE SPACES TO SEND-LINE
      *    TSO READS COLUMNS 1-72 OF SYSTSIN ONLY: KEEP IT SHORT
           STRING '  SEND ''' WS-MSG(1:44) ''' USER('
                  FUNCTION TRIM(WS-RM) ')'
               DELIMITED BY SIZE INTO SEND-LINE
           WRITE SEND-LINE
           MOVE 'SENDOUT' TO WS-FILE PERFORM 9910-CHECK-WRITE.

       6100-WTO.
           ADD 1 TO WS-N-WTO
           PERFORM 6200-SHORT-MESSAGE
           DISPLAY WS-MSG UPON CONSOLE.

      *    E.G.  EWS910W ESC CUST0123 HIGH 81% HIGH CREDIT CARD UTILI
       6200-SHORT-MESSAGE.
           COMPUTE WS-PCT = SC-PROB * 100
           MOVE WS-PCT TO WS-PCT-EDIT
           MOVE SPACES TO WS-MSG
           IF WS-TYPE = 'MISS'
               STRING 'EWS911W MISS ' WS-CUST ' ' WS-MISS-LOAN ' '
                      FUNCTION TRIM(SC-TIER) ' '
                      FUNCTION TRIM(WS-PCT-EDIT) '%'
                   DELIMITED BY SIZE INTO WS-MSG
           ELSE
               STRING 'EWS910W ' WS-TYPE WS-CUST ' '
                      FUNCTION TRIM(SC-TIER) ' '
                      FUNCTION TRIM(WS-PCT-EDIT) '% ' SC-TOP-FACTOR
                   DELIMITED BY SIZE INTO WS-MSG
           END-IF
           INSPECT WS-MSG REPLACING ALL '''' BY ' '.

      *----------------------------------------------------------------*
      * TEMPLATE TEXT WS-IN -> WS-OUT WITH &NAME, &CUST, &LOAN,        *
      * &AMOUNT, &DUEDATE, &TIER, &PROB, &REASON, &BANK REPLACED       *
      *----------------------------------------------------------------*
       7000-SUBSTITUTE.
           MOVE SPACES TO WS-OUT
           MOVE 1 TO WS-OP
           MOVE 1 TO WS-IP
           COMPUTE WS-LEN = FUNCTION LENGTH(FUNCTION TRIM(WS-IN
                                                TRAILING))
           IF WS-IN = SPACES
               EXIT PARAGRAPH
           END-IF
           PERFORM UNTIL WS-IP > WS-LEN
               MOVE WS-IN(WS-IP:1) TO WS-CH
               IF WS-CH = '&'
                   PERFORM 7100-TOKEN
               ELSE
                   STRING WS-CH DELIMITED BY SIZE
                       INTO WS-OUT WITH POINTER WS-OP
                   ADD 1 TO WS-IP
               END-IF
           END-PERFORM.

       7100-TOKEN.
           MOVE SPACES TO WS-TOK
           MOVE 0 TO WS-TL
           ADD 1 TO WS-IP
           PERFORM UNTIL WS-IP > WS-LEN OR WS-TL >= 10
                   OR WS-IN(WS-IP:1) < 'A' OR WS-IN(WS-IP:1) > 'Z'
               ADD 1 TO WS-TL
               MOVE WS-IN(WS-IP:1) TO WS-TOK(WS-TL:1)
               ADD 1 TO WS-IP
           END-PERFORM
           MOVE SPACES TO WS-VAL
           EVALUATE WS-TOK
               WHEN 'NAME'     MOVE WS-NAME TO WS-VAL
               WHEN 'CUST'     MOVE WS-CUST TO WS-VAL
               WHEN 'LOAN'     MOVE WS-LOAN-VAR TO WS-VAL
               WHEN 'AMOUNT'   MOVE WS-AMT-VAR TO WS-AMT-EDIT
                               MOVE WS-AMT-EDIT TO WS-VAL
               WHEN 'DUEDATE'  MOVE WS-DATE-VAR TO WS-VAL
               WHEN 'TIER'     MOVE SC-TIER TO WS-VAL
               WHEN 'PROB'     MOVE SC-PROB TO WS-PROB-EDIT
                               MOVE WS-PROB-EDIT TO WS-VAL
               WHEN 'REASON'   MOVE FUNCTION LOWER-CASE(SC-TOP-FACTOR)
                                 TO WS-VAL
               WHEN 'BANK'     MOVE CF-BANK TO WS-VAL
               WHEN OTHER
                   STRING '&' WS-TOK(1:WS-TL + 1) DELIMITED BY SPACE
                       INTO WS-VAL
           END-EVALUATE
           IF WS-VAL NOT = SPACES
               STRING FUNCTION TRIM(WS-VAL) DELIMITED BY SIZE
                   INTO WS-OUT WITH POINTER WS-OP
           END-IF.

      *----------------------------------------------------------------*
      * END OF RUN: TOTALS, CONSOLE SUMMARY, SUMMARY SEND              *
      *----------------------------------------------------------------*
       8000-SUMMARY.
           DISPLAY 'EWSALERT DATE           ' WS-TODAY
           DISPLAY 'EWSALERT SCORES READ    ' WS-N-SCORES
           DISPLAY 'EWSALERT ESCALATIONS    ' WS-N-ESC
           DISPLAY 'EWSALERT DUE REMINDERS  ' WS-N-DUE
           DISPLAY 'EWSALERT MISSED EMIS    ' WS-N-MISS
           DISPLAY 'EWSALERT IN COOL-DOWN   ' WS-N-COOL
           DISPLAY 'EWSALERT NO CONSENT     ' WS-N-NOCONSENT
           DISPLAY 'EWSALERT MAILS IN OUTBOX' WS-N-MAIL
           DISPLAY 'EWSALERT MAILS RELEASED ' WS-N-SENT
           DISPLAY 'EWSALERT TSO SEND       ' WS-N-SEND
           DISPLAY 'EWSALERT WTO            ' WS-N-WTO
           MOVE SPACES TO WS-MSG
           STRING 'EWS912I ' WS-TODAY ' ESC=' WS-N-ESC
                  ' DUE=' WS-N-DUE ' MISS=' WS-N-MISS
               DELIMITED BY SIZE INTO WS-MSG
           IF CF-WTO = 'Y'
               DISPLAY WS-MSG UPON CONSOLE
           END-IF
           IF CF-SEND = 'Y'
               MOVE SPACES TO SEND-LINE
               STRING '  SEND ''' WS-MSG(1:44) ''' USER('
                      FUNCTION TRIM(WS-USER) ')'
                   DELIMITED BY SIZE INTO SEND-LINE
               WRITE SEND-LINE
           END-IF.

      *----------------------------------------------------------------*
      * HELPERS                                                        *
      *----------------------------------------------------------------*
       9300-MONTH-INDEX.
           COMPUTE WS-Y = WS-DATE / 10000
           COMPUTE WS-T = WS-DATE / 100
           COMPUTE WS-MM = FUNCTION MOD(WS-T, 100)
           COMPUTE WS-MI = WS-Y * 12 + WS-MM - 1.

       9900-CHECK-OPEN.
           IF WS-FS NOT = '00'
               DISPLAY 'EWSALERT OPEN ERROR ' WS-FILE ' FS ' WS-FS
               MOVE 16 TO RETURN-CODE
               STOP RUN
           END-IF.

       9910-CHECK-WRITE.
           IF WS-FS NOT = '00'
               DISPLAY 'EWSALERT WRITE ERROR ' WS-FILE ' FS ' WS-FS
               MOVE 16 TO RETURN-CODE
               STOP RUN
           END-IF.

           COPY CFGREAD.
