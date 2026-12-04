// memset with a run-time length (OPTIMIZATION_PLAN O4.3): a constant byte
// (FILR at -O2, a store loop under optsize) and a variable byte, for 0, 1,
// 16, 256 and 300 bytes. Each fill must stop at its length; the byte after
// it keeps its old value. Time fill_const and fill_var with cpu6CyclesIn
// over their ranges in memset-var.lst.
//   image.py memset-var.c -o build/cenree/memset-var        (and -O s)
// CENREE-EXPECT: cpu6_status=600d
// CENREE-EXPECT: cpu6_result=0000

volatile unsigned lens[5] = {0, 1, 16, 256, 300};
volatile unsigned char vbyte = 0x33;
unsigned char buf[304];
volatile unsigned cpu6_status;
volatile unsigned cpu6_result;

__attribute__((noinline)) void fill_const(unsigned char *p, unsigned n) {
  __builtin_memset(p, 0x5a, n);
}

__attribute__((noinline)) void fill_var(unsigned char *p, unsigned char b,
                                        unsigned n) {
  __builtin_memset(p, b, n);
}

// Counts the bytes of buf[1..n] that are not want, plus a wrong guard on
// either side.
static unsigned check(unsigned n, unsigned char want, unsigned char guard) {
  unsigned bad = buf[0] != guard;
  for (unsigned i = 1; i <= n; ++i)
    bad += buf[i] != want;
  bad += buf[n + 1] != guard;
  return bad;
}

int main(void) {
  unsigned bad = 0;
  for (unsigned k = 0; k < 5; ++k) {
    unsigned n = lens[k];
    fill_var(buf, 0x11, sizeof buf);
    fill_const(buf + 1, n);
    bad += check(n, 0x5a, 0x11);
    fill_var(buf + 1, vbyte, n);
    bad += check(n, 0x33, 0x11);
  }
  cpu6_result = bad;
  cpu6_status = bad ? 0xbad : 0x600d;
  return 0;
}
