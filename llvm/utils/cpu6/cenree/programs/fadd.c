// Soft-float add: __addsf3 and __adddf3. Covers carry out of the mantissa,
// cancellation to a power of two and to zero, a tiny addend lost in rounding,
// a one-ulp sum, and a subnormal-range sum. cpu6_result counts the wrong
// sums. Link only the two builtins, which keeps the image (and run.js) small:
//   B=compiler-rt/lib/builtins
//   image.py fadd.c $B/addsf3.c $B/adddf3.c $B/fp_mode.c
//            --cflags "-ffreestanding -I $B" -o build/cenree/fadd
// CENREE-EXPECT: cpu6_result=0000

typedef unsigned long u32;
typedef unsigned long long u64;

static const float fa[] = {1.5f, -3.0f, 1e-30f, 3.14159f, 65535.0f, 1.0f};
static const float fb[] = {2.25f,  0.5f,     1e-10f,
                           -2.71828f, -65537.0f, 1.1920929e-07f};
static const u32 fp[] = {0x40700000, 0xc0200000, 0x2edbe6ff,
                         0x3ed8bc18, 0xc0000000, 0x3f800001};
static const double da[] = {1.5, 1e300, 3.14159, 1e-300, 1.0, -2.5};
static const double db[] = {2.25,     -1e300, -2.71828,
                            1e-308, 2.220446049250313e-16, 2.5000000001};
static const u64 dp[] = {0x400e000000000000, 0x0000000000000000,
                         0x3fdb1782d38476f0, 0x01a56e1fc6915e95,
                         0x3ff0000000000001, 0x3ddb7ce000000000};

volatile unsigned cpu6_status;
volatile int cpu6_result;

int main(void) {
  int bad = 0;
  for (volatile int i = 0; i < 6; ++i) {
    union { float f; u32 u; } r = {.f = fa[i] + fb[i]};
    bad += r.u != fp[i];
  }
  for (volatile int i = 0; i < 6; ++i) {
    union { double d; u64 u; } r = {.d = da[i] + db[i]};
    bad += r.u != dp[i];
  }
  cpu6_result = bad;
  cpu6_status = bad == 0 ? 0x600D : 0xBAD0;
  return 0;
}
