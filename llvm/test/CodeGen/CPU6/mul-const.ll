; RUN: llc -mtriple=cpu6 -O2 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=cpu6 -O0 -verify-machineinstrs < %s | FileCheck %s --check-prefix=O0

; At -O2 a word multiply by a constant that is 2^N + 1 or 2^N - 1 after its
; trailing zeros is shifts and an ADD or SUB (combineMulByConstant): the
; literal MUL is a microcode loop. Other constants, a function optimized for
; size, and -O0 keep the MUL.

; CHECK-LABEL: mul3:
; CHECK-NOT:   MUL
; CHECK:       RSR
; O0-LABEL:    mul3:
; O0:          MUL
define i16 @mul3(i16 %a) {
  %v = mul i16 %a, 3
  ret i16 %v
}

; CHECK-LABEL: mul7:
; CHECK-NOT:   MUL
; CHECK:       SUB
; CHECK:       RSR
define i16 @mul7(i16 %a) {
  %v = mul i16 %a, 7
  ret i16 %v
}

; CHECK-LABEL: mul24:
; CHECK-NOT:   MUL
; CHECK:       RSR
define i16 @mul24(i16 %a) {
  %v = mul i16 %a, 24
  ret i16 %v
}

; CHECK-LABEL: mulm5:
; CHECK-NOT:   MUL
; CHECK:       RSR
define i16 @mulm5(i16 %a) {
  %v = mul i16 %a, -5
  ret i16 %v
}

; CHECK-LABEL: mul100:
; CHECK:       MUL {{[A-Z]}},{{[A-Z]}},100
define i16 @mul100(i16 %a) {
  %v = mul i16 %a, 100
  ret i16 %v
}

; CHECK-LABEL: mul3_os:
; CHECK:       MUL {{[A-Z]}},{{[A-Z]}},3
define i16 @mul3_os(i16 %a) optsize {
  %v = mul i16 %a, 3
  ret i16 %v
}
