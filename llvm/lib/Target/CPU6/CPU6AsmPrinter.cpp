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
#include "llvm/MC/MCContext.h"
#include "llvm/MC/MCExpr.h"
#include "llvm/MC/MCInst.h"
#include "llvm/MC/MCStreamer.h"
#include "llvm/MC/TargetRegistry.h"

using namespace llvm;

namespace {

class CPU6AsmPrinter : public AsmPrinter {
public:
  static char ID;

  CPU6AsmPrinter(TargetMachine &TM, std::unique_ptr<MCStreamer> Streamer)
      : AsmPrinter(TM, std::move(Streamer), ID) {}

  StringRef getPassName() const override { return "CPU6 Assembly Printer"; }

  void emitInstruction(const MachineInstr *MI) override;

  // Inst, in its one-byte form where a CompressPat applies.
  void emitCompressed(MCInst Inst);
  // USUBSAT* and UADDSAT*: the operation, a branch on Link to a local label,
  // the fill the branch skips, then the label.
  void emitSaturating(const MachineInstr *MI);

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

// The lowered instruction, in its one-byte form where a CompressPat applies.
// The two-byte rewrites that need liveness (CPU6ShrinkInstrs) already ran.
void CPU6AsmPrinter::emitInstruction(const MachineInstr *MI) {
  switch (MI->getOpcode()) {
  case CPU6::USUBSAT:
  case CPU6::USUBSATB:
  case CPU6::USUBSATimm:
  case CPU6::UADDSAT:
  case CPU6::UADDSATB:
  case CPU6::UADDSATimm:
    emitSaturating(MI);
    return;
  }
  MCInst TmpInst;
  if (!lowerPseudoInstExpansion(MI, TmpInst))
    CPU6MCInstLower(OutContext, *this).lowerInstruction(MI, TmpInst);
  emitCompressed(TmpInst);
}

void CPU6AsmPrinter::emitCompressed(MCInst Inst) {
  MCInst CInst;
  if (compressInst(CInst, Inst, getSubtargetInfo()))
    Inst = CInst;
  OutStreamer->emitInstruction(Inst, getSubtargetInfo());
}

// The operation is a - b or a + b. For a subtract, Link set means nothing
// was borrowed, the difference is the answer, and BL keeps it; otherwise
// CLR makes it 0. For an add, Link set means a carry: BNL keeps the sum, and
// otherwise CLR and DCR make it all ones. The label is local to the
// sequence, so the branch always reaches.
void CPU6AsmPrinter::emitSaturating(const MachineInstr *MI) {
  unsigned Opc = MI->getOpcode();
  MCRegister Dst = MI->getOperand(0).getReg();
  MCRegister A = MI->getOperand(1).getReg();
  bool Byte = Opc == CPU6::USUBSATB || Opc == CPU6::UADDSATB;
  bool Add = Opc == CPU6::UADDSAT || Opc == CPU6::UADDSATB ||
             Opc == CPU6::UADDSATimm;
  MCInst Op;
  if (Opc == CPU6::USUBSATimm || Opc == CPU6::UADDSATimm) {
    // ADD dst,a,imm: the addend, or -b for a subtract.
    Op.setOpcode(CPU6::ADDimm);
    Op.addOperand(MCOperand::createReg(Dst));
    Op.addOperand(MCOperand::createReg(A));
    Op.addOperand(MCOperand::createImm(MI->getOperand(2).getImm()));
  } else {
    // SUB a,dst is dst = a - dst, and ADD a,dst is dst = a + dst. dst holds b.
    Op.setOpcode(Add ? (Byte ? CPU6::ADDB : CPU6::ADD)
                     : (Byte ? CPU6::SUBB : CPU6::SUB));
    Op.addOperand(MCOperand::createReg(Dst));
    Op.addOperand(MCOperand::createReg(A));
    Op.addOperand(MCOperand::createReg(Dst));
  }
  emitCompressed(Op);

  MCSymbol *Done = OutContext.createTempSymbol();
  MCInst Br;
  Br.setOpcode(Add ? CPU6::BNL : CPU6::BL);
  Br.addOperand(MCOperand::createExpr(MCSymbolRefExpr::create(Done, OutContext)));
  OutStreamer->emitInstruction(Br, getSubtargetInfo());

  MCInst Clear;
  Clear.setOpcode(Byte ? CPU6::CLRB : CPU6::CLR);
  Clear.addOperand(MCOperand::createReg(Dst));
  Clear.addOperand(MCOperand::createImm(0));
  emitCompressed(Clear);
  if (Add) {
    // DCR r,0 subtracts 1: 0 becomes all ones.
    MCInst Dec;
    Dec.setOpcode(Byte ? CPU6::DCRB : CPU6::DCR);
    Dec.addOperand(MCOperand::createReg(Dst));
    Dec.addOperand(MCOperand::createReg(Dst));
    Dec.addOperand(MCOperand::createImm(0));
    emitCompressed(Dec);
  }
  OutStreamer->emitLabel(Done);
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
