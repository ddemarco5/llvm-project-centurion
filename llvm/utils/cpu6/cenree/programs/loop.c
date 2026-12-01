// Bring-up: a counted loop over a byte array in memory.
// CENREE-EXPECT: cpu6_result=0037

volatile int in_n = 10;
unsigned char buf[16];
volatile unsigned cpu6_status;
volatile int cpu6_result;

int main(void) {
  int n = in_n;
  for (int i = 0; i < n; ++i)
    buf[i] = (unsigned char)(i + 1);
  int sum = 0;
  for (int i = 0; i < n; ++i)
    sum += buf[i];
  cpu6_result = sum;
  cpu6_status = sum == 55 ? 0x600D : 0xBAD0;
  return 0;
}
