; hexloader.asm - Intel hex boot loader for the boot ROM personality (phase 1).
;
; Runs from the PHANTOM* overlay at 0000h..00FFh after RESET*/POC*. It talks to the
; SIO-2 style USART (8251-like) of personality_sio2 at ports SIO_DATA/SIO_CTL,
; writes the data records of an Intel hex stream to RAM and then starts the program.
;
; Protocol (all characters are ASCII, hex digits must be UPPER case):
;   loader  -> host : '>' once after start (ready)
;   host    -> loader: Intel hex lines; anything before ':' (CR, LF, ...) is skipped
;   loader  -> host : '.' after every good data record
;                     'C' checksum error   'A' address below 0100h (that is the ROM
;                     overlay)   'T' unsupported record type (only 00 and 01)
;                     after an error the loader waits for the next ':'
;   EOF record (01) : its address field is the start address. 0000h means "do not
;                     start" (loader answers 'K' and waits for the next file).
;                     Otherwise a 5 byte trampoline is built in RAM at TRAMP:
;                     OUT ROM_OFF / JMP start. The trampoline switches the overlay off
;                     (the next instruction fetch must come from RAM) and jumps.
;
; Registers: B = bytes left in record, C = running checksum, D = record type,
;            E = scratch, HL = RAM pointer (and start address at the EOF record).
; Instruction subset: see asm8080.py (same subset as the simulation 8080 model).
; Limits: no range check of the data against the stack (STACK) or TRAMP area; the
; checksum byte of the EOF record is checked, extended addressing records are not.

SIO_DATA  EQU 02h        ; USART data port      (UNVERIFIED SIO-2 default)
SIO_CTL   EQU 03h        ; USART control/status (UNVERIFIED SIO-2 default)
ROM_OFF   EQU 0FDh       ; OUT here ends the boot overlay (generic of personality_bootrom)
STACK     EQU 0FFE0h
TRAMP     EQU 0FFF0h
MODE      EQU 4Eh        ; 8251 mode: 8 data bits, no parity, 1 stop bit, clock x16
CMD       EQU 37h        ; 8251 command: TxEN, DTR, RxE, error reset, RTS

          ORG 0000h
start:    LXI  SP,STACK
          XRA  A                 ; 3 x 00h then 40h: reset the USART from any state
          OUT  SIO_CTL
          OUT  SIO_CTL
          OUT  SIO_CTL
          MVI  A,40h
          OUT  SIO_CTL
          MVI  A,MODE
          OUT  SIO_CTL
          MVI  A,CMD
          OUT  SIO_CTL
          MVI  A,'>'
          CALL putc

next:     CALL getc
          CPI  ':'
          JNZ  next
          MVI  C,0
          CALL gethex            ; byte count
          MOV  B,A
          CALL gethex            ; address high
          MOV  H,A
          CALL gethex            ; address low
          MOV  L,A
          CALL gethex            ; record type
          MOV  D,A
          ORA  A
          JNZ  notdata

          MOV  A,H               ; data record: refuse the ROM overlay area
          ORA  A
          JZ   erra
          MOV  A,B
          ORA  A
          JZ   chk
dloop:    CALL gethex
          MOV  M,A
          INX  H
          DCR  B
          JNZ  dloop
chk:      CALL gethex            ; checksum byte, the sum of the record must be 0
          MOV  A,C
          ORA  A
          JNZ  errc
          MVI  A,'.'
          CALL putc
          JMP  next

notdata:  MOV  A,D
          CPI  01h
          JNZ  errt
          CALL gethex            ; EOF checksum
          MOV  A,C
          ORA  A
          JNZ  errc
          MOV  A,H
          ORA  L
          JZ   eofk
          XCHG                   ; DE = start address
          LXI  H,TRAMP
          MVI  M,0D3h            ; OUT ROM_OFF
          INX  H
          MVI  M,ROM_OFF
          INX  H
          MVI  M,0C3h            ; JMP start
          INX  H
          MOV  M,E
          INX  H
          MOV  M,D
          JMP  TRAMP

eofk:     MVI  A,'K'
          JMP  err
errc:     MVI  A,'C'
          JMP  err
errt:     MVI  A,'T'
          JMP  err
erra:     MVI  A,'A'
err:      CALL putc
          JMP  next

; A = next character from the USART (waits for RxRDY, status bit 1)
getc:     IN   SIO_CTL
          ANI  02h
          JZ   getc
          IN   SIO_DATA
          RET

; send A (waits for TxRDY, status bit 0); destroys E
putc:     MOV  E,A
putw:     IN   SIO_CTL
          ANI  01h
          JZ   putw
          MOV  A,E
          OUT  SIO_DATA
          RET

; one hex digit -> A = 0..15 (UPPER case only, other characters give garbage that
; the record checksum catches)
gethexd:  CALL getc
          SUI  '0'
          CPI  0Ah
          JC   gh1
          SUI  07h
gh1:      ANI  0Fh
          RET

; two hex digits -> A = byte, added to the record checksum in C; destroys E
gethex:   CALL gethexd
          ADD  A
          ADD  A
          ADD  A
          ADD  A
          MOV  E,A
          CALL gethexd
          ORA  E
          MOV  E,A
          ADD  C
          MOV  C,A
          MOV  A,E
          RET
