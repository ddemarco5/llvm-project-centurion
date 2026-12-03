; RUN: llc -mtriple=cpu6 -O2 -verify-machineinstrs < %s | FileCheck %s

; Allocation order (GPR's AltOrders): A, B, the caller-saved C, then Z, Y,
; X. A function optimized for size takes X, Y, Z after C instead, for X's
; one-byte forms (here the post-increment load LDX_I) and the single STK X,5.
; A callee-saved register costs an STK and a POP, so C comes first.

; The pointer moves to C; the loaded word needs a fourth register, Z.
; CHECK-LABEL: four:
; CHECK:       STK Z,1
; CHECK-NEXT:  XFR A,C
; CHECK:       XFR (C),Z,0
; CHECK:       POP Z,1
define i16 @four(ptr %p, i16 %n) nounwind {
entry:
  br label %l
l:
  %pp = phi ptr [ %p, %entry ], [ %p1, %l ]
  %k = phi i16 [ %n, %entry ], [ %k1, %l ]
  %s = phi i16 [ 0, %entry ], [ %s1, %l ]
  %v = load i16, ptr %pp
  %s1 = xor i16 %s, %v
  %p1 = getelementptr i16, ptr %pp, i16 1
  %k1 = add i16 %k, -1
  %c = icmp ne i16 %k1, 0
  br i1 %c, label %l, label %x
x:
  ret i16 %s1
}

; CHECK-LABEL: four_os:
; CHECK:       STK X,1
; CHECK-NEXT:  XFR A,C
; CHECK:       LDX_I (C)
; CHECK:       POP X,1
define i16 @four_os(ptr %p, i16 %n) nounwind optsize {
entry:
  br label %l
l:
  %pp = phi ptr [ %p, %entry ], [ %p1, %l ]
  %k = phi i16 [ %n, %entry ], [ %k1, %l ]
  %s = phi i16 [ 0, %entry ], [ %s1, %l ]
  %v = load i16, ptr %pp
  %s1 = xor i16 %s, %v
  %p1 = getelementptr i16, ptr %pp, i16 1
  %k1 = add i16 %k, -1
  %c = icmp ne i16 %k1, 0
  br i1 %c, label %l, label %x
x:
  ret i16 %s1
}
