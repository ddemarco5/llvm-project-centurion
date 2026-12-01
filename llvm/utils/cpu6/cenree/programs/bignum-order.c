// Phase 0.1: a 32-bit multiply whose operand is loaded, then overwritten.
// The multiply reads the operand in place (ZAD/M), so it must run before the
// store that clears it. Before the fix the store could run first and the
// product was 0.
// CENREE-EXPECT: cpu6_result=0000002a

volatile long in_b = 7;
long acc = 6;
volatile unsigned cpu6_status;
volatile long cpu6_result;

__attribute__((noinline)) long mul_then_clear(long *p, long b) {
  long a = *p;
  *p = 0;
  return a * b;
}

int main(void) {
  long r = mul_then_clear(&acc, in_b);
  cpu6_result = r;
  cpu6_status = (r == 42 && acc == 0) ? 0x600D : 0xBAD0;
  return 0;
}
