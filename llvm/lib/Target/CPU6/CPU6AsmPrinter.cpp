//===-- CPU6AsmPrinter.cpp - CPU6 assembly writer ---------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// AsmPrinter walks the MachineFunction after register allocation and prologue
// insertion. Labels, directives, and debug info are handled by the base class.
// emitInstruction is the per-opcode hook, and it forwards to CPU6MCInstLower.

#include "CPU6AsmPrinter.h"
#include "CPU6.h"
#include "CPU6InstrInfo.h"
#include "CPU6MCInstLower.h"
#include "CPU6RegisterInfo.h"
#include "MCTargetDesc/CPU6InstPrinter.h"
#include "MCTargetDesc/CPU6MCTargetDesc.h"
#include "TargetInfo/CPU6TargetInfo.h"
#include "llvm/CodeGen/AsmPrinter.h"
#include "llvm/CodeGen/AsmPrinterAnalysis.h"
#include "llvm/CodeGen/MachineFunctionAnalysisManager.h"
#include "llvm/MC/MCInst.h"
#include "llvm/MC/MCStreamer.h"
#include "llvm/MC/TargetRegistry.h"

using namespace llvm;

namespace {

class CPU6AsmPrinter : public AsmPrinter {
  // In-place AND r,r,255 clears the high byte. CLRB of that byte is two
  // bytes. A different destination stays the four-byte AND, which already
  // writes the result without a copy. CLRB's flags describe the 0 it wrote.
  bool lowerClearHigh(const MachineInstr *MI, MCInst &Clr);

public:
  static char ID;

  CPU6AsmPrinter(TargetMachine &TM, std::unique_ptr<MCStreamer> Streamer)
      : AsmPrinter(TM, std::move(Streamer), ID) {}

  StringRef getPassName() const override { return "CPU6 Assembly Printer"; }

  void emitInstruction(const MachineInstr *MI) override;

  // TableGen'erated from the PseudoInstExpansion records (TAILJMP).
  bool lowerPseudoInstExpansion(const MachineInstr *MI, MCInst &Inst);
  bool lowerOperand(const MachineOperand &MO, MCOperand &MCOp) {
    return CPU6MCInstLower(OutContext, *this).lowerOperand(MO, MCOp);
  }

  // $0 in inline asm. A register prints as its assembly name, an immediate
  // as a number, a symbol as the symbol.
  bool PrintAsmOperand(const MachineInstr *MI, unsigned OpNo,
                       const char *ExtraCode, raw_ostream &O) override;

  // An "m" operand, in the shape LDA and STA parse: `(addr)` or `(r),disp`.
  bool PrintAsmMemoryOperand(const MachineInstr *MI, unsigned OpNo,
                             const char *ExtraCode, raw_ostream &O) override;

  bool printAsmOp(const MachineOperand &MO, raw_ostream &O);
};

} // namespace

#define GEN_COMPRESS_INSTR
#include "CPU6GenCompressInstEmitter.inc"

#include "CPU6GenMCPseudoLowering.inc"

// ADD r,r,n with n in 1..16 is INR r,n-1, and with n in -16..-1 DCR r,-n-1:
// two bytes instead of four. Selection keeps the three-address ADD so the
// allocator is free to give the sum its own register. CompressPat has no way
// to say n-1, hence C++.
//
// CenREE: INR and DCR give the same result and the same Fault, Minus and
// Value as the ADD, at every carry, overflow and zero edge. Link differs: ADD
// sets it to the carry out, INR and DCR leave it as it was. So the rewrite
// needs the ADD's Link to be dead.
static bool shrinkAddImm(MCInst &Out, const MCInst &MI, bool LinkDead) {
  if (!LinkDead || MI.getOpcode() != CPU6::ADDimm ||
      !MI.getOperand(2).isImm() ||
      MI.getOperand(0).getReg() != MI.getOperand(1).getReg())
    return false;
  int64_t N = MI.getOperand(2).getImm();
  if (N >= 1 && N <= 16) {
    Out.setOpcode(CPU6::INR);
    N = N - 1;
  } else if (N >= -16 && N <= -1) {
    Out.setOpcode(CPU6::DCR);
    N = -N - 1;
  } else {
    return false;
  }
  Out.addOperand(MI.getOperand(0));
  Out.addOperand(MI.getOperand(0));
  Out.addOperand(MCOperand::createImm(N));
  return true;
}

bool CPU6AsmPrinter::printAsmOp(const MachineOperand &MO, raw_ostream &O) {
  switch (MO.getType()) {
  case MachineOperand::MO_Register:
    if (!MO.getReg())
      return true;
    O << CPU6InstPrinter::getRegisterName(MO.getReg());
    return false;
  case MachineOperand::MO_Immediate:
    O << MO.getImm();
    return false;
  case MachineOperand::MO_GlobalAddress:
    PrintSymbolOperand(MO, O);
    return false;
  case MachineOperand::MO_ExternalSymbol:
    GetExternalSymbolSymbol(MO.getSymbolName())->print(O, MAI);
    return false;
  case MachineOperand::MO_MachineBasicBlock:
    MO.getMBB()->getSymbol()->print(O, MAI);
    return false;
  case MachineOperand::MO_BlockAddress:
    GetBlockAddressSymbol(MO.getBlockAddress())->print(O, MAI);
    return false;
  default:
    return true;
  }
}

bool CPU6AsmPrinter::PrintAsmOperand(const MachineInstr *MI, unsigned OpNo,
                                     const char *ExtraCode, raw_ostream &O) {
  // 'c' and 'n' are the generic modifiers. Anything else is unknown.
  if (ExtraCode && ExtraCode[0])
    return AsmPrinter::PrintAsmOperand(MI, OpNo, ExtraCode, O);
  return printAsmOp(MI->getOperand(OpNo), O);
}

bool CPU6AsmPrinter::PrintAsmMemoryOperand(const MachineInstr *MI,
                                           unsigned OpNo, const char *ExtraCode,
                                           raw_ostream &O) {
  if (ExtraCode && ExtraCode[0])
    return true;
  const MachineOperand &Base = MI->getOperand(OpNo);
  // `(addr)`: a symbol or a number, one operand.
  if (!Base.isReg()) {
    O << '(';
    if (printAsmOp(Base, O))
      return true;
    O << ')';
    return false;
  }
  // `(r)` or `(r),disp`. disp 0 is `LDA (r)`, which the assembler accepts.
  O << '(';
  printAsmOp(Base, O);
  O << ')';
  const MachineOperand &Disp = MI->getOperand(OpNo + 1);
  if (!Disp.isImm())
    return true;
  if (Disp.getImm() != 0)
    O << ',' << Disp.getImm();
  return false;
}

static bool flagsDead(const MachineInstr &MI) {
  bool SawFlag = false;
  for (const MachineOperand &MO : MI.operands()) {
    if (!MO.isReg() || !MO.isImplicit() || !MO.isDef())
      continue;
    SawFlag = true;
    if (!MO.isDead())
      return false;
  }
  return SawFlag;
}

bool CPU6AsmPrinter::lowerClearHigh(const MachineInstr *MI, MCInst &Clr) {
  if (MI->getOpcode() != CPU6::ANDimm || !MI->getOperand(2).isImm() ||
      MI->getOperand(2).getImm() != 255)
    return false;
  Register Dst = MI->getOperand(0).getReg();
  if (!MI->getOperand(1).isReg() || MI->getOperand(1).getReg() != Dst)
    return false;
  if (!flagsDead(*MI))
    return false;
  const TargetRegisterInfo &TRI = *MF->getSubtarget().getRegisterInfo();
  Register Hi = TRI.getSubReg(Dst, CPU6::sub_hi);
  if (!Hi)
    return false;
  Clr.setOpcode(CPU6::CLRB);
  Clr.addOperand(MCOperand::createReg(Hi));
  Clr.addOperand(MCOperand::createImm(0));
  return true;
}

// The lowered instruction, shortened where a peephole or a CompressPat
// applies, then emitted.
void CPU6AsmPrinter::emitInstruction(const MachineInstr *MI) {
  MCInst TmpInst;
  if (!lowerClearHigh(MI, TmpInst)) {
    if (!lowerPseudoInstExpansion(MI, TmpInst))
      CPU6MCInstLower(OutContext, *this).lowerInstruction(MI, TmpInst);
    MCInst Shrunk;
    bool LinkDead = !CPU6InstrInfo::isFlagLiveAt(
        *MI->getParent(), std::next(MI->getIterator()), CPU6::rL);
    if (shrinkAddImm(Shrunk, TmpInst, LinkDead))
      TmpInst = Shrunk;
  }
  MCInst CInst;
  if (compressInst(CInst, TmpInst, getSubtargetInfo()))
    TmpInst = CInst;
  OutStreamer->emitInstruction(TmpInst, getSubtargetInfo());
}

char CPU6AsmPrinter::ID = 0;

INITIALIZE_PASS(CPU6AsmPrinter, "cpu6-asm-printer", "CPU6 Assembly Printer",
                false, false)

extern "C" LLVM_EXTERNAL_VISIBILITY void LLVMInitializeCPU6AsmPrinter() {
  RegisterAsmPrinter<CPU6AsmPrinter> X(getTheCPU6Target());
}

PreservedAnalyses CPU6AsmPrinterBeginPass::run(Module &M,
                                               ModuleAnalysisManager &MAM) {
  CPU6AsmPrinter &Printer = static_cast<CPU6AsmPrinter &>(
      MAM.getResult<AsmPrinterAnalysis>(M).getPrinter());
  setupModuleAsmPrinter(M, MAM, Printer);
  Printer.doInitialization(M);
  return PreservedAnalyses::all();
}

PreservedAnalyses
CPU6AsmPrinterPass::run(MachineFunction &MF,
                        MachineFunctionAnalysisManager &MFAM) {
  CPU6AsmPrinter &Printer = static_cast<CPU6AsmPrinter &>(
      MFAM.getResult<ModuleAnalysisManagerMachineFunctionProxy>(MF)
          .getCachedResult<AsmPrinterAnalysis>(*MF.getFunction().getParent())
          ->getPrinter());
  setupMachineFunctionAsmPrinter(MFAM, MF, Printer);
  Printer.runOnMachineFunction(MF);
  return PreservedAnalyses::all();
}

PreservedAnalyses CPU6AsmPrinterEndPass::run(Module &M,
                                             ModuleAnalysisManager &MAM) {
  CPU6AsmPrinter &Printer = static_cast<CPU6AsmPrinter &>(
      MAM.getResult<AsmPrinterAnalysis>(M).getPrinter());
  setupModuleAsmPrinter(M, MAM, Printer);
  Printer.doFinalization(M);
  return PreservedAnalyses::all();
}
