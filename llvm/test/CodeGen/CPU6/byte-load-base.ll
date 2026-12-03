; A byte load whose data register is part of its own pointer, with AL and BL
; both live. The loop keeps the sum in A and the count in B, and loads
; buf[i + 200] into the low byte of the pointer register. The byte needs AL
; or BL, so A is pushed around the load instead of being parked in the
; pointer's low byte, which would change the address first.
;
; RUN: llc -mtriple=cpu6 -O2 -verify-machineinstrs < %s | FileCheck %s

@buf = global [600 x i8] zeroinitializer

; CHECK-LABEL: sumb:
; CHECK:       STK A,1
; CHECK-NEXT:  LDAB ([[P:[XYZ]]]),0
; CHECK-NEXT:  XA[[P]]B
; CHECK-NEXT:  POP A,1
define i16 @sumb(i16 %n) nounwind {
entry:
  %none = icmp eq i16 %n, 0
  br i1 %none, label %done, label %loop

loop:
  %i = phi i16 [ %inc, %loop ], [ 0, %entry ]
  %s = phi i16 [ %sum, %loop ], [ 0, %entry ]
  %p = getelementptr i8, ptr @buf, i16 %i
  %q = getelementptr i8, ptr %p, i16 200
  %b = load i8, ptr %q
  %w = zext i8 %b to i16
  %sum = add i16 %s, %w
  %inc = add nuw i16 %i, 1
  %more = icmp ult i16 %inc, %n
  br i1 %more, label %loop, label %done

done:
  %r = phi i16 [ 0, %entry ], [ %sum, %loop ]
  ret i16 %r
}
