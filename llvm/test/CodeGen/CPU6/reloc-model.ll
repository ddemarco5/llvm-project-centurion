; CPU6 has no position-independent code model. Its ELF relocations are
; absolute 16- and 32-bit addresses and an 8-bit PC-relative branch
; displacement, with no GOT or PLT, and ld.lld links one image at a fixed
; address. Every relocation model is therefore compiled as static: a PIC
; request (Zig's default for objects, clang -fPIC) must give the same code
; and sections as -relocation-model=static.
;
; RUN: llc -mtriple=cpu6 -relocation-model=static < %s > %t.static.s
; RUN: llc -mtriple=cpu6 -relocation-model=pic < %s > %t.pic.s
; RUN: llc -mtriple=cpu6 -relocation-model=dynamic-no-pic < %s > %t.dnp.s
; RUN: llc -mtriple=cpu6 -relocation-model=ropi-rwpi < %s > %t.ropi-rwpi.s
; RUN: diff %t.static.s %t.pic.s
; RUN: diff %t.static.s %t.dnp.s
; RUN: diff %t.static.s %t.ropi-rwpi.s
; RUN: FileCheck %s --implicit-check-not='$local' < %t.pic.s

; A constant table of function pointers (code is address space 1) stays
; read-only. Under PIC, LLVM would move it to the writable .data.rel.ro for a
; dynamic loader to fix up.
; CHECK:      .section .rodata,"a",@progbits
; CHECK-NEXT: .globl ops
; CHECK:      ops:
; CHECK-NEXT: .word f0
; CHECK-NEXT: .word f1

@x = dso_local global i16 0
@ops = dso_local constant [2 x ptr addrspace(1)] [ptr addrspace(1) @f0, ptr addrspace(1) @f1]

; A dso_local definition gets no "$local" alias label (checked above with
; --implicit-check-not).
define dso_local i16 @f0(i16 %a) {
  %l = load i16, ptr @x
  %r = add i16 %a, %l
  ret i16 %r
}

define dso_local i16 @f1(i16 %a) {
  %r = mul i16 %a, 3
  ret i16 %r
}

define i16 @call(i16 %i, i16 %a) {
  %p = getelementptr [2 x ptr addrspace(1)], ptr @ops, i16 0, i16 %i
  %f = load ptr addrspace(1), ptr %p
  %r = call i16 %f(i16 %a)
  ret i16 %r
}
