; RUN: llc -mtriple=cpu6 < %s | FileCheck %s --check-prefix=ASM
; RUN: llc -mtriple=cpu6 < %s | llvm-mc -triple=cpu6 -filetype=obj -o %t.s.o
; RUN: llvm-readelf -r %t.s.o | FileCheck %s --check-prefix=REL
; RUN: llc -mtriple=cpu6 -filetype=obj < %s -o %t.o
; RUN: llvm-readelf -r %t.o | FileCheck %s --check-prefix=REL

; A pointer initializer is a 16-bit word holding an address. The assembly
; form is `.word sym`, which the CPU6 assembler used to reject, and the
; object writer stopped with "invalid fixup kind" on its FK_Data_2. Both
; paths give the same R_CPU6_16 relocations.

@g = global i16 7
@h = global i16 9
@p = global ptr @g
@tab = global [3 x ptr] [ptr @g, ptr @h, ptr getelementptr (i8, ptr @h, i16 1)]
@fp = global ptr addrspace(1) @f

define void @f() addrspace(1) {
  ret void
}

; ASM-LABEL: p:
; ASM-NEXT:  .word g
; ASM-LABEL: tab:
; ASM-NEXT:  .word g
; ASM-NEXT:  .word h
; ASM-NEXT:  .word h+1
; ASM-LABEL: fp:
; ASM-NEXT:  .word f

; REL:      Relocation section '.rela.data'
; REL:      00000004 {{.*}} R_CPU6_16 {{.*}} g + 0
; REL-NEXT: 00000006 {{.*}} R_CPU6_16 {{.*}} g + 0
; REL-NEXT: 00000008 {{.*}} R_CPU6_16 {{.*}} h + 0
; REL-NEXT: 0000000a {{.*}} R_CPU6_16 {{.*}} h + 1
; REL-NEXT: 0000000c {{.*}} R_CPU6_16 {{.*}} f + 0
