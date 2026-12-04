// Global pointers and function pointers (OPTIMIZATION_PLAN O4.4): loads,
// byte loads and stores through a pointer in a global (LDA/LDAB/STA ((g))),
// calls through a function pointer in a global (JSR ((g))), and tail calls
// through one (JMP ((g))) or through a pointer argument (JMP (r)).
//   image.py indirect.c -o build/cenree/indirect
// CENREE-EXPECT: cpu6_status=600d
// CENREE-EXPECT: cpu6_result=0000

int cells[4] = {3, -7, 1000, 0};
unsigned char bytes[4] = {9, 200, 0, 0};
int *gp = cells;
unsigned char *bp = bytes;
int (*fp)(int);
volatile unsigned cpu6_status;
volatile unsigned cpu6_result;

__attribute__((noinline)) int twice(int x) { return 2 * x; }
__attribute__((noinline)) int plus5(int x) { return x + 5; }

__attribute__((noinline)) int load_g(void) { return *gp; }
__attribute__((noinline)) unsigned load_b(void) { return *bp; }
__attribute__((noinline)) void store_g(int v) { *gp = v; }
__attribute__((noinline)) void store_b(unsigned char v) { *bp = v; }
__attribute__((noinline)) int call_g(int x) { return fp(x) + 1; }
__attribute__((noinline)) int tail_g(int x) { return fp(x); }
__attribute__((noinline)) int tail_r(int (*f)(int), int x) { return f(x); }
__attribute__((noinline)) int tail_after(int (*f)(int), int x) {
  return f(twice(x));
}

int main(void) {
  unsigned bad = 0;
  int sum = 0;
  for (int k = 0; k < 4; ++k) {
    gp = &cells[k];
    bp = &bytes[k];
    int want = cells[k];
    sum += load_g();
    bad += load_g() != want;
    bad += load_b() != bytes[k];
    store_g(want + 1);
    bad += cells[k] != want + 1;
    store_b(k + 40);
    bad += bytes[k] != k + 40;
    fp = (k & 1) ? twice : plus5;
    int f = (k & 1) ? 2 * k : k + 5;
    bad += call_g(k) != f + 1;
    bad += tail_g(k) != f;
    bad += tail_r(fp, k) != f;
    bad += tail_after(fp, k) != ((k & 1) ? 4 * k : 2 * k + 5);
  }
  bad += sum != 3 - 7 + 1000 + 0;
  cpu6_result = bad;
  cpu6_status = bad ? 0xbad : 0x600d;
  return 0;
}
