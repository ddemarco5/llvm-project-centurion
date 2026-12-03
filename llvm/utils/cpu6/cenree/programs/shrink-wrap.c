// Shrink wrapping (OPTIMIZATION_PLAN O3.2): g() keeps its argument across a
// call, so its slow path saves Z, but 28 of its 32 inputs are zero and leave
// before that. The early path writes no callee-saved register, so the STK
// and POP move into the slow path. speed-early-exit.c's f() does not
// qualify: it loads its value straight into Z in the entry block.
//   image.py shrink-wrap.c -o build/cenree/shrink-wrap
// CENREE-EXPECT: cpu6_result=6292

volatile unsigned data[32] = {0, 0, 0, 5, 0, 0, 0, 0, 0, 0, 0, 9, 0, 0, 0, 0,
                              0, 0, 0, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 300};

volatile unsigned cpu6_status;
volatile unsigned cpu6_result;

__attribute__((noinline)) unsigned heavy(unsigned a, unsigned b) {
  return a * b + 7;
}

__attribute__((noinline)) unsigned g(unsigned a) {
  if (a == 0)
    return 0;
  unsigned x = heavy(a, a + 1);
  return x + a;
}

int main(void) {
  unsigned s = 0;
  for (unsigned i = 0; i < 32; ++i)
    s += g(data[i]);
  cpu6_result = s;
  cpu6_status = s == 0x6292 ? 0x600D : 0xBAD0;
  return 0;
}
