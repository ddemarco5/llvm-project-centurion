; RUN: llc -mtriple=cpu6 -O2 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=cpu6 -O0 -verify-machineinstrs < %s -o /dev/null

; A bignum multiply, divide or remainder whose value is not stored reads a
; load operand at the load's own address. A store to those bytes after the
; load must still come after that read. It used to be free to run first, and
; the instruction then read the stored value (here 0).

; CHECK-LABEL: mul_clobber:
; CHECK-NOT:   (A)
; CHECK:       ZAD 3,3,A,
; CHECK:       M 3,3,
; CHECK:       STR [[Z:[A-Z]+]],(A),2
; CHECK-NEXT:  STR [[Z]],(A),0
define i32 @mul_clobber(ptr %p, i32 %b) nounwind {
  %a = load i32, ptr %p
  store i32 0, ptr %p
  %m = mul i32 %a, %b
  ret i32 %m
}

; Both operands loads, the store to the left one.
; CHECK-LABEL: mul_loads_clobber:
; CHECK-NOT:   (A)
; CHECK:       ZAD 3,3,A,[[T:[A-Z]+]]
; CHECK-NEXT:  M 3,3,B,[[T]]
; CHECK:       STR [[Z:[A-Z]+]],(A),2
; CHECK-NEXT:  STR [[Z]],(A),0
define i32 @mul_loads_clobber(ptr %p, ptr %q) nounwind {
  %a = load i32, ptr %p
  %b = load i32, ptr %q
  store i32 0, ptr %p
  %m = mul i32 %a, %b
  ret i32 %m
}

; CHECK-LABEL: sdiv64_clobber:
; CHECK-NOT:   (A)
; CHECK:       ZAD 7,7,A,
; CHECK:       D 7,7,
; CHECK:       STR [[Z:[A-Z]+]],(A),6
define i64 @sdiv64_clobber(ptr %p, i64 %b) nounwind {
  %a = load i64, ptr %p
  store i64 0, ptr %p
  %m = sdiv i64 %a, %b
  ret i64 %m
}

; The store is to the divisor, which DRM reads in place. optsize keeps the
; i32 remainder a DRM: at -O2 CodeGenPrepare otherwise adds a 16-bit bypass
; (div-bypass.ll) in front of it.
; CHECK-LABEL: srem_clobber:
; CHECK-NOT:   (B)
; CHECK:       DRM 3,3,B,
; CHECK:       STR [[Z:[A-Z]+]],(B),2
; CHECK-NEXT:  STR [[Z]],(B),0
define i32 @srem_clobber(ptr %p, ptr %q) nounwind optsize {
  %a = load i32, ptr %p
  %b = load i32, ptr %q
  store i32 0, ptr %q
  %m = srem i32 %a, %b
  ret i32 %m
}

; CHECK-LABEL: add128_clobber:
; CHECK-NOT:   (A)
; CHECK:       ZAD 15,15,A,[[T:[A-Z]+]]
; CHECK-NEXT:  BNA 15,15,B,[[T]]
; CHECK:       STR [[Z:[A-Z]+]],(A),14
define void @add128_clobber(ptr %p, ptr %q, ptr %r) nounwind {
  %a = load i128, ptr %p
  %b = load i128, ptr %q
  store i128 0, ptr %p
  %m = add i128 %a, %b
  %t = trunc i128 %m to i16
  store i16 %t, ptr %r
  ret void
}

; The other operand is a call made after the load. Ordering the call after
; the multiply would be a cycle, so the load is a snapshot taken before the
; call, and the store may then go anywhere after it.
declare i32 @f()

; CHECK-LABEL: mul_call:
; CHECK:       XFR ([[P:[A-Z]]]),{{[A-Z]+}},0
; CHECK:       JSR (f)
; CHECK:       STR {{[A-Z]+}},([[P]]),0
; CHECK:       M 3,3,
define i32 @mul_call(ptr %p) nounwind {
  %a = load i32, ptr %p
  %c = call i32 @f()
  store i32 0, ptr %p
  %m = mul i32 %a, %c
  ret i32 %m
}
