// Speed set (OPTIMIZATION_PLAN T.2): an early exit before any call, for
// shrink wrapping. f() keeps values live across two calls, so it saves
// callee-saved registers, but 28 of its 32 inputs are zero and return at
// once.
//   image.py speed-early-exit.c -o build/cenree/speed-early-exit
// CENREE-EXPECT: cpu6_result=2658

volatile unsigned data[32] = {0, 0, 0, 5, 0, 0, 0, 0, 0, 0, 0, 9, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 300};

volatile unsigned cpu6_status;
volatile unsigned cpu6_result;

__attribute__((noinline)) unsigned heavy(unsigned a, unsigned b, unsigned c) {
  return a * b + c;
}

__attribute__((noinline)) unsigned f(const volatile unsigned *p) {
  unsigned v = *p;
  if (v == 0)
    return 0;
  unsigned x = heavy(v, v + 1, v + 2);
  unsigned y = heavy(x, v, 3);
  return x + y + v;
}

int main(void) {
  unsigned s = 0;
  for (unsigned i = 0; i < 32; ++i)
    s += f(&data[i]);
  cpu6_result = s;
  cpu6_status = s == 0x2658 ? 0x600D : 0xBAD0;
  return 0;
}
