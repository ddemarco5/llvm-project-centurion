# RUN: llvm-mc -triple=cpu6 -filetype=obj %s -o %t.o
# RUN: llvm-objdump -d -r %t.o | FileCheck %s

# A symbol in the absolute-address word of a memory-to-memory (0x67) or
# page (0x2E) form, of INR/DCR (addr),n, or in the word displacement of
# XFR/STR (r),d (a jump table's address), is R_CPU6_16 on that word. The
# word is not always last: a register byte, a base and displacement, or a
# second address can follow it, so each check gives the word's offset in
# its instruction. These operands were i16imm, which takes no fixup, and
# every line here was "this operand does not take a symbol".

# CountMem32
# CHECK:      [[#%x,COUNTMEM32:]]: {{.*}}INR
# CHECK-NEXT: [[#%.8x,COUNTMEM32+2]]: R_CPU6_16 s_CountMem32
  INR (s_CountMem32),0

# MVFR_RD
# CHECK:      [[#%x,MVFR_RD:]]: {{.*}}MVFR
# CHECK-NEXT: [[#%.8x,MVFR_RD+3]]: R_CPU6_16 s_MVFR_RD
  MVFR B,(s_MVFR_RD)

# MVFR_DR
# CHECK:      [[#%x,MVFR_DR:]]: {{.*}}MVFR
# CHECK-NEXT: [[#%.8x,MVFR_DR+2]]: R_CPU6_16 s_MVFR_DR
  MVFR (s_MVFR_DR),A

# MVFR_DD
# CHECK:      [[#%x,MVFR_DD:]]: {{.*}}MVFR
# CHECK-NEXT: [[#%.8x,MVFR_DD+2]]: R_CPU6_16 s_MVFR_DD
# CHECK-NEXT: [[#%.8x,MVFR_DD+4]]: R_CPU6_16 t_MVFR_DD
  MVFR (s_MVFR_DD),(t_MVFR_DD)

# MVFR_I8D
# CHECK:      [[#%x,MVFR_I8D:]]: {{.*}}MVFR
# CHECK-NEXT: [[#%.8x,MVFR_I8D+4]]: R_CPU6_16 s_MVFR_I8D
  MVFR (X),5,(s_MVFR_I8D)

# MVFR_DI8
# CHECK:      [[#%x,MVFR_DI8:]]: {{.*}}MVFR
# CHECK-NEXT: [[#%.8x,MVFR_DI8+2]]: R_CPU6_16 s_MVFR_DI8
  MVFR (s_MVFR_DI8),(X),5

# MVFR_I16D
# CHECK:      [[#%x,MVFR_I16D:]]: {{.*}}MVFR
# CHECK-NEXT: [[#%.8x,MVFR_I16D+5]]: R_CPU6_16 s_MVFR_I16D
  MVFR (X),(28),(s_MVFR_I16D)

# MVFR_DI16
# CHECK:      [[#%x,MVFR_DI16:]]: {{.*}}MVFR
# CHECK-NEXT: [[#%.8x,MVFR_DI16+2]]: R_CPU6_16 s_MVFR_DI16
  MVFR (s_MVFR_DI16),(X),(28)

# FILR_D
# CHECK:      [[#%x,FILR_D:]]: {{.*}}FILR
# CHECK-NEXT: [[#%.8x,FILR_D+3]]: R_CPU6_16 s_FILR_D
  FILR 0,(s_FILR_D)

# LDM_M3D
# CHECK:      [[#%x,LDM_M3D:]]: {{.*}}LDM
# CHECK-NEXT: [[#%.8x,LDM_M3D+3]]: R_CPU6_16 s_LDM_M3D
  LDM 120,(s_LDM_M3D)

# LDM_DD
# CHECK:      [[#%x,LDM_DD:]]: {{.*}}LDM
# CHECK-NEXT: [[#%.8x,LDM_DD+2]]: R_CPU6_16 s_LDM_DD
# CHECK-NEXT: [[#%.8x,LDM_DD+4]]: R_CPU6_16 t_LDM_DD
  LDM (s_LDM_DD),(t_LDM_DD)

# LDM_DR
# CHECK:      [[#%x,LDM_DR:]]: {{.*}}LDM
# CHECK-NEXT: [[#%.8x,LDM_DR+2]]: R_CPU6_16 s_LDM_DR
  LDM (s_LDM_DR),A

# LDM_DI8
# CHECK:      [[#%x,LDM_DI8:]]: {{.*}}LDM
# CHECK-NEXT: [[#%.8x,LDM_DI8+2]]: R_CPU6_16 s_LDM_DI8
  LDM (s_LDM_DI8),(X),5

# LDM_DI16
# CHECK:      [[#%x,LDM_DI16:]]: {{.*}}LDM
# CHECK-NEXT: [[#%.8x,LDM_DI16+2]]: R_CPU6_16 s_LDM_DI16
  LDM (s_LDM_DI16),(X),(28)

# LDM_RD
# CHECK:      [[#%x,LDM_RD:]]: {{.*}}LDM
# CHECK-NEXT: [[#%.8x,LDM_RD+3]]: R_CPU6_16 s_LDM_RD
  LDM B,(s_LDM_RD)

# LDM_I8D
# CHECK:      [[#%x,LDM_I8D:]]: {{.*}}LDM
# CHECK-NEXT: [[#%.8x,LDM_I8D+4]]: R_CPU6_16 s_LDM_I8D
  LDM (X),5,(s_LDM_I8D)

# LDM_I16D
# CHECK:      [[#%x,LDM_I16D:]]: {{.*}}LDM
# CHECK-NEXT: [[#%.8x,LDM_I16D+5]]: R_CPU6_16 s_LDM_I16D
  LDM (X),(28),(s_LDM_I16D)

# XFRidx
# CHECK:      [[#%x,XFRIDX:]]: {{.*}}XFR
# CHECK-NEXT: [[#%.8x,XFRIDX+2]]: R_CPU6_16 s_XFRidx
  XFR (A),A,s_XFRidx

# STRidx
# CHECK:      [[#%x,STRIDX:]]: {{.*}}STR
# CHECK-NEXT: [[#%.8x,STRIDX+2]]: R_CPU6_16 s_STRidx
  STR B,(X),s_STRidx
