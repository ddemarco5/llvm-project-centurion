# RUN: llvm-mc -triple=cpu6 -filetype=obj %s -o %t.o
# RUN: llvm-readelf -x .debug_frame %t.o | FileCheck %s

# A register in a .cfi directive goes through tryParseRegister, which used
# to need the name in both the name and the alternate-name tables. The
# alternate table is empty, so every register was "invalid register name".
#
# The FDE's instructions: 84 01 is DW_CFA_offset X (DWARF 4), 1 x the data
# alignment -2; 0c 0a 04 is DW_CFA_def_cfa S (DWARF 10), 4.
# CHECK: 84010c0a
# CHECK: 0400

# .debug_frame: .eh_frame needs a PC-relative FDE address, which CPU6 has no
# relocation for.
	.cfi_sections .debug_frame
f:
	.cfi_startproc
	.cfi_offset X, -2
	.cfi_def_cfa S, 4
	RSR
	.cfi_endproc
