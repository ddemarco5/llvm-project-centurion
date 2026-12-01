; Phase 0.2: one memcmp result tested both == 0 and != 0. Both tests read
; the flags of a single CPF. The == 0 fold used to glue a second select to
; that compare, and llc crashed in the scheduler. IR, not C: image.py builds
; C with -ffreestanding, which keeps memcmp a library call.
; CENREE-EXPECT: cpu6_result=0201

target triple = "cpu6"

@buf_a = global [5 x i8] c"\01\02\03\04\05"
@buf_b = global [5 x i8] c"\01\02\03\04\05"
@buf_c = global [5 x i8] c"\01\02\03\09\05"
@cpu6_status = global i16 0
@cpu6_result = global i16 0

declare i16 @memcmp(ptr, ptr, i16)

define i16 @eq_ne(ptr %p, ptr %q, ptr %ne) noinline nounwind {
  %c = call i16 @memcmp(ptr %p, ptr %q, i16 5)
  %n = icmp ne i16 %c, 0
  %nz = zext i1 %n to i16
  store i16 %nz, ptr %ne
  %e = icmp eq i16 %c, 0
  %ez = zext i1 %e to i16
  ret i16 %ez
}

; Low byte: eq of the match (1) | ne of it << 4 (0).
; High byte: eq of the mismatch (0) | ne of it << 1 (2).
define i16 @main() nounwind {
  %ne1 = alloca i16
  %ne2 = alloca i16
  %eq1 = call i16 @eq_ne(ptr @buf_a, ptr @buf_b, ptr %ne1)
  %eq2 = call i16 @eq_ne(ptr @buf_a, ptr @buf_c, ptr %ne2)
  %n1 = load i16, ptr %ne1
  %n2 = load i16, ptr %ne2
  %n1s = shl i16 %n1, 4
  %lo = or i16 %eq1, %n1s
  %n2s = shl i16 %n2, 1
  %hi0 = or i16 %eq2, %n2s
  %hi = shl i16 %hi0, 8
  %r = or i16 %lo, %hi
  store volatile i16 %r, ptr @cpu6_result
  %ok = icmp eq i16 %r, 513
  %st = select i1 %ok, i16 24589, i16 47824
  store volatile i16 %st, ptr @cpu6_status
  ret i16 0
}
