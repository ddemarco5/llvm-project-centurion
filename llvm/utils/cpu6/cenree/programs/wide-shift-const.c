/* Wide shifts by a small constant (OPTIMIZATION_PLAN O3.4): i32 and i64
   shifts of 1 to 3 bits, and the funnel shift of a double-word left shift.
   The inputs are volatile, so each shift runs; cpu6_result counts the wrong
   results.
     image.py wide-shift-const.c -o build/cenree/wide-shift-const */
// CENREE-EXPECT: cpu6_result=0000

volatile unsigned cpu6_status;
volatile int cpu6_result;

volatile unsigned long a32 = 0x87654321UL;
volatile long s32 = -0x789ABCDEL;
volatile unsigned long long a64 = 0x8123456789ABCDEFULL;
volatile long long s64 = -0x0123456789ABCDEFLL;
volatile unsigned long hi32 = 0x12345678UL, lo32 = 0x9ABCDEF0UL;
volatile unsigned long long hi64 = 0x0123456789ABCDEFULL,
                            lo64 = 0xFEDCBA9876543210ULL;

int main(void) {
  int bad = 0;
  bad += (a32 << 1) != 0x0ECA8642UL;
  bad += (a32 >> 1) != 0x43B2A190UL;
  bad += (unsigned long)(s32 >> 1) != 0xC3B2A191UL;
  bad += (a64 << 1) != 0x02468ACF13579BDEULL;
  bad += (a64 << 3) != 0x091A2B3C4D5E6F78ULL;
  bad += (a64 >> 1) != 0x4091A2B3C4D5E6F7ULL;
  bad += (a64 >> 3) != 0x102468ACF13579BDULL;
  bad += (unsigned long long)(s64 >> 3) != 0xFFDB97530ECA8642ULL;
  /* A double-word shift left by one: the high half is a funnel shift. */
  bad += ((hi32 << 1) | (lo32 >> 31)) != 0x2468ACF1UL;
  bad += ((hi64 << 1) | (lo64 >> 63)) != 0x02468ACF13579BDFULL;
  cpu6_result = bad;
  cpu6_status = bad ? 0xBAD : 0x600D;
  return 0;
}
