// Bring-up: MUX0 console output through rt/putchar.c.
// Build with --putchar. The harness result's "console" field shows "OK\r\n"
// (putchar sends CR LF for '\n'; bit 7 is stripped by the harness).

int putchar(int c);
volatile unsigned cpu6_status;

int main(void) {
  putchar('O');
  putchar('K');
  putchar('\n');
  cpu6_status = 0x600D;
  return 0;
}
