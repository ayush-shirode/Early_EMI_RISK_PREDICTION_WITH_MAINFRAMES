       IDENTIFICATION DIVISION.
       PROGRAM-ID. EWSNEXT.
      *================================================================*
      * EWSNEXT - SUBMIT THE NEXT SIMULATED DAY (JOB EWSDAILY)         *
      *           THROUGH THE INTERNAL READER. JCL + COBOL ONLY: THE   *
      *           SAME AS OPTION 9 RUN, WITHOUT ISPF OR REXX.          *
      *                                                                *
      *   PARM='N'  DAYS TO RUN, 1-7 (THE SHARED-SYSTEM LIMIT)         *
      *   CLOCKIN   EWS.SIMCLOCK           THE DAY TO RUN = CLOCK + 1  *
      *   CFGIN     EWS.PARMLIB(ALERTCFG)  EMAIL, SMTPCLS, SMTPWTR     *
      *   JCLIN     EWS.JCL(EWSDAILY)      THE DAILY JOB AS INSTALLED  *
      *   JCLOUT    SYSOUT=(*,INTRDR)      THE TAILORED COPY           *
      *                                                                *
      *   IN THE COPY                                                  *
      *     //SASOF    SET ASOF=      BECOMES THE DAY TO RUN           *
      *     //SSMTPCLS / //SSMTPWTR   TAKE THE ALERTCFG VALUES         *
      *     EMAIL=Y                   THE OPTIONAL ALR120 STEP (MAIL   *
      *                               TO CSSMTP) IS UNCOMMENTED        *
      *     N > 1                     STEP NXT950 IS ADDED AT THE END: *
      *                               EWSNEXT PARM N-1, ONLY WHEN      *
      *                               EVERY STEP OF THE DAY ENDED      *
      *                               RC <= 4. A FAILED DAY STOPS THE  *
      *                               CHAIN; EWSTICK REFUSES A DAY     *
      *                               THAT IS SKIPPED OR RUN TWICE.    *
      *   THE JOB IS READ WHOLE AND CHECKED BEFORE ANYTHING IS WRITTEN *
      *   TO THE INTERNAL READER, SO A BAD MEMBER SUBMITS NOTHING.     *
      *                                                                *
      *   RETURN CODE  0 SUBMITTED   8 BAD PARM                        *
      *               12 EWSDAILY NOT AS EXPECTED   16 FILE ERROR      *
      *================================================================*
       ENVIRONMENT DIVISION.
       INPUT-OUTPUT SECTION.
       FILE-CONTROL.
           SELECT CLOCK-IN  ASSIGN TO CLOCKIN  FILE STATUS IS WS-FS.
           SELECT CFG-IN    ASSIGN TO CFGIN    FILE STATUS IS WS-FS.
           SELECT JCL-IN    ASSIGN TO JCLIN    FILE STATUS IS WS-FS.
           SELECT JCL-OUT   ASSIGN TO JCLOUT   FILE STATUS IS WS-FS.

       DATA DIVISION.
       FILE SECTION.
       FD  CLOCK-IN  RECORDING MODE F.
       01  CLOCK-IN-REC              PIC X(80).
       FD  CFG-IN    RECORDING MODE F.
       01  CFG-LINE                  PIC X(80).
       FD  JCL-IN    RECORDING MODE F.
       01  JCL-IN-REC                PIC X(80).
       FD  JCL-OUT   RECORDING MODE F.
       01  JCL-OUT-REC               PIC X(80).

       WORKING-STORAGE SECTION.
       01  WS-FS                     PIC XX.
       01  WS-FILE                   PIC X(8).
       01  WS-EOF                    PIC X     VALUE 'N'.
           88  AT-EOF                          VALUE 'Y'.
       01  WS-DAYS                   PIC 9     VALUE 0.
       01  WS-LEFT                   PIC 9     VALUE 0.
       01  WS-NEXT                   PIC 9(8).
       01  WS-NEXT-INT               PIC S9(9) COMP.
           COPY CLOCKREC.

      *    ALERTCFG VALUES THAT CHANGE THE JOB
       01  WS-EMAIL                  PIC X     VALUE 'N'.
       01  WS-SMTPCLS                PIC X     VALUE 'B'.
       01  WS-SMTPWTR                PIC X(8)  VALUE 'CSSMTP'.
       01  WS-CFG-KEY                PIC X(20).
       01  WS-CFG-VAL                PIC X(60).

      *    THE JOB, READ WHOLE
       01  WS-JCL.
           05  WS-JN                 PIC 9(4)  VALUE 0.
           05  WS-JLINE              PIC X(80) OCCURS 1000 TIMES.
       01  WS-J                      PIC 9(4).
       01  WS-TMP                    PIC X(78).
       01  WS-FOUND-ASOF             PIC X     VALUE 'N'.
       01  WS-OPT                    PIC X     VALUE 'N'.
       01  WS-OPT-SEEN               PIC X     VALUE 'N'.
       01  WS-OPT-MARK               PIC X(43) VALUE
           '//* --- OPTIONAL STEP, REMOVE //* TO USE IT'.

       LINKAGE SECTION.
       01  PARM-AREA.
           05  PARM-LEN              PIC S9(4) COMP.
           05  PARM-DATA             PIC X(20).

       PROCEDURE DIVISION USING PARM-AREA.
       0000-MAIN.
           IF PARM-LEN = 1 AND PARM-DATA(1:1) IS NUMERIC
               MOVE PARM-DATA(1:1) TO WS-DAYS
           END-IF
           IF WS-DAYS < 1 OR WS-DAYS > 7
               DISPLAY 'EWSNEXT PARM MUST BE THE NUMBER OF DAYS, 1-7'
               MOVE 8 TO RETURN-CODE
               STOP RUN
           END-IF
           COMPUTE WS-LEFT = WS-DAYS - 1
           PERFORM 1000-READ-CLOCK
           PERFORM 2000-READ-CONFIG
           PERFORM 3000-READ-JOB
           PERFORM 4000-TAILOR
           PERFORM 5000-SUBMIT
           DISPLAY 'EWSNEXT DAY ' WS-NEXT ' SUBMITTED (EWSDAILY), '
                   WS-LEFT ' MORE DAY(S) TO FOLLOW, EMAIL=' WS-EMAIL
           MOVE 0 TO RETURN-CODE
           GOBACK.

      *----------------------------------------------------------------*
      * THE DAY TO RUN IS THE DAY AFTER THE CLOCK                      *
      *----------------------------------------------------------------*
       1000-READ-CLOCK.
           MOVE 'CLOCKIN' TO WS-FILE
           OPEN INPUT CLOCK-IN
           PERFORM 9900-CHECK-OPEN
           READ CLOCK-IN
               AT END
                   DISPLAY 'EWSNEXT SIMCLOCK IS EMPTY - RUN EWSINIT'
                   MOVE 16 TO RETURN-CODE
                   STOP RUN
           END-READ
           MOVE CLOCK-IN-REC TO CLOCK-REC
           CLOSE CLOCK-IN
           IF CK-DATE IS NOT NUMERIC
               DISPLAY 'EWSNEXT SIMCLOCK DATE IS NOT VALID: ' CK-DATE
               MOVE 16 TO RETURN-CODE
               STOP RUN
           END-IF
           COMPUTE WS-NEXT-INT = FUNCTION INTEGER-OF-DATE(CK-DATE) + 1
           COMPUTE WS-NEXT = FUNCTION DATE-OF-INTEGER(WS-NEXT-INT).

      *----------------------------------------------------------------*
      * ALERTCFG: KEYWORD=VALUE, '*' IN COLUMN 1 IS A COMMENT. A       *
      * MISSING MEMBER KEEPS THE DEFAULTS (NO MAIL).                   *
      *----------------------------------------------------------------*
       2000-READ-CONFIG.
           OPEN INPUT CFG-IN
           IF WS-FS NOT = '00'
               DISPLAY 'EWSNEXT ALERTCFG NOT READ (FS ' WS-FS
                       '), EMAIL=N'
               EXIT PARAGRAPH
           END-IF
           MOVE 'N' TO WS-EOF
           PERFORM UNTIL AT-EOF
               READ CFG-IN
                   AT END SET AT-EOF TO TRUE
                   NOT AT END PERFORM 2100-CONFIG-LINE
               END-READ
           END-PERFORM
           CLOSE CFG-IN.

       2100-CONFIG-LINE.
           IF CFG-LINE(1:1) = '*' OR CFG-LINE = SPACES
               EXIT PARAGRAPH
           END-IF
           MOVE SPACES TO WS-CFG-KEY WS-CFG-VAL
           UNSTRING CFG-LINE DELIMITED BY '='
               INTO WS-CFG-KEY WS-CFG-VAL
           END-UNSTRING
           EVALUATE FUNCTION TRIM(WS-CFG-KEY)
               WHEN 'EMAIL'
                   MOVE FUNCTION UPPER-CASE(WS-CFG-VAL(1:1))
                     TO WS-EMAIL
               WHEN 'SMTPCLS'
                   IF WS-CFG-VAL(1:1) NOT = SPACE
                       MOVE WS-CFG-VAL(1:1) TO WS-SMTPCLS
                   END-IF
               WHEN 'SMTPWTR'
                   IF WS-CFG-VAL(1:8) NOT = SPACES
                       MOVE WS-CFG-VAL(1:8) TO WS-SMTPWTR
                   END-IF
               WHEN OTHER
                   CONTINUE
           END-EVALUATE.

      *----------------------------------------------------------------*
      * READ EWS.JCL(EWSDAILY) INTO THE TABLE                          *
      *----------------------------------------------------------------*
       3000-READ-JOB.
           MOVE 'JCLIN' TO WS-FILE
           OPEN INPUT JCL-IN
           PERFORM 9900-CHECK-OPEN
           MOVE 'N' TO WS-EOF
           PERFORM UNTIL AT-EOF
               READ JCL-IN
                   AT END SET AT-EOF TO TRUE
                   NOT AT END
                       IF WS-JN >= 990
                           DISPLAY 'EWSNEXT EWSDAILY HAS TOO MANY'
                                   ' LINES (MORE THAN 990)'
                           MOVE 12 TO RETURN-CODE
                           STOP RUN
                       END-IF
                       ADD 1 TO WS-JN
                       MOVE JCL-IN-REC TO WS-JLINE(WS-JN)
               END-READ
           END-PERFORM
           CLOSE JCL-IN
           IF WS-JN = 0 OR WS-JLINE(1)(1:11) NOT = '//EWSDAILY '
               DISPLAY 'EWSNEXT JCLIN IS NOT THE EWSDAILY JOB'
               MOVE 12 TO RETURN-CODE
               STOP RUN
           END-IF.

      *----------------------------------------------------------------*
      * CHANGE THE SET LINES, OPTIONALLY THE MAIL STEP, ADD NXT950     *
      *----------------------------------------------------------------*
       4000-TAILOR.
           PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-JN
               EVALUATE TRUE
                   WHEN WS-JLINE(WS-J)(1:8) = '//SASOF '
                       MOVE SPACES TO WS-JLINE(WS-J)
                       STRING '//SASOF    SET ASOF=' WS-NEXT
                           DELIMITED BY SIZE INTO WS-JLINE(WS-J)
                       END-STRING
                       MOVE 'Y' TO WS-FOUND-ASOF
                   WHEN WS-JLINE(WS-J)(1:11) = '//SSMTPCLS '
                       MOVE SPACES TO WS-JLINE(WS-J)
                       STRING '//SSMTPCLS SET SMTPCLS=' WS-SMTPCLS
                           DELIMITED BY SIZE INTO WS-JLINE(WS-J)
                       END-STRING
                   WHEN WS-JLINE(WS-J)(1:11) = '//SSMTPWTR '
                       MOVE SPACES TO WS-JLINE(WS-J)
                       STRING '//SSMTPWTR SET SMTPWTR='
                              FUNCTION TRIM(WS-SMTPWTR)
                           DELIMITED BY SIZE INTO WS-JLINE(WS-J)
                       END-STRING
                   WHEN WS-JLINE(WS-J)(1:43) = WS-OPT-MARK
                       MOVE 'Y' TO WS-OPT-SEEN
                       IF WS-EMAIL = 'Y'
                           MOVE 'Y' TO WS-OPT
                       END-IF
                   WHEN WS-OPT = 'Y'
                       PERFORM 4100-UNCOMMENT
                   WHEN OTHER
                       CONTINUE
               END-EVALUATE
           END-PERFORM
           IF WS-FOUND-ASOF NOT = 'Y'
               DISPLAY 'EWSNEXT EWSDAILY HAS NO //SASOF SET LINE'
               MOVE 12 TO RETURN-CODE
               STOP RUN
           END-IF
           IF WS-EMAIL = 'Y' AND WS-OPT-SEEN NOT = 'Y'
               DISPLAY 'EWSNEXT EMAIL=Y BUT EWSDAILY HAS NO OPTIONAL'
                       ' MAIL STEP - THE OUTBOX STAYS QUEUED'
           END-IF
           IF WS-LEFT > 0
               PERFORM 4200-ADD-NEXT-STEP
           END-IF.

      *    THE OPTIONAL BLOCK IS EVERY '//*X...' LINE AFTER THE MARKER
      *    (X NOT BLANK): '//*IF210' -> '//IF210', '//** TEXT' ->
      *    '//* TEXT'. THE FIRST OTHER LINE ENDS THE BLOCK.
       4100-UNCOMMENT.
           IF WS-JLINE(WS-J)(1:3) = '//*'
              AND WS-JLINE(WS-J)(4:1) NOT = SPACE
               MOVE WS-JLINE(WS-J)(4:77) TO WS-TMP
               MOVE WS-TMP TO WS-JLINE(WS-J)(3:78)
           ELSE
               MOVE 'N' TO WS-OPT
           END-IF.

       4200-ADD-NEXT-STEP.
           MOVE '//*' TO WS-JLINE(WS-JN + 1)
           MOVE SPACES TO WS-JLINE(WS-JN + 2)
           STRING '//* NXT950: ' WS-LEFT ' MORE DAY(S). SUBMITTED BY'
                  ' EWSNEXT ONLY IF THE DAY WORKED'
               DELIMITED BY SIZE INTO WS-JLINE(WS-JN + 2)
           END-STRING
           MOVE '//IF950    IF (RC <= 4 & ABEND = FALSE) THEN'
             TO WS-JLINE(WS-JN + 3)
           MOVE SPACES TO WS-JLINE(WS-JN + 4)
           STRING '//NXT950   EXEC PGM=EWSNEXT,PARM=''' WS-LEFT ''''
               DELIMITED BY SIZE INTO WS-JLINE(WS-JN + 4)
           END-STRING
           MOVE '//STEPLIB  DD DSN=&SYSUID..LOAD,DISP=SHR'
             TO WS-JLINE(WS-JN + 5)
           MOVE '//SYSOUT   DD SYSOUT=*'
             TO WS-JLINE(WS-JN + 6)
           MOVE '//CLOCKIN  DD DSN=&SYSUID..EWS.SIMCLOCK,DISP=SHR'
             TO WS-JLINE(WS-JN + 7)
           MOVE SPACES TO WS-JLINE(WS-JN + 8)
           STRING '//CFGIN    DD DSN=&SYSUID..EWS.PARMLIB(ALERTCFG),'
                  'DISP=SHR'
               DELIMITED BY SIZE INTO WS-JLINE(WS-JN + 8)
           END-STRING
           MOVE '//JCLIN    DD DSN=&SYSUID..EWS.JCL(EWSDAILY),DISP=SHR'
             TO WS-JLINE(WS-JN + 9)
           MOVE '//JCLOUT   DD SYSOUT=(*,INTRDR)'
             TO WS-JLINE(WS-JN + 10)
           MOVE '//IF950E   ENDIF'
             TO WS-JLINE(WS-JN + 11)
           ADD 11 TO WS-JN.

      *----------------------------------------------------------------*
      * HAND THE JOB TO JES                                            *
      *----------------------------------------------------------------*
       5000-SUBMIT.
           MOVE 'JCLOUT' TO WS-FILE
           OPEN OUTPUT JCL-OUT
           PERFORM 9900-CHECK-OPEN
           PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-JN
               MOVE WS-JLINE(WS-J) TO JCL-OUT-REC
               WRITE JCL-OUT-REC
               IF WS-FS NOT = '00'
                   DISPLAY 'EWSNEXT WRITE ERROR JCLOUT FS ' WS-FS
                   MOVE 16 TO RETURN-CODE
                   STOP RUN
               END-IF
           END-PERFORM
           CLOSE JCL-OUT.

       9900-CHECK-OPEN.
           IF WS-FS NOT = '00'
               DISPLAY 'EWSNEXT OPEN ERROR ' WS-FILE ' FS ' WS-FS
               MOVE 16 TO RETURN-CODE
               STOP RUN
           END-IF.
