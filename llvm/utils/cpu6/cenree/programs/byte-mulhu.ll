; i8 mulhu: both bytes zero-extended, the word MUL, and SRR by 8. A direct
; mulhu and the magic multiply of an i8 remainder by 10 (mulhu by 0xCD).
;   image.py byte-mulhu.ll -o build/cenree/byte-mulhu
; (255 * 200) >> 8 = 0xC7, 171 % 10 = 1, 255 % 10 = 5, (7 * 171) >> 8 = 4.
; CENREE-EXPECT: cpu6_result=c7010504

target triple = "cpu6"

@in = global [4 x i8] c"\FF\C8\07\AB"
@cpu6_status = global i16 0
@cpu6_result = global [4 x i8] zeroinitializer

define i8 @mulhu_rr(i8 %a, i8 %b) noinline nounwind {
  %za = zext i8 %a to i16
  %zb = zext i8 %b to i16
  %p = mul i16 %za, %zb
  %s = lshr i16 %p, 8
  %r = trunc i16 %s to i8
  ret i8 %r
}

define i8 @rem10(i8 %n) noinline nounwind {
  %r = urem i8 %n, 10
  ret i8 %r
}

define i16 @main() nounwind {
  %p0 = getelementptr [4 x i8], ptr @in, i16 0, i16 0
  %p1 = getelementptr [4 x i8], ptr @in, i16 0, i16 1
  %p2 = getelementptr [4 x i8], ptr @in, i16 0, i16 2
  %p3 = getelementptr [4 x i8], ptr @in, i16 0, i16 3
  %a = load volatile i8, ptr %p0
  %b = load volatile i8, ptr %p1
  %c = load volatile i8, ptr %p2
  %d = load volatile i8, ptr %p3
  %r0 = call i8 @mulhu_rr(i8 %a, i8 %b)
  %r1 = call i8 @rem10(i8 %d)
  %r2 = call i8 @rem10(i8 %a)
  %r3 = call i8 @mulhu_rr(i8 %c, i8 %d)
  %q0 = getelementptr [4 x i8], ptr @cpu6_result, i16 0, i16 0
  %q1 = getelementptr [4 x i8], ptr @cpu6_result, i16 0, i16 1
  %q2 = getelementptr [4 x i8], ptr @cpu6_result, i16 0, i16 2
  %q3 = getelementptr [4 x i8], ptr @cpu6_result, i16 0, i16 3
  store volatile i8 %r0, ptr %q0
  store volatile i8 %r1, ptr %q1
  store volatile i8 %r2, ptr %q2
  store volatile i8 %r3, ptr %q3
  %ok0 = icmp eq i8 %r0, -57
  %ok1 = icmp eq i8 %r1, 1
  %ok2 = icmp eq i8 %r2, 5
  %ok3 = icmp eq i8 %r3, 4
  %ok01 = and i1 %ok0, %ok1
  %ok23 = and i1 %ok2, %ok3
  %ok = and i1 %ok01, %ok23
  %st = select i1 %ok, i16 24589, i16 47824
  store volatile i16 %st, ptr @cpu6_status
  ret i16 0
}
