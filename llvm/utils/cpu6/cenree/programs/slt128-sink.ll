; Phase 2.5: a flag-test branch has no side effects, so MachineSink can move
; each word load of an i128 compare down to the compare that uses it instead
; of loading all sixteen words first and spilling them. slt128 is the
; bignum.ll function of that name; the cases differ in the sign word, a
; middle word, the low word, and not at all.
; CENREE-EXPECT: cpu6_result=0100010001000100

@src128 = global i128 1
@dst128 = global i128 2
@cpu6_status = global i16 0
@cpu6_result = global [8 x i8] zeroinitializer

define i1 @slt128() noinline nounwind {
  %a = load i128, ptr @src128, align 1
  %b = load i128, ptr @dst128, align 1
  %c = icmp slt i128 %a, %b
  ret i1 %c
}

define void @check(i128 %a, i128 %b, i32 %i) noinline nounwind {
  store volatile i128 %a, ptr @src128, align 1
  store volatile i128 %b, ptr @dst128, align 1
  %r = call i1 @slt128()
  %byte = zext i1 %r to i8
  %p = getelementptr [8 x i8], ptr @cpu6_result, i32 0, i32 %i
  store volatile i8 %byte, ptr %p, align 1
  ret void
}

define i16 @main() nounwind {
  ; -1 < 0
  call void @check(i128 -1, i128 0, i32 0)
  ; 0 < -1 is false
  call void @check(i128 0, i128 -1, i32 1)
  ; 2^100 < 2^100 + 1: only the low word differs
  call void @check(i128 1267650600228229401496703205376,
                   i128 1267650600228229401496703205377, i32 2)
  ; equal
  call void @check(i128 1267650600228229401496703205376,
                   i128 1267650600228229401496703205376, i32 3)
  ; -2^100 < -2^64: a middle word decides
  call void @check(i128 -1267650600228229401496703205376,
                   i128 -18446744073709551616, i32 4)
  ; 2^64 < 2^63 is false: word 4 against word 3
  call void @check(i128 18446744073709551616, i128 9223372036854775808,
                   i32 5)
  ; the most negative value is below everything
  call void @check(i128 -170141183460469231731687303715884105728,
                   i128 170141183460469231731687303715884105727, i32 6)
  ; and nothing is below it
  call void @check(i128 0, i128 -170141183460469231731687303715884105728,
                   i32 7)
  %r = load volatile i64, ptr @cpu6_result, align 1
  %ok = icmp eq i64 %r, 72058693566333184
  %s = select i1 %ok, i16 24589, i16 47824
  store volatile i16 %s, ptr @cpu6_status, align 1
  ret i16 0
}
