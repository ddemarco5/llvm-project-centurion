; Shifts by a run-time count: i16 shl by 3, i32 lshr by 13, i64 ashr by 21
; and i32 shl by 1. Each is a one-bit loop that ends on the DCR of its count.
;   image.py var-shift.ll -o build/cenree/var-shift
; 0x8421 << 3 = 0x2108, 0x89ABCDEF >> 13 = 0x00044D5E,
; 0xF123456789ABCDEF >> 21 (arithmetic) = 0xFFFFFF891A2B3C4D,
; 0x89ABCDEF << 1 = 0x13579BDE.
; CENREE-EXPECT: cpu6_result=210800044d5effffff891a2b3c4d13579bde

target triple = "cpu6"

@a16 = global i16 u0x8421
@a32 = global i32 u0x89ABCDEF
@a64 = global i64 u0xF123456789ABCDEF
@counts = global [4 x i16] [i16 3, i16 13, i16 21, i16 1]
@cpu6_result = global [18 x i8] zeroinitializer

define i16 @shl16(i16 %a, i16 %n) noinline nounwind {
  %r = shl i16 %a, %n
  ret i16 %r
}

define i32 @lshr32(i32 %a, i32 %n) noinline nounwind {
  %r = lshr i32 %a, %n
  ret i32 %r
}

define i64 @ashr64(i64 %a, i64 %n) noinline nounwind {
  %r = ashr i64 %a, %n
  ret i64 %r
}

define i32 @shl32(i32 %a, i32 %n) noinline nounwind {
  %r = shl i32 %a, %n
  ret i32 %r
}

define i16 @main() nounwind {
  %a = load volatile i16, ptr @a16
  %b = load volatile i32, ptr @a32
  %c = load volatile i64, ptr @a64
  %p1 = getelementptr i16, ptr @counts, i16 1
  %p2 = getelementptr i16, ptr @counts, i16 2
  %p3 = getelementptr i16, ptr @counts, i16 3
  %n0 = load volatile i16, ptr @counts
  %n1 = load volatile i16, ptr %p1
  %n2 = load volatile i16, ptr %p2
  %n3 = load volatile i16, ptr %p3
  %m1 = zext i16 %n1 to i32
  %m2 = zext i16 %n2 to i64
  %m3 = zext i16 %n3 to i32
  %r0 = call i16 @shl16(i16 %a, i16 %n0)
  %r1 = call i32 @lshr32(i32 %b, i32 %m1)
  %r2 = call i64 @ashr64(i64 %c, i64 %m2)
  %r3 = call i32 @shl32(i32 %b, i32 %m3)
  %q1 = getelementptr i8, ptr @cpu6_result, i16 2
  %q2 = getelementptr i8, ptr @cpu6_result, i16 6
  %q3 = getelementptr i8, ptr @cpu6_result, i16 14
  store volatile i16 %r0, ptr @cpu6_result
  store volatile i32 %r1, ptr %q1
  store volatile i64 %r2, ptr %q2
  store volatile i32 %r3, ptr %q3
  ret i16 0
}
