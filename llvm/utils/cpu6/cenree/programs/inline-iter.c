// Inliner threshold (OPTIMIZATION_PLAN O7.4): the Q4 Mandelbrot of
// clang/test/CodeGen/CPU6/arith.c on a 6x26 grid. iter() costs 425 in the
// inliner's model, above the default -O2 threshold of 225, so it is inlined
// into picture() only with a higher threshold. Compare microcycles with
//   image.py inline-iter.c -o build/cenree/inline-iter
//   image.py inline-iter.c -o build/cenree/inline-iter-500 \
//     --cflags "-mllvm -inline-threshold=500"
// cpu6_result is the sum of the ramp characters written.
// CENREE-EXPECT: cpu6_result=1c63
// CENREE-STEPS: 20000000

volatile int rows = 6, cols = 26;

volatile unsigned cpu6_status;
volatile unsigned cpu6_result;

static const char ramp[] = "  .:-=+*#%@";

int iter(int cr, int ci) {
  int zr = 0, zi = 0, n;

  for (n = 0; n < 10; n++) {
    int zr2 = zr * zr;
    int zi2 = zi * zi;

    if (zr2 + zi2 >= 1024)
      break;
    zi = ((zr * zi * 2) >> 4) + ci;
    zr = ((zr2 - zi2) >> 4) + cr;
  }
  return n;
}

char buf[26 * 6];

int picture(char *out) {
  int row, ci = 22, n = 0, nr = rows, nc = cols;

  for (row = 0; row < nr; row++) {
    int col, cr = -40;

    for (col = 0; col < nc; col++) {
      out[n++] = ramp[iter(cr, ci)];
      cr += 3;
    }
    ci -= 8;
  }
  return n;
}

int main(void) {
  int n = picture(buf);
  unsigned s = 0;
  for (int i = 0; i < n; i++)
    s += (unsigned char)buf[i];
  cpu6_result = s;
  cpu6_status = s == 0x1C63 ? 0x600D : 0xBAD0;
  return 0;
}
