//===-- CPU6InstrInfo.h - CPU6 Instruction Information ----------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_LIB_TARGET_CPU6_CPU6INSTRINFO_H
#define LLVM_LIB_TARGET_CPU6_CPU6INSTRINFO_H

#include "CPU6RegisterInfo.h"
#include "llvm/CodeGen/TargetInstrInfo.h"

#define GET_INSTRINFO_HEADER
#include "CPU6GenInstrInfo.inc"

namespace llvm {

class CPU6Subtarget;

// One side of a 0x46 instruction: a 16-bit address (A), an index register
// and a signed byte displacement (X), or a register (R).
enum class CPU6BignumSide { Abs, Idx, Reg };

// Addressing mode of a 0x46 instruction: the source side times 3 plus the
// destination side.
enum class CPU6BignumMode { AA, AX, AR, XA, XX, XR, RA, RX, RR };

inline CPU6BignumMode cpu6BignumMode(CPU6BignumSide Src, CPU6BignumSide Dst) {
  return static_cast<CPU6BignumMode>(static_cast<unsigned>(Src) * 3 +
                                     static_cast<unsigned>(Dst));
}
inline CPU6BignumSide cpu6BignumSrc(CPU6BignumMode Mode) {
  return static_cast<CPU6BignumSide>(static_cast<unsigned>(Mode) / 3);
}
inline CPU6BignumSide cpu6BignumDst(CPU6BignumMode Mode) {
  return static_cast<CPU6BignumSide>(static_cast<unsigned>(Mode) % 3);
}

// True when Opc is one selector of 0x46. Mode is which addressing form.
bool classifyCPU6Bignum(unsigned Opcode, CPU6BignumMode &Mode);

// The same selector as Opcode, in Mode.
unsigned cpu6BignumOpcode(unsigned Opcode, CPU6BignumMode Mode);

// A frame-slot access other than a 0x46 bignum. See CPU6FrameAccessTable in
// CPU6InstrCompiler.td.
struct CPU6FrameAccess {
  uint16_t Opcode;
  bool Disp16;
  uint16_t Wide;
  bool IsByte;
  bool IsLoad;
  bool IsStore;
};

// Null for an opcode that is not in the table.
const CPU6FrameAccess *getCPU6FrameAccess(unsigned Opcode);

// The accumulator and index forms that replace a word XFR or STR whose data
// register is A, B or X (CPU6ShrinkInstrs).
struct CPU6TransferForms {
  MCRegister Data;
  unsigned LdImm, LdAbs, LdIdx, LdIdxDisp, StAbs, StIdx, StIdxDisp;
  // The byte literal into the data register's low half, or 0.
  unsigned LdByteImm;
};

// Null for a data register other than A, B or X.
const CPU6TransferForms *getCPU6TransferForms(MCRegister Data);

inline bool isCPU6BignumIndexed(CPU6BignumMode Mode) {
  return cpu6BignumSrc(Mode) == CPU6BignumSide::Idx ||
         cpu6BignumDst(Mode) == CPU6BignumSide::Idx;
}

class CPU6InstrInfo : public CPU6GenInstrInfo {
  const CPU6RegisterInfo RI;

public:
  explicit CPU6InstrInfo(const CPU6Subtarget &STI);

  // The flag test taken exactly when Opc is not taken, or 0 if Opc is not one.
  static unsigned getOppositeBranch(unsigned Opc);

  // Whether Flag (rF, rL, rM or rV) is read at or after I before it is
  // written again, in MBB or by a successor that takes it live in.
  static bool isFlagLiveAt(const MachineBasicBlock &MBB,
                           MachineBasicBlock::const_iterator I,
                           MCRegister Flag);

  const CPU6RegisterInfo &getRegisterInfo() const { return RI; }

  void copyPhysReg(MachineBasicBlock &MBB, MachineBasicBlock::iterator MI,
                   const DebugLoc &DL, Register DestReg, Register SrcReg,
                   bool KillSrc, bool RenamableDest = false,
                   bool RenamableSrc = false) const override;

  void storeRegToStackSlot(
      MachineBasicBlock &MBB, MachineBasicBlock::iterator MI, Register SrcReg,
      bool IsKill, int FrameIndex, const TargetRegisterClass *RC, Register VReg,
      MachineInstr::MIFlag Flags = MachineInstr::NoFlags) const override;

  void loadRegFromStackSlot(
      MachineBasicBlock &MBB, MachineBasicBlock::iterator MI, Register DestReg,
      int FrameIndex, const TargetRegisterClass *RC, Register VReg,
      unsigned SubReg = 0,
      MachineInstr::MIFlag Flags = MachineInstr::NoFlags) const override;

  // A spilled register that is the whole result of CLR, or both the source
  // and the result of INR, DCR, IVR or SRR, becomes that instruction's
  // memory form on the slot: one instruction on (S),d instead of a reload,
  // the register form and a spill.
  MachineInstr *foldMemoryOperandImpl(MachineFunction &MF, MachineInstr &MI,
                                      ArrayRef<unsigned> Ops, int FrameIndex,
                                      MachineInstr *&CopyMI,
                                      LiveIntervals *LIS = nullptr,
                                      VirtRegMap *VRM = nullptr) const override;
  MachineInstr *foldMemoryOperandImpl(MachineFunction &MF, MachineInstr &MI,
                                      ArrayRef<unsigned> Ops,
                                      MachineInstr &LoadMI,
                                      MachineInstr *&CopyMI,
                                      LiveIntervals *LIS = nullptr,
                                      VirtRegMap *VRM = nullptr) const override;
  MachineInstr *optimizeLoadInstr(MachineInstr &MI,
                                  const MachineRegisterInfo *MRI,
                                  Register &FoldAsLoadDefReg,
                                  MachineInstr *&DefMI,
                                  MachineInstr *&CopyMI) const override;

  Register isLoadFromStackSlot(const MachineInstr &MI,
                               int &FrameIndex) const override;
  Register isStoreToStackSlot(const MachineInstr &MI,
                              int &FrameIndex) const override;

  bool expandPostRAPseudo(MachineInstr &MI) const override;

  unsigned getInstSizeInBytes(const MachineInstr &MI) const override;

  // The bytes MI loses, after allocation, when its operand OpNo is Reg (A, B
  // or X, or AL for a byte) instead of a register with no short form: a
  // CPU6TransferForms form, or a one-byte CompressPat form of a count op.
  unsigned getShortFormSaving(const MachineInstr &MI, unsigned OpNo,
                              MCRegister Reg) const;

  bool isReMaterializableImpl(const MachineInstr &MI) const override;

  // A copy into one byte half of a virtual register. The MachineScheduler
  // counts register pressure in whole words, so it would reorder a run of
  // such copies (a byte swap) into one that needs more registers.
  bool isSchedulingBoundary(const MachineInstr &MI,
                            const MachineBasicBlock *MBB,
                            const MachineFunction &MF) const override;

  void reMaterialize(MachineBasicBlock &MBB, MachineBasicBlock::iterator I,
                     Register DestReg, unsigned SubIdx,
                     const MachineInstr &Orig,
                     LaneBitmask UsedLanes) const override;

  bool isFunctionSafeToOutlineFrom(MachineFunction &MF,
                                   bool OutlineFromLinkOnceODRs) const override;
  bool shouldOutlineFromFunctionByDefault(MachineFunction &MF) const override;

  std::optional<std::unique_ptr<outliner::OutlinedFunction>>
  getOutliningCandidateInfo(
      const MachineModuleInfo &MMI,
      std::vector<outliner::Candidate> &RepeatedSequenceLocs,
      unsigned MinRepeats) const override;

  outliner::InstrType getOutliningTypeImpl(const MachineModuleInfo &MMI,
                                           MachineBasicBlock::iterator &MBBI,
                                           unsigned Flags) const override;

  void buildOutlinedFrame(MachineBasicBlock &MBB, MachineFunction &MF,
                          const outliner::OutlinedFunction &OF) const override;

  MachineBasicBlock::iterator
  insertOutlinedCall(Module &M, MachineBasicBlock &MBB,
                     MachineBasicBlock::iterator &It, MachineFunction &MF,
                     outliner::Candidate &C) const override;

  bool analyzeBranch(MachineBasicBlock &MBB, MachineBasicBlock *&TBB,
                     MachineBasicBlock *&FBB,
                     SmallVectorImpl<MachineOperand> &Cond,
                     bool AllowModify = false) const override;
  unsigned removeBranch(MachineBasicBlock &MBB,
                        int *BytesRemoved = nullptr) const override;
  unsigned insertBranch(MachineBasicBlock &MBB, MachineBasicBlock *TBB,
                        MachineBasicBlock *FBB, ArrayRef<MachineOperand> Cond,
                        const DebugLoc &DL,
                        int *BytesAdded = nullptr) const override;
  bool
  reverseBranchCondition(SmallVectorImpl<MachineOperand> &Cond) const override;

  MachineBasicBlock *getBranchDestBlock(const MachineInstr &MI) const override;
  bool isBranchOffsetInRange(unsigned BranchOpc,
                             int64_t BrOffset) const override;
  void insertIndirectBranch(MachineBasicBlock &MBB,
                            MachineBasicBlock &NewDestBB,
                            MachineBasicBlock &RestoreBB, const DebugLoc &DL,
                            int64_t BrOffset = 0,
                            RegScavenger *RS = nullptr) const override;
};

} // namespace llvm

#endif
