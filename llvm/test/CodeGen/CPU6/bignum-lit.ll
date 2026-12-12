; M, D and ZAD with a literal source byte (bn-lit.s): the byte is sign-extended
; into the 4- or 8-byte destination. An i32 or i64 multiply or signed divide
; by a constant in -128..127 is M or D with the literal; a wider constant
; still goes through a slot. Under optsize a constant store in -128..127 is
; ZAD with the literal; otherwise the word stores stay, which are faster.
;
; RUN: llc -mtriple=cpu6 -O2 -verify-machineinstrs < %s | FileCheck %s

@g = global i32 0
@h = global i64 0

; In place on the global.
; CHECK-LABEL: m32:
; CHECK-NEXT: # %bb.0:
; CHECK-NEXT: M 3,10,(g)
; CHECK-NEXT: RSR
define void @m32() nounwind {
  %v = load i32, ptr @g
  %m = mul i32 %v, 10
  store i32 %m, ptr @g
  ret void
}

; CHECK-LABEL: d32:
; CHECK-NEXT: # %bb.0:
; CHECK-NEXT: D 3,-3,(g)
; CHECK-NEXT: RSR
define void @d32() nounwind {
  %v = load i32, ptr @g
  %m = sdiv i32 %v, -3
  store i32 %m, ptr @g
  ret void
}

; The constant on the left of a multiply.
; CHECK-LABEL: m64:
; CHECK-NEXT: # %bb.0:
; CHECK-NEXT: M 7,100,(h)
; CHECK-NEXT: RSR
define void @m64() nounwind {
  %v = load i64, ptr @h
  %m = mul i64 100, %v
  store i64 %m, ptr @h
  ret void
}

; Another destination: ZAD copies the load there, then M works in place.
; CHECK-LABEL: mcopy:
; CHECK-NEXT: # %bb.0:
; CHECK-NEXT: ZAD 3,3,(g),A
; CHECK-NEXT: M 3,3,A
; CHECK-NEXT: RSR
define void @mcopy(ptr %d) nounwind {
  %v = load i32, ptr @g
  %m = mul i32 %v, 3
  store i32 %m, ptr %d
  ret void
}

; A value no store takes: the operand is stored to a slot and M works there.
; CHECK-LABEL: mval:
; CHECK:      STB (S),2
; CHECK-NEXT: STA (S)
; CHECK-NEXT: ADD S,A,0
; CHECK-NEXT: M 3,-7,A
define i32 @mval(i32 %x) nounwind {
  %m = mul i32 %x, -7
  ret i32 %m
}

; A load is copied to the slot first, so D does not write *p.
; CHECK-LABEL: dload:
; CHECK:      ZAD 3,3,A,B
; CHECK-NEXT: D 3,100,B
define i32 @dload(ptr %p) nounwind {
  %v = load i32, ptr %p
  %m = sdiv i32 %v, 100
  ret i32 %m
}

; 1000 does not fit the literal.
; CHECK-LABEL: big:
; CHECK:      XFR C,1000
; CHECK:      M 3,3,B,A
define i32 @big(i32 %x) nounwind {
  %m = mul i32 %x, 1000
  ret i32 %m
}

; CHECK-LABEL: store32:
; CHECK-NEXT: # %bb.0:
; CHECK-NEXT: LDA -3
; CHECK-NEXT: STA (g+2)
define void @store32() nounwind {
  store i32 -3, ptr @g
  ret void
}

; CHECK-LABEL: store32s:
; CHECK-NEXT: # %bb.0:
; CHECK-NEXT: ZAD 3,-3,(g)
; CHECK-NEXT: RSR
define void @store32s() nounwind optsize {
  store i32 -3, ptr @g
  ret void
}

; CHECK-LABEL: store64s:
; CHECK-NEXT: # %bb.0:
; CHECK-NEXT: ZAD 7,0,(h)
; CHECK-NEXT: RSR
define void @store64s() nounwind optsize {
  store i64 0, ptr @h
  ret void
}

; CHECK-LABEL: storeps:
; CHECK-NEXT: # %bb.0:
; CHECK-NEXT: ZAD 3,9,A
; CHECK-NEXT: RSR
define void @storeps(ptr %p) nounwind optsize {
  store i32 9, ptr %p
  ret void
}

; 300 does not fit the literal.
; CHECK-LABEL: store300s:
; CHECK-NOT:  ZAD
; CHECK:      STA (g+2)
define void @store300s() nounwind optsize {
  store i32 300, ptr @g
  ret void
}

; The byte object sits nearest S and the i32 is 200 bytes further, past a
; signed byte: the indexed literal widens to the 16-bit displacement.
; CHECK-LABEL: far_m32:
; CHECK:      M 3,10,(S),(200)
; CHECK:      RSR
define void @far_m32() nounwind {
  %big = alloca [200 x i8], align 1
  %p = alloca i32, align 1
  store i8 1, ptr %big, align 1
  %v = load i32, ptr %p, align 1
  %m = mul i32 %v, 10
  store i32 %m, ptr %p, align 1
  ret void
}

; CHECK-LABEL: far_d32:
; CHECK:      D 3,-3,(S),(200)
; CHECK:      RSR
define void @far_d32() nounwind {
  %big = alloca [200 x i8], align 1
  %p = alloca i32, align 1
  store i8 1, ptr %big, align 1
  %v = load i32, ptr %p, align 1
  %m = sdiv i32 %v, -3
  store i32 %m, ptr %p, align 1
  ret void
}

declare void @use(ptr)

; CHECK-LABEL: far_store32s:
; CHECK:      ZAD 3,-3,(S),(200)
; CHECK:      RSR
define void @far_store32s() nounwind optsize {
  %big = alloca [200 x i8], align 1
  %p = alloca i32, align 1
  store i8 1, ptr %big, align 1
  store i32 -3, ptr %p, align 1
  call void @use(ptr %big)
  %v = load volatile i32, ptr %p, align 1
  ret void
}
