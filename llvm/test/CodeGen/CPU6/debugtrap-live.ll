; llvm.debugtrap is HLT. Level 15 returns to the instruction after it, but the
; HLT has written the flags and page map over CL. Nothing may stay in C or CL
; across it. CU, the other registers and the flags survive.
;
; RUN: llc -mtriple=cpu6 -O2 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=cpu6 -O0 -verify-machineinstrs < %s \
; RUN:   | FileCheck %s --check-prefix=O0
; RUN: llc -mtriple=cpu6 -O2 -stop-after=finalize-isel < %s \
; RUN:   | FileCheck %s --check-prefix=MIR

declare void @llvm.debugtrap()

; A, B and Y hold the arguments, so the sum would go in C. It takes a
; callee-saved register instead; -O0 spills C around the HLT.
; MIR-LABEL: name: live
; MIR:         HLTdebug implicit-def dead $rcl
; CHECK-LABEL: live:
; CHECK:         STK Z,1
; CHECK:         ADD A,Z
; CHECK-NEXT:    HLT
; CHECK-NEXT:    ORE B,Z
; CHECK:         POP Z,1
; CHECK:         RSR
; O0-LABEL:    live:
; O0:            STR C,(S),2
; O0-NEXT:       HLT
; O0-NEXT:       XFR (S),C,2
; O0:            RSR
define i16 @live(i16 %a, i16 %b, ptr %p) nounwind {
  %x = load volatile i16, ptr %p
  %s = add i16 %x, %a
  call void @llvm.debugtrap()
  %t = xor i16 %s, %b
  store volatile i16 %a, ptr %p
  ret i16 %t
}

; C is still free on either side of the HLT.
; CHECK-LABEL: dead:
; CHECK-NOT:     STK
; CHECK:         ADD A,C
; CHECK:         HLT
; CHECK-NOT:     POP
; CHECK:         RSR
define i16 @dead(i16 %a, i16 %b, ptr %p) nounwind {
  %x = load volatile i16, ptr %p
  %s = add i16 %x, %a
  %t = xor i16 %s, %b
  store volatile i16 %t, ptr %p
  call void @llvm.debugtrap()
  ret i16 %a
}
