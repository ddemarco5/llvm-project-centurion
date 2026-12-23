// A value live across __builtin_debugtrap. Its HLT enters level 15, whose
// handler returns here with RI, but the HLT has written the flags and page
// map over CL: a value kept in C reads 5500 instead of 5555 afterwards, and
// the result is 55ff.
// CENREE-TRAPS: 1
// CENREE-EXPECT: cpu6_result=55aa12340001

typedef unsigned short u16;

volatile u16 cpu6_status;
volatile u16 cpu6_result[3]; // live()'s value, what it stored, traps taken

volatile u16 a = 0x1234, b = 0x00FF, m = 0x4321;

// Level 15 has its own registers. The next entry resumes after RI.
volatile u16 traps;
__asm__("lvl15:\n LDA (traps)\n INA\n STA (traps)\n RI\n JMP (lvl15)\n");
extern const char lvl15[];

// a and b stay in A and B across the trap, so C is the next choice for s.
__attribute__((noinline)) static u16 live(u16 a, u16 b, volatile u16 *p) {
  u16 s = *p + a;
  __builtin_debugtrap();
  u16 t = s ^ b;
  *p = a;
  return t;
}

int main(void) {
  // Where level 15 starts, and its page map (0).
  __asm__ volatile("SAR 15,P" : : "{A}"(lvl15));
  __asm__ volatile("SAR 15,C" : : "{A}"(0));

  cpu6_result[0] = live(a, b, &m);
  cpu6_result[1] = m;
  cpu6_result[2] = traps;
  cpu6_status = 0x600D;
  return 0;
}
