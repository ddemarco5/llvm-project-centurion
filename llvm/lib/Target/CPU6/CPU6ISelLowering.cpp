//===-- CPU6ISelLowering.cpp - CPU6 DAG Lowering Implementation -*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "CPU6ISelLowering.h"
#include "CPU6InstrInfo.h"
#include "CPU6MachineFunctionInfo.h"
#include "CPU6Subtarget.h"
#include "MCTargetDesc/CPU6MCTargetDesc.h"
#include "llvm/CodeGen/CallingConvLower.h"
#include "llvm/CodeGen/MachineFrameInfo.h"
#include "llvm/CodeGen/MachineInstrBuilder.h"
#include "llvm/CodeGen/MachineMemOperand.h"
#include "llvm/CodeGen/SelectionDAGAddressAnalysis.h"
#include "llvm/IR/Argument.h"
#include "llvm/IR/Function.h"
#include "llvm/IR/Instructions.h"
#include "llvm/MC/MCRegister.h"
#include "llvm/Target/TargetMachine.h"
#include <algorithm>
#include <optional>

using namespace llvm;

#define GET_CALLING_CONV_IMPL
#include "CPU6GenCallingConv.inc"

// CC_CPU6 promotes an i8 to i16. LocInfo says how, and the register or the
// stack slot is the widened value.

// Argument registers, in the order CC_CPU6 assigns them. A variadic call
// reserves one word of the outgoing area for each, ahead of any stack
// argument, so the words va_arg walks are contiguous: A's home, then B, Y,
// Z, then the first stack word.
static const MCPhysReg CPU6ArgRegs[] = {CPU6::rA, CPU6::rB, CPU6::rY, CPU6::rZ};
static constexpr unsigned CPU6ArgRegBytes = 2;
// JSR pushes X. The caller's offset N is the callee's incoming S + N + 2.
static constexpr int CPU6IncomingArgBias = 2;

static void reserveVarArgHomes(CCState &CCInfo) {
  CCInfo.AllocateStack(std::size(CPU6ArgRegs) * CPU6ArgRegBytes, Align(1));
}
static SDValue extendToLoc(SelectionDAG &DAG, const SDLoc &DL, SDValue Val,
                           const CCValAssign &VA) {
  switch (VA.getLocInfo()) {
  case CCValAssign::Full:
    return Val;
  case CCValAssign::SExt:
    return DAG.getNode(ISD::SIGN_EXTEND, DL, VA.getLocVT(), Val);
  case CCValAssign::ZExt:
    return DAG.getNode(ISD::ZERO_EXTEND, DL, VA.getLocVT(), Val);
  case CCValAssign::AExt:
    return DAG.getNode(ISD::ANY_EXTEND, DL, VA.getLocVT(), Val);
  default:
    llvm_unreachable("unexpected argument or return value promotion");
  }
}

// The widened value arrives in a word. Record the extension, then take the
// original width back.
static SDValue narrowFromLoc(SelectionDAG &DAG, const SDLoc &DL, SDValue Val,
                             const CCValAssign &VA) {
  if (VA.getLocInfo() == CCValAssign::SExt)
    Val = DAG.getNode(ISD::AssertSext, DL, VA.getLocVT(), Val,
                      DAG.getValueType(VA.getValVT()));
  else if (VA.getLocInfo() == CCValAssign::ZExt)
    Val = DAG.getNode(ISD::AssertZext, DL, VA.getLocVT(), Val,
                      DAG.getValueType(VA.getValVT()));
  if (VA.getLocVT() != VA.getValVT())
    Val = DAG.getNode(ISD::TRUNCATE, DL, VA.getValVT(), Val);
  return Val;
}

CPU6TargetLowering::CPU6TargetLowering(const TargetMachine &TM,
                                       const CPU6Subtarget &STI)
    : TargetLowering(TM, STI) {
  // GPR is i16 and GPRB is i8. Registering them makes both legal and tells
  // the legalizer to expand anything wider (so an i32 add is not one
  // instruction) and promote i1 to i8.
  addRegisterClass(MVT::i8, &CPU6::GPRBRegClass);
  addRegisterClass(MVT::i16, &CPU6::GPRRegClass);
  computeRegisterProperties(STI.getRegisterInfo());

  // A byte memory access only fills or reads the byte register; nothing
  // extends on the way in or truncates on the way out. Split an extending
  // load into a byte load plus an extend, and a truncating store into a
  // truncate plus a byte store.
  for (MVT VT : {MVT::i8, MVT::i16})
    setLoadExtAction({ISD::EXTLOAD, ISD::ZEXTLOAD, ISD::SEXTLOAD}, VT, MVT::i1,
                     Promote);
  setLoadExtAction({ISD::EXTLOAD, ISD::ZEXTLOAD, ISD::SEXTLOAD}, MVT::i16,
                   MVT::i8, Expand);
  setTruncStoreAction(MVT::i16, MVT::i8, Expand);
  // The low bit of an ALU opcode's high nibble is what makes it a word
  // operation: ADDB is 0x40 and ADD is 0x50. MUL is 0x77, so the byte slot
  // would be 0x67, and that opcode is the block-memory group (memcpy, memset,
  // and the rest of the 0x47 forms). webCenREE's multiply is the word
  // product, and EtchedPixels implements it as mul16. An i8 multiply is the
  // low byte of the i16 MUL.
  setOperationAction(ISD::MUL, MVT::i8, Promote);
  // i8 mulhu is bits [15:8] of that same product, not an i16 mulhu. Promoting
  // it would take bits [31:16], which are 0 once the bytes have been
  // zero-extended. Its pattern is the zero-extend, word MUL, and shift.
  setOperationAction(ISD::MULHU, MVT::i8, Legal);
  // i32 and i64 are illegal, so a multiply of either is split into
  // half-width pieces. The bottom of that split is an i16 umul_lohi, the
  // 16x16->32 product. MULAB is that product in A:B. A plain i16 mul is
  // MULB and only keeps the low half.
  setOperationAction(ISD::UMUL_LOHI, MVT::i16, Legal);
  // The low half of a signed product matches the unsigned one. LowerSmulLoHi
  // corrects the high half. A sign-extended widening multiply selects this
  // rather than the unsigned node.
  setOperationAction(ISD::SMUL_LOHI, MVT::i16, Custom);
  // The high half alone is the second result of the same pair. Left at the
  // default Legal, nothing would select it.
  setOperationAction(ISD::MULHU, MVT::i16, Expand);
  setOperationAction(ISD::MULHS, MVT::i16, Expand);
  // DIV is the word opcode 0x78. There is no byte divide. A byte quotient or
  // remainder is promoted to i16: signed operands are sign-extended, unsigned
  // operands are zero-extended, and the i16 result is truncated.
  setOperationAction({ISD::SDIV, ISD::UDIV, ISD::SREM, ISD::UREM}, MVT::i8,
                     Promote);
  // i16 UREM and UDIVREM stay Legal: DIV with destination A leaves the
  // remainder there and the quotient in B (REMrr, REMimm, DIVREMrr), and the
  // combiner joins a udiv and a urem of the same operands into one udivrem.
  // The other *DIVREM nodes are Expand; nothing selects them.
  setOperationAction({ISD::SDIVREM, ISD::UDIVREM}, MVT::i8, Expand);
  setOperationAction(ISD::SDIVREM, MVT::i16, Expand);
  // DIV is unsigned. Signed quotient and remainder are lowered onto it.
  setOperationAction({ISD::SDIV, ISD::SREM}, MVT::i16, Custom);
  setOperationAction(ISD::SIGN_EXTEND_INREG, MVT::i1, Expand);
  // A condition only exists in the flags, as a compare glued to the branch or
  // select that reads it. setcc and select become select_cc, brcond br_cc.
  for (MVT VT : {MVT::i8, MVT::i16}) {
    setOperationAction({ISD::BR_CC, ISD::SELECT_CC}, VT, Custom);
    setOperationAction({ISD::SETCC, ISD::SELECT}, VT, Expand);
    // SHL, SRA and SRL stay Legal. A constant count of 1..width-1 is SLR or
    // SRR (srl adds a mask), and a variable count is the one-bit loop pseudo.
    // getNode folds a count of 0 or of the width or more before either is
    // tried. srl must stay its own node: rewriting it as sra plus an AND
    // makes the combiner rebuild the srl, and legalization never finishes.
    // No count-leading-zeros or popcount opcode. Both expand to shifts and
    // adds. Soft-float counts leading zeros of a word and of a widened
    // integer, so leaving either Legal is a node nothing selects.
    setOperationAction({ISD::CTLZ, ISD::CTTZ, ISD::CTPOP}, VT, Expand);
    // No bit-reverse opcode. The expansion is shifts and ors.
    setOperationAction(ISD::BITREVERSE, VT, Expand);
    // bswap of i16 stays legal: the pattern exchanges the byte halves.
    // rotl and rotr by 8 select as that same exchange. Expanding bswap
    // would build a rotl by 8, and the combiner turns (x << 8) | (x >> 8)
    // into bswap while this node is legal.
  }
  // A variable shift of an i32, i64 or i128 is custom-lowered while the
  // value is still wide (ReplaceNodeResults), into one N-word loop. A
  // constant still takes ExpandShiftByConstant: that hook returns without a
  // result for a constant count. So the type legalizer never builds a
  // *_PARTS node. Expand (generic shifts and selects) only replaces the
  // default Legal, which has no pattern.
  setOperationAction({ISD::SHL, ISD::SRL, ISD::SRA}, MVT::i32, Custom);
  setOperationAction({ISD::SHL, ISD::SRL, ISD::SRA}, MVT::i64, Custom);
  setOperationAction({ISD::SHL, ISD::SRL, ISD::SRA}, MVT::i128, Custom);
  // A funnel shift left by a small constant is the same Link chain.
  setOperationAction(ISD::FSHL, {MVT::i32, MVT::i64}, Custom);
  // Signed multiply and divide are 0x46 at every width the encoding allows.
  // Unsigned divide is not: D is signed, so udiv and urem stay libcalls.
  setOperationAction({ISD::MUL, ISD::SDIV, ISD::SREM}, MVT::i32, Custom);
  setOperationAction({ISD::MUL, ISD::SDIV, ISD::SREM}, MVT::i64, Custom);
  setOperationAction({ISD::MUL, ISD::SDIV, ISD::SREM, ISD::ADD, ISD::SUB},
                     MVT::i128, Custom);
  // At -O2, CodeGenPrepare checks the operands of an i32 divide or remainder
  // at run time and, when both fit in 16 bits, takes one DIV instead of the
  // 0x46 bignum divide or the library call. It skips functions optimized for
  // size.
  if (TM.getOptLevel() >= CodeGenOptLevel::Default)
    addBypassSlowDiv(32, 16);
  setOperationAction({ISD::SHL_PARTS, ISD::SRL_PARTS, ISD::SRA_PARTS}, MVT::i16,
                     Expand);
  setOperationAction(ISD::BRCOND, MVT::Other, Expand);
  // Traps are HLT (CPU6InstrControl.td) instead of a call to abort, which a
  // freestanding program does not have. UBSANTRAP expands to TRAP.
  setOperationAction({ISD::TRAP, ISD::DEBUGTRAP}, MVT::Other, Legal);
  // A jump table is a list of absolute block addresses. BR_JT has no
  // pattern; Expand turns it into the entry's load, XFR (r),r,table with the
  // index doubled, and brind (JMP (r)). isSuitableForJumpTable picks the
  // switches that get one.
  setOperationAction(ISD::BR_JT, MVT::Other, Expand);
  // S is the stack pointer the prologue adjusts. Callee-saved spills go
  // through it via STK and POP.
  setStackPointerRegisterToSaveRestore(CPU6::rS);
  // A variable-sized alloca is S -= size, then an AND with the negated
  // alignment when that is above one byte; the result is the new S. Slots
  // are then addressed from X (CPU6FrameLowering::getFrameIndexReference),
  // and each call lowers S for its own arguments. stacksave and
  // stackrestore copy S.
  setOperationAction(ISD::DYNAMIC_STACKALLOC, MVT::i16, Expand);
  setOperationAction({ISD::STACKSAVE, ISD::STACKRESTORE}, MVT::Other, Expand);
  // va_list is a pointer. va_start stores the address of the first variadic
  // word; va_arg and va_copy are the ordinary load, add, and store.
  setOperationAction(ISD::VASTART, MVT::Other, Custom);
  setOperationAction(ISD::VAARG, MVT::Other, Expand);
  setOperationAction(ISD::VACOPY, MVT::Other, Expand);
  setOperationAction(ISD::VAEND, MVT::Other, Expand);
  // JSR leaves the return address in X and nothing links one frame to the
  // next. llvm.returnaddress(0) reads X (LowerRETURNADDR); deeper levels and
  // llvm.frameaddress are 0, which ends a stack walk at once.
  setOperationAction(ISD::RETURNADDR, MVT::i16, Custom);
  setOperationAction(ISD::FRAMEADDR, MVT::i16, Expand);
  // a -| b and a +| b are one SUB or ADD and a short branch on its Link,
  // which the USUBSAT and UADDSAT pseudos keep together
  // (CPU6InstrCompiler.td).
  setOperationAction({ISD::USUBSAT, ISD::UADDSAT}, {MVT::i8, MVT::i16}, Legal);

  // One load and store pair moves up to two bytes. From three bytes on, one
  // MVF or FIL (CPU6SelectionDAGInfo) is shorter and about as fast.
  MaxStoresPerMemcpy = MaxStoresPerMemcpyOptSize = 1;
  MaxStoresPerMemmove = MaxStoresPerMemmoveOptSize = 1;
  MaxStoresPerMemset = MaxStoresPerMemsetOptSize = 1;

  // No atomic instructions and no atomic libcalls. Keep the default of 0
  // explicit so a later change cannot silently grow inline atomics.
  setMaxAtomicSizeInBitsSupported(0);

  // LDA_I / LDAB_I and the pre-decrement forms. The index is tied and steps
  // by one byte or one word. Post-decrement and pre-increment are not modes.
  static const MVT IdxVT[] = {MVT::i8, MVT::i16};
  for (MVT VT : IdxVT) {
    setIndexedLoadAction(ISD::POST_INC, VT, Legal);
    setIndexedLoadAction(ISD::PRE_DEC, VT, Legal);
    setIndexedStoreAction(ISD::POST_INC, VT, Legal);
    setIndexedStoreAction(ISD::PRE_DEC, VT, Legal);
  }

  setBooleanContents(ZeroOrOneBooleanContent);
  // IR order. The list schedulers save about 2% of the corpus but grow some
  // functions, __addsf3 by 98 bytes (CLEANUP_PLAN 6.9).
  setSchedulingPreference(Sched::Source);

  // Fold i32/i64/i128 mem op trees into 0x46 bignum before they split to i16.
  // A multiply, signed divide, or remainder that is not that tree is lowered
  // the same way, through a stack slot, instead of a libcall or a schoolbook
  // expansion. An i128 add, subtract, or negate is too, because eight words
  // of carry is longer than one bignum instruction. i32 and i64 adds stay a
  // word carry chain unless the store tree above already matched. An in-place
  // add or subtract of a constant that fits in a signed byte is the literal
  // form of that instruction.
  setTargetDAGCombine(ISD::STORE);
  setTargetDAGCombine(ISD::SETCC);
  // A carry or borrow added to a word becomes a conditional INR or DCR.
  setTargetDAGCombine({ISD::ADD, ISD::SUB});
  // A bignum multiply, divide or remainder whose value no store takes is
  // lowered before type legalization; see combineBignumValue.
  setTargetDAGCombine({ISD::MUL, ISD::SDIV, ISD::SREM});
  setTargetDAGCombine({ISD::UDIV, ISD::UREM});
}

bool CPU6TargetLowering::isLegalAddressingMode(const DataLayout &DL,
                                               const AddrMode &AM, Type *Ty,
                                               unsigned AddrSpace,
                                               Instruction *I) const {
  // A scale of 1 with no base register is just the base register.
  bool HasReg = AM.HasBaseReg || AM.Scale == 1;
  if (AM.Scale > 1 || AM.Scale < 0 || (AM.HasBaseReg && AM.Scale == 1))
    return false;
  if (AM.BaseGV)
    return !HasReg && isInt<16>(AM.BaseOffs);
  if (!HasReg)
    return isInt<16>(AM.BaseOffs);
  bool Byte = Ty && Ty->isSized() && DL.getTypeStoreSize(Ty) == 1;
  return Byte ? isInt<8>(AM.BaseOffs) : isInt<16>(AM.BaseOffs);
}

// +1 for a byte and +2 for a word, the only strides LDA_I / LDA_D implement.
// SUB's constant is on the right; negating it turns `sub p, 2` into -2.
static std::optional<int64_t> addrDelta(const SDNode *Op) {
  if (Op->getOpcode() != ISD::ADD && Op->getOpcode() != ISD::SUB)
    return std::nullopt;
  const auto *C = dyn_cast<ConstantSDNode>(Op->getOperand(1));
  if (!C)
    return std::nullopt;
  int64_t D = C->getSExtValue();
  if (Op->getOpcode() == ISD::SUB)
    D = -D;
  return D;
}

static int accessStep(EVT VT) {
  if (VT == MVT::i8)
    return 1;
  if (VT == MVT::i16)
    return 2;
  return 0;
}

// Plain (non-extending, non-truncating) load or store. The address expression
// is Addr: the load/store base for a pre-decrement, the separate add for a
// post-increment.
static bool indexedAddr(SDNode *N, const SDNode *Addr, bool Pre, SDValue &Base,
                        SDValue &Offset, ISD::MemIndexedMode &AM,
                        SelectionDAG &DAG) {
  EVT VT;
  SDValue Ptr;
  if (const auto *LD = dyn_cast<LoadSDNode>(N)) {
    if (LD->isIndexed() || LD->getExtensionType() != ISD::NON_EXTLOAD)
      return false;
    VT = LD->getMemoryVT();
    Ptr = LD->getBasePtr();
  } else if (const auto *ST = dyn_cast<StoreSDNode>(N)) {
    if (ST->isIndexed() || ST->isTruncatingStore())
      return false;
    VT = ST->getMemoryVT();
    Ptr = ST->getBasePtr();
  } else {
    return false;
  }

  const int Step = accessStep(VT);
  const std::optional<int64_t> Delta = addrDelta(Addr);
  if (!Step || !Delta)
    return false;
  if (Pre ? *Delta != -Step : *Delta != Step)
    return false;

  SDValue Orig = Addr->getOperand(0);
  // Stepping a frame index would update S. The combiner rejects a frame
  // index as the memory base; this also rejects one buried under the add.
  if (isa<FrameIndexSDNode>(Orig))
    return false;
  // Post-increment updates the register that was used as the address. An
  // add of some other value is not that register.
  if (!Pre && Ptr != Orig)
    return false;

  Base = Orig;
  Offset = DAG.getSignedConstant(*Delta, SDLoc(N), MVT::i16);
  AM = Pre ? ISD::PRE_DEC : ISD::POST_INC;
  return true;
}

bool CPU6TargetLowering::getPreIndexedAddressParts(SDNode *N, SDValue &Base,
                                                   SDValue &Offset,
                                                   ISD::MemIndexedMode &AM,
                                                   SelectionDAG &DAG) const {
  const SDNode *Addr = nullptr;
  if (const auto *LD = dyn_cast<LoadSDNode>(N))
    Addr = LD->getBasePtr().getNode();
  else if (const auto *ST = dyn_cast<StoreSDNode>(N))
    Addr = ST->getBasePtr().getNode();
  else
    return false;
  return indexedAddr(N, Addr, true, Base, Offset, AM, DAG);
}

bool CPU6TargetLowering::getPostIndexedAddressParts(SDNode *N, SDNode *Op,
                                                    SDValue &Base,
                                                    SDValue &Offset,
                                                    ISD::MemIndexedMode &AM,
                                                    SelectionDAG &DAG) const {
  return indexedAddr(N, Op, false, Base, Offset, AM, DAG);
}

// The base class only resolves a brace name such as "{A}". "r" has to name
// a class or the allocator has nothing to put %0 in. A byte is a byte
// register; a wider value is one GPR per word.
std::pair<unsigned, const TargetRegisterClass *>
CPU6TargetLowering::getRegForInlineAsmConstraint(const TargetRegisterInfo *TRI,
                                                 StringRef Constraint,
                                                 MVT VT) const {
  if (Constraint.size() == 1 && Constraint[0] == 'r') {
    if (VT == MVT::i8 || VT == MVT::i1)
      return std::make_pair(0U, &CPU6::GPRBRegClass);
    return std::make_pair(0U, &CPU6::GPRRegClass);
  }
  return TargetLowering::getRegForInlineAsmConstraint(TRI, Constraint, VT);
}

// Length-1 nibble for a bignum operand. i32, i64, and i128 are the same
// instruction. A wrong result at a length this accepts is a microcode bug;
// see CPU6InstrBignum.td. Keep the fold.
static std::optional<unsigned> bignumLenMinus1(EVT VT) {
  if (VT == MVT::i32)
    return 3;
  if (VT == MVT::i64)
    return 7;
  if (VT == MVT::i128)
    return 15;
  return std::nullopt;
}

// A plain, non-extending load of exactly VT.
static LoadSDNode *getBignumLoad(SDValue V, EVT VT) {
  auto *Ld = dyn_cast<LoadSDNode>(V);
  if (!Ld || !Ld->isSimple() || Ld->isIndexed() ||
      Ld->getExtensionType() != ISD::NON_EXTLOAD || Ld->getMemoryVT() != VT)
    return nullptr;
  return Ld;
}

// Byte distance between two accesses, when they are known to share a base.
static std::optional<int64_t>
addressDelta(const MemSDNode *A, const MemSDNode *B, const SelectionDAG &DAG) {
  int64_t Off;
  if (BaseIndexOffset::match(A, DAG).equalBaseIndex(
          BaseIndexOffset::match(B, DAG), DAG, Off))
    return Off;
  return std::nullopt;
}

// The bignum instruction runs where the store (or compare) is, so every load
// folded into it must see memory as it is there. Loads that start from one
// chain have no write between them.
static bool loadsShareMemoryState(ArrayRef<LoadSDNode *> Loads) {
  return all_of(Loads, [&](LoadSDNode *Ld) {
    return Ld->getChain() == Loads[0]->getChain();
  });
}

// ... and the store's chain adds nothing to that chain but those loads.
static bool onlyLoadsJoinChain(SDValue StoreChain, SDValue Root) {
  auto IsRootOrRootLoad = [&](SDValue Op) {
    if (Op == Root)
      return true;
    auto *Ld = dyn_cast<LoadSDNode>(Op.getNode());
    return Ld && Op.getResNo() == 1 && Ld->getChain() == Root;
  };
  if (StoreChain.getOpcode() != ISD::TokenFactor)
    return IsRootOrRootLoad(StoreChain);
  return all_of(StoreChain->op_values(), IsRootOrRootLoad);
}

// How a source access sits against the destination store.
namespace {
enum class Overlap {
  Same,     // the same bytes
  Disjoint, // proven not to touch
  Unknown,  // different pointers that may or may not be the same at run time
  Partial,  // proven to overlap without being the same bytes
};
} // namespace

static Overlap classifyOverlap(const MemSDNode *Src, const StoreSDNode *Dest,
                               SelectionDAG &DAG) {
  int64_t Bytes = Dest->getMemoryVT().getStoreSize().getFixedValue();
  if (std::optional<int64_t> Delta = addressDelta(Src, Dest, DAG)) {
    if (*Delta == 0)
      return Overlap::Same;
    return (*Delta > -Bytes && *Delta < Bytes) ? Overlap::Partial
                                               : Overlap::Disjoint;
  }
  bool IsAlias;
  LocationSize Size = LocationSize::precise(Bytes);
  if (BaseIndexOffset::computeAliasing(Src, Size, Dest, Size, DAG, IsAlias))
    return IsAlias ? Overlap::Partial : Overlap::Disjoint;
  return Overlap::Unknown;
}

// Different arguments, one of them noalias. That covers an sret slot and a
// pointer argument. computeAliasing does not look at the attribute, so two
// incoming pointers stay Unknown there.
static bool argsAreDisjoint(const MemSDNode *A, const MemSDNode *B) {
  if (!A->getMemOperand() || !B->getMemOperand())
    return false;
  const Value *VA = A->getMemOperand()->getValue();
  const Value *VB = B->getMemOperand()->getValue();
  auto *AA = dyn_cast_or_null<Argument>(VA);
  auto *AB = dyn_cast_or_null<Argument>(VB);
  if (!AA || !AB || AA == AB)
    return false;
  return AA->hasNoAliasAttr() || AB->hasNoAliasAttr();
}

static bool provenDisjoint(const MemSDNode *Src, const StoreSDNode *Dest,
                           SelectionDAG &DAG) {
  return classifyOverlap(Src, Dest, DAG) == Overlap::Disjoint ||
         argsAreDisjoint(Src, Dest);
}

// Whether the instruction that replaces St can read Ld's bytes in place: only
// loads stand between Ld's chain and St, and Ld is not a partial overlap.
static bool canFoldSource(LoadSDNode *Ld, StoreSDNode *St, SelectionDAG &DAG) {
  return onlyLoadsJoinChain(St->getChain(), Ld->getChain()) &&
         classifyOverlap(Ld, St, DAG) != Overlap::Partial;
}

static SDValue bn(SelectionDAG &DAG, unsigned Opc, const SDLoc &DL,
                  SDValue Chain, SDValue Src, SDValue Dst, unsigned Len,
                  SDValue Glue = {}) {
  SDValue L = DAG.getTargetConstant(Len, DL, MVT::i8);
  if (Glue)
    return DAG.getNode(Opc, DL, MVT::Other, Chain, Src, Dst, L, Glue);
  return DAG.getNode(Opc, DL, MVT::Other, Chain, Src, Dst, L);
}

static MachinePointerInfo slotInfo(SelectionDAG &DAG, SDValue Slot) {
  return MachinePointerInfo::getFixedStack(
      DAG.getMachineFunction(),
      cast<FrameIndexSDNode>(Slot.getNode())->getIndex());
}

static SDValue joinChain(SelectionDAG &DAG, const SDLoc &DL, SDValue A,
                         SDValue B) {
  if (!A)
    return B;
  if (!B || A == B)
    return A;
  return DAG.getNode(ISD::TokenFactor, DL, MVT::Other, A, B);
}

// Where a bignum instruction reads an operand. Ptr is the address and Chain
// is what the read must follow. Load is set when Ptr is a load's own address:
// the bytes are then read wherever the instruction is scheduled, not where
// the load was, so the caller keeps later writes behind it (keepWritesAfter).
namespace {
struct OpMem {
  SDValue Ptr;
  SDValue Chain;
  LoadSDNode *Load = nullptr;
};
} // namespace

// A value written to a fresh slot so a bignum instruction can read it. The
// slot is the snapshot: a later re-read of the original address would see
// stores that happened after the load.
static OpMem spillOp(SelectionDAG &DAG, const SDLoc &DL, SDValue Chain,
                     SDValue V) {
  SDValue Slot = DAG.CreateStackTemporary(V.getValueType());
  SDValue St = DAG.getStore(Chain ? Chain : DAG.getEntryNode(), DL, V, Slot,
                            slotInfo(DAG, Slot));
  return {Slot, St, nullptr};
}

// A load of VT is read in place when InPlace allows it; anything else is
// spilled. The in-place read follows the load's input chain, the memory state
// the load saw.
static OpMem asMem(SelectionDAG &DAG, const SDLoc &DL, SDValue Chain, SDValue V,
                   EVT VT, bool InPlace) {
  if (InPlace)
    if (LoadSDNode *Ld = getBignumLoad(V, VT))
      return {Ld->getBasePtr(), Ld->getChain(), Ld};
  return spillOp(DAG, DL, Chain, V);
}

// Whether every node chained after Ld can also wait for an instruction that
// only N's operands feed. A node chained after the load that N already
// depends on (a call whose result is the other operand, say) cannot: it would
// then be ordered after itself.
static bool canKeepWritesAfter(LoadSDNode *Ld, SDNode *N) {
  SmallPtrSet<const SDNode *, 32> Visited;
  SmallVector<const SDNode *, 16> Worklist{N};
  for (SDUse &U : Ld->uses())
    if (U.getResNo() == 1 &&
        SDNode::hasPredecessorHelper(U.getUser(), Visited, Worklist,
                                     /*MaxSteps=*/1024))
      return false;
  return true;
}

// Order every node that followed Ld after Chain as well, the end of the
// instruction that reads Ld's bytes in place. A store to those bytes after the
// load would otherwise be free to run before the read. This is
// SelectionDAG::makeEquivalentMemoryOrdering, which takes only a MemSDNode.
static void keepWritesAfter(SelectionDAG &DAG, LoadSDNode *Ld, SDValue Chain) {
  SDValue Old(Ld, 1);
  if (Old.use_empty())
    return;
  SDValue TF = DAG.getNode(ISD::TokenFactor, SDLoc(Ld), MVT::Other, Old, Chain);
  DAG.ReplaceAllUsesOfValueWith(Old, TF);
  DAG.UpdateNodeOperands(TF.getNode(), Old, Chain);
}

static unsigned bnOpcode(unsigned Op) {
  switch (Op) {
  case ISD::ADD:
    return CPU6ISD::BN_ADD;
  case ISD::SUB:
    return CPU6ISD::BN_SUB;
  case ISD::MUL:
    return CPU6ISD::BN_MUL;
  case ISD::SDIV:
    return CPU6ISD::BN_DIV;
  }
  llvm_unreachable("not a bignum binary op");
}

static bool bnCommutes(unsigned Op) { return Op == ISD::ADD || Op == ISD::MUL; }

// The one-byte literal is sign-extended and applied at the low byte. CenREE:
// 0x000000FF + 1 carries to 0x100, 0 + 0xFF is -1, and 0 - 0xFF is 1. A
// constant outside -128..127 is a different value, so it stays the carry
// chain. The returned byte is the encoding of that signed value.
static std::optional<unsigned> signedByte(int64_t S) {
  if (S < -128 || S > 127)
    return std::nullopt;
  return static_cast<unsigned>(static_cast<uint8_t>(S));
}

static std::optional<unsigned> literalByte(SDValue V) {
  auto *C = dyn_cast<ConstantSDNode>(V);
  if (!C)
    return std::nullopt;
  return signedByte(C->getSExtValue());
}

// Op with the literal Byte on the Len+1 bytes at Dst.
static SDValue bnLit(SelectionDAG &DAG, unsigned Opc, const SDLoc &DL,
                     SDValue Chain, unsigned Byte, SDValue Dst, unsigned Len) {
  return DAG.getNode(Opc, DL, MVT::Other, Chain,
                     DAG.getTargetConstant(Byte, DL, MVT::i8), Dst,
                     DAG.getTargetConstant(Len, DL, MVT::i8));
}

// An i32 or i64 multiply or signed divide by a constant in -128..127 (either
// side of a multiply) is M or D with the literal on the other operand.
namespace {
struct LitOperand {
  SDValue X;
  unsigned Byte;
  unsigned Opc;
};
} // namespace
static std::optional<LitOperand> mulDivLiteral(unsigned Op, SDValue LHS,
                                               SDValue RHS, EVT VT) {
  if ((Op != ISD::MUL && Op != ISD::SDIV) || VT == MVT::i128)
    return std::nullopt;
  unsigned Opc = Op == ISD::MUL ? CPU6ISD::BN_MUL_LIT : CPU6ISD::BN_DIV_LIT;
  if (std::optional<unsigned> B = literalByte(RHS))
    return LitOperand{LHS, *B, Opc};
  if (Op == ISD::MUL)
    if (std::optional<unsigned> B = literalByte(LHS))
      return LitOperand{RHS, *B, Opc};
  return std::nullopt;
}

// store (mul/sdiv X, C), Dest: X goes to Dest, then the literal op runs
// there. X already at Dest is used in place, another load of X is copied with
// ZAD, and any other value is stored.
static SDValue foldMulDivLiteral(StoreSDNode *St, SelectionDAG &DAG,
                                 const LitOperand &Lit, unsigned Len) {
  EVT VT = St->getMemoryVT();
  SDLoc DL(St);
  SDValue Dest = St->getBasePtr();
  SDValue Chain = St->getChain();
  if (LoadSDNode *Ld = getBignumLoad(Lit.X, VT)) {
    if (!canFoldSource(Ld, St, DAG))
      return SDValue();
    if (addressDelta(Ld, St, DAG) != 0)
      Chain = bn(DAG, CPU6ISD::BN_MOV, DL, Chain, Ld->getBasePtr(), Dest, Len);
  } else {
    Chain = DAG.getStore(Chain, DL, Lit.X, Dest, St->getMemOperand());
  }
  return bnLit(DAG, Lit.Opc, DL, Chain, Lit.Byte, Dest, Len);
}

// store (add/sub (load P), C), P with C in -128..127. Add commutes. Subtract
// does not: C - P is not one in-place instruction. i32 and i64 only; the
// caller has already rejected i128 and the multiply/divide slot path.
static SDValue foldLiteralBignum(StoreSDNode *St, SelectionDAG &DAG,
                                 unsigned Op, SDValue LHS, SDValue RHS,
                                 unsigned Len) {
  if (Op != ISD::ADD && Op != ISD::SUB)
    return SDValue();
  EVT VT = St->getMemoryVT();
  LoadSDNode *Ld = nullptr;
  std::optional<unsigned> Byte;
  if (Op == ISD::ADD) {
    if (LoadSDNode *L = getBignumLoad(LHS, VT)) {
      Ld = L;
      Byte = literalByte(RHS);
    }
    if (!Byte) {
      if (LoadSDNode *L = getBignumLoad(RHS, VT)) {
        Ld = L;
        Byte = literalByte(LHS);
      }
    }
  } else {
    Ld = getBignumLoad(LHS, VT);
    Byte = literalByte(RHS);
  }
  if (!Ld || !Byte || addressDelta(Ld, St, DAG) != 0 ||
      !canFoldSource(Ld, St, DAG))
    return SDValue();
  unsigned Opc = Op == ISD::ADD ? CPU6ISD::BN_ADD_LIT : CPU6ISD::BN_SUB_LIT;
  return bnLit(DAG, Opc, SDLoc(St), St->getChain(), *Byte, St->getBasePtr(),
               Len);
}

// Dest := Dest op Right, after an optional copy of Left into Dest.
static SDValue emitBinary(SelectionDAG &DAG, const SDLoc &DL, unsigned Opc,
                          SDValue Chain, SDValue Left, SDValue Right,
                          SDValue Dest, unsigned Len, bool CopyLeft) {
  if (CopyLeft)
    Chain = bn(DAG, CPU6ISD::BN_MOV, DL, Chain, Left, Dest, Len);
  return bn(DAG, Opc, DL, Chain, Right, Dest, Len);
}

// Quotient in a fresh slot, remainder at Rem. The remainder must not share
// the quotient's bytes: the quotient's sign fix would land on it.
static SDValue emitRem(SelectionDAG &DAG, const SDLoc &DL, EVT VT,
                       SDValue Chain, SDValue Num, SDValue Den, SDValue Rem,
                       unsigned Len) {
  SDValue Quot = DAG.CreateStackTemporary(VT);
  Chain = bn(DAG, CPU6ISD::BN_MOV, DL, Chain, Num, Quot, Len);
  SDValue ToA = DAG.getCopyToReg(Chain, DL, CPU6::rA, Rem, SDValue());
  return bn(DAG, CPU6ISD::BN_DRM, DL, ToA, Den, Quot, Len, ToA.getValue(1));
}

static SDValue loadResult(SelectionDAG &DAG, const SDLoc &DL, EVT VT,
                          SDValue Chain, SDValue Ptr) {
  MachinePointerInfo Info = isa<FrameIndexSDNode>(Ptr.getNode())
                                ? slotInfo(DAG, Ptr)
                                : MachinePointerInfo();
  return DAG.getLoad(VT, DL, Chain, Ptr, Info);
}

// Copy Left into a private slot, operate with Right, then copy the slot to
// Dest. Used when Dest might overlap a source the instruction still reads.
static SDValue emitViaSlot(SelectionDAG &DAG, const SDLoc &DL, unsigned Opc,
                           EVT VT, SDValue Chain, SDValue Left, SDValue Right,
                           SDValue Dest, unsigned Len) {
  SDValue Slot = DAG.CreateStackTemporary(VT);
  Chain = emitBinary(DAG, DL, Opc, Chain, Left, Right, Slot, Len,
                     /*CopyLeft=*/true);
  return bn(DAG, CPU6ISD::BN_MOV, DL, Chain, Slot, Dest, Len);
}

// A multiply, signed divide, or remainder at i32, i64, or i128, or an i128
// add, subtract, or negate, that was not folded into a store. The result is
// a load of the slot the instruction wrote.
//
// InPlace reads an operand that is a load at the load's own address. That is
// only correct while a store after the load can be ordered after the read,
// which needs the load's chain users: the combine before type legalization
// has them. ReplaceNodeResults runs after the type legalizer split the load
// and moved its chain users to the halves, so it snapshots every operand.
static SDValue lowerBignumValue(SDNode *N, SelectionDAG &DAG, bool InPlace) {
  EVT VT = N->getValueType(0);
  auto Len = bignumLenMinus1(VT);
  if (!Len)
    return SDValue();
  unsigned Opc = N->getOpcode();
  bool MulDivRem = Opc == ISD::MUL || Opc == ISD::SDIV || Opc == ISD::SREM;
  bool AddSub = Opc == ISD::ADD || Opc == ISD::SUB;
  if (!MulDivRem && !(AddSub && VT == MVT::i128))
    return SDValue();

  SDLoc DL(N);
  SDValue LHS = N->getOperand(0);
  SDValue RHS = N->getOperand(1);
  bool Neg = Opc == ISD::SUB && isNullConstant(LHS);
  if (InPlace) {
    LoadSDNode *L0 = Neg ? nullptr : getBignumLoad(LHS, VT);
    LoadSDNode *L1 = getBignumLoad(RHS, VT);
    // With no load to read in place, ReplaceNodeResults is the same code.
    if (!L0 && !L1)
      return SDValue();
    if (L0 && L1 && L0->getChain() != L1->getChain())
      return SDValue();
    // The other operand goes to a slot through a plain store. If it is
    // bignum arithmetic, combineBignumStore could make that store an in-place
    // read that nothing orders. Wait until it is lowered itself.
    for (SDValue V : {LHS, RHS}) {
      unsigned VOpc = V.getOpcode();
      if (!getBignumLoad(V, VT) &&
          (VOpc == ISD::ADD || VOpc == ISD::SUB || VOpc == ISD::MUL ||
           VOpc == ISD::SDIV || VOpc == ISD::SREM))
        return SDValue();
    }
    for (LoadSDNode *Ld : {L0, L1})
      if (Ld && !canKeepWritesAfter(Ld, N))
        return SDValue();
  }

  // The result slot is made after the operand slots, so the frame layout
  // matches the lowering before the in-place path existed.
  SDValue Chain, Slot;
  LoadSDNode *Read[2] = {};
  if (Neg) {
    OpMem Src = asMem(DAG, DL, SDValue(), RHS, VT, InPlace);
    Read[0] = Src.Load;
    Slot = DAG.CreateStackTemporary(VT);
    Chain = bn(DAG, CPU6ISD::BN_NEG, DL, Src.Chain, Src.Ptr, Slot, *Len);
  } else if (std::optional<LitOperand> Lit = mulDivLiteral(Opc, LHS, RHS, VT)) {
    // A load read in place is copied to the slot; any other value is
    // stored there, and that store's slot is the one the op works in.
    OpMem X = asMem(DAG, DL, SDValue(), Lit->X, VT, InPlace);
    Read[0] = X.Load;
    Chain = X.Chain;
    Slot = X.Ptr;
    if (X.Load) {
      Slot = DAG.CreateStackTemporary(VT);
      Chain = bn(DAG, CPU6ISD::BN_MOV, DL, Chain, X.Ptr, Slot, *Len);
    }
    Chain = bnLit(DAG, Lit->Opc, DL, Chain, Lit->Byte, Slot, *Len);
  } else {
    OpMem L = asMem(DAG, DL, SDValue(), LHS, VT, InPlace);
    OpMem R = asMem(DAG, DL, SDValue(), RHS, VT, InPlace);
    Read[0] = L.Load;
    Read[1] = R.Load != L.Load ? R.Load : nullptr;
    Chain = joinChain(DAG, DL, L.Chain, R.Chain);
    Slot = DAG.CreateStackTemporary(VT);
    if (Opc == ISD::SREM)
      Chain = emitRem(DAG, DL, VT, Chain, L.Ptr, R.Ptr, Slot, *Len);
    else
      Chain = emitBinary(DAG, DL, bnOpcode(Opc), Chain, L.Ptr, R.Ptr, Slot,
                         *Len, /*CopyLeft=*/true);
  }
  for (LoadSDNode *Ld : Read)
    if (Ld)
      keepWritesAfter(DAG, Ld, Chain);
  return loadResult(DAG, DL, VT, Chain, Slot);
}

// A bignum value that no store takes. combineBignumStore owns a stored one,
// since it can work in the destination. Lowered here, before type
// legalization, so an operand load can still be read in place.
static SDValue combineBignumValue(SDNode *N, SelectionDAG &DAG) {
  for (SDNode *U : N->users())
    if (auto *St = dyn_cast<StoreSDNode>(U);
        St && St->getValue().getNode() == N)
      return SDValue();
  return lowerBignumValue(N, DAG, /*InPlace=*/true);
}

// store (load Src), Dest                           -> ZAD
// store (sub 0, (load Src)), Dest                   -> ZSU
// store (add/sub/mul/sdiv (load Dest), (load Src)), Dest -> BNA/BNS/M/D
// store (srem (load Num), (load Den)), Dest         -> DRM
// Each is Dest := Dest op Src, so Src - Dest and Src / Dest are not one
// in-place instruction. A destination that is neither operand is a copy of
// the left operand, then the op, when that destination is disjoint from both
// loads. Otherwise the op runs in a private slot and the slot is copied to
// the destination, so a source is not overwritten before it is read.
// The instruction works a byte at a time, which equals load-then-store when
// Src and Dest are the same bytes or disjoint. Both were run on the machine at
// 4 and 8 bytes, with negative values, for ZAD, BNA, BNS, ZSU, M and D, so
// those fold whether the addresses are equal, apart, or not known to differ.
// A partial overlap never folds.
// A multiply, signed divide, or remainder whose operands are not loads, and
// an i128 add or subtract in the same shape, still uses the slot: the
// alternative is a libcall or a long carry chain. An i32 or i64 add of two
// registers stays the word carry chain. An in-place add or subtract of a
// constant in -128..127 is the literal form: the byte is sign-extended.
SDValue CPU6TargetLowering::combineBignumStore(StoreSDNode *St,
                                               SelectionDAG &DAG) const {
  EVT VT = St->getMemoryVT();
  auto Len = bignumLenMinus1(VT);
  if (!Len || !St->isSimple() || St->isIndexed() || St->isTruncatingStore())
    return SDValue();

  SDLoc DL(St);
  SDValue Val = St->getValue();
  SDValue Dest = St->getBasePtr();
  if (Val.getOpcode() == ISD::SREM)
    return combineBignumRem(St, DAG);

  if (LoadSDNode *Ld = getBignumLoad(Val, VT)) {
    if (!canFoldSource(Ld, St, DAG))
      return SDValue();
    return bn(DAG, CPU6ISD::BN_MOV, DL, St->getChain(), Ld->getBasePtr(), Dest,
              *Len);
  }

  // Under optsize an i32 or i64 constant in -128..127 is ZAD with the
  // literal: 6 bytes against two to four word stores, at about twice the
  // microcycles.
  if (DAG.shouldOptForSize() && VT != MVT::i128)
    if (std::optional<unsigned> Byte = literalByte(Val))
      return bnLit(DAG, CPU6ISD::BN_MOV_LIT, DL, St->getChain(), *Byte, Dest,
                   *Len);

  if (Val.getOpcode() == ISD::SUB && isNullConstant(Val.getOperand(0))) {
    SDValue SrcV = Val.getOperand(1);
    if (LoadSDNode *Ld = getBignumLoad(SrcV, VT)) {
      if (!canFoldSource(Ld, St, DAG))
        return SDValue();
      return bn(DAG, CPU6ISD::BN_NEG, DL, St->getChain(), Ld->getBasePtr(),
                Dest, *Len);
    }
    if (VT != MVT::i128)
      return SDValue();
    OpMem Src = spillOp(DAG, DL, St->getChain(), SrcV);
    return bn(DAG, CPU6ISD::BN_NEG, DL, Src.Chain, Src.Ptr, Dest, *Len);
  }

  unsigned Op = Val.getOpcode();
  if (Op != ISD::ADD && Op != ISD::SUB && Op != ISD::MUL && Op != ISD::SDIV)
    return SDValue();
  bool WideArith = Op == ISD::MUL || Op == ISD::SDIV || VT == MVT::i128;
  SDValue LHS = Val.getOperand(0);
  SDValue RHS = Val.getOperand(1);
  LoadSDNode *L0 = getBignumLoad(LHS, VT);
  LoadSDNode *L1 = getBignumLoad(RHS, VT);
  if (L0 && L1) {
    if (!loadsShareMemoryState({L0, L1}))
      return SDValue();
    unsigned Opc = bnOpcode(Op);
    LoadSDNode *Src = nullptr;
    if (addressDelta(L0, St, DAG) == 0)
      Src = L1;
    else if (bnCommutes(Op) && addressDelta(L1, St, DAG) == 0)
      Src = L0;
    if (Src) {
      if (!canFoldSource(Src, St, DAG))
        return SDValue();
      return bn(DAG, Opc, DL, St->getChain(), Src->getBasePtr(), Dest, *Len);
    }
    if (!canFoldSource(L0, St, DAG) || !canFoldSource(L1, St, DAG))
      return SDValue();
    if (provenDisjoint(L0, St, DAG) && provenDisjoint(L1, St, DAG))
      return emitBinary(DAG, DL, Opc, St->getChain(), L0->getBasePtr(),
                        L1->getBasePtr(), Dest, *Len, /*CopyLeft=*/true);
    // Unknown, or Dest is the right operand of a subtract. BNS cannot swap
    // its operands, and a copy into Dest would overwrite a source.
    return emitViaSlot(DAG, DL, Opc, VT, St->getChain(), L0->getBasePtr(),
                       L1->getBasePtr(), Dest, *Len);
  }
  if (std::optional<LitOperand> Lit = mulDivLiteral(Op, LHS, RHS, VT))
    if (SDValue V = foldMulDivLiteral(St, DAG, *Lit, *Len))
      return V;
  if (!WideArith) {
    // i32/i64 only. A constant the literal cannot encode stays the carry chain.
    if (SDValue Lit = foldLiteralBignum(St, DAG, Op, LHS, RHS, *Len))
      return Lit;
    return SDValue();
  }
  OpMem L = spillOp(DAG, DL, St->getChain(), LHS);
  OpMem R = spillOp(DAG, DL, St->getChain(), RHS);
  return emitViaSlot(DAG, DL, bnOpcode(Op), VT,
                     joinChain(DAG, DL, L.Chain, R.Chain), L.Ptr, R.Ptr, Dest,
                     *Len);
}

// store (srem (load Num), (load Den)), Dest. DRM puts the quotient in its
// destination operand and writes the remainder, after it, through the address
// in A. So A holds Dest, and the quotient goes to a stack temporary after the
// dividend is copied there.
//
// The remainder must not land on the quotient. On the machine, -22 % 7 with
// the remainder written over the quotient's bytes gave +1, not -1 (and
// 22 % -7 gave -1): the quotient's sign fix also hits the remainder. So the
// quotient is never at Dest. The remainder over the divisor gave the right
// answer for every sign combination run, at 4 and 8 bytes, so Dest may be Den.
SDValue CPU6TargetLowering::combineBignumRem(StoreSDNode *St,
                                             SelectionDAG &DAG) const {
  EVT VT = St->getMemoryVT();
  auto Len = bignumLenMinus1(VT);
  if (!Len)
    return SDValue();
  SDValue Val = St->getValue();
  SDLoc DL(St);
  LoadSDNode *Num = getBignumLoad(Val.getOperand(0), VT);
  LoadSDNode *Den = getBignumLoad(Val.getOperand(1), VT);
  if (Num && Den && loadsShareMemoryState({Num, Den}) &&
      onlyLoadsJoinChain(St->getChain(), Num->getChain())) {
    if (classifyOverlap(Den, St, DAG) == Overlap::Partial)
      return SDValue();
    return emitRem(DAG, DL, VT, St->getChain(), Num->getBasePtr(),
                   Den->getBasePtr(), St->getBasePtr(), *Len);
  }
  // Operands that are not a pair of loads. Snapshot them, divide in a slot,
  // and copy the remainder out. The slot does not overlap the divisor.
  OpMem N = spillOp(DAG, DL, St->getChain(), Val.getOperand(0));
  OpMem D = spillOp(DAG, DL, St->getChain(), Val.getOperand(1));
  SDValue Chain = joinChain(DAG, DL, N.Chain, D.Chain);
  SDValue Slot = DAG.CreateStackTemporary(VT);
  Chain = emitRem(DAG, DL, VT, Chain, N.Ptr, D.Ptr, Slot, *Len);
  return bn(DAG, CPU6ISD::BN_MOV, DL, Chain, Slot, St->getBasePtr(), *Len);
}

// The branch taken exactly when LHS CC RHS holds, after a compare that left
// the flags of LHS - RHS: Value for == and !=, and Link (no borrow) for >=
// and < unsigned. 0 for any other condition. <= and > are those with the
// operands swapped (ISD::getSetCCSwappedOperands).
static unsigned unsignedBranchFor(ISD::CondCode CC) {
  switch (CC) {
  case ISD::SETEQ:
    return CPU6::BZ;
  case ISD::SETNE:
    return CPU6::BNZ;
  case ISD::SETUGE:
    return CPU6::BL;
  case ISD::SETULT:
    return CPU6::BNL;
  default:
    return 0;
  }
}

SDValue CPU6::flagsToBool(SelectionDAG &DAG, const SDLoc &DL, unsigned Br,
                          SDValue Glue, EVT VT, bool Inverted) {
  SDValue One = DAG.getConstant(1, DL, MVT::i16);
  SDValue Zero = DAG.getConstant(0, DL, MVT::i16);
  if (Inverted)
    std::swap(One, Zero);
  SDValue Sel = DAG.getNode(CPU6ISD::SELECT_CC, DL, MVT::i16, One, Zero,
                            DAG.getTargetConstant(Br, DL, MVT::i16), Glue);
  return VT == MVT::i16 ? Sel : DAG.getNode(ISD::TRUNCATE, DL, VT, Sel);
}

// setcc (load A), (load B) -> BNC, then a branch on the flags it sets.
// BNC src,dest sets the flags of Dest - Src, and Link set means no borrow. So
// Dest is the left operand of >= and <, and the right operand of > and <=,
// which are the same tests with the operands swapped. == and != read V.
// A literal can only be the source, so uge/ult fold when the constant is on
// the right and in 0..127 (the non-negative signed bytes). Equality also
// accepts -128..-1, which the sign-extended byte really is. Signed relational
// compares stay as they are. InstCombine turns uge X, C into ugt X, C-1, so
// ugt of a non-negative C folds when C+1 still fits in that byte. ule arrives
// as ult of C+1 and folds the same way. Past 127 there is no such byte.
static SDValue foldLiteralCompare(SDNode *N, SelectionDAG &DAG, unsigned Len) {
  if (Len != 3 && Len != 7)
    return SDValue();
  EVT VT = N->getOperand(0).getValueType();
  ISD::CondCode CC = cast<CondCodeSDNode>(N->getOperand(2))->get();
  SDValue LV = N->getOperand(0);
  SDValue CV = N->getOperand(1);
  // ugt X, C is uge X, C+1. The +1 is the literal, and only when it is still
  // a non-negative signed byte. ugt X, 127 would need 128, which is -128.
  bool Ugt = false;
  switch (CC) {
  case ISD::SETEQ:
  case ISD::SETNE:
    if (!getBignumLoad(LV, VT))
      std::swap(LV, CV);
    break;
  case ISD::SETUGE:
  case ISD::SETULT:
    break;
  case ISD::SETUGT:
    Ugt = true;
    break;
  default:
    return SDValue();
  }
  LoadSDNode *Ld = getBignumLoad(LV, VT);
  auto *Const = dyn_cast<ConstantSDNode>(CV);
  if (!Ld || !Const)
    return SDValue();
  int64_t S = Const->getSExtValue();
  if (Ugt) {
    if (S < 0 || S > 126)
      return SDValue();
    ++S;
    CC = ISD::SETUGE;
  }
  std::optional<unsigned> Byte = signedByte(S);
  // A negative byte is not the unsigned constant of the same bits.
  if (!Byte || (S < 0 && CC != ISD::SETEQ && CC != ISD::SETNE))
    return SDValue();

  SDLoc DL(N);
  SDValue Cmp =
      DAG.getNode(CPU6ISD::BN_CMP_LIT, DL, DAG.getVTList(MVT::Other, MVT::Glue),
                  Ld->getChain(), DAG.getTargetConstant(*Byte, DL, MVT::i8),
                  Ld->getBasePtr(), DAG.getTargetConstant(Len, DL, MVT::i8));
  DAG.ReplaceAllUsesOfValueWith(SDValue(Ld, 1), Cmp.getValue(0));
  return CPU6::flagsToBool(DAG, DL, unsignedBranchFor(CC), Cmp.getValue(1),
                           N->getValueType(0));
}

SDValue CPU6TargetLowering::combineBignumSetCC(SDNode *N,
                                               SelectionDAG &DAG) const {
  EVT VT = N->getOperand(0).getValueType();
  auto Len = bignumLenMinus1(VT);
  if (!Len)
    return SDValue();
  LoadSDNode *LHS = getBignumLoad(N->getOperand(0), VT);
  LoadSDNode *RHS = getBignumLoad(N->getOperand(1), VT);
  if (!(LHS && RHS && loadsShareMemoryState({LHS, RHS})))
    return foldLiteralCompare(N, DAG, *Len);

  LoadSDNode *Dest = LHS, *Src = RHS;
  ISD::CondCode CC = cast<CondCodeSDNode>(N->getOperand(2))->get();
  if (CC == ISD::SETULE || CC == ISD::SETUGT) {
    std::swap(Dest, Src);
    CC = ISD::getSetCCSwappedOperands(CC);
  }
  unsigned Br = unsignedBranchFor(CC);
  if (!Br)
    return SDValue();

  SDLoc DL(N);
  SDValue Cmp =
      DAG.getNode(CPU6ISD::BN_CMP, DL, DAG.getVTList(MVT::Other, MVT::Glue),
                  LHS->getChain(), Src->getBasePtr(), Dest->getBasePtr(),
                  DAG.getTargetConstant(*Len, DL, MVT::i8));
  // Writes after the loads must not move above the compare, so they chain
  // after it now that it stands in for the loads.
  DAG.ReplaceAllUsesOfValueWith(SDValue(LHS, 1), Cmp.getValue(0));
  if (RHS != LHS)
    DAG.ReplaceAllUsesOfValueWith(SDValue(RHS, 1), Cmp.getValue(0));
  return CPU6::flagsToBool(DAG, DL, Br, Cmp.getValue(1), N->getValueType(0));
}

// add x, (select_cc 1, 0, B) -> x + 1 unless the opposite branch is taken
// sub x, (select_cc 1, 0, B) -> x - 1 unless the opposite branch is taken
// This is the shape the carry or borrow of a multi-word add or subtract takes
// (setcc ult, then zext, then add). Made as a select, the 0 and 1 are two
// registers that stay live across the compare, and the DAG shares them between
// every carry in a block, so they last the whole function. Here the compare is
// followed by one branch around one INR or DCR (see EmitStepCC), with no
// constants. The select (0, 1) steps when B is not taken.
SDValue CPU6TargetLowering::combineCarryStep(SDNode *N,
                                             SelectionDAG &DAG) const {
  if (N->getValueType(0) != MVT::i16)
    return SDValue();
  bool IsSub = N->getOpcode() == ISD::SUB;
  auto IsOneZeroSelect = [](SDValue V) {
    return V.getOpcode() == CPU6ISD::SELECT_CC && V.hasOneUse() &&
           isa<ConstantSDNode>(V.getOperand(0)) &&
           isa<ConstantSDNode>(V.getOperand(1));
  };
  SDValue Sel = N->getOperand(1);
  SDValue X = N->getOperand(0);
  if (!IsOneZeroSelect(Sel)) {
    // Only an add takes its operands either way round.
    if (IsSub || !IsOneZeroSelect(X))
      return SDValue();
    std::swap(Sel, X);
  }
  uint64_t T = Sel.getConstantOperandVal(0);
  uint64_t F = Sel.getConstantOperandVal(1);
  if (!((T == 1 && F == 0) || (T == 0 && F == 1)))
    return SDValue();
  // X is computed before the compare, which the step is glued to.
  if (Sel.getNode()->isPredecessorOf(X.getNode()))
    return SDValue();

  unsigned Branch = Sel.getConstantOperandVal(2);
  unsigned Skip = T == 1 ? CPU6InstrInfo::getOppositeBranch(Branch) : Branch;
  if (!Skip)
    return SDValue();
  SDLoc DL(N);
  return DAG.getNode(CPU6ISD::STEP_CC, DL, MVT::i16, X,
                     DAG.getSignedTargetConstant(IsSub ? -1 : 1, DL, MVT::i16),
                     DAG.getTargetConstant(Skip, DL, MVT::i16),
                     Sel.getOperand(3));
}

// CPF's equality result is select_cc 0, 1, BZ: 0 when the buffers match.
// icmp eq of that with 0 is 1 when they match, which is the same compare
// with the constants swapped, so the test does not become a second compare.
// That new select takes the compare's glue, which only one node may use: when
// the result has another user (an icmp ne of it as well), the eq test stays
// a compare of the select. icmp ne is the select itself, so it always folds.
static SDValue combineMemcmpTest(SDNode *N, SelectionDAG &DAG) {
  SDValue X = N->getOperand(0);
  if (X.getOpcode() != CPU6ISD::SELECT_CC || !isNullConstant(N->getOperand(1)))
    return SDValue();
  auto *True = dyn_cast<ConstantSDNode>(X.getOperand(0));
  auto *False = dyn_cast<ConstantSDNode>(X.getOperand(1));
  auto *Br = dyn_cast<ConstantSDNode>(X.getOperand(2));
  if (!True || !False || !Br || !True->isZero() || False->getZExtValue() != 1 ||
      Br->getZExtValue() != CPU6::BZ)
    return SDValue();
  ISD::CondCode CC = cast<CondCodeSDNode>(N->getOperand(2))->get();
  SDLoc DL(N);
  EVT ResVT = N->getValueType(0);
  if (CC == ISD::SETEQ) {
    if (!X.hasOneUse())
      return SDValue();
    return CPU6::flagsToBool(DAG, DL, CPU6::BZ, X.getOperand(3), ResVT);
  }
  if (CC != ISD::SETNE)
    return SDValue();
  return ResVT == MVT::i16 ? X : DAG.getNode(ISD::TRUNCATE, DL, ResVT, X);
}

// An i16 udiv and urem of the same operands become one udivrem, the two
// halves of a single DIV (DIVREMrr). The generic combiner only does this
// when neither node is legal on its own.
static SDValue combineDivRem(SDNode *N, TargetLowering::DAGCombinerInfo &DCI) {
  if (N->getValueType(0) != MVT::i16)
    return SDValue();
  bool IsDiv = N->getOpcode() == ISD::UDIV;
  unsigned Other = IsDiv ? ISD::UREM : ISD::UDIV;
  SDValue X = N->getOperand(0), Y = N->getOperand(1);
  for (SDNode *U : X->users()) {
    if (U == N || U->getOpcode() != Other || U->getOperand(0) != X ||
        U->getOperand(1) != Y)
      continue;
    SDValue DR = DCI.DAG.getNode(ISD::UDIVREM, SDLoc(N),
                                 DCI.DAG.getVTList(MVT::i16, MVT::i16), X, Y);
    DCI.CombineTo(U, DR.getValue(IsDiv ? 1 : 0));
    return DR.getValue(IsDiv ? 0 : 1);
  }
  return SDValue();
}

// An i16 multiply by a constant that is 2^N + 1 or 2^N - 1 after its
// trailing zeros: one or two shifts and an ADD or SUB (and a negate for a
// negative constant). The literal MUL is a microcode loop; each one replaced
// is about 87 microcycles fewer (CenREE speed-mulc.c). The shifts can be a
// byte larger than MUL and its copy, so a function optimized for size keeps
// the MUL, and so does -O0.
static SDValue combineMulByConstant(SDNode *N, SelectionDAG &DAG) {
  EVT VT = N->getValueType(0);
  auto *C = dyn_cast<ConstantSDNode>(N->getOperand(1));
  if (VT != MVT::i16 || !C || C->isOpaque() || DAG.shouldOptForSize() ||
      DAG.getTarget().getOptLevel() == CodeGenOptLevel::None)
    return SDValue();
  APInt MulC = C->getAPIntValue().abs();
  if (MulC.ule(2) || MulC.isPowerOf2())
    return SDValue();
  unsigned TZeros = MulC.countr_zero();
  MulC.lshrInPlace(TZeros);
  unsigned Op;
  unsigned ShAmt;
  if ((MulC - 1).isPowerOf2()) {
    Op = ISD::ADD;
    ShAmt = (MulC - 1).logBase2();
  } else if ((MulC + 1).isPowerOf2()) {
    Op = ISD::SUB;
    ShAmt = (MulC + 1).logBase2();
  } else {
    return SDValue();
  }
  SDLoc DL(N);
  SDValue X = N->getOperand(0);
  SDValue Shl =
      DAG.getNode(ISD::SHL, DL, VT, X, DAG.getConstant(ShAmt + TZeros, DL, VT));
  SDValue Low =
      TZeros ? DAG.getNode(ISD::SHL, DL, VT, X, DAG.getConstant(TZeros, DL, VT))
             : X;
  SDValue R = DAG.getNode(Op, DL, VT, Shl, Low);
  if (C->getAPIntValue().isNegative())
    R = DAG.getNegative(R, DL, VT);
  return R;
}

SDValue CPU6TargetLowering::PerformDAGCombine(SDNode *N,
                                              DAGCombinerInfo &DCI) const {
  SelectionDAG &DAG = DCI.DAG;
  switch (N->getOpcode()) {
  case ISD::STORE:
    return combineBignumStore(cast<StoreSDNode>(N), DAG);
  case ISD::SETCC:
    if (SDValue R = combineBignumSetCC(N, DAG))
      return R;
    return combineMemcmpTest(N, DAG);
  case ISD::MUL:
    if (SDValue V = combineMulByConstant(N, DAG))
      return V;
    [[fallthrough]];
  case ISD::SDIV:
  case ISD::SREM:
    if (DCI.isBeforeLegalize())
      return combineBignumValue(N, DAG);
    break;
  case ISD::UDIV:
  case ISD::UREM:
    return combineDivRem(N, DCI);
  case ISD::ADD:
  case ISD::SUB:
    if (DCI.isBeforeLegalize())
      if (SDValue V = combineBignumValue(N, DAG))
        return V;
    return combineCarryStep(N, DAG);
  default:
    break;
  }
  return SDValue();
}

SDValue CPU6TargetLowering::LowerFormalArguments(
    SDValue Chain, CallingConv::ID CallConv, bool IsVarArg,
    const SmallVectorImpl<ISD::InputArg> &Ins, const SDLoc &DL,
    SelectionDAG &DAG, SmallVectorImpl<SDValue> &InVals) const {
  // A function with no arguments still has to hand the entry chain back.
  // `ret void` and `ret i16 42` both land here with Ins empty. A variadic
  // function with no named arguments still spills A, B, Y, and Z.
  if (Ins.empty() && !IsVarArg)
    return Chain;

  // assign each incoming value and push one SDValue per argument
  // into InVals, in order.
  MachineFunction &MF = DAG.getMachineFunction();
  MachineFrameInfo &MFI = MF.getFrameInfo();
  SmallVector<CCValAssign, 8> ArgLocs;
  CCState CCInfo(CallConv, IsVarArg, MF, ArgLocs, *DAG.getContext());
  // The caller reserved the same 8 bytes. Named stack arguments, and the
  // first variadic stack word, therefore start at offset 8.
  if (IsVarArg)
    reserveVarArgHomes(CCInfo);
  CCInfo.AnalyzeFormalArguments(Ins, CC_CPU6);

  SmallVector<SDValue, 4> LoadChains;
  for (unsigned I = 0, E = ArgLocs.size(); I != E; ++I) {
    CCValAssign &VA = ArgLocs[I];
    SDValue Arg;
    if (VA.isRegLoc()) {
      // addLiveIn records the register as live into the entry block. Without
      // it the register looks undefined, and the prologue's STK would treat an
      // argument in Y or Z as dead.
      Register VReg = MF.addLiveIn(VA.getLocReg(), &CPU6::GPRRegClass);
      Arg = DAG.getCopyFromReg(Chain, DL, VReg, VA.getLocVT());
    } else {
      assert(VA.isMemLoc() &&
             "argument is neither a register nor a stack slot");
      if (Ins[I].Flags.isByVal())
        reportFatalUsageError("CPU6 byval arguments are not supported");
      // webCenREE f_jsr does stackw(X) before setting X to the return PC, so
      // incoming S points at that saved word. The caller's stack offset is
      // CPU6IncomingArgBias bytes above it.
      int FI = MFI.CreateFixedObject(VA.getLocVT().getStoreSize(),
                                     VA.getLocMemOffset() + CPU6IncomingArgBias,
                                     /*IsImmutable=*/true);
      SDValue FIN = DAG.getFrameIndex(FI, MVT::i16);
      SDValue Load = DAG.getLoad(VA.getLocVT(), DL, Chain, FIN,
                                 MachinePointerInfo::getFixedStack(MF, FI));
      Arg = Load;
      LoadChains.push_back(Load.getValue(1));
    }
    // A promoted byte arrives as a word. Record what the caller promised
    // about the upper half, then take the low byte.
    InVals.push_back(narrowFromLoc(DAG, DL, Arg, VA));
  }
  if (IsVarArg)
    if (SDValue Spilled = spillVarArgRegs(Chain, CCInfo, DL, DAG))
      LoadChains.push_back(Spilled);
  if (!LoadChains.empty()) {
    LoadChains.push_back(Chain);
    Chain = DAG.getNode(ISD::TokenFactor, DL, MVT::Other, LoadChains);
  }
  return Chain;
}

// Homes sit in the caller's frame, one word per argument register, in
// CC_CPU6 order. Named arguments already consumed a prefix of those
// registers, so only the rest are spilled. The first variadic word is that
// first spilled home, or the next stack slot once A, B, Y, and Z are all
// named. va_arg loads through a pointer, so the object is marked aliased.
SDValue CPU6TargetLowering::spillVarArgRegs(SDValue Chain, CCState &CCInfo,
                                            const SDLoc &DL,
                                            SelectionDAG &DAG) const {
  MachineFunction &MF = DAG.getMachineFunction();
  MachineFrameInfo &MFI = MF.getFrameInfo();
  unsigned First = CCInfo.getFirstUnallocated(CPU6ArgRegs);
  unsigned CallerOff = First * CPU6ArgRegBytes;
  if (First == std::size(CPU6ArgRegs))
    CallerOff = CCInfo.getStackSize();
  unsigned NWords = std::size(CPU6ArgRegs) - First;
  unsigned ObjSize = NWords ? NWords * CPU6ArgRegBytes : CPU6ArgRegBytes;
  int FI = MFI.CreateFixedObject(ObjSize, CallerOff + CPU6IncomingArgBias,
                                 /*IsImmutable=*/false, /*isAliased=*/true);
  MF.getInfo<CPU6FunctionInfo>()->setVarArgsFrameIndex(FI);

  if (!NWords)
    return SDValue();

  SDValue Base = DAG.getFrameIndex(FI, MVT::i16);
  SmallVector<SDValue, 4> Stores;
  for (unsigned I = First; I != std::size(CPU6ArgRegs); ++I) {
    Register VReg = MF.addLiveIn(CPU6ArgRegs[I], &CPU6::GPRRegClass);
    SDValue Val = DAG.getCopyFromReg(Chain, DL, VReg, MVT::i16);
    unsigned Disp = (I - First) * CPU6ArgRegBytes;
    SDValue Ptr = Disp ? DAG.getNode(ISD::ADD, DL, MVT::i16, Base,
                                     DAG.getConstant(Disp, DL, MVT::i16))
                       : Base;
    Stores.push_back(
        DAG.getStore(Val.getValue(1), DL, Val, Ptr,
                     MachinePointerInfo::getFixedStack(MF, FI, Disp)));
  }
  if (Stores.size() == 1)
    return Stores[0];
  return DAG.getNode(ISD::TokenFactor, DL, MVT::Other, Stores);
}

SDValue CPU6TargetLowering::LowerVASTART(SDValue Op, SelectionDAG &DAG) const {
  MachineFunction &MF = DAG.getMachineFunction();
  CPU6FunctionInfo *FuncInfo = MF.getInfo<CPU6FunctionInfo>();
  assert(FuncInfo->hasVarArgsFrameIndex() &&
         "the Verifier rejects va_start in a function that is not variadic");
  int FI = FuncInfo->getVarArgsFrameIndex();
  SDLoc DL(Op);
  SDValue Addr = DAG.getFrameIndex(FI, MVT::i16);
  const Value *SV = cast<SrcValueSDNode>(Op.getOperand(2))->getValue();
  return DAG.getStore(Op.getOperand(0), DL, Addr, Op.getOperand(1),
                      MachinePointerInfo(SV));
}

// A caller's return address is wherever that caller saved its own X, if it
// did, and no frame chain leads there, so only depth 0 has an answer.
SDValue CPU6TargetLowering::LowerRETURNADDR(SDValue Op,
                                            SelectionDAG &DAG) const {
  SDLoc DL(Op);
  if (Op.getConstantOperandVal(0) != 0)
    return DAG.getConstant(0, DL, MVT::i16);
  DAG.getMachineFunction().getFrameInfo().setReturnAddressIsTaken(true);
  return SDValue(DAG.getMachineNode(CPU6::RETADDR, DL, MVT::i16), 0);
}

// With reserve-c, only an inline asm operand such as "={C}" copies to or from
// C. The coalescer merges a value with the reserved register it is copied
// from, and the value would then sit in C for the rest of its life, where an
// interrupt overwrites it. It leaves a real transfer alone.
static void transferReservedC(MachineFunction &MF) {
  const auto &STI = MF.getSubtarget<CPU6Subtarget>();
  if (!STI.reservesC())
    return;
  const TargetInstrInfo &TII = *STI.getInstrInfo();
  const TargetRegisterInfo &TRI = *STI.getRegisterInfo();
  for (MachineBasicBlock &MBB : MF)
    for (MachineInstr &MI : make_early_inc_range(MBB)) {
      if (!MI.isFullCopy())
        continue;
      Register Dst = MI.getOperand(0).getReg();
      Register Src = MI.getOperand(1).getReg();
      Register Phys = Dst.isPhysical() ? Dst : Src;
      if (!Phys.isPhysical() || !TRI.regsOverlap(Phys, CPU6::rC))
        continue;
      unsigned Opc = Phys == CPU6::rC ? CPU6::XFR : CPU6::XFRB;
      MachineInstr *New =
          BuildMI(MBB, MI, MI.getDebugLoc(), TII.get(Opc), Dst).addReg(Src);
      New->addRegisterDead(CPU6::rM, &TRI);
      New->addRegisterDead(CPU6::rV, &TRI);
      MI.eraseFromParent();
    }
}

// JSR leaves the return address in X. Whether X still holds it where
// RETADDR runs depends on hasFP, and a variable-sized alloca in any block
// can make that true, so RETADDR is replaced only here, after every block
// is selected. The reserved registers, which follow hasFP, freeze here too.
//  - No frame pointer: X is an ordinary callee-saved register. RETADDR
//    becomes a copy of the value X has on entry.
//  - Frame pointer: the prologue pushes X with the callee-saved registers,
//    X's slot lowest, then sets X to S (CPU6FrameLowering::emitPrologue).
//    The return address is the word at (X)+0. Shrink wrapping keeps the
//    prologue ahead of that load, since it reads X, a callee-saved register.
void CPU6TargetLowering::finalizeLowering(MachineFunction &MF) const {
  TargetLowering::finalizeLowering(MF);
  transferReservedC(MF);
  if (!MF.getFrameInfo().isReturnAddressTaken())
    return;
  const TargetInstrInfo &TII = *MF.getSubtarget().getInstrInfo();
  MachineRegisterInfo &MRI = MF.getRegInfo();
  bool HasFP = MF.getSubtarget().getFrameLowering()->hasFP(MF);
  Register OnEntry;
  for (MachineBasicBlock &MBB : MF)
    for (MachineInstr &MI : make_early_inc_range(MBB)) {
      if (MI.getOpcode() != CPU6::RETADDR)
        continue;
      Register Dst = MI.getOperand(0).getReg();
      if (HasFP) {
        BuildMI(MBB, MI, MI.getDebugLoc(), TII.get(CPU6::XFRidx), Dst)
            .addReg(CPU6::rX)
            .addImm(0);
      } else {
        if (!OnEntry) {
          MachineBasicBlock &Entry = MF.front();
          OnEntry = MRI.createVirtualRegister(&CPU6::GPRRegClass);
          BuildMI(Entry, Entry.begin(), DebugLoc(), TII.get(TargetOpcode::COPY),
                  OnEntry)
              .addReg(CPU6::rX);
          if (!Entry.isLiveIn(CPU6::rX))
            Entry.addLiveIn(CPU6::rX);
        }
        BuildMI(MBB, MI, MI.getDebugLoc(), TII.get(TargetOpcode::COPY), Dst)
            .addReg(OnEntry);
      }
      MI.eraseFromParent();
    }
}

bool CPU6TargetLowering::CanLowerReturn(
    CallingConv::ID CallConv, MachineFunction &MF, bool IsVarArg,
    const SmallVectorImpl<ISD::OutputArg> &Outs, LLVMContext &Context,
    const Type *) const {
  SmallVector<CCValAssign, 16> RVLocs;
  CCState CCInfo(CallConv, IsVarArg, MF, RVLocs, Context);
  return CCInfo.CheckReturn(Outs, RetCC_CPU6);
}

SDValue
CPU6TargetLowering::LowerReturn(SDValue Chain, CallingConv::ID CallConv,
                                bool IsVarArg,
                                const SmallVectorImpl<ISD::OutputArg> &Outs,
                                const SmallVectorImpl<SDValue> &OutVals,
                                const SDLoc &DL, SelectionDAG &DAG) const {
  // `ret void` has an empty Outs. CPU6InstrControl.td matches this node to
  // RSR.
  if (Outs.empty())
    return DAG.getNode(CPU6ISD::RET_GLUE, DL, MVT::Other, Chain);

  // A returned value is copied into the register RetCC_CPU6 assigns. Glue
  // keeps each copy attached to the RET_GLUE, so nothing is scheduled
  // between them.
  SmallVector<CCValAssign, 4> RVLocs;
  CCState CCInfo(CallConv, IsVarArg, DAG.getMachineFunction(), RVLocs,
                 *DAG.getContext());
  CCInfo.AnalyzeReturn(Outs, RetCC_CPU6);

  SDValue Glue;
  SmallVector<SDValue, 4> RetOps(1, Chain);
  for (unsigned I = 0, E = RVLocs.size(); I != E; ++I) {
    CCValAssign &VA = RVLocs[I];
    assert(VA.isRegLoc() && "return value needs a register in RetCC_CPU6");
    // Y and Z are callee-saved. The epilogue POP is inserted in front of
    // RSR, after these copies, so a function that returns in Y or Z must
    // not restore it. A and B are not in the save list; disabling them
    // changes nothing.
    DAG.getMachineFunction().getRegInfo().disableCalleeSavedRegister(
        VA.getLocReg());
    SDValue Val = extendToLoc(DAG, DL, OutVals[I], VA);
    Chain = DAG.getCopyToReg(Chain, DL, VA.getLocReg(), Val, Glue);
    Glue = Chain.getValue(1);
    RetOps.push_back(DAG.getRegister(VA.getLocReg(), VA.getLocVT()));
  }
  RetOps[0] = Chain;
  if (Glue.getNode())
    RetOps.push_back(Glue);
  return DAG.getNode(CPU6ISD::RET_GLUE, DL, MVT::Other, RetOps);
}

SDValue
CPU6TargetLowering::LowerCallResult(SDValue Chain, SDValue InGlue,
                                    ArrayRef<CCValAssign> RVLocs,
                                    const SDLoc &DL, SelectionDAG &DAG,
                                    SmallVectorImpl<SDValue> &InVals) const {
  for (const CCValAssign &VA : RVLocs) {
    assert(VA.isRegLoc() && "return value needs a register in RetCC_CPU6");
    SDValue Ret =
        DAG.getCopyFromReg(Chain, DL, VA.getLocReg(), VA.getLocVT(), InGlue);
    Chain = Ret.getValue(1);
    InGlue = Ret.getValue(2);
    InVals.push_back(narrowFromLoc(DAG, DL, Ret, VA));
  }
  return Chain;
}

// Preserved registers for this call. Y and Z are callee-saved, and they are
// also the third and fourth return words. A call that returns in one of them
// has to clobber it, or the caller keeps the value it held before the call
// and reads that as the result. The static mask stays as it is for a return
// of two words or fewer. A, B, and C are already clear in that mask.
static const uint32_t *callPreservedMask(MachineFunction &MF,
                                         CallingConv::ID CallConv,
                                         ArrayRef<CCValAssign> RVLocs) {
  const TargetRegisterInfo *TRI = MF.getSubtarget().getRegisterInfo();
  const uint32_t *Mask = TRI->getCallPreservedMask(MF, CallConv);

  bool ClobbersSaved = false;
  for (const CCValAssign &VA : RVLocs) {
    if (VA.isRegLoc() && !MachineOperand::clobbersPhysReg(Mask, VA.getLocReg()))
      ClobbersSaved = true;
  }
  if (!ClobbersSaved)
    return Mask;

  uint32_t *Adjusted = MF.allocateRegMask();
  unsigned Bytes =
      MachineOperand::getRegMaskSize(TRI->getNumRegs()) * sizeof(uint32_t);
  memcpy(Adjusted, Mask, Bytes);
  for (const CCValAssign &VA : RVLocs) {
    if (!VA.isRegLoc())
      continue;
    for (MCPhysReg Sub : TRI->subregs_inclusive(VA.getLocReg()))
      Adjusted[Sub / 32] &= ~(1u << (Sub % 32));
  }
  return Adjusted;
}

// A direct call whose arguments fit in A, B, Y, and Z. JMP leaves X holding
// the return address JSR put there on entry, so the callee's RSR returns to
// our caller. Y and Z are callee-saved, and the epilogue POP is inserted in
// front of the jump, so an argument in either register has to be the value
// that POP reloads: the incoming one. A stack argument would have to be
// written at incoming S, on top of this function's own stack arguments.
static bool isEligibleForTailCall(const CPU6TargetLowering &TLI,
                                  const TargetLowering::CallLoweringInfo &CLI,
                                  CCState &CCInfo,
                                  const SmallVectorImpl<CCValAssign> &ArgLocs) {
  if (!CLI.IsTailCall)
    return false;
  if (auto *G = dyn_cast<GlobalAddressSDNode>(CLI.Callee)) {
    if (G->getOffset() != 0)
      return false;
    if (const auto *Callee = dyn_cast<Function>(G->getGlobal())) {
      if (Callee->getCallingConv() != CLI.CallConv)
        return false;
    }
  } else if (!isa<ExternalSymbolSDNode>(CLI.Callee)) {
    // Through a register (TAILJMPr). If the epilogue reloads that register,
    // the jump goes back to JSR and RSR in front of the POPs
    // (CPU6FrameLowering::restoreCalleeSavedRegisters), so the arguments and
    // the result must stay out of Y and Z.
    const Function &F = CLI.DAG.getMachineFunction().getFunction();
    if (CLI.CallConv != F.getCallingConv() ||
        any_of(ArgLocs,
               [](const CCValAssign &VA) {
                 return !VA.isRegLoc() || (VA.getLocReg() != CPU6::rA &&
                                           VA.getLocReg() != CPU6::rB);
               }) ||
        (!CLI.RetTy->isVoidTy() &&
         F.getDataLayout().getTypeSizeInBits(CLI.RetTy) > 32))
      return false;
  }
  if (CCInfo.getStackSize() != 0)
    return false;
  for (const CCValAssign &VA : ArgLocs)
    if (!VA.isRegLoc())
      return false;
  const MachineFunction &MF = CLI.DAG.getMachineFunction();
  const uint32_t *Mask =
      MF.getSubtarget().getRegisterInfo()->getCallPreservedMask(MF,
                                                                CLI.CallConv);
  return TLI.parametersInCSRMatch(MF.getRegInfo(), Mask, ArgLocs, CLI.OutVals);
}

// The IR side of isEligibleForTailCall: a non-variadic call in the caller's
// convention, direct or through a pointer, whose arguments fit in A and B.
// Arguments in Y and Z qualify only when they are the caller's own incoming
// values, which this does not try to prove.
bool CPU6TargetLowering::mayBeEmittedAsTailCall(const CallInst *CI) const {
  if (!CI->isTailCall() || CI->isInlineAsm())
    return false;
  if (CI->getCallingConv() != CI->getFunction()->getCallingConv() ||
      CI->getFunctionType()->isVarArg())
    return false;
  const DataLayout &DL = CI->getDataLayout();
  uint64_t Words = 0;
  for (unsigned I = 0, E = CI->arg_size(); I != E; ++I) {
    if (CI->isByValArgument(I) || CI->paramHasAttr(I, Attribute::StructRet))
      return false;
    Words +=
        divideCeil(DL.getTypeAllocSize(CI->getArgOperand(I)->getType()), 2);
  }
  return Words <= 2;
}

// A byte frame access has a signed-byte displacement and no wider form, so
// it reaches only slots within 127 bytes of S. orderFrameObjects places the
// frame's own byte slots there, but an incoming stack argument is a fixed
// object above the whole frame. Its word is loaded with XFR, which takes a
// word displacement; taking the low byte by narrowing that load to LDAB
// would fail once the frame is large enough.
bool CPU6TargetLowering::shouldReduceLoadWidth(
    SDNode *Load, ISD::LoadExtType ExtTy, EVT NewVT,
    std::optional<unsigned> ByteOffset) const {
  if (NewVT.getStoreSize() == 1)
    if (auto *FI = dyn_cast<FrameIndexSDNode>(
            cast<LoadSDNode>(Load)->getBasePtr()))
      if (FI->getIndex() < 0)
        return false;
  return TargetLowering::shouldReduceLoadWidth(Load, ExtTy, NewVT, ByteOffset);
}

bool CPU6TargetLowering::isSuitableForJumpTable(const SwitchInst *SI,
                                                uint64_t NumCases,
                                                uint64_t Range,
                                                ProfileSummaryInfo *PSI,
                                                BlockFrequencyInfo *BFI) const {
  // The dispatch is a range check (SUB, BNL), SLA, XFR (r),r,table and
  // JMP (r): about 13 bytes, then a 2-byte entry for each value in Range.
  // A compare and a branch is about 7 bytes for each case.
  uint64_t TableBytes = 13 + 2 * Range;
  uint64_t ChainBytes = 7 * NumCases;
  if (SI->getFunction()->hasOptSize())
    return TableBytes < ChainBytes;
  return TableBytes <= 2 * ChainBytes;
}

SDValue CPU6TargetLowering::LowerCall(CallLoweringInfo &CLI,
                                      SmallVectorImpl<SDValue> &InVals) const {
  SelectionDAG &DAG = CLI.DAG;
  SDLoc DL = CLI.DL;
  SmallVector<CCValAssign, 16> ArgLocs;
  MachineFunction &MF = DAG.getMachineFunction();
  CCState CCInfo(CLI.CallConv, CLI.IsVarArg, MF, ArgLocs, *DAG.getContext());
  // Same 8-byte home LowerFormalArguments reserves. A call with no stack
  // argument still reserves it: the callee spills B, Y, and Z there when
  // only A is named.
  if (CLI.IsVarArg)
    reserveVarArgHomes(CCInfo);
  CCInfo.AnalyzeCallOperands(CLI.Outs, CC_CPU6);

  bool Tail = isEligibleForTailCall(*this, CLI, CCInfo, ArgLocs);
  if (CLI.CB && CLI.CB->isMustTailCall() && !Tail)
    reportFatalUsageError("CPU6 cannot guarantee this tail call");
  CLI.IsTailCall = Tail;

  // Bytes the caller writes above S. JSR's push of X is not part of this:
  // RSR pops it, and the callee finds the first word at incoming S + 2.
  // A tail call has no stack arguments and does not return, so it has no
  // call frame.
  unsigned NumBytes = CCInfo.getStackSize();
  SDValue Chain = CLI.Chain;
  if (!Tail)
    Chain = DAG.getCALLSEQ_START(Chain, NumBytes, 0, DL);

  SmallVector<std::pair<unsigned, SDValue>, 4> RegsToPass;
  SmallVector<SDValue, 8> MemOpChains;
  for (unsigned I = 0, E = ArgLocs.size(); I != E; ++I) {
    CCValAssign &VA = ArgLocs[I];
    SDValue Arg = extendToLoc(DAG, DL, CLI.OutVals[I], VA);
    if (VA.isRegLoc()) {
      RegsToPass.emplace_back(VA.getLocReg(), Arg);
      continue;
    }
    assert(VA.isMemLoc() && "argument is neither a register nor a stack slot");
    if (CLI.Outs[I].Flags.isByVal())
      reportFatalUsageError("CPU6 byval arguments are not supported");
    if (!isInt<16>(VA.getLocMemOffset()))
      reportFatalUsageError("CPU6 stack argument offset does not fit");
    // STR src,(S),disp. The displacement is the caller's offset, so the word
    // lands where the callee's incoming S + offset + 2 load reads it.
    // The node is built by hand so S stays the instruction's base register.
    // A DAG.getStore to (add (CopyFromReg S), offset) copies S into another
    // register first (XFR S,B; STR A,(B),0), and at -O0 that costs spills.
    // The chain is the last operand: EmitMachineNode looks for it there.
    SDValue Ops[] = {Arg, DAG.getRegister(CPU6::rS, MVT::i16),
                     DAG.getTargetConstant(VA.getLocMemOffset(), DL, MVT::i16),
                     Chain};
    MachineSDNode *Store =
        DAG.getMachineNode(CPU6::STRidx, DL, MVT::Other, Ops);
    MachineMemOperand *MMO = MF.getMachineMemOperand(
        MachinePointerInfo::getStack(MF, VA.getLocMemOffset()),
        MachineMemOperand::MOStore, VA.getLocVT().getStoreSize(), Align(1));
    DAG.setNodeMemRefs(Store, {MMO});
    MemOpChains.push_back(SDValue(Store, 0));
  }
  if (!MemOpChains.empty())
    Chain = DAG.getNode(ISD::TokenFactor, DL, MVT::Other, MemOpChains);

  SDValue Glue;
  for (const auto &[Reg, Val] : RegsToPass) {
    Chain = DAG.getCopyToReg(Chain, DL, Reg, Val, Glue);
    Glue = Chain.getValue(1);
  }

  SDValue Callee = CLI.Callee;
  if (GlobalAddressSDNode *G = dyn_cast<GlobalAddressSDNode>(Callee))
    Callee = DAG.getTargetGlobalAddress(G->getGlobal(), DL, MVT::i16,
                                        G->getOffset());
  else if (ExternalSymbolSDNode *E = dyn_cast<ExternalSymbolSDNode>(Callee))
    Callee = DAG.getTargetExternalSymbol(E->getSymbol(), MVT::i16);

  SmallVector<SDValue, 8> Ops;
  Ops.push_back(Chain);
  Ops.push_back(Callee);
  for (const auto &[Reg, Val] : RegsToPass)
    Ops.push_back(DAG.getRegister(Reg, Val.getValueType()));
  if (Tail) {
    // No register mask. The jump does not return, and the epilogue has
    // already handed Y and Z back. The physreg operands keep the arguments
    // live into the jump.
    if (Glue)
      Ops.push_back(Glue);
    return DAG.getNode(CPU6ISD::TC_RETURN, DL, MVT::Other, Ops);
  }
  // The return registers, which both the register mask and the result copies
  // need.
  SmallVector<CCValAssign, 4> RVLocs;
  CCState RetInfo(CLI.CallConv, CLI.IsVarArg, MF, RVLocs, *DAG.getContext());
  RetInfo.AnalyzeCallResult(CLI.Ins, RetCC_CPU6);
  Ops.push_back(
      DAG.getRegisterMask(callPreservedMask(MF, CLI.CallConv, RVLocs)));
  if (Glue)
    Ops.push_back(Glue);

  SDVTList NodeTys = DAG.getVTList(MVT::Other, MVT::Glue);
  Chain = DAG.getNode(CPU6ISD::CALL, DL, NodeTys, Ops);
  Glue = Chain.getValue(1);
  Chain = DAG.getCALLSEQ_END(Chain, NumBytes, 0, Glue, DL);
  Glue = Chain.getValue(1);
  return LowerCallResult(Chain, Glue, RVLocs, DL, DAG, InVals);
}

// Emits the compare for LHS CC RHS and returns its glue. Opc is the branch
// taken exactly when the condition holds, so every condition is one branch.
// After SUB a,b (flags_a16vmfl(a, b, 1)) Value is a == b and Link is
// a >= b unsigned: no borrow. Minus is the sign of a - b, which is a < b only
// without overflow, so BM, BP, BGZ, and BLE only test a value against zero.
// Any other signed compare flips both sign bits and compares unsigned.
static SDValue emitCmp(SDValue LHS, SDValue RHS, ISD::CondCode CC,
                       unsigned &Opc, const SDLoc &DL, SelectionDAG &DAG) {
  EVT VT = LHS.getValueType();
  if (auto *C = dyn_cast<ConstantSDNode>(RHS)) {
    if ((CC == ISD::SETLT && C->isOne()) ||
        (CC == ISD::SETGT && C->isAllOnes())) {
      CC = CC == ISD::SETLT ? ISD::SETLE : ISD::SETGE;
      RHS = DAG.getConstant(0, DL, VT);
    }
  }
  if (isNullConstant(RHS)) {
    switch (CC) {
    case ISD::SETEQ:
    case ISD::SETULE:
      Opc = CPU6::BZ;
      break;
    case ISD::SETNE:
    case ISD::SETUGT:
      Opc = CPU6::BNZ;
      break;
    case ISD::SETLT:
      Opc = CPU6::BM;
      break;
    case ISD::SETGE:
      Opc = CPU6::BP;
      break;
    case ISD::SETGT:
      Opc = CPU6::BGZ;
      break;
    case ISD::SETLE:
      Opc = CPU6::BLE;
      break;
    default:
      Opc = 0;
      break;
    }
    if (Opc)
      return DAG.getNode(CPU6ISD::TST, DL, MVT::Glue, LHS);
  }
  if (ISD::isSignedIntSetCC(CC)) {
    SDValue Bias =
        DAG.getConstant(APInt::getSignMask(VT.getSizeInBits()), DL, VT);
    LHS = DAG.getNode(ISD::XOR, DL, VT, LHS, Bias);
    RHS = DAG.getNode(ISD::XOR, DL, VT, RHS, Bias);
    CC = CC == ISD::SETLT   ? ISD::SETULT
         : CC == ISD::SETLE ? ISD::SETULE
         : CC == ISD::SETGT ? ISD::SETUGT
                            : ISD::SETUGE;
  }
  // Link answers a >= b and a < b; a <= b and a > b swap the operands. A word
  // constant goes first, into the SUB literal form (imm - r). A byte constant
  // stays second, in the register CMPB overwrites. Moving the constant by one
  // gives a condition that keeps it there.
  if (auto *C = dyn_cast<ConstantSDNode>(RHS)) {
    const APInt &V = C->getAPIntValue();
    if (VT == MVT::i16) {
      if ((CC == ISD::SETUGE || CC == ISD::SETULT) && !V.isZero()) {
        CC = CC == ISD::SETUGE ? ISD::SETUGT : ISD::SETULE;
        RHS = DAG.getConstant(V - 1, DL, VT);
      }
      if (CC != ISD::SETUGE && CC != ISD::SETULT) {
        std::swap(LHS, RHS);
        CC = ISD::getSetCCSwappedOperands(CC);
      }
    } else if ((CC == ISD::SETULE || CC == ISD::SETUGT) && !V.isMaxValue()) {
      CC = CC == ISD::SETULE ? ISD::SETULT : ISD::SETUGE;
      RHS = DAG.getConstant(V + 1, DL, VT);
    }
  }
  if (CC == ISD::SETULE || CC == ISD::SETUGT) {
    std::swap(LHS, RHS);
    CC = ISD::getSetCCSwappedOperands(CC);
  }
  Opc = unsignedBranchFor(CC);
  assert(Opc && "not an integer condition");
  return DAG.getNode(CPU6ISD::CMP, DL, DAG.getVTList(VT, MVT::Glue), LHS, RHS)
      .getValue(1);
}

// 0 is a left shift, 1 a logical right shift, 2 an arithmetic right shift.
// EmitWideShift reads the same immediate off the pseudo.
enum { WShiftLeft = 0, WShiftLRight = 1, WShiftARight = 2 };

static unsigned wideShiftKind(unsigned Opc) {
  if (Opc == ISD::SHL)
    return WShiftLeft;
  if (Opc == ISD::SRL)
    return WShiftLRight;
  return WShiftARight;
}

// Low word first. An i32 is two i16s, an i64 is four, and an i128 is eight.
// SplitScalar is an extract, so this does not build another shift of the
// wide value.
static void collectShiftWords(SDValue V, SmallVectorImpl<SDValue> &Words,
                              SelectionDAG &DAG, const SDLoc &DL) {
  if (V.getValueType() == MVT::i16) {
    Words.push_back(V);
    return;
  }
  EVT LoVT, HiVT;
  std::tie(LoVT, HiVT) = DAG.GetSplitDestVTs(V.getValueType());
  SDValue Lo, Hi;
  std::tie(Lo, Hi) = DAG.SplitScalar(V, DL, LoVT, HiVT);
  collectShiftWords(Lo, Words, DAG, DL);
  collectShiftWords(Hi, Words, DAG, DL);
}

// Pair the words back into the original width. BUILD_PAIR's first operand is
// the low half, which is also the order collectShiftWords produced.
static SDValue buildShiftResult(ArrayRef<SDValue> In, SelectionDAG &DAG,
                                const SDLoc &DL) {
  SmallVector<SDValue, 4> Cur(In.begin(), In.end());
  while (Cur.size() > 1) {
    SmallVector<SDValue, 4> Up;
    for (unsigned I = 0; I < Cur.size(); I += 2) {
      unsigned Bits =
          Cur[I].getValueSizeInBits() + Cur[I + 1].getValueSizeInBits();
      EVT VT = EVT::getIntegerVT(*DAG.getContext(), Bits);
      Up.push_back(DAG.getNode(ISD::BUILD_PAIR, DL, VT, Cur[I], Cur[I + 1]));
    }
    Cur = std::move(Up);
  }
  return Cur[0];
}

static SDValue makeWideShift(ArrayRef<SDValue> Words, SDValue Amt,
                             unsigned Kind, const SDLoc &DL,
                             SelectionDAG &DAG) {
  if (Amt.getValueType() != MVT::i16)
    Amt = DAG.getZExtOrTrunc(Amt, DL, MVT::i16);
  SmallVector<EVT, 4> VTs(Words.size(), MVT::i16);
  SmallVector<SDValue, 8> Ops(Words.begin(), Words.end());
  Ops.push_back(Amt);
  Ops.push_back(DAG.getTargetConstant(Kind, DL, MVT::i16));
  unsigned Opc = Words.size() == 8   ? CPU6ISD::WSHIFT8
                 : Words.size() == 4 ? CPU6ISD::WSHIFT4
                                     : CPU6ISD::WSHIFT2;
  return DAG.getNode(Opc, DL, DAG.getVTList(VTs), Ops);
}

// Most bits a constant wide shift moves through Link one step at a time.
// Each step is one 2-byte shift or rotate per word (plus a 1-byte RL on the
// first step of a logical right shift). ExpandShiftByConstant instead shifts
// every word and ORs in the bits that cross, masking with a 4-byte AND, which
// costs more than three steps. An i32's two words from that expansion often
// fold into the code around them (the soft-float builtins), so an i32 takes
// one step only.
static unsigned maxLinkShiftBits(EVT VT) { return VT == MVT::i32 ? 1 : 3; }

static SDValue makeWideShiftConst(ArrayRef<SDValue> Words, unsigned Amt,
                                  unsigned Kind, const SDLoc &DL,
                                  SelectionDAG &DAG) {
  SmallVector<EVT, 4> VTs(Words.size(), MVT::i16);
  SmallVector<SDValue, 8> Ops(Words.begin(), Words.end());
  Ops.push_back(DAG.getTargetConstant(Amt, DL, MVT::i16));
  Ops.push_back(DAG.getTargetConstant(Kind, DL, MVT::i16));
  unsigned Opc;
  switch (Words.size()) {
  case 2:
    Opc = CPU6ISD::WSHIFTK2;
    break;
  case 3:
    Opc = CPU6ISD::WSHIFTK3;
    break;
  case 4:
    Opc = CPU6ISD::WSHIFTK4;
    break;
  case 5:
    Opc = CPU6ISD::WSHIFTK5;
    break;
  default:
    assert(Words.size() == 8 && "WSHIFTK of 2, 3, 4, 5 or 8 words");
    Opc = CPU6ISD::WSHIFTK8;
    break;
  }
  return DAG.getNode(Opc, DL, DAG.getVTList(VTs), Ops);
}

// The type legalizer asks before it splits a variable i32, i64, or i128
// shift into parts. A constant of 1 to maxLinkShiftBits is a WSHIFTKn of
// every word. Any other constant is left for ExpandShiftByConstant, which is
// a word move plus an immediate SLR or SRR. Anything else is one WSHIFTn of
// every word. A funnel shift left of an i32 or i64 by 1 to maxLinkShiftBits
// is a WSHIFTKn of the low operand's top word and the high operand's words;
// other funnel shifts are expanded. A leftover multiply, signed divide, or
// remainder, and a
// leftover i128 add, subtract, or negate, is the same bignum instruction the
// store combine emits, writing a stack slot.
void CPU6TargetLowering::ReplaceNodeResults(SDNode *N,
                                            SmallVectorImpl<SDValue> &Results,
                                            SelectionDAG &DAG) const {
  unsigned Opc = N->getOpcode();
  EVT VT = N->getValueType(0);
  if (Opc == ISD::SHL || Opc == ISD::SRL || Opc == ISD::SRA) {
    if (VT != MVT::i32 && VT != MVT::i64 && VT != MVT::i128)
      return;
    auto *C = dyn_cast<ConstantSDNode>(N->getOperand(1));
    if (C && (C->isZero() || C->getZExtValue() > maxLinkShiftBits(VT)))
      return;

    SDLoc DL(N);
    SmallVector<SDValue, 8> Words;
    collectShiftWords(N->getOperand(0), Words, DAG, DL);
    SDValue Parts =
        C ? makeWideShiftConst(Words, C->getZExtValue(), wideShiftKind(Opc), DL,
                               DAG)
          : makeWideShift(Words, N->getOperand(1), wideShiftKind(Opc), DL, DAG);
    SmallVector<SDValue, 8> Out;
    for (unsigned I = 0, E = Words.size(); I != E; ++I)
      Out.push_back(Parts.getValue(I));
    Results.push_back(buildShiftResult(Out, DAG, DL));
    return;
  }
  if (Opc == ISD::FSHL) {
    auto *C = dyn_cast<ConstantSDNode>(N->getOperand(2));
    if (!C)
      return;
    unsigned Amt = C->getZExtValue() % VT.getSizeInBits();
    if (Amt == 0 || Amt > maxLinkShiftBits(VT))
      return;

    SDLoc DL(N);
    SmallVector<SDValue, 8> Lo, Words;
    collectShiftWords(N->getOperand(1), Lo, DAG, DL);
    Words.push_back(Lo.back());
    collectShiftWords(N->getOperand(0), Words, DAG, DL);
    SDValue Parts = makeWideShiftConst(Words, Amt, WShiftLeft, DL, DAG);
    SmallVector<SDValue, 8> Out;
    for (unsigned I = 1, E = Words.size(); I != E; ++I)
      Out.push_back(Parts.getValue(I));
    Results.push_back(buildShiftResult(Out, DAG, DL));
    return;
  }
  if (SDValue V = lowerBignumValue(N, DAG, /*InPlace=*/false))
    Results.push_back(V);
}

// C division truncates toward zero, and the remainder takes the dividend's
// sign. DIV is unsigned. Magnitudes use an unsigned negate so that INT16_MIN
// (0x8000) becomes 32768, which still fits in the word; a signed negate of
// that value does not. The quotient is negated when the signs differ. The
// remainder magnitude is |n| urem |d|, negated when the dividend is negative.
SDValue CPU6TargetLowering::LowerDivRem(SDValue Op, SelectionDAG &DAG) const {
  SDLoc DL(Op);
  EVT VT = Op.getValueType();
  SDValue N = Op.getOperand(0);
  SDValue D = Op.getOperand(1);
  SDValue Zero = DAG.getConstant(0, DL, VT);
  auto Magnitude = [&](SDValue V) {
    SDValue Neg = DAG.getNode(ISD::SUB, DL, VT, Zero, V);
    return DAG.getSelectCC(DL, V, Zero, Neg, V, ISD::SETLT);
  };
  SDValue UN = Magnitude(N);
  SDValue UD = Magnitude(D);
  SDValue UQ = DAG.getNode(ISD::UDIV, DL, VT, UN, UD);
  if (Op.getOpcode() == ISD::SDIV) {
    SDValue NNeg = DAG.getSetCC(DL, VT, N, Zero, ISD::SETLT);
    SDValue DNeg = DAG.getSetCC(DL, VT, D, Zero, ISD::SETLT);
    SDValue NQ = DAG.getNode(ISD::SUB, DL, VT, Zero, UQ);
    return DAG.getSelectCC(DL, NNeg, DNeg, NQ, UQ, ISD::SETNE);
  }
  SDValue UR = DAG.getNode(ISD::UREM, DL, VT, UN, UD);
  SDValue NR = DAG.getNode(ISD::SUB, DL, VT, Zero, UR);
  return DAG.getSelectCC(DL, N, Zero, NR, UR, ISD::SETLT);
}

// Unsigned 16x16->32, then the signed correction on the high half only:
// hi -= b when a < 0, and hi -= a when b < 0. The low half is the same
// for a signed and an unsigned product.
SDValue CPU6TargetLowering::LowerSmulLoHi(SDValue Op, SelectionDAG &DAG) const {
  SDLoc DL(Op);
  SDValue A = Op.getOperand(0);
  SDValue B = Op.getOperand(1);
  EVT VT = A.getValueType();
  SDValue Prod = DAG.getNode(ISD::UMUL_LOHI, DL, DAG.getVTList(VT, VT), A, B);
  SDValue Lo = Prod;
  SDValue Hi = Prod.getValue(1);
  SDValue Zero = DAG.getConstant(0, DL, VT);
  SDValue HiMinusB = DAG.getNode(ISD::SUB, DL, VT, Hi, B);
  Hi = DAG.getSelectCC(DL, A, Zero, HiMinusB, Hi, ISD::SETLT);
  SDValue HiMinusA = DAG.getNode(ISD::SUB, DL, VT, Hi, A);
  Hi = DAG.getSelectCC(DL, B, Zero, HiMinusA, Hi, ISD::SETLT);
  return DAG.getMergeValues({Lo, Hi}, DL);
}

SDValue CPU6TargetLowering::LowerOperation(SDValue Op,
                                           SelectionDAG &DAG) const {
  SDLoc DL(Op);
  unsigned Opc;
  switch (Op.getOpcode()) {
  case ISD::SDIV:
  case ISD::SREM:
    return LowerDivRem(Op, DAG);
  case ISD::SMUL_LOHI:
    return LowerSmulLoHi(Op, DAG);
  case ISD::BR_CC: {
    SDValue Glue =
        emitCmp(Op.getOperand(2), Op.getOperand(3),
                cast<CondCodeSDNode>(Op.getOperand(1))->get(), Opc, DL, DAG);
    return DAG.getNode(CPU6ISD::BR_CC, DL, MVT::Other, Op.getOperand(0),
                       Op.getOperand(4),
                       DAG.getTargetConstant(Opc, DL, MVT::i16), Glue);
  }
  case ISD::SELECT_CC: {
    SDValue Glue =
        emitCmp(Op.getOperand(0), Op.getOperand(1),
                cast<CondCodeSDNode>(Op.getOperand(4))->get(), Opc, DL, DAG);
    return DAG.getNode(CPU6ISD::SELECT_CC, DL, Op.getValueType(),
                       Op.getOperand(2), Op.getOperand(3),
                       DAG.getTargetConstant(Opc, DL, MVT::i16), Glue);
  }
  case ISD::VASTART:
    return LowerVASTART(Op, DAG);
  case ISD::RETURNADDR:
    return LowerRETURNADDR(Op, DAG);
  }
  llvm_unreachable("unexpected custom lowering");
}

//===----------------------------------------------------------------------===//
// Custom inserter scaffolding. None of these touch successor lists: the
// order in which a caller adds successors sets the branch layout.
//===----------------------------------------------------------------------===//

// A new block for Before's IR block, placed in front of Before.
static MachineBasicBlock *newBlockBefore(MachineBasicBlock *Before) {
  MachineFunction *MF = Before->getParent();
  MachineBasicBlock *B = MF->CreateMachineBasicBlock(Before->getBasicBlock());
  MF->insert(Before->getIterator(), B);
  return B;
}

// Moves everything after MI, and BB's successors, to a new block right after
// BB. Blocks made later with newBlockBefore(Tail) go between the two.
static MachineBasicBlock *splitBlockAfter(MachineInstr &MI,
                                          MachineBasicBlock *BB) {
  MachineFunction *MF = BB->getParent();
  MachineBasicBlock *Tail = MF->CreateMachineBasicBlock(BB->getBasicBlock());
  MF->insert(std::next(BB->getIterator()), Tail);
  Tail->splice(Tail->begin(), BB, std::next(MI.getIterator()), BB->end());
  Tail->transferSuccessorsAndUpdatePHIs(BB);
  return Tail;
}

// R = phi [A, FromA], [B, FromB], after any PHIs already in At.
static void buildPhi2(MachineBasicBlock *At, const DebugLoc &DL, Register R,
                      Register A, MachineBasicBlock *FromA, Register B,
                      MachineBasicBlock *FromB) {
  const TargetInstrInfo &TII = *At->getParent()->getSubtarget().getInstrInfo();
  BuildMI(*At, At->getFirstNonPHI(), DL, TII.get(TargetOpcode::PHI), R)
      .addReg(A)
      .addMBB(FromA)
      .addReg(B)
      .addMBB(FromB);
}

// TST N; BZ Target at the end of At. TST is a terminator, so a later copy
// cannot land between it and the branch.
static void emitBranchIfZero(MachineBasicBlock *At, Register N,
                             MachineBasicBlock *Target, const DebugLoc &DL) {
  const TargetInstrInfo &TII = *At->getParent()->getSubtarget().getInstrInfo();
  BuildMI(At, DL, TII.get(CPU6::TST)).addReg(N);
  BuildMI(At, DL, TII.get(CPU6::BZ)).addMBB(Target);
}

// Next = Cur - 1, then back to Loop while Next is not zero. DCR replaces
// Link, so it goes after any step that reads Link.
static void emitCountDown(MachineBasicBlock *At, Register Next, Register Cur,
                          MachineBasicBlock *Loop, const DebugLoc &DL) {
  const TargetInstrInfo &TII = *At->getParent()->getSubtarget().getInstrInfo();
  BuildMI(At, DL, TII.get(CPU6::DCR), Next).addReg(Cur).addImm(0);
  BuildMI(At, DL, TII.get(CPU6::TST)).addReg(Next);
  BuildMI(At, DL, TII.get(CPU6::BNZ)).addMBB(Loop);
}

// SELECT and SELECTB. The compare glued to the pseudo is right before it, so
// once the rest of the block moves to Join it ends the block, followed by
// the branch to Join. False is empty and falls through to Join.
MachineBasicBlock *CPU6TargetLowering::EmitSelect(MachineInstr &MI,
                                                  MachineBasicBlock *BB) const {
  const TargetInstrInfo &TII = *BB->getParent()->getSubtarget().getInstrInfo();
  const DebugLoc &DL = MI.getDebugLoc();
  MachineBasicBlock *Join = splitBlockAfter(MI, BB);
  MachineBasicBlock *False = newBlockBefore(Join);
  BB->addSuccessor(False);
  BB->addSuccessor(Join);
  False->addSuccessor(Join);

  BuildMI(BB, DL, TII.get(MI.getOperand(3).getImm())).addMBB(Join);
  buildPhi2(Join, DL, MI.getOperand(0).getReg(), MI.getOperand(1).getReg(), BB,
            MI.getOperand(2).getReg(), False);
  MI.eraseFromParent();
  return Join;
}

// STEPCC: dst = x + delta unless the branch is taken. The compare glued to the
// pseudo is right before it, so it ends BB, followed by the branch to Join.
// Step holds the ADDimm (an INR or DCR once x and dst share a register) and
// falls through to Join. Its flag writes are dead: the flags are only read by
// the branch.
MachineBasicBlock *CPU6TargetLowering::EmitStepCC(MachineInstr &MI,
                                                  MachineBasicBlock *BB) const {
  MachineFunction *MF = BB->getParent();
  const TargetInstrInfo &TII = *MF->getSubtarget().getInstrInfo();
  const DebugLoc &DL = MI.getDebugLoc();
  MachineBasicBlock *Join = splitBlockAfter(MI, BB);
  MachineBasicBlock *Step = newBlockBefore(Join);
  BB->addSuccessor(Step);
  BB->addSuccessor(Join);
  Step->addSuccessor(Join);

  Register X = MI.getOperand(1).getReg();
  BuildMI(BB, DL, TII.get(MI.getOperand(3).getImm())).addMBB(Join);

  Register Stepped = MF->getRegInfo().createVirtualRegister(&CPU6::GPRRegClass);
  MachineInstrBuilder Add =
      BuildMI(*Step, Step->end(), DL, TII.get(CPU6::ADDimm), Stepped)
          .addReg(X)
          .addImm(MI.getOperand(2).getImm());
  for (MachineOperand &MO : Add->operands())
    if (MO.isReg() && MO.isImplicit() && MO.isDef())
      MO.setIsDead();

  buildPhi2(Join, DL, MI.getOperand(0).getReg(), X, BB, Stepped, Step);
  MI.eraseFromParent();
  return Join;
}

MachineBasicBlock *
CPU6TargetLowering::EmitInstrWithCustomInserter(MachineInstr &MI,
                                                MachineBasicBlock *BB) const {
  switch (MI.getOpcode()) {
  case CPU6::SELECT:
  case CPU6::SELECTB:
    return EmitSelect(MI, BB);
  case CPU6::STEPCC:
    return EmitStepCC(MI, BB);
  case CPU6::MULrr:
    return EmitMulLow(MI, BB);
  case CPU6::DIVrr:
    return EmitDiv(MI, BB);
  case CPU6::REMrr:
  case CPU6::REMimm:
  case CPU6::DIVREMrr:
    return EmitRem(MI, BB);
  case CPU6::MULlohi:
    return EmitMulLoHi(MI, BB);
  case CPU6::MEMCPYLOOP:
  case CPU6::MEMMOVELOOP:
  case CPU6::MEMSETLOOP:
  case CPU6::MEMFILLLOOP:
    return EmitMemLoop(MI, BB);
  case CPU6::CMPRES:
    return EmitCmpRes(MI, BB);
  case CPU6::MEMCMPLOOP:
    return EmitMemCmpLoop(MI, BB);
  case CPU6::WSHIFT2:
  case CPU6::WSHIFT4:
  case CPU6::WSHIFT8:
    return EmitWideShift(MI, BB);
  case CPU6::WSHIFTK2:
  case CPU6::WSHIFTK3:
  case CPU6::WSHIFTK4:
  case CPU6::WSHIFTK5:
  case CPU6::WSHIFTK8:
    return EmitWideShiftConst(MI, BB);
  case CPU6::SHLrr:
  case CPU6::SRArr:
  case CPU6::SRLrr:
  case CPU6::SHLbr:
  case CPU6::SRAbr:
  case CPU6::SRLbr:
  case CPU6::ROTLrr:
  case CPU6::ROTRrr:
  case CPU6::ROTLbr:
  case CPU6::ROTRbr:
    return EmitOneBitLoop(MI, BB);
  default:
    llvm_unreachable("unexpected instr type to insert");
  }
}

// i16 udiv. The dividend is copied into B. DIVB divides B by the divisor
// and writes the quotient back to B. A pair destination would leave the
// remainder there instead. A is not written.
MachineBasicBlock *CPU6TargetLowering::EmitDiv(MachineInstr &MI,
                                               MachineBasicBlock *BB) const {
  const TargetInstrInfo &TII = *BB->getParent()->getSubtarget().getInstrInfo();
  const DebugLoc &DL = MI.getDebugLoc();
  Register Dst = MI.getOperand(0).getReg();
  Register Dividend = MI.getOperand(1).getReg();
  Register Divisor = MI.getOperand(2).getReg();

  BuildMI(*BB, MI, DL, TII.get(TargetOpcode::COPY), CPU6::rB).addReg(Dividend);
  BuildMI(*BB, MI, DL, TII.get(CPU6::DIVB)).addReg(Divisor);
  BuildMI(*BB, MI, DL, TII.get(TargetOpcode::COPY), Dst).addReg(CPU6::rB);
  MI.eraseFromParent();
  return BB;
}

// i16 urem and udivrem. REMrr and DIVREMrr copy the dividend into A, and
// DIVA divides A by the divisor, writing the remainder to A and the quotient
// to B. REMimm is the literal DIV with destination A: A = src % imm,
// B = src / imm, and the dividend stays where it is.
MachineBasicBlock *CPU6TargetLowering::EmitRem(MachineInstr &MI,
                                               MachineBasicBlock *BB) const {
  const TargetInstrInfo &TII = *BB->getParent()->getSubtarget().getInstrInfo();
  const DebugLoc &DL = MI.getDebugLoc();
  if (MI.getOpcode() == CPU6::DIVREMrr) {
    BuildMI(*BB, MI, DL, TII.get(TargetOpcode::COPY), CPU6::rA)
        .addReg(MI.getOperand(2).getReg());
    BuildMI(*BB, MI, DL, TII.get(CPU6::DIVA)).addReg(MI.getOperand(3).getReg());
    BuildMI(*BB, MI, DL, TII.get(TargetOpcode::COPY), MI.getOperand(0).getReg())
        .addReg(CPU6::rB);
    BuildMI(*BB, MI, DL, TII.get(TargetOpcode::COPY), MI.getOperand(1).getReg())
        .addReg(CPU6::rA);
    MI.eraseFromParent();
    return BB;
  }
  Register Dst = MI.getOperand(0).getReg();
  Register Dividend = MI.getOperand(1).getReg();

  if (MI.getOpcode() == CPU6::REMimm) {
    BuildMI(*BB, MI, DL, TII.get(CPU6::DIVimm), CPU6::rA)
        .addReg(Dividend)
        .addImm(MI.getOperand(2).getImm())
        .addReg(CPU6::rB, RegState::ImplicitDefine | RegState::Dead);
  } else {
    BuildMI(*BB, MI, DL, TII.get(TargetOpcode::COPY), CPU6::rA)
        .addReg(Dividend);
    BuildMI(*BB, MI, DL, TII.get(CPU6::DIVA)).addReg(MI.getOperand(2).getReg());
  }
  BuildMI(*BB, MI, DL, TII.get(TargetOpcode::COPY), Dst).addReg(CPU6::rA);
  MI.eraseFromParent();
  return BB;
}

// i16 mul. One operand is copied into B. MULB multiplies B by the other
// operand and writes the low half back to B. A is not written.
MachineBasicBlock *CPU6TargetLowering::EmitMulLow(MachineInstr &MI,
                                                  MachineBasicBlock *BB) const {
  const TargetInstrInfo &TII = *BB->getParent()->getSubtarget().getInstrInfo();
  const DebugLoc &DL = MI.getDebugLoc();
  Register Dst = MI.getOperand(0).getReg();
  Register A = MI.getOperand(1).getReg();
  Register B = MI.getOperand(2).getReg();

  BuildMI(*BB, MI, DL, TII.get(TargetOpcode::COPY), CPU6::rB).addReg(B);
  BuildMI(*BB, MI, DL, TII.get(CPU6::MULB)).addReg(A);
  BuildMI(*BB, MI, DL, TII.get(TargetOpcode::COPY), Dst).addReg(CPU6::rB);
  MI.eraseFromParent();
  return BB;
}

// i16 umul_lohi. One operand is copied into A. MULAB multiplies A by the
// other operand, writes the high half back to A, and writes the low half
// to B. A and B are fixed registers, so a 32-bit or 64-bit multiply can
// use several of these in one function without a pair register class.
// The low half is copied out of B before the high half is copied out of A.
MachineBasicBlock *
CPU6TargetLowering::EmitMulLoHi(MachineInstr &MI, MachineBasicBlock *BB) const {
  const TargetInstrInfo &TII = *BB->getParent()->getSubtarget().getInstrInfo();
  const DebugLoc &DL = MI.getDebugLoc();
  Register Lo = MI.getOperand(0).getReg();
  Register Hi = MI.getOperand(1).getReg();
  Register A = MI.getOperand(2).getReg();
  Register B = MI.getOperand(3).getReg();

  BuildMI(*BB, MI, DL, TII.get(TargetOpcode::COPY), CPU6::rA).addReg(A);
  BuildMI(*BB, MI, DL, TII.get(CPU6::MULAB)).addReg(B);
  BuildMI(*BB, MI, DL, TII.get(TargetOpcode::COPY), Lo).addReg(CPU6::rB);
  BuildMI(*BB, MI, DL, TII.get(TargetOpcode::COPY), Hi).addReg(CPU6::rA);

  MI.eraseFromParent();
  return BB;
}

// Copies N bytes from Src to Dst, lowest address first, between Pre and Exit.
// The block loop after Pre, which ends with the zero test or knows n is not
// zero. MVFR copies and FILR fills AL + 1 bytes, and both leave their
// registers alone, so each pass sets AL, then steps the pointers by 256:
//
//   Loop: SUB n,256 (flags of 256 - n); BL Last
//   Big:  AL = 255; MVFR s,d; s += 256; d += 256; n -= 256; JMP Loop
//   Last: AL = n - 1; MVFR s,d
//
// A fill has no Src and runs FILR Byte,d in place of each MVFR.
static void emitBlockLoop(MachineBasicBlock *Pre, MachineBasicBlock *Exit,
                          Register Src, Register Dst, Register N, int64_t Byte,
                          const DebugLoc &DL) {
  MachineFunction *MF = Pre->getParent();
  MachineRegisterInfo &MRI = MF->getRegInfo();
  const TargetInstrInfo &TII = *MF->getSubtarget().getInstrInfo();
  auto NewReg = [&] { return MRI.createVirtualRegister(&CPU6::GPRRegClass); };
  MachineBasicBlock *Loop = newBlockBefore(Exit);
  MachineBasicBlock *Big = newBlockBefore(Exit);
  MachineBasicBlock *Last = newBlockBefore(Exit);
  Pre->addSuccessor(Loop);

  Register S, S2;
  Register D = NewReg(), M = NewReg(), D2 = NewReg(), M2 = NewReg();
  if (Src) {
    S = NewReg();
    S2 = NewReg();
    buildPhi2(Loop, DL, S, Src, Pre, S2, Big);
  }
  buildPhi2(Loop, DL, D, Dst, Pre, D2, Big);
  buildPhi2(Loop, DL, M, N, Pre, M2, Big);
  // Link set is no borrow: n <= 256 fits in one block.
  BuildMI(Loop, DL, TII.get(CPU6::CMPimm), NewReg()).addReg(M).addImm(256);
  BuildMI(Loop, DL, TII.get(CPU6::BL)).addMBB(Last);
  Loop->addSuccessor(Big);
  Loop->addSuccessor(Last);

  auto Block = [&](MachineBasicBlock *At) {
    if (Src)
      BuildMI(At, DL, TII.get(CPU6::MVFR)).addReg(S).addReg(D);
    else
      BuildMI(At, DL, TII.get(CPU6::FILR_R)).addImm(Byte).addReg(D);
  };
  Register Full = NewReg();
  BuildMI(Big, DL, TII.get(CPU6::XFRimm), Full).addImm(255);
  BuildMI(Big, DL, TII.get(TargetOpcode::COPY), CPU6::rA).addReg(Full);
  Block(Big);
  if (Src)
    BuildMI(Big, DL, TII.get(CPU6::ADDimm), S2).addReg(S).addImm(256);
  BuildMI(Big, DL, TII.get(CPU6::ADDimm), D2).addReg(D).addImm(256);
  BuildMI(Big, DL, TII.get(CPU6::ADDimm), M2).addReg(M).addImm(-256);
  BuildMI(Big, DL, TII.get(CPU6::JMP_3)).addMBB(Loop);
  Big->addSuccessor(Loop);

  Register Count = NewReg();
  BuildMI(Last, DL, TII.get(CPU6::ADDimm), Count).addReg(M).addImm(-1);
  BuildMI(Last, DL, TII.get(TargetOpcode::COPY), CPU6::rA).addReg(Count);
  Block(Last);
  Last->addSuccessor(Exit);
}

// Pre ends with the zero test, then the block loop. Under optsize it is a
// byte loop instead, about 12 bytes against 30, at roughly 73 microcycles a
// byte against 8:
//
//   Pre:  TST n; BZ Exit
//   Loop: LDAB_I (s); STAB_I (d); DCR n; TST n; BNZ Loop
//
// TestZero is false when the caller already knows n is not zero.
static void emitCopyLoop(MachineBasicBlock *Pre, MachineBasicBlock *Exit,
                         Register Src, Register Dst, Register N,
                         const DebugLoc &DL, bool TestZero = true) {
  MachineFunction *MF = Pre->getParent();
  MachineRegisterInfo &MRI = MF->getRegInfo();
  const TargetInstrInfo &TII = *MF->getSubtarget().getInstrInfo();
  auto NewReg = [&] { return MRI.createVirtualRegister(&CPU6::GPRRegClass); };

  if (TestZero) {
    emitBranchIfZero(Pre, N, Exit, DL);
    Pre->addSuccessor(Exit);
  }
  if (!MF->getFunction().hasOptSize()) {
    emitBlockLoop(Pre, Exit, Src, Dst, N, 0, DL);
    return;
  }

  MachineBasicBlock *Loop = newBlockBefore(Exit);
  Pre->addSuccessor(Loop);
  Register S = NewReg(), D = NewReg(), M = NewReg();
  Register S2 = NewReg(), D2 = NewReg(), M2 = NewReg();
  buildPhi2(Loop, DL, S, Src, Pre, S2, Loop);
  buildPhi2(Loop, DL, D, Dst, Pre, D2, Loop);
  buildPhi2(Loop, DL, M, N, Pre, M2, Loop);
  BuildMI(Loop, DL, TII.get(CPU6::LDAB_5_1), S2).addReg(S);
  BuildMI(Loop, DL, TII.get(CPU6::STAB_5_1), D2).addReg(D);
  emitCountDown(Loop, M2, M, Loop, DL);
  Loop->addSuccessor(Loop);
  Loop->addSuccessor(Exit);
}

// A memmove whose destination may start inside the source, above it:
//
//   BB:   TST n; BZ Exit
//   Dir:  CMP s,d; BL Fwd (s >= d)
//   Bwd:  s += n; d += n
//   Back: LDAB_D (s); STAB_D (d); DCR n; TST n; BNZ Back; JMP Exit
//   Fwd:  the copy loop
static void emitMoveLoop(MachineBasicBlock *BB, MachineBasicBlock *Exit,
                         Register Src, Register Dst, Register N,
                         const DebugLoc &DL) {
  MachineFunction *MF = BB->getParent();
  MachineRegisterInfo &MRI = MF->getRegInfo();
  const TargetInstrInfo &TII = *MF->getSubtarget().getInstrInfo();
  auto NewReg = [&] { return MRI.createVirtualRegister(&CPU6::GPRRegClass); };
  MachineBasicBlock *Dir = newBlockBefore(Exit);
  MachineBasicBlock *Bwd = newBlockBefore(Exit);
  MachineBasicBlock *Back = newBlockBefore(Exit);
  MachineBasicBlock *Fwd = newBlockBefore(Exit);

  emitBranchIfZero(BB, N, Exit, DL);
  BB->addSuccessor(Dir);
  BB->addSuccessor(Exit);

  // Link set is no borrow: s >= d, so the ascending copy reads every byte
  // before it is overwritten.
  BuildMI(Dir, DL, TII.get(CPU6::CMP), NewReg()).addReg(Src).addReg(Dst);
  BuildMI(Dir, DL, TII.get(CPU6::BL)).addMBB(Fwd);
  Dir->addSuccessor(Bwd);
  Dir->addSuccessor(Fwd);

  Register SEnd = NewReg(), DEnd = NewReg();
  BuildMI(Bwd, DL, TII.get(CPU6::ADD), SEnd).addReg(N).addReg(Src);
  BuildMI(Bwd, DL, TII.get(CPU6::ADD), DEnd).addReg(N).addReg(Dst);
  Bwd->addSuccessor(Back);

  Register S = NewReg(), D = NewReg(), M = NewReg();
  Register S2 = NewReg(), D2 = NewReg(), M2 = NewReg();
  buildPhi2(Back, DL, S, SEnd, Bwd, S2, Back);
  buildPhi2(Back, DL, D, DEnd, Bwd, D2, Back);
  buildPhi2(Back, DL, M, N, Bwd, M2, Back);
  BuildMI(Back, DL, TII.get(CPU6::LDAB_5_2), S2).addReg(S);
  BuildMI(Back, DL, TII.get(CPU6::STAB_5_2), D2).addReg(D);
  emitCountDown(Back, M2, M, Back, DL);
  BuildMI(Back, DL, TII.get(CPU6::JMP_3)).addMBB(Exit);
  Back->addSuccessor(Back);
  Back->addSuccessor(Exit);

  emitCopyLoop(Fwd, Exit, Src, Dst, N, DL, /*TestZero=*/false);
}

// MEMCPYLOOP src,dst,n, MEMMOVELOOP src,dst,n, MEMSETLOOP dst,byte,n and
// MEMFILLLOOP dst,byte,n. MEMFILLLOOP is the block loop with FILR. memset
// with n != 0 stores the byte at dst, then copies n - 1 bytes from dst to
// dst + 1: the copy reads each byte after it was written, so the first one
// repeats. Under optsize memset only stores:
//
//   BB:   TST n; BZ Exit
//   Loop: AL = byte; STAB_I (d); DCR n; TST n; BNZ Loop
MachineBasicBlock *
CPU6TargetLowering::EmitMemLoop(MachineInstr &MI, MachineBasicBlock *BB) const {
  MachineFunction *MF = BB->getParent();
  MachineRegisterInfo &MRI = MF->getRegInfo();
  const TargetInstrInfo &TII = *MF->getSubtarget().getInstrInfo();
  const DebugLoc &DL = MI.getDebugLoc();
  auto NewReg = [&] { return MRI.createVirtualRegister(&CPU6::GPRRegClass); };

  MachineBasicBlock *Exit = splitBlockAfter(MI, BB);

  if (MI.getOpcode() == CPU6::MEMCPYLOOP ||
      MI.getOpcode() == CPU6::MEMMOVELOOP) {
    Register Src = MI.getOperand(0).getReg();
    Register Dst = MI.getOperand(1).getReg();
    Register N = MI.getOperand(2).getReg();
    if (MI.getOpcode() == CPU6::MEMCPYLOOP)
      emitCopyLoop(BB, Exit, Src, Dst, N, DL);
    else
      emitMoveLoop(BB, Exit, Src, Dst, N, DL);
    MI.eraseFromParent();
    return Exit;
  }

  Register Dst = MI.getOperand(0).getReg();
  Register N = MI.getOperand(2).getReg();
  if (MI.getOpcode() == CPU6::MEMFILLLOOP) {
    emitBranchIfZero(BB, N, Exit, DL);
    BB->addSuccessor(Exit);
    emitBlockLoop(BB, Exit, Register(), Dst, N, MI.getOperand(1).getImm(), DL);
    MI.eraseFromParent();
    return Exit;
  }

  emitBranchIfZero(BB, N, Exit, DL);
  MachineBasicBlock *Head = newBlockBefore(Exit);
  BB->addSuccessor(Head);
  BB->addSuccessor(Exit);

  // Each pass sets AL, so the pointer and the count stay out of A.
  if (MF->getFunction().hasOptSize()) {
    Register D = NewReg(), M = NewReg(), D2 = NewReg(), M2 = NewReg();
    buildPhi2(Head, DL, D, Dst, BB, D2, Head);
    buildPhi2(Head, DL, M, N, BB, M2, Head);
    BuildMI(Head, DL, TII.get(TargetOpcode::COPY), CPU6::rAL)
        .addReg(MI.getOperand(1).getReg());
    BuildMI(Head, DL, TII.get(CPU6::STAB_5_1), D2).addReg(D);
    emitCountDown(Head, M2, M, Head, DL);
    Head->addSuccessor(Head);
    Head->addSuccessor(Exit);
    MI.eraseFromParent();
    return Exit;
  }

  Register Byte = MRI.createVirtualRegister(&CPU6::AccBRegClass);
  BuildMI(Head, DL, TII.get(TargetOpcode::COPY), Byte)
      .addReg(MI.getOperand(1).getReg());
  BuildMI(Head, DL, TII.get(CPU6::STABfi)).addReg(Byte).addReg(Dst).addImm(0);
  Register Next = NewReg(), Rest = NewReg();
  BuildMI(Head, DL, TII.get(CPU6::ADDimm), Next).addReg(Dst).addImm(1);
  BuildMI(Head, DL, TII.get(CPU6::ADDimm), Rest).addReg(N).addImm(-1);
  emitCopyLoop(Head, Exit, Dst, Next, Rest, DL);
  MI.eraseFromParent();
  return Exit;
}

// The result blocks of a three-way compare, in front of Join: Pos sets 1,
// Zero sets 0, and Neg (none when EqOnly) sets -1, and each jumps to Join,
// where Dst is the PHI of the three. CLR clears Link, so these blocks only
// run once the compare's flags are no longer needed.
struct ResultBlocks {
  MachineBasicBlock *Pos, *Zero, *Neg;
};
static ResultBlocks emitResultBlocks(MachineBasicBlock *Join, Register Dst,
                                     bool EqOnly, const DebugLoc &DL) {
  MachineFunction *MF = Join->getParent();
  MachineRegisterInfo &MRI = MF->getRegInfo();
  const TargetInstrInfo &TII = *MF->getSubtarget().getInstrInfo();
  ResultBlocks R;
  R.Pos = newBlockBefore(Join);
  R.Zero = newBlockBefore(Join);
  R.Neg = EqOnly ? nullptr : newBlockBefore(Join);
  auto Set = [&](MachineBasicBlock *At, unsigned Opc, int64_t Imm) {
    Register V = MRI.createVirtualRegister(&CPU6::GPRRegClass);
    BuildMI(At, DL, TII.get(Opc), V).addImm(Imm);
    BuildMI(At, DL, TII.get(CPU6::JMP_3)).addMBB(Join);
    At->addSuccessor(Join);
    return V;
  };
  Register One = Set(R.Pos, CPU6::CLR, 1);
  Register Zero = Set(R.Zero, CPU6::CLR, 0);
  auto Phi = BuildMI(*Join, Join->begin(), DL, TII.get(TargetOpcode::PHI), Dst)
                 .addReg(One)
                 .addMBB(R.Pos)
                 .addReg(Zero)
                 .addMBB(R.Zero);
  if (!EqOnly)
    Phi.addReg(Set(R.Neg, CPU6::XFRimm, 65535)).addMBB(R.Neg);
  return R;
}

// The compare is already at the end of BB and its flags are live. BZ takes
// the zero, $less (BNL or BM) takes the -1, and the fall-through is +1.
MachineBasicBlock *CPU6TargetLowering::EmitCmpRes(MachineInstr &MI,
                                                  MachineBasicBlock *BB) const {
  const TargetInstrInfo &TII = *BB->getParent()->getSubtarget().getInstrInfo();
  const DebugLoc &DL = MI.getDebugLoc();
  unsigned Less = MI.getOperand(1).getImm();
  MachineBasicBlock *Join = splitBlockAfter(MI, BB);
  ResultBlocks R = emitResultBlocks(Join, MI.getOperand(0).getReg(),
                                    /*EqOnly=*/false, DL);

  BuildMI(BB, DL, TII.get(CPU6::BZ)).addMBB(R.Zero);
  BuildMI(BB, DL, TII.get(Less)).addMBB(R.Neg);
  BB->addSuccessor(R.Zero);
  BB->addSuccessor(R.Neg);
  BB->addSuccessor(R.Pos);
  MI.eraseFromParent();
  return Join;
}

// MEMCMPLOOP lhs,rhs,n,kind. kind 0 yields 0 or 1. kind 1 yields -1, 0, or 1.
// n == 0 compares nothing and returns 0. Otherwise CPFR compares min(n, 256)
// bytes with count-1 in AL and stops at the first difference. CPF's Minus
// means lhs < rhs. Under optsize it is a byte loop, and that compare is a
// SUBB, whose less-than flag is Link rather than Minus.
MachineBasicBlock *
CPU6TargetLowering::EmitMemCmpLoop(MachineInstr &MI,
                                   MachineBasicBlock *BB) const {
  MachineFunction *MF = BB->getParent();
  MachineRegisterInfo &MRI = MF->getRegInfo();
  const TargetInstrInfo &TII = *MF->getSubtarget().getInstrInfo();
  const DebugLoc &DL = MI.getDebugLoc();
  bool EqOnly = MI.getOperand(4).getImm() == 0;
  Register Dst = MI.getOperand(0).getReg();
  Register Lhs0 = MI.getOperand(1).getReg();
  Register Rhs0 = MI.getOperand(2).getReg();
  Register N0 = MI.getOperand(3).getReg();
  auto VReg = [&] { return MRI.createVirtualRegister(&CPU6::GPRRegClass); };

  MachineBasicBlock *Join = splitBlockAfter(MI, BB);
  auto NewBlock = [&] { return newBlockBefore(Join); };

  // Loop is created first so BB falls through into it.
  MachineBasicBlock *Loop = NewBlock();
  ResultBlocks Res = emitResultBlocks(Join, Dst, EqOnly, DL);
  MachineBasicBlock *Pos = Res.Pos, *Zero = Res.Zero, *Neg = Res.Neg;

  // Flags of the compare are live on entry. Equality is +1. An ordered
  // compare reads Minus (CPFR) or Link (SUBB).
  auto Differ = [&](MachineBasicBlock *From, unsigned Less) {
    if (EqOnly) {
      BuildMI(From, DL, TII.get(CPU6::JMP_3)).addMBB(Pos);
      From->addSuccessor(Pos);
      return;
    }
    BuildMI(From, DL, TII.get(Less)).addMBB(Neg);
    BuildMI(From, DL, TII.get(CPU6::JMP_3)).addMBB(Pos);
    From->addSuccessor(Neg);
    From->addSuccessor(Pos);
  };

  emitBranchIfZero(BB, N0, Zero, DL);
  BB->addSuccessor(Loop);
  BB->addSuccessor(Zero);

  if (MF->getFunction().hasOptSize()) {
    MachineBasicBlock *Step = NewBlock();
    MachineBasicBlock *Diff = NewBlock();
    Register S = VReg(), D = VReg(), M = VReg();
    Register S2 = VReg(), D2 = VReg(), M2 = VReg();
    buildPhi2(Loop, DL, S, Lhs0, BB, S2, Step);
    buildPhi2(Loop, DL, D, Rhs0, BB, D2, Step);
    buildPhi2(Loop, DL, M, N0, BB, M2, Step);
    BuildMI(Loop, DL, TII.get(CPU6::LDAB_5_1), S2).addReg(S);
    BuildMI(Loop, DL, TII.get(CPU6::LDBB_5_1), D2).addReg(D);
    // SUBB src,dst is dst = src - dst. Flags of AL - BL, and BL is dead.
    BuildMI(Loop, DL, TII.get(CPU6::CMPB), CPU6::rBL)
        .addReg(CPU6::rAL)
        .addReg(CPU6::rBL);
    BuildMI(Loop, DL, TII.get(CPU6::BNZ)).addMBB(Diff);
    BuildMI(Loop, DL, TII.get(CPU6::JMP_3)).addMBB(Step);
    Loop->addSuccessor(Diff);
    Loop->addSuccessor(Step);
    emitCountDown(Step, M2, M, Loop, DL);
    BuildMI(Step, DL, TII.get(CPU6::JMP_3)).addMBB(Zero);
    Step->addSuccessor(Loop);
    Step->addSuccessor(Zero);
    Differ(Diff, CPU6::BNL);
  } else {
    MachineBasicBlock *Big = NewBlock();
    MachineBasicBlock *Cont = NewBlock();
    MachineBasicBlock *Last = NewBlock();
    MachineBasicBlock *DiffBig = NewBlock();
    MachineBasicBlock *DiffLast = NewBlock();
    Register L = VReg(), R = VReg(), M = VReg();
    Register L2 = VReg(), R2 = VReg(), M2 = VReg();
    buildPhi2(Loop, DL, L, Lhs0, BB, L2, Cont);
    buildPhi2(Loop, DL, R, Rhs0, BB, R2, Cont);
    buildPhi2(Loop, DL, M, N0, BB, M2, Cont);
    // Link set is no borrow: n <= 256 fits in one CPFR. Big is not the
    // layout successor, so the other edge is a jump.
    BuildMI(Loop, DL, TII.get(CPU6::CMPimm), VReg()).addReg(M).addImm(256);
    BuildMI(Loop, DL, TII.get(CPU6::BL)).addMBB(Last);
    BuildMI(Loop, DL, TII.get(CPU6::JMP_3)).addMBB(Big);
    Loop->addSuccessor(Last);
    Loop->addSuccessor(Big);

    Register Full = VReg();
    BuildMI(Big, DL, TII.get(CPU6::XFRimm), Full).addImm(255);
    BuildMI(Big, DL, TII.get(TargetOpcode::COPY), CPU6::rA).addReg(Full);
    BuildMI(Big, DL, TII.get(CPU6::CPFR_RR)).addReg(R).addReg(L);
    BuildMI(Big, DL, TII.get(CPU6::BNZ)).addMBB(DiffBig);
    BuildMI(Big, DL, TII.get(CPU6::JMP_3)).addMBB(Cont);
    Big->addSuccessor(DiffBig);
    Big->addSuccessor(Cont);
    BuildMI(Cont, DL, TII.get(CPU6::ADDimm), L2).addReg(L).addImm(256);
    BuildMI(Cont, DL, TII.get(CPU6::ADDimm), R2).addReg(R).addImm(256);
    BuildMI(Cont, DL, TII.get(CPU6::ADDimm), M2).addReg(M).addImm(-256);
    BuildMI(Cont, DL, TII.get(CPU6::JMP_3)).addMBB(Loop);
    Cont->addSuccessor(Loop);
    Differ(DiffBig, CPU6::BM);

    Register Count = VReg();
    BuildMI(Last, DL, TII.get(CPU6::ADDimm), Count).addReg(M).addImm(-1);
    BuildMI(Last, DL, TII.get(TargetOpcode::COPY), CPU6::rA).addReg(Count);
    BuildMI(Last, DL, TII.get(CPU6::CPFR_RR)).addReg(R).addReg(L);
    BuildMI(Last, DL, TII.get(CPU6::BNZ)).addMBB(DiffLast);
    BuildMI(Last, DL, TII.get(CPU6::JMP_3)).addMBB(Zero);
    Last->addSuccessor(DiffLast);
    Last->addSuccessor(Zero);
    Differ(DiffLast, CPU6::BM);
  }

  MI.eraseFromParent();
  return Join;
}

// A variable shift of N words. N is the number of explicit defs, so an i32
// and an i64 (and any later width with the same operand shape) share this.
// Whole words move first, at most N - 1 times, and the leftover 0..15 bits
// are a Link-carry loop. RLR and RRR shift the old Link in and the bit that
// leaves the word into Link. SLR and SRR do not read Link, so they cannot
// carry into the next word; SRR is only the sign-filling step of an
// arithmetic shift, and the bit it writes to Link is what the following RRR
// shifts in. XFR leaves Link alone, so the two-address copy in front of a
// rotate does not drop the carry. DCR replaces Link, so the count steps
// after the chain.
MachineBasicBlock *
CPU6TargetLowering::EmitWideShift(MachineInstr &MI,
                                  MachineBasicBlock *BB) const {
  MachineFunction *MF = BB->getParent();
  MachineRegisterInfo &MRI = MF->getRegInfo();
  const TargetInstrInfo &TII = *MF->getSubtarget().getInstrInfo();
  const DebugLoc &DL = MI.getDebugLoc();
  const TargetRegisterClass *RC = &CPU6::GPRRegClass;

  unsigned N = MI.getNumExplicitDefs();
  unsigned Kind = MI.getOperand(2 * N + 1).getImm();
  bool Left = Kind == WShiftLeft;
  bool Arith = Kind == WShiftARight;
  Register Cnt = MI.getOperand(2 * N).getReg();

  SmallVector<Register, 4> Src(N), Dst(N);
  for (unsigned I = 0; I != N; ++I) {
    Dst[I] = MI.getOperand(I).getReg();
    Src[I] = MI.getOperand(N + I).getReg();
  }

  auto VReg = [&]() { return MRI.createVirtualRegister(RC); };

  Register Masked = VReg();
  Register Bits = VReg();
  Register Words = VReg();
  BuildMI(*BB, MI, DL, TII.get(CPU6::ANDimm), Masked)
      .addReg(Cnt)
      .addImm((N * 16) - 1);
  BuildMI(*BB, MI, DL, TII.get(CPU6::ANDimm), Bits).addReg(Masked).addImm(15);
  // SRR's count nibble is the distance minus one, so 3 shifts by 4.
  BuildMI(*BB, MI, DL, TII.get(CPU6::SRR), Words).addReg(Masked).addImm(3);

  Register Sign;
  if (Arith) {
    Sign = VReg();
    // 14 shifts by 15 and leaves the sign in every bit.
    BuildMI(*BB, MI, DL, TII.get(CPU6::SRR), Sign)
        .addReg(Src[N - 1])
        .addImm(14);
  }

  MachineBasicBlock *Exit = splitBlockAfter(MI, BB);
  MachineBasicBlock *Word = newBlockBefore(Exit);
  MachineBasicBlock *Join = newBlockBefore(Exit);
  MachineBasicBlock *Bit = newBlockBefore(Exit);
  BB->addSuccessor(Word);
  BB->addSuccessor(Join);
  Word->addSuccessor(Word);
  Word->addSuccessor(Join);
  Join->addSuccessor(Bit);
  Join->addSuccessor(Exit);
  Bit->addSuccessor(Bit);
  Bit->addSuccessor(Exit);

  // A word count of zero falls through the bit join. The bit count does the
  // same for the exit. MI is still the last instruction, so the test goes
  // after it and is the end of BB once MI is erased.
  emitBranchIfZero(BB, Words, Join, DL);

  SmallVector<Register, 4> WCur(N), WNext(N), AtJoin(N), BCur(N), BNext(N);
  Register WordsPhi = VReg();
  Register WordsDec = VReg();
  for (unsigned I = 0; I != N; ++I) {
    WCur[I] = VReg();
    WNext[I] = VReg();
    AtJoin[I] = VReg();
    BCur[I] = VReg();
    BNext[I] = VReg();
  }
  // Each block lists its counter PHI first, then the words. The register
  // allocator is sensitive to their order: low word first suits a left shift,
  // high word first a right shift.
  SmallVector<unsigned, 4> Order(N);
  for (unsigned I = 0; I != N; ++I)
    Order[I] = Left ? I : N - 1 - I;
  buildPhi2(Word, DL, WordsPhi, Words, BB, WordsDec, Word);
  for (unsigned I : Order) {
    buildPhi2(Word, DL, WCur[I], Src[I], BB, WNext[I], Word);
    buildPhi2(Join, DL, AtJoin[I], Src[I], BB, WNext[I], Word);
    buildPhi2(Exit, DL, Dst[I], AtJoin[I], Join, BNext[I], Bit);
  }

  // High index first on a left move, so the word shifted out dies before the
  // hole at the low end is filled. A right move writes the low index first.
  if (Left) {
    for (unsigned I = N; I-- > 1;)
      BuildMI(Word, DL, TII.get(TargetOpcode::COPY), WNext[I])
          .addReg(WCur[I - 1]);
    BuildMI(Word, DL, TII.get(CPU6::CLR), WNext[0]).addImm(0);
  } else {
    for (unsigned I = 0; I + 1 < N; ++I)
      BuildMI(Word, DL, TII.get(TargetOpcode::COPY), WNext[I])
          .addReg(WCur[I + 1]);
    if (Arith)
      BuildMI(Word, DL, TII.get(TargetOpcode::COPY), WNext[N - 1]).addReg(Sign);
    else
      BuildMI(Word, DL, TII.get(CPU6::CLR), WNext[N - 1]).addImm(0);
  }
  emitCountDown(Word, WordsDec, WordsPhi, Word, DL);

  emitBranchIfZero(Join, Bits, Exit, DL);

  Register BitsPhi = VReg();
  Register BitsDec = VReg();
  buildPhi2(Bit, DL, BitsPhi, Bits, Join, BitsDec, Bit);
  for (unsigned I : Order)
    buildPhi2(Bit, DL, BCur[I], AtJoin[I], Join, BNext[I], Bit);

  // Carry travels low to high on a left shift and high to low on a right
  // shift. RL clears Link so the end word shifts a zero in. An arithmetic
  // step sign-fills that word with SRR, which also plants its old low bit
  // in Link for the RRR that follows.
  if (!Arith)
    BuildMI(Bit, DL, TII.get(CPU6::RL));
  if (Left) {
    for (unsigned I = 0; I != N; ++I)
      BuildMI(Bit, DL, TII.get(CPU6::RLR), BNext[I]).addReg(BCur[I]).addImm(0);
  } else {
    unsigned Top = N - 1;
    BuildMI(Bit, DL, TII.get(Arith ? CPU6::SRR : CPU6::RRR), BNext[Top])
        .addReg(BCur[Top])
        .addImm(0);
    for (unsigned I = Top; I-- > 0;)
      BuildMI(Bit, DL, TII.get(CPU6::RRR), BNext[I]).addReg(BCur[I]).addImm(0);
  }
  emitCountDown(Bit, BitsDec, BitsPhi, Bit, DL);

  MI.eraseFromParent();
  return Exit;
}

// A wide shift by a constant n of 1 to 15 bits, as n one-bit steps with no
// loop. A step shifts the end word the bits leave from with SLR or SRR, which
// puts the bit shifted out in Link (CenREE shift-link.s), then rotates each
// following word through Link with RLR or RRR. A logical right shift starts
// with RL and rotates the top word too, so a zero comes in; after that step
// the top bit is clear and SRR is a logical shift. XFR leaves Link alone, so
// the copies two-address rewriting puts between the steps keep the carry.
MachineBasicBlock *
CPU6TargetLowering::EmitWideShiftConst(MachineInstr &MI,
                                       MachineBasicBlock *BB) const {
  MachineFunction *MF = BB->getParent();
  MachineRegisterInfo &MRI = MF->getRegInfo();
  const TargetInstrInfo &TII = *MF->getSubtarget().getInstrInfo();
  const DebugLoc &DL = MI.getDebugLoc();

  unsigned N = MI.getNumExplicitDefs();
  unsigned Amt = MI.getOperand(2 * N).getImm();
  unsigned Kind = MI.getOperand(2 * N + 1).getImm();
  assert(Amt >= 1 && Amt <= 15 && "constant wide shift of 1 to 15 bits");

  SmallVector<Register, 8> Cur(N);
  for (unsigned I = 0; I != N; ++I)
    Cur[I] = MI.getOperand(N + I).getReg();

  // Words in the order the carry visits them: low to high on a left shift,
  // high to low on a right shift.
  SmallVector<unsigned, 8> Order(N);
  for (unsigned I = 0; I != N; ++I)
    Order[I] = Kind == WShiftLeft ? I : N - 1 - I;

  for (unsigned Step = 0; Step != Amt; ++Step) {
    bool Logical = Kind == WShiftLRight && Step == 0;
    if (Logical)
      BuildMI(*BB, MI, DL, TII.get(CPU6::RL));
    for (unsigned J = 0; J != N; ++J) {
      unsigned Opc = CPU6::RLR;
      if (Kind != WShiftLeft)
        Opc = J == 0 && !Logical ? CPU6::SRR : CPU6::RRR;
      else if (J == 0)
        Opc = CPU6::SLR;
      Register Next = MRI.createVirtualRegister(&CPU6::GPRRegClass);
      BuildMI(*BB, MI, DL, TII.get(Opc), Next).addReg(Cur[Order[J]]).addImm(0);
      Cur[Order[J]] = Next;
    }
  }
  for (unsigned I = 0; I != N; ++I)
    BuildMI(*BB, MI, DL, TII.get(TargetOpcode::COPY), MI.getOperand(I).getReg())
        .addReg(Cur[I]);

  MI.eraseFromParent();
  return BB;
}

// A variable shift or rotate. The count is a nibble in the instruction, so
// SLR, SRR, RLR and RRR cannot take a register, and the pseudo becomes a
// one-bit loop. A constant count never reaches here: it is one SLR or SRR,
// or, for a logical right shift, one SRR plus a mask. A count nibble of 0 is
// a shift of one.
//
// RLR and RRR move a bit through Link, so some steps set Link up first:
// - A logical right shift clears it with RL, so RRR shifts a zero in. A
//   longer RRR rotates the shifted-out bits back through Link, so only a
//   one-bit rotate with Link clear is logical.
// - A rotate plants the bit that wraps: SLR copies the high bit into Link,
//   SRR the low bit, and the RLR or RRR that follows wraps it to the other
//   end. RL there would turn the rotate into a shift.
// The setup has to sit right in front of the step: DCR replaces Link, and a
// copy writes only Minus and Value, so one can land between them without
// changing the bit the step shifts in.
namespace {
struct OneBitStep {
  unsigned Pseudo;
  unsigned Step;
  unsigned Plant; // 0: none.
  bool ClearLink;
  bool Byte;
};
} // namespace

static const OneBitStep OneBitSteps[] = {
    {CPU6::SHLrr, CPU6::SLR, 0, false, false},
    {CPU6::SRArr, CPU6::SRR, 0, false, false},
    {CPU6::SRLrr, CPU6::RRR, 0, true, false},
    {CPU6::SHLbr, CPU6::SLRB, 0, false, true},
    {CPU6::SRAbr, CPU6::SRRB, 0, false, true},
    {CPU6::SRLbr, CPU6::RRRB, 0, true, true},
    {CPU6::ROTLrr, CPU6::RLR, CPU6::SLR, false, false},
    {CPU6::ROTRrr, CPU6::RRR, CPU6::SRR, false, false},
    {CPU6::ROTLbr, CPU6::RLRB, CPU6::SLRB, false, true},
    {CPU6::ROTRbr, CPU6::RRRB, CPU6::SRRB, false, true},
};

MachineBasicBlock *
CPU6TargetLowering::EmitOneBitLoop(MachineInstr &MI,
                                   MachineBasicBlock *BB) const {
  MachineFunction *MF = BB->getParent();
  MachineRegisterInfo &MRI = MF->getRegInfo();
  const TargetInstrInfo &TII = *MF->getSubtarget().getInstrInfo();
  const DebugLoc &DL = MI.getDebugLoc();
  Register Dst = MI.getOperand(0).getReg();
  Register Src = MI.getOperand(1).getReg();
  Register Cnt = MI.getOperand(2).getReg();

  const OneBitStep *Op = llvm::find_if(OneBitSteps, [&](const OneBitStep &S) {
    return S.Pseudo == MI.getOpcode();
  });
  assert(Op != std::end(OneBitSteps) && "not a CPU6 shift or rotate pseudo");

  const TargetRegisterClass *ValRC =
      Op->Byte ? &CPU6::GPRBRegClass : &CPU6::GPRRegClass;
  Register ValPhi = MRI.createVirtualRegister(ValRC);
  Register CntPhi = MRI.createVirtualRegister(&CPU6::GPRRegClass);
  Register CntDec = MRI.createVirtualRegister(&CPU6::GPRRegClass);
  Register ValNext = MRI.createVirtualRegister(ValRC);

  // The block falls into the loop when the count is not zero, and the loop
  // falls out to Rem when the decremented count is. Rem keeps whatever
  // followed the pseudo.
  MachineBasicBlock *Rem = splitBlockAfter(MI, BB);
  MachineBasicBlock *Loop = newBlockBefore(Rem);
  BB->addSuccessor(Loop);
  BB->addSuccessor(Rem);
  Loop->addSuccessor(Loop);
  Loop->addSuccessor(Rem);

  emitBranchIfZero(BB, Cnt, Rem, DL);

  buildPhi2(Loop, DL, ValPhi, Src, BB, ValNext, Loop);
  buildPhi2(Loop, DL, CntPhi, Cnt, BB, CntDec, Loop);

  if (Op->ClearLink)
    BuildMI(Loop, DL, TII.get(CPU6::RL));
  if (Op->Plant)
    BuildMI(Loop, DL, TII.get(Op->Plant), MRI.createVirtualRegister(ValRC))
        .addReg(ValPhi)
        .addImm(0);
  BuildMI(Loop, DL, TII.get(Op->Step), ValNext).addReg(ValPhi).addImm(0);

  // The step replaced the flags, so the loop test is a TST of the new count.
  emitCountDown(Loop, CntDec, CntPhi, Loop, DL);

  // A count of zero skips the loop, so the result is the original value.
  // Otherwise it is the last one-bit step.
  buildPhi2(Rem, DL, Dst, Src, BB, ValNext, Loop);
  MI.eraseFromParent();
  return Rem;
}
