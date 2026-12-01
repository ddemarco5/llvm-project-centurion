// Phase 0.3: pointers stored in initialized data. Each table entry is a
// 16-bit R_CPU6_16 word that ld.lld fills with the address. Before the fix
// the object writer stopped with "invalid fixup kind" on these words.
// CENREE-EXPECT: cpu6_result=002a

int a = 40, b = 2;
int *const volatile table[] = {&a, &b};
int *volatile p_b = &b;
volatile unsigned cpu6_status;
volatile int cpu6_result;

int main(void) {
  int s = *table[0] + *table[1];
  int ok = s == 42 && p_b == table[1] && *p_b == 2;
  cpu6_result = s;
  cpu6_status = ok ? 0x600D : 0xBAD0;
  return 0;
}
