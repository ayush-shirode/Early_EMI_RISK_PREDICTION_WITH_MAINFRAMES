       CBL DYNAM
       IDENTIFICATION DIVISION.
       PROGRAM-ID. EWSKSDSV.
      *================================================================*
      * EWSKSDSV - ISPF DIALOG SUBPROGRAM FOR KEYED VSAM KSDS LOOKUP   *
      *   READS CUSTKS (EWS.CUSTKSDS) AND SCOREKS (EWS.SCORKSDS) BY    *
      *   CUSTOMER ID USING RANDOM ACCESS AND RETURNS FIELDS TO ISPF   *
      *   VIA ISPLINK (VCOPY / VREPLACE).                              *
      *                                                                *
      *   INPUT  ISPF VAR : VCUSTID (8-CHAR KEY)                       *
      *   OUTPUT ISPF VARS: VNAME VCITY VEMP VAGE VCSCR VINC VSTAT     *
      *                     VPROB VTIER VPPROB VCNT VASOF VFACT        *
      *                     VRAWC VRAWS                                *
      *   RETURN CODE     : 0 OK   16 CUSTKS OPEN ERROR                *
      *================================================================*
       ENVIRONMENT DIVISION.
       INPUT-OUTPUT SECTION.
       FILE-CONTROL.
           SELECT CUST-KS  ASSIGN TO CUSTKS
                  ORGANIZATION IS INDEXED
                  ACCESS MODE IS RANDOM
                  RECORD KEY IS CU-CUST-ID
                  FILE STATUS IS WS-FS-CUST.
           SELECT SCORE-KS ASSIGN TO SCOREKS
                  ORGANIZATION IS INDEXED
                  ACCESS MODE IS RANDOM
                  RECORD KEY IS SV-CUST-ID
                  FILE STATUS IS WS-FS-SCOR.

       DATA DIVISION.
       FILE SECTION.
       FD  CUST-KS.
           COPY CUSTREC.
       FD  SCORE-KS.
           COPY SCOREVS.

       WORKING-STORAGE SECTION.
       01  WS-FS-CUST                PIC XX VALUE SPACES.
       01  WS-FS-SCOR                PIC XX VALUE SPACES.
       01  WS-CUST-ID                PIC X(8) VALUE SPACES.
       01  WS-LEN                    PIC S9(9) COMP VALUE 0.
       01  WS-LEN-8                  PIC S9(9) COMP VALUE 8.
       01  WS-PCT                    PIC 9(3)V99 VALUE 0.

       01  WS-OUT-FIELDS.
           05  WO-NAME               PIC X(30) VALUE '-'.
           05  WO-CITY               PIC X(20) VALUE '-'.
           05  WO-EMP                PIC X(1)  VALUE '-'.
           05  WO-AGE                PIC X(3)  VALUE '-'.
           05  WO-CSCR               PIC X(3)  VALUE '-'.
           05  WO-INC                PIC X(10) VALUE '-'.
           05  WO-STAT               PIC X(1)  VALUE '-'.
           05  WO-PROB               PIC X(7)  VALUE '-'.
           05  WO-TIER               PIC X(6)  VALUE '-'.
           05  WO-PPROB              PIC X(7)  VALUE '-'.
           05  WO-CNT                PIC X(4)  VALUE '-'.
           05  WO-ASOF               PIC X(8)  VALUE '-'.
           05  WO-FACT               PIC X(30) VALUE '-'.
           05  WO-RAWC               PIC X(100) VALUE SPACES.
           05  WO-RAWS               PIC X(100) VALUE SPACES.

      *    ISPLINK ARGUMENTS MUST BE DATA ITEMS (NOT LITERALS)
       01  WS-ISPF-ARGS.
           05  WS-VCOPY              PIC X(8)  VALUE 'VCOPY'.
           05  WS-VREPLACE           PIC X(8)  VALUE 'VREPLACE'.
           05  WS-MOVE               PIC X(8)  VALUE 'MOVE'.
           05  WS-VCUSTID            PIC X(9)  VALUE '(VCUSTID)'.
           05  WS-VNAME              PIC X(10).

       01  WS-EDIT.
           05  WE-INC                PIC Z(6)9.99.
           05  WE-AGE                PIC ZZ9.
           05  WE-CSCR               PIC ZZ9.
           05  WE-PCT                PIC ZZ9.99.
           05  WE-CNT                PIC ZZZ9.

       PROCEDURE DIVISION.
       0000-MAIN.
           MOVE 8 TO WS-LEN-8
           CALL 'ISPLINK' USING WS-VCOPY WS-VCUSTID
                WS-LEN-8 WS-CUST-ID WS-MOVE
           OPEN INPUT CUST-KS
           IF WS-FS-CUST NOT = '00' AND WS-FS-CUST NOT = '97'
               MOVE 16 TO RETURN-CODE
               GOBACK
           END-IF
           PERFORM 1000-READ-CUST
           CLOSE CUST-KS

           OPEN INPUT SCORE-KS
           IF WS-FS-SCOR = '00' OR WS-FS-SCOR = '97'
               PERFORM 2000-READ-SCORE
               CLOSE SCORE-KS
           END-IF

           PERFORM 3000-PUSH-VARS
           MOVE 0 TO RETURN-CODE
           GOBACK.

       1000-READ-CUST.
           MOVE WS-CUST-ID TO CU-CUST-ID
           READ CUST-KS
               INVALID KEY CONTINUE
           END-READ
           IF WS-FS-CUST = '00'
               MOVE CU-CUST-NAME     TO WO-NAME
               MOVE CU-CITY          TO WO-CITY
               MOVE CU-EMP-TYPE      TO WO-EMP
               MOVE CU-AGE           TO WE-AGE
               MOVE WE-AGE           TO WO-AGE
               MOVE CU-CREDIT-SCORE  TO WE-CSCR
               MOVE WE-CSCR          TO WO-CSCR
               MOVE CU-MONTHLY-INCOME TO WE-INC
               MOVE WE-INC           TO WO-INC
               MOVE CU-STATUS        TO WO-STAT
               MOVE CUST-REC          TO WO-RAWC
           END-IF.

       2000-READ-SCORE.
           MOVE WS-CUST-ID TO SV-CUST-ID
           READ SCORE-KS
               INVALID KEY CONTINUE
           END-READ
           IF WS-FS-SCOR = '00'
               COMPUTE WS-PCT = SV-PROB * 100
               MOVE WS-PCT           TO WE-PCT
               STRING WE-PCT '%' DELIMITED BY SIZE INTO WO-PROB
               MOVE SV-TIER          TO WO-TIER
               IF SV-PREV-ASOF > 0
                   COMPUTE WS-PCT = SV-PREV-PROB * 100
                   MOVE WS-PCT       TO WE-PCT
                   STRING WE-PCT '%' DELIMITED BY SIZE INTO WO-PPROB
               END-IF
               MOVE SV-TIMES-SCORED  TO WE-CNT
               MOVE WE-CNT           TO WO-CNT
               MOVE SV-ASOF          TO WO-ASOF
               MOVE SV-TOP-FACTOR    TO WO-FACT
               MOVE SCOREVS-REC      TO WO-RAWS
           END-IF.

       3000-PUSH-VARS.
           MOVE 30  TO WS-LEN
           MOVE '(VNAME   )' TO WS-VNAME
           CALL 'ISPLINK' USING WS-VREPLACE WS-VNAME WS-LEN WO-NAME
           MOVE '(VFACT   )' TO WS-VNAME
           CALL 'ISPLINK' USING WS-VREPLACE WS-VNAME WS-LEN WO-FACT
           MOVE 20  TO WS-LEN
           MOVE '(VCITY   )' TO WS-VNAME
           CALL 'ISPLINK' USING WS-VREPLACE WS-VNAME WS-LEN WO-CITY
           MOVE 1   TO WS-LEN
           MOVE '(VEMP    )' TO WS-VNAME
           CALL 'ISPLINK' USING WS-VREPLACE WS-VNAME WS-LEN WO-EMP
           MOVE '(VSTAT   )' TO WS-VNAME
           CALL 'ISPLINK' USING WS-VREPLACE WS-VNAME WS-LEN WO-STAT
           MOVE 3   TO WS-LEN
           MOVE '(VAGE    )' TO WS-VNAME
           CALL 'ISPLINK' USING WS-VREPLACE WS-VNAME WS-LEN WO-AGE
           MOVE '(VCSCR   )' TO WS-VNAME
           CALL 'ISPLINK' USING WS-VREPLACE WS-VNAME WS-LEN WO-CSCR
           MOVE 10  TO WS-LEN
           MOVE '(VINC    )' TO WS-VNAME
           CALL 'ISPLINK' USING WS-VREPLACE WS-VNAME WS-LEN WO-INC
           MOVE 7   TO WS-LEN
           MOVE '(VPROB   )' TO WS-VNAME
           CALL 'ISPLINK' USING WS-VREPLACE WS-VNAME WS-LEN WO-PROB
           MOVE '(VPPROB  )' TO WS-VNAME
           CALL 'ISPLINK' USING WS-VREPLACE WS-VNAME WS-LEN WO-PPROB
           MOVE 6   TO WS-LEN
           MOVE '(VTIER   )' TO WS-VNAME
           CALL 'ISPLINK' USING WS-VREPLACE WS-VNAME WS-LEN WO-TIER
           MOVE 4   TO WS-LEN
           MOVE '(VCNT    )' TO WS-VNAME
           CALL 'ISPLINK' USING WS-VREPLACE WS-VNAME WS-LEN WO-CNT
           MOVE 8   TO WS-LEN
           MOVE '(VASOF   )' TO WS-VNAME
           CALL 'ISPLINK' USING WS-VREPLACE WS-VNAME WS-LEN WO-ASOF
           MOVE 100 TO WS-LEN
           MOVE '(VRAWC   )' TO WS-VNAME
           CALL 'ISPLINK' USING WS-VREPLACE WS-VNAME WS-LEN WO-RAWC
           MOVE '(VRAWS   )' TO WS-VNAME
           CALL 'ISPLINK' USING WS-VREPLACE WS-VNAME WS-LEN WO-RAWS.
