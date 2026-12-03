// Word fields past a signed-byte displacement (OPTIMIZATION_PLAN O1.1).
// rec.lo sits 200 bytes and rec.hi 300 bytes into the struct, reached
// through a pointer the compiler cannot see, so each access is
// `XFR (r),dst,disp` / `STR src,(r),disp` with a word displacement.
// sum() reads both fields 16 times; bump() writes them back.
// cpu6_result is sum() before (16 * (2*100 + 3) = 3248) and after
// (16 * (2*105 + 18) = 3648) bump(p, 5).
//   image.py far-field.c -o build/cenree/far-field
// CENREE-EXPECT: cpu6_result=0cb00e40

struct rec {
  unsigned char pad[200];
  unsigned lo;
  unsigned char pad2[98];
  unsigned hi;
};

struct rec r = {{0}, 100, {0}, 3};
struct rec *volatile rp = &r;

volatile unsigned cpu6_status;
volatile unsigned cpu6_result[2];

__attribute__((noinline)) unsigned sum(struct rec *p) {
  unsigned s = 0;
  for (unsigned i = 0; i < 16; ++i)
    s += p->lo * 2 + p->hi;
  return s;
}

__attribute__((noinline)) void bump(struct rec *p, unsigned k) {
  p->lo += k;
  p->hi += k * 3;
}

int main(void) {
  struct rec *p = rp;
  unsigned a = sum(p);
  bump(p, 5);
  unsigned b = sum(p);
  cpu6_result[0] = a;
  cpu6_result[1] = b;
  cpu6_status = a == 3248 && b == 3648 ? 0x600D : 0xBAD0;
  return 0;
}
