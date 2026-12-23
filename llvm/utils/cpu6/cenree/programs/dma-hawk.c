// The DMA channel (0x2F) with a Hawk drive, by inline asm: where a transfer
// leaves the address and count, device selection from a register, the map
// number, a write read back, and the completion interrupt.
// CENREE-DISK: 64
// CENREE-EXPECT: cpu6_status=600d
// CENREE-SHOW: cpu6_result

typedef unsigned char u8;
typedef unsigned short u16;

volatile u16 cpu6_status;
volatile u16 cpu6_result; // one bit per failed check

#define HAWK ((volatile u8 *)0xF140)
enum { READ = 0, WRITE = 1, SEEK = 2, VERIFY = 4 };

u8 buf[804], copy[400];

// Entered by the interrupt, on the level's own registers: record the level,
// clear the request, return. The next entry resumes after RI.
volatile u16 irq_level;
__asm__("irq1:\n LDA 1\n JMP (irq)\n"
        "irq2:\n LDA 2\n"
        "irq:\n STA (irq_level)\n STAB (-3761)\n RI\n JMP (irq)\n");
extern const u8 irq1[], irq2[];

// Byte i of sector s, as harness.js fills the disk.
static u8 pattern(u16 s, u16 i) { return s * 37 + i + (i >> 8) * 64; }

static void set_sector(u16 sector) { *(volatile u16 *)&HAWK[1] = sector; }

static void set_dma(void *p, u16 bytes) {
  __asm__ volatile("SAD %0" : : "r"(p));
  __asm__ volatile("SCT %0" : : "r"((u16)~bytes) : "memory");
}

static u8 transfer(u8 cmd, void *p, u16 bytes) {
  set_dma(p, bytes);
  HAWK[8] = cmd;
  while (HAWK[4] & 1)
    ;
  __asm__ volatile("" : : : "memory");
  return HAWK[4];
}

int main(void) {
  u16 bad = 0, w, i;
  u8 m;

  __asm__ volatile("SDV 0");
  __asm__ volatile("EAB");

  // Two sectors into an odd address. The bytes on both sides stay.
  buf[0] = buf[801] = 0xEE;
  if (transfer(READ, buf + 1, 800))
    bad |= 0x001;
  for (i = 0; i < 400; i++)
    if (buf[1 + i] != pattern(0, i) || buf[401 + i] != pattern(1, i))
      bad |= 0x002;
  if (buf[0] != 0xEE || buf[801] != 0xEE)
    bad |= 0x004;

  // The address ends one past the last byte and the count at FFFF.
  __asm__ volatile("RAD %0" : "=r"(w));
  if (w != (u16)(buf + 801))
    bad |= 0x008;
  __asm__ volatile("RCT %0" : "=r"(w));
  if (w != 0xFFFF)
    bad |= 0x010;

  // RDV sets the device from a register: the harness fails the run if the
  // read starts while device 1 is still selected.
  __asm__ volatile("SDV 1");
  __asm__ volatile("RDV %0" : : "r"((u16)0));
  set_sector(5);
  if (transfer(READ, buf, 16) || buf[15] != pattern(5, 15))
    bad |= 0x020;

  // RMN reads back the map number that SMN set.
  __asm__ volatile("SMN %0" : : "{AL}"((u8)2));
  __asm__ volatile("RMN %0" : "={AL}"(m));
  if (m != 2)
    bad |= 0x040;
  __asm__ volatile("SMN %0" : : "{AL}"((u8)0));

  // Sector 40 is on cylinder 1: an address error until the drive seeks.
  set_sector(40);
  if (transfer(READ, buf, 16) != 0x20)
    bad |= 0x080;
  HAWK[8] = SEEK;
  while (!(HAWK[5] & 1))
    ;

  // Write it, verify it, and read it into another buffer.
  for (i = 0; i < 400; i++)
    buf[i] = i ^ 0xA5;
  HAWK[3] = 1;
  set_sector(40);
  if (transfer(WRITE, buf, 400))
    bad |= 0x100;
  set_sector(40);
  if (transfer(VERIFY, buf, 400))
    bad |= 0x200;
  set_sector(40);
  if (transfer(READ, copy, 400))
    bad |= 0x400;
  for (i = 0; i < 400; i++)
    if (copy[i] != (u8)(i ^ 0xA5))
      bad |= 0x400;

  // The completion interrupt enters level 2, not level 1. Each level starts
  // with map 0 and clear flags (C = 0). Taking an interrupt writes the
  // interrupted level's flags and map into its own C, which the compiler
  // allocates like any other register. So interrupts are on only inside one
  // asm statement that clobbers C.
  __asm__ volatile("SAR 1,P" : : "{A}"(irq1));
  __asm__ volatile("SAR 2,P" : : "{A}"(irq2));
  __asm__ volatile("SAR 1,C" : : "{A}"(0));
  __asm__ volatile("SAR 2,C" : : "{A}"(0));
  HAWK[15] = 0;
  HAWK[14] = 0;
  set_sector(40);
  set_dma(copy, 16);
  __asm__ volatile("EI\n STAB (-3768)\n LDB 50\n"
                   ".Lwait%=:\n DCR B,1\n BNZ .Lwait%=\n DI"
                   : : "{AL}"((u8)READ) : "B", "C", "memory");
  HAWK[13] = 0;
  if (irq_level != 2)
    bad |= 0x800;
  __asm__ volatile("DAB");

  cpu6_result = bad;
  cpu6_status = bad ? 0xBAD0 : 0x600D;
  return 0;
}
