//===-- CPU6TargetTransformInfo.cpp - CPU6 specific TTI -------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "CPU6TargetTransformInfo.h"

using namespace llvm;

// Loop strength reduction compares solutions by instruction count first, then
// registers. The default puts registers first, which can keep an extra add in
// the loop to save a register; on CPU6 every instruction in a loop is paid on
// every trip. A solution that adds base registers inside the loop needs a
// temporary for the sum, so that counts as one more register.
bool CPU6TTIImpl::isLSRCostLess(const TTI::LSRCost &C1,
                                const TTI::LSRCost &C2) const {
  unsigned C1Regs = C1.NumRegs + (C1.NumBaseAdds != 0);
  unsigned C2Regs = C2.NumRegs + (C2.NumBaseAdds != 0);
  return std::tie(C1.Insns, C1Regs, C1.AddRecCost, C1.NumIVMuls,
                  C1.NumBaseAdds, C1.ScaleCost, C1.ImmCost, C1.SetupCost) <
         std::tie(C2.Insns, C2Regs, C2.AddRecCost, C2.NumIVMuls,
                  C2.NumBaseAdds, C2.ScaleCost, C2.ImmCost, C2.SetupCost);
}

// BasicTTI prices an operation on an illegal integer as that many legal
// ones, so an i32 multiply would cost two i16 multiplies. CPU6 does an i32 or
// i64 multiply, signed divide or signed remainder as one 0x46 bignum
// instruction on operands in memory, an unsigned divide or remainder of
// those widths as a library call, and a shift by a variable count, at any
// width, as a loop of one-bit shifts. Price each as an expensive operation
// per word, and the call twice that, so SimplifyCFG does not speculate them
// and the unroller does not take them for cheap.
InstructionCost CPU6TTIImpl::getArithmeticInstrCost(
    unsigned Opcode, Type *Ty, TTI::TargetCostKind CostKind,
    TTI::OperandValueInfo Op1Info, TTI::OperandValueInfo Op2Info,
    ArrayRef<const Value *> Args, const Instruction *CxtI) const {
  InstructionCost Base = BaseT::getArithmeticInstrCost(
      Opcode, Ty, CostKind, Op1Info, Op2Info, Args, CxtI);
  if (!Ty->isIntegerTy())
    return Base;
  unsigned Bits = Ty->getIntegerBitWidth();
  InstructionCost Words = std::max(1u, divideCeil(Bits, 16));
  InstructionCost Expensive = Words * TTI::TCC_Expensive;
  switch (TLI->InstructionOpcodeToISD(Opcode)) {
  case ISD::MUL:
  case ISD::SDIV:
  case ISD::SREM:
    return Bits > 16 ? std::max(Base, Expensive) : Base;
  case ISD::UDIV:
  case ISD::UREM:
    return Bits > 16 ? std::max(Base, 2 * Expensive) : Base;
  case ISD::SHL:
  case ISD::SRL:
  case ISD::SRA:
    return Op2Info.isConstant() ? Base : std::max(Base, Expensive);
  default:
    return Base;
  }
}
