# The DMA (0x2F) register nibble as the hardware reads it: EAB and DAB ignore
# it, SMN and RMN ignore its low bit, and the word forms trap on an odd one.
#
# RUN: llvm-mc -triple=cpu6 -filetype=obj %s | llvm-objdump -d - | FileCheck %s

# CHECK: 2f 46 {{.*}}EAB
.byte 0x2f, 0x46
# CHECK: 2f 37 {{.*}}DAB
.byte 0x2f, 0x37
# CHECK: 2f 08 {{.*}}SMN AL
.byte 0x2f, 0x08
# CHECK: 2f 18 {{.*}}SMN AL
.byte 0x2f, 0x18
# CHECK: 2f 49 {{.*}}RMN XL
.byte 0x2f, 0x49
# CHECK-NOT: SAD
.byte 0x2f, 0x10
