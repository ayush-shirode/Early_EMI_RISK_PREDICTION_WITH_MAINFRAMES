      *----------------------------------------------------------------*
      * DAYTXN   - ONE SIMULATED ACCOUNT EVENT    DSN: EWS.DAYTXN(+1)  *
      *            RECFM=FB  LRECL=80   GDG, ONE GENERATION PER DAY    *
      *  DT-TYPE   SAL=SALARY CREDIT  CRD=OTHER CREDIT  DEB=DEBIT      *
      *            EMI=EMI DEBIT  BNC=EMI BOUNCED  MIS=EMI MISSED      *
      *  DT-STATUS FOR EMI EVENTS: SAME CODES AS RP-STATUS (REPAYREC)  *
      *----------------------------------------------------------------*
       01  DAY-TXN.
           05  DT-DATE               PIC 9(8).
           05  DT-CUST-ID            PIC X(8).
           05  DT-TYPE               PIC X(3).
               88  DT-SALARY         VALUE 'SAL'.
               88  DT-CREDIT         VALUE 'CRD'.
               88  DT-DEBIT          VALUE 'DEB'.
               88  DT-EMI            VALUE 'EMI'.
               88  DT-BOUNCE         VALUE 'BNC'.
               88  DT-MISSED         VALUE 'MIS'.
           05  DT-LOAN-ID            PIC X(10).
           05  DT-AMOUNT             PIC 9(7)V99.
           05  DT-BAL-AFTER          PIC 9(9)V99.
           05  DT-STATUS             PIC X.
           05  DT-DPD                PIC 9(3).
           05  DT-SCENARIO           PIC X(8).
           05  FILLER                PIC X(19).
