      *----------------------------------------------------------------*
      * CFGWS    - ALERT / SCORING SETTINGS FROM PARMLIB(ALERTCFG)     *
      *            FILLED BY 8800-READ-CONFIG (COPY CFGREAD). THE      *
      *            VALUES BELOW ARE USED WHEN A KEYWORD IS MISSING.    *
      *            THE PROGRAM NEEDS:  SELECT CFG-IN ASSIGN TO CFGIN   *
      *            FILE STATUS IS WS-FS-CFG, FD CFG-IN WITH CFG-LINE.  *
      *----------------------------------------------------------------*
       01  WS-CFG.
           05  CF-EMAIL              PIC X       VALUE 'N'.
           05  CF-SEND               PIC X       VALUE 'Y'.
           05  CF-WTO                PIC X       VALUE 'Y'.
           05  CF-MQ                 PIC X       VALUE 'N'.
           05  CF-OVERRIDE           PIC X       VALUE 'Y'.
           05  CF-ALERTTO            PIC X(60)   VALUE SPACES.
           05  CF-MAILFROM           PIC X(60)
                                     VALUE 'EWS-ALERTS@EXAMPLE.COM'.
           05  CF-HELO               PIC X(30)   VALUE 'ZOSHOST'.
           05  CF-MAXMAIL            PIC 9(4)    VALUE 50.
           05  CF-HIGHPROB           PIC 9V9999  VALUE 0.60.
           05  CF-MEDPROB            PIC 9V9999  VALUE 0.30.
           05  CF-JUMP               PIC 9V9999  VALUE 0.15.
           05  CF-DUEDAYS            PIC 99      VALUE 3.
           05  CF-COOLDOWN           PIC 999     VALUE 7.
           05  CF-RMUSER             PIC X(8)    VALUE SPACES.
           05  CF-BANK               PIC X(30)   VALUE 'EWS DEMO BANK'.
       01  WS-FS-CFG                 PIC XX.
       01  WS-CFG-EOF                PIC X.
       01  WS-CFG-KEY                PIC X(20).
       01  WS-CFG-VAL                PIC X(60).
