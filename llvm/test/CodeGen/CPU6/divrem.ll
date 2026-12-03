; DIV's 32-bit result is remainder:quotient. An i16 quotient is the low
; half, written by DIVB or DIVimmLo. An i16 remainder is the high half: with
; destination A, DIV divides A alone and writes the remainder to A and the
; quotient to B, so a urem is one DIV (DIVA, or the literal form for a
; constant divisor), and so is a udiv and urem pair. There is no byte divide.
;
; An i8 quotient or remainder is promoted to i16.
; Signed i16 quotient and remainder are custom-lowered onto the same DIV.
; The magnitude is an unsigned negate, so the sign bit still fits.
;
; RUN: llc -mtriple=cpu6 -O0 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=cpu6 -O2 -verify-machineinstrs < %s | FileCheck %s

; CHECK-LABEL: urem16:
; CHECK:      DIV B,A
; CHECK-NEXT: RSR
define i16 @urem16(i16 %n, i16 %d) nounwind {
  %r = urem i16 %n, %d
  ret i16 %r
}

; CHECK-LABEL: urem8:
; CHECK-NOT:  MUL
; CHECK:      DIV B,A
; CHECK-NEXT: RSR
define i8 @urem8(i8 %n, i8 %d) nounwind {
  %r = urem i8 %n, %d
  ret i8 %r
}

; CHECK-LABEL: srem16:
; CHECK-NOT:  MUL
; CHECK:      DIV
; CHECK-NOT:  MUL
; CHECK:      RSR
define i16 @srem16(i16 %n, i16 %d) nounwind {
  %r = srem i16 %n, %d
  ret i16 %r
}

; CHECK-LABEL: urem16_10:
; CHECK:      DIV A,A,10
; CHECK-NEXT: RSR
define i16 @urem16_10(i16 %n) nounwind {
  %r = urem i16 %n, 10
  ret i16 %r
}

; A quotient and a remainder of the same operands are one udivrem: a single
; DIV leaves the quotient in B and the remainder in A.
; CHECK-LABEL: udivrem16:
; CHECK:      DIV
; CHECK-NOT:  DIV
; CHECK:      RSR
define i16 @udivrem16(i16 %n, i16 %d, ptr %q) nounwind {
  %quot = udiv i16 %n, %d
  %rem = urem i16 %n, %d
  store i16 %quot, ptr %q
  ret i16 %rem
}

; CHECK-LABEL: sdiv16:
; CHECK:    DIV
; CHECK:    RSR
define i16 @sdiv16(i16 %n, i16 %d) nounwind {
  %q = sdiv i16 %n, %d
  ret i16 %q
}

; CHECK-LABEL: udiv8:
; CHECK:    DIV
; CHECK:    RSR
define i8 @udiv8(i8 %n, i8 %d) nounwind {
  %q = udiv i8 %n, %d
  ret i8 %q
}
