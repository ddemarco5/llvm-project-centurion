; At -O2, an i32 divide or remainder whose operands both fit in 16 bits takes
; the 16-bit DIV: CodeGenPrepare ORs the high words, and when that is zero
; branches to a DIV, otherwise to the bignum D or DRM (signed) or the library
; call (unsigned). A function optimized for size keeps only the slow path.
;
; RUN: llc -mtriple=cpu6 -O2 -verify-machineinstrs < %s | FileCheck %s

; CHECK-LABEL: sdiv32:
; CHECK:       ORI
; CHECK:       BZ [[FAST:\.LBB[0-9_]+]]
; CHECK:       D 3,3,
; CHECK:       [[FAST]]:
; CHECK-NEXT:  DIV
define i32 @sdiv32(i32 %a, i32 %b) nounwind {
  %q = sdiv i32 %a, %b
  ret i32 %q
}

; CHECK-LABEL: urem32:
; CHECK:       ORI
; CHECK:       BZ [[FAST:\.LBB[0-9_]+]]
; CHECK:       JSR (__umodsi3)
; CHECK:       [[FAST]]:
; CHECK:       DIV
define i32 @urem32(i32 %a, i32 %b) nounwind {
  %r = urem i32 %a, %b
  ret i32 %r
}

; CHECK-LABEL: udiv32_small:
; CHECK-NOT:   DIV
; CHECK:       JSR (__udivsi3)
; CHECK-NOT:   DIV
; CHECK:       RSR
define i32 @udiv32_small(i32 %a, i32 %b) nounwind optsize {
  %q = udiv i32 %a, %b
  ret i32 %q
}
