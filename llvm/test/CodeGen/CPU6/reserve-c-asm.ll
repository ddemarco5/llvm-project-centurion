; With +reserve-c an inline asm operand may still name C. The value is moved
; out of C right after the asm, and into C right before it, so C holds nothing
; across other code, where an interrupt would overwrite CL.
;
; RUN: llc -mtriple=cpu6 -O0 -mattr=+reserve-c -verify-machineinstrs < %s \
; RUN:   | FileCheck %s --implicit-check-not='{{[[:space:],(](C|CU|CL)([),]|$)}}'
; RUN: llc -mtriple=cpu6 -O2 -mattr=+reserve-c -verify-machineinstrs < %s \
; RUN:   | FileCheck %s --implicit-check-not='{{[[:space:],(](C|CU|CL)([),]|$)}}'

; CHECK-LABEL: out:
; CHECK:         XFR X,C
; CHECK-NEXT:    #NO_APP
; CHECK-NEXT:    XFR C,{{[ABXYZ]}}
; CHECK:         RSR
define i16 @out(i16 %n) nounwind {
entry:
  %c = call i16 asm sideeffect "XFR X, C", "={C}"()
  br label %l
l:
  %i = phi i16 [ 0, %entry ], [ %i1, %l ]
  %s = phi i16 [ 0, %entry ], [ %s1, %l ]
  %x = xor i16 %c, %i
  call void asm sideeffect "NOP", ""()
  %s1 = add i16 %s, %x
  %i1 = add i16 %i, 1
  %t = icmp ne i16 %i1, %n
  br i1 %t, label %l, label %e
e:
  %r = add i16 %s1, %c
  ret i16 %r
}

; CHECK-LABEL: out_byte:
; CHECK:         XFRB BL,CU
; CHECK-NEXT:    #NO_APP
; CHECK-NEXT:    XFRB CU,{{[ABXYZ][UL]}}
; CHECK:         RSR
define i8 @out_byte(i8 %a) nounwind {
  %c = call i8 asm sideeffect "XFRB BL, CU", "={CU}"()
  call void asm sideeffect "NOP", ""()
  %r = add i8 %c, %a
  ret i8 %r
}

; CHECK-LABEL: in:
; CHECK:         #NO_APP
; CHECK:         XFR {{[ABXYZ]}},C
; CHECK-NEXT:    #APP
; CHECK-NEXT:    XFR C,X
; CHECK:         RSR
define void @in(i16 %a, i16 %b) nounwind {
  %s = add i16 %a, %b
  call void asm sideeffect "NOP", ""()
  call void asm sideeffect "XFR C, X", "{C},~{X}"(i16 %s)
  ret void
}
