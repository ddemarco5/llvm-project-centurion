; llvm.usub.sat (Zig a -| b). SUB a,b leaves a - b and sets Link when
; nothing was borrowed, so the result is kept on Link and cleared otherwise:
; one SUB (or ADD of -b), BL over the clear, CLR. SUB A,B is SAB and CLR A,0
; is CLA. The object check pins the branch over the clear and the sizes
; CPU6InstrInfo::getInstSizeInBytes reports.
;
; RUN: llc -mtriple=cpu6 -O2 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=cpu6 -O0 -verify-machineinstrs < %s \
; RUN:   | FileCheck %s --check-prefix=O0
; RUN: llc -mtriple=cpu6 -O2 -filetype=obj < %s | llvm-objdump -d - \
; RUN:   | FileCheck %s --check-prefix=OBJ

@g = global i16 0

; a in A, b in B: SAB is B = A - B.
; CHECK-LABEL: usub16:
; CHECK: SAB
; CHECK-NEXT: BL [[L:\.Ltmp[0-9]+]]
; CHECK-NEXT: CLR B,0
; CHECK-NEXT: [[L]]:
; CHECK-NEXT: XFR B,A
; CHECK-NEXT: RSR
; O0-LABEL: usub16:
; O0: SUB B,A
; O0-NEXT: BL [[L:\.Ltmp[0-9]+]]
; O0-NEXT: CLA
; O0-NEXT: [[L]]:
; OBJ-LABEL: <usub16>:
; OBJ-NEXT: {{[0-9a-f]+}}: 59 SAB
; OBJ-NEXT: {{[0-9a-f]+}}: 10 02 BL
; OBJ-NEXT: {{[0-9a-f]+}}: 32 20 CLR B,0
; OBJ-NEXT: {{[0-9a-f]+}}: 55 20 XFR B,A
define i16 @usub16(i16 %a, i16 %b) nounwind {
  %r = call i16 @llvm.usub.sat.i16(i16 %a, i16 %b)
  ret i16 %r
}

; b - a leaves the result in A, where CLR A,0 is CLA.
; CHECK-LABEL: usub16_rev:
; CHECK: SUB B,A
; CHECK-NEXT: BL [[L:\.Ltmp[0-9]+]]
; CHECK-NEXT: CLA
; CHECK-NEXT: [[L]]:
; CHECK-NEXT: RSR
; OBJ-LABEL: <usub16_rev>:
; OBJ-NEXT: {{[0-9a-f]+}}: 51 20 SUB B,A
; OBJ-NEXT: {{[0-9a-f]+}}: 10 01 BL
; OBJ-NEXT: {{[0-9a-f]+}}: 3a CLA
; OBJ-NEXT: {{[0-9a-f]+}}: 09 RSR
define i16 @usub16_rev(i16 %a, i16 %b) nounwind {
  %r = call i16 @llvm.usub.sat.i16(i16 %b, i16 %a)
  ret i16 %r
}

; CHECK-LABEL: usub8:
; CHECK: SABB
; CHECK-NEXT: BL [[L:\.Ltmp[0-9]+]]
; CHECK-NEXT: CLRB BL,0
; CHECK-NEXT: [[L]]:
define i8 @usub8(i8 %a, i8 %b) nounwind {
  %r = call i8 @llvm.usub.sat.i8(i8 %a, i8 %b)
  ret i8 %r
}

; A constant subtracts as ADD of its negation: a + (65536 - C) carries
; exactly when a >= C.
; CHECK-LABEL: usub16_const:
; CHECK: ADD A,A,-5
; CHECK-NEXT: BL [[L:\.Ltmp[0-9]+]]
; CHECK-NEXT: CLA
; CHECK-NEXT: [[L]]:
; CHECK-NEXT: RSR
; OBJ-LABEL: <usub16_const>:
; OBJ-NEXT: {{[0-9a-f]+}}: 50 10 ff fb ADD A,A,-0x5
; OBJ-NEXT: {{[0-9a-f]+}}: 10 01 BL
; OBJ-NEXT: {{[0-9a-f]+}}: 3a CLA
define i16 @usub16_const(i16 %a) nounwind {
  %r = call i16 @llvm.usub.sat.i16(i16 %a, i16 5)
  ret i16 %r
}

; -(-32768) wraps to itself, and a + 0x8000 carries exactly when a >= 0x8000.
; CHECK-LABEL: usub16_min:
; CHECK: ADD A,A,-32768
; CHECK-NEXT: BL
; CHECK-NEXT: CLA
define i16 @usub16_min(i16 %a) nounwind {
  %r = call i16 @llvm.usub.sat.i16(i16 %a, i16 -32768)
  ret i16 %r
}

; There is no ADDB literal: a byte constant goes through a register.
; CHECK-LABEL: usub8_const:
; CHECK: CLRB BL,3
; CHECK-NEXT: SABB
; CHECK-NEXT: BL
; CHECK-NEXT: CLRB BL,0
define i8 @usub8_const(i8 %a) nounwind {
  %r = call i8 @llvm.usub.sat.i8(i8 %a, i8 3)
  ret i8 %r
}

; CHECK-LABEL: usub16_mem:
; CHECK: LDB (g)
; CHECK-NEXT: SUB B,A
; CHECK-NEXT: BL [[L:\.Ltmp[0-9]+]]
; CHECK-NEXT: CLA
; CHECK-NEXT: [[L]]:
; CHECK-NEXT: STA (g)
define void @usub16_mem(i16 %b) nounwind {
  %a = load i16, ptr @g
  %r = call i16 @llvm.usub.sat.i16(i16 %a, i16 %b)
  store i16 %r, ptr @g
  ret void
}
