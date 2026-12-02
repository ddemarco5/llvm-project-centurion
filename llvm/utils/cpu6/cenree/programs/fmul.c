// Soft-float multiply: __mulsf3 and __muldf3, the builtins with the most
// relaxed branches. Covers normal, negative, rounding and subnormal results.
// cpu6_result counts the wrong products. Link only the two builtins, which
// keeps the image (and run.js) small:
//   B=compiler-rt/lib/builtins
//   image.py fmul.c $B/mulsf3.c $B/muldf3.c $B/fp_mode.c
//            --cflags "-ffreestanding -I $B" -o build/cenree/fmul
// CENREE-EXPECT: cpu6_result=0000

typedef unsigned long u32;
typedef unsigned long long u64;

static const float fa[] = {1.5f, -3.0f, 1e-30f, 3.14159f, 65535.0f};
static const float fb[] = {2.25f, 0.5f, 1e-10f, -2.71828f, 65537.0f};
static const u32 fp[] = {0x40580000, 0xbfc00000, 0x000116c2, 0xc108a2b3,
                         0x4f800000};
static const double da[] = {1.5, 1e300, 3.14159, 1e-300};
static const double db[] = {2.25, 1e-10, -2.71828, 1e-20};
static const u64 dp[] = {0x400b000000000000, 0x7c2485ce9e7a065f,
                         0xc0211456587dfabf, 0x00000000000007e8};

volatile unsigned cpu6_status;
volatile int cpu6_result;

int main(void) {
  int bad = 0;
  for (volatile int i = 0; i < 5; ++i) {
    union { float f; u32 u; } r = {.f = fa[i] * fb[i]};
    bad += r.u != fp[i];
  }
  for (volatile int i = 0; i < 4; ++i) {
    union { double d; u64 u; } r = {.d = da[i] * db[i]};
    bad += r.u != dp[i];
  }
  cpu6_result = bad;
  cpu6_status = bad == 0 ? 0x600D : 0xBAD0;
  return 0;
}
