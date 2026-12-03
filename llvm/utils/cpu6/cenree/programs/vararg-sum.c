// A loop over variadic arguments (OPTIMIZATION_PLAN O2.4): sum_n reads n
// ints with va_arg, so the trip count is known only at run time. main sums
// 1..12 and then 12 copies of 100, ten times each: 10 * 78 + 10 * 1200 =
// 12780 (0x31ec).
//   image.py vararg-sum.c -o build/cenree/vararg-sum
// CENREE-EXPECT: cpu6_result=31ec

typedef __builtin_va_list va_list;
#define va_start(ap, x) __builtin_va_start(ap, x)
#define va_arg(ap, t) __builtin_va_arg(ap, t)
#define va_end(ap) __builtin_va_end(ap)

volatile int rounds = 10;

volatile unsigned cpu6_status;
volatile int cpu6_result;

__attribute__((noinline)) int sum_n(int n, ...) {
  va_list ap;
  int s = 0;
  va_start(ap, n);
  for (int i = 0; i < n; i++)
    s += va_arg(ap, int);
  va_end(ap);
  return s;
}

int main(void) {
  int a = 0, b = 0;
  for (int r = rounds; r > 0; --r) {
    a += sum_n(12, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12);
    b += sum_n(12, 100, 100, 100, 100, 100, 100, 100, 100, 100, 100, 100,
               100);
  }
  cpu6_result = a + b;
  cpu6_status = a + b == 12780 ? 0x600D : 0xBAD;
  return 0;
}
