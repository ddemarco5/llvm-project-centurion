// Bring-up: a call with three register arguments and a return value.
// CENREE-EXPECT: cpu6_result=0075

volatile int in_a = 6, in_b = 7, in_c = 100;
volatile unsigned cpu6_status;
volatile int cpu6_result;

__attribute__((noinline)) int combine(int a, int b, int c) {
  return (a << 2) - b + c;
}

int main(void) {
  int r = combine(in_a, in_b, in_c);
  cpu6_result = r;
  cpu6_status = r == 117 ? 0x600D : 0xBAD0;
  return 0;
}
