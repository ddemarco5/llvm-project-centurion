; Byte spill from BL. At -O0 the fast allocator spills selb's %x, which
; arrives in BL, with STBB (S),d, and reloads it through AL. Each call's
; select result goes into one byte of cpu6_result.
;   image.py byte-spill.ll -O 0 -o build/cenree/byte-spill
; CENREE-EXPECT: cpu6_result=1122

target triple = "cpu6"

@in = global [3 x i8] c"\00\11\22"
@cpu6_status = global i16 0
@cpu6_result = global i16 0

define i8 @selb(i8 %a, i8 %x, i8 %y) noinline nounwind {
  %c = icmp eq i8 %a, 0
  %r = select i1 %c, i8 %x, i8 %y
  ret i8 %r
}

; selb(0, 0x11, 0x22) is 0x11 and selb(0x11, 0x11, 0x22) is 0x22.
define i16 @main() nounwind {
  %pa = getelementptr [3 x i8], ptr @in, i16 0, i16 0
  %px = getelementptr [3 x i8], ptr @in, i16 0, i16 1
  %py = getelementptr [3 x i8], ptr @in, i16 0, i16 2
  %a = load volatile i8, ptr %pa
  %x = load volatile i8, ptr %px
  %y = load volatile i8, ptr %py
  %r1 = call i8 @selb(i8 %a, i8 %x, i8 %y)
  %r2 = call i8 @selb(i8 %x, i8 %x, i8 %y)
  %hi0 = zext i8 %r1 to i16
  %hi = shl i16 %hi0, 8
  %lo = zext i8 %r2 to i16
  %res = or i16 %hi, %lo
  store volatile i16 %res, ptr @cpu6_result
  %ok = icmp eq i16 %res, 4386
  %st = select i1 %ok, i16 24589, i16 47824
  store volatile i16 %st, ptr @cpu6_status
  ret i16 0
}
