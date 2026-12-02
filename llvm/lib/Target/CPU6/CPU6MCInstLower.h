//===-- CPU6MCInstLower.h - Lower MachineInstr to MCInst --------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// MachineInstr is what instruction selection and register allocation produce.
// MCInst is what CPU6InstPrinter and CPU6MCCodeEmitter already consume. This
// is the seam between them.

#ifndef LLVM_LIB_TARGET_CPU6_CPU6MCINSTLOWER_H
#define LLVM_LIB_TARGET_CPU6_CPU6MCINSTLOWER_H

namespace llvm {

class AsmPrinter;
class MCContext;
class MCInst;
class MCOperand;
class MCSymbol;
class MachineInstr;
class MachineOperand;

class CPU6MCInstLower {
  MCContext &Ctx;
  AsmPrinter &Printer;

public:
  CPU6MCInstLower(MCContext &Ctx, AsmPrinter &Printer)
      : Ctx(Ctx), Printer(Printer) {}

  // Copies the opcode and the encoded operands into OutMI.
  void lowerInstruction(const MachineInstr *MI, MCInst &OutMI) const;

  // One operand. A symbol, global, block address, or basic block becomes an
  // MCExpr through Ctx and the same Printer symbol calls the text printer
  // uses, with the operand's offset. Returns false for an operand that is
  // not encoded: an implicit register or a register mask.
  bool lowerOperand(const MachineOperand &MO, MCOperand &MCOp) const;

private:
  MCOperand lowerSymbolOperand(const MachineOperand &MO, MCSymbol *Sym) const;
};

} // namespace llvm

#endif
