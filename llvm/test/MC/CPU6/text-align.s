# RUN: llvm-mc -triple=cpu6 -filetype=obj %s -o %t.o
# RUN: llvm-readobj -S %t.o | FileCheck %s
# RUN: llvm-objdump -d %t.o | FileCheck %s --check-prefix=DIS

# CPU6 instructions have no alignment, so .text starts byte-aligned. A link
# then puts one object's code straight after another's with no zero bytes
# (HLT) between them.

# CHECK:      Name: .text (
# CHECK:      AddressAlignment: 1{{$}}

# DIS:      <first>:
# DIS-NEXT:   0: 00 HLT
# DIS-NEXT:   1: 09 RSR

	.text
first:
	HLT
	RSR
