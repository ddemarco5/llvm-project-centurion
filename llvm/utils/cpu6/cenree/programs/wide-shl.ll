; Wide left shifts by a run-time count: i64 by 37 (two word moves, then five
; bits), i64 by 3 (bits only), i128 by 70 (four word moves, then six bits) and
; i128 by 17 (one word move, then one bit).
;   image.py wide-shl.ll -o build/cenree/wide-shl
; 0x0123456789ABCDEF << 37 = 0x3579BDE000000000, << 3 = 0x091A2B3C4D5E6F78,
; 0x0123456789ABCDEFFEDCBA9876543210 << 70 = 0xB72EA61D950C84000000000000000000,
;                                    << 17 = 0x8ACF13579BDFFDB97530ECA864200000.
; CENREE-EXPECT: cpu6_result=3579bde000000000091a2b3c4d5e6f78b72ea61d950c840000000000000000008acf13579bdffdb97530eca864200000

target triple = "cpu6"

@a64 = global i64 u0x0123456789ABCDEF
@a128 = global i128 u0x0123456789ABCDEFFEDCBA9876543210
@counts = global [4 x i16] [i16 37, i16 3, i16 70, i16 17]
@cpu6_result = global [48 x i8] zeroinitializer

define void @shl64(i64 %a, i64 %n, ptr %p) noinline nounwind {
  %r = shl i64 %a, %n
  store volatile i64 %r, ptr %p
  ret void
}

define void @shl128(i128 %a, i128 %n, ptr %p) noinline nounwind {
  %r = shl i128 %a, %n
  store volatile i128 %r, ptr %p
  ret void
}

define i16 @main() nounwind {
  %a = load volatile i64, ptr @a64
  %b = load volatile i128, ptr @a128
  %p1 = getelementptr i16, ptr @counts, i16 1
  %p2 = getelementptr i16, ptr @counts, i16 2
  %p3 = getelementptr i16, ptr @counts, i16 3
  %n0 = load volatile i16, ptr @counts
  %n1 = load volatile i16, ptr %p1
  %n2 = load volatile i16, ptr %p2
  %n3 = load volatile i16, ptr %p3
  %m0 = zext i16 %n0 to i64
  %m1 = zext i16 %n1 to i64
  %m2 = zext i16 %n2 to i128
  %m3 = zext i16 %n3 to i128
  %q1 = getelementptr i8, ptr @cpu6_result, i16 8
  %q2 = getelementptr i8, ptr @cpu6_result, i16 16
  %q3 = getelementptr i8, ptr @cpu6_result, i16 32
  call void @shl64(i64 %a, i64 %m0, ptr @cpu6_result)
  call void @shl64(i64 %a, i64 %m1, ptr %q1)
  call void @shl128(i128 %b, i128 %m2, ptr %q2)
  call void @shl128(i128 %b, i128 %m3, ptr %q3)
  ret i16 0
}
