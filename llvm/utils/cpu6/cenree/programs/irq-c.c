// Plain C that runs while interrupts arrive. Taking an interrupt replaces the
// low byte of the interrupted level's C with its flags and page map, so this
// passes only when the compiler keeps nothing in C: build it with
// image.py --cflags=-ffixed-c. Without the flag it fails.
// CENREE-DISK: 64
// CENREE-EXPECT: cpu6_status=600d
// CENREE-SHOW: cpu6_result

typedef unsigned char u8;
typedef unsigned short u16;

volatile u16 cpu6_status;
volatile u16 cpu6_result[3]; // the sum without and with interrupts, and how many

#define HAWK ((volatile u8 *)0xF140)

u8 data[64], sector[400];

// Entered by the disk's completion interrupt, on level 2's own registers:
// count it, clear the request, return. The next entry resumes after RI.
volatile u16 irqs;
__asm__("irq2:\n LDA (irqs)\n INA\n STA (irqs)\n STAB (0xF14F)\n RI\n"
        " JMP (irq2)\n");
extern const u8 irq2[];

// Enough live values to fill the register file. Each round starts a 16-byte
// disk read, whose interrupt arrives somewhere in the arithmetic after it.
__attribute__((noinline)) static u16 mix(const u8 *p, u16 n) {
  u16 a = 1, b = 0x1234, c = 0x55AA;
  while (n--) {
    __asm__ volatile("SAD %0" : : "r"(sector));
    __asm__ volatile("SCT %0" : : "r"((u16)~16) : "memory");
    HAWK[8] = 0;
    for (u8 i = 0; i < 6; i++) {
      a += *p++;
      b ^= a + c;
      c += b;
    }
    p -= 5;
  }
  return a ^ b ^ c;
}

int main(void) {
  for (u8 i = 0; i < sizeof data; i++)
    data[i] = i * 37 + 11;

  __asm__ volatile("SDV 0");
  __asm__ volatile("EAB");
  __asm__ volatile("SAR 2,P" : : "{A}"(irq2));
  __asm__ volatile("SAR 2,C" : : "{A}"(0));
  *(volatile u16 *)&HAWK[1] = 0;
  HAWK[15] = 0;

  cpu6_result[0] = mix(data, 8);
  HAWK[14] = 0;
  __asm__ volatile("EI");
  cpu6_result[1] = mix(data, 8);
  __asm__ volatile("DI");
  HAWK[13] = 0;
  __asm__ volatile("DAB");

  cpu6_result[2] = irqs;
  cpu6_status =
      irqs != 0 && cpu6_result[0] == cpu6_result[1] ? 0x600D : 0xBAD0;
  return 0;
}
