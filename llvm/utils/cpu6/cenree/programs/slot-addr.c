// Stack-slot addresses live across a loop of calls (OPTIMIZATION_PLAN
// O1.2). Four local arrays are passed by address on every iteration, more
// addresses than there are callee-saved registers, so each one is either
// kept in a spill slot and reloaded or recomputed as `ADD S,r,disp`.
// acc() adds one 32-bit value into another. cpu6_result is the four sums.
//   image.py slot-addr.c -o build/cenree/slot-addr
// CENREE-EXPECT: cpu6_result=00000014000000280000005000000032

typedef long i32;

volatile unsigned rounds = 10;

volatile unsigned cpu6_status;
volatile i32 cpu6_result[4];

__attribute__((noinline)) void acc(i32 *d, const i32 *s) { *d += *s; }

int main(void) {
  i32 a[2] = {1, 0}, b[2] = {1, 0}, c[2] = {0, 0}, e[2] = {0, 0};
  unsigned n = rounds;
  for (unsigned i = 0; i < n; ++i) {
    acc(&c[1], &a[0]); // c[1] += 1
    acc(&a[1], &b[0]); // a[1] += 1
    acc(&e[0], &c[0]); // e[0] += 0
    acc(&b[1], &a[0]); // b[1] += 1
    acc(&e[1], &b[0]); // e[1] += 1
  }
  // c[1] = 10, a[1] = 10, b[1] = 10, e[1] = 10, e[0] = 0.
  cpu6_result[0] = c[1] + a[1];               // 20
  cpu6_result[1] = (b[1] + e[1]) * 2;         // 40
  cpu6_result[2] = c[1] * 8;                  // 80
  cpu6_result[3] = a[1] + b[1] + e[1] + e[0] * 3 + c[1] * 3 - 10; // 50
  cpu6_status = cpu6_result[0] == 20 && cpu6_result[2] == 80 ? 0x600D : 0xBAD0;
  return 0;
}
