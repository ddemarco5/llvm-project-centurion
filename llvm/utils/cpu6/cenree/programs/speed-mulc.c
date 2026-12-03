// Multiply by small constants (OPTIMIZATION_PLAN O2.8,
// decomposeMulByConstant): x * 3, 5, 7, 9, 10, 15, 24 and 100 for 20
// values of x, summed. A literal MUL against shifts and an add or subtract.
//   image.py speed-mulc.c -o build/cenree/speed-mulc
// CENREE-EXPECT: cpu6_result=01d8

volatile unsigned seed = 13;

volatile unsigned cpu6_status;
volatile unsigned cpu6_result;

int main(void) {
  unsigned x = seed, sum = 0;
  for (unsigned i = 0; i < 20; ++i) {
    sum += x * 3;
    sum ^= x * 5;
    sum += x * 7;
    sum ^= x * 9;
    sum += x * 10;
    sum ^= x * 15;
    sum += x * 24;
    sum ^= x * 100;
    x += seed;
  }
  cpu6_result = sum;
  cpu6_status = sum == 0x01d8 ? 0x600D : 0xBAD;
  return 0;
}
