      *----------------------------------------------------------------*
      * CLOCKREC - SIMULATION CLOCK (ONE RECORD)     DSN: EWS.SIMCLOCK *
      *            RECFM=FB  LRECL=80                                  *
      *  CK-DATE   SIMULATED BUSINESS DATE OF THE LAST DAY RUN         *
      *  CK-DAY    DAYS SIMULATED SINCE CK-START (0 AFTER EWSGEN)      *
      *  CK-SEED   BASE SEED; THE SEED OF DAY N IS CK-SEED + N         *
      *----------------------------------------------------------------*
       01  CLOCK-REC.
           05  CK-DATE               PIC 9(8).
           05  CK-DAY                PIC 9(5).
           05  CK-SEED               PIC 9(9).
           05  CK-START              PIC 9(8).
           05  CK-CUSTOMERS          PIC 9(7).
           05  CK-LAST-JOB           PIC X(8).
           05  CK-LAST-RC            PIC 9(4).
           05  FILLER                PIC X(31).
