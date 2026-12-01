# RUN: llvm-mc -triple=cpu6 -filetype=obj %s -o %t.o
# RUN: llvm-readelf -x .debug_frame %t.o | FileCheck %s

# The CIE's return-address column is X (DWARF 4): JSR puts the return
# address in X, and CodeGen's CPU6RegisterInfo already says so. The MC layer
# said A (column 0), so every CIE named the wrong register.
#
# CIE: length 0xc, CIE id, version 4, augmentation "", address size 2,
# segment selector size 0, code alignment 1, data alignment -2 (0x7e),
# return-address column 04.
# CHECK: 0x00000000 0000000c ffffffff 04000200 017e04

# .debug_frame: CPU6 has no PC-relative relocation for an .eh_frame FDE.
	.cfi_sections .debug_frame
f:
	.cfi_startproc
	RSR
	.cfi_endproc
