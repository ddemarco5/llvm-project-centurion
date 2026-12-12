; llvm.trap and llvm.ubsantrap are HLT, not a call to abort. HLT below
; level 15 enters level 15, and an RI there resumes after the HLT; trap is
; noreturn, so its HLT ends the block. llvm.debugtrap is HLT as well, but
; the code after it stays reachable.
;
; RUN: llc -mtriple=cpu6 -O2 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=cpu6 -O0 -verify-machineinstrs < %s | FileCheck %s

; CHECK-LABEL: trap:
; CHECK-NOT:   abort
; CHECK:       HLT
define void @trap() nounwind {
  call void @llvm.trap()
  unreachable
}

; CHECK-LABEL: ubsantrap:
; CHECK-NOT:   abort
; CHECK:       HLT
define void @ubsantrap() nounwind {
  call void @llvm.ubsantrap(i8 3)
  unreachable
}

; A bounds check: the failing side is the HLT, the other side returns. -O2
; places the HLT block after the return, -O0 before it.
; CHECK-LABEL: check:
; CHECK-NOT:   abort
; CHECK-DAG:   RSR
; CHECK-DAG:   HLT
define i16 @check(i16 %i, i16 %n) nounwind {
  %ok = icmp ult i16 %i, %n
  br i1 %ok, label %fine, label %bad
bad:
  call void @llvm.trap()
  unreachable
fine:
  ret i16 %i
}

; The store after the breakpoint still happens.
@g = global i16 0
; CHECK-LABEL: debugtrap:
; CHECK-NOT:   abort
; CHECK:       HLT
; CHECK:       (g)
; CHECK:       RSR
define void @debugtrap(i16 %v) nounwind {
  call void @llvm.debugtrap()
  store volatile i16 %v, ptr @g
  ret void
}

declare void @llvm.trap()
declare void @llvm.debugtrap()
declare void @llvm.ubsantrap(i8)
