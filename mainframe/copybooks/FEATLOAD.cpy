      *----------------------------------------------------------------*
      * FEATLOAD - PROCEDURE: FEAT-REC (FEATREC) -> WS-FV (FEATVEC)    *
      *            THE EDITED NUMBERS ARE DE-EDITED BY A MOVE TO WS-DE *
      *----------------------------------------------------------------*
       8500-FEATURE-VECTOR.
           MOVE FT-AGE             TO WS-DE
           MOVE WS-DE TO WS-FV(1)
           MOVE FT-INCOME          TO WS-DE
           MOVE WS-DE TO WS-FV(2)
           MOVE FT-CREDIT-SCORE    TO WS-DE
           MOVE WS-DE TO WS-FV(3)
           MOVE FT-ACTIVE-LOANS    TO WS-DE
           MOVE WS-DE TO WS-FV(4)
           MOVE FT-TOTAL-EMI       TO WS-DE
           MOVE WS-DE TO WS-FV(5)
           MOVE FT-EMI-TO-INCOME   TO WS-DE
           MOVE WS-DE TO WS-FV(6)
           MOVE FT-TENURE-REM      TO WS-DE
           MOVE WS-DE TO WS-FV(7)
           MOVE FT-INST-DUE-12M    TO WS-DE
           MOVE WS-DE TO WS-FV(8)
           MOVE FT-LATE-3M         TO WS-DE
           MOVE WS-DE TO WS-FV(9)
           MOVE FT-LATE-12M        TO WS-DE
           MOVE WS-DE TO WS-FV(10)
           MOVE FT-MISSED-12M      TO WS-DE
           MOVE WS-DE TO WS-FV(11)
           MOVE FT-PARTIAL-12M     TO WS-DE
           MOVE WS-DE TO WS-FV(12)
           MOVE FT-EMI-BOUNCE-6M   TO WS-DE
           MOVE WS-DE TO WS-FV(13)
           MOVE FT-TXN-BOUNCE-6M   TO WS-DE
           MOVE WS-DE TO WS-FV(14)
           MOVE FT-MAX-DPD-12M     TO WS-DE
           MOVE WS-DE TO WS-FV(15)
           MOVE FT-AVG-DPD-6M      TO WS-DE
           MOVE WS-DE TO WS-FV(16)
           MOVE FT-DPD-TREND       TO WS-DE
           MOVE WS-DE TO WS-FV(17)
           MOVE FT-AVG-BAL-3M      TO WS-DE
           MOVE WS-DE TO WS-FV(18)
           MOVE FT-MIN-BAL-3M      TO WS-DE
           MOVE WS-DE TO WS-FV(19)
           MOVE FT-BAL-TREND-PCT   TO WS-DE
           MOVE WS-DE TO WS-FV(20)
           MOVE FT-SAVINGS-TO-EMI  TO WS-DE
           MOVE WS-DE TO WS-FV(21)
           MOVE FT-SALARY-MISS-6M  TO WS-DE
           MOVE WS-DE TO WS-FV(22)
           MOVE FT-DEBIT-CREDIT-3M TO WS-DE
           MOVE WS-DE TO WS-FV(23)
           MOVE FT-SPEND-TREND-PCT TO WS-DE
           MOVE WS-DE TO WS-FV(24)
           MOVE FT-CC-UTIL-3M      TO WS-DE
           MOVE WS-DE TO WS-FV(25)
           MOVE 0 TO WS-FV(26) WS-FV(27)
           IF FT-EMP-TYPE = 'E'
               MOVE 1 TO WS-FV(26)
           END-IF
           IF FT-EMP-TYPE = 'B'
               MOVE 1 TO WS-FV(27)
           END-IF.
