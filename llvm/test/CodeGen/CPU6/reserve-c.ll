; +reserve-c (clang -ffixed-c): nothing the compiler generates names C, CU or
; CL. An interrupt writes the interrupted level's flags and page map over CL,
; and RI takes the level it returns to from CU.
;
; RUN: llc -mtriple=cpu6 -O0 -mattr=+reserve-c -verify-machineinstrs < %s \
; RUN:   | FileCheck %s --check-prefix=ALL \
; RUN:       --implicit-check-not='{{[[:space:],(](C|CU|CL)([),]|$)}}' \
; RUN:       --implicit-check-not='_C{{[[:space:]]}}'
; RUN: llc -mtriple=cpu6 -O2 -mattr=+reserve-c -verify-machineinstrs < %s \
; RUN:   | FileCheck %s --check-prefixes=ALL,RESERVE \
; RUN:       --implicit-check-not='{{[[:space:],(](C|CU|CL)([),]|$)}}' \
; RUN:       --implicit-check-not='_C{{[[:space:]]}}'
;
; The feature is off by default, and a function's own features decide: an LTO
; link mixes functions built with and without it.
; RUN: llc -mtriple=cpu6 -O2 -verify-machineinstrs < %s \
; RUN:   | FileCheck %s --check-prefix=DEFAULT
;
; The custom inserters, bignums, spills and byte lowering, by way of the tests
; that cover them.
; RUN: llc -mtriple=cpu6 -O2 -mattr=+reserve-c -verify-machineinstrs < %S/bignum.ll \
; RUN:   | FileCheck %s --check-prefix=OTHER \
; RUN:       --implicit-check-not='{{[[:space:],(](C|CU|CL)([),]|$)}}'
; RUN: llc -mtriple=cpu6 -O2 -mattr=+reserve-c -verify-machineinstrs < %S/memcmp.ll \
; RUN:   | FileCheck %s --check-prefix=OTHER \
; RUN:       --implicit-check-not='{{[[:space:],(](C|CU|CL)([),]|$)}}'
; RUN: llc -mtriple=cpu6 -O2 -mattr=+reserve-c -verify-machineinstrs < %S/wide-shift.ll \
; RUN:   | FileCheck %s --check-prefix=OTHER \
; RUN:       --implicit-check-not='{{[[:space:],(](C|CU|CL)([),]|$)}}'
; RUN: llc -mtriple=cpu6 -O2 -mattr=+reserve-c -verify-machineinstrs < %S/spill.ll \
; RUN:   | FileCheck %s --check-prefix=OTHER \
; RUN:       --implicit-check-not='{{[[:space:],(](C|CU|CL)([),]|$)}}'
; RUN: llc -mtriple=cpu6 -O2 -mattr=+reserve-c -verify-machineinstrs < %S/byte-mul.ll \
; RUN:   | FileCheck %s --check-prefix=OTHER \
; RUN:       --implicit-check-not='{{[[:space:],(](C|CU|CL)([),]|$)}}'

; OTHER: RSR

; The pointer goes to a callee-saved register instead of C.
; ALL-LABEL:     four:
; DEFAULT-LABEL: four:
; DEFAULT:         XFR A,C
; RESERVE:         STK
; RESERVE:         POP
define i16 @four(ptr %p, i16 %n) nounwind {
entry:
  br label %l
l:
  %pp = phi ptr [ %p, %entry ], [ %p1, %l ]
  %k = phi i16 [ %n, %entry ], [ %k1, %l ]
  %s = phi i16 [ 0, %entry ], [ %s1, %l ]
  %v = load i16, ptr %pp
  %s1 = xor i16 %s, %v
  %p1 = getelementptr i16, ptr %pp, i16 1
  %k1 = add i16 %k, -1
  %c = icmp ne i16 %k1, 0
  br i1 %c, label %l, label %x
x:
  ret i16 %s1
}

; The same function, reserving C by itself.
; ALL-LABEL:     four_attr:
; DEFAULT-LABEL: four_attr:
; DEFAULT-NOT:     {{[[:space:],(]}}C{{[),]|$}}
; DEFAULT:         RSR
define i16 @four_attr(ptr %p, i16 %n) nounwind "target-features"="+reserve-c" {
entry:
  br label %l
l:
  %pp = phi ptr [ %p, %entry ], [ %p1, %l ]
  %k = phi i16 [ %n, %entry ], [ %k1, %l ]
  %s = phi i16 [ 0, %entry ], [ %s1, %l ]
  %v = load i16, ptr %pp
  %s1 = xor i16 %s, %v
  %p1 = getelementptr i16, ptr %pp, i16 1
  %k1 = add i16 %k, -1
  %c = icmp ne i16 %k1, 0
  br i1 %c, label %l, label %x
x:
  ret i16 %s1
}

; Interrupts on around work that needs more values than registers.
; ALL-LABEL: busy:
; ALL:         EI
; ALL:         DI
define i16 @busy(i16 %a, i16 %b, i16 %c, i16 %d, ptr %p) nounwind {
  call void asm sideeffect "EI", ""()
  %e = load volatile i16, ptr %p
  %f = load volatile i16, ptr %p
  %g = load volatile i8, ptr %p
  %h = load volatile i8, ptr %p
  %gh = mul i8 %g, %h
  store volatile i8 %gh, ptr %p
  %ab = mul i16 %a, %b
  %cd = udiv i16 %c, %d
  %ef = xor i16 %e, %f
  %1 = add i16 %ab, %cd
  %2 = add i16 %1, %ef
  %3 = add i16 %2, %a
  %4 = xor i16 %3, %b
  %5 = add i16 %4, %c
  %6 = xor i16 %5, %d
  %7 = add i16 %6, %e
  call void asm sideeffect "DI", ""()
  ret i16 %7
}
