; llvm.uadd.sat (Zig a +| b). ADD sets Link on a carry, so the sum is kept
; when Link is clear and replaced by all ones otherwise: one ADD, BNL over
; the fill, CLR then DCR. ADD A,B is AAB, and CLR A,0 and DCR A,0 are CLA and
; DCA. The pseudo is commutable, so the sum can land in A. The object check
; pins the branch over the fill and the sizes
; CPU6InstrInfo::getInstSizeInBytes reports.
;
; RUN: llc -mtriple=cpu6 -O2 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=cpu6 -O0 -verify-machineinstrs < %s \
; RUN:   | FileCheck %s --check-prefix=O0
; RUN: llc -mtriple=cpu6 -O2 -filetype=obj < %s | llvm-objdump -d - \
; RUN:   | FileCheck %s --check-prefix=OBJ

@g = global i16 0

; CHECK-LABEL: uadd16:
; CHECK: ADD B,A
; CHECK-NEXT: BNL [[L:\.Ltmp[0-9]+]]
; CHECK-NEXT: CLA
; CHECK-NEXT: DCA
; CHECK-NEXT: [[L]]:
; CHECK-NEXT: RSR
; O0-LABEL: uadd16:
; O0: ADD {{[A-Z]}},{{[A-Z]}}
; O0-NEXT: BNL [[L:\.Ltmp[0-9]+]]
; O0-NEXT: CL
; O0-NEXT: DC
; O0-NEXT: [[L]]:
; OBJ-LABEL: <uadd16>:
; OBJ-NEXT: {{[0-9a-f]+}}: 50 20 ADD B,A
; OBJ-NEXT: {{[0-9a-f]+}}: 11 02 BNL
; OBJ-NEXT: {{[0-9a-f]+}}: 3a CLA
; OBJ-NEXT: {{[0-9a-f]+}}: 39 DCA
; OBJ-NEXT: {{[0-9a-f]+}}: 09 RSR
define i16 @uadd16(i16 %a, i16 %b) nounwind {
  %r = call i16 @llvm.uadd.sat.i16(i16 %a, i16 %b)
  ret i16 %r
}

; CHECK-LABEL: uadd8:
; CHECK: ADDB BL,AL
; CHECK-NEXT: BNL [[L:\.Ltmp[0-9]+]]
; CHECK-NEXT: CLAB
; CHECK-NEXT: DCAB
; CHECK-NEXT: [[L]]:
define i8 @uadd8(i8 %a, i8 %b) nounwind {
  %r = call i8 @llvm.uadd.sat.i8(i8 %a, i8 %b)
  ret i8 %r
}

; CHECK-LABEL: uadd16_const:
; CHECK: ADD A,A,5
; CHECK-NEXT: BNL [[L:\.Ltmp[0-9]+]]
; CHECK-NEXT: CLA
; CHECK-NEXT: DCA
; CHECK-NEXT: [[L]]:
; CHECK-NEXT: RSR
; OBJ-LABEL: <uadd16_const>:
; OBJ-NEXT: {{[0-9a-f]+}}: 50 10 00 05 ADD A,A,0x5
; OBJ-NEXT: {{[0-9a-f]+}}: 11 02 BNL
; OBJ-NEXT: {{[0-9a-f]+}}: 3a CLA
; OBJ-NEXT: {{[0-9a-f]+}}: 39 DCA
define i16 @uadd16_const(i16 %a) nounwind {
  %r = call i16 @llvm.uadd.sat.i16(i16 %a, i16 5)
  ret i16 %r
}

; Away from A the fill is CLR and DCR, two bytes each: the branch skips 4.
; CHECK-LABEL: uadd16_mem:
; CHECK: LDB (g)
; CHECK-NEXT: AAB
; CHECK-NEXT: BNL [[L:\.Ltmp[0-9]+]]
; CHECK-NEXT: CLR B,0
; CHECK-NEXT: DCR B,0
; CHECK-NEXT: [[L]]:
; CHECK-NEXT: STB (g)
; OBJ-LABEL: <uadd16_mem>:
; OBJ: {{[0-9a-f]+}}: 58 AAB
; OBJ-NEXT: {{[0-9a-f]+}}: 11 04 BNL
; OBJ-NEXT: {{[0-9a-f]+}}: 32 20 CLR B,0
; OBJ-NEXT: {{[0-9a-f]+}}: 31 20 DCR B,0
define void @uadd16_mem(i16 %b) nounwind {
  %a = load i16, ptr @g
  %r = call i16 @llvm.uadd.sat.i16(i16 %a, i16 %b)
  store i16 %r, ptr @g
  ret void
}

; There is no ADDB literal: a byte constant goes through a register.
; CHECK-LABEL: uadd8_const:
; CHECK: CLRB BL,3
; CHECK-NEXT: AABB
; CHECK-NEXT: BNL
; CHECK-NEXT: CLRB BL,0
; CHECK-NEXT: DCRB BL,0
define i8 @uadd8_const(i8 %a) nounwind {
  %r = call i8 @llvm.uadd.sat.i8(i8 %a, i8 3)
  ret i8 %r
}
