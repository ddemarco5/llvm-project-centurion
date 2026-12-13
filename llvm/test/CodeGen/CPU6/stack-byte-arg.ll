; An i8 argument past A, B, Y and Z arrives in the low byte of a stack word,
; above the whole frame. It is read with a word load: XFR takes a word
; displacement and reaches it past a 200-byte frame, where the byte load
; LDAB (displacement -128..127) would not.
;
; RUN: llc -mtriple=cpu6 -O0 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=cpu6 -O2 -verify-machineinstrs < %s | FileCheck %s

declare void @use(ptr)

; CHECK-LABEL: far_byte_arg:
; CHECK-NOT: LDAB
; CHECK: XFR (S),{{[A-Z]}},204
; CHECK: RSR
define i8 @far_byte_arg(i16 %a, i16 %b, i16 %c, i16 %d, i8 %e) nounwind {
  %pad = alloca [200 x i8], align 1
  call void @use(ptr %pad)
  ret i8 %e
}

; CHECK-LABEL: near_byte_arg:
; CHECK: LDA (S),2
; CHECK-NEXT: RSR
define i8 @near_byte_arg(i16 %a, i16 %b, i16 %c, i16 %d, i8 %e) nounwind {
  ret i8 %e
}
