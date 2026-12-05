//===-- CPU6RegisterInfo.h - CPU6 Register Information ----------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_LIB_TARGET_CPU6_CPU6REGISTERINFO_H
#define LLVM_LIB_TARGET_CPU6_CPU6REGISTERINFO_H

#include "llvm/CodeGen/TargetRegisterInfo.h"

#define GET_REGINFO_HEADER
#include "CPU6GenRegisterInfo.inc"

namespace llvm {

struct CPU6RegisterInfo : public CPU6GenRegisterInfo {
  CPU6RegisterInfo();

  const MCPhysReg *getCalleeSavedRegs(const MachineFunction *MF) const override;

  const uint32_t *getCallPreservedMask(const MachineFunction &MF,
                                       CallingConv::ID) const override;

  BitVector getReservedRegs(const MachineFunction &MF) const override;

  // Only a function whose indexed bignum slots may not fit in a signed byte.
  // The scavenger then finds a register for the ADD that materializes one.
  bool requiresRegisterScavenging(const MachineFunction &MF) const override;

  bool eliminateFrameIndex(MachineBasicBlock::iterator MI, int SPAdj,
                           unsigned FIOperandNum,
                           RegScavenger *RS = nullptr) const override;

  Register getFrameRegister(const MachineFunction &MF) const override;

  // TableGen names are rA, rAL, and so on. The assembler and "{A}" use A, AL.
  StringRef getRegAsmName(MCRegister Reg) const override;

  // A variable-sized object is aligned where it is allocated, by an AND on
  // the lowered S. Only the fixed-size slots need the prologue to round S.
  bool shouldRealignStack(const MachineFunction &MF) const override;

  // Under optsize, after the copy hints: A, B and X (AL for a byte
  // register) in the order of the bytes their short forms save on the
  // register's defs and uses (CPU6InstrInfo::getShortFormSaving).
  bool getRegAllocationHints(Register VirtReg, ArrayRef<MCPhysReg> Order,
                             SmallVectorImpl<MCPhysReg> &Hints,
                             const MachineFunction &MF, const VirtRegMap *VRM,
                             const LiveRegMatrix *Matrix) const override;

  bool shouldCoalesce(MachineInstr *MI, const TargetRegisterClass *SrcRC,
                      unsigned SubReg, const TargetRegisterClass *DstRC,
                      unsigned DstSubReg, const TargetRegisterClass *NewRC,
                      LiveIntervals &LIS) const override;
};

} // namespace llvm

#endif
