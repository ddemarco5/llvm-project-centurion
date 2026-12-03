// Speed set (OPTIMIZATION_PLAN T.2): array loops for LSR, addressing and
// unrolling. An indexed store, a pointer walk, a reversed copy and a stride-2
// sum over 40 words. cpu6_result holds the pointer-walk sum (3i+1 summed:
// 2380) and the stride-2 sum of the reversed copy (1220).
//   image.py speed-loop.c -o build/cenree/speed-loop
// CENREE-EXPECT: cpu6_result=094c04c4

volatile unsigned n = 40;
unsigned a[40], b[40];

volatile unsigned cpu6_status;
volatile unsigned cpu6_result[2];

int main(void) {
  unsigned len = n;
  for (unsigned i = 0; i < len; ++i)
    a[i] = i * 3 + 1;
  unsigned s = 0;
  for (unsigned *p = a, *e = a + len; p != e; ++p)
    s += *p;
  for (unsigned i = 0; i < len; ++i)
    b[i] = a[len - 1 - i];
  unsigned t = 0;
  for (unsigned i = 0; i < len; i += 2)
    t += b[i];
  cpu6_result[0] = s;
  cpu6_result[1] = t;
  cpu6_status = s == 2380 && t == 1220 ? 0x600D : 0xBAD0;
  return 0;
}
