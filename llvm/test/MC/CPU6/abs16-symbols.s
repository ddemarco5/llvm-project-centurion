# RUN: llvm-mc -triple=cpu6 -filetype=obj %s -o %t.o
# RUN: llvm-objdump -d -r %t.o | FileCheck %s

# A symbol in the absolute-address word of a memory-to-memory (0x67) or
# page (0x2E) form, or of INR/DCR (addr),n, is R_CPU6_16 on that word. The
# word is not always last: a register byte, a base and displacement, or a
# second address can follow it, so each check gives the word's offset in
# its instruction. These operands were i16imm, which takes no fixup, and
# every line here was "this operand does not take a symbol".

# CountMem32
# CHECK:      [[#%x,COUNTMEM32:]]: {{.*}}INR
# CHECK-NEXT: [[#%.8x,COUNTMEM32+2]]: R_CPU6_16 s_CountMem32
  INR (s_CountMem32),0

# Mem67RD
# CHECK:      [[#%x,MEM67RD:]]: {{.*}}MVFR
# CHECK-NEXT: [[#%.8x,MEM67RD+3]]: R_CPU6_16 s_Mem67RD
  MVFR B,(s_Mem67RD)

# Mem67DR
# CHECK:      [[#%x,MEM67DR:]]: {{.*}}MVFR
# CHECK-NEXT: [[#%.8x,MEM67DR+2]]: R_CPU6_16 s_Mem67DR
  MVFR (s_Mem67DR),A

# Mem67DD
# CHECK:      [[#%x,MEM67DD:]]: {{.*}}MVFR
# CHECK-NEXT: [[#%.8x,MEM67DD+2]]: R_CPU6_16 s_Mem67DD
# CHECK-NEXT: [[#%.8x,MEM67DD+4]]: R_CPU6_16 t_Mem67DD
  MVFR (s_Mem67DD),(t_Mem67DD)

# Mem67I8D
# CHECK:      [[#%x,MEM67I8D:]]: {{.*}}MVFR
# CHECK-NEXT: [[#%.8x,MEM67I8D+4]]: R_CPU6_16 s_Mem67I8D
  MVFR (X),5,(s_Mem67I8D)

# Mem67DI8
# CHECK:      [[#%x,MEM67DI8:]]: {{.*}}MVFR
# CHECK-NEXT: [[#%.8x,MEM67DI8+2]]: R_CPU6_16 s_Mem67DI8
  MVFR (s_Mem67DI8),(X),5

# Mem67I16D
# CHECK:      [[#%x,MEM67I16D:]]: {{.*}}MVFR
# CHECK-NEXT: [[#%.8x,MEM67I16D+5]]: R_CPU6_16 s_Mem67I16D
  MVFR (X),(28),(s_Mem67I16D)

# Mem67DI16
# CHECK:      [[#%x,MEM67DI16:]]: {{.*}}MVFR
# CHECK-NEXT: [[#%.8x,MEM67DI16+2]]: R_CPU6_16 s_Mem67DI16
  MVFR (s_Mem67DI16),(X),(28)

# Fil67D
# CHECK:      [[#%x,FIL67D:]]: {{.*}}FILR
# CHECK-NEXT: [[#%.8x,FIL67D+3]]: R_CPU6_16 s_Fil67D
  FILR 0,(s_Fil67D)

# PageM3D
# CHECK:      [[#%x,PAGEM3D:]]: {{.*}}LDM
# CHECK-NEXT: [[#%.8x,PAGEM3D+3]]: R_CPU6_16 s_PageM3D
  LDM 120,(s_PageM3D)

# PageDD
# CHECK:      [[#%x,PAGEDD:]]: {{.*}}LDM
# CHECK-NEXT: [[#%.8x,PAGEDD+2]]: R_CPU6_16 s_PageDD
# CHECK-NEXT: [[#%.8x,PAGEDD+4]]: R_CPU6_16 t_PageDD
  LDM (s_PageDD),(t_PageDD)

# PageDR
# CHECK:      [[#%x,PAGEDR:]]: {{.*}}LDM
# CHECK-NEXT: [[#%.8x,PAGEDR+2]]: R_CPU6_16 s_PageDR
  LDM (s_PageDR),A

# PageDI8
# CHECK:      [[#%x,PAGEDI8:]]: {{.*}}LDM
# CHECK-NEXT: [[#%.8x,PAGEDI8+2]]: R_CPU6_16 s_PageDI8
  LDM (s_PageDI8),(X),5

# PageDI16
# CHECK:      [[#%x,PAGEDI16:]]: {{.*}}LDM
# CHECK-NEXT: [[#%.8x,PAGEDI16+2]]: R_CPU6_16 s_PageDI16
  LDM (s_PageDI16),(X),(28)

# PageRD
# CHECK:      [[#%x,PAGERD:]]: {{.*}}LDM
# CHECK-NEXT: [[#%.8x,PAGERD+3]]: R_CPU6_16 s_PageRD
  LDM B,(s_PageRD)

# PageI8D
# CHECK:      [[#%x,PAGEI8D:]]: {{.*}}LDM
# CHECK-NEXT: [[#%.8x,PAGEI8D+4]]: R_CPU6_16 s_PageI8D
  LDM (X),5,(s_PageI8D)

# PageI16D
# CHECK:      [[#%x,PAGEI16D:]]: {{.*}}LDM
# CHECK-NEXT: [[#%.8x,PAGEI16D+5]]: R_CPU6_16 s_PageI16D
  LDM (X),(28),(s_PageI16D)
