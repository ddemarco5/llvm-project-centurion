; RUN: llc -mtriple=cpu6 -filetype=obj < %s -o %t.o
; RUN: llvm-readobj -S %t.o | FileCheck %s

; CPU6 instructions have no alignment, so compiled code starts .text
; byte-aligned too. A link then puts one object's code straight after
; another's with no zero bytes (HLT) between them.

; CHECK:      Name: .text (
; CHECK:      AddressAlignment: 1{{$}}

define void @f() nounwind {
  ret void
}
