// Speed set (OPTIMIZATION_PLAN T.2): 32-bit unsigned division and remainder
// whose operands fit in 16 bits, for division bypass. Links the
// compiler-rt routines the calls go to:
//   B=compiler-rt/lib/builtins
//   image.py speed-div32.c $B/udivsi3.c $B/umodsi3.c
//            --cflags "-ffreestanding -I $B" -o build/cenree/speed-div32
// CENREE-EXPECT: cpu6_result=000036590000c4dc

typedef unsigned long u32;

volatile u32 num[8] = {1000, 65535, 12345, 40000, 7, 31337, 50000, 999};
volatile u32 den[8] = {7, 255, 100, 3, 9, 1000, 65535, 37};

volatile unsigned cpu6_status;
volatile u32 cpu6_result[2];

int main(void) {
  u32 q = 0, r = 0;
  for (unsigned i = 0; i < 8; ++i) {
    u32 a = num[i], b = den[i];
    q += a / b;
    r += a % b;
  }
  cpu6_result[0] = q;
  cpu6_result[1] = r;
  cpu6_status = q == 13913UL && r == 50396UL ? 0x600D : 0xBAD0;
  return 0;
}
