      *----------------------------------------------------------------*
      * CONTREC  - CONTACT DETAILS AND CONSENT      DSN: EWS.CONTACT  *
      *            RECFM=FB  LRECL=120  KEY=CO-CUST-ID (SORTED)        *
      *  CO-CHANNEL  E=EMAIL  S=SMS VIA EMAIL GATEWAY  N=NONE           *
      *  CO-CONSENT  Y=CUSTOMER AGREED TO ALERTS  N=RM ONLY             *
      *  SIMULATED ADDRESSES ARE ALWAYS ...@EXAMPLE.COM                 *
      *----------------------------------------------------------------*
       01  CONT-REC.
           05  CO-CUST-ID            PIC X(8).
           05  CO-EMAIL              PIC X(60).
           05  CO-MOBILE             PIC X(15).
           05  CO-CHANNEL            PIC X.
               88  CO-BY-EMAIL       VALUE 'E'.
               88  CO-BY-SMS         VALUE 'S'.
               88  CO-NO-CHANNEL     VALUE 'N'.
           05  CO-CONSENT            PIC X.
               88  CO-CONSENTED      VALUE 'Y'.
           05  CO-RM-USER            PIC X(8).
           05  CO-UPD-DATE           PIC 9(8).
           05  FILLER                PIC X(19).
