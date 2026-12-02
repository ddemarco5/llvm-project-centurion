//===-- CPU6ShrinkInstrs.cpp - Shorter forms of CPU6 instructions -*- C++ -*-=//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Rewrites four-byte ALU forms as two-byte ones that need liveness to prove
// safe, and drops a test the flags already answer, before branch relaxation
// measures the blocks:
//
// - ADD r,r,n with n in 1..16 is INR r,n-1, and with n in -16..-1 DCR r,-n-1.
//   Selection keeps the three-address ADD so the allocator is free to give the
//   sum its own register. CompressPat has no way to say n-1, hence C++.
//   CenREE: INR and DCR give the same result and the same Fault, Minus and
//   Value as the ADD, at every carry, overflow and zero edge. Link differs:
//   ADD sets it to the carry out, INR and DCR leave it as it was. So the
//   rewrite needs the ADD's Link to be dead.
// - In-place AND r,r,255 clears the high byte, which CLRB of that byte does.
//   A different destination stays the four-byte AND, which already writes
//   the result without a copy. CLRB's flags describe the 0 it wrote, so every
//   flag the AND defines must be dead.
// - TST r right after an ADD, SUB, INR or DCR that wrote r goes: it sets
//   Minus and Value to what they already are. The one-bit shift loops test
//   the count they just decremented this way, and the type legalizer tests
//   the low word of a wide increment for 0 to find the carry. Until
//   allocation is done the TST is needed: it is a terminator, so spills and
//   copies, which write Minus and Value, go in front of it.
//
// The one-byte forms (CompressPat) are left to the AsmPrinter;
// CPU6InstrInfo::getInstSizeInBytes counts them at one byte.
//
//===----------------------------------------------------------------------===//

#include "CPU6.h"
#include "CPU6InstrInfo.h"
#include "CPU6Subtarget.h"
#include "MCTargetDesc/CPU6MCTargetDesc.h"
#include "llvm/CodeGen/MachineFunctionPass.h"
#include "llvm/CodeGen/MachineInstrBuilder.h"
#include "llvm/CodeGen/MachinePassManager.h"

using namespace llvm;

#define DEBUG_TYPE "cpu6-shrink-instrs"
#define PASS_NAME "CPU6 instruction shrinking"

// Every implicit def is a flag, and all of them are marked dead.
static bool flagsDead(const MachineInstr &MI) {
  bool SawFlag = false;
  for (const MachineOperand &MO : MI.implicit_operands()) {
    if (!MO.isReg() || !MO.isDef())
      continue;
    SawFlag = true;
    if (!MO.isDead())
      return false;
  }
  return SawFlag;
}

// The replacement for MI, or nullptr. Its flag defs are dead where nothing
// after MI reads that flag.
static MachineInstr *shrink(const CPU6InstrInfo &TII,
                            const TargetRegisterInfo &TRI, MachineInstr &MI) {
  unsigned Opc = MI.getOpcode();
  if (Opc != CPU6::ADDimm && Opc != CPU6::ANDimm)
    return nullptr;
  const MachineOperand &Src = MI.getOperand(1);
  const MachineOperand &Imm = MI.getOperand(2);
  Register Dst = MI.getOperand(0).getReg();
  if (!Src.isReg() || Src.getReg() != Dst || !Imm.isImm())
    return nullptr;

  MachineBasicBlock &MBB = *MI.getParent();
  MachineBasicBlock::const_iterator Next =
      std::next(MachineBasicBlock::iterator(MI));
  int64_t N = Imm.getImm();
  MachineInstrBuilder B;
  if (Opc == CPU6::ADDimm) {
    if ((N < -16 || N > 16 || N == 0) ||
        CPU6InstrInfo::isFlagLiveAt(MBB, Next, CPU6::rL))
      return nullptr;
    B = BuildMI(MBB, MI, MI.getDebugLoc(),
                TII.get(N > 0 ? CPU6::INR : CPU6::DCR), Dst)
            .addReg(Dst, getKillRegState(Src.isKill()))
            .addImm(N > 0 ? N - 1 : -N - 1);
  } else {
    Register Hi = TRI.getSubReg(Dst, CPU6::sub_hi);
    if (N != 255 || !Hi || !flagsDead(MI))
      return nullptr;
    B = BuildMI(MBB, MI, MI.getDebugLoc(), TII.get(CPU6::CLRB), Hi).addImm(0);
  }
  for (MachineOperand &MO : B->implicit_operands())
    if (MO.isReg() && MO.isDef())
      MO.setIsDead(!CPU6InstrInfo::isFlagLiveAt(MBB, Next, MO.getReg()));
  return B;
}

// TST r, when the instruction before it is an ADD, SUB, INR or DCR that wrote
// r. Those set Minus and Value from r as TST does, and TST writes no other
// flag, so the TST changes nothing. Their Minus and Value now reach the
// branch, so those defs are no longer dead.
static bool redundantTest(MachineInstr &MI) {
  if (MI.getOpcode() != CPU6::TST)
    return false;
  MachineBasicBlock::iterator I = MI.getIterator();
  MachineBasicBlock &MBB = *MI.getParent();
  do {
    if (I == MBB.begin())
      return false;
    --I;
  } while (I->isDebugInstr());
  switch (I->getOpcode()) {
  case CPU6::ADD:
  case CPU6::ADDimm:
  case CPU6::SUB:
  case CPU6::SUBimm:
  case CPU6::INR:
  case CPU6::DCR:
    break;
  default:
    return false;
  }
  if (I->getOperand(0).getReg() != MI.getOperand(0).getReg())
    return false;
  for (MachineOperand &MO : I->implicit_operands())
    if (MO.isReg() && MO.isDef() &&
        (MO.getReg() == CPU6::rM || MO.getReg() == CPU6::rV))
      MO.setIsDead(false);
  return true;
}

static bool shrinkFunction(MachineFunction &MF) {
  const auto &STI = MF.getSubtarget<CPU6Subtarget>();
  const CPU6InstrInfo &TII = *STI.getInstrInfo();
  const TargetRegisterInfo &TRI = *STI.getRegisterInfo();
  bool Changed = false;
  for (MachineBasicBlock &MBB : MF)
    for (MachineInstr &MI : llvm::make_early_inc_range(MBB))
      if (shrink(TII, TRI, MI) || redundantTest(MI)) {
        MI.eraseFromParent();
        Changed = true;
      }
  return Changed;
}

namespace {

class CPU6ShrinkInstrsLegacy : public MachineFunctionPass {
public:
  static char ID;
  CPU6ShrinkInstrsLegacy() : MachineFunctionPass(ID) {}

  StringRef getPassName() const override { return PASS_NAME; }

  bool runOnMachineFunction(MachineFunction &MF) override {
    return shrinkFunction(MF);
  }

  void getAnalysisUsage(AnalysisUsage &AU) const override {
    AU.setPreservesCFG();
    MachineFunctionPass::getAnalysisUsage(AU);
  }
};

} // namespace

char CPU6ShrinkInstrsLegacy::ID = 0;

INITIALIZE_PASS(CPU6ShrinkInstrsLegacy, DEBUG_TYPE, PASS_NAME, false, false)

FunctionPass *llvm::createCPU6ShrinkInstrsPass() {
  return new CPU6ShrinkInstrsLegacy();
}

PreservedAnalyses
CPU6ShrinkInstrsPass::run(MachineFunction &MF,
                          MachineFunctionAnalysisManager &) {
  if (!shrinkFunction(MF))
    return PreservedAnalyses::all();
  PreservedAnalyses PA = getMachineFunctionPassPreservedAnalyses();
  PA.preserveSet<CFGAnalyses>();
  return PA;
}
