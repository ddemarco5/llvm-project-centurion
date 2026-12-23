; The DMA instructions are for inline assembly only. A Hawk read as a driver
; writes it: the setup stays in order ahead of the command write, and the
; "memory" clobber keeps the buffer load after the poll. The object-file run
; parses the text the printer emitted.
;
; RUN: llc -mtriple=cpu6 -O0 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=cpu6 -O2 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=cpu6 -O2 -filetype=obj -o %t.o < %s

@buf = global [400 x i8] zeroinitializer

; CHECK-LABEL: hawk_read:
; CHECK: SDV 0
; CHECK: EAB
; CHECK: SMN AL
; CHECK: SAD {{[ABCXYZ]}}
; CHECK: SCT {{[ABCXYZ]}}
; CHECK: ST{{[AB]}}B (-3768)
; CHECK: LDAB (-3772)
; CHECK: LDAB (buf)
; CHECK: RSR
define i8 @hawk_read(i8 %map) {
  store i8 0, ptr @buf
  call void asm sideeffect "SDV $0", "i"(i16 0)
  call void asm sideeffect "EAB", ""()
  call void asm sideeffect "SMN $0", "{AL}"(i8 %map)
  call void asm sideeffect "SAD $0", "r"(ptr @buf)
  call void asm sideeffect "SCT $0", "r,~{memory}"(i16 -401)
  store volatile i8 0, ptr inttoptr (i16 -3768 to ptr)
  br label %poll
poll:
  %st = load volatile i8, ptr inttoptr (i16 -3772 to ptr)
  %busy = and i8 %st, 1
  %more = icmp ne i8 %busy, 0
  br i1 %more, label %poll, label %done
done:
  call void asm sideeffect "", "~{memory}"()
  %b = load i8, ptr @buf
  ret i8 %b
}

; CHECK-LABEL: readback:
; CHECK: RAD [[AD:[ABCXYZ]]]
; CHECK: RCT [[CT:[ABCXYZ]]]
; CHECK: RSR
define i16 @readback() {
  %a = call i16 asm sideeffect "RAD $0", "=r"()
  %c = call i16 asm sideeffect "RCT $0", "=r"()
  %s = add i16 %a, %c
  ret i16 %s
}

; CHECK-LABEL: map_and_device:
; CHECK: RDV {{[ABCXYZ]}}
; CHECK: DAB
; CHECK: RMN AL
; CHECK: RSR
define i8 @map_and_device(i16 %dev) {
  call void asm sideeffect "RDV $0", "r"(i16 %dev)
  call void asm sideeffect "DAB", ""()
  %m = call i8 asm sideeffect "RMN $0", "={AL}"()
  ret i8 %m
}
