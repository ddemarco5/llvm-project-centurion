// A byte loop whose data competes for the accumulators (OPTIMIZATION_PLAN
// O6.2). Each pass loads a byte from two arrays through post-incremented
// pointers and stores their sum and their XOR through two more, with a
// running total live across the loop. Only AL and BL have byte loads and
// stores, so the two loaded bytes and the two results all want them.
// src[i] = 3i and key[i] = i ^ 0x55 for i < 64. cpu6_result is the total of
// src (6048), then the byte sums of sum[] (9088) and mix[] (7360).
//   image.py byte-copy.c -o build/cenree/byte-copy
// CENREE-EXPECT: cpu6_result=17a023801cc0

volatile unsigned count = 64;

unsigned char src[64], key[64], sum[64], mix[64];

volatile unsigned cpu6_status;
volatile unsigned cpu6_result[3];

__attribute__((noinline)) unsigned blend(unsigned n) {
  const unsigned char *s = src, *k = key;
  unsigned char *d = sum, *m = mix;
  unsigned t = 0;
  for (unsigned i = 0; i < n; ++i) {
    unsigned char a = *s++, b = *k++;
    *d++ = a + b;
    *m++ = a ^ b;
    t += a;
  }
  return t;
}

int main(void) {
  for (unsigned i = 0; i < 64; ++i) {
    src[i] = (unsigned char)(i * 3);
    key[i] = (unsigned char)(i ^ 0x55);
  }
  unsigned t = blend(count);
  unsigned s = 0, x = 0;
  for (unsigned i = 0; i < 64; ++i) {
    s += sum[i];
    x += mix[i];
  }
  cpu6_result[0] = t;
  cpu6_result[1] = s;
  cpu6_result[2] = x;
  cpu6_status = t == 6048 && s == 9088 && x == 7360 ? 0x600D : 0xBAD0;
  return 0;
}
