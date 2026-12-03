// Speed set (OPTIMIZATION_PLAN T.2): a dense 10-case switch, for jump
// tables. op() runs 40 times, with the case picked by (i * 7) % 11, so
// every case and the default are taken.
//   image.py speed-switch.c -o build/cenree/speed-switch
// CENREE-EXPECT: cpu6_result=005b

volatile unsigned seed = 7;

volatile unsigned cpu6_status;
volatile unsigned cpu6_result;

__attribute__((noinline)) static unsigned op(unsigned k, unsigned x) {
  switch (k) {
  case 0: return x + 1;
  case 1: return x * 2;
  case 2: return x - 3;
  case 3: return x ^ 0x55;
  case 4: return x >> 1;
  case 5: return x + 100;
  case 6: return ~x;
  case 7: return x & 0x0F0F;
  case 8: return x | 0x0100;
  case 9: return -x;
  default: return x;
  }
}

int main(void) {
  unsigned x = seed;
  for (unsigned i = 0; i < 40; ++i)
    x = op((i * 7) % 11, x);
  cpu6_result = x;
  cpu6_status = x == 0x005B ? 0x600D : 0xBAD0;
  return 0;
}
