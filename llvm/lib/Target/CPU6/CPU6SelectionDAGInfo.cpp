//===-- CPU6SelectionDAGInfo.cpp - CPU6 SelectionDAG info -----------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "CPU6SelectionDAGInfo.h"
#include "CPU6ISelLowering.h"
#include "MCTargetDesc/CPU6MCTargetDesc.h"
#include "llvm/Analysis/ValueTracking.h"
#include "llvm/CodeGen/SelectionDAG.h"
#include "llvm/IR/GlobalVariable.h"
#include <algorithm>

#define GET_SDNODE_DESC
#include "CPU6GenSDNodeInfo.inc"

using namespace llvm;

CPU6SelectionDAGInfo::CPU6SelectionDAGInfo()
    : SelectionDAGGenTargetInfo(CPU6GenSDNodeInfo) {}

CPU6SelectionDAGInfo::~CPU6SelectionDAGInfo() = default;

// memcpy, memmove, and memset. A constant size is one MVF or FIL per 256
// bytes. A run-time size, or a constant past MaxBlocks of them, is the
// MEMCPY_LOOP or MEMSET_LOOP pseudo (EmitMemLoop). Copies of one or two bytes
// never get here: MaxStoresPerMemcpy and friends leave them to a load and a
// store.

// MVF and FIL take count-1 in a byte.
static constexpr uint64_t BlockBytes = 256;
// Each MVF is four bytes and FIL five, plus an ADD to form each address past
// the first block. The loop is about 30 bytes.
static constexpr uint64_t MaxBlocks = 4;

static bool fitsInBlocks(uint64_t Size) {
  return Size <= MaxBlocks * BlockBytes;
}

// One BLK_COPY or BLK_FILL per 256 bytes. Src is the source pointer of a
// copy, stepped with Dst, or the byte constant of a fill. The copy runs from
// the lowest address up, one byte at a time, so a destination one byte above
// the source repeats the first byte. memset depends on that.
static SDValue emitBlocks(SelectionDAG &DAG, const SDLoc &DL, unsigned Opc,
                          SDValue Chain, SDValue Src, SDValue Dst,
                          uint64_t Size) {
  bool Fill = Opc == CPU6ISD::BLK_FILL;
  for (uint64_t Off = 0; Off < Size; Off += BlockBytes) {
    uint64_t N = std::min(BlockBytes, Size - Off);
    SDValue S =
        Fill ? Src : DAG.getMemBasePlusOffset(Src, TypeSize::getFixed(Off), DL);
    SDValue D = DAG.getMemBasePlusOffset(Dst, TypeSize::getFixed(Off), DL);
    Chain = DAG.getNode(Opc, DL, MVT::Other, Chain, S, D,
                        DAG.getTargetConstant(N - 1, DL, MVT::i8));
  }
  return Chain;
}

SDValue CPU6SelectionDAGInfo::EmitTargetCodeForMemcpy(
    SelectionDAG &DAG, const SDLoc &DL, SDValue Chain, SDValue Dst, SDValue Src,
    SDValue Size, Align, Align, bool, bool, MachinePointerInfo,
    MachinePointerInfo) const {
  if (auto *C = dyn_cast<ConstantSDNode>(Size))
    if (fitsInBlocks(C->getZExtValue()))
      return emitBlocks(DAG, DL, CPU6ISD::BLK_COPY, Chain, Src, Dst,
                        C->getZExtValue());
  return DAG.getNode(CPU6ISD::MEMCPY_LOOP, DL, MVT::Other, Chain, Src, Dst,
                     DAG.getZExtOrTrunc(Size, DL, MVT::i16));
}

// A pointer as a base and a constant offset from it.
static std::pair<SDValue, int64_t> splitConstantOffset(SDValue Ptr,
                                                       SelectionDAG &DAG) {
  int64_t Off = 0;
  while (DAG.isBaseWithConstantOffset(Ptr)) {
    Off += cast<ConstantSDNode>(Ptr.getOperand(1))->getSExtValue();
    Ptr = Ptr.getOperand(0);
  }
  return {Ptr, Off};
}

// Two different stack slots, or two different global variables, never
// share a byte.
static bool distinctObjects(SDValue A, SDValue B) {
  if (auto *FA = dyn_cast<FrameIndexSDNode>(A))
    if (auto *FB = dyn_cast<FrameIndexSDNode>(B))
      return FA->getIndex() != FB->getIndex();
  auto *GA = dyn_cast<GlobalAddressSDNode>(A);
  auto *GB = dyn_cast<GlobalAddressSDNode>(B);
  return GA && GB && GA->getGlobal() != GB->getGlobal() &&
         isa<GlobalVariable>(GA->getGlobal()) &&
         isa<GlobalVariable>(GB->getGlobal());
}

// An ascending copy is a memmove when the destination does not start above
// the source inside it: the same base with the destination at or below the
// source, or two objects that cannot overlap. Otherwise MEMMOVE_LOOP picks
// the direction at run time. There is no memmove to call.
SDValue CPU6SelectionDAGInfo::EmitTargetCodeForMemmove(
    SelectionDAG &DAG, const SDLoc &DL, SDValue Chain, SDValue Dst, SDValue Src,
    SDValue Size, Align DstAlign, Align SrcAlign, bool IsVolatile,
    MachinePointerInfo DstPtrInfo, MachinePointerInfo SrcPtrInfo) const {
  auto [DstBase, DstOff] = splitConstantOffset(Dst, DAG);
  auto [SrcBase, SrcOff] = splitConstantOffset(Src, DAG);
  bool Forward =
      DstBase == SrcBase ? DstOff <= SrcOff : distinctObjects(DstBase, SrcBase);
  if (!Forward)
    return DAG.getNode(CPU6ISD::MEMMOVE_LOOP, DL, MVT::Other, Chain, Src, Dst,
                       DAG.getZExtOrTrunc(Size, DL, MVT::i16));
  return EmitTargetCodeForMemcpy(DAG, DL, Chain, Dst, Src, Size, DstAlign,
                                 SrcAlign, IsVolatile, /*AlwaysInline=*/false,
                                 DstPtrInfo, SrcPtrInfo);
}

// A constant byte is FIL. Otherwise the byte is stored at Dst and copied
// forward from Dst to Dst + 1. The loop takes a constant byte as a target
// constant, for FILR (MEMFILLLOOP), except under optsize, where a byte loop
// with the byte in a register is smaller.
SDValue CPU6SelectionDAGInfo::EmitTargetCodeForMemset(
    SelectionDAG &DAG, const SDLoc &DL, SDValue Chain, SDValue Dst, SDValue Val,
    SDValue Size, Align, bool, bool, MachinePointerInfo DstPtrInfo) const {
  Val = DAG.getZExtOrTrunc(Val, DL, MVT::i8);
  auto *C = dyn_cast<ConstantSDNode>(Size);
  if (!C || !fitsInBlocks(C->getZExtValue())) {
    auto *B = dyn_cast<ConstantSDNode>(Val);
    if (B && !DAG.getMachineFunction().getFunction().hasOptSize())
      Val = DAG.getTargetConstant(B->getZExtValue(), DL, MVT::i8);
    return DAG.getNode(CPU6ISD::MEMSET_LOOP, DL, MVT::Other, Chain, Dst, Val,
                       DAG.getZExtOrTrunc(Size, DL, MVT::i16));
  }
  uint64_t N = C->getZExtValue();
  if (auto *B = dyn_cast<ConstantSDNode>(Val))
    return emitBlocks(DAG, DL, CPU6ISD::BLK_FILL, Chain,
                      DAG.getTargetConstant(B->getZExtValue(), DL, MVT::i8),
                      Dst, N);
  Chain = DAG.getStore(Chain, DL, Val, Dst, DstPtrInfo);
  if (N == 1)
    return Chain;
  SDValue Next = DAG.getMemBasePlusOffset(Dst, TypeSize::getFixed(1), DL);
  return emitBlocks(DAG, DL, CPU6ISD::BLK_COPY, Chain, Dst, Next, N - 1);
}

// memcmp. A constant 2 or 4 bytes compared only with zero is left to the
// builder, which already emits one word compare or BNC 3,3. Eight bytes
// compared only with zero is the same BNC 7,7 the bignum setcc fold emits.
// Any other constant length up to 256 is one CPF. A longer or run-time
// length is the CPFR loop.
//
// CenREE: CPF sets V when every byte matches and Minus when the
// destination's first differing byte is unsigned-less than the source.
// Link stays clear. BNC and SUB do use Link (set means no borrow), so the
// less-than branch is BM after CPF and BNL after BNC or SUB. The returned
// order is -1, 0, or 1. An equality test wants 0 when the buffers match,
// and the icmp eq 0 of that folds back onto the same flags.

// Both buffers loaded as one VT each, from the same memory state. Out joins
// the two loads' chains.
struct LoadPair {
  SDValue L, R, Out;
};

static LoadPair loadPair(SelectionDAG &DAG, const SDLoc &DL, EVT VT,
                         SDValue Chain, SDValue Lhs, SDValue Rhs) {
  SDValue L = DAG.getLoad(VT, DL, Chain, Lhs, MachinePointerInfo(), Align(1));
  SDValue R = DAG.getLoad(VT, DL, Chain, Rhs, MachinePointerInfo(), Align(1));
  SDValue Out = DAG.getNode(ISD::TokenFactor, DL, MVT::Other, L.getValue(1),
                            R.getValue(1));
  return {L, R, Out};
}

static std::pair<SDValue, SDValue> emitWideEquality(SelectionDAG &DAG,
                                                    const SDLoc &DL,
                                                    SDValue Chain, SDValue Lhs,
                                                    SDValue Rhs) {
  auto [L, R, Out] = loadPair(DAG, DL, MVT::i64, Chain, Lhs, Rhs);
  return {DAG.getSetCC(DL, MVT::i1, L, R, ISD::SETNE), Out};
}

// Flags of lhs - rhs, then -1/0/1. Two bytes are a word SUB. Four and eight
// are BNC, whose operands are the source pointer then the destination.
static std::pair<SDValue, SDValue>
emitOrderedCompare(SelectionDAG &DAG, const SDLoc &DL, SDValue Chain,
                   SDValue Lhs, SDValue Rhs, uint64_t N) {
  if (N == 2) {
    auto [L, R, Out] = loadPair(DAG, DL, MVT::i16, Chain, Lhs, Rhs);
    SDValue Cmp =
        DAG.getNode(CPU6ISD::CMP, DL, DAG.getVTList(MVT::i16, MVT::Glue), L, R);
    SDValue Res = DAG.getNode(CPU6ISD::CMP_RES, DL, MVT::i16,
                              DAG.getTargetConstant(CPU6::BNL, DL, MVT::i16),
                              Cmp.getValue(1));
    return {Res, Out};
  }
  SDValue Cmp =
      DAG.getNode(CPU6ISD::BN_CMP, DL, DAG.getVTList(MVT::Other, MVT::Glue),
                  Chain, Rhs, Lhs, DAG.getTargetConstant(N - 1, DL, MVT::i8));
  SDValue Res = DAG.getNode(CPU6ISD::CMP_RES, DL, MVT::i16,
                            DAG.getTargetConstant(CPU6::BNL, DL, MVT::i16),
                            Cmp.getValue(1));
  return {Res, Cmp};
}

static std::pair<SDValue, SDValue>
emitBlockCompare(SelectionDAG &DAG, const SDLoc &DL, SDValue Chain, SDValue Lhs,
                 SDValue Rhs, uint64_t N, bool EqOnly) {
  // CPF src,dst flags of dst - src at the first difference. dst is lhs.
  SDValue Cmp =
      DAG.getNode(CPU6ISD::BLK_CMP, DL, DAG.getVTList(MVT::Other, MVT::Glue),
                  Chain, Rhs, Lhs, DAG.getTargetConstant(N - 1, DL, MVT::i8));
  // Equality is 0 when the buffers match.
  SDValue Res =
      EqOnly ? CPU6::flagsToBool(DAG, DL, CPU6::BZ, Cmp.getValue(1), MVT::i16,
                                 /*Inverted=*/true)
             : DAG.getNode(CPU6ISD::CMP_RES, DL, MVT::i16,
                           DAG.getTargetConstant(CPU6::BM, DL, MVT::i16),
                           Cmp.getValue(1));
  return {Res, Cmp};
}

std::pair<SDValue, SDValue> CPU6SelectionDAGInfo::EmitTargetCodeForMemcmp(
    SelectionDAG &DAG, const SDLoc &DL, SDValue Chain, SDValue Lhs, SDValue Rhs,
    SDValue Size, const CallInst *CI) const {
  bool EqOnly = CI && isOnlyUsedInZeroEqualityComparison(CI);
  auto *C = dyn_cast<ConstantSDNode>(Size);
  if (!C || C->getZExtValue() > 256) {
    unsigned Kind = EqOnly ? 0 : 1;
    SDValue Node = DAG.getNode(CPU6ISD::MEMCMP_LOOP, DL,
                               DAG.getVTList(MVT::i16, MVT::Other), Chain, Lhs,
                               Rhs, DAG.getZExtOrTrunc(Size, DL, MVT::i16),
                               DAG.getTargetConstant(Kind, DL, MVT::i16));
    return {Node, Node.getValue(1)};
  }
  uint64_t N = C->getZExtValue();
  if (N == 0)
    return {DAG.getConstant(0, DL, MVT::i16), Chain};
  if (EqOnly && (N == 2 || N == 4))
    return {};
  if (EqOnly && N == 8)
    return emitWideEquality(DAG, DL, Chain, Lhs, Rhs);
  if (N == 2 || N == 4 || N == 8)
    return emitOrderedCompare(DAG, DL, Chain, Lhs, Rhs, N);
  return emitBlockCompare(DAG, DL, Chain, Lhs, Rhs, N, EqOnly);
}
