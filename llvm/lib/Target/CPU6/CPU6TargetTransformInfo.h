//===-- CPU6TargetTransformInfo.h - CPU6 specific TTI -----------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// The cost answers IR passes get for CPU6 (loop strength reduction, constant
// hoisting, SimplifyCFG's speculation, unrolling). BasicTTIImplBase answers
// the rest from CPU6TargetLowering.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_LIB_TARGET_CPU6_CPU6TARGETTRANSFORMINFO_H
#define LLVM_LIB_TARGET_CPU6_CPU6TARGETTRANSFORMINFO_H

#include "CPU6Subtarget.h"
#include "CPU6TargetMachine.h"
#include "llvm/Analysis/TargetTransformInfo.h"
#include "llvm/CodeGen/BasicTTIImpl.h"
#include "llvm/IR/Function.h"

namespace llvm {

class CPU6TTIImpl final : public BasicTTIImplBase<CPU6TTIImpl> {
  using BaseT = BasicTTIImplBase<CPU6TTIImpl>;
  using TTI = TargetTransformInfo;

  friend BaseT;

  const CPU6Subtarget *ST;
  const CPU6TargetLowering *TLI;

  const CPU6Subtarget *getST() const { return ST; }
  const CPU6TargetLowering *getTLI() const { return TLI; }

public:
  explicit CPU6TTIImpl(const CPU6TargetMachine *TM, const Function &F)
      : BaseT(TM, F.getDataLayout()), ST(TM->getSubtargetImpl(F)),
        TLI(ST->getTargetLowering()) {}

  // A, B, X, Y, Z, and C unless it is reserved. S and P always are, and X is
  // too in a function that realigns the stack, which this cannot see. There
  // are no vector registers.
  unsigned getNumberOfRegisters(unsigned ClassID) const override {
    bool Vector = ClassID == 1;
    return Vector ? 0 : ST->reservesC() ? 5 : 6;
  }

  TypeSize
  getRegisterBitWidth(TargetTransformInfo::RegisterKind K) const override {
    return TypeSize::getFixed(K == TargetTransformInfo::RGK_Scalar ? 16 : 0);
  }

  void getUnrollingPreferences(Loop *L, ScalarEvolution &SE,
                               TTI::UnrollingPreferences &UP,
                               OptimizationRemarkEmitter *ORE) const override;

  // One DIV leaves an i16 quotient and remainder together (DIVREMrr), and a
  // signed pair is lowered onto that unsigned one. DivRemPairs then keeps a
  // remainder next to its quotient instead of rebuilding it as x - q * y.
  bool hasDivRemOp(Type *DataType, bool IsSigned) const override {
    return DataType->isIntegerTy(16);
  }

  bool isLSRCostLess(const TTI::LSRCost &C1,
                     const TTI::LSRCost &C2) const override;

  InstructionCost getArithmeticInstrCost(
      unsigned Opcode, Type *Ty, TTI::TargetCostKind CostKind,
      TTI::OperandValueInfo Op1Info = {TTI::OK_AnyValue, TTI::OP_None},
      TTI::OperandValueInfo Op2Info = {TTI::OK_AnyValue, TTI::OP_None},
      ArrayRef<const Value *> Args = {},
      const Instruction *CxtI = nullptr) const override;
};

} // end namespace llvm

#endif // LLVM_LIB_TARGET_CPU6_CPU6TARGETTRANSFORMINFO_H
