//===-- CPU6SelectionDAGInfo.h - CPU6 SelectionDAG info ---------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// The CPU6ISD nodes and the memory intrinsics that become them. The node
// enum, names, and descriptions are generated from the CPU6SDNode records in
// CPU6InstrPatterns.td.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_LIB_TARGET_CPU6_CPU6SELECTIONDAGINFO_H
#define LLVM_LIB_TARGET_CPU6_CPU6SELECTIONDAGINFO_H

#include "llvm/CodeGen/SelectionDAGTargetInfo.h"

#define GET_SDNODE_ENUM
#include "CPU6GenSDNodeInfo.inc"

namespace llvm {

// memcpy, memmove, memset, and memcmp on the 0x47 and 0x67 block ops. See the
// Block move section of CPU6InstrInfo.td.
class CPU6SelectionDAGInfo : public SelectionDAGGenTargetInfo {
public:
  CPU6SelectionDAGInfo();

  ~CPU6SelectionDAGInfo() override;

  SDValue EmitTargetCodeForMemcpy(SelectionDAG &DAG, const SDLoc &DL,
                                  SDValue Chain, SDValue Dst, SDValue Src,
                                  SDValue Size, Align DstAlign, Align SrcAlign,
                                  bool IsVolatile, bool AlwaysInline,
                                  MachinePointerInfo DstPtrInfo,
                                  MachinePointerInfo SrcPtrInfo) const override;

  SDValue
  EmitTargetCodeForMemmove(SelectionDAG &DAG, const SDLoc &DL, SDValue Chain,
                           SDValue Dst, SDValue Src, SDValue Size,
                           Align DstAlign, Align SrcAlign, bool IsVolatile,
                           MachinePointerInfo DstPtrInfo,
                           MachinePointerInfo SrcPtrInfo) const override;

  SDValue EmitTargetCodeForMemset(SelectionDAG &DAG, const SDLoc &DL,
                                  SDValue Chain, SDValue Dst, SDValue Val,
                                  SDValue Size, Align Alignment,
                                  bool IsVolatile, bool AlwaysInline,
                                  MachinePointerInfo DstPtrInfo) const override;

  std::pair<SDValue, SDValue>
  EmitTargetCodeForMemcmp(SelectionDAG &DAG, const SDLoc &DL, SDValue Chain,
                          SDValue Op1, SDValue Op2, SDValue Op3,
                          const CallInst *CI) const override;
};

} // namespace llvm

#endif // LLVM_LIB_TARGET_CPU6_CPU6SELECTIONDAGINFO_H
