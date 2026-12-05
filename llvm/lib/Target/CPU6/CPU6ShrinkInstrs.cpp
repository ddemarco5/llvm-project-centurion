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
// - TST r right after an instruction that set Minus and Value from r goes:
//   an ALU op, shift, CLR, IVR or load that wrote r, or an XFR or store that
//   moved it. The one-bit shift loops test the count they just decremented
//   this way, the type legalizer tests the low word of a wide increment for
//   0 to find the carry, and a load or logic op often feeds a branch on 0.
//   Until allocation is done the TST is needed: it is a terminator, so
//   spills and copies, which write Minus and Value, go in front of it.
// - A word XFR or STR whose data register is A, B or X becomes LDA, LDB or
//   LDX (STA, STB, STX): a literal or an absolute address in 3 bytes, (r)+d
//   with d a signed byte in 3, (r) in 2, against 4 for the XFR or STR.
//   Selection keeps XFR and STR, which name any register. CenREE
//   (xfr-short.s): the short forms set Minus and Value from the word moved,
//   as XFR and STR do, and take no more microcycles.
// - A literal into A or B whose high byte is dead is LDAB or LDBB, 2 bytes.
//   The byte form writes only the low byte and sets Minus and Value from it,
//   which match the word's when the word is its low byte sign-extended;
//   otherwise both flags must be dead.
// - A byte load or store through AL or BL at (r)+0 is the 2-byte (r) form.
// - A load of r from an absolute address, then a load, store, call or tail
//   jump through (r), is one instruction in the ((addr)) form (foldIndirect).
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

// Whether Reg, a byte register, is read after MI before something writes
// it. A successor that takes in any register overlapping Reg reads it.
static bool isByteLiveAfter(const MachineInstr &MI, MCRegister Reg,
                            const TargetRegisterInfo &TRI) {
  const MachineBasicBlock &MBB = *MI.getParent();
  for (auto I = std::next(MI.getIterator()); I != MBB.end(); ++I) {
    if (I->isDebugInstr())
      continue;
    if (I->readsRegister(Reg, &TRI))
      return true;
    if (I->modifiesRegister(Reg, &TRI))
      return false;
  }
  return any_of(MBB.successors(), [&](const MachineBasicBlock *S) {
    return any_of(S->liveins(),
                  [&](const MachineBasicBlock::RegisterMaskPair &LI) {
                    return TRI.regsOverlap(LI.PhysReg, Reg);
                  });
  });
}

// Whether every Minus and Value def of MI is dead.
static bool moveFlagsDead(const MachineInstr &MI) {
  for (const MachineOperand &MO : MI.implicit_operands())
    if (MO.isReg() && MO.isDef() && !MO.isDead() &&
        (MO.getReg() == CPU6::rM || MO.getReg() == CPU6::rV))
      return false;
  return true;
}

// NewOpc with Ops in front of MI, in place of it. NewOpc's data register,
// NewData, and its flags are implicit operands; they take the dead and kill
// states of MI's operand 0 and MI's flags.
static MachineInstr *buildTransfer(const CPU6InstrInfo &TII,
                                   const TargetRegisterInfo &TRI,
                                   MachineInstr &MI, unsigned NewOpc,
                                   MCRegister NewData,
                                   ArrayRef<MachineOperand> Ops) {
  const MachineOperand &DataMO = MI.getOperand(0);
  MachineBasicBlock &MBB = *MI.getParent();
  MachineInstrBuilder B = BuildMI(MBB, MI, MI.getDebugLoc(), TII.get(NewOpc));
  for (const MachineOperand &MO : Ops)
    B.add(MO);
  B.cloneMemRefs(MI);
  for (MachineOperand &MO : B->implicit_operands()) {
    if (!MO.isReg())
      continue;
    if (MO.getReg() == NewData) {
      if (MO.isDef())
        MO.setIsDead(DataMO.isDead());
      else
        MO.setIsKill(DataMO.isKill());
    } else if (MO.isDef()) {
      const MachineOperand *Old = MI.findRegisterDefOperand(MO.getReg(), &TRI);
      MO.setIsDead(!Old || Old->isDead());
    }
  }
  // Operands the original carried beyond its description (an implicit
  // super-register def or use) carry over.
  const MCInstrDesc &Desc = MI.getDesc();
  unsigned Extra = MI.getNumExplicitOperands() + Desc.implicit_defs().size() +
                   Desc.implicit_uses().size();
  for (unsigned I = Extra, E = MI.getNumOperands(); I != E; ++I)
    B.add(MI.getOperand(I));
  return B;
}

// The short form of a transfer (see the file comment), or nullptr. XFRimm,
// XFRabs, XFRidx, STRmem, STRidx and the byte LD*fi/ST*fi all have the data
// register as operand 0, then the literal, address or base, then the
// displacement.
static MachineInstr *shrinkTransfer(const CPU6InstrInfo &TII,
                                    const TargetRegisterInfo &TRI,
                                    MachineInstr &MI) {
  unsigned Opc = MI.getOpcode();
  // A byte access through AL or BL at (r)+0 drops its displacement byte.
  static const std::pair<unsigned, unsigned> ByteIdx[] = {
      {CPU6::LDABfi, CPU6::LDAB_5_0},
      {CPU6::STABfi, CPU6::STAB_5_0},
      {CPU6::LDBBfi, CPU6::LDBB_5_0},
      {CPU6::STBBfi, CPU6::STBB_5_0}};
  const auto *BI =
      find_if(ByteIdx, [&](const auto &P) { return P.first == Opc; });
  if (BI != std::end(ByteIdx)) {
    const MachineOperand &Disp = MI.getOperand(2);
    if (!Disp.isImm() || Disp.getImm() != 0)
      return nullptr;
    return buildTransfer(TII, TRI, MI, BI->second, MI.getOperand(0).getReg(),
                         {MI.getOperand(1)});
  }

  if (Opc != CPU6::XFRimm && Opc != CPU6::XFRabs && Opc != CPU6::XFRidx &&
      Opc != CPU6::STRmem && Opc != CPU6::STRidx)
    return nullptr;
  const CPU6TransferForms *F =
      getCPU6TransferForms(MI.getOperand(0).getReg().asMCReg());
  if (!F)
    return nullptr;

  unsigned NewOpc = 0;
  MCRegister NewData = F->Data;
  SmallVector<MachineOperand, 2> Ops;
  const MachineOperand &Arg = MI.getOperand(1);
  switch (Opc) {
  case CPU6::XFRimm: {
    NewOpc = F->LdImm;
    Ops.push_back(Arg);
    MCRegister Hi = TRI.getSubReg(F->Data, CPU6::sub_hi);
    if (!F->LdByteImm || !Arg.isImm() || isByteLiveAfter(MI, Hi, TRI))
      break;
    // A word that is its low byte sign-extended has that byte's Minus and
    // Value; any other needs both flags dead.
    int16_t Word = static_cast<int16_t>(Arg.getImm());
    if (Word != static_cast<int8_t>(Word) && !moveFlagsDead(MI))
      break;
    NewOpc = F->LdByteImm;
    NewData = TRI.getSubReg(F->Data, CPU6::sub_lo);
    Ops[0] = MachineOperand::CreateImm(Word & 0xff);
    break;
  }
  case CPU6::XFRabs:
  case CPU6::STRmem:
    NewOpc = Opc == CPU6::XFRabs ? F->LdAbs : F->StAbs;
    Ops.push_back(Arg);
    break;
  case CPU6::XFRidx:
  case CPU6::STRidx: {
    const MachineOperand &Disp = MI.getOperand(2);
    if (!Disp.isImm() || !isInt<8>(Disp.getImm()))
      return nullptr;
    bool IsLoad = Opc == CPU6::XFRidx;
    Ops.push_back(Arg);
    if (Disp.getImm() == 0) {
      NewOpc = IsLoad ? F->LdIdx : F->StIdx;
    } else {
      NewOpc = IsLoad ? F->LdIdxDisp : F->StIdxDisp;
      Ops.push_back(Disp);
    }
    break;
  }
  }
  return buildTransfer(TII, TRI, MI, NewOpc, NewData, Ops);
}

// Whether I sets Minus and Value from the whole word in Reg: the word an ALU
// op, shift, CLR, IVR or load writes to Reg, or the word an XFR or a store
// moves out of it. CenREE: alu-mem.s (ADD, SUB, AND, ORI and ORE, register
// and memory forms), xfr-short.s (the short loads and stores) and
// test-flags.s (the shifts, CLR, IVR with a count of 0, the literal logic
// ops, XFR, the long loads and STR).
static bool setsMoveFlagsOf(const MachineInstr &I, Register Reg) {
  unsigned Opc = I.getOpcode();
  switch (Opc) {
  case CPU6::ADD:
  case CPU6::ADDimm:
  case CPU6::ADDmem:
  case CPU6::ADDidx:
  case CPU6::SUB:
  case CPU6::SUBimm:
  case CPU6::SUBmem:
  case CPU6::SUBidx:
  case CPU6::AND:
  case CPU6::ANDimm:
  case CPU6::ANDmem:
  case CPU6::ANDidx:
  case CPU6::ORI:
  case CPU6::ORIimm:
  case CPU6::ORImem:
  case CPU6::ORIidx:
  case CPU6::ORE:
  case CPU6::OREimm:
  case CPU6::OREmem:
  case CPU6::OREidx:
  case CPU6::INR:
  case CPU6::DCR:
  case CPU6::SRR:
  case CPU6::SLR:
  case CPU6::CLR:
  case CPU6::XFRimm:
  case CPU6::XFRabs:
  case CPU6::XFRidx:
  case CPU6::STRmem:
  case CPU6::STRidx:
    return I.getOperand(0).getReg() == Reg;
  case CPU6::IVR:
    return I.getOperand(0).getReg() == Reg && I.getOperand(2).getImm() == 0;
  case CPU6::XFR:
    return I.getOperand(0).getReg() == Reg || I.getOperand(1).getReg() == Reg;
  }
  // A short transfer's data register is implicit; a base register it names
  // is not the word it moves.
  for (MCRegister Data : {CPU6::rA, CPU6::rB, CPU6::rX}) {
    const CPU6TransferForms *F = getCPU6TransferForms(Data);
    if (is_contained({F->LdImm, F->LdAbs, F->LdIdx, F->LdIdxDisp, F->StAbs,
                      F->StIdx, F->StIdxDisp},
                     Opc))
      return Reg == Data;
  }
  return false;
}

// TST r, when the instruction before it sets Minus and Value from r
// (setsMoveFlagsOf). TST writes no other flag, so it changes nothing. That
// instruction's Minus and Value now reach the branch, so those defs are no
// longer dead.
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
  if (!setsMoveFlagsOf(*I, MI.getOperand(0).getReg()))
    return false;
  for (MachineOperand &MO : I->implicit_operands())
    if (MO.isReg() && MO.isDef() &&
        (MO.getReg() == CPU6::rM || MO.getReg() == CPU6::rV))
      MO.setIsDead(false);
  return true;
}

// The ((addr)) form of an access through (r), by opcode.
static const std::pair<unsigned, unsigned> IndirectForms[] = {
    {CPU6::LDA_5_0, CPU6::LDA_2},   {CPU6::LDB_5_0, CPU6::LDB_2},
    {CPU6::LDX_5_0, CPU6::LDX_2},   {CPU6::LDAB_5_0, CPU6::LDAB_2},
    {CPU6::LDBB_5_0, CPU6::LDBB_2}, {CPU6::STA_5_0, CPU6::STA_2},
    {CPU6::STB_5_0, CPU6::STB_2},   {CPU6::STX_5_0, CPU6::STX_2},
    {CPU6::STAB_5_0, CPU6::STAB_2}, {CPU6::STBB_5_0, CPU6::STBB_2},
    {CPU6::JSR_5_0, CPU6::JSR_2},   {CPU6::TAILJMPr, CPU6::TAILJMPm}};

// The register a word load from an absolute address writes, or none.
static Register absLoadDest(const MachineInstr &MI) {
  switch (MI.getOpcode()) {
  case CPU6::XFRabs:
    return MI.getOperand(0).getReg();
  case CPU6::LDA_1:
    return CPU6::rA;
  case CPU6::LDB_1:
    return CPU6::rB;
  case CPU6::LDX_1:
    return CPU6::rX;
  default:
    return Register();
  }
}

// MI reads, writes or jumps through (r), and r was loaded from an absolute
// address a few instructions before: MI becomes its ((addr)) form, which
// reads the pointer itself, and the load goes. 2 bytes, one instruction and
// 12 to 14 microcycles less (cenree/programs/ind.s), and the ((addr)) forms
// set the flags as their (r) forms do. In between, nothing may touch r or
// the flags, store, call, or order memory, and r must be dead after MI
// unless MI loads it. When MI writes no flags, the load's Minus and Value
// must be dead.
static bool foldIndirect(const TargetRegisterInfo &TRI, MachineInstr &MI) {
  const auto *F = find_if(
      IndirectForms, [&](const auto &P) { return P.first == MI.getOpcode(); });
  if (F == std::end(IndirectForms))
    return false;
  Register R = MI.getOperand(0).getReg();
  MachineBasicBlock &MBB = *MI.getParent();
  MachineInstr *Load = nullptr;
  constexpr unsigned MaxDistance = 6;
  unsigned Distance = 0;
  for (auto I = MI.getReverseIterator(); ++I != MBB.rend();) {
    if (I->isDebugInstr())
      continue;
    if (absLoadDest(*I) == R) {
      Load = &*I;
      break;
    }
    if (++Distance > MaxDistance || I->readsRegister(R, &TRI) ||
        I->modifiesRegister(R, &TRI) || I->mayStore() || I->isCall() ||
        I->hasUnmodeledSideEffects() || I->hasOrderedMemoryRef() ||
        I->readsRegister(CPU6::rM, &TRI) || I->readsRegister(CPU6::rV, &TRI) ||
        I->readsRegister(CPU6::rF, &TRI) || I->readsRegister(CPU6::rL, &TRI))
      return false;
  }
  if (!Load || Load->hasOrderedMemoryRef())
    return false;
  bool WritesFlags = MI.modifiesRegister(CPU6::rV, &TRI);
  if (!WritesFlags && !moveFlagsDead(*Load))
    return false;
  if (!MI.modifiesRegister(R, &TRI) && isByteLiveAfter(MI, R, TRI))
    return false;

  MachineFunction &MF = *MBB.getParent();
  const MachineOperand &Addr =
      Load->getOperand(Load->getNumExplicitOperands() - 1);
  MI.setDesc(MF.getSubtarget().getInstrInfo()->get(F->second));
  MI.removeOperand(0);
  MI.insert(MI.operands_begin(), Addr);
  for (MachineMemOperand *MMO : Load->memoperands())
    MI.addMemOperand(MF, MMO);
  Load->eraseFromParent();
  return true;
}

// The spill fold's ADD, SUB or AND (r),B,0 with A free is LDA (r), 2 bytes,
// then AAB, SAB or NAB, 1 byte: 3 bytes against the memory form's 4, with
// the same result and flags (alu-mem.s). The register form here is ADD A,B
// (src A, dst B), which the AsmPrinter compresses.
static bool unfoldToOneByte(const CPU6InstrInfo &TII,
                            const TargetRegisterInfo &TRI, MachineInstr &MI) {
  static const std::pair<unsigned, unsigned> Forms[] = {
      {CPU6::ADDidx, CPU6::ADD},
      {CPU6::SUBidx, CPU6::SUB},
      {CPU6::ANDidx, CPU6::AND}};
  const auto *F =
      find_if(Forms, [&](const auto &P) { return P.first == MI.getOpcode(); });
  if (F == std::end(Forms))
    return false;
  const MachineOperand &Base = MI.getOperand(1);
  const MachineOperand &Disp = MI.getOperand(2);
  if (MI.getOperand(0).getReg() != CPU6::rB || !Base.isReg() ||
      TRI.regsOverlap(Base.getReg(), CPU6::rA) || !Disp.isImm() ||
      Disp.getImm() != 0 || isByteLiveAfter(MI, CPU6::rA, TRI))
    return false;
  MachineBasicBlock &MBB = *MI.getParent();
  const DebugLoc &DL = MI.getDebugLoc();
  MachineInstrBuilder Load =
      BuildMI(MBB, MI, DL, TII.get(CPU6::LDA_5_0)).add(Base).cloneMemRefs(MI);
  // The op writes Minus and Value again.
  for (MachineOperand &MO : Load->implicit_operands())
    if (MO.isReg() && MO.isDef() && MO.getReg() != CPU6::rA)
      MO.setIsDead();
  MachineInstrBuilder Op = BuildMI(MBB, MI, DL, TII.get(F->second), CPU6::rB)
                               .addReg(CPU6::rA, RegState::Kill)
                               .add(MI.getOperand(3));
  for (MachineOperand &MO : Op->implicit_operands())
    if (MO.isReg() && MO.isDef()) {
      const MachineOperand *Old = MI.findRegisterDefOperand(MO.getReg(), &TRI);
      MO.setIsDead(!Old || Old->isDead());
    }
  return true;
}

static bool shrinkFunction(MachineFunction &MF) {
  const auto &STI = MF.getSubtarget<CPU6Subtarget>();
  const CPU6InstrInfo &TII = *STI.getInstrInfo();
  const TargetRegisterInfo &TRI = *STI.getRegisterInfo();
  bool Changed = false;
  for (MachineBasicBlock &MBB : MF)
    for (MachineInstr &MI : llvm::make_early_inc_range(MBB))
      if (shrink(TII, TRI, MI) || shrinkTransfer(TII, TRI, MI) ||
          redundantTest(MI) || unfoldToOneByte(TII, TRI, MI)) {
        MI.eraseFromParent();
        Changed = true;
      }
  // After the transfers, so the loads and the (r) accesses are in their
  // short forms.
  for (MachineBasicBlock &MBB : MF)
    for (MachineInstr &MI : MBB)
      Changed |= foldIndirect(TRI, MI);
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

PreservedAnalyses CPU6ShrinkInstrsPass::run(MachineFunction &MF,
                                            MachineFunctionAnalysisManager &) {
  if (!shrinkFunction(MF))
    return PreservedAnalyses::all();
  PreservedAnalyses PA = getMachineFunctionPassPreservedAnalyses();
  PA.preserveSet<CFGAnalyses>();
  return PA;
}
