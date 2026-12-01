//===-- CPU6SelectionDAGInfo.cpp - CPU6 SelectionDAG info -----------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "CPU6SelectionDAGInfo.h"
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

const char *CPU6SelectionDAGInfo::getTargetNodeName(unsigned Opcode) const {
  // The one node with no TableGen description.
  if (Opcode == CPU6ISD::WSHIFT)
    return "CPU6ISD::WSHIFT";
  return SelectionDAGGenTargetInfo::getTargetNodeName(Opcode);
}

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

// The copy runs from the lowest address up, one byte at a time, so a
// destination one byte above the source repeats the first byte. memset
// depends on that.
static SDValue copyBlocks(SelectionDAG &DAG, const SDLoc &DL, SDValue Chain,
                          SDValue Src, SDValue Dst, uint64_t Size) {
  for (uint64_t Off = 0; Off < Size; Off += BlockBytes) {
    uint64_t N = std::min(BlockBytes, Size - Off);
    SDValue S = DAG.getMemBasePlusOffset(Src, TypeSize::getFixed(Off), DL);
    SDValue D = DAG.getMemBasePlusOffset(Dst, TypeSize::getFixed(Off), DL);
    Chain = DAG.getNode(CPU6ISD::BLK_COPY, DL, MVT::Other, Chain, S, D,
                        DAG.getTargetConstant(N - 1, DL, MVT::i8));
  }
  return Chain;
}

static SDValue fillBlocks(SelectionDAG &DAG, const SDLoc &DL, SDValue Chain,
                          uint8_t Byte, SDValue Dst, uint64_t Size) {
  for (uint64_t Off = 0; Off < Size; Off += BlockBytes) {
    uint64_t N = std::min(BlockBytes, Size - Off);
    SDValue D = DAG.getMemBasePlusOffset(Dst, TypeSize::getFixed(Off), DL);
    Chain = DAG.getNode(CPU6ISD::BLK_FILL, DL, MVT::Other, Chain,
                        DAG.getTargetConstant(Byte, DL, MVT::i8), D,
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
      return copyBlocks(DAG, DL, Chain, Src, Dst, C->getZExtValue());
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
// forward from Dst to Dst + 1.
SDValue CPU6SelectionDAGInfo::EmitTargetCodeForMemset(
    SelectionDAG &DAG, const SDLoc &DL, SDValue Chain, SDValue Dst, SDValue Val,
    SDValue Size, Align, bool, bool, MachinePointerInfo DstPtrInfo) const {
  Val = DAG.getZExtOrTrunc(Val, DL, MVT::i8);
  auto *C = dyn_cast<ConstantSDNode>(Size);
  if (!C || !fitsInBlocks(C->getZExtValue()))
    return DAG.getNode(CPU6ISD::MEMSET_LOOP, DL, MVT::Other, Chain, Dst, Val,
                       DAG.getZExtOrTrunc(Size, DL, MVT::i16));
  uint64_t N = C->getZExtValue();
  if (auto *B = dyn_cast<ConstantSDNode>(Val))
    return fillBlocks(DAG, DL, Chain, B->getZExtValue(), Dst, N);
  Chain = DAG.getStore(Chain, DL, Val, Dst, DstPtrInfo);
  if (N == 1)
    return Chain;
  SDValue Next = DAG.getMemBasePlusOffset(Dst, TypeSize::getFixed(1), DL);
  return copyBlocks(DAG, DL, Chain, Dst, Next, N - 1);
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

static SDValue loadBytes(SelectionDAG &DAG, const SDLoc &DL, EVT VT,
                         SDValue Chain, SDValue Ptr) {
  return DAG.getLoad(VT, DL, Chain, Ptr, MachinePointerInfo(), Align(1));
}

static std::pair<SDValue, SDValue> emitWideEquality(SelectionDAG &DAG,
                                                    const SDLoc &DL,
                                                    SDValue Chain, SDValue Lhs,
                                                    SDValue Rhs) {
  SDValue L = loadBytes(DAG, DL, MVT::i64, Chain, Lhs);
  SDValue R = loadBytes(DAG, DL, MVT::i64, Chain, Rhs);
  SDValue Cmp = DAG.getSetCC(DL, MVT::i1, L, R, ISD::SETNE);
  SDValue Out = DAG.getNode(ISD::TokenFactor, DL, MVT::Other, L.getValue(1),
                            R.getValue(1));
  return {Cmp, Out};
}

// Flags of lhs - rhs, then -1/0/1. Two bytes are a word SUB. Four and eight
// are BNC, whose operands are the source pointer then the destination.
static std::pair<SDValue, SDValue>
emitOrderedCompare(SelectionDAG &DAG, const SDLoc &DL, SDValue Chain,
                   SDValue Lhs, SDValue Rhs, uint64_t N) {
  if (N == 2) {
    SDValue L = loadBytes(DAG, DL, MVT::i16, Chain, Lhs);
    SDValue R = loadBytes(DAG, DL, MVT::i16, Chain, Rhs);
    SDValue Cmp =
        DAG.getNode(CPU6ISD::CMP, DL, DAG.getVTList(MVT::i16, MVT::Glue), L, R);
    SDValue Res = DAG.getNode(CPU6ISD::CMP_RES, DL, MVT::i16,
                              DAG.getTargetConstant(CPU6::BNL, DL, MVT::i16),
                              Cmp.getValue(1));
    SDValue Out = DAG.getNode(ISD::TokenFactor, DL, MVT::Other, L.getValue(1),
                              R.getValue(1));
    return {Res, Out};
  }
  unsigned Len = N == 4 ? 3 : 7;
  SDValue Cmp =
      DAG.getNode(CPU6ISD::BN_CMP, DL, DAG.getVTList(MVT::Other, MVT::Glue),
                  Chain, Rhs, Lhs, DAG.getTargetConstant(Len, DL, MVT::i8));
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
  SDValue Res;
  if (EqOnly)
    Res = DAG.getNode(
        CPU6ISD::SELECT_CC, DL, MVT::i16, DAG.getConstant(0, DL, MVT::i16),
        DAG.getConstant(1, DL, MVT::i16),
        DAG.getTargetConstant(CPU6::BZ, DL, MVT::i16), Cmp.getValue(1));
  else
    Res = DAG.getNode(CPU6ISD::CMP_RES, DL, MVT::i16,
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
