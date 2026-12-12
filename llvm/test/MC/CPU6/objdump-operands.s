# How llvm-objdump prints CPU6 operands. Immediates and addresses are hex by
# default. A field the hardware adds as a signed value (an indexed byte or
# word displacement, an ADD or SUB literal) prints signed, as llc writes it;
# an address or a logical mask prints unsigned. Counts and lengths stay
# decimal. A branch or (PC),b jump prints the address it goes to and the
# symbol there; a (PC),b data reference keeps its displacement and gets the
# address as a comment.
# RUN: llvm-mc -triple=cpu6 -filetype=obj %s -o %t.o
# RUN: llvm-objdump -d %t.o | FileCheck %s
# RUN: llvm-objdump -d --no-print-imm-hex %t.o | FileCheck %s --check-prefix=DEC

# CHECK-LABEL: <start>:
# CHECK-NEXT: 80 c5 LDAB 0xc5
# CHECK-NEXT: a1 f2 00 STAB (0xf200)
# CHECK-NEXT: 95 a8 fe LDA (S),-0x2
# CHECK-NEXT: f5 48 80 STB (X),-0x80
# CHECK-NEXT: 50 ba ff a8 ADD S,S,-0x58
# CHECK-NEXT: 51 10 ff ff SUB A,A,-0x1
# CHECK-NEXT: 52 32 ff fe AND B,B,0xfffe
# CHECK-NEXT: 55 b1 ff fc XFR (S),A,-0x4
# CHECK-NEXT: d6 b1 ff fc STR A,(S),-0x4
# CHECK-NEXT: 30 73 ff fa INR (Y),-0x6,3
# CHECK-NEXT: 35 6c SLR Y,12
# CHECK-NEXT: 7e 45 STK X,5
# CHECK-NEXT: 14 d7 BZ 0x0 <start>
# CHECK-NEXT: 73 02 JMP (PC),0x2d <fwd>
# CHECK-NEXT: 93 01 LDA (PC),0x1 # 0x2e <data>

# DEC-LABEL: <start>:
# DEC-NEXT: 80 c5 LDAB 197
# DEC-NEXT: a1 f2 00 STAB (61952)
# DEC-NEXT: 95 a8 fe LDA (S),-2
# DEC-NEXT: f5 48 80 STB (X),-128
# DEC-NEXT: 50 ba ff a8 ADD S,S,-88
# DEC-NEXT: 51 10 ff ff SUB A,A,-1
# DEC-NEXT: 52 32 ff fe AND B,B,65534
# DEC-NEXT: 55 b1 ff fc XFR (S),A,-4
# DEC-NEXT: d6 b1 ff fc STR A,(S),-4
# DEC-NEXT: 30 73 ff fa INR (Y),-6,3
# DEC-NEXT: 35 6c SLR Y,12
# DEC-NEXT: 7e 45 STK X,5
# DEC-NEXT: 14 d7 BZ 0x0 <start>
# DEC-NEXT: 73 02 JMP (PC),0x2d <fwd>
# DEC-NEXT: 93 01 LDA (PC),1 # 0x2e <data>

start:
  LDAB 197
  STAB (61952)
  LDA (S),-2
  STB (X),-128
  ADD S,S,-88
  SUB A,A,-1
  AND B,B,65534
  XFR (S),A,-4
  STR A,(S),-4
  INR (Y),-6,3
  SLR Y,12
  STK X,5
  BZ start
  JMP (PC),fwd
  LDA (PC),data
fwd:
  RSR
data:
  NOP
