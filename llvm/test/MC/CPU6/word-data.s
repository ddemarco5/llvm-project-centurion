# RUN: llvm-mc %s -filetype=obj -triple=cpu6 -o %t.o
# RUN: llvm-readelf -r %t.o | FileCheck %s --check-prefix=REL
# RUN: llvm-objdump -s -j .data %t.o | FileCheck %s --check-prefix=DATA
# RUN: not llvm-mc %s -triple=cpu6 -filetype=obj --defsym PCREL=1 -o /dev/null 2>&1 \
# RUN:     | FileCheck %s --check-prefix=PCREL
# RUN: not llvm-mc %s -triple=cpu6 -filetype=obj --defsym RANGE=1 -o /dev/null 2>&1 \
# RUN:     | FileCheck %s --check-prefix=RANGE

# .word is a 16-bit big-endian word. A constant is stored; a symbol (a
# pointer in data) is R_CPU6_16 with the addend in the relocation, and its
# bytes stay zero. The same .word in code was rejected before ("expected a
# 16-bit absolute word").

# REL:      Relocation section '.rela.data'
# target is local, so the relocations name its section.
# REL:      00000006 {{.*}} R_CPU6_16 {{.*}} .other + 0
# REL-NEXT: 00000008 {{.*}} R_CPU6_16 {{.*}} .other + 3
# REL-NEXT: 0000000c {{.*}} R_CPU6_16 {{.*}} ext + 0
# REL-NOT:  R_CPU6

# 0x1234, -1, 0x8000; then target, target+3; the in-section difference
# here - start (10); then ext.
# DATA:      0000 1234ffff 80000000 0000000a 0000

	.data
start:
	.word 0x1234, -1, 0x8000
here:
	.word target, target+3
	.word here - start + 4
	.word ext

	.section .other, "aw", @progbits
target:
	.word 0

# A difference against another section would need a PC-relative data
# relocation, which CPU6 does not have. It is an error, not S + A.
.ifdef PCREL
# PCREL: error: CPU6 has no PC-relative data relocation
	.data
	.word target - .
.endif

.ifdef RANGE
# RANGE: error: out of range literal value
	.data
	.word 70000
.endif
