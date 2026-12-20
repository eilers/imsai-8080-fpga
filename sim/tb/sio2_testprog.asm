; sio2_testprog.asm - program that tb_s100_sio2 sends to the boot ROM loader as Intel hex.
;
; At 0200h: adds the 16 bytes at TABLE (loaded by a separate hex record), compares the
; sum with the expected value and prints "PASS" or "FAIL" through the USART, then HLT.
; The USART is already set up by the loader (mode 4Eh, command 37h).

SIO_DATA  EQU 02h
SIO_CTL   EQU 03h
TABLE     EQU 0300h
EXPECTED  EQU 88h        ; 1 + 2 + ... + 16 = 136

          ORG 0200h
main:     LXI  SP,0FF00h
          LXI  H,TABLE
          MVI  B,16
          XRA  A
sumlp:    ADD  M
          INX  H
          DCR  B
          JNZ  sumlp
          CPI  EXPECTED
          JNZ  fail
          LXI  H,msgok
          JMP  print
fail:     LXI  H,msgbad
print:    MOV  A,M
          ORA  A
          JZ   done
          CALL putc
          INX  H
          JMP  print
done:     HLT

putc:     MOV  E,A
putw:     IN   SIO_CTL
          ANI  01h
          JZ   putw
          MOV  A,E
          OUT  SIO_DATA
          RET

msgok:    DB   "PASS",0Dh,0Ah,0
msgbad:   DB   "FAIL",0Dh,0Ah,0

          ORG  TABLE
          DB   1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16
