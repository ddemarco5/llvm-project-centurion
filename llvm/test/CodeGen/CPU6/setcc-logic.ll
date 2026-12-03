; RUN: llc -mtriple=cpu6 -O2 -verify-machineinstrs < %s | FileCheck %s

declare void @e(i16)

; Two word equalities joined by and are one test of (a ^ b) | (c ^ d)
; (convertSetCCLogicToBitwiseLogic): no compare branches, no spill.
; CHECK-LABEL: both_eq:
; CHECK-NOT:   Spill
; CHECK:       ORE
; CHECK-NEXT:  ORE
; CHECK-NEXT:  ORI
; CHECK-NOT:   SUB
; CHECK:       RSR
define i16 @both_eq(i16 %a, i16 %b, i16 %c, i16 %d) {
  %x = icmp eq i16 %a, %b
  %y = icmp eq i16 %c, %d
  %z = and i1 %x, %y
  %r = zext i1 %z to i16
  ret i16 %r
}

; x == 5 where x - 5 is also used: the branch tests the decrement's own
; result (preferZeroCompareBranch), so there is no SUB compare.
; CHECK-LABEL: eq_dec:
; CHECK-NOT:   SUB
; CHECK:       DCR [[R:[A-Z]]],4
; CHECK-NEXT:  BZ
define void @eq_dec(i16 %x) {
  %s = add i16 %x, -5
  %c = icmp eq i16 %x, 5
  br i1 %c, label %t, label %f
t:
  call void @e(i16 1)
  ret void
f:
  call void @e(i16 %s)
  ret void
}
