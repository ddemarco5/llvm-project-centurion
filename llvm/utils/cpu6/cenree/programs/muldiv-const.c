// i32 and i64 multiply and signed divide by constants in -128..127, the
// literal forms of M and D (OPTIMIZATION_PLAN O5.4), on globals in place, on
// locals, and on values that come from arithmetic.
// CENREE-EXPECT: cpu6_result=0000
volatile long a = 1234567, b = -98765;
volatile long long w = 123456789012LL, v = -987654321LL;
long ga = 4321, gb = -777;
long long gw = 55555555555LL;
volatile unsigned cpu6_status;
volatile unsigned cpu6_result;

static unsigned check(int ok, unsigned bit) { return ok ? 0 : bit; }

int main(void) {
  unsigned bad = 0;
  long x = a, y = b;
  long long p = w, q = v;
  bad |= check(x * 10 == 12345670L, 1);
  bad |= check(y * -3 == 296295L, 2);
  bad |= check(x / 7 == 176366L, 4);
  bad |= check(y / -100 == 987L, 8);
  bad |= check(p * 12 == 1481481468144LL, 16);
  bad |= check(q / 9 == -109739369LL, 32);
  bad |= check((x + y) * 100 == 113580200L, 64);
  ga *= 25;
  gb /= 3;
  gw *= -7;
  bad |= check(ga == 108025L, 128);
  bad |= check(gb == -259L, 256);
  bad |= check(gw == -388888888885LL, 512);
  cpu6_result = bad;
  cpu6_status = bad ? 0xBAD : 0x600D;
  return 0;
}
