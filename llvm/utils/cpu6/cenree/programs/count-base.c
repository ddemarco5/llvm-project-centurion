// INR, DCR, CLR, IVR, SRR and SLR on a word through a pointer. The pointer
// arrives in A, and these forms cannot use A as their base (it encodes as
// the direct form, an absolute address), so it has to move first. update()
// does one of each on a struct field; the result is the six fields.
//   image.py count-base.c -o build/cenree/count-base
// CENREE-EXPECT: cpu6_result=000b000d0009ff0000190140

struct rec {
  unsigned inr, dcr, clr, ivr, srr, slr;
};

struct rec r = {10, 20, 300, 0x00ff, 100, 80};
struct rec *volatile rp = &r;

volatile unsigned cpu6_status;
volatile unsigned cpu6_result[6];

__attribute__((noinline)) void update(struct rec *p) {
  p->inr += 1;
  p->dcr -= 7;
  p->clr = 9;
  p->ivr = ~p->ivr;
  p->srr = (unsigned)((int)p->srr >> 2);
  p->slr <<= 2;
}

int main(void) {
  struct rec *p = rp;
  update(p);
  cpu6_result[0] = p->inr;
  cpu6_result[1] = p->dcr;
  cpu6_result[2] = p->clr;
  cpu6_result[3] = p->ivr;
  cpu6_result[4] = p->srr;
  cpu6_result[5] = p->slr;
  cpu6_status = (p->inr == 11 && p->dcr == 13 && p->clr == 9 &&
                 p->ivr == 0xff00 && p->srr == 25 && p->slr == 320)
                    ? 0x600D
                    : 0xBAD;
  return 0;
}
