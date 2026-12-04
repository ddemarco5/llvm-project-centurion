// Global counters and struct fields updated in place (OPTIMIZATION_PLAN
// O4.2): each is a load, one INR, DCR, IVR, SLR or SRR and a store back, or a
// store of a small constant, which the read-modify-write patterns turn into
// that operation's memory form. 40 rounds; cpu6_result counts wrong values.
//   image.py counters.c -o build/cenree/counters
// CENREE-EXPECT: cpu6_result=0000

volatile unsigned cpu6_status, cpu6_result;

unsigned hits, misses, ticks, mask, bits;
int level;
struct stats { unsigned seen, odd, last; } st;

__attribute__((noinline)) static void tally(struct stats *s, unsigned v) {
  s->seen += 1;
  if (v & 1)
    s->odd += 1;
  s->last = 7;
}

__attribute__((noinline)) static void step(unsigned i) {
  hits += 1;
  ticks += 5;
  if (i & 3)
    misses -= 2;
  mask = ~mask;
  bits <<= 1;
  if (bits == 0)
    bits = 1;
  level >>= 1;
  if (level == 0)
    level = -1000;
}

int main(void) {
  bits = 1;
  level = -1000;
  for (unsigned i = 0; i < 40; ++i) {
    step(i);
    tally(&st, i);
  }
  unsigned bad = 0;
  bad += hits != 40;
  bad += ticks != 200;
  bad += misses != (unsigned)-60;
  bad += mask != 0;
  bad += bits != 0x0100;
  bad += st.seen != 40;
  bad += st.odd != 20;
  bad += st.last != 7;
  bad += level != -1; // an arithmetic shift of a negative stops at -1
  cpu6_result = bad;
  cpu6_status = bad ? 0xBAD : 0x600D;
  return 0;
}
