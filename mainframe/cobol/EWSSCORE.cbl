       IDENTIFICATION DIVISION.
       PROGRAM-ID. EWSSCORE.
      *================================================================*
      * EWSSCORE - SCORE EVERY CUSTOMER WITH THE MODEL FROM EWSTRAIN   *
      *            AND EXPLAIN EACH SCORE WITH 3 REASON CODES          *
      *                                                                *
      *   FEATIN   EWS.FEATURES          FEATREC FB 200 (MODE SCORE)   *
      *   MODELIN  EWS.PARMLIB(MODEL)    MODELREC (WRITTEN BY EWSTRAIN)*
      *   REASIN   EWS.PARMLIB(REASONS)  CODE + 30 CHARACTER TEXT      *
      *   CFGIN    EWS.PARMLIB(ALERTCFG) HIGHPROB / MEDPROB = TIERS    *
      *   SCOREOUT EWS.SCORES            SCOREREC FB 80                *
      *                                                                *
      *   P = 1 / (1 + EXP(-(B + SUM W(J) * Z(J))))                    *
      *   Z(J) = (X(J) - MEAN(J)) / STD(J), CUT TO -5..+5 (AS TRAINED) *
      *   TIER   HIGH >= HIGHPROB > MEDIUM >= MEDPROB > LOW            *
      *   ACTION INTV / REVW / MON (SAME CODES AS THE OFF-HOST MODEL)  *
      *   REASONS: THE 3 INPUTS WITH THE LARGEST POSITIVE W(J) * Z(J), *
      *   I.E. THAT PUSH THIS CUSTOMER'S RISK UP THE MOST. CODE =      *
      *   H (VALUE ABOVE AVERAGE) OR L (BELOW) + INPUT NUMBER. FOR A   *
      *   LINEAR MODEL THESE CONTRIBUTIONS ARE EXACT.                  *
      *                                                                *
      *   RETURN CODE  0 OK   12 NO MODEL (RUN EWSTRAIN)  16 FILE ERROR*
      *================================================================*
       ENVIRONMENT DIVISION.
       INPUT-OUTPUT SECTION.
       FILE-CONTROL.
           SELECT FEAT-IN   ASSIGN TO FEATIN   FILE STATUS IS WS-FS.
           SELECT MODEL-IN  ASSIGN TO MODELIN  FILE STATUS IS WS-FS.
           SELECT REAS-IN   ASSIGN TO REASIN   FILE STATUS IS WS-FS.
           SELECT SCORE-OUT ASSIGN TO SCOREOUT FILE STATUS IS WS-FS.
           SELECT CFG-IN    ASSIGN TO CFGIN    FILE STATUS IS WS-FS-CFG.

       DATA DIVISION.
       FILE SECTION.
       FD  FEAT-IN   RECORDING MODE F.
           COPY FEATREC.
       FD  MODEL-IN  RECORDING MODE F.
           COPY MODELREC.
       FD  REAS-IN   RECORDING MODE F.
       01  REAS-LINE                 PIC X(80).
       FD  SCORE-OUT RECORDING MODE F.
           COPY SCOREREC.
       FD  CFG-IN    RECORDING MODE F.
       01  CFG-LINE                  PIC X(80).

       WORKING-STORAGE SECTION.
           COPY CFGWS.
           COPY FEATVEC.
       01  WS-FS                     PIC XX.
       01  WS-EOF                    PIC X.
       01  WS-B                      COMP-2.
       01  WS-HAVE-HDR               PIC X     VALUE 'N'.
       01  WS-MODEL-T.
           05  WS-MODEL OCCURS 27.
               10  WS-MEAN           COMP-2.
               10  WS-STD            COMP-2.
               10  WS-W              COMP-2.
       01  WS-NREASON                PIC S9(4) COMP VALUE 0.
       01  WS-REASONS-T.
           05  WS-REASON OCCURS 60.
               10  WS-RCODE          PIC X(3).
               10  WS-RTEXT          PIC X(30).
       01  WS-CONTRIB-T.
           05  WS-C                  COMP-2 OCCURS 27.
       01  WS-USED-T.
           05  WS-USED               PIC X OCCURS 27.
       01  WS-J                      PIC S9(4) COMP.
       01  WS-K                      PIC S9(4) COMP.
       01  WS-BEST                   PIC S9(4) COMP.
       01  WS-BESTC                  COMP-2.
       01  WS-Z                      COMP-2.
       01  WS-V                      COMP-2.
       01  WS-P                      COMP-2.
       01  WS-CODE                   PIC X(3).
       01  WS-NN                     PIC 99.
       01  WS-COUNTS.
           05  WS-N-READ             PIC 9(9)  VALUE 0.
           05  WS-N-HIGH             PIC 9(9)  VALUE 0.
           05  WS-N-MEDIUM           PIC 9(9)  VALUE 0.
           05  WS-N-LOW              PIC 9(9)  VALUE 0.
       01  WS-AUC-SHOW               PIC 9.9999.
       01  WS-ROWS-SHOW              PIC Z(8)9.

       PROCEDURE DIVISION.
       0000-MAIN.
           PERFORM 8800-READ-CONFIG
           PERFORM 1000-LOAD-MODEL
           PERFORM 1100-LOAD-REASONS
           OPEN INPUT FEAT-IN
           IF WS-FS NOT = '00'
               DISPLAY 'EWSSCORE OPEN ERROR FEATIN FS ' WS-FS
               MOVE 16 TO RETURN-CODE
               STOP RUN
           END-IF
           OPEN OUTPUT SCORE-OUT
           IF WS-FS NOT = '00'
               DISPLAY 'EWSSCORE OPEN ERROR SCOREOUT FS ' WS-FS
               MOVE 16 TO RETURN-CODE
               STOP RUN
           END-IF
           MOVE 'N' TO WS-EOF
           PERFORM UNTIL WS-EOF = 'Y'
               READ FEAT-IN
                   AT END MOVE 'Y' TO WS-EOF
                   NOT AT END PERFORM 2000-SCORE
               END-READ
           END-PERFORM
           CLOSE FEAT-IN SCORE-OUT
           DISPLAY 'EWSSCORE SCORED       ' WS-N-READ
           DISPLAY 'EWSSCORE HIGH         ' WS-N-HIGH
           DISPLAY 'EWSSCORE MEDIUM       ' WS-N-MEDIUM
           DISPLAY 'EWSSCORE LOW          ' WS-N-LOW
           MOVE 0 TO RETURN-CODE
           GOBACK.

       1000-LOAD-MODEL.
           OPEN INPUT MODEL-IN
           IF WS-FS NOT = '00'
               DISPLAY 'EWSSCORE NO MODEL (FS ' WS-FS ') - RUN EWSTRAIN'
               MOVE 12 TO RETURN-CODE
               STOP RUN
           END-IF
           MOVE 'N' TO WS-EOF
           PERFORM UNTIL WS-EOF = 'Y'
               READ MODEL-IN
                   AT END MOVE 'Y' TO WS-EOF
                   NOT AT END
                       EVALUATE TRUE
                           WHEN MD-HEADER
                               MOVE 'Y' TO WS-HAVE-HDR
                               MOVE MD-COEF TO WS-B
                               COMPUTE WS-AUC-SHOW = MD-STD
                               MOVE MD-MEAN TO WS-ROWS-SHOW
                               DISPLAY 'EWSSCORE MODEL ' MD-NAME
                                       ' ROWS ' WS-ROWS-SHOW
                                       ' TEST AUC ' WS-AUC-SHOW
                           WHEN MD-FEATURE
                            AND MD-INDEX >= 1 AND MD-INDEX <= 27
                               MOVE MD-MEAN TO WS-MEAN(MD-INDEX)
                               MOVE MD-STD  TO WS-STD(MD-INDEX)
                               MOVE MD-COEF TO WS-W(MD-INDEX)
                               IF WS-STD(MD-INDEX) <= 0
                                   MOVE 1 TO WS-STD(MD-INDEX)
                               END-IF
                       END-EVALUATE
               END-READ
           END-PERFORM
           CLOSE MODEL-IN
           IF WS-HAVE-HDR NOT = 'Y'
               DISPLAY 'EWSSCORE PARMLIB(MODEL) HAS NO HDR RECORD -'
                       ' RUN EWSTRAIN'
               MOVE 12 TO RETURN-CODE
               STOP RUN
           END-IF.

       1100-LOAD-REASONS.
           OPEN INPUT REAS-IN
           IF WS-FS NOT = '00'
               DISPLAY 'EWSSCORE NO REASONS MEMBER - CODES ONLY'
               EXIT PARAGRAPH
           END-IF
           MOVE 'N' TO WS-EOF
           PERFORM UNTIL WS-EOF = 'Y'
               READ REAS-IN
                   AT END MOVE 'Y' TO WS-EOF
                   NOT AT END
                       IF REAS-LINE(1:1) NOT = '*'
                       AND REAS-LINE NOT = SPACES
                       AND WS-NREASON < 60
                           ADD 1 TO WS-NREASON
                           MOVE REAS-LINE(1:3)  TO WS-RCODE(WS-NREASON)
                           MOVE REAS-LINE(5:30) TO WS-RTEXT(WS-NREASON)
                       END-IF
               END-READ
           END-PERFORM
           CLOSE REAS-IN.

       2000-SCORE.
           ADD 1 TO WS-N-READ
           PERFORM 8500-FEATURE-VECTOR
           MOVE WS-B TO WS-V
           PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-NFEAT
               COMPUTE WS-Z = (WS-FV(WS-J) - WS-MEAN(WS-J))
                            / WS-STD(WS-J)
               IF WS-Z > 5  MOVE 5  TO WS-Z END-IF
               IF WS-Z < -5 MOVE -5 TO WS-Z END-IF
               COMPUTE WS-C(WS-J) = WS-W(WS-J) * WS-Z
               COMPUTE WS-V = WS-V + WS-C(WS-J)
               MOVE 'N' TO WS-USED(WS-J)
           END-PERFORM
           IF WS-V > 30  MOVE 30  TO WS-V END-IF
           IF WS-V < -30 MOVE -30 TO WS-V END-IF
           COMPUTE WS-P = 1 / (1 + FUNCTION EXP(0 - WS-V))
           IF WS-P > 0.9999 MOVE 0.9999 TO WS-P END-IF
           MOVE SPACES TO SCORE-REC
           MOVE FT-CUST-ID TO SC-CUST-ID
           MOVE FT-ASOF TO SC-ASOF
           COMPUTE SC-PROB ROUNDED = WS-P
           EVALUATE TRUE
               WHEN SC-PROB >= CF-HIGHPROB
                   MOVE 'HIGH  ' TO SC-TIER  MOVE 'INTV' TO SC-ACTION
                   ADD 1 TO WS-N-HIGH
               WHEN SC-PROB >= CF-MEDPROB
                   MOVE 'MEDIUM' TO SC-TIER  MOVE 'REVW' TO SC-ACTION
                   ADD 1 TO WS-N-MEDIUM
               WHEN OTHER
                   MOVE 'LOW   ' TO SC-TIER  MOVE 'MON ' TO SC-ACTION
                   ADD 1 TO WS-N-LOW
           END-EVALUATE
           MOVE FT-TOTAL-EMI TO WS-DE
           COMPUTE SC-TOTAL-EMI = WS-DE
      *    TOP 3 POSITIVE CONTRIBUTIONS
           PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > 3
               MOVE 0 TO WS-BEST
               MOVE 0 TO WS-BESTC
               PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-NFEAT
                   IF WS-USED(WS-J) = 'N' AND WS-C(WS-J) > WS-BESTC
                       MOVE WS-J TO WS-BEST
                       MOVE WS-C(WS-J) TO WS-BESTC
                   END-IF
               END-PERFORM
               IF WS-BEST > 0
                   MOVE 'Y' TO WS-USED(WS-BEST)
                   MOVE WS-BEST TO WS-NN
                   IF WS-FV(WS-BEST) >= WS-MEAN(WS-BEST)
                       STRING 'H' WS-NN DELIMITED BY SIZE INTO WS-CODE
                   ELSE
                       STRING 'L' WS-NN DELIMITED BY SIZE INTO WS-CODE
                   END-IF
                   MOVE WS-CODE TO SC-REASONS((WS-K - 1) * 3 + 1:3)
                   IF WS-K = 1
                       PERFORM 2100-REASON-TEXT
                   END-IF
               END-IF
           END-PERFORM
           IF SC-TOP-FACTOR = SPACES
               MOVE 'NO RISK FACTOR ABOVE AVERAGE' TO SC-TOP-FACTOR
           END-IF
           WRITE SCORE-REC
           IF WS-FS NOT = '00'
               DISPLAY 'EWSSCORE WRITE ERROR SCOREOUT FS ' WS-FS
               MOVE 16 TO RETURN-CODE
               STOP RUN
           END-IF.

       2100-REASON-TEXT.
           MOVE WS-CODE TO SC-TOP-FACTOR
           PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-NREASON
               IF WS-RCODE(WS-J) = WS-CODE
                   MOVE WS-RTEXT(WS-J) TO SC-TOP-FACTOR
               END-IF
           END-PERFORM.

           COPY FEATLOAD.
           COPY CFGREAD.
