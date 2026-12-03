; RUN: llc -mtriple=cpu6 -O2 -verify-machineinstrs < %s | FileCheck %s

; A variable shift of an i32, i64, or i128 is one loop over the words. Whole
; words move with a copy, and the leftover bits rotate through Link. A small
; constant count (1 bit for an i32, up to 3 for an i64) is one-bit steps
; through Link with no loop; a larger one stays an immediate SLR or SRR.
; There is no 0x46 shift.

@g64 = global i64 0

; CHECK-LABEL: vshl:
; CHECK:      RL
; CHECK:      RLR
; CHECK:      RLR
; CHECK:      RSR
define i32 @vshl(i32 %a, i32 %n) nounwind {
  %s = shl i32 %a, %n
  ret i32 %s
}

; CHECK-LABEL: vlshr:
; CHECK:      RL
; CHECK:      RRR
; CHECK:      RRR
; CHECK:      RSR
define i32 @vlshr(i32 %a, i32 %n) nounwind {
  %s = lshr i32 %a, %n
  ret i32 %s
}

; The high word sign-fills. The low word takes the bit SRR put in Link.
; CHECK-LABEL: vashr:
; CHECK:      SRR
; CHECK:      RRR
; CHECK:      RSR
define i32 @vashr(i32 %a, i32 %n) nounwind {
  %s = ashr i32 %a, %n
  ret i32 %s
}

; CHECK-LABEL: cshl:
; CHECK-NOT:  RLR
; CHECK:      SLR
; CHECK:      RSR
define i32 @cshl(i32 %a) nounwind {
  %s = shl i32 %a, 4
  ret i32 %s
}

; SLR leaves the low word's top bit in Link and RLR carries it up.
; CHECK-LABEL: cshl1:
; CHECK:      SLR B,0
; CHECK-NEXT: RLR A,0
; CHECK-NEXT: RSR
define i32 @cshl1(i32 %a) nounwind {
  %s = shl i32 %a, 1
  ret i32 %s
}

; SRR sign-fills the high word and RRR carries its low bit down.
; CHECK-LABEL: cashr1:
; CHECK:      {{SRA|SRR A,0}}
; CHECK-NEXT: RRR B,0
; CHECK-NEXT: RSR
define i32 @cashr1(i32 %a) nounwind {
  %s = ashr i32 %a, 1
  ret i32 %s
}

; Two bits of an i32 stay an immediate shift and a mask.
; CHECK-LABEL: clshr2:
; CHECK-NOT:  RRR
; CHECK:      AND
; CHECK:      RSR
define i32 @clshr2(i32 %a) nounwind {
  %s = lshr i32 %a, 2
  ret i32 %s
}

; An i64 by 3: RL clears Link for the first step, which rotates a zero into
; the top word; the top bit is then clear, so the next two steps use SRR.
; CHECK-LABEL: clshr3_64:
; CHECK:      RL
; CHECK-NEXT: RRR A,0
; CHECK-NEXT: RRR B,0
; CHECK-NEXT: RRR Y,0
; CHECK-NEXT: RRR Z,0
; CHECK-NEXT: {{SRA|SRR A,0}}
; CHECK-NEXT: RRR B,0
; CHECK-NEXT: RRR Y,0
; CHECK-NEXT: RRR Z,0
; CHECK-NEXT: {{SRA|SRR A,0}}
; CHECK-NEXT: RRR B,0
; CHECK-NEXT: RRR Y,0
; CHECK-NEXT: RRR Z,0
; CHECK-NEXT: RSR
define i64 @clshr3_64(i64 %a) nounwind {
  %s = lshr i64 %a, 3
  ret i64 %s
}

; The high half of a double-word shift left by one is a funnel shift: the
; low operand's top word (Y) feeds the high operand's words.
; CHECK-LABEL: fshl1:
; CHECK:      SLR Y,0
; CHECK-NEXT: RLR B,0
; CHECK-NEXT: RLR A,0
define i32 @fshl1(i32 %a, i32 %b) nounwind {
  %s = call i32 @llvm.fshl.i32(i32 %a, i32 %b, i32 1)
  ret i32 %s
}
declare i32 @llvm.fshl.i32(i32, i32, i32)

; Four words, low first, so the bit loop rotates each of them.
; CHECK-LABEL: vshl64:
; CHECK:      RL
; CHECK:      RLR
; CHECK:      RLR
; CHECK:      RLR
; CHECK:      RLR
; CHECK:      RSR
define void @vshl64(i64 %a, i64 %n) nounwind {
  %s = shl i64 %a, %n
  store i64 %s, ptr @g64, align 1
  ret void
}

; Eight words. A variable count must not become __ashlti3.
; CHECK-LABEL: vshl128:
; CHECK-NOT:  JSR
; CHECK:      RL
; CHECK:      RLR
; CHECK:      RLR
; CHECK:      RLR
; CHECK:      RLR
; CHECK:      RLR
; CHECK:      RLR
; CHECK:      RLR
; CHECK:      RLR
; CHECK:      RSR
@g128 = global i128 0
define void @vshl128(i128 %a, i128 %n) nounwind {
  %s = shl i128 %a, %n
  store i128 %s, ptr @g128, align 1
  ret void
}
