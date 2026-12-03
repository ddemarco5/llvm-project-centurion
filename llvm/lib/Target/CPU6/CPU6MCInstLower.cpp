//===-- CPU6MCInstLower.cpp - Lower MachineInstr to MCInst ------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "CPU6MCInstLower.h"
#include "MCTargetDesc/CPU6MCTargetDesc.h"
#include "llvm/CodeGen/AsmPrinter.h"
#include "llvm/CodeGen/MachineBasicBlock.h"
#include "llvm/CodeGen/MachineInstr.h"
#include "llvm/CodeGen/MachineOperand.h"
#include "llvm/MC/MCContext.h"
#include "llvm/MC/MCExpr.h"
#include "llvm/MC/MCInst.h"

using namespace llvm;

void CPU6MCInstLower::lowerInstruction(const MachineInstr *MI,
                                       MCInst &OutMI) const {
  OutMI.setOpcode(MI->getOpcode());
  // Operands go in the instruction's (outs, ins) order, which is the order
  // getBinaryCodeForInstr reads.
  for (const MachineOperand &MO : MI->operands()) {
    MCOperand MCOp;
    if (lowerOperand(MO, MCOp))
      OutMI.addOperand(MCOp);
  }
}

// Sym, plus the operand's offset when it has one. A basic block and a jump
// table have none.
MCOperand CPU6MCInstLower::lowerSymbolOperand(const MachineOperand &MO,
                                              MCSymbol *Sym) const {
  const MCExpr *Expr = MCSymbolRefExpr::create(Sym, Ctx);
  if (!MO.isMBB() && !MO.isJTI() && MO.getOffset())
    Expr = MCBinaryExpr::createAdd(
        Expr, MCConstantExpr::create(MO.getOffset(), Ctx), Ctx);
  return MCOperand::createExpr(Expr);
}

bool CPU6MCInstLower::lowerOperand(const MachineOperand &MO,
                                   MCOperand &MCOp) const {
  if (MO.isReg()) {
    // Implicit operands (argument registers, the call's regmask uses)
    // are not encoded. The regmask itself is not a register.
    if (MO.isImplicit())
      return false;
    MCOp = MCOperand::createReg(MO.getReg());
  } else if (MO.isImm()) {
    MCOp = MCOperand::createImm(MO.getImm());
  } else if (MO.isGlobal()) {
    // JSR (foo). The address word is fixup_cpu6_abs_16. The text
    // printer emits the symbol either way.
    MCOp = lowerSymbolOperand(MO, Printer.getSymbol(MO.getGlobal()));
  } else if (MO.isSymbol()) {
    MCOp = lowerSymbolOperand(
        MO, Printer.GetExternalSymbolSymbol(MO.getSymbolName()));
  } else if (MO.isMBB()) {
    MCOp = lowerSymbolOperand(MO, MO.getMBB()->getSymbol());
  } else if (MO.isBlockAddress()) {
    MCOp = lowerSymbolOperand(
        MO, Printer.GetBlockAddressSymbol(MO.getBlockAddress()));
  } else if (MO.isJTI()) {
    MCOp = lowerSymbolOperand(MO, Printer.GetJTISymbol(MO.getIndex()));
  } else if (MO.isRegMask()) {
    return false;
  } else {
    llvm_unreachable("unhandled MachineOperand");
  }
  return true;
}
