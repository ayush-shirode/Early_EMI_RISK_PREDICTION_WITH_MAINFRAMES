       IDENTIFICATION DIVISION.
       PROGRAM-ID. EWSPRBC.
      *================================================================*
      * EWSPRBC - PHASE 0 PROBE: CHECK THAT THIS Z/OS AND COMPILER     *
      *           SUPPORT EVERYTHING THE MAINFRAME-NATIVE EWS USES     *
      *                                                                *
      *   1  FUNCTION RANDOM(SEED) REPEATS FOR THE SAME SEED           *
      *      (THE SIMULATOR MUST BE ABLE TO RE-RUN A DAY EXACTLY)      *
      *   2  FUNCTION RANDOM IS ROUGHLY UNIFORM (MEAN OF 10000 ~ 0.5)  *
      *   3  FUNCTION EXP AND COMP-2 FLOATING POINT (LOGISTIC MODEL)   *
      *   4  INTEGER-OF-DATE / DATE-OF-INTEGER (SIMULATED CALENDAR)    *
      *   5  DISPLAY UPON CONSOLE (WTO ALERT CHANNEL)                  *
      *                                                                *
      *   EVERY RESULT IS PRINTED TO SYSOUT AS 'EWSPRBC CHECK N ...'.  *
      *   RETURN CODE  0 ALL OK   8 AT LEAST ONE CHECK FAILED          *
      *================================================================*
       DATA DIVISION.
       WORKING-STORAGE SECTION.
       01  WS-SEED                   PIC 9(9)  VALUE 4711.
       01  WS-R1                     COMP-2.
       01  WS-R2                     COMP-2.
       01  WS-R3                     COMP-2.
       01  WS-SUM                    COMP-2    VALUE 0.
       01  WS-MEAN                   COMP-2.
       01  WS-E                      COMP-2.
       01  WS-SIG                    COMP-2.
       01  WS-DIFF                   COMP-2.
       01  WS-I                      PIC 9(5)  COMP.
       01  WS-INT                    PIC S9(9) COMP.
       01  WS-DATE                   PIC 9(8).
       01  WS-SHOW                   PIC -9.9(6).
       01  WS-FAILED                 PIC 9(2)  VALUE 0.

       PROCEDURE DIVISION.
       0000-MAIN.
           DISPLAY 'EWSPRBC MAINFRAME-NATIVE EWS CAPABILITY PROBE'
           PERFORM 1000-RANDOM-REPEATS
           PERFORM 2000-RANDOM-UNIFORM
           PERFORM 3000-EXP-FLOAT
           PERFORM 4000-DATES
           PERFORM 5000-CONSOLE
           IF WS-FAILED = 0
               DISPLAY 'EWSPRBC ALL CHECKS PASSED'
               MOVE 0 TO RETURN-CODE
           ELSE
               DISPLAY 'EWSPRBC CHECKS FAILED: ' WS-FAILED
               MOVE 8 TO RETURN-CODE
           END-IF
           GOBACK.

       1000-RANDOM-REPEATS.
           COMPUTE WS-R1 = FUNCTION RANDOM(WS-SEED)
           COMPUTE WS-R2 = FUNCTION RANDOM
           COMPUTE WS-R3 = FUNCTION RANDOM(WS-SEED)
           MOVE WS-R1 TO WS-SHOW
           IF WS-R3 = WS-R1 AND WS-R2 NOT = WS-R1
               DISPLAY 'EWSPRBC CHECK 1 OK   RANDOM REPEATS FOR SEED, '
                       'FIRST VALUE ' WS-SHOW
           ELSE
               DISPLAY 'EWSPRBC CHECK 1 FAIL RANDOM NOT REPEATABLE'
               ADD 1 TO WS-FAILED
           END-IF.

       2000-RANDOM-UNIFORM.
           COMPUTE WS-R1 = FUNCTION RANDOM(WS-SEED)
           MOVE 0 TO WS-SUM
           PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > 10000
               COMPUTE WS-SUM = WS-SUM + FUNCTION RANDOM
           END-PERFORM
           COMPUTE WS-MEAN = WS-SUM / 10000
           MOVE WS-MEAN TO WS-SHOW
           IF WS-MEAN > 0.48 AND WS-MEAN < 0.52
               DISPLAY 'EWSPRBC CHECK 2 OK   MEAN OF 10000 RANDOMS '
                       WS-SHOW
           ELSE
               DISPLAY 'EWSPRBC CHECK 2 FAIL MEAN OF 10000 RANDOMS '
                       WS-SHOW
               ADD 1 TO WS-FAILED
           END-IF.

       3000-EXP-FLOAT.
           COMPUTE WS-E = FUNCTION EXP(1)
           COMPUTE WS-SIG = 1 / (1 + FUNCTION EXP(-2.5))
           COMPUTE WS-DIFF = FUNCTION ABS(WS-E - 2.718281828)
                           + FUNCTION ABS(WS-SIG - 0.924141820)
           MOVE WS-SIG TO WS-SHOW
           IF WS-DIFF < 0.000001
               DISPLAY 'EWSPRBC CHECK 3 OK   EXP AND COMP-2, '
                       'SIGMOID(2.5) ' WS-SHOW
           ELSE
               DISPLAY 'EWSPRBC CHECK 3 FAIL EXP OR COMP-2 INACCURATE'
               ADD 1 TO WS-FAILED
           END-IF.

       4000-DATES.
           COMPUTE WS-INT = FUNCTION INTEGER-OF-DATE(20260131) + 1
           COMPUTE WS-DATE = FUNCTION DATE-OF-INTEGER(WS-INT)
           IF WS-DATE = 20260201
               DISPLAY 'EWSPRBC CHECK 4 OK   20260131 + 1 DAY = '
                       WS-DATE
           ELSE
               DISPLAY 'EWSPRBC CHECK 4 FAIL 20260131 + 1 DAY = '
                       WS-DATE
               ADD 1 TO WS-FAILED
           END-IF.

       5000-CONSOLE.
           DISPLAY 'EWS900I EWS PROBE: WTO FROM BATCH COBOL WORKS'
               UPON CONSOLE
           DISPLAY 'EWSPRBC CHECK 5 SENT WTO EWS900I - LOOK FOR IT '
                   'IN SDSF LOG OR THE JOB JESMSGLG'.
