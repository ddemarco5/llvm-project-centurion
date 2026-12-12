//===-- CPU6InstPrinter.cpp - Print CPU6 MCInsts as text --------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This class prints an CPU6 MCInst to a .s file.
//
//===----------------------------------------------------------------------===//

#include "CPU6InstPrinter.h"
#include "llvm/MC/MCAsmInfo.h"
#include "llvm/MC/MCExpr.h"
#include "llvm/MC/MCInst.h"
#include "llvm/MC/MCInstrInfo.h"
#include "llvm/MC/MCRegisterInfo.h"
#include "llvm/Support/ErrorHandling.h"
#include "llvm/Support/MathExtras.h"
using namespace llvm;

#define DEBUG_TYPE "asm-printer"

template <unsigned N>
void CPU6InstPrinter::printSImmOperand(const MCInst *MI, unsigned OpNo,
                                       const MCSubtargetInfo &STI,
                                       raw_ostream &O) {
  const MCOperand &MO = MI->getOperand(OpNo);
  if (!MO.isImm()) {
    printOperand(MI, OpNo, STI, O);
    return;
  }
  int64_t Imm = MO.getImm();
  if (isUInt<N>(Imm))
    Imm = SignExtend64<N>(Imm);
  markup(O, Markup::Immediate) << formatImm(Imm);
}

// Include the auto-generated portion of the assembly writer.
#define PRINT_ALIAS_INSTR
#include "CPU6GenAsmWriter.inc"

void CPU6InstPrinter::printInst(const MCInst *MI, uint64_t Address,
                                StringRef Annot, const MCSubtargetInfo &STI,
                                raw_ostream &O) {
  printInstruction(MI, Address, STI, O);
  printAnnotation(O, Annot);
}

void CPU6InstPrinter::printRegName(raw_ostream &O, MCRegister Reg) {
  O << getRegisterName(Reg);
}

void CPU6InstPrinter::printOperand(const MCInst *MI, uint64_t Address,
                                   unsigned OpNo, const MCSubtargetInfo &STI,
                                   raw_ostream &O) {
  const MCOperand &MO = MI->getOperand(OpNo);
  if (!MO.isImm()) {
    printOperand(MI, OpNo, STI, O);
    return;
  }
  // The parser keeps (PC),205 as written and the decoder reads the byte
  // unsigned for the (PC) forms; either way the hardware adds it signed.
  int64_t Disp = SignExtend64<8>(MO.getImm());
  const MCInstrDesc &Desc = MII.get(MI->getOpcode());
  if (PrintBranchImmAsAddress && isCPU6PCRelJump(Desc)) {
    // The displacement counts from the end of the instruction.
    uint64_t Target = (Address + Desc.getSize() + Disp) & 0xFFFF;
    markup(O, Markup::Target) << formatHex(Target);
    return;
  }
  markup(O, Markup::Immediate) << formatImm(Disp);
}

void CPU6InstPrinter::printDecOperand(const MCInst *MI, unsigned OpNo,
                                      const MCSubtargetInfo &STI,
                                      raw_ostream &O) {
  const MCOperand &MO = MI->getOperand(OpNo);
  if (!MO.isImm()) {
    printOperand(MI, OpNo, STI, O);
    return;
  }
  markup(O, Markup::Immediate) << formatDec(MO.getImm());
}

void CPU6InstPrinter::printOperand(const MCInst *MI, unsigned OpNo,
                                   const MCSubtargetInfo &STI, raw_ostream &O) {
  const MCOperand &MO = MI->getOperand(OpNo);

  if (MO.isReg()) {
    printRegName(O, MO.getReg());
    return;
  }

  if (MO.isImm()) {
    markup(O, Markup::Immediate) << formatImm(MO.getImm());
    return;
  }

  assert(MO.isExpr() && "Unknown operand kind in printOperand");
  MAI.printExpr(O, *MO.getExpr());
}
