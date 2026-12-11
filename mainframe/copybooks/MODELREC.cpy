      *----------------------------------------------------------------*
      * MODELREC - LOGISTIC REGRESSION MODEL     DSN: EWS.PARMLIB(MODEL)
      *            RECFM=FB  LRECL=80, WRITTEN BY EWSTRAIN             *
      *  MD-TYPE  HDR  - MD-COEF IS THE INTERCEPT, MD-MEAN THE NUMBER  *
      *                  OF TRAINING ROWS, MD-STD THE TEST AUC         *
      *           FEAT - ONE FEATURE: MEAN AND STD FOR STANDARDISING,  *
      *                  COEFFICIENT ON THE STANDARDISED VALUE         *
      *  MD-INDEX POSITION OF THE FEATURE IN EWSSCORE'S FEATURE TABLE, *
      *           ALSO THE NUMBER IN ITS REASON CODES (H07 / L07)      *
      *----------------------------------------------------------------*
       01  MODEL-REC.
           05  MD-TYPE               PIC X(4).
               88  MD-HEADER         VALUE 'HDR '.
               88  MD-FEATURE        VALUE 'FEAT'.
           05  FILLER                PIC X.
           05  MD-NAME               PIC X(16).
           05  FILLER                PIC X.
           05  MD-INDEX              PIC 99.
           05  FILLER                PIC X.
           05  MD-MEAN               PIC S9(7)V9(6)
                                     SIGN LEADING SEPARATE.
           05  FILLER                PIC X.
           05  MD-STD                PIC S9(7)V9(6)
                                     SIGN LEADING SEPARATE.
           05  FILLER                PIC X.
           05  MD-COEF               PIC S9(3)V9(6)
                                     SIGN LEADING SEPARATE.
           05  FILLER                PIC X(15).
