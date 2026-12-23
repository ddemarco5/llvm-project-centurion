//===-- CPU6ISelLowering.h - CPU6 DAG Lowering Interface --------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// TargetLowering sits between LLVM IR and instruction selection. It decides
// which operations are legal on the CPU and rewrites calls, arguments, and
// returns into CPU6ISD nodes that the patterns in the CPU6Instr*.td files
// match.

#ifndef LLVM_LIB_TARGET_CPU6_CPU6ISELLOWERING_H
#define LLVM_LIB_TARGET_CPU6_CPU6ISELLOWERING_H

#include "CPU6SelectionDAGInfo.h"
#include "llvm/CodeGen/SelectionDAG.h"
#include "llvm/CodeGen/TargetLowering.h"

namespace llvm {

class CPU6Subtarget;

class CPU6TargetLowering : public TargetLowering {
public:
  explicit CPU6TargetLowering(const TargetMachine &TM,
                              const CPU6Subtarget &STI);

  SDValue LowerFormalArguments(SDValue Chain, CallingConv::ID CallConv,
                               bool IsVarArg,
                               const SmallVectorImpl<ISD::InputArg> &Ins,
                               const SDLoc &DL, SelectionDAG &DAG,
                               SmallVectorImpl<SDValue> &InVals) const override;

  SDValue LowerReturn(SDValue Chain, CallingConv::ID CallConv, bool IsVarArg,
                      const SmallVectorImpl<ISD::OutputArg> &Outs,
                      const SmallVectorImpl<SDValue> &OutVals, const SDLoc &DL,
                      SelectionDAG &DAG) const override;

  // A, B, Y, and Z hold at most four words. A wider return is stored through
  // a pointer the caller passes as the first argument.
  bool CanLowerReturn(CallingConv::ID CallConv, MachineFunction &MF,
                      bool IsVarArg,
                      const SmallVectorImpl<ISD::OutputArg> &Outs,
                      LLVMContext &Context, const Type *RetTy) const override;

  SDValue LowerCall(CallLoweringInfo &CLI,
                    SmallVectorImpl<SDValue> &InVals) const override;

  // There is no GOT and no position-independent code, so every global is at
  // an absolute address and `g + 4` is one relocation with an addend. The
  // default only folds globals marked dso_local.
  bool isOffsetFoldingLegal(const GlobalAddressSDNode *) const override {
    return true;
  }

  // A byte is the low half of a word register (sub_lo), and a value wider
  // than a word is split into words, so truncating to 8, 16 or 32 bits only
  // picks a register out of what is already there.
  bool isTruncateFree(Type *FromTy, Type *ToTy) const override {
    if (!FromTy->isIntegerTy() || !ToTy->isIntegerTy())
      return false;
    return isTruncateFree(EVT::getEVT(FromTy), EVT::getEVT(ToTy));
  }
  bool isTruncateFree(EVT FromVT, EVT ToVT) const override {
    if (!FromVT.isScalarInteger() || !ToVT.isScalarInteger())
      return false;
    unsigned To = ToVT.getSizeInBits();
    return FromVT.getSizeInBits() > To && (To == 8 || To == 16 || To == 32);
  }

  // A narrower operation is never longer: an i32 operation is two word
  // operations, and a byte operation is the size of the word one or, with a
  // literal, a byte shorter. Most narrowing also needs isZExtFree, which is
  // false: zero-extending a byte clears the high half with an instruction.
  bool isNarrowingProfitable(SDNode *N, EVT SrcVT, EVT DestVT) const override {
    return isTruncateFree(SrcVT, DestVT);
  }

  // Whether LowerCall may turn this call into a tail jump; CodeGenPrepare
  // duplicates a return into the call's block only when it might.
  bool mayBeEmittedAsTailCall(const CallInst *CI) const override;

  // CodeGenPrepare compares a value already computed for the branch (an
  // add of -C, a shift) against zero. The instruction that made it set V
  // (zero), so the compare goes away.
  bool preferZeroCompareBranch() const override { return true; }

  // and (seteq a, b), (seteq c, d) becomes seteq (or (xor a, b),
  // (xor c, d)), 0: one branch instead of two compares, each a branch and a
  // join. Only a word or a byte; a wider xor or or is a bignum instruction.
  bool convertSetCCLogicToBitwiseLogic(EVT VT) const override {
    return VT.isScalarInteger() && VT.getSizeInBits() <= 16;
  }

  // Whether a cluster of switch cases becomes a jump table, by its size
  // against a compare and branch per case.
  bool isSuitableForJumpTable(const SwitchInst *SI, uint64_t NumCases,
                              uint64_t Range, ProfileSummaryInfo *PSI,
                              BlockFrequencyInfo *BFI) const override;

  // Whether the combiner may load part of a value instead of all of it.
  // Not a byte of an incoming stack argument: see the definition.
  bool shouldReduceLoadWidth(
      SDNode *Load, ISD::LoadExtType ExtTy, EVT NewVT,
      std::optional<unsigned> ByteOffset = std::nullopt) const override;

  // The modes instruction selection forms: a global plus a constant
  // (absaddr), or one register plus a constant that fits the access, a
  // signed byte for a byte and any word otherwise (addr, waddr). No
  // register plus register and no scaled index. LSR and CodeGenPrepare's
  // address sinking ask this through BasicTTIImpl.
  bool isLegalAddressingMode(const DataLayout &DL, const AddrMode &AM, Type *Ty,
                             unsigned AddrSpace,
                             Instruction *I = nullptr) const override;

  // Post-increment and pre-decrement only, and only by the access size.
  bool getPreIndexedAddressParts(SDNode *N, SDValue &Base, SDValue &Offset,
                                 ISD::MemIndexedMode &AM,
                                 SelectionDAG &DAG) const override;
  bool getPostIndexedAddressParts(SDNode *N, SDNode *Op, SDValue &Base,
                                  SDValue &Offset, ISD::MemIndexedMode &AM,
                                  SelectionDAG &DAG) const override;

  // DIV is one instruction for any integer up to 16 bits (a narrower one is
  // promoted), so a constant divisor stays DIVimmLo or the literal DIV. The
  // DAG also asks with a compare's i1 result type before turning
  // `x % c == k` into a multiply by an inverse.
  bool isIntDivCheap(EVT VT, AttributeList) const override {
    return VT.isScalarInteger() && VT.getSizeInBits() <= 16;
  }

  // No floating-point hardware. f32/f64 stay SoftenFloat via libcalls.
  bool useSoftFloat() const override { return true; }

  // Only a variable shift wider than i128 consults this: i32, i64 and i128
  // variable shifts are custom (ReplaceNodeResults), and a constant count
  // takes ExpandShiftByConstant first. The default for more than one
  // expansion step goes through a stack slot. ExpandToParts instead becomes
  // selects over two half-width shifts, which are custom again.
  ShiftLegalizationStrategy
  preferredShiftLegalizationStrategy(SelectionDAG &, SDNode *,
                                     unsigned) const override {
    return ShiftLegalizationStrategy::ExpandToParts;
  }

  // "r" picks a GPR. "{A}" and the other names go through the base class.
  std::pair<unsigned, const TargetRegisterClass *>
  getRegForInlineAsmConstraint(const TargetRegisterInfo *TRI,
                               StringRef Constraint, MVT VT) const override;

  SDValue LowerOperation(SDValue Op, SelectionDAG &DAG) const override;

  void ReplaceNodeResults(SDNode *N, SmallVectorImpl<SDValue> &Results,
                          SelectionDAG &DAG) const override;

  SDValue PerformDAGCombine(SDNode *N, DAGCombinerInfo &DCI) const override;

  MachineBasicBlock *
  EmitInstrWithCustomInserter(MachineInstr &MI,
                              MachineBasicBlock *BB) const override;

  // Replaces RETADDR once every block is selected and hasFP is final, and
  // the copies to and from a reserved C.
  void finalizeLowering(MachineFunction &MF) const override;

private:
  // Fold a store of a wide value into a 0x46 bignum op while the type is
  // still i32, i64, or i128; combineBignumRem is the srem case. A bignum
  // value that no store takes is combineBignumValue's, or after type
  // legalization ReplaceNodeResults'.
  SDValue combineBignumStore(StoreSDNode *St, SelectionDAG &DAG) const;
  SDValue combineBignumRem(StoreSDNode *St, SelectionDAG &DAG) const;
  // Fold setcc(load,load) on i32/i64/i128 into BNC plus a flag reader, and
  // setcc(load, signed-byte constant) on i32/i64 into the literal form.
  SDValue combineBignumSetCC(SDNode *N, SelectionDAG &DAG) const;
  // add/sub x, (select_cc 1, 0): a carry or borrow added to a word.
  SDValue combineCarryStep(SDNode *N, SelectionDAG &DAG) const;

  // N-word variable shift. The same inserter serves every width.
  MachineBasicBlock *EmitWideShift(MachineInstr &MI,
                                   MachineBasicBlock *BB) const;
  MachineBasicBlock *EmitWideShiftConst(MachineInstr &MI,
                                        MachineBasicBlock *BB) const;

  // Signed i16 quotient and remainder. DIV is unsigned, so both are
  // magnitudes, one DIV, then the sign is put back.
  SDValue LowerDivRem(SDValue Op, SelectionDAG &DAG) const;

  // Signed widening product. The low half matches the unsigned pair MUL.
  // The high half subtracts the other operand for each negative input.
  SDValue LowerSmulLoHi(SDValue Op, SelectionDAG &DAG) const;

  MachineBasicBlock *EmitSelect(MachineInstr &MI, MachineBasicBlock *BB) const;
  MachineBasicBlock *EmitStepCC(MachineInstr &MI, MachineBasicBlock *BB) const;
  // Variable shifts and rotates, one bit per pass of a loop.
  MachineBasicBlock *EmitOneBitLoop(MachineInstr &MI,
                                    MachineBasicBlock *BB) const;
  MachineBasicBlock *EmitMulLow(MachineInstr &MI, MachineBasicBlock *BB) const;
  MachineBasicBlock *EmitDiv(MachineInstr &MI, MachineBasicBlock *BB) const;
  MachineBasicBlock *EmitRem(MachineInstr &MI, MachineBasicBlock *BB) const;
  MachineBasicBlock *EmitMulLoHi(MachineInstr &MI, MachineBasicBlock *BB) const;
  MachineBasicBlock *EmitMemLoop(MachineInstr &MI, MachineBasicBlock *BB) const;
  // -1/0/1 from the flags of the compare glued to this pseudo.
  MachineBasicBlock *EmitCmpRes(MachineInstr &MI, MachineBasicBlock *BB) const;
  // CPF/CPFR loop for a memcmp whose length is not one immediate count.
  MachineBasicBlock *EmitMemCmpLoop(MachineInstr &MI,
                                    MachineBasicBlock *BB) const;

  SDValue LowerCallResult(SDValue Chain, SDValue InGlue,
                          ArrayRef<CCValAssign> RVLocs, const SDLoc &DL,
                          SelectionDAG &DAG,
                          SmallVectorImpl<SDValue> &InVals) const;

  // Store the address of the first variadic word into the va_list.
  SDValue LowerVASTART(SDValue Op, SelectionDAG &DAG) const;

  // llvm.returnaddress: RETADDR at depth 0, else 0.
  SDValue LowerRETURNADDR(SDValue Op, SelectionDAG &DAG) const;

  // Spill the argument registers the named parameters did not take into the
  // homes the caller reserved. Records the frame index of the first one.
  SDValue spillVarArgRegs(SDValue Chain, CCState &CCInfo, const SDLoc &DL,
                          SelectionDAG &DAG) const;
};

namespace CPU6 {
// The flags a compare left in Glue as a value of type VT: 1 when the branch
// Br would be taken and 0 otherwise, or the other way round when Inverted.
SDValue flagsToBool(SelectionDAG &DAG, const SDLoc &DL, unsigned Br,
                    SDValue Glue, EVT VT, bool Inverted = false);
} // namespace CPU6

} // namespace llvm

#endif
