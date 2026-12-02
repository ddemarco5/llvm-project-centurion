// Signed right shift by 1 of a word and of a byte argument, which arrive and
// return in A / AL: the shift-right-by-1 forms on the accumulator.
// CENREE-EXPECT: cpu6_result=848f
volatile int in_w = -32000;
volatile signed char in_b = -100;
volatile int n = 6;
volatile int cpu6_result;
volatile unsigned cpu6_status;

__attribute__((noinline)) int half(int x) { return x >> 1; }
__attribute__((noinline)) signed char halfb(signed char x) { return x >> 1; }

int main(void) {
  int w = in_w, acc = 0;
  signed char b = in_b;
  for (int i = 0; i < n; ++i) {
    w = half(w);
    b = halfb(b);
    acc += w + b;
  }
  cpu6_result = acc;
  cpu6_status = 0x600D;
  return 0;
}
