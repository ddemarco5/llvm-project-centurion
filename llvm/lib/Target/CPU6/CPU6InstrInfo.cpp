//===-- CPU6InstrInfo.cpp - CPU6 Instruction Information --------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "CPU6InstrInfo.h"
#include "CPU6Subtarget.h"
#include "MCTargetDesc/CPU6MCTargetDesc.h"
#include "llvm/ADT/ArrayRef.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/Statistic.h"
#include "llvm/CodeGen/LivePhysRegs.h"
#include "llvm/CodeGen/MachineFrameInfo.h"
#include "llvm/CodeGen/MachineInstrBuilder.h"
#include "llvm/CodeGen/MachineMemOperand.h"
#include "llvm/IR/Module.h"
#include "llvm/Support/ErrorHandling.h"
#include "llvm/Target/TargetMachine.h"

#define GET_INSTRINFO_CTOR_DTOR
#include "CPU6GenInstrInfo.inc"

using namespace llvm;

#define DEBUG_TYPE "cpu6-instr-info"

STATISTIC(NumByteDirect, "Byte accesses through their own AL or BL");
STATISTIC(NumByteCopied, "Byte accesses copied through a free AL or BL");
STATISTIC(NumByteParked, "Byte accesses that park a live AL or BL");
STATISTIC(NumIdxDirect, "Indexed accesses whose data is A, B or X");
STATISTIC(NumIdxCopied, "Indexed accesses copied through a free register");
STATISTIC(NumIdxParked, "Indexed byte accesses that park a live AL or BL");
STATISTIC(NumIdxStepped, "Indexed word accesses with a separate INR or DCR");

CPU6InstrInfo::CPU6InstrInfo(const CPU6Subtarget &STI)
    : CPU6GenInstrInfo(STI, RI, CPU6::ADJCALLSTACKDOWN, CPU6::ADJCALLSTACKUP),
      RI() {}

// The generated table names opcodes without the CPU6:: prefix.
namespace llvm::CPU6 {
namespace {
struct CPU6BignumEntry {
  uint16_t Opcode;
  uint8_t Sel;
  uint8_t Mode;
};
#define GET_CPU6BignumTable_DECL
#define GET_CPU6BignumTable_IMPL
#include "CPU6GenSearchableTables.inc"
} // namespace

using llvm::CPU6FrameAccess;
#define GET_CPU6FrameAccessTable_IMPL
#include "CPU6GenSearchableTables.inc"

namespace {
// The indexed load/store pseudos. See CPU6IndexedMemTable in
// CPU6InstrCompiler.td.
struct CPU6IndexedMem {
  uint16_t Pseudo;
  uint16_t A, B, X;
  bool IsStore;
  bool IsPre;
  bool IsByte;
};
#define GET_CPU6IndexedMemTable_DECL
#define GET_CPU6IndexedMemTable_IMPL
#include "CPU6GenSearchableTables.inc"

// A flag-test branch and its inverse. See CPU6OppositeBranchTable in
// CPU6InstrControl.td.
struct CPU6OppositeBranch {
  uint16_t Opcode;
  uint16_t Opposite;
};
#define GET_CPU6OppositeBranchTable_DECL
#define GET_CPU6OppositeBranchTable_IMPL
#include "CPU6GenSearchableTables.inc"
} // namespace
} // namespace llvm::CPU6

const CPU6FrameAccess *llvm::getCPU6FrameAccess(unsigned Opcode) {
  return CPU6::getCPU6FrameAccess(Opcode);
}

static const CPU6TransferForms Transfers[] = {
    {CPU6::rA, CPU6::LDA_0, CPU6::LDA_1, CPU6::LDA_5_0, CPU6::LDA_5_8,
     CPU6::STA_1, CPU6::STA_5_0, CPU6::STA_5_8, CPU6::LDAB_0},
    {CPU6::rB, CPU6::LDB_0, CPU6::LDB_1, CPU6::LDB_5_0, CPU6::LDB_5_8,
     CPU6::STB_1, CPU6::STB_5_0, CPU6::STB_5_8, CPU6::LDBB_0},
    {CPU6::rX, CPU6::LDX_0, CPU6::LDX_1, CPU6::LDX_5_0, CPU6::LDX_5_8,
     CPU6::STX_1, CPU6::STX_5_0, CPU6::STX_5_8, 0},
};

const CPU6TransferForms *llvm::getCPU6TransferForms(MCRegister Data) {
  const CPU6TransferForms *F = find_if(
      Transfers, [&](const CPU6TransferForms &T) { return T.Data == Data; });
  return F == std::end(Transfers) ? nullptr : F;
}

bool llvm::classifyCPU6Bignum(unsigned Opcode, CPU6BignumMode &Mode) {
  const CPU6::CPU6BignumEntry *E = CPU6::getCPU6BignumEntry(Opcode);
  if (!E)
    return false;
  Mode = static_cast<CPU6BignumMode>(E->Mode);
  return true;
}

unsigned llvm::cpu6BignumOpcode(unsigned Opcode, CPU6BignumMode Mode) {
  const CPU6::CPU6BignumEntry *E = CPU6::getCPU6BignumEntry(Opcode);
  assert(E && "not a CPU6 bignum opcode");
  return CPU6::getCPU6BignumEntryBySelMode(E->Sel, static_cast<unsigned>(Mode))
      ->Opcode;
}

bool CPU6InstrInfo::isFlagLiveAt(const MachineBasicBlock &MBB,
                                 MachineBasicBlock::const_iterator I,
                                 MCRegister Flag) {
  const TargetRegisterInfo &TRI =
      *MBB.getParent()->getSubtarget().getRegisterInfo();
  for (; I != MBB.end(); ++I) {
    if (I->isDebugInstr())
      continue;
    if (I->readsRegister(Flag, &TRI))
      return true;
    if (I->modifiesRegister(Flag, &TRI))
      return false;
  }
  return any_of(MBB.successors(),
                [&](const MachineBasicBlock *S) { return S->isLiveIn(Flag); });
}

void CPU6InstrInfo::copyPhysReg(MachineBasicBlock &MBB,
                                MachineBasicBlock::iterator MI,
                                const DebugLoc &DL, Register DestReg,
                                Register SrcReg, bool KillSrc,
                                bool RenamableDest, bool RenamableSrc) const {
  // A COPY becomes a real move here; the printer cannot encode COPY. The
  // word move is XFR, (outs dest), (ins src), printed "XFR src,dest", so
  // BuildMI's destination is the out operand and addReg appends the source.
  //
  // XFR and XFRB set Minus and Value from the value moved. A copy is not
  // supposed to touch the flags, and PHI elimination puts a select's copies
  // at the end of the compare's block, between the compare and its branch.
  // There a word copy goes through the stack instead: STK and POP leave the
  // flags alone. There is no such byte form, and no word form for S, the
  // stack pointer itself.
  bool FlagsLive =
      isFlagLiveAt(MBB, MI, CPU6::rM) || isFlagLiveAt(MBB, MI, CPU6::rV);
  if (CPU6::GPRRegClass.contains(DestReg, SrcReg)) {
    if (FlagsLive) {
      if (DestReg == CPU6::rS || SrcReg == CPU6::rS)
        reportFatalUsageError(
            "CPU6 cannot copy S while Minus or Value is live");
      BuildMI(MBB, MI, DL, get(CPU6::STK))
          .addReg(SrcReg, getKillRegState(KillSrc))
          .addImm(1);
      BuildMI(MBB, MI, DL, get(CPU6::POP), DestReg).addImm(1);
      return;
    }
    BuildMI(MBB, MI, DL, get(CPU6::XFR), DestReg)
        .addReg(SrcReg, getKillRegState(KillSrc));
    return;
  }

  // Byte move is XFRB, same operand order. Any byte register can be either
  // side, upper or lower half.
  if (CPU6::GPRBRegClass.contains(DestReg, SrcReg)) {
    if (FlagsLive)
      reportFatalUsageError(
          "CPU6 cannot copy a byte register while Minus or Value is live");
    BuildMI(MBB, MI, DL, get(CPU6::XFRB), DestReg)
        .addReg(SrcReg, getKillRegState(KillSrc));
    return;
  }

  reportFatalUsageError("CPU6 cannot copy between a word and a byte register");
}

// The rest of a spill or reload: the slot by frame index, displacement 0, the
// slot's memory operand, and Flags. The prologue inserter lays spill slots out
// with the locals, and eliminateFrameIndex swaps the index for its distance
// from S. Spill code is never read for its flags. The built instruction
// carries the flag implicit-defs of its opcode, and the register allocator
// asserts that every def of a spill it deletes (a redundant one) is dead.
static void addSlotAccess(MachineInstrBuilder &MIB, int FrameIndex,
                          MachineMemOperand::Flags Access,
                          MachineInstr::MIFlag Flags) {
  MachineFunction &MF = *MIB->getMF();
  const MachineFrameInfo &MFI = MF.getFrameInfo();
  MIB.addFrameIndex(FrameIndex)
      .addImm(0)
      .addMemOperand(MF.getMachineMemOperand(
          MachinePointerInfo::getFixedStack(MF, FrameIndex), Access,
          MFI.getObjectSize(FrameIndex), MFI.getObjectAlign(FrameIndex)))
      .setMIFlags(Flags);
  for (MachineOperand &MO : MIB->implicit_operands())
    if (MO.isReg() && MO.isDef())
      MO.setIsDead();
}

void CPU6InstrInfo::storeRegToStackSlot(MachineBasicBlock &MBB,
                                        MachineBasicBlock::iterator MI,
                                        Register SrcReg, bool IsKill,
                                        int FrameIndex,
                                        const TargetRegisterClass *RC, Register,
                                        MachineInstr::MIFlag Flags) const {
  // STR (S),disp stores any word register without going through A. It does
  // not move S, so offsets stay valid, unlike STK. A byte register has no
  // such store; STBYTEfi goes through AL or BL after allocation.
  unsigned Opc;
  if (CPU6::GPRRegClass.hasSubClassEq(RC))
    Opc = CPU6::STRidx;
  else if (CPU6::GPRBRegClass.hasSubClassEq(RC))
    Opc = CPU6::STBYTEfi;
  else
    reportFatalInternalError("CPU6 cannot spill this register class");
  MachineInstrBuilder MIB = BuildMI(MBB, MI, DebugLoc(), get(Opc))
                                .addReg(SrcReg, getKillRegState(IsKill));
  addSlotAccess(MIB, FrameIndex, MachineMemOperand::MOStore, Flags);
}

void CPU6InstrInfo::loadRegFromStackSlot(MachineBasicBlock &MBB,
                                         MachineBasicBlock::iterator MI,
                                         Register DestReg, int FrameIndex,
                                         const TargetRegisterClass *RC,
                                         Register, unsigned,
                                         MachineInstr::MIFlag Flags) const {
  // The reload: XFR (S),disp is the indexed load into any word register.
  // LDBYTEfi is the byte reload, through AL or BL after allocation.
  unsigned Opc;
  if (CPU6::GPRRegClass.hasSubClassEq(RC))
    Opc = CPU6::XFRidx;
  else if (CPU6::GPRBRegClass.hasSubClassEq(RC))
    Opc = CPU6::LDBYTEfi;
  else
    reportFatalInternalError("CPU6 cannot reload this register class");
  MachineInstrBuilder MIB = BuildMI(MBB, MI, DebugLoc(), get(Opc), DestReg);
  addSlotAccess(MIB, FrameIndex, MachineMemOperand::MOLoad, Flags);
}

// A word ALU op whose source, operand 1, is in a slot reads it through its
// (r)+d form, mem op dst: the register form's src op dst, and for SUB and CMP
// src - dst (alu-mem.s). The destination, tied to operand 2, stays a
// register.
static const std::pair<unsigned, unsigned> AluFolds[] = {
    {CPU6::ADD, CPU6::ADDidx}, {CPU6::SUB, CPU6::SUBidx},
    {CPU6::AND, CPU6::ANDidx}, {CPU6::ORI, CPU6::ORIidx},
    {CPU6::ORE, CPU6::OREidx}, {CPU6::CMP, CPU6::CMPidx}};

static bool isAluSourceFold(const MachineInstr &MI, ArrayRef<unsigned> Ops) {
  return Ops.size() == 1 && Ops[0] == 1 &&
         any_of(AluFolds, [&](auto P) { return P.first == MI.getOpcode(); });
}

MachineInstr *
CPU6InstrInfo::foldMemoryOperandImpl(MachineFunction &MF, MachineInstr &MI,
                                     ArrayRef<unsigned> Ops, int FrameIndex,
                                     MachineInstr *&CopyMI, LiveIntervals *LIS,
                                     VirtRegMap *VRM) const {
  // CenREE (memfold-ops.s): the memory forms compute what the register forms
  // do, with the same count field: INR, DCR and SRR by n + 1, CLR writes n,
  // IVR inverts; rmw-mem.s adds SLR by n + 1. CLR reads nothing; the others
  // read the slot they write.
  for (auto [RegOpc, IdxOpc] : AluFolds) {
    if (MI.getOpcode() != RegOpc)
      continue;
    if (!isAluSourceFold(MI, Ops))
      return nullptr;
    MachineInstrBuilder MIB =
        BuildMI(*MI.getParent(), MI, MI.getDebugLoc(), get(IdxOpc))
            .add(MI.getOperand(0))
            .addFrameIndex(FrameIndex)
            .addImm(0)
            .add(MI.getOperand(2));
    for (MachineOperand &MO : MIB->implicit_operands())
      if (MO.isReg() && MO.isDef()) {
        const MachineOperand *Old = MI.findRegisterDefOperand(MO.getReg(), &RI);
        MO.setIsDead(!Old || Old->isDead());
      }
    return MIB;
  }

  unsigned MemOpc;
  bool ReadsSlot = true;
  int64_t Count = -1;
  switch (MI.getOpcode()) {
  case CPU6::ADDimm: {
    // Before CPU6ShrinkInstrs an increment is ADD r,r,k. Its source and
    // result are separate operands; both have to be the spilled register.
    const MachineOperand &K = MI.getOperand(2);
    if (!K.isImm() || K.getImm() == 0 || K.getImm() < -16 || K.getImm() > 16)
      return nullptr;
    if (!is_contained(Ops, 0u) || !is_contained(Ops, 1u))
      return nullptr;
    MemOpc = K.getImm() > 0 ? CPU6::INRidx : CPU6::DCRidx;
    Count = (K.getImm() > 0 ? K.getImm() : -K.getImm()) - 1;
    break;
  }
  case CPU6::INR:
    MemOpc = CPU6::INRidx;
    break;
  case CPU6::DCR:
    MemOpc = CPU6::DCRidx;
    break;
  case CPU6::IVR:
    MemOpc = CPU6::IVRidx;
    break;
  case CPU6::SRR:
    MemOpc = CPU6::SRRidx;
    break;
  case CPU6::SLR:
    MemOpc = CPU6::SLRidx;
    break;
  case CPU6::CLR:
    MemOpc = CPU6::CLRidx;
    ReadsSlot = false;
    break;
  default:
    return nullptr;
  }
  // Operand 0 is the result. INR, DCR, IVR and SRR read operand 1, which is
  // tied to it and so is the same register: the spiller passes only the
  // result (a tied use is left out), and folding it folds both. A source
  // folded without the result would leave the result in a register.
  auto Foldable = [&](unsigned Op) {
    return Op == 0 || (ReadsSlot && Op == 1);
  };
  if (!all_of(Ops, Foldable) || !is_contained(Ops, 0u))
    return nullptr;
  // The flags then come from the slot's value instead of a register's, which
  // is the same value; the fold is still left out when a flag is read.
  for (const MachineOperand &MO : MI.implicit_operands())
    if (MO.isReg() && MO.isDef() && !MO.isDead())
      return nullptr;
  if (Count < 0)
    Count = MI.getOperand(ReadsSlot ? 2 : 1).getImm();
  MachineInstrBuilder MIB =
      BuildMI(*MI.getParent(), MI, MI.getDebugLoc(), get(MemOpc))
          .addFrameIndex(FrameIndex)
          .addImm(0)
          .addImm(Count);
  for (MachineOperand &MO : MIB->implicit_operands())
    if (MO.isReg() && MO.isDef())
      MO.setIsDead();
  return MIB;
}

// The spiller repeats a load of an incoming argument slot in place of a
// reload (isReMaterializableImpl). A word ALU source reads that slot directly,
// as it reads a spill slot. Only that fold: the count ops write the slot they
// read, and an argument slot is left as the caller wrote it.
MachineInstr *CPU6InstrInfo::foldMemoryOperandImpl(
    MachineFunction &MF, MachineInstr &MI, ArrayRef<unsigned> Ops,
    MachineInstr &LoadMI, MachineInstr *&CopyMI, LiveIntervals *LIS,
    VirtRegMap *VRM) const {
  int FI;
  if ((LoadMI.getOpcode() != CPU6::XFRidx &&
       LoadMI.getOpcode() != CPU6::LDAfi) ||
      !isLoadFromStackSlot(LoadMI, FI) ||
      !MF.getFrameInfo().isImmutableObjectIndex(FI) ||
      !isAluSourceFold(MI, Ops))
    return nullptr;
  return foldMemoryOperandImpl(MF, MI, Ops, FI, CopyMI, LIS, VRM);
}

// Folding a load into its user before allocation would select the tied
// memory-source ALU forms, which cost copies (OPTIMIZATION_PLAN O5.1).
MachineInstr *CPU6InstrInfo::optimizeLoadInstr(MachineInstr &MI,
                                               const MachineRegisterInfo *MRI,
                                               Register &FoldAsLoadDefReg,
                                               MachineInstr *&DefMI,
                                               MachineInstr *&CopyMI) const {
  return nullptr;
}

// Every frame-slot access is the data register, the frame index as base, and
// a displacement. Only a zero displacement is the slot itself.
static Register frameSlotAccess(const MachineInstr &MI, int &FrameIndex) {
  if (MI.getOperand(1).isFI() && MI.getOperand(2).isImm() &&
      MI.getOperand(2).getImm() == 0) {
    FrameIndex = MI.getOperand(1).getIndex();
    return MI.getOperand(0).getReg();
  }
  return Register();
}

Register CPU6InstrInfo::isLoadFromStackSlot(const MachineInstr &MI,
                                            int &FrameIndex) const {
  const CPU6FrameAccess *FA = getCPU6FrameAccess(MI.getOpcode());
  if (!FA || !FA->IsLoad)
    return Register();
  return frameSlotAccess(MI, FrameIndex);
}

Register CPU6InstrInfo::isStoreToStackSlot(const MachineInstr &MI,
                                           int &FrameIndex) const {
  const CPU6FrameAccess *FA = getCPU6FrameAccess(MI.getOpcode());
  if (!FA || !FA->IsStore)
    return Register();
  return frameSlotAccess(MI, FrameIndex);
}

// OREB src,dst is dst ^= src. Three of them exchange two byte registers
// without a third.
static void swapBytes(const CPU6InstrInfo &TII, MachineBasicBlock &MBB,
                      MachineBasicBlock::iterator I, const DebugLoc &DL,
                      Register R1, Register R2) {
  BuildMI(MBB, I, DL, TII.get(CPU6::OREB), R2).addReg(R1).addReg(R2);
  BuildMI(MBB, I, DL, TII.get(CPU6::OREB), R1).addReg(R2).addReg(R1);
  BuildMI(MBB, I, DL, TII.get(CPU6::OREB), R2).addReg(R1).addReg(R2);
}

// The registers live just before MI, stepped back from the block's end.
static void liveBefore(LivePhysRegs &Live, MachineInstr &MI) {
  MachineBasicBlock &MBB = *MI.getParent();
  Live.addLiveOuts(MBB);
  for (MachineInstr &I : llvm::reverse(MBB)) {
    if (&I == &MI)
      break;
    Live.stepBackward(I);
  }
}

// LDBYTE* and STBYTE*. webCenREE rrfetchb has no memory mode, so the byte
// goes through LDAB/STAB (AL) or LDBB/STBB (BL). When the data register is
// one of them, the access uses it directly. Otherwise a free one carries the
// byte through XFRB. The pseudo does not touch an accumulator until it is
// expanded, so one is live across it exactly when something after it still
// reads it; the base register is read by the access, so an accumulator
// inside it is live too. With both live, an accumulator outside the base is
// parked in the data register and swapped back. That writes the data
// register before the access, so when the data register is part of the base
// (a load into the low byte of its own pointer, say) the accumulator's word
// goes to the stack instead: STK, the access through the accumulator, XFRB
// between it and the data register, POP. STK and POP leave the flags alone,
// and the base is not S, which no byte register is part of.
static bool expandByteAccess(const CPU6InstrInfo &TII, MachineInstr &MI) {
  MachineBasicBlock &MBB = *MI.getParent();
  const DebugLoc &DL = MI.getDebugLoc();
  const TargetRegisterInfo &TRI = TII.getRegisterInfo();
  unsigned Opc = MI.getOpcode();
  const bool Abs = Opc == CPU6::LDBYTEabs || Opc == CPU6::STBYTEabs;
  const bool IsStore = Opc == CPU6::STBYTEfi || Opc == CPU6::STBYTEabs;
  const Register Reg = MI.getOperand(0).getReg();
  const bool KillReg = IsStore && MI.getOperand(0).isKill();
  const Register Base = Abs ? Register() : MI.getOperand(1).getReg();
  auto InBase = [&](Register R) { return Base && TRI.regsOverlap(R, Base); };

  auto Emit = [&](Register Acc, bool Kill) {
    static constexpr unsigned Opcodes[2][2][2] = {
        {{CPU6::LDABfi, CPU6::LDABabs}, {CPU6::LDBBfi, CPU6::LDBBabs}},
        {{CPU6::STABfi, CPU6::STABabs}, {CPU6::STBBfi, CPU6::STBBabs}}};
    const MCInstrDesc &Desc = TII.get(Opcodes[IsStore][Acc == CPU6::rBL][Abs]);
    MachineInstrBuilder B =
        IsStore ? BuildMI(MBB, MI, DL, Desc).addReg(Acc, getKillRegState(Kill))
                : BuildMI(MBB, MI, DL, Desc, Acc);
    B.add(MI.getOperand(1));
    if (!Abs)
      B.add(MI.getOperand(2));
    B.cloneMemRefs(MI);
  };
  auto Xfrb = [&](Register Dst, Register Src, bool Kill) {
    BuildMI(MBB, MI, DL, TII.get(CPU6::XFRB), Dst)
        .addReg(Src, getKillRegState(Kill));
  };

  const Register Accs[] = {CPU6::rAL, CPU6::rBL};
  if (is_contained(Accs, Reg)) {
    ++NumByteDirect;
    Emit(Reg, KillReg);
    MI.eraseFromParent();
    return true;
  }
  LivePhysRegs Live(TRI);
  liveBefore(Live, MI);
  for (Register Acc : Accs) {
    if (Live.contains(Acc))
      continue;
    ++NumByteCopied;
    if (IsStore)
      Xfrb(Acc, Reg, KillReg);
    Emit(Acc, /*Kill=*/true);
    if (!IsStore)
      Xfrb(Reg, Acc, /*Kill=*/true);
    MI.eraseFromParent();
    return true;
  }
  ++NumByteParked;
  Register Acc = InBase(CPU6::rAL) ? CPU6::rBL : CPU6::rAL;
  if (InBase(Reg)) {
    // Acc is outside the base and Reg is inside it, so Acc's word does not
    // hold Reg and the POP cannot undo the load.
    Register AccWord = Acc == CPU6::rAL ? CPU6::rA : CPU6::rB;
    BuildMI(MBB, MI, DL, TII.get(CPU6::STK)).addReg(AccWord).addImm(1);
    if (IsStore)
      Xfrb(Acc, Reg, KillReg);
    Emit(Acc, /*Kill=*/IsStore);
    if (!IsStore)
      Xfrb(Reg, Acc, /*Kill=*/true);
    BuildMI(MBB, MI, DL, TII.get(CPU6::POP), AccWord).addImm(1);
    MI.eraseFromParent();
    return true;
  }
  if (IsStore)
    swapBytes(TII, MBB, MI, DL, Reg, Acc);
  else
    Xfrb(Reg, Acc, /*Kill=*/false);
  Emit(Acc, /*Kill=*/false);
  swapBytes(TII, MBB, MI, DL, Reg, Acc);
  MI.eraseFromParent();
  return true;
}

// The writeback opcodes for each pseudo, in CPU6IndexedMemTable: the A, B,
// and X forms; a byte opcode has no X form. The data register of LDA_I and its
// twins is implicit, so the pseudo exists until allocation has picked a
// register.
using IdxMem = CPU6::CPU6IndexedMem;

static Register idxAcc(const IdxMem &M, unsigned Slot) {
  if (M.IsByte)
    return Slot ? CPU6::rBL : CPU6::rAL;
  return Slot == 0 ? CPU6::rA : Slot == 1 ? CPU6::rB : CPU6::rX;
}

static unsigned idxOpc(const IdxMem &M, unsigned Slot) {
  return Slot == 0 ? M.A : Slot == 1 ? M.B : M.X;
}

// LDW_POST / LDB_POST and the store and pre-decrement twins. The accumulator
// is the data register, or any other one LivePhysRegs::available reports
// free (a live subregister counts: LDA_I writes all of A). A byte whose
// accumulators are both live uses the same exchange as a byte spill. A word
// with none free is a plain XFR/STR plus INR/DCR, the code before the fold.
static bool expandIndexedMem(const CPU6InstrInfo &TII, MachineInstr &MI) {
  const IdxMem *M = CPU6::getCPU6IndexedMem(MI.getOpcode());
  if (!M)
    return false;

  const TargetRegisterInfo &TRI = TII.getRegisterInfo();
  MachineBasicBlock &MBB = *MI.getParent();
  const DebugLoc &DL = MI.getDebugLoc();
  // Load operands are dst, wb, base. Store operands are wb, base, val.
  Register Data =
      M->IsStore ? MI.getOperand(2).getReg() : MI.getOperand(0).getReg();
  Register WB = MI.getOperand(M->IsStore ? 0 : 1).getReg();
  Register Base = MI.getOperand(M->IsStore ? 1 : 2).getReg();
  assert(WB == Base && "indexed writeback is tied to the base");
  // earlyclobber keeps the data register off the pointer. LDA_I (A) would
  // write both results to A.
  if (TRI.regsOverlap(Data, Base))
    reportFatalInternalError("CPU6 indexed operand overlaps the pointer");

  const unsigned N = M->IsByte ? 2 : 3;
  auto xfer = [&](Register Dst, Register Src, bool Kill) {
    BuildMI(MBB, MI, DL, TII.get(M->IsByte ? CPU6::XFRB : CPU6::XFR), Dst)
        .addReg(Src, getKillRegState(Kill));
  };
  auto emit = [&](unsigned Slot) {
    BuildMI(MBB, MI, DL, TII.get(idxOpc(*M, Slot)), WB)
        .addReg(Base)
        .cloneMemRefs(MI);
  };

  for (unsigned Slot = 0; Slot < N; ++Slot) {
    if (idxAcc(*M, Slot) != Data)
      continue;
    ++NumIdxDirect;
    emit(Slot);
    MI.eraseFromParent();
    return true;
  }

  LivePhysRegs Live(TRI);
  liveBefore(Live, MI);
  const MachineRegisterInfo &MRI = MI.getMF()->getRegInfo();
  for (unsigned Slot = 0; Slot < N; ++Slot) {
    Register Acc = idxAcc(*M, Slot);
    if (TRI.regsOverlap(Acc, Base) || !Live.available(MRI, Acc))
      continue;
    ++NumIdxCopied;
    if (M->IsStore)
      xfer(Acc, Data, MI.getOperand(2).isKill());
    emit(Slot);
    if (!M->IsStore && !MI.getOperand(0).isDead())
      xfer(Data, Acc, true);
    MI.eraseFromParent();
    return true;
  }

  // Park the accumulator that is not the pointer. swapBytes restores it.
  if (M->IsByte) {
    ++NumIdxParked;
    unsigned Slot = TRI.regsOverlap(Base, CPU6::rA) ? 1 : 0;
    Register Acc = idxAcc(*M, Slot);
    if (TRI.regsOverlap(Data, Acc))
      reportFatalInternalError("CPU6 indexed byte op has no accumulator");
    if (M->IsStore)
      swapBytes(TII, MBB, MI, DL, Data, Acc);
    else
      xfer(Data, Acc, false);
    emit(Slot);
    swapBytes(TII, MBB, MI, DL, Data, Acc);
    MI.eraseFromParent();
    return true;
  }

  // INR/DCR's count nibble is the distance minus one. A word steps by 2.
  // Pre-decrement steps first so the access sees the new address. The data
  // register is not the pointer, so the stored value survives the step.
  auto step = [&](bool Pre) {
    BuildMI(MBB, MI, DL, TII.get(Pre ? CPU6::DCR : CPU6::INR), WB)
        .addReg(Base)
        .addImm(1);
  };
  ++NumIdxStepped;
  if (M->IsPre)
    step(true);
  if (M->IsStore)
    BuildMI(MBB, MI, DL, TII.get(CPU6::STRidx))
        .addReg(Data, getKillRegState(MI.getOperand(2).isKill()))
        .addReg(Base)
        .addImm(0)
        .cloneMemRefs(MI);
  else
    BuildMI(MBB, MI, DL, TII.get(CPU6::XFRidx), Data)
        .addReg(Base)
        .addImm(0)
        .cloneMemRefs(MI);
  if (!M->IsPre)
    step(false);
  MI.eraseFromParent();
  return true;
}

bool CPU6InstrInfo::expandPostRAPseudo(MachineInstr &MI) const {
  // Frame indices are already displacements here; the prologue inserter ran
  // first.
  switch (MI.getOpcode()) {
  case CPU6::LDBYTEfi:
  case CPU6::LDBYTEabs:
  case CPU6::STBYTEfi:
  case CPU6::STBYTEabs:
    return expandByteAccess(*this, MI);
  default:
    return expandIndexedMem(*this, MI);
  }
}

unsigned CPU6InstrInfo::getShortFormSaving(const MachineInstr &MI,
                                           unsigned OpNo,
                                           MCRegister Reg) const {
  unsigned Opc = MI.getOpcode();
  switch (Opc) {
  case CPU6::XFRimm:
  case CPU6::XFRabs:
  case CPU6::STRmem:
  case CPU6::XFRidx:
  case CPU6::STRidx: {
    const CPU6TransferForms *F = getCPU6TransferForms(Reg);
    if (OpNo != 0 || !F)
      return 0;
    unsigned Short = 0;
    if (Opc == CPU6::XFRimm) {
      Short = F->LdImm;
    } else if (Opc == CPU6::XFRabs) {
      Short = F->LdAbs;
    } else if (Opc == CPU6::STRmem) {
      Short = F->StAbs;
    } else {
      bool IsLoad = Opc == CPU6::XFRidx;
      const MachineOperand &Base = MI.getOperand(1);
      const MachineOperand &Disp = MI.getOperand(2);
      if (!Disp.isImm())
        return 0;
      int64_t D = Disp.getImm();
      if (Base.isReg() && D == 0) {
        Short = IsLoad ? F->LdIdx : F->StIdx;
      } else {
        // A slot's offset from S is known only after frame lowering. It is
        // no more than the frame's size.
        if (Base.isFI())
          D += MI.getMF()->getFrameInfo().estimateStackSize(*MI.getMF());
        if (!isInt<8>(D))
          return 0;
        Short = IsLoad ? F->LdIdxDisp : F->StIdxDisp;
      }
    }
    return get(Opc).getSize() - get(Short).getSize();
  }
  // The one-byte CompressPat forms: a count of 0 on A or AL, and INR or DCR
  // on X.
  case CPU6::INR:
  case CPU6::DCR:
  case CPU6::CLR:
  case CPU6::IVR:
  case CPU6::SRR:
  case CPU6::SLR:
  case CPU6::INRB:
  case CPU6::DCRB:
  case CPU6::CLRB:
  case CPU6::SRRB:
  case CPU6::SLRB:
  case CPU6::IVRB: {
    bool OnX = Reg == CPU6::rX && (Opc == CPU6::INR || Opc == CPU6::DCR);
    if (OpNo != 0 || (Reg != CPU6::rA && Reg != CPU6::rAL && !OnX))
      return 0;
    // IVRB has no count.
    const MachineOperand &Count =
        MI.getOperand(MI.getNumExplicitOperands() - 1);
    if (Opc != CPU6::IVRB && (!Count.isImm() || Count.getImm() != 0))
      return 0;
    return get(Opc).getSize() - 1;
  }
  case CPU6::ADDimm: {
    // CPU6ShrinkInstrs makes an in-place ADD of 1 or -1 an INR or DCR with a
    // count of 0, so the sum and the addend both count.
    const MachineOperand &Imm = MI.getOperand(2);
    if (OpNo > 1 || !Imm.isImm() || (Imm.getImm() != 1 && Imm.getImm() != -1) ||
        (Reg != CPU6::rA && Reg != CPU6::rX))
      return 0;
    return get(CPU6::INR).getSize() - 1;
  }
  default:
    return 0;
  }
}

#define GEN_CHECK_COMPRESS_INSTR
#include "CPU6GenCompressInstEmitter.inc"

// The size the AsmPrinter emits: every CompressPat target is a one-byte op.
unsigned CPU6InstrInfo::getInstSizeInBytes(const MachineInstr &MI) const {
  if (MI.isInlineAsm())
    return getInlineAsmLength(MI.getOperand(0).getSymbolName(),
                              MI.getMF()->getTarget().getMCAsmInfo());
  if (isCompressibleInst(MI, MI.getMF()->getSubtarget<CPU6Subtarget>()))
    return 1;
  switch (MI.getOpcode()) {
  case CPU6::USUBSAT:
  case CPU6::USUBSATB:
  case CPU6::USUBSATimm:
  case CPU6::UADDSAT:
  case CPU6::UADDSATB:
  case CPU6::UADDSATimm: {
    // CPU6AsmPrinter::emitSaturating: the operation, the branch, then CLR
    // (and DCR for an add). SUB A,B is SAB, ADD A,B is AAB, and CLR A,0 and
    // DCR A,0 are CLA and DCA (CLAB and DCAB on AL), one byte each.
    unsigned Opc = MI.getOpcode();
    bool Byte = Opc == CPU6::USUBSATB || Opc == CPU6::UADDSATB;
    bool Add = Opc == CPU6::UADDSAT || Opc == CPU6::UADDSATB ||
               Opc == CPU6::UADDSATimm;
    bool Imm = Opc == CPU6::USUBSATimm || Opc == CPU6::UADDSATimm;
    Register Dst = MI.getOperand(0).getReg();
    Register Acc = Byte ? CPU6::rAL : CPU6::rA;
    unsigned Size = MI.getDesc().getSize();
    if (!Imm && MI.getOperand(1).getReg() == Acc &&
        Dst == (Byte ? CPU6::rBL : CPU6::rB))
      --Size;
    if (Dst == Acc)
      Size -= Add ? 2 : 1;
    return Size;
  }
  }
  return MI.getDesc().getSize();
}

static bool flagDefsDead(const MachineInstr &MI) {
  for (const MachineOperand &MO : MI.implicit_operands())
    if (MO.isReg() && MO.isDef() && !MO.isDead())
      return false;
  return true;
}

bool CPU6InstrInfo::isSchedulingBoundary(const MachineInstr &MI,
                                         const MachineBasicBlock *MBB,
                                         const MachineFunction &MF) const {
  if (TargetInstrInfo::isSchedulingBoundary(MI, MBB, MF))
    return true;
  return MI.isCopy() && MI.getOperand(0).getSubReg();
}

// A stack slot's address: ADDimm of a frame index, before PEI turns the
// index into S or X.
static bool isFrameAddress(const MachineInstr &MI) {
  return MI.getOpcode() == CPU6::ADDimm && MI.getOperand(1).isFI();
}

bool CPU6InstrInfo::isReMaterializableImpl(const MachineInstr &MI) const {
  // The generic check rejects every physreg def. XFRimm's only extra defs
  // are Minus and Value, and a dead one is not a value anyone reads. A slot
  // address reads only S (or X), which is fixed for the whole body, so
  // repeating its ADD is a 4-byte instruction in place of a spill and every
  // reload.
  if (MI.getOpcode() == CPU6::XFRimm || isFrameAddress(MI))
    return flagDefsDead(MI);
  if (MI.getOpcode() == CPU6::ADDimm)
    return false;
  // A load of an incoming stack argument reads a slot nothing writes, so
  // reloading from it replaces the spill store and the spill slot. Any other
  // load could see a store in between. The generic hook accepts an immutable
  // slot before it looks at physreg defs, so check the flags here.
  switch (MI.getOpcode()) {
  case CPU6::XFRidx:
  case CPU6::LDAfi:
  case CPU6::LDABfi:
  case CPU6::LDBBfi: {
    int FI;
    if (!isLoadFromStackSlot(MI, FI) || !flagDefsDead(MI))
      return false;
    const MachineFunction &MF = *MI.getMF();
    const MachineFrameInfo &MFI = MF.getFrameInfo();
    if (!MFI.isImmutableObjectIndex(FI))
      return false;
    // Past a signed byte from S every load of the slot is the 4-byte XFR,
    // where a reload from a nearer spill slot can be a 3-byte LDA, LDB or
    // LDX. The frame's final size is not known yet: the estimate leaves out
    // the spill slots, so it has to leave half the range for them.
    return isInt<7>(MFI.getObjectOffset(FI) + MFI.estimateStackSize(MF));
  }
  default:
    break;
  }
  return TargetInstrInfo::isReMaterializableImpl(MI);
}

void CPU6InstrInfo::reMaterialize(MachineBasicBlock &MBB,
                                  MachineBasicBlock::iterator I,
                                  Register DestReg, unsigned SubIdx,
                                  const MachineInstr &Orig,
                                  LaneBitmask UsedLanes) const {
  // The copy writes the original's flags again: Minus and Value for an
  // XFRimm or an argument load, and Fault and Link too for a stack-slot
  // address. None has a form that leaves the flags alone. The copy goes just
  // before a use of the value, and a compare is a terminator, so no flag is
  // live there: Link is only live inside shift and rotate chains, which never
  // use a slot address, and Minus and Value only between a compare and its
  // branch. Stop rather than miscompile if that ever changes.
  for (const MachineOperand &MO : Orig.implicit_operands())
    if (MO.isReg() && MO.isDef() && isFlagLiveAt(MBB, I, MO.getReg().asMCReg()))
      reportFatalInternalError(
          "CPU6: a rematerialized value would clobber a live flag");
  TargetInstrInfo::reMaterialize(MBB, I, DestReg, SubIdx, Orig, UsedLanes);
}

// A call outline is a 3-byte JSR plus a 1-byte RSR in the outlined body.
// A tail outline is a 3-byte JMP and no extra RSR: the sequence already
// returns, and JMP does not push, so that return still sees the caller's
// X and S.
namespace {
enum OutlinerKind : unsigned { OutlinerTail = 0, OutlinerCall = 1 };
} // namespace

// RSR or TAILJMP. RSV is the other return, and it is never outlined.
static bool isOutlinerTail(const MachineInstr &MI) { return MI.isReturn(); }

// JSR pushes X and sets X to the return PC. The callee's RSR puts both back,
// so from the caller X and S are unchanged and a register sequence plus JSR
// can be a call outline. Inside the outlined function S is 2 bytes lower and
// X holds the new return PC, so any other read or write of X or S sees the
// wrong register. Call lowering also leaves an implicit def of S on JSR,
// from the glued call-frame pseudo; that def is the restored S, not a new
// value. An explicit X or S (JSR (X), JSR (S)) is the caller's value, which
// the push has overwritten.
static bool callOutlineUsesXOrS(const MachineInstr &MI,
                                const TargetRegisterInfo &TRI) {
  if (MI.isMetaInstruction())
    return false;

  auto Overlaps = [&](Register Reg) {
    return Reg &&
           (TRI.regsOverlap(Reg, CPU6::rX) || TRI.regsOverlap(Reg, CPU6::rS));
  };

  if (MI.isCall()) {
    for (const MachineOperand &MO : MI.operands()) {
      if (!MO.isReg() || !MO.getReg())
        continue;
      if (MO.isImplicit() && TRI.regsOverlap(MO.getReg(), CPU6::rS))
        continue;
      if (Overlaps(MO.getReg()))
        return true;
    }
    return false;
  }

  for (const MachineOperand &MO : MI.operands())
    if (MO.isReg() && Overlaps(MO.getReg()))
      return true;
  return false;
}

bool CPU6InstrInfo::isFunctionSafeToOutlineFrom(
    MachineFunction &MF, bool OutlineFromLinkOnceODRs) const {
  const Function &F = MF.getFunction();
  // The linker may merge linkonce_odr copies. Outlining from one of them
  // leaves the others with the original sequence.
  if (!OutlineFromLinkOnceODRs && F.hasLinkOnceODRLinkage())
    return false;
  // A named section is a promise that the function's bytes live there.
  if (F.hasSection())
    return false;
  return true;
}

bool CPU6InstrInfo::shouldOutlineFromFunctionByDefault(
    MachineFunction &MF) const {
  return MF.getFunction().hasMinSize();
}

std::optional<std::unique_ptr<outliner::OutlinedFunction>>
CPU6InstrInfo::getOutliningCandidateInfo(
    const MachineModuleInfo &,
    std::vector<outliner::Candidate> &RepeatedSequenceLocs,
    unsigned MinRepeats) const {
  // Epilogues need X and S. Anything else that reads or writes them is not
  // a call outline: the outlined body would see S two bytes lower.
  llvm::erase_if(RepeatedSequenceLocs, [&](outliner::Candidate &C) {
    if (isOutlinerTail(C.back()))
      return false;
    for (MachineInstr &MI : C)
      if (callOutlineUsesXOrS(MI, RI))
        return true;
    return false;
  });

  if (RepeatedSequenceLocs.size() < MinRepeats)
    return std::nullopt;

  outliner::Candidate &Front = RepeatedSequenceLocs.front();
  unsigned CallOverhead;
  unsigned FrameOverhead;
  unsigned Kind;
  if (isOutlinerTail(Front.back())) {
    Kind = OutlinerTail;
    CallOverhead = 3;
    FrameOverhead = 0;
  } else {
    Kind = OutlinerCall;
    CallOverhead = 3;
    FrameOverhead = 1;
  }

  for (outliner::Candidate &C : RepeatedSequenceLocs)
    C.setCallInfo(Kind, CallOverhead);

  unsigned SequenceSize = 0;
  for (MachineInstr &MI : Front)
    SequenceSize += getInstSizeInBytes(MI);

  return std::make_unique<outliner::OutlinedFunction>(
      RepeatedSequenceLocs, SequenceSize, FrameOverhead, Kind);
}

outliner::InstrType
CPU6InstrInfo::getOutliningTypeImpl(const MachineModuleInfo &,
                                    MachineBasicBlock::iterator &MBBI,
                                    unsigned) const {
  MachineInstr &MI = *MBBI;
  // PCX reads its own address. RSV returns from an SVC, not from this
  // function.
  if (MI.getOpcode() == CPU6::PCX || MI.getOpcode() == CPU6::RSV)
    return outliner::InstrType::Illegal;
  // RSR and TAILJMP are legal only as the last instruction. The copy is the
  // outlined exit.
  if (MI.isReturn())
    return outliner::InstrType::LegalTerminator;
  // Machine state no operand describes: interrupts (EI, DI, RI, RIM), HLT,
  // SVC, DMA, MMIO, the page map. A call is legal; callOutlineUsesXOrS checks
  // what it reads.
  if (MI.hasUnmodeledSideEffects() && !MI.isCall())
    return outliner::InstrType::Illegal;

  // (PC)+b and a short branch. The byte is a displacement from the next
  // instruction, so the encoding is wrong in another function.
  const MCInstrDesc &Desc = MI.getDesc();
  for (unsigned I = 0, E = Desc.getNumOperands(); I != E; ++I)
    if (Desc.operands()[I].OperandType == MCOI::OPERAND_PCREL)
      return outliner::InstrType::Illegal;

  return outliner::InstrType::Legal;
}

void CPU6InstrInfo::buildOutlinedFrame(
    MachineBasicBlock &MBB, MachineFunction &MF,
    const outliner::OutlinedFunction &OF) const {
  if (OF.FrameConstructionID == OutlinerTail)
    return;

  // The outlining JSR left the return PC in X. The pass already unioned the
  // live-ins of the outline points; X is live here even when the sequence
  // itself never reads it.
  MBB.addLiveIn(CPU6::rX);
  BuildMI(MBB, MBB.end(), DebugLoc(), get(CPU6::RSR));
}

MachineBasicBlock::iterator CPU6InstrInfo::insertOutlinedCall(
    Module &M, MachineBasicBlock &MBB, MachineBasicBlock::iterator &It,
    MachineFunction &MF, outliner::Candidate &C) const {
  unsigned Opc =
      C.CallConstructionID == OutlinerTail ? CPU6::JMP_1 : CPU6::JSR_1;
  It = MBB.insert(It, BuildMI(MF, DebugLoc(), get(Opc))
                          .addGlobalAddress(M.getNamedValue(MF.getName())));
  return It;
}

unsigned CPU6InstrInfo::getOppositeBranch(unsigned Opc) {
  const CPU6::CPU6OppositeBranch *E = CPU6::getCPU6OppositeBranch(Opc);
  return E ? E->Opposite : 0;
}

// Cond is the flag test's opcode. The compare before it is a terminator (see
// CPU6InstrCompiler.td) that removeBranch keeps and insertBranch builds
// after, so it stays the flags' last writer.
bool CPU6InstrInfo::analyzeBranch(MachineBasicBlock &MBB,
                                  MachineBasicBlock *&TBB,
                                  MachineBasicBlock *&FBB,
                                  SmallVectorImpl<MachineOperand> &Cond,
                                  bool AllowModify) const {
  TBB = FBB = nullptr;
  Cond.clear();
  MachineBasicBlock::iterator I = MBB.end();
  while (I != MBB.begin()) {
    --I;
    if (I->isDebugInstr())
      continue;
    if (!I->isTerminator())
      break;
    // A compare with no branch after it may still set flags a successor
    // reads; tail merging can split the branch into its own block.
    if (I->isCompare())
      return Cond.empty();
    if (!I->isBranch() || !I->getOperand(0).isMBB())
      return true;
    unsigned Opc = I->getOpcode();
    if (Opc == CPU6::JMP_3 || Opc == CPU6::JMP_1) {
      // Anything after an unconditional jump is dead.
      if (AllowModify)
        MBB.erase(std::next(I), MBB.end());
      Cond.clear();
      FBB = nullptr;
      // A jump to the next block is a fallthrough. Drop it so later passes
      // can merge the blocks; same as MSP430.
      if (AllowModify && MBB.isLayoutSuccessor(I->getOperand(0).getMBB())) {
        TBB = nullptr;
        I->eraseFromParent();
        I = MBB.end();
        continue;
      }
      TBB = I->getOperand(0).getMBB();
      continue;
    }
    if (!getOppositeBranch(Opc) || !Cond.empty())
      return true;
    FBB = TBB;
    TBB = I->getOperand(0).getMBB();
    Cond.push_back(MachineOperand::CreateImm(Opc));
  }
  return false;
}

unsigned CPU6InstrInfo::removeBranch(MachineBasicBlock &MBB,
                                     int *BytesRemoved) const {
  unsigned Count = 0;
  int Bytes = 0;
  MachineBasicBlock::iterator I = MBB.end();
  while (I != MBB.begin()) {
    --I;
    if (I->isDebugInstr())
      continue;
    if (!I->isBranch() || I->isIndirectBranch())
      break;
    Bytes += getInstSizeInBytes(*I);
    I->eraseFromParent();
    I = MBB.end();
    ++Count;
  }
  if (BytesRemoved)
    *BytesRemoved = Bytes;
  return Count;
}

// The conditional branch, then JMP_3 to FBB. Branch relaxation lengthens a
// jump that does not reach.
unsigned CPU6InstrInfo::insertBranch(
    MachineBasicBlock &MBB, MachineBasicBlock *TBB, MachineBasicBlock *FBB,
    ArrayRef<MachineOperand> Cond, const DebugLoc &DL, int *BytesAdded) const {
  assert(TBB && "insertBranch must not be told to insert a fallthrough");
  assert(Cond.size() <= 1 && "CPU6 branch conditions are one opcode");
  assert((FBB == nullptr || !Cond.empty()) &&
         "unconditional branch with two destinations");
  unsigned Count = 0, Bytes = 0;
  auto Emit = [&](unsigned Opc, MachineBasicBlock *Dest) {
    BuildMI(&MBB, DL, get(Opc)).addMBB(Dest);
    Bytes += get(Opc).getSize();
    ++Count;
  };
  Emit(Cond.empty() ? CPU6::JMP_3 : Cond[0].getImm(), TBB);
  if (FBB)
    Emit(CPU6::JMP_3, FBB);
  if (BytesAdded)
    *BytesAdded = Bytes;
  return Count;
}

bool CPU6InstrInfo::reverseBranchCondition(
    SmallVectorImpl<MachineOperand> &Cond) const {
  unsigned Opp = getOppositeBranch(Cond[0].getImm());
  assert(Opp && "not a reversible CPU6 branch");
  Cond[0].setImm(Opp);
  return false;
}

MachineBasicBlock *
CPU6InstrInfo::getBranchDestBlock(const MachineInstr &MI) const {
  return MI.getOperand(0).getMBB();
}

// BrOffset is from the branch's first byte. The displacement byte counts from
// the next instruction, two bytes on.
bool CPU6InstrInfo::isBranchOffsetInRange(unsigned BranchOpc,
                                          int64_t BrOffset) const {
  return BranchOpc == CPU6::JMP_1 || isInt<8>(BrOffset - 2);
}

// JMP (addr) reaches the whole address space and needs no register.
void CPU6InstrInfo::insertIndirectBranch(MachineBasicBlock &MBB,
                                         MachineBasicBlock &NewDestBB,
                                         MachineBasicBlock &,
                                         const DebugLoc &DL, int64_t,
                                         RegScavenger *) const {
  BuildMI(&MBB, DL, get(CPU6::JMP_1)).addMBB(&NewDestBB);
}