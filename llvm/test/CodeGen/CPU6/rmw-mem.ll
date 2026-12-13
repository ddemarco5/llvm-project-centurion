; Read-modify-write on a memory word. A load, one INR, DCR, IVR, SLR or SRR
; and a store back to the same word are that operation's memory form, and a
; store of 1-15 is CLR on memory: `(g),n` for an absolute address and
; `(r),d,n` for a register or the stack plus a displacement.
;
; RUN: llc -mtriple=cpu6 -O2 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=cpu6 -O0 -verify-machineinstrs < %s \
; RUN:   | FileCheck %s --check-prefix=O0

@g = global i16 0
@h = global [4 x i16] zeroinitializer

; CHECK-LABEL: inc:
; CHECK-NEXT:  # %bb.0:
; CHECK-NEXT:  INR (g),0
; CHECK-NEXT:  RSR
define void @inc() nounwind {
  %v = load i16, ptr @g
  %n = add i16 %v, 1
  store i16 %n, ptr @g
  ret void
}

; 16 is the largest count; 17 is an ADD in a register.
; CHECK-LABEL: add16:
; CHECK:       INR (g),15
; CHECK-LABEL: add17:
; CHECK:       ADD A,A,17
define void @add16() nounwind {
  %v = load i16, ptr @g
  %n = add i16 %v, 16
  store i16 %n, ptr @g
  ret void
}
define void @add17() nounwind {
  %v = load i16, ptr @g
  %n = add i16 %v, 17
  store i16 %n, ptr @g
  ret void
}

; CHECK-LABEL: sub3:
; CHECK:       DCR (h+4),2
define void @sub3() nounwind {
  %p = getelementptr i16, ptr @h, i16 2
  %v = load i16, ptr %p
  %n = sub i16 %v, 3
  store i16 %n, ptr %p
  ret void
}

; CHECK-LABEL: not:
; CHECK:       IVR (g),0
define void @not() nounwind {
  %v = load i16, ptr @g
  %n = xor i16 %v, -1
  store i16 %n, ptr @g
  ret void
}

; CHECK-LABEL: shl2:
; CHECK:       SLR (g),1
define void @shl2() nounwind {
  %v = load i16, ptr @g
  %n = shl i16 %v, 2
  store i16 %n, ptr @g
  ret void
}

; SRR is arithmetic; a logical shift stays in a register.
; CHECK-LABEL: ashr1:
; CHECK:       SRR (g),0
; CHECK-LABEL: lshr1:
; CHECK-NOT:   SRR (g)
; CHECK:       RSR
define void @ashr1() nounwind {
  %v = load i16, ptr @g
  %n = ashr i16 %v, 1
  store i16 %n, ptr @g
  ret void
}
define void @lshr1() nounwind {
  %v = load i16, ptr @g
  %n = lshr i16 %v, 1
  store i16 %n, ptr @g
  ret void
}

; A struct field through a pointer: the register plus a displacement. The
; pointer arrives in A, which these forms cannot use as a base (A encodes as
; the direct form), so it moves to B first.
; CHECK-LABEL: field:
; CHECK:       XAB
; CHECK-NEXT:  INR (B),2,0
; CHECK-NEXT:  CLR (B),4,9
; CHECK-NEXT:  RSR
define void @field(ptr %p) nounwind {
  %b = getelementptr i8, ptr %p, i16 2
  %v = load i16, ptr %b
  %n = add i16 %v, 1
  store i16 %n, ptr %b
  %c = getelementptr i8, ptr %p, i16 4
  store i16 9, ptr %c
  ret void
}

; A local: the stack slot. -O0 folds no load, but the CLR still applies.
; CHECK-LABEL: local:
; CHECK:       CLR (S),0,5
; CHECK-NEXT:  INR (S),0,0
; O0-LABEL:    local:
; O0:          CLR (S),0,5
; O0-NEXT:     LDA (S)
; O0-NEXT:     INA
; O0-NEXT:     STA (S)
define void @local() nounwind {
  %x = alloca i16, align 1
  store volatile i16 5, ptr %x
  %v = load volatile i16, ptr %x
  %n = add i16 %v, 1
  store volatile i16 %n, ptr %x
  ret void
}

; The sum is also returned, so it is computed in a register and stored.
; CHECK-LABEL: pre_inc:
; CHECK:       LDA (g)
; CHECK-NEXT:  INA
; CHECK-NEXT:  STA (g)
; CHECK-NEXT:  RSR
define i16 @pre_inc() nounwind {
  %v = load i16, ptr @g
  %n = add i16 %v, 1
  store i16 %n, ptr @g
  ret i16 %n
}

; One constant for two stores: CLR once, then a store of the register each.
; CHECK-LABEL: shared:
; CHECK:       CLR A,3
; CHECK-NEXT:  STA (g)
; CHECK-NEXT:  STA (h+2)
define void @shared() nounwind {
  store i16 3, ptr @g
  %p = getelementptr i16, ptr @h, i16 1
  store i16 3, ptr %p
  ret void
}

; 0 is CLA and a store: one byte smaller than CLR (g),0.
; CHECK-LABEL: zero:
; CHECK:       CLA
; CHECK-NEXT:  STA (g)
define void @zero() nounwind {
  store i16 0, ptr @g
  ret void
}
