/* O3.3: spill-slot folds. The Mandelbrot picture loop (from
   clang/test/CodeGen/CPU6/arith.c) at -Os keeps its counters on the stack,
   so n += 1 and ci -= 2 become INR and DCR on (S),d; the i32 compare clears
   its result slot with CLR. Build with -O s. */
// CENREE-EXPECT: cpu6_result=00a0
// CENREE-STEPS: 20000000

volatile int cpu6_result;
volatile unsigned cpu6_status;
volatile long la = -5, lb = 3;

static const char ramp[] = " .:-=+*#%@@";

static int iter(int cr, int ci) {
  int zr = 0, zi = 0, n;
  for (n = 0; n < 10; n++) {
    int r2 = zr * zr, i2 = zi * zi;
    if (r2 + i2 > 1023)
      break;
    zi = ((zr * zi) >> 3) + ci;
    zr = ((r2 - i2) >> 4) + cr;
  }
  return n;
}

char out[200];

__attribute__((noinline)) int picture(char *o) {
  int row, ci = 8, n = 0;
  for (row = 0; row < 8; row++) {
    int col, cr = -40;
    for (col = 0; col < 20; col++) {
      o[n++] = ramp[iter(cr, ci)];
      cr += 3;
    }
    ci -= 2;
  }
  return n;
}

__attribute__((noinline)) int lcmp(long a, long b) { return a < b; }

int main(void) {
  int n = picture(out);
  unsigned sum = 0;
  for (int i = 0; i < n; i++)
    sum += (unsigned char)out[i];
  cpu6_result = n;
  cpu6_status = (lcmp(la, lb) == 1 && lcmp(lb, la) == 0 && sum != 0) ? 0x600D : 0xBAD;
  return 0;
}
