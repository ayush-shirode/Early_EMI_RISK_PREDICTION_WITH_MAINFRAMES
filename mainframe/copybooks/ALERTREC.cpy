      *----------------------------------------------------------------*
      * ALERTREC - LAST ALERT PER CUSTOMER AND TYPE                    *
      *            DSN: EWS.ALERTKS  VSAM KSDS KEY=AL-KEY (12)   200   *
      *            DSN: EWS.ALERTHST(+1)  GDG HISTORY  RECFM=FB  200   *
      *  AL-TYPE    ESC = RISK ESCALATION   DUE = EMI DUE REMINDER     *
      *             MISS = EMI MISSED (RELATIONSHIP MANAGER ONLY)      *
      *  AL-CHANNEL ONE FLAG PER COLUMN: E=EMAIL S=TSO SEND W=WTO      *
      *             M=MQ, BLANK = NOT USED                             *
      *  AL-STATUS  Q=QUEUED  S=SENT  F=FAILED  X=SUPPRESSED           *
      *----------------------------------------------------------------*
       01  ALERT-REC.
           05  AL-KEY.
               10  AL-CUST-ID        PIC X(8).
               10  AL-TYPE           PIC X(4).
                   88  AL-ESCALATION VALUE 'ESC '.
                   88  AL-DUE        VALUE 'DUE '.
                   88  AL-MISSED     VALUE 'MISS'.
           05  AL-DATE               PIC 9(8).
           05  AL-TIER               PIC X(6).
           05  AL-PROB               PIC 9V9999.
           05  AL-REASONS            PIC X(9).
           05  AL-CHANNEL            PIC X(4).
           05  AL-STATUS             PIC X.
               88  AL-QUEUED         VALUE 'Q'.
               88  AL-SENT           VALUE 'S'.
               88  AL-FAILED         VALUE 'F'.
               88  AL-SUPPRESSED     VALUE 'X'.
           05  AL-RETRIES            PIC 9(2).
           05  AL-COUNT              PIC 9(4).
           05  AL-EMAIL              PIC X(60).
           05  AL-SUBJECT            PIC X(60).
           05  AL-RM-USER            PIC X(8).
           05  FILLER                PIC X(21).
