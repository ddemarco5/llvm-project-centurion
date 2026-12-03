// Soft-float narrowing: __truncdfsf2. Covers exact values, a rounded one,
// a tie that rounds to even and one that rounds up, overflow to infinity, a
// subnormal result, underflow to zero, and a quiet NaN. cpu6_result counts
// the wrong results. Link only the one builtin:
//   B=compiler-rt/lib/builtins
//   image.py ftrunc.c $B/truncdfsf2.c --cflags "-ffreestanding -I $B"
//            -o build/cenree/ftrunc
// CENREE-EXPECT: cpu6_result=0000

typedef unsigned long u32;
typedef unsigned long long u64;

float __truncdfsf2(double);

// Inputs as bit patterns, so the compiler cannot fold the conversion.
volatile u64 in[] = {
    0x3ff0000000000000ULL, // 1.0
    0xc004000000000000ULL, // -2.5
    0x3fb999999999999aULL, // 0.1, rounded
    0x483d6329f1c35ca5ULL, // 1e40, overflows
    0x37a16c262777579cULL, // 1e-40, subnormal
    0x3ff0000010000000ULL, // 1 + 2^-24, tie to even
    0x3ff0000030000000ULL, // 1 + 3 * 2^-24, rounds up
    0x358dee7a4ad4b81fULL, // 1e-50, underflows
    0x7ff8000000000000ULL, // quiet NaN
};
static const u32 want[] = {
    0x3f800000, 0xc0200000, 0x3dcccccd, 0x7f800000, 0x000116c2,
    0x3f800000, 0x3f800002, 0x00000000, 0x7fc00000,
};

volatile unsigned cpu6_status;
volatile unsigned cpu6_result;

int main(void) {
  unsigned bad = 0;
  for (unsigned i = 0; i < sizeof(want) / sizeof(want[0]); ++i) {
    union { u64 u; double d; } a;
    union { float f; u32 u; } r;
    a.u = in[i];
    r.f = __truncdfsf2(a.d);
    if (r.u != want[i])
      ++bad;
  }
  cpu6_result = bad;
  cpu6_status = bad == 0 ? 0x600D : 0xBAD;
  return 0;
}
