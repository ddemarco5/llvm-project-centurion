; Carry and borrow between the words of i32 and i64 add and subtract, at
; the edges: a low word that wraps, a constant addend, an increment with and
; without a carry, and a carry or borrow that runs through every word of an
; i64.
;   image.py wide-carry.ll -o build/cenree/wide-carry
; 0x1234FFFF + 0x00010001 = 0x12360000, 0x12340000 - 1 = 0x1233FFFF,
; 0x0000FFF0 + 1000 = 0x000103D8, 0x0001FFFFFFFFFFFF + 1 = 0x0002000000000000,
; 0x0001000000000000 - 1 = 0x0000FFFFFFFFFFFF, 0x1234FFFF + 1 = 0x12350000,
; 0x0000FFF0 + 1 = 0x0000FFF1.
; CENREE-EXPECT: cpu6_result=123600001233ffff000103d800020000000000000000ffffffffffff123500000000fff1

target triple = "cpu6"

@a32 = global i32 u0x1234FFFF
@b32 = global i32 u0x00010001
@c32 = global i32 u0x12340000
@d32 = global i32 u0x0000FFF0
@a64 = global i64 u0x0001FFFFFFFFFFFF
@b64 = global i64 u0x0001000000000000
@one = global i64 1
@cpu6_result = global [36 x i8] zeroinitializer

define i32 @add32(i32 %a, i32 %b) noinline nounwind {
  %r = add i32 %a, %b
  ret i32 %r
}

define i32 @sub32(i32 %a, i32 %b) noinline nounwind {
  %r = sub i32 %a, %b
  ret i32 %r
}

define i32 @addk32(i32 %a) noinline nounwind {
  %r = add i32 %a, 1000
  ret i32 %r
}

define i32 @inc32(i32 %a) noinline nounwind {
  %r = add i32 %a, 1
  ret i32 %r
}

define i64 @add64(i64 %a, i64 %b) noinline nounwind {
  %r = add i64 %a, %b
  ret i64 %r
}

define i64 @sub64(i64 %a, i64 %b) noinline nounwind {
  %r = sub i64 %a, %b
  ret i64 %r
}

define i16 @main() nounwind {
  %a = load volatile i32, ptr @a32
  %b = load volatile i32, ptr @b32
  %c = load volatile i32, ptr @c32
  %d = load volatile i32, ptr @d32
  %e = load volatile i64, ptr @a64
  %f = load volatile i64, ptr @b64
  %one = load volatile i64, ptr @one
  %one32 = trunc i64 %one to i32
  %r0 = call i32 @add32(i32 %a, i32 %b)
  %r1 = call i32 @sub32(i32 %c, i32 %one32)
  %r2 = call i32 @addk32(i32 %d)
  %r3 = call i64 @add64(i64 %e, i64 %one)
  %r4 = call i64 @sub64(i64 %f, i64 %one)
  %r5 = call i32 @inc32(i32 %a)
  %r6 = call i32 @inc32(i32 %d)
  %q1 = getelementptr i8, ptr @cpu6_result, i16 4
  %q2 = getelementptr i8, ptr @cpu6_result, i16 8
  %q3 = getelementptr i8, ptr @cpu6_result, i16 12
  %q4 = getelementptr i8, ptr @cpu6_result, i16 20
  %q5 = getelementptr i8, ptr @cpu6_result, i16 28
  %q6 = getelementptr i8, ptr @cpu6_result, i16 32
  store volatile i32 %r0, ptr @cpu6_result
  store volatile i32 %r1, ptr %q1
  store volatile i32 %r2, ptr %q2
  store volatile i64 %r3, ptr %q3
  store volatile i64 %r4, ptr %q4
  store volatile i32 %r5, ptr %q5
  store volatile i32 %r6, ptr %q6
  ret i16 0
}
