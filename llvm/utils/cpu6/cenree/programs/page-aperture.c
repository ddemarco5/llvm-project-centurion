// The page map (0x2E) by inline asm, as a program reaches RAM above 60 KiB:
// one map entry is an aperture that LSM points at any 2 KiB frame. Then the
// same frames from the DMA channel, through the program's map and through
// another one that SMN selects.
// CENREE-DISK: 32
// CENREE-EXPECT: cpu6_status=600d
// CENREE-SHOW: cpu6_result

typedef unsigned char u8;
typedef unsigned short u16;

volatile u16 cpu6_status;
volatile u16 cpu6_result; // one bit per failed check

#define HAWK ((volatile u8 *)0xF140)
#define PAGE 22
#define APERTURE ((volatile u8 *)(PAGE << 11))

// A selector byte is page << 3 | map. In the register form both registers
// hold the address of a byte: the selector, and the entry (the frame).
static void set_entry(u8 map, u8 page, u8 frame) {
  u8 sel = page << 3 | map;
  __asm__ volatile("LSM %0,%1" : : "r"(&sel), "r"(&frame) : "memory");
}

static u8 get_entry(u8 map, u8 page) {
  u8 sel = page << 3 | map, frame;
  __asm__ volatile("SSM %0,%1" : : "r"(&sel), "r"(&frame) : "memory");
  return frame;
}

static u8 pattern(u16 s, u16 i) { return s * 37 + i + (i >> 8) * 64; }

static u8 read_disk(volatile void *p, u16 bytes, u8 map) {
  __asm__ volatile("SMN %0" : : "{AL}"(map));
  __asm__ volatile("SAD %0" : : "r"(p));
  __asm__ volatile("SCT %0" : : "r"((u16)~bytes) : "memory");
  *(volatile u16 *)&HAWK[1] = 0;
  HAWK[8] = 0;
  while (HAWK[4] & 1)
    ;
  __asm__ volatile("" : : : "memory");
  return HAWK[4];
}

static int holds_sector(volatile u8 *p, u16 from, u16 to) {
  for (; from < to; from++, p++)
    if (*p != pattern(0, from))
      return 0;
  return 1;
}

u8 entries[4] = {0x31, 0x32, 0x33, 0x34}, back[4];

int main(void) {
  u16 bad = 0, i;

  // After reset, map 0 is the identity.
  if (get_entry(0, PAGE) != PAGE)
    bad |= 0x01;

  // Two frames above 64 KiB through one aperture keep their own bytes.
  set_entry(0, PAGE, 0x40);
  APERTURE[0] = 0x11;
  APERTURE[2047] = 0x12;
  set_entry(0, PAGE, 0x55);
  APERTURE[0] = 0x21;
  APERTURE[2047] = 0x22;
  if (get_entry(0, PAGE) != 0x55)
    bad |= 0x02;
  set_entry(0, PAGE, 0x40);
  if (APERTURE[0] != 0x11 || APERTURE[2047] != 0x12)
    bad |= 0x04;
  set_entry(0, PAGE, 0x55);
  if (APERTURE[0] != 0x21 || APERTURE[2047] != 0x22)
    bad |= 0x08;

  // LDM and STM move entries 0..n: the selector is n << 3 | map.
  __asm__ volatile("LDM 25,(entries)" : : : "memory");
  __asm__ volatile("STM 25,(back)" : : : "memory");
  for (i = 0; i < 4; i++)
    if (back[i] != entries[i] || get_entry(1, i) != entries[i])
      bad |= 0x10;

  // DMA through the aperture, in the program's own map.
  __asm__ volatile("SDV 0");
  __asm__ volatile("EAB");
  if (read_disk(APERTURE, 400, 0) || !holds_sector(APERTURE, 0, 400))
    bad |= 0x20;

  // Map 1 puts pages 3 and 4 on frames that are not adjacent. The transfer
  // crosses from one to the other while the program stays in map 0.
  set_entry(1, 3, 0x41);
  set_entry(1, 4, 0x60);
  if (read_disk((void *)(4 * 2048 - 100), 400, 1))
    bad |= 0x40;
  set_entry(0, PAGE, 0x41);
  if (!holds_sector(APERTURE + 2048 - 100, 0, 100))
    bad |= 0x80;
  set_entry(0, PAGE, 0x60);
  if (!holds_sector(APERTURE, 100, 400))
    bad |= 0x100;

  __asm__ volatile("SMN %0" : : "{AL}"((u8)0));
  __asm__ volatile("DAB");
  set_entry(0, PAGE, PAGE);
  cpu6_result = bad;
  cpu6_status = bad ? 0xBAD0 : 0x600D;
  return 0;
}
