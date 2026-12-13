# RUN: llvm-mc -triple=cpu6 -show-encoding %s | FileCheck %s
# RUN: llvm-mc -triple=cpu6 -filetype=obj %s -o %t.o
# RUN: llvm-objdump -d %t.o | FileCheck %s --check-prefix=DIS
# RUN: not llvm-mc -triple=cpu6 --defsym=ERR=1 %s -o /dev/null 2>&1 \
# RUN:   | FileCheck %s --check-prefix=ERR

# INR, DCR, CLR, IVR, SRR and SLR on memory put the base register in one
# nibble as {reg[3:1], 1}. Nibble 1 is the direct form, so A, register 0,
# would encode as an absolute address: `30 10 00 02` is INR (0x2),0, not
# INR (A),2,0. Every other word register is a base.

# CHECK: INR (2),0  # encoding: [0x30,0x10,0x00,0x02]
# CHECK: INR (B),2,0  # encoding: [0x30,0x30,0x00,0x02]
# CHECK: DCR (X),2,1  # encoding: [0x31,0x51,0x00,0x02]
# CHECK: CLR (Y),2,4  # encoding: [0x32,0x74,0x00,0x02]
# CHECK: IVR (Z),2,0  # encoding: [0x33,0x90,0x00,0x02]
# CHECK: SRR (S),2,0  # encoding: [0x34,0xb0,0x00,0x02]
# CHECK: SLR (C),2,0  # encoding: [0x35,0xd0,0x00,0x02]
# CHECK: INR (P),2,0  # encoding: [0x30,0xf0,0x00,0x02]
INR (2),0
INR (B),2,0
DCR (X),2,1
CLR (Y),2,4
IVR (Z),2,0
SRR (S),2,0
SLR (C),2,0
INR (P),2,0

# DIS:      30 10 00 02 INR (0x2),0
# DIS-NEXT: 30 30 00 02 INR (B),0x2,0

.ifdef ERR
# ERR: :[[@LINE+1]]:6: error: A cannot be the base register here; use B, X, Y, Z, S, C or P
INR (A),2,0
# ERR: :[[@LINE+1]]:6: error: A cannot be the base register here; use B, X, Y, Z, S, C or P
CLR (A),4,9
.endif
