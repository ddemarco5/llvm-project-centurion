//===-- CPU6ISelDAGToDAG.cpp - CPU6 instruction selector --------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Select() is the instruction selector. Nodes that are already machine opcodes
// are left alone. Everything else goes to SelectCode, which TableGen builds
// from the patterns in the CPU6Instr*.td files. A miss prints "Cannot select:"
// and the DAG node.
//
// The Select*Addr functions below are the ComplexPatterns that file uses for
// addresses, the same split RISC-V makes between SelectAddrRegImm and
// SelectFrameAddrRegImm.

#include "CPU6.h"
#include "CPU6TargetMachine.h"
#include "MCTargetDesc/CPU6MCTargetDesc.h"
#include "llvm/CodeGen/SelectionDAGISel.h"
#include "llvm/IR/InlineAsm.h"
#include "llvm/Support/MathExtras.h"

using namespace llvm;

#define DEBUG_TYPE "cpu6-isel"
#define PASS_NAME "CPU6 DAG->DAG Pattern Instruction Selection"

namespace {

class CPU6DAGToDAGISel : public SelectionDAGISel {
public:
  CPU6DAGToDAGISel(CPU6TargetMachine &TM, CodeGenOptLevel OptLevel)
      : SelectionDAGISel(TM, OptLevel) {}

private:
#include "CPU6GenDAGISel.inc"

  void Select(SDNode *Node) override;

  bool SelectInlineAsmMemoryOperand(const SDValue &Op,
                                    InlineAsm::ConstraintCode ConstraintID,
                                    std::vector<SDValue> &OutOps) override;

  void splitBaseOffset(SDValue N, SDValue &Base, SDValue &Disp, unsigned Bits);
  bool SelectAddr(SDValue N, SDValue &Base, SDValue &Disp);
  bool SelectWordAddr(SDValue N, SDValue &Base, SDValue &Disp);
  bool SelectBignumAddr(SDValue N, SDValue &Base, SDValue &Disp);
  bool SelectBignumAbs(SDValue N, SDValue &Addr);
  bool SelectBlkIdx(SDValue N, SDValue &Base, SDValue &Disp);
  bool SelectBlkFrame(SDValue N, SDValue &Base, SDValue &Disp);
  bool SelectFrameAddr(SDValue N, SDValue &Base, SDValue &Disp);
  bool SelectAbsAddr(SDValue N, SDValue &Addr);
  bool selectIndexedLoad(SDNode *Node);
};

class CPU6DAGToDAGISelLegacy : public SelectionDAGISelLegacy {
public:
  static char ID;
  CPU6DAGToDAGISelLegacy(CPU6TargetMachine &TM, CodeGenOptLevel OptLevel)
      : SelectionDAGISelLegacy(
            ID, std::make_unique<CPU6DAGToDAGISel>(TM, OptLevel)) {}
};

} // namespace

char CPU6DAGToDAGISelLegacy::ID = 0;

INITIALIZE_PASS(CPU6DAGToDAGISelLegacy, DEBUG_TYPE, PASS_NAME, false, false)

FunctionPass *llvm::createCPU6ISelDag(CPU6TargetMachine &TM,
                                      CodeGenOptLevel OptLevel) {
  return new CPU6DAGToDAGISelLegacy(TM, OptLevel);
}

CPU6ISelDAGToDAGPass::CPU6ISelDAGToDAGPass(CPU6TargetMachine &TM,
                                           CodeGenOptLevel OptLevel)
    : SelectionDAGISelPass(std::make_unique<CPU6DAGToDAGISel>(TM, OptLevel)) {}

void CPU6DAGToDAGISel::Select(SDNode *Node) {
  // Already a machine instruction (for example a node emitted by custom
  // lowering). Nothing to match.
  if (Node->isMachineOpcode()) {
    Node->setNodeId(-1);
    return;
  }

  // A node TableGen patterns cannot express goes in a switch on getOpcode()
  // before this call.
  switch (Node->getOpcode()) {
  case CPU6ISD::BR_CC:
    // (chain, block, branch opcode, glue) becomes that branch.
    CurDAG->SelectNodeTo(
        Node, Node->getConstantOperandVal(2), MVT::Other,
        {Node->getOperand(1), Node->getOperand(0), Node->getOperand(3)});
    return;
  case ISD::LOAD:
    if (selectIndexedLoad(Node))
      return;
    break;
  }
  SelectCode(Node);
}

// POST_INC / PRE_DEC became a load whose offset is the access size. The data
// register is chosen after register allocation; the pseudo only names it.
// The load has two results besides its chain, so it is selected here; the
// indexed stores are patterns in CPU6InstrCompiler.td. An indexed load that
// is not one of those strides is a bug in the address hook, and SelectCode
// then reports it.
bool CPU6DAGToDAGISel::selectIndexedLoad(SDNode *Node) {
  auto *LD = cast<LoadSDNode>(Node);
  ISD::MemIndexedMode AM = LD->getAddressingMode();
  if ((AM != ISD::POST_INC && AM != ISD::PRE_DEC) ||
      LD->getExtensionType() != ISD::NON_EXTLOAD)
    return false;
  const auto *Off = dyn_cast<ConstantSDNode>(LD->getOffset());
  const EVT VT = LD->getMemoryVT();
  if (!Off || (VT != MVT::i8 && VT != MVT::i16))
    return false;
  const bool Pre = AM == ISD::PRE_DEC;
  const bool Word = VT == MVT::i16;
  const int64_t Size = Word ? 2 : 1;
  if (Off->getSExtValue() != (Pre ? -Size : Size))
    return false;

  static constexpr unsigned Opcodes[2][2] = {{CPU6::LDB_POST, CPU6::LDB_PRE},
                                             {CPU6::LDW_POST, CPU6::LDW_PRE}};
  MachineSDNode *Res = CurDAG->getMachineNode(
      Opcodes[Word][Pre], SDLoc(LD), LD->getValueType(0), MVT::i16, MVT::Other,
      LD->getBasePtr(), LD->getChain());
  CurDAG->setNodeMemRefs(Res, {LD->getMemOperand()});
  Res->setNodeId(-1);
  ReplaceUses(LD, Res);
  CurDAG->RemoveDeadNode(LD);
  return true;
}

// "m" uses the same address match as a load. A symbol is `(addr)`. Anything
// else is SelectAddr's `(r),disp`, and eliminateFrameIndex fills in a slot.
bool CPU6DAGToDAGISel::SelectInlineAsmMemoryOperand(
    const SDValue &Op, InlineAsm::ConstraintCode ConstraintID,
    std::vector<SDValue> &OutOps) {
  if (ConstraintID != InlineAsm::ConstraintCode::m &&
      ConstraintID != InlineAsm::ConstraintCode::o)
    return true;

  SDValue Base, Disp;
  if (SelectAbsAddr(Op, Base)) {
    OutOps.push_back(Base);
    return false;
  }
  SelectAddr(Op, Base, Disp);
  OutOps.push_back(Base);
  OutOps.push_back(Disp);
  return false;
}

// Takes a constant addend that fits in Bits off N and returns it. N stays as
// it was when it has no such addend.
static std::optional<int64_t> peelOffset(SelectionDAG &DAG, SDValue &N,
                                         unsigned Bits) {
  if (!DAG.isBaseWithConstantOffset(N))
    return std::nullopt;
  int64_t C = cast<ConstantSDNode>(N.getOperand(1))->getSExtValue();
  if (!isIntN(Bits, C))
    return std::nullopt;
  N = N.getOperand(0);
  return C;
}

// Base plus a constant that fits in Bits. A constant that does not fit stays
// in the base, which is then selected as an add. A frame index becomes the
// target node eliminateFrameIndex replaces with S or X.
void CPU6DAGToDAGISel::splitBaseOffset(SDValue N, SDValue &Base, SDValue &Disp,
                                       unsigned Bits) {
  int64_t Off = peelOffset(*CurDAG, N, Bits).value_or(0);
  if (auto *FI = dyn_cast<FrameIndexSDNode>(N))
    Base = CurDAG->getTargetFrameIndex(FI->getIndex(), MVT::i16);
  else
    Base = N;
  Disp = CurDAG->getSignedTargetConstant(Off, SDLoc(N), MVT::i16);
}

// `(r),disp` for a byte access. lea_mod in webCenREE sign-extends the
// displacement byte.
bool CPU6DAGToDAGISel::SelectAddr(SDValue N, SDValue &Base, SDValue &Disp) {
  splitBaseOffset(N, Base, Disp, 8);
  return true;
}

// `(r),disp` for a word access. XFR and STR take a word displacement, so
// any constant offset folds and needs no add.
bool CPU6DAGToDAGISel::SelectWordAddr(SDValue N, SDValue &Base, SDValue &Disp) {
  // A jump-table entry, (index * 2) + table: the table's address is the
  // displacement word.
  if (N.getOpcode() == ISD::ADD) {
    for (unsigned I = 0; I < 2; ++I) {
      if (auto *J = dyn_cast<JumpTableSDNode>(N.getOperand(I))) {
        Base = N.getOperand(1 - I);
        Disp = CurDAG->getTargetJumpTable(J->getIndex(), MVT::i16);
        return true;
      }
    }
  }
  splitBaseOffset(N, Base, Disp, 16);
  return true;
}

// True when every use of this value is the same node. A bignum address used
// by two instructions stays in a register: folding it into each instruction
// repeats the displacement and the add was smaller.
static bool onlyUsedByOneNode(const SDNode *N) {
  const SDNode *User = nullptr;
  for (const SDNode *U : N->users()) {
    if (!User)
      User = U;
    else if (U != User)
      return false;
  }
  return User != nullptr;
}

static bool isAddressWord(SDValue N) {
  switch (N.getOpcode()) {
  case ISD::GlobalAddress:
  case ISD::ExternalSymbol:
  case ISD::BlockAddress:
  case ISD::JumpTable:
  case ISD::Constant:
  case ISD::TargetGlobalAddress:
  case ISD::TargetExternalSymbol:
  case ISD::TargetBlockAddress:
  case ISD::TargetJumpTable:
  case ISD::TargetConstant:
    return true;
  default:
    return false;
  }
}

// Indexed bignum operand: a frame index (SelectBlkFrame), or a register plus
// a nonzero signed byte (SelectBlkIdx). The frame offset is filled in by
// eliminateFrameIndex. A bare register stays the register form, which is two
// bytes shorter than an index of 0. The displacement the pattern sees is an
// i8, matching simm8 on the encoding.
bool CPU6DAGToDAGISel::SelectBignumAddr(SDValue N, SDValue &Base,
                                        SDValue &Disp) {
  return SelectBlkFrame(N, Base, Disp) || SelectBlkIdx(N, Base, Disp);
}

// Absolute bignum or block-move operand, and only when this instruction is
// its only user. A global used again is loaded once and shared. AA does not
// use this: two address words are still smaller than materializing both.
bool CPU6DAGToDAGISel::SelectBignumAbs(SDValue N, SDValue &Addr) {
  if (!onlyUsedByOneNode(N.getNode()))
    return false;
  return SelectAbsAddr(N, Addr);
}

// Register plus a nonzero signed byte. A frame index is SelectBlkFrame, and
// only on forms that can widen to a 16-bit displacement. A bare register (or
// add %p, 0) and an address word stay the register and absolute forms.
bool CPU6DAGToDAGISel::SelectBlkIdx(SDValue N, SDValue &Base, SDValue &Disp) {
  if (!onlyUsedByOneNode(N.getNode()))
    return false;
  SDLoc DL(N);
  std::optional<int64_t> Off = peelOffset(*CurDAG, N, 8);
  if (!Off || *Off == 0 || isa<FrameIndexSDNode>(N) || isAddressWord(N))
    return false;
  Base = N;
  Disp = CurDAG->getSignedTargetConstant(*Off, DL, MVT::i8);
  return true;
}

// A frame index, or a frame index plus a signed byte. The slot's real
// distance from S or X is filled in by eliminateFrameIndex, which widens an
// 8-bit form when that distance does not fit. A wider addend leaves N an
// add, which is no frame index.
bool CPU6DAGToDAGISel::SelectBlkFrame(SDValue N, SDValue &Base, SDValue &Disp) {
  if (!onlyUsedByOneNode(N.getNode()))
    return false;
  SDLoc DL(N);
  int64_t Off = peelOffset(*CurDAG, N, 8).value_or(0);
  auto *FI = dyn_cast<FrameIndexSDNode>(N);
  if (!FI)
    return false;
  Base = CurDAG->getTargetFrameIndex(FI->getIndex(), MVT::i16);
  Disp = CurDAG->getSignedTargetConstant(Off, DL, MVT::i8);
  return true;
}

// The address of a slot: S plus a word. Only a frame index is this; any
// other add is the ordinary add-immediate pattern.
bool CPU6DAGToDAGISel::SelectFrameAddr(SDValue N, SDValue &Base,
                                       SDValue &Disp) {
  splitBaseOffset(N, Base, Disp, 16);
  return Base.getOpcode() == ISD::TargetFrameIndex;
}

// The direct form's address word. A constant added to a global is already
// in the node's offset; getNode folds it.
bool CPU6DAGToDAGISel::SelectAbsAddr(SDValue N, SDValue &Addr) {
  if (auto *G = dyn_cast<GlobalAddressSDNode>(N))
    Addr = CurDAG->getTargetGlobalAddress(G->getGlobal(), SDLoc(N), MVT::i16,
                                          G->getOffset());
  else if (auto *E = dyn_cast<ExternalSymbolSDNode>(N))
    Addr = CurDAG->getTargetExternalSymbol(E->getSymbol(), MVT::i16);
  else if (auto *B = dyn_cast<BlockAddressSDNode>(N))
    Addr = CurDAG->getTargetBlockAddress(B->getBlockAddress(), MVT::i16,
                                         B->getOffset());
  else if (auto *J = dyn_cast<JumpTableSDNode>(N))
    Addr = CurDAG->getTargetJumpTable(J->getIndex(), MVT::i16);
  else if (auto *C = dyn_cast<ConstantSDNode>(N))
    Addr = CurDAG->getTargetConstant(C->getZExtValue(), SDLoc(N), MVT::i16);
  else
    return false;
  return true;
}
