// llvm.returnaddress(0) on the hardware. Each callee returns its own return
// address, and main checks that the two bytes in front of it are the
// address operand of the JSR to that callee. ra_plain has no frame pointer,
// so its answer is X. ra_vla has one (a variable-sized alloca; clang has no
// C VLAs for CPU6), so its answer is the word the prologue pushed at (X).
// CENREE-EXPECT: cpu6_status=600d
// CENREE-SHOW: cpu6_result

typedef unsigned short u16;
typedef const unsigned char *ret_t;

volatile u16 cpu6_status;
volatile u16 cpu6_result; // one bit per failed check
volatile int n = 5;
volatile char sink;

__attribute__((noinline)) ret_t ra_plain(void) {
  return __builtin_return_address(0);
}

__attribute__((noinline)) ret_t ra_vla(int k) {
  volatile char *buf = __builtin_alloca(k);
  buf[0] = 1;
  sink = buf[k - 1];
  return __builtin_return_address(0);
}

// A deeper level has no frame chain to follow, so it is 0.
__attribute__((noinline)) ret_t ra_deeper(void) {
  return __builtin_return_address(1);
}

static int called(ret_t ra, u16 fn) {
  return ((u16)(ra[-2] << 8) | ra[-1]) == fn;
}

int main(void) {
  u16 bad = 0;
  if (!called(ra_plain(), (u16)ra_plain))
    bad |= 1;
  if (!called(ra_vla(n), (u16)ra_vla))
    bad |= 2;
  if (ra_deeper() != 0)
    bad |= 4;
  cpu6_result = bad;
  cpu6_status = bad ? 0xBAD0 : 0x600D;
  return 0;
}
