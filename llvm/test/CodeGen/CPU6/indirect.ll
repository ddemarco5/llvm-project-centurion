; A load of a pointer from a global, then a load, store, call or tail jump
; through it, is one instruction in the ((addr)) form (CPU6ShrinkInstrs
; foldIndirect). The pointer stays in a register when it is used again, or
; when a store between the two might change the global.
;
; RUN: llc -mtriple=cpu6 -O2 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=cpu6 -O0 -verify-machineinstrs < %s | FileCheck %s --check-prefix=O0

@gp = global ptr null
@bp = global ptr null
@fp = global ptr addrspace(1) null
@other = global i16 0

; CHECK-LABEL: load:
; CHECK-NEXT: # %bb.0:
; CHECK-NEXT: LDA ((gp))
; CHECK-NEXT: RSR
; O0-LABEL: load:
; O0-NEXT: # %bb.0:
; O0-NEXT: LDA ((gp))
define i16 @load() nounwind {
  %p = load ptr, ptr @gp
  %v = load i16, ptr %p
  ret i16 %v
}

; Two at once: the second lands in B.
; CHECK-LABEL: load2:
; CHECK-NEXT: # %bb.0:
; CHECK-NEXT: LDB ((gp))
; CHECK-NEXT: LDA ((bp))
; CHECK-NEXT: ADD B,A
define i16 @load2() nounwind {
  %p = load ptr, ptr @gp
  %v = load i16, ptr %p
  %q = load ptr, ptr @bp
  %w = load i16, ptr %q
  %s = add i16 %v, %w
  ret i16 %s
}

; CHECK-LABEL: loadb:
; CHECK-NEXT: # %bb.0:
; CHECK-NEXT: LDAB ((bp))
define i8 @loadb() nounwind {
  %p = load ptr, ptr @bp
  %v = load i8, ptr %p
  ret i8 %v
}

; CHECK-LABEL: store:
; CHECK-NEXT: # %bb.0:
; CHECK-NEXT: STA ((gp))
; CHECK-NEXT: RSR
define void @store(i16 %x) nounwind {
  %p = load ptr, ptr @gp
  store i16 %x, ptr %p
  ret void
}

; CHECK-LABEL: storeb:
; CHECK: STAB ((bp))
; CHECK-NEXT: RSR
define void @storeb(i8 %x) nounwind {
  %p = load ptr, ptr @bp
  store i8 %x, ptr %p
  ret void
}

; CHECK-LABEL: call:
; CHECK-NEXT: # %bb.0:
; CHECK-NEXT: JSR ((fp))
; CHECK-NEXT: INA
; CHECK-NEXT: RSR
define i16 @call(i16 %x) nounwind {
  %f = load ptr addrspace(1), ptr @fp
  %r = call i16 %f(i16 %x)
  %s = add i16 %r, 1
  ret i16 %s
}

; CHECK-LABEL: tail:
; CHECK-NEXT: # %bb.0:
; CHECK-NEXT: JMP ((fp))
; CHECK-NEXT: .Lfunc_end
define i16 @tail(i16 %x) nounwind {
  %f = load ptr addrspace(1), ptr @fp
  %r = tail call i16 %f(i16 %x)
  ret i16 %r
}

; The pointer is read again after the first access: it stays in A.
; CHECK-LABEL: reuse:
; CHECK-NEXT: # %bb.0:
; CHECK-NEXT: LDA (gp)
; CHECK-NEXT: LDB (A)
; CHECK-NOT: ((gp))
; CHECK: RSR
define i16 @reuse() nounwind {
  %p = load ptr, ptr @gp
  %v = load i16, ptr %p
  %q = getelementptr i8, ptr %p, i16 2
  %w = load i16, ptr %q
  %s = add i16 %v, %w
  ret i16 %s
}

; A store between the two may write gp, so the pointer is read before it.
; CHECK-LABEL: between:
; CHECK-NEXT: # %bb.0:
; CHECK-NEXT: LDB (gp)
; CHECK-NEXT: STA (other)
; CHECK-NEXT: LDA (B)
define i16 @between(i16 %x) nounwind {
  %p = load ptr, ptr @gp
  store i16 %x, ptr @other
  %v = load i16, ptr %p
  ret i16 %v
}

; An indirect tail call needs its arguments in A and B and a result that fits
; in A and B: the epilogue may turn the jump back into a call in front of its
; POPs. An i64 result stays a call.
; CHECK-LABEL: wide:
; CHECK: JSR ((fp))
; CHECK: RSR
define i64 @wide(i16 %x) nounwind {
  %f = load ptr addrspace(1), ptr @fp
  %r = tail call i64 %f(i16 %x)
  ret i64 %r
}
