; RUN: llc -mtriple=cpu6 -O2 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=cpu6 -O0 -verify-machineinstrs < %s -o /dev/null
; CPU6 code is always static (see reloc-model.ll), so a PIC request gives the
; same absolute table.
; RUN: llc -mtriple=cpu6 -O2 -relocation-model=pic -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=cpu6 -O0 -relocation-model=pic -verify-machineinstrs < %s -o /dev/null

; A switch becomes a jump table when the table is smaller than a compare and
; branch per case (optsize), or at most twice that size (otherwise). The
; dispatch is a range check, the index doubled, the entry loaded with the
; table's address as the word displacement, and JMP through the entry.

@g = global i16 0

; CHECK-LABEL: dense:
; CHECK:       SUB [[I:[A-Z]]],{{[A-Z]}},4
; CHECK-NEXT:  BNL
; CHECK:       SLA
; CHECK-NEXT:  XFR ([[I]]),[[T:[A-Z]]],[[JT:JTI[0-9_]+]]
; CHECK-NEXT:  JMP ([[T]])
; CHECK:       [[JT]]:
; CHECK-NEXT:  .word .LBB
; CHECK-NEXT:  .word .LBB
; CHECK-NEXT:  .word .LBB
; CHECK-NEXT:  .word .LBB
; CHECK-NEXT:  .word .LBB
; CHECK-NOT:   .word .LBB
define void @dense(i16 %i, i16 %x) {
entry:
  switch i16 %i, label %exit [
    i16 0, label %c0
    i16 1, label %c1
    i16 2, label %c2
    i16 3, label %c3
    i16 4, label %c4
  ]
c0:
  %v0 = add i16 %x, 100
  store i16 %v0, ptr @g
  br label %exit
c1:
  %v1 = xor i16 %x, 85
  store i16 %v1, ptr @g
  br label %exit
c2:
  %v2 = shl i16 %x, 1
  store i16 %v2, ptr @g
  br label %exit
c3:
  %v3 = lshr i16 %x, 1
  store i16 %v3, ptr @g
  br label %exit
c4:
  %v4 = and i16 %x, 3855
  store i16 %v4, ptr @g
  br label %exit
exit:
  ret void
}

; Four dense cases: 13 + 8 bytes of table against 28 of compares.
; CHECK-LABEL: dense_os:
; CHECK:       XFR ({{[A-Z]}}),{{[A-Z]}},JTI
define void @dense_os(i16 %i, i16 %x) optsize {
entry:
  switch i16 %i, label %exit [
    i16 0, label %c0
    i16 1, label %c1
    i16 2, label %c2
    i16 3, label %c3
  ]
c0:
  %v0 = add i16 %x, 100
  store i16 %v0, ptr @g
  br label %exit
c1:
  %v1 = xor i16 %x, 85
  store i16 %v1, ptr @g
  br label %exit
c2:
  %v2 = shl i16 %x, 1
  store i16 %v2, ptr @g
  br label %exit
c3:
  %v3 = lshr i16 %x, 1
  store i16 %v3, ptr @g
  br label %exit
exit:
  ret void
}

; Five cases three apart: a 13-entry table (39 bytes) is more than the
; compares (35) under optsize, and within twice them otherwise.
; CHECK-LABEL: sparse_os:
; CHECK-NOT:   JTI
; CHECK:       RSR
define void @sparse_os(i16 %i, i16 %x) optsize {
entry:
  switch i16 %i, label %exit [
    i16 0, label %c0
    i16 3, label %c1
    i16 6, label %c2
    i16 9, label %c3
    i16 12, label %c4
  ]
c0:
  %v0 = add i16 %x, 100
  store i16 %v0, ptr @g
  br label %exit
c1:
  %v1 = xor i16 %x, 85
  store i16 %v1, ptr @g
  br label %exit
c2:
  %v2 = shl i16 %x, 1
  store i16 %v2, ptr @g
  br label %exit
c3:
  %v3 = lshr i16 %x, 1
  store i16 %v3, ptr @g
  br label %exit
c4:
  %v4 = and i16 %x, 3855
  store i16 %v4, ptr @g
  br label %exit
exit:
  ret void
}

; CHECK-LABEL: sparse:
; CHECK:       XFR ({{[A-Z]}}),{{[A-Z]}},JTI
define void @sparse(i16 %i, i16 %x) {
entry:
  switch i16 %i, label %exit [
    i16 0, label %c0
    i16 3, label %c1
    i16 6, label %c2
    i16 9, label %c3
    i16 12, label %c4
  ]
c0:
  %v0 = add i16 %x, 100
  store i16 %v0, ptr @g
  br label %exit
c1:
  %v1 = xor i16 %x, 85
  store i16 %v1, ptr @g
  br label %exit
c2:
  %v2 = shl i16 %x, 1
  store i16 %v2, ptr @g
  br label %exit
c3:
  %v3 = lshr i16 %x, 1
  store i16 %v3, ptr @g
  br label %exit
c4:
  %v4 = and i16 %x, 3855
  store i16 %v4, ptr @g
  br label %exit
exit:
  ret void
}

; Three cases stay compares: below the minimum of four entries.
; CHECK-LABEL: three:
; CHECK-NOT:   JTI
; CHECK:       RSR
define void @three(i16 %i, i16 %x) {
entry:
  switch i16 %i, label %exit [
    i16 0, label %c0
    i16 1, label %c1
    i16 2, label %c2
  ]
c0:
  %v0 = add i16 %x, 100
  store i16 %v0, ptr @g
  br label %exit
c1:
  %v1 = xor i16 %x, 85
  store i16 %v1, ptr @g
  br label %exit
c2:
  %v2 = shl i16 %x, 1
  store i16 %v2, ptr @g
  br label %exit
exit:
  ret void
}
