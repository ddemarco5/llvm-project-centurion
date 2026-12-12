# RUN: llvm-mc -triple=cpu6 -show-encoding %s | FileCheck %s
# RUN: llvm-mc -triple=cpu6 -filetype=obj %s -o - | llvm-objdump -d - \
# RUN:   | FileCheck %s --check-prefix=DIS
# RUN: not llvm-mc -triple=cpu6 --defsym ERR=1 %s -o /dev/null 2>&1 \
# RUN:   | FileCheck %s --check-prefix=ERR

# The SVC byte is a service number, 0-255, not a branch displacement.
# CenREE: SVC 9 at 0x103 and SVC 200 at 0x101 go to the same place.

# CHECK: SVC 0 # encoding: [0x66,0x00]
# CHECK: SVC 200 # encoding: [0x66,0xc8]
# CHECK: SVC 255 # encoding: [0x66,0xff]
# DIS:   66 00 SVC 0x0
# DIS:   66 c8 SVC 0xc8
# DIS:   66 ff SVC 0xff
SVC 0
SVC 200
SVC 255

.ifdef ERR
# ERR: :[[@LINE+1]]:5: error: unsigned 8 bit integer must be between 0 and 255
SVC 256
# A symbol is not a service number; it used to get a PC-relative fixup.
# ERR: :[[@LINE+1]]:5: error: unsigned 8 bit integer must be between 0 and 255
SVC sym
.endif
