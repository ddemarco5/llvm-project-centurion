//===-- CPU6FrameLowering.h - Define frame lowering for CPU6 ----*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Inserts the prologue and epilogue. STK and POP move S across the
// callee-saved registers. These two functions move S across the locals.

#ifndef LLVM_LIB_TARGET_CPU6_CPU6FRAMELOWERING_H
#define LLVM_LIB_TARGET_CPU6_CPU6FRAMELOWERING_H

#include "llvm/CodeGen/TargetFrameLowering.h"

namespace llvm {

class CPU6FrameLowering : public TargetFrameLowering {
public:
  // Data layout a:8 means the ABI alignment is one byte. The stack grows
  // down, so slot offsets are negative and the prologue lowers S.
  // S itself has no alignment guarantee. A function with a slot aligned
  // above one byte realigns S in the prologue, with X as the frame pointer.
  CPU6FrameLowering()
      : TargetFrameLowering(StackGrowsDown, Align(1), /*LocalAreaOffset=*/0) {}

  void emitPrologue(MachineFunction &MF, MachineBasicBlock &MBB) const override;
  void emitEpilogue(MachineFunction &MF, MachineBasicBlock &MBB) const override;

  void determineCalleeSaves(MachineFunction &MF, BitVector &SavedRegs,
                            RegScavenger *RS = nullptr) const override;

  // The prologue and epilogue may go in the blocks that need the frame
  // (shrink wrapping) instead of the entry and return blocks.
  bool enableShrinkWrapping(const MachineFunction &MF) const override {
    return true;
  }
  // The prologue goes at the top of the block and the epilogue before its
  // first terminator. Both can write flags (ADD S, XFR between S and X), so
  // neither goes where a flag is live: a branch on an earlier INR or DCR, or
  // a flag carried into the block.
  bool canUseAsPrologue(const MachineBasicBlock &MBB) const override;
  bool canUseAsEpilogue(const MachineBasicBlock &MBB) const override;

  // One STK per contiguous stretch of X, Y, Z, instead of a store per register.
  bool spillCalleeSavedRegisters(MachineBasicBlock &MBB,
                                 MachineBasicBlock::iterator MI,
                                 ArrayRef<CalleeSavedInfo> CSI,
                                 const TargetRegisterInfo *TRI) const override;

  bool
  restoreCalleeSavedRegisters(MachineBasicBlock &MBB,
                              MachineBasicBlock::iterator MI,
                              MutableArrayRef<CalleeSavedInfo> CSI,
                              const TargetRegisterInfo *TRI) const override;

  // The outgoing argument area is part of the frame, including when X is the
  // frame pointer, and ADJCALLSTACKDOWN/UP collapse to nothing. A function
  // with a variable-sized object has no reserved area: each call moves S.
  bool hasReservedCallFrame(const MachineFunction &MF) const override;

  MachineBasicBlock::iterator
  eliminateCallFramePseudoInstr(MachineFunction &MF, MachineBasicBlock &MBB,
                                MachineBasicBlock::iterator MI) const override;

  // Incoming stack arguments sit above the S that JSR left behind. In a
  // realigned function that S is in X; every other slot stays relative to S.
  // With a variable-sized object every slot is relative to X.
  StackOffset getFrameIndexReference(const MachineFunction &MF, int FI,
                                     Register &FrameReg) const override;

  // LDAB/STAB's indexed displacement is a signed byte. Byte objects have to
  // be nearest the final S or that displacement does not fit. This holds at
  // -O0, where the optional stack-symbol reordering does not run.
  bool orderFrameObjectsForCorrectness() const override { return true; }

  void
  orderFrameObjects(const MachineFunction &MF,
                    SmallVectorImpl<int> &ObjectsToAllocate) const override;

  // Indexed bignum displacements are a signed byte. Byte objects stay nearest
  // S; bignum objects take the next band. This is true when that band, plus
  // the outgoing call area, does not fit, so a slot has to be materialized.
  bool bignumIndexedFrameMayOverflow(const MachineFunction &MF) const;

  // Two ordinary spill slots for that materialization. They are not scavenging
  // indexes: PEI would place those nearest S and push byte accesses out of
  // their own signed byte.
  void processFunctionBeforeFrameFinalized(
      MachineFunction &MF, RegScavenger *RS = nullptr) const override;

protected:
  bool hasFPImpl(const MachineFunction &MF) const override;
};

} // namespace llvm

#endif
