// Speed set (OPTIMIZATION_PLAN O2.5): 32-bit signed division and remainder
// whose operands fit in 16 bits, for division bypass. Signed i32 divide and
// remainder are one 0x46 bignum D each; the bypass replaces them with a
// range check and the 16-bit DIV.
//   image.py speed-sdiv32.c -o build/cenree/speed-sdiv32
// CENREE-EXPECT: cpu6_result=000036590000c4dc

typedef long i32;

volatile i32 num[8] = {1000, 65535, 12345, 40000, 7, 31337, 50000, 999};
volatile i32 den[8] = {7, 255, 100, 3, 9, 1000, 65535, 37};

volatile unsigned cpu6_status;
volatile i32 cpu6_result[2];

int main(void) {
  i32 q = 0, r = 0;
  for (unsigned i = 0; i < 8; ++i) {
    i32 a = num[i], b = den[i];
    q += a / b;
    r += a % b;
  }
  cpu6_result[0] = q;
  cpu6_result[1] = r;
  cpu6_status = q == 13913L && r == 50396L ? 0x600D : 0xBAD0;
  return 0;
}
