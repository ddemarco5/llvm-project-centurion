; llvm.returnaddress and llvm.frameaddress. JSR leaves the return address
; in X. Without a frame pointer it is a copy of X taken on entry. With one
; (a variable-sized alloca or a realigned frame) the prologue pushes X and
; then sets X to S, so the return address is the word at (X). Deeper levels
; and the frame address are 0: no frame chain links one frame to the next.
;
; RUN: llc -mtriple=cpu6 -O0 -verify-machineinstrs < %s \
; RUN:   | FileCheck %s --check-prefixes=CHECK,O0
; RUN: llc -mtriple=cpu6 -O2 -verify-machineinstrs < %s \
; RUN:   | FileCheck %s --check-prefixes=CHECK,O2

declare void @use(ptr)
declare void @use16(i16)

; CHECK-LABEL: ra0:
; CHECK: XFR X,A
; CHECK-NEXT: RSR
define ptr @ra0() nounwind {
  %r = call ptr @llvm.returnaddress(i32 0)
  ret ptr %r
}

; CHECK-LABEL: ra1:
; CHECK: CLA
; CHECK-NEXT: RSR
define ptr @ra1() nounwind {
  %r = call ptr @llvm.returnaddress(i32 1)
  ret ptr %r
}

; CHECK-LABEL: fa0:
; CHECK: CLA
; CHECK-NEXT: RSR
define ptr @fa0() nounwind {
  %r = call ptr @llvm.frameaddress.p0(i32 0)
  ret ptr %r
}

; X is callee-saved, so it still holds the return address after a call.
; CHECK-LABEL: ra_call:
; O2: XFR X,A
; O2-NEXT: JSR (use)
; O2-NEXT: XFR X,A
; O2-NEXT: JSR (use)
; O2-NEXT: RSR
; O0: XFR X,A
; O0: JSR (use)
; O0: JSR (use)
define void @ra_call() nounwind {
  %r = call ptr @llvm.returnaddress(i32 0)
  call void @use(ptr %r)
  call void @use(ptr %r)
  ret void
}

; Only the entry block has X's incoming value for certain. At -O0 the copy
; is spilled there.
; CHECK-LABEL: ra_late:
; O0: STX (S)
; O0: BNZ
; O2: BZ .LBB4_2
; O2: .LBB4_2:
; O2-NEXT: XFR X,A
; O2-NEXT: JSR (use)
define void @ra_late(i16 %n) nounwind {
entry:
  %c = icmp eq i16 %n, 0
  br i1 %c, label %a, label %b
a:
  %r = call ptr @llvm.returnaddress(i32 0)
  call void @use(ptr %r)
  ret void
b:
  call void @use16(i16 %n)
  ret void
}

; The frame pointer replaces X. The pushed X is the lowest callee-saved
; slot, and X points at it.
; CHECK-LABEL: ra_vla:
; CHECK: STK X,1
; CHECK-NEXT: XFR S,X
; CHECK: JSR (use)
; CHECK-NEXT: LDA (X)
; CHECK-NEXT: JSR (use)
; CHECK-NEXT: XFR X,S
; CHECK-NEXT: POP X,1
define void @ra_vla(i16 %n) nounwind {
  %p = alloca i8, i16 %n
  call void @use(ptr %p)
  %r = call ptr @llvm.returnaddress(i32 0)
  call void @use(ptr %r)
  ret void
}

; At -O2 Y and Z are pushed too, and X's slot is still the one at (X).
; CHECK-LABEL: ra_vla_saves:
; O2: STK X,5
; O0: STK X,1
; CHECK-NEXT: XFR S,X
; CHECK: LDA (X)
; CHECK-NEXT: JSR (use)
; O2: POP X,5
; O0: POP X,1
define void @ra_vla_saves(i16 %n, i16 %a, i16 %b) nounwind {
  %p = alloca i8, i16 %n
  call void @use(ptr %p)
  %r = call ptr @llvm.returnaddress(i32 0)
  call void @use(ptr %r)
  call void @use16(i16 %a)
  call void @use16(i16 %b)
  call void @use16(i16 %n)
  ret void
}

; CHECK-LABEL: ra_align:
; CHECK: STK X,1
; CHECK-NEXT: XFR S,X
; CHECK: AND S,S,-4
; CHECK: LDA (X)
define void @ra_align() nounwind {
  %p = alloca i32, align 4
  call void @use(ptr %p)
  %r = call ptr @llvm.returnaddress(i32 0)
  call void @use(ptr %r)
  ret void
}

; The shape of Zig's panic helpers: noreturn, so nothing is saved.
; CHECK-LABEL: ra_noreturn:
; CHECK: XFR X,A
; CHECK-NEXT: JSR (use)
define void @ra_noreturn() noreturn nounwind {
  %r = call ptr @llvm.returnaddress(i32 0)
  call void @use(ptr %r)
  unreachable
}
