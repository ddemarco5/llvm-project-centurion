; Materialize a constant and return it. RetCC_CPU6 returns i16 in A, and the
; i16 immediate pattern selects XFRimm, which CPU6ShrinkInstrs turns into
; the 3-byte `LDA 42`.
;
; RUN: llc -mtriple=cpu6 -O0 -verify-machineinstrs < %s | FileCheck %s

; CHECK-LABEL: load_imm:
; CHECK-NEXT: # %bb.0:
; CHECK-NEXT: LDA 42
; CHECK-NEXT: RSR
define i16 @load_imm() nounwind {
  ret i16 42
}
