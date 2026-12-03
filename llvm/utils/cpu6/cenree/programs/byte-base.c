// A byte load into the low byte of its own pointer register (OPTIMIZATION_PLAN
// O1.3). The loop keeps the sum and the count live while it loads
// buf[i + 200], so the byte comes in through an accumulator whose word is
// pushed and popped around the load. buf[k] = k & 0xFF, so the sum of
// buf[200..299] is 200+...+255 + 0+...+43 = 12,740 + 946 = 13,686 (0x3576).
//   image.py byte-base.c -o build/cenree/byte-base
// CENREE-EXPECT: cpu6_result=3576

volatile unsigned count = 100;

unsigned char buf[600];

volatile unsigned cpu6_status;
volatile unsigned cpu6_result;

__attribute__((noinline)) unsigned sumb(unsigned n) {
  unsigned s = 0;
  for (unsigned i = 0; i < n; ++i)
    s += buf[i + 200];
  return s;
}

int main(void) {
  for (unsigned k = 0; k < 600; ++k)
    buf[k] = (unsigned char)k;
  unsigned s = sumb(count);
  cpu6_result = s;
  cpu6_status = s == 0x3576 ? 0x600D : 0xBAD;
  return 0;
}
