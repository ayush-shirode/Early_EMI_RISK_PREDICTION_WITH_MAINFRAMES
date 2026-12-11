      *----------------------------------------------------------------*
      * SIMREC   - SIMULATOR STATE PER CUSTOMER      DSN: EWS.SIMSTATE *
      *            RECFM=FB  LRECL=160  KEY=SM-CUST-ID (SORTED)        *
      *  WRITTEN BY EWSGEN, READ AND REWRITTEN BY EWSTICK EVERY DAY.   *
      *  SM-PERSONA  S=STABLE SALARIED  V=VOLATILE SELF-EMPLOYED       *
      *              L=SALARY LOSS  O=OVERSPENDING  D=BOTH (DRIFTING)  *
      *  SM-STRESS-* COMING STRESS EPISODE: SIMULATED DAY IT STARTS    *
      *              (0 = NONE), LENGTH IN DAYS, KIND I=INCOME         *
      *              E=EXPENSE B=BOTH. SPENDING DRIFTS UP 90 DAYS      *
      *              BEFORE IT - THE EARLY WARNING SIGNAL.             *
      *  SM-MTD-*    MONTH-TO-DATE TOTALS, TURNED INTO ONE TXNSUMM     *
      *              RECORD ON THE LAST DAY OF THE MONTH               *
      *  SM-SCN-*    SCENARIO HIT: Y=HIT N=NOT HIT BLANK=NOT DRAWN     *
      *  SM-LOAN-MISS  MISSED EMIS IN A ROW FOR LOAN SEQUENCE 1-3      *
      *----------------------------------------------------------------*
       01  SIM-REC.
           05  SM-CUST-ID            PIC X(8).
           05  SM-PERSONA            PIC X.
               88  SM-STABLE         VALUE 'S'.
               88  SM-VOLATILE       VALUE 'V'.
               88  SM-SALARY-LOSS    VALUE 'L'.
               88  SM-OVERSPENDING   VALUE 'O'.
               88  SM-DRIFTING       VALUE 'D'.
           05  SM-EMP-TYPE           PIC X.
           05  SM-CITY               PIC X(20).
           05  SM-FRAGILITY          PIC 9V999.
           05  SM-INCOME             PIC 9(7)V99.
           05  SM-PAYDAY             PIC 99.
           05  SM-SPEND-RATE         PIC 9V999.
           05  SM-CC-BASE            PIC 9(3)V99.
           05  SM-STRESS-DAY         PIC 9(5).
           05  SM-STRESS-LEN         PIC 9(3).
           05  SM-STRESS-KIND        PIC X.
           05  SM-BALANCE            PIC 9(9)V99.
           05  SM-MTD-YYYYMM         PIC 9(6).
           05  SM-MTD-CREDITS        PIC 9(9)V99.
           05  SM-MTD-DEBITS         PIC 9(9)V99.
           05  SM-MTD-SALARY         PIC 9(9)V99.
           05  SM-MTD-MIN-BAL        PIC 9(9)V99.
           05  SM-MTD-SUM-BAL        PIC 9(11)V99.
           05  SM-MTD-DAYS           PIC 99.
           05  SM-MTD-BOUNCES        PIC 99.
           05  SM-SAL-PAID           PIC X.
           05  SM-SAL-DUE-DAY        PIC 99.
           05  SM-SCN-FLAGS.
               10  SM-SCN-JOBLOSS    PIC X.
               10  SM-SCN-SALDELAY   PIC X.
               10  SM-SCN-RATEHIKE   PIC X.
               10  SM-SCN-SPENDUP    PIC X.
           05  SM-LOAN-MISS          PIC 9 OCCURS 3.
           05  FILLER                PIC X(9).
