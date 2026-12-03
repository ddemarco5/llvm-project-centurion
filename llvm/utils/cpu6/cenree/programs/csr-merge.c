// Callee-saved X and Z without Y (OPTIMIZATION_PLAN O3.1 follow-up): add3
// from the CodeGen test carry.ll writes X and Z and takes its third i32 on
// the stack, so the save of Y as well (one STK X,5) also moves that
// argument's offsets. 20 calls, summed.
//   image.py csr-merge.c llvm/test/CodeGen/CPU6/carry.ll -o build/cenree/csr-merge
// CENREE-EXPECT: cpu6_result=6c4c00be

unsigned long add3(unsigned long a, unsigned long b, unsigned long c);

volatile unsigned long va = 0x1234ffff, vb = 0x0000ffff, vc = 0x00010002;

volatile unsigned cpu6_status;
volatile unsigned long cpu6_result;

int main(void) {
  unsigned long s = 0;
  for (unsigned i = 0; i < 20; ++i)
    s += add3(va + i, vb, vc);
  cpu6_result = s;
  cpu6_status = s == 0x6c4c00beUL ? 0x600D : 0xBAD;
  return 0;
}
