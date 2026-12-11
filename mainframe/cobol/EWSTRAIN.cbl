       IDENTIFICATION DIVISION.
       PROGRAM-ID. EWSTRAIN.
      *================================================================*
      * EWSTRAIN - TRAIN THE EARLY WARNING MODEL ON Z/OS:              *
      *            LOGISTIC REGRESSION BY BATCH GRADIENT DESCENT       *
      *                                                                *
      *   PARM='ITERATIONS,LEARNING-RATE,L2'  DEFAULT '400,0.5,0.001'  *
      *                                                                *
      *   FEATIN   FEATURE RECORDS FROM EWSMATCH MODE TRAIN (FEATREC,  *
      *            FB 200), ONE OR MORE AS-OF DATES, OLDEST FIRST.     *
      *            FT-LABEL = 1 WHEN THE CUSTOMER MISSED, BOUNCED OR   *
      *            WAS 30+ DAYS LATE IN THE 90 DAYS AFTER THE AS-OF.   *
      *   CFGIN    PARMLIB(ALERTCFG)  HIGHPROB / MEDPROB FOR THE REPORT*
      *   MODELOUT PARMLIB(MODEL)     MODELREC, READ BY EWSSCORE       *
      *                                                                *
      *   1  LOAD UP TO 20000 ROWS OF 27 INPUTS (COPY FEATLOAD)        *
      *   2  TIME SPLIT: THE LATEST AS-OF IS THE TEST SET, THE EARLIER *
      *      ONES THE TRAINING SET (ONE AS-OF ONLY: LAST 20% = TEST)   *
      *   3  STANDARDISE: Z = (X - MEAN) / STD, CUT TO -5..+5 SO A FEW *
      *      HUGE BALANCES CANNOT DOMINATE                             *
      *   4  GRADIENT DESCENT WITH CLASS WEIGHTS (BOTH CLASSES COUNT   *
      *      HALF), SO A RARE EVENT IS NOT IGNORED. THE PROBABILITY IS *
      *      THEREFORE A BALANCED RISK SCORE, NOT A RAW FREQUENCY.     *
      *   5  TEST AUC, PRECISION AND RECALL AT HIGHPROB AND MEDPROB    *
      *   6  REFIT ON ALL ROWS AND WRITE THE MODEL                     *
      *                                                                *
      *   RETURN CODE  0 OK   4 WEAK MODEL (AUC < 0.70)                *
      *                12 TOO FEW ROWS OR ONE CLASS ONLY  16 FILE ERROR*
      *================================================================*
       ENVIRONMENT DIVISION.
       INPUT-OUTPUT SECTION.
       FILE-CONTROL.
           SELECT FEAT-IN   ASSIGN TO FEATIN   FILE STATUS IS WS-FS.
           SELECT MODEL-OUT ASSIGN TO MODELOUT FILE STATUS IS WS-FS.
           SELECT CFG-IN    ASSIGN TO CFGIN    FILE STATUS IS WS-FS-CFG.

       DATA DIVISION.
       FILE SECTION.
       FD  FEAT-IN   RECORDING MODE F.
           COPY FEATREC.
       FD  MODEL-OUT RECORDING MODE F.
           COPY MODELREC.
       FD  CFG-IN    RECORDING MODE F.
       01  CFG-LINE                  PIC X(80).

       WORKING-STORAGE SECTION.
           COPY CFGWS.
           COPY FEATVEC.
       01  WS-FS                     PIC XX.
       01  WS-EOF                    PIC X     VALUE 'N'.
           88  END-OF-FEATURES                 VALUE 'Y'.

      *    PARM
       01  WS-P-ITER                 PIC X(10).
       01  WS-P-LR                   PIC X(10).
       01  WS-P-L2                   PIC X(10).
       01  WS-ITERS                  PIC 9(5)  VALUE 400.
       01  WS-LR                     COMP-2.
       01  WS-L2                     COMP-2.

      *    DATA
       01  WS-MAXROWS                PIC S9(9) COMP VALUE 20000.
       01  WS-N                      PIC S9(9) COMP VALUE 0.
       01  WS-SKIPPED                PIC S9(9) COMP VALUE 0.
       01  WS-ROWS.
           05  WS-ROW OCCURS 20000.
               10  WS-X              COMP-2 OCCURS 27.
               10  WS-Y              COMP-2.
               10  WS-ASOF           PIC 9(8).
               10  WS-ISTEST         PIC X.
       01  WS-MAX-ASOF               PIC 9(8)  VALUE 0.
       01  WS-NASOF                  PIC S9(4) COMP VALUE 0.
       01  WS-LAST-ASOF              PIC 9(8)  VALUE 0.

      *    MODEL
       01  WS-MEAN-T.
           05  WS-MEAN               COMP-2 OCCURS 27.
       01  WS-STD-T.
           05  WS-STD                COMP-2 OCCURS 27.
       01  WS-W-T.
           05  WS-W                  COMP-2 OCCURS 27.
       01  WS-G-T.
           05  WS-G                  COMP-2 OCCURS 27.
       01  WS-B                      COMP-2.
       01  WS-GB                     COMP-2.

      *    WORK
       01  WS-I                      PIC S9(9) COMP.
       01  WS-J                      PIC S9(4) COMP.
       01  WS-K                      PIC S9(9) COMP.
       01  WS-IT                     PIC S9(9) COMP.
       01  WS-MODE                   PIC X.
           88  FIT-TRAIN-ONLY                  VALUE 'T'.
           88  FIT-ALL                         VALUE 'A'.
       01  WS-USE                    PIC X.
       01  WS-Z                      COMP-2.
       01  WS-P                      COMP-2.
       01  WS-E                      COMP-2.
       01  WS-SUMW                   COMP-2.
       01  WS-NPOS                   COMP-2.
       01  WS-NNEG                   COMP-2.
       01  WS-CWPOS                  COMP-2.
       01  WS-CWNEG                  COMP-2.
       01  WS-CW                     COMP-2.
       01  WS-LOSS                   COMP-2.
       01  WS-V                      COMP-2.
       01  WS-CNT                    COMP-2.
       01  WS-EPS                    COMP-2.

      *    EVALUATION
       01  WS-NTEST                  PIC S9(9) COMP.
       01  WS-PRED-T.
           05  WS-PRED               COMP-2 OCCURS 20000.
       01  WS-TP                     PIC S9(9) COMP.
       01  WS-FP                     PIC S9(9) COMP.
       01  WS-FN                     PIC S9(9) COMP.
       01  WS-TPOS                   PIC S9(9) COMP.
       01  WS-TNEG                   PIC S9(9) COMP.
       01  WS-PAIRS                  COMP-2.
       01  WS-WINS                   COMP-2.
       01  WS-AUC                    COMP-2     VALUE 0.
       01  WS-THRESH                 COMP-2.
       01  WS-PREC                   COMP-2.
       01  WS-REC                    COMP-2.
       01  WS-SHOW                   PIC -9.9999.
       01  WS-SHOW2                  PIC -9.9999.
       01  WS-SHOWN                  PIC Z(8)9.
       01  WS-SHOWC                  PIC -ZZ9.999999.

       LINKAGE SECTION.
       01  PARM-AREA.
           05  PARM-LEN              PIC S9(4) COMP.
           05  PARM-DATA             PIC X(40).

       PROCEDURE DIVISION USING PARM-AREA.
       0000-MAIN.
           PERFORM 1000-INIT
           PERFORM 2000-LOAD
           PERFORM 3000-SPLIT
      *    PASS 1: FIT ON THE TRAINING SET, MEASURE ON THE TEST SET
           SET FIT-TRAIN-ONLY TO TRUE
           PERFORM 4000-FIT
           PERFORM 5000-EVALUATE
      *    PASS 2: REFIT ON EVERYTHING FOR THE MODEL THAT IS USED
           SET FIT-ALL TO TRUE
           PERFORM 4000-FIT
           PERFORM 6000-WRITE-MODEL
           IF WS-AUC < 0.70
               DISPLAY 'EWSTRAIN WARNING: TEST AUC BELOW 0.70'
               MOVE 4 TO RETURN-CODE
           ELSE
               MOVE 0 TO RETURN-CODE
           END-IF
           GOBACK.

       1000-INIT.
           COMPUTE WS-EPS = 0.000000000001
           COMPUTE WS-LR = 0.5
           COMPUTE WS-L2 = 0.001
           IF PARM-LEN > 0
               MOVE SPACES TO WS-P-ITER WS-P-LR WS-P-L2
               UNSTRING PARM-DATA(1:PARM-LEN) DELIMITED BY ','
                   INTO WS-P-ITER WS-P-LR WS-P-L2
               END-UNSTRING
               IF FUNCTION TEST-NUMVAL(WS-P-ITER) = 0
                   COMPUTE WS-ITERS = FUNCTION NUMVAL(WS-P-ITER)
               END-IF
               IF FUNCTION TEST-NUMVAL(WS-P-LR) = 0
                   COMPUTE WS-LR = FUNCTION NUMVAL(WS-P-LR)
               END-IF
               IF FUNCTION TEST-NUMVAL(WS-P-L2) = 0
                   COMPUTE WS-L2 = FUNCTION NUMVAL(WS-P-L2)
               END-IF
           END-IF
           IF WS-ITERS < 10 MOVE 10 TO WS-ITERS END-IF
           PERFORM 8800-READ-CONFIG
           MOVE WS-ITERS TO WS-SHOWN
           MOVE WS-LR TO WS-SHOW
           MOVE WS-L2 TO WS-SHOW2
           DISPLAY 'EWSTRAIN ITERATIONS ' WS-SHOWN
                   '  LEARNING RATE ' WS-SHOW '  L2 ' WS-SHOW2.

       2000-LOAD.
           OPEN INPUT FEAT-IN
           IF WS-FS NOT = '00'
               DISPLAY 'EWSTRAIN OPEN ERROR FEATIN FS ' WS-FS
               MOVE 16 TO RETURN-CODE
               STOP RUN
           END-IF
           PERFORM UNTIL END-OF-FEATURES
               READ FEAT-IN
                   AT END SET END-OF-FEATURES TO TRUE
                   NOT AT END PERFORM 2100-ROW
               END-READ
           END-PERFORM
           CLOSE FEAT-IN
           MOVE WS-N TO WS-SHOWN
           DISPLAY 'EWSTRAIN ROWS LOADED ' WS-SHOWN
           IF WS-SKIPPED > 0
               MOVE WS-SKIPPED TO WS-SHOWN
               DISPLAY 'EWSTRAIN ROWS SKIPPED ' WS-SHOWN
                       ' (NO LABEL OR TABLE FULL)'
           END-IF
           IF WS-N < 50
               DISPLAY 'EWSTRAIN TOO FEW ROWS - RUN EWSMATCH IN TRAIN'
                       ' MODE FIRST'
               MOVE 12 TO RETURN-CODE
               STOP RUN
           END-IF.

       2100-ROW.
           IF (FT-LABEL NOT = '0' AND FT-LABEL NOT = '1')
           OR WS-N >= WS-MAXROWS
               ADD 1 TO WS-SKIPPED
               EXIT PARAGRAPH
           END-IF
           ADD 1 TO WS-N
           PERFORM 8500-FEATURE-VECTOR
           PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-NFEAT
               MOVE WS-FV(WS-J) TO WS-X(WS-N, WS-J)
           END-PERFORM
           IF FT-LABEL = '1'
               MOVE 1 TO WS-Y(WS-N)
           ELSE
               MOVE 0 TO WS-Y(WS-N)
           END-IF
           MOVE FT-ASOF TO WS-ASOF(WS-N)
           IF FT-ASOF NOT = WS-LAST-ASOF
               ADD 1 TO WS-NASOF
               MOVE FT-ASOF TO WS-LAST-ASOF
           END-IF
           IF FT-ASOF > WS-MAX-ASOF
               MOVE FT-ASOF TO WS-MAX-ASOF
           END-IF.

      *    LATEST AS-OF = TEST; WITH ONE AS-OF THE LAST 20% OF ROWS
       3000-SPLIT.
           MOVE 0 TO WS-NTEST
           COMPUTE WS-K = WS-N * 0.8
           PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-N
               MOVE 'N' TO WS-ISTEST(WS-I)
               IF (WS-NASOF > 1 AND WS-ASOF(WS-I) = WS-MAX-ASOF)
               OR (WS-NASOF <= 1 AND WS-I > WS-K)
                   MOVE 'Y' TO WS-ISTEST(WS-I)
                   ADD 1 TO WS-NTEST
               END-IF
           END-PERFORM
           MOVE WS-NASOF TO WS-SHOWN
           DISPLAY 'EWSTRAIN AS-OF DATES ' WS-SHOWN
                   '  TEST AS-OF ' WS-MAX-ASOF
           MOVE WS-NTEST TO WS-SHOWN
           DISPLAY 'EWSTRAIN TEST ROWS   ' WS-SHOWN.

      *----------------------------------------------------------------*
      * STANDARDISE AND RUN GRADIENT DESCENT ON THE ROWS IN USE        *
      *----------------------------------------------------------------*
       4000-FIT.
           PERFORM 4100-SCALING
           MOVE 0 TO WS-B
           PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-NFEAT
               MOVE 0 TO WS-W(WS-J)
           END-PERFORM
           PERFORM VARYING WS-IT FROM 1 BY 1 UNTIL WS-IT > WS-ITERS
               PERFORM 4200-GRADIENT-STEP
               IF FUNCTION MOD(WS-IT, 100) = 0 OR WS-IT = 1
                   MOVE WS-LOSS TO WS-SHOW
                   MOVE WS-IT TO WS-SHOWN
                   DISPLAY 'EWSTRAIN ' WS-MODE ' ITERATION ' WS-SHOWN
                           '  WEIGHTED LOG-LOSS ' WS-SHOW
               END-IF
           END-PERFORM.

      *    MEAN / STD OF THE ROWS IN USE; CLASS WEIGHTS
       4100-SCALING.
           MOVE 0 TO WS-CNT WS-NPOS
           PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-NFEAT
               MOVE 0 TO WS-MEAN(WS-J) WS-STD(WS-J)
           END-PERFORM
           PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-N
               PERFORM 9000-IN-USE
               IF WS-USE = 'Y'
                   ADD 1 TO WS-CNT
                   ADD WS-Y(WS-I) TO WS-NPOS
                   PERFORM VARYING WS-J FROM 1 BY 1
                           UNTIL WS-J > WS-NFEAT
                       ADD WS-X(WS-I, WS-J) TO WS-MEAN(WS-J)
                   END-PERFORM
               END-IF
           END-PERFORM
           COMPUTE WS-NNEG = WS-CNT - WS-NPOS
           IF WS-NPOS = 0 OR WS-NNEG = 0
               DISPLAY 'EWSTRAIN ONLY ONE CLASS IN THE TRAINING ROWS -'
                       ' USE MORE CUSTOMERS OR AN EARLIER AS-OF'
               MOVE 12 TO RETURN-CODE
               STOP RUN
           END-IF
           PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-NFEAT
               COMPUTE WS-MEAN(WS-J) = WS-MEAN(WS-J) / WS-CNT
           END-PERFORM
           PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-N
               PERFORM 9000-IN-USE
               IF WS-USE = 'Y'
                   PERFORM VARYING WS-J FROM 1 BY 1
                           UNTIL WS-J > WS-NFEAT
                       COMPUTE WS-STD(WS-J) = WS-STD(WS-J)
                             + (WS-X(WS-I, WS-J) - WS-MEAN(WS-J)) ** 2
                   END-PERFORM
               END-IF
           END-PERFORM
           PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-NFEAT
               COMPUTE WS-STD(WS-J) =
                       FUNCTION SQRT(WS-STD(WS-J) / WS-CNT)
               IF WS-STD(WS-J) < 0.000001
                   MOVE 1 TO WS-STD(WS-J)
               END-IF
           END-PERFORM
           COMPUTE WS-CWPOS = WS-CNT / (2 * WS-NPOS)
           COMPUTE WS-CWNEG = WS-CNT / (2 * WS-NNEG)
           MOVE WS-CNT TO WS-SHOWN
           DISPLAY 'EWSTRAIN ' WS-MODE ' ROWS ' WS-SHOWN
           COMPUTE WS-V = WS-NPOS / WS-CNT
           MOVE WS-V TO WS-SHOW
           DISPLAY 'EWSTRAIN ' WS-MODE ' SHARE OF STRESS LABELS '
                   WS-SHOW.

       4200-GRADIENT-STEP.
           MOVE 0 TO WS-GB WS-SUMW WS-LOSS
           PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-NFEAT
               MOVE 0 TO WS-G(WS-J)
           END-PERFORM
           PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-N
               PERFORM 9000-IN-USE
               IF WS-USE = 'Y'
                   PERFORM 9100-PREDICT
                   IF WS-Y(WS-I) = 1
                       MOVE WS-CWPOS TO WS-CW
                       COMPUTE WS-LOSS = WS-LOSS
                             - WS-CW * FUNCTION LOG(WS-P + WS-EPS)
                   ELSE
                       MOVE WS-CWNEG TO WS-CW
                       COMPUTE WS-LOSS = WS-LOSS
                             - WS-CW * FUNCTION LOG(1 - WS-P + WS-EPS)
                   END-IF
                   COMPUTE WS-E = WS-CW * (WS-P - WS-Y(WS-I))
                   ADD WS-CW TO WS-SUMW
                   ADD WS-E TO WS-GB
                   PERFORM VARYING WS-J FROM 1 BY 1
                           UNTIL WS-J > WS-NFEAT
                       PERFORM 9200-SCALED
                       COMPUTE WS-G(WS-J) = WS-G(WS-J) + WS-E * WS-Z
                   END-PERFORM
               END-IF
           END-PERFORM
           COMPUTE WS-LOSS = WS-LOSS / WS-SUMW
           COMPUTE WS-B = WS-B - WS-LR * WS-GB / WS-SUMW
           PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-NFEAT
               COMPUTE WS-W(WS-J) = WS-W(WS-J) - WS-LR
                     * (WS-G(WS-J) / WS-SUMW + WS-L2 * WS-W(WS-J))
           END-PERFORM.

      *----------------------------------------------------------------*
      * TEST SET: AUC (SHARE OF STRESS/NO-STRESS PAIRS RANKED RIGHT)   *
      * AND PRECISION / RECALL AT THE TWO TIER THRESHOLDS              *
      *----------------------------------------------------------------*
       5000-EVALUATE.
           MOVE 0 TO WS-TPOS WS-TNEG
           PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-N
               IF WS-ISTEST(WS-I) = 'Y'
                   PERFORM 9100-PREDICT
                   MOVE WS-P TO WS-PRED(WS-I)
                   IF WS-Y(WS-I) = 1
                       ADD 1 TO WS-TPOS
                   ELSE
                       ADD 1 TO WS-TNEG
                   END-IF
               END-IF
           END-PERFORM
           IF WS-TPOS = 0 OR WS-TNEG = 0
               DISPLAY 'EWSTRAIN TEST SET HAS ONE CLASS ONLY - NO AUC'
               MOVE 0 TO WS-AUC
               EXIT PARAGRAPH
           END-IF
           MOVE 0 TO WS-WINS WS-PAIRS
           PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-N
               IF WS-ISTEST(WS-I) = 'Y' AND WS-Y(WS-I) = 1
                   PERFORM VARYING WS-K FROM 1 BY 1 UNTIL WS-K > WS-N
                       IF WS-ISTEST(WS-K) = 'Y' AND WS-Y(WS-K) = 0
                           ADD 1 TO WS-PAIRS
                           EVALUATE TRUE
                               WHEN WS-PRED(WS-I) > WS-PRED(WS-K)
                                   ADD 1 TO WS-WINS
                               WHEN WS-PRED(WS-I) = WS-PRED(WS-K)
                                   ADD 0.5 TO WS-WINS
                           END-EVALUATE
                       END-IF
                   END-PERFORM
               END-IF
           END-PERFORM
           COMPUTE WS-AUC = WS-WINS / WS-PAIRS
           MOVE WS-AUC TO WS-SHOW
           DISPLAY 'EWSTRAIN TEST AUC          ' WS-SHOW
           MOVE WS-TPOS TO WS-SHOWN
           DISPLAY 'EWSTRAIN TEST STRESS CASES ' WS-SHOWN
           COMPUTE WS-THRESH = CF-HIGHPROB
           PERFORM 5100-AT-THRESHOLD
           COMPUTE WS-THRESH = CF-MEDPROB
           PERFORM 5100-AT-THRESHOLD.

       5100-AT-THRESHOLD.
           MOVE 0 TO WS-TP WS-FP WS-FN
           PERFORM VARYING WS-I FROM 1 BY 1 UNTIL WS-I > WS-N
               IF WS-ISTEST(WS-I) = 'Y'
                   EVALUATE TRUE
                       WHEN WS-PRED(WS-I) >= WS-THRESH
                        AND WS-Y(WS-I) = 1
                           ADD 1 TO WS-TP
                       WHEN WS-PRED(WS-I) >= WS-THRESH
                           ADD 1 TO WS-FP
                       WHEN WS-Y(WS-I) = 1
                           ADD 1 TO WS-FN
                   END-EVALUATE
               END-IF
           END-PERFORM
           MOVE 0 TO WS-PREC WS-REC
           IF WS-TP + WS-FP > 0
               COMPUTE WS-PREC = WS-TP / (WS-TP + WS-FP)
           END-IF
           IF WS-TP + WS-FN > 0
               COMPUTE WS-REC = WS-TP / (WS-TP + WS-FN)
           END-IF
           MOVE WS-THRESH TO WS-SHOW
           MOVE WS-PREC TO WS-SHOW2
           DISPLAY 'EWSTRAIN AT ' WS-SHOW ' PRECISION ' WS-SHOW2
           MOVE WS-REC TO WS-SHOW2
           DISPLAY 'EWSTRAIN AT ' WS-SHOW ' RECALL    ' WS-SHOW2
           COMPUTE WS-K = WS-TP + WS-FP
           MOVE WS-K TO WS-SHOWN
           DISPLAY 'EWSTRAIN AT ' WS-SHOW ' FLAGGED   ' WS-SHOWN.

      *----------------------------------------------------------------*
      * PARMLIB(MODEL): HEADER + ONE RECORD PER INPUT                  *
      *----------------------------------------------------------------*
       6000-WRITE-MODEL.
           OPEN OUTPUT MODEL-OUT
           IF WS-FS NOT = '00'
               DISPLAY 'EWSTRAIN OPEN ERROR MODELOUT FS ' WS-FS
               MOVE 16 TO RETURN-CODE
               STOP RUN
           END-IF
           MOVE SPACES TO MODEL-REC
           MOVE 'HDR ' TO MD-TYPE
           MOVE 'LOGREG-EWSTRAIN' TO MD-NAME
           MOVE 0 TO MD-INDEX
           MOVE WS-N TO MD-MEAN
           COMPUTE MD-STD ROUNDED = WS-AUC
           COMPUTE MD-COEF ROUNDED = WS-B
           WRITE MODEL-REC
           DISPLAY 'EWSTRAIN FEATURE         COEFFICIENT  (Z-SCORE)'
           PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-NFEAT
               MOVE SPACES TO MODEL-REC
               MOVE 'FEAT' TO MD-TYPE
               MOVE WS-FEATURE-NAME(WS-J) TO MD-NAME
               MOVE WS-J TO MD-INDEX
               COMPUTE MD-MEAN ROUNDED = WS-MEAN(WS-J)
               COMPUTE MD-STD  ROUNDED = WS-STD(WS-J)
               COMPUTE MD-COEF ROUNDED = WS-W(WS-J)
               WRITE MODEL-REC
               MOVE WS-W(WS-J) TO WS-SHOWC
               DISPLAY 'EWSTRAIN ' WS-FEATURE-NAME(WS-J) ' ' WS-SHOWC
           END-PERFORM
           MOVE WS-B TO WS-SHOWC
           DISPLAY 'EWSTRAIN INTERCEPT        ' WS-SHOWC
           CLOSE MODEL-OUT
           DISPLAY 'EWSTRAIN MODEL WRITTEN TO PARMLIB(MODEL)'.

      *----------------------------------------------------------------*
      * HELPERS                                                        *
      *----------------------------------------------------------------*
       9000-IN-USE.
           IF FIT-ALL OR WS-ISTEST(WS-I) = 'N'
               MOVE 'Y' TO WS-USE
           ELSE
               MOVE 'N' TO WS-USE
           END-IF.

      *    WS-P = SIGMOID(B + SUM W * Z) FOR ROW WS-I
       9100-PREDICT.
           MOVE WS-B TO WS-V
           PERFORM VARYING WS-J FROM 1 BY 1 UNTIL WS-J > WS-NFEAT
               PERFORM 9200-SCALED
               COMPUTE WS-V = WS-V + WS-W(WS-J) * WS-Z
           END-PERFORM
           IF WS-V > 30  MOVE 30  TO WS-V END-IF
           IF WS-V < -30 MOVE -30 TO WS-V END-IF
           COMPUTE WS-P = 1 / (1 + FUNCTION EXP(0 - WS-V)).

      *    WS-Z = STANDARDISED X(WS-I, WS-J), CUT TO -5..+5
       9200-SCALED.
           COMPUTE WS-Z = (WS-X(WS-I, WS-J) - WS-MEAN(WS-J))
                        / WS-STD(WS-J)
           IF WS-Z > 5  MOVE 5  TO WS-Z END-IF
           IF WS-Z < -5 MOVE -5 TO WS-Z END-IF.

           COPY FEATLOAD.
           COPY CFGREAD.
