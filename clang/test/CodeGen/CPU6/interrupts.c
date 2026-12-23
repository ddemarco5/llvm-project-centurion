// C code that runs with interrupts enabled. An interrupt writes the
// interrupted level's flags and page map over the low byte of C, so
// -ffixed-c keeps the compiler out of C, CU and CL.
//
// REQUIRES: cpu6-registered-target
// DEFINE: %{noc} = --implicit-check-not='{{[[:space:],(](C|CU|CL)([),]|$)}}'
// RUN: %clang -target cpu6 -ffreestanding -ffixed-c -O0 -S -mllvm -verify-machineinstrs -o - %s | FileCheck %s %{noc}
// RUN: %clang -target cpu6 -ffreestanding -ffixed-c -O2 -S -mllvm -verify-machineinstrs -o - %s | FileCheck %s %{noc}
// RUN: %clang -target cpu6 -ffreestanding -ffixed-c -Os -S -mllvm -verify-machineinstrs -o - %s | FileCheck %s %{noc}
//
// Without the flag C is an ordinary register.
// RUN: %clang -target cpu6 -ffreestanding -O2 -S -o - %s | FileCheck %s --check-prefix=DEFAULT
//
// The feature is recorded on each function, for LTO.
// RUN: %clang -target cpu6 -ffreestanding -ffixed-c -O2 -S -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// IR: "target-features"="+reserve-c"

typedef unsigned char u8;

// CHECK-LABEL: checksum:
// CHECK: EI
// CHECK: DI
// CHECK: RSR
// DEFAULT-LABEL: checksum:
// DEFAULT: {{[[:space:],(](C|CU|CL)([),]|$)}}
// DEFAULT: RSR
unsigned checksum(const u8 *p, unsigned n) {
  unsigned a = 1, b = 0x1234, c = 0x55AA;
  __asm__ volatile("EI");
  while (n--) {
    a += *p++;
    b ^= a + c;
    c += b;
  }
  __asm__ volatile("DI");
  return a ^ b ^ c;
}

// Wide arithmetic, a call and byte values, which use C the most.
// CHECK-LABEL: wide:
unsigned long wide(unsigned long x, unsigned long y, u8 *q) {
  unsigned long r;
  __asm__ volatile("EI");
  r = x * y + (x >> (*q & 7));
  *q = *q * 3 + checksum(q, 4);
  __asm__ volatile("DI");
  return r ^ y;
}
