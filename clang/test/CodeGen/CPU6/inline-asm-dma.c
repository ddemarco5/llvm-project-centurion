// DMA from C, by inline asm only: there are no builtins for it. The checks
// are that each level compiles and that its output assembles;
// llvm/test/CodeGen/CPU6/inline-asm-dma.ll locks the text.
//
// REQUIRES: cpu6-registered-target
// RUN: %clang -target cpu6 -ffreestanding -O0 -c -mllvm -verify-machineinstrs -o %t %s
// RUN: %clang -target cpu6 -ffreestanding -O2 -c -mllvm -verify-machineinstrs -o %t %s
// RUN: %clang -target cpu6 -ffreestanding -Os -c -mllvm -verify-machineinstrs -o %t %s

#define HAWK ((volatile unsigned char *)0xF140)

unsigned char hawk_read(unsigned char *buf, unsigned bytes, unsigned char map) {
  __asm__ volatile("SDV %0" : : "i"(0));
  __asm__ volatile("EAB");
  __asm__ volatile("SMN %0" : : "{AL}"(map));
  __asm__ volatile("SAD %0" : : "r"(buf));
  // The count register takes the one's complement of the byte count.
  __asm__ volatile("SCT %0" : : "r"(~bytes) : "memory");
  HAWK[8] = 0;
  while (HAWK[4] & 1)
    ;
  __asm__ volatile("" : : : "memory");
  return HAWK[4];
}

unsigned end_address(void) {
  unsigned a;
  __asm__ volatile("RAD %0" : "=r"(a));
  return a;
}

unsigned bytes_left(void) {
  unsigned c;
  __asm__ volatile("RCT %0" : "=r"(c));
  return ~c;
}

void select_device(unsigned dev) { __asm__ volatile("RDV %0" : : "r"(dev)); }

unsigned char dma_map(void) {
  unsigned char m;
  __asm__ volatile("RMN %0" : "={AL}"(m));
  return m;
}

void dma_off(void) { __asm__ volatile("DAB"); }
