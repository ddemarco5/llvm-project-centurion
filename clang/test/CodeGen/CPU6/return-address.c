// __builtin_return_address and __builtin_frame_address. int is 16 bits, so
// the depth is widened to the intrinsics' i32. A return address is a code
// pointer (address space 1). The backend side is
// llvm/test/CodeGen/CPU6/returnaddress.ll.
//
// REQUIRES: cpu6-registered-target
// RUN: %clang_cc1 -triple cpu6 -emit-llvm -o - %s | FileCheck %s --check-prefix=IR
// RUN: %clang -target cpu6 -ffreestanding -O2 -S -mllvm -verify-machineinstrs -o - %s \
// RUN:   | FileCheck %s --check-prefix=ASM

// IR-LABEL: @ra(
// IR: call addrspace(1) ptr addrspace(1) @llvm.returnaddress.p1(i32 0)
// ASM-LABEL: ra:
// ASM: XFR X,A
// ASM-NEXT: RSR
const void *ra(void) { return __builtin_return_address(0); }

// IR-LABEL: @ra2(
// IR: call addrspace(1) ptr addrspace(1) @llvm.returnaddress.p1(i32 2)
// ASM-LABEL: ra2:
// ASM: CLA
// ASM-NEXT: RSR
const void *ra2(void) { return __builtin_return_address(2); }

// IR-LABEL: @fa(
// IR: call addrspace(1) ptr @llvm.frameaddress.p0(i32 0)
// ASM-LABEL: fa:
// ASM: CLA
// ASM-NEXT: RSR
void *fa(void) { return __builtin_frame_address(0); }
