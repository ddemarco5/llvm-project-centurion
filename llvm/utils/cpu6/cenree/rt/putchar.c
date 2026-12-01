/* Copied from cent_stdlibs/src/putchar.c so emulator images build from this
   repo. */

int putchar(int c);

/* MUX0 is the first port on the first MUX card, which CRT0 is wired to.
   F200 is the status/control register and F201 is the data register.
   WIPL RawPrintChar (WIPL.asm 0595) waits until bit 1 of F200 is set, then
   stores the byte at F201. Hellorld does the same with mask 0x02. Bit 0 is
   receive-ready; a transmit poll must not test it.

   The 0xC5 store WIPL writes to F200 before each character programs the
   baud rate. CRT0 is already up, so a transmit leaves that register alone.
   The store to F20D in the same routine is an unused debug tap. */

#define MUX0_STATUS (*(volatile unsigned char *)0xF200)
#define MUX0_DATA (*(volatile unsigned char *)0xF201)
#define MUX_TX_READY 0x02

/* Centurion glyphs are ASCII with bit 7 set: space is 0xA0, 'H' is 0xC8.
   WIPL PrintChar turns 0x8D (CR) into CR plus 0x8A (LF). */
#define CENT_CR 0x8D
#define CENT_LF 0x8A

static void mux0_raw(unsigned char c) {
  while ((MUX0_STATUS & MUX_TX_READY) == 0)
    ;
  MUX0_DATA = c;
}

int putchar(int c) {
  unsigned char ch = (unsigned char)c;

  if (ch == '\n') {
    mux0_raw(CENT_CR);
    mux0_raw(CENT_LF);
    return c;
  }
  mux0_raw((unsigned char)(ch | 0x80));
  return c;
}
