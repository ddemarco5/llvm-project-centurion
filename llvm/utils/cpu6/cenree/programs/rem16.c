// 16-bit remainders (OPTIMIZATION_PLAN O2.5): DIV with destination A leaves
// the remainder in A. Covers a register divisor, a constant divisor, signed
// operands of every sign pairing (the remainder takes the dividend's sign),
// an i8 remainder, and a quotient and remainder of the same operands.
// cpu6_result counts the wrong results.
//   image.py rem16.c -o build/cenree/rem16
// CENREE-EXPECT: cpu6_result=0000

volatile unsigned un[6] = {100, 65535, 7, 0, 40000, 12345};
volatile unsigned ud[6] = {7, 10, 9, 3, 65535, 1000};
volatile int sn[4] = {100, -100, 100, -100};
volatile int sd[4] = {7, 7, -7, -7};
volatile unsigned char bn = 200, bd = 9;

volatile unsigned cpu6_status;
volatile unsigned cpu6_result;

static const unsigned urem_want[6] = {2, 5, 7, 0, 40000, 345};
static const unsigned u10_want[6] = {0, 5, 7, 0, 0, 5};
static const unsigned udiv_want[6] = {14, 6553, 0, 0, 0, 12};
static const int srem_want[4] = {2, -2, 2, -2};

int main(void) {
  unsigned bad = 0;
  for (unsigned rounds = 0; rounds < 4; ++rounds) {
    for (unsigned i = 0; i < 6; ++i) {
      unsigned n = un[i], d = ud[i];
      if (n % d != urem_want[i])
        ++bad;
      if (n % 10 != u10_want[i])
        ++bad;
      unsigned q = n / d, r = n % d;
      if (q != udiv_want[i] || r != urem_want[i])
        ++bad;
    }
    for (unsigned i = 0; i < 4; ++i)
      if (sn[i] % sd[i] != srem_want[i])
        ++bad;
    unsigned char b = bn % bd;
    if (b != 2)
      ++bad;
  }
  cpu6_result = bad;
  cpu6_status = bad == 0 ? 0x600D : 0xBAD;
  return 0;
}
