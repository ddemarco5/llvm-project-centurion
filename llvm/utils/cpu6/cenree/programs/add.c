// Bring-up: add two 16-bit numbers read from memory.
// Inputs are volatile so the add is not folded at compile time.
// CENREE-EXPECT: cpu6_result=002a

volatile int in_a = 40, in_b = 2;
volatile unsigned cpu6_status;
volatile int cpu6_result;

int main(void) {
  int s = in_a + in_b;
  cpu6_result = s;
  cpu6_status = s == 42 ? 0x600D : 0xBAD0;
  return 0;
}
