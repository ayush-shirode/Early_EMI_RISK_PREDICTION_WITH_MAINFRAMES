      *----------------------------------------------------------------*
      * CFGREAD  - PROCEDURE: READ PARMLIB(ALERTCFG) INTO WS-CFG       *
      *            (COPY CFGWS IN WORKING-STORAGE). KEYWORD=VALUE      *
      *            LINES, '*' IN COLUMN 1 IS A COMMENT. A MISSING      *
      *            MEMBER OR KEYWORD KEEPS THE DEFAULT.                *
      *----------------------------------------------------------------*
       8800-READ-CONFIG.
           OPEN INPUT CFG-IN
           IF WS-FS-CFG NOT = '00'
               DISPLAY 'CFGREAD ALERTCFG NOT READ (FS ' WS-FS-CFG
                       '), USING DEFAULTS'
               EXIT PARAGRAPH
           END-IF
           MOVE 'N' TO WS-CFG-EOF
           PERFORM UNTIL WS-CFG-EOF = 'Y'
               READ CFG-IN
                   AT END MOVE 'Y' TO WS-CFG-EOF
                   NOT AT END PERFORM 8810-CONFIG-LINE
               END-READ
           END-PERFORM
           CLOSE CFG-IN.

       8810-CONFIG-LINE.
           IF CFG-LINE(1:1) = '*' OR CFG-LINE = SPACES
               EXIT PARAGRAPH
           END-IF
           MOVE SPACES TO WS-CFG-KEY WS-CFG-VAL
           UNSTRING CFG-LINE DELIMITED BY '='
               INTO WS-CFG-KEY WS-CFG-VAL
           END-UNSTRING
           EVALUATE FUNCTION TRIM(WS-CFG-KEY)
               WHEN 'EMAIL'     MOVE WS-CFG-VAL(1:1) TO CF-EMAIL
               WHEN 'SEND'      MOVE WS-CFG-VAL(1:1) TO CF-SEND
               WHEN 'WTO'       MOVE WS-CFG-VAL(1:1) TO CF-WTO
               WHEN 'MQ'        MOVE WS-CFG-VAL(1:1) TO CF-MQ
               WHEN 'OVERRIDE'  MOVE WS-CFG-VAL(1:1) TO CF-OVERRIDE
               WHEN 'ALERTTO'   MOVE WS-CFG-VAL TO CF-ALERTTO
               WHEN 'MAILFROM'  MOVE WS-CFG-VAL TO CF-MAILFROM
               WHEN 'HELO'      MOVE WS-CFG-VAL TO CF-HELO
               WHEN 'RMUSER'    MOVE WS-CFG-VAL TO CF-RMUSER
               WHEN 'BANK'      MOVE WS-CFG-VAL TO CF-BANK
               WHEN 'MAXMAIL'   PERFORM 8820-NUMBER
                                COMPUTE CF-MAXMAIL = FUNCTION
                                        NUMVAL(WS-CFG-VAL)
               WHEN 'HIGHPROB'  PERFORM 8820-NUMBER
                                COMPUTE CF-HIGHPROB = FUNCTION
                                        NUMVAL(WS-CFG-VAL)
               WHEN 'MEDPROB'   PERFORM 8820-NUMBER
                                COMPUTE CF-MEDPROB = FUNCTION
                                        NUMVAL(WS-CFG-VAL)
               WHEN 'JUMP'      PERFORM 8820-NUMBER
                                COMPUTE CF-JUMP = FUNCTION
                                        NUMVAL(WS-CFG-VAL)
               WHEN 'DUEDAYS'   PERFORM 8820-NUMBER
                                COMPUTE CF-DUEDAYS = FUNCTION
                                        NUMVAL(WS-CFG-VAL)
               WHEN 'COOLDOWN'  PERFORM 8820-NUMBER
                                COMPUTE CF-COOLDOWN = FUNCTION
                                        NUMVAL(WS-CFG-VAL)
               WHEN OTHER       CONTINUE
           END-EVALUATE.

      *    A VALUE THAT IS NOT A NUMBER BECOMES 0 (AND IS REPORTED)
       8820-NUMBER.
           IF FUNCTION TEST-NUMVAL(WS-CFG-VAL) NOT = 0
               DISPLAY 'CFGREAD ' FUNCTION TRIM(WS-CFG-KEY)
                       ' IS NOT A NUMBER: ' WS-CFG-VAL(1:20)
               MOVE '0' TO WS-CFG-VAL
           END-IF.
