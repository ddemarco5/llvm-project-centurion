# REQUIRES: cpu6

# RUN: llvm-mc -triple=cpu6 -filetype=obj %s -o %t.o
# RUN: ld.lld -m elf32cpu6 -T %S/../../ELF/cpu6.ld --image-base=0x100 -e f --oformat=binary -o %t.bin %t.o
# RUN: %python -c "print(open(r'%t.bin','rb').read().hex())" | FileCheck %s

# .word sym is R_CPU6_16, stored big-endian: a table of pointers in data.
# f is the RSR at 0x100. The table starts at 0x101: f, g (0x107) and g+1.
# CHECK: 09010001070108abcd

	.section .text, "ax", @progbits
	.globl f
f:
	RSR
	.section .data, "aw", @progbits
	.globl tab
tab:
	.word f, g, g+1
g:
	.byte 0xAB, 0xCD
