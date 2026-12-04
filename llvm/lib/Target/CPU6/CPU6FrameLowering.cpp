//===-- CPU6FrameLowering.cpp - CPU6 Frame Information ----------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "CPU6FrameLowering.h"
#include "CPU6InstrInfo.h"
#include "CPU6MachineFunctionInfo.h"
#include "MCTargetDesc/CPU6MCTargetDesc.h"
#include "llvm/ADT/SmallSet.h"
#include "llvm/CodeGen/MachineFrameInfo.h"
#include "llvm/CodeGen/MachineFunction.h"
#include "llvm/CodeGen/MachineInstrBuilder.h"
#include "llvm/Support/ErrorHandling.h"
#include "llvm/Support/MathExtras.h"
#include <algorithm>

using namespace llvm;

// Bytes STK and POP already move. The prologue copy into X happens after
// those pushes, so X holds incoming S minus this many bytes.
static uint64_t calleeSavedBytes(const MachineFunction &MF) {
  const MachineFrameInfo &MFI = MF.getFrameInfo();
  uint64_t CalleeSaved = 0;
  for (const CalleeSavedInfo &CS : MFI.getCalleeSavedInfo()) {
    if (!CS.isSpilledToReg())
      CalleeSaved += static_cast<uint64_t>(MFI.getObjectSize(CS.getFrameIdx()));
  }
  return CalleeSaved;
}

// Bytes of the frame that STK and POP already move. The rest is locals plus
// the reserved outgoing-argument area. The prologue subtracts it from S and
// the epilogue adds it back. Together with the callee-saved area it equals
// getStackSize(), which is what eliminateFrameIndex adds to a slot's offset.
static uint64_t localFrameBytes(const MachineFunction &MF) {
  uint64_t CalleeSaved = calleeSavedBytes(MF);
  uint64_t StackSize = MF.getFrameInfo().getStackSize();
  if (CalleeSaved > StackSize)
    reportFatalInternalError("CPU6 callee-saved area is larger than the frame");
  return StackSize - CalleeSaved;
}

// S = S op Imm, where op is ADDimm or ANDimm (dst = src op imm16).
static void buildStackPointerOp(MachineBasicBlock &MBB,
                                MachineBasicBlock::iterator MBBI,
                                unsigned Opcode, int64_t Imm,
                                MachineInstr::MIFlag Flag) {
  if (!isInt<16>(Imm))
    reportFatalUsageError("CPU6 frame adjustment does not fit in an immediate");
  const TargetInstrInfo &TII = *MBB.getParent()->getSubtarget().getInstrInfo();
  DebugLoc DL = MBBI != MBB.end() ? MBBI->getDebugLoc() : DebugLoc();
  BuildMI(MBB, MBBI, DL, TII.get(Opcode), CPU6::rS)
      .addReg(CPU6::rS)
      .addImm(Imm)
      .setMIFlag(Flag);
}

static void buildCopy(MachineBasicBlock &MBB, MachineBasicBlock::iterator MBBI,
                      MCRegister Dst, MCRegister Src,
                      MachineInstr::MIFlag Flag) {
  const TargetInstrInfo &TII = *MBB.getParent()->getSubtarget().getInstrInfo();
  DebugLoc DL = MBBI != MBB.end() ? MBBI->getDebugLoc() : DebugLoc();
  BuildMI(MBB, MBBI, DL, TII.get(CPU6::XFR), Dst).addReg(Src).setMIFlag(Flag);
}

// A slot aligned above the one-byte stack alignment means the prologue
// rounds S down. How far depends on S at run time, so the epilogue cannot
// undo it with a constant. X keeps S from just after the callee-saved pushes.
// A variable-sized object moves S after the prologue, by a run-time amount,
// so X is also what the epilogue restores S from.
bool CPU6FrameLowering::hasFPImpl(const MachineFunction &MF) const {
  return MF.getSubtarget().getRegisterInfo()->hasStackRealignment(MF) ||
         MF.getFrameInfo().hasVarSizedObjects();
}

void CPU6FrameLowering::determineCalleeSaves(MachineFunction &MF,
                                             BitVector &SavedRegs,
                                             RegScavenger *RS) const {
  TargetFrameLowering::determineCalleeSaves(MF, SavedRegs, RS);
  // The caller's X is overwritten by the frame pointer.
  if (hasFP(MF))
    SavedRegs.set(CPU6::rX);
  // X and Z without Y would be two STKs and two POPs. Saving Y as well makes
  // it one STK X,5 and one POP X,5, 4 bytes smaller for a 2-byte slot. Y is
  // left out when it carries the return value: the function's callee-saved
  // list no longer has it, and the POP would overwrite the result.
  if (!SavedRegs.test(CPU6::rX) || !SavedRegs.test(CPU6::rZ) ||
      SavedRegs.test(CPU6::rY))
    return;
  for (const MCPhysReg *R = MF.getRegInfo().getCalleeSavedRegs(); *R; ++R)
    if (*R == CPU6::rY)
      SavedRegs.set(CPU6::rY);
}

static bool anyFlagLiveAt(const MachineBasicBlock &MBB,
                          MachineBasicBlock::const_iterator I) {
  return any_of(std::initializer_list<MCRegister>{CPU6::rF, CPU6::rL, CPU6::rM,
                                                  CPU6::rV},
                [&](MCRegister Flag) {
                  return CPU6InstrInfo::isFlagLiveAt(MBB, I, Flag);
                });
}

bool CPU6FrameLowering::canUseAsPrologue(const MachineBasicBlock &MBB) const {
  return !anyFlagLiveAt(MBB, MBB.begin());
}

bool CPU6FrameLowering::canUseAsEpilogue(const MachineBasicBlock &MBB) const {
  return !anyFlagLiveAt(MBB, MBB.getFirstTerminator());
}

void CPU6FrameLowering::emitPrologue(MachineFunction &MF,
                                     MachineBasicBlock &MBB) const {
  // STK is already at the top of the block and has lowered S by the
  // callee-saved area. Lower S the rest of the way for locals, after those
  // STKs, so the saved registers stay nearest the incoming S.
  MachineBasicBlock::iterator MBBI = MBB.begin();
  while (MBBI != MBB.end() && MBBI->getFlag(MachineInstr::FrameSetup))
    ++MBBI;
  bool Realign = MF.getSubtarget().getRegisterInfo()->hasStackRealignment(MF);
  if (hasFP(MF)) {
    if (!MF.getRegInfo().isReserved(CPU6::rX))
      reportFatalInternalError("CPU6 frame pointer X was not reserved");
    buildCopy(MBB, MBBI, CPU6::rX, CPU6::rS, MachineInstr::FrameSetup);
  }
  if (int64_t Locals = static_cast<int64_t>(localFrameBytes(MF)))
    buildStackPointerOp(MBB, MBBI, CPU6::ADDimm, -Locals,
                        MachineInstr::FrameSetup);
  // Slot offsets are aligned relative to the top of the frame, and the frame
  // size is a multiple of the largest alignment. Rounding S down to that
  // alignment makes every slot address aligned, and only adds space below
  // the locals.
  if (Realign)
    buildStackPointerOp(
        MBB, MBBI, CPU6::ANDimm,
        -static_cast<int64_t>(MF.getFrameInfo().getMaxAlign().value()),
        MachineInstr::FrameSetup);
}

void CPU6FrameLowering::emitEpilogue(MachineFunction &MF,
                                     MachineBasicBlock &MBB) const {
  // Raise S back over the locals before POP gives back the callee-saved area.
  MachineBasicBlock::iterator Insert = MBB.getFirstTerminator();
  while (Insert != MBB.begin()) {
    MachineBasicBlock::iterator Prev = std::prev(Insert);
    if (!Prev->getFlag(MachineInstr::FrameDestroy))
      break;
    Insert = Prev;
  }
  if (hasFP(MF)) {
    buildCopy(MBB, Insert, CPU6::rS, CPU6::rX, MachineInstr::FrameDestroy);
    return;
  }
  if (int64_t Locals = static_cast<int64_t>(localFrameBytes(MF)))
    buildStackPointerOp(MBB, Insert, CPU6::ADDimm, Locals,
                        MachineInstr::FrameDestroy);
}

bool CPU6FrameLowering::hasReservedCallFrame(const MachineFunction &MF) const {
  // Outgoing stack arguments are stored at the live S. Reserving the area in
  // the prologue keeps locals above those stores, and ADJCALLSTACKDOWN/UP
  // delete instead of moving S, so a frame index never sees a non-zero SPAdj.
  // After a variable-sized alloca the live S is the bottom of that object,
  // not of the reserved area, so each call lowers S for its own arguments.
  // Slots are then addressed from X, which the calls do not move.
  return !MF.getFrameInfo().hasVarSizedObjects();
}

MachineBasicBlock::iterator CPU6FrameLowering::eliminateCallFramePseudoInstr(
    MachineFunction &MF, MachineBasicBlock &MBB,
    MachineBasicBlock::iterator MI) const {
  // JSR pushes the caller's X on its own and RSR pops it. With a reserved
  // call frame the argument words above that push are already in the frame,
  // so the pseudos have nothing to do. Otherwise they move S by the size of
  // the outgoing arguments.
  if (!hasReservedCallFrame(MF)) {
    int64_t Amount = MI->getOperand(0).getImm();
    if (Amount) {
      bool Down = MI->getOpcode() == CPU6::ADJCALLSTACKDOWN;
      buildStackPointerOp(MBB, MI, CPU6::ADDimm, Down ? -Amount : Amount,
                          MachineInstr::NoFlags);
    }
  }
  return MBB.erase(MI);
}

StackOffset
CPU6FrameLowering::getFrameIndexReference(const MachineFunction &MF, int FI,
                                          Register &FrameReg) const {
  const MachineFrameInfo &MFI = MF.getFrameInfo();
  // JSR leaves S pointing at the saved X. An incoming argument is a positive
  // offset from that S. After a realignment the epilogue's X is the only
  // register that still holds it: X was copied just after the pushes, and the
  // AND may have lowered S by a runtime amount. With a variable-sized object
  // every slot is addressed from X, since S moves at run time. The two
  // together would need a third register: one for the slots S was rounded
  // under and one for the incoming arguments.
  bool VarSized = MFI.hasVarSizedObjects();
  if (VarSized && MF.getSubtarget().getRegisterInfo()->hasStackRealignment(MF))
    reportFatalUsageError(
        "CPU6 cannot realign a frame that has variable-sized objects");
  if (hasFP(MF) && (VarSized || (MFI.isFixedObjectIndex(FI) &&
                                 MFI.getObjectOffset(FI) >= 0))) {
    FrameReg = CPU6::rX;
    return StackOffset::getFixed(MFI.getObjectOffset(FI) +
                                 static_cast<int64_t>(calleeSavedBytes(MF)));
  }
  return TargetFrameLowering::getFrameIndexReference(MF, FI, FrameReg);
}

// A register the function already reads (an argument in Y or Z) must stay
// live across the STK. One it only clobbers is dead after the value is saved.
static RegState killIfIncomingIsDead(MachineBasicBlock &MBB, MCRegister Reg) {
  if (MBB.isLiveIn(Reg))
    return RegState::NoFlags;
  MBB.addLiveIn(Reg);
  return RegState::Kill;
}

// Bit 0 is X, bit 1 is Y, bit 2 is Z. Each saved word owns a 2-byte slot, and
// one STK covers a contiguous stretch of those bits. A gap (X and Z, not Y)
// is two instructions: pushing Y as well would move S by more than the slots.
// determineCalleeSaves adds Y to close the gap unless Y is a return register.
static unsigned savedRegMask(MachineFunction &MF,
                             ArrayRef<CalleeSavedInfo> CSI) {
  unsigned Mask = 0;
  for (const CalleeSavedInfo &CS : CSI) {
    if (CS.isSpilledToReg())
      reportFatalInternalError(
          "CPU6 callee-saved register spilled to a register");
    Register Reg = CS.getReg();
    if (Reg == CPU6::rX)
      Mask |= 1u;
    else if (Reg == CPU6::rY)
      Mask |= 2u;
    else if (Reg == CPU6::rZ)
      Mask |= 4u;
    else
      reportFatalInternalError("CPU6 can only save X, Y, and Z");
  }
  // popcount is the number of words. Two bytes each must match the slots,
  // which is also what localFrameBytes later subtracts from the frame.
  if (calleeSavedBytes(MF) != 2 * static_cast<uint64_t>(llvm::popcount(Mask)))
    reportFatalInternalError(
        "CPU6 STK size does not match the callee-saved slots");
  return Mask;
}

struct StackRun {
  MCRegister First;
  unsigned CountMinus1;
  MCRegister Extra1;
  MCRegister Extra2;
};

// Where each word lands has to match the slots LLVM assigned. CSR lists Z,
// Y, X, so Z's slot is nearest the incoming S and X's is lowest. One STK
// already leaves the run that way. For the gap, Z has to be pushed before X.
// One register pushes 2 bytes (operand 1), two push 4 (operand 3), all three
// push 6 (operand 5).
static unsigned runsFor(unsigned Mask, StackRun Out[2]) {
  unsigned N = 0;
  auto Add = [&](MCRegister First, unsigned CountMinus1, MCRegister Extra1 = {},
                 MCRegister Extra2 = {}) {
    Out[N++] = {First, CountMinus1, Extra1, Extra2};
  };
  switch (Mask) {
  case 0b001:
    Add(CPU6::rX, 1);
    break;
  case 0b010:
    Add(CPU6::rY, 1);
    break;
  case 0b100:
    Add(CPU6::rZ, 1);
    break;
  case 0b011:
    Add(CPU6::rX, 3, CPU6::rY);
    break;
  case 0b110:
    Add(CPU6::rY, 3, CPU6::rZ);
    break;
  case 0b111:
    Add(CPU6::rX, 5, CPU6::rY, CPU6::rZ);
    break;
  case 0b101:
    Add(CPU6::rZ, 1);
    Add(CPU6::rX, 1);
    break;
  default:
    llvm_unreachable("not a set of X, Y, Z");
  }
  return N;
}

static void emitRun(MachineBasicBlock &MBB, MachineBasicBlock::iterator MI,
                    const DebugLoc &DL, const TargetInstrInfo &TII,
                    bool IsSpill, const StackRun &Run) {
  MachineInstrBuilder MIB;
  if (IsSpill) {
    MIB = BuildMI(MBB, MI, DL, TII.get(CPU6::STK))
              .addReg(Run.First, killIfIncomingIsDead(MBB, Run.First))
              .addImm(Run.CountMinus1)
              .setMIFlag(MachineInstr::FrameSetup);
    for (MCRegister Extra : {Run.Extra1, Run.Extra2})
      if (Extra.isValid())
        MIB.addReg(Extra,
                   RegState::Implicit | killIfIncomingIsDead(MBB, Extra));
    return;
  }
  MIB = BuildMI(MBB, MI, DL, TII.get(CPU6::POP), Run.First)
            .addImm(Run.CountMinus1)
            .setMIFlag(MachineInstr::FrameDestroy);
  for (MCRegister Extra : {Run.Extra1, Run.Extra2})
    if (Extra.isValid())
      MIB.addReg(Extra, RegState::ImplicitDefine);
}

static void emitSaves(MachineBasicBlock &MBB, MachineBasicBlock::iterator MI,
                      ArrayRef<CalleeSavedInfo> CSI, bool IsSpill) {
  MachineFunction &MF = *MBB.getParent();
  unsigned Mask = savedRegMask(MF, CSI);
  StackRun Runs[2];
  unsigned N = runsFor(Mask, Runs);
  const TargetInstrInfo &TII = *MF.getSubtarget().getInstrInfo();
  DebugLoc DL = MBB.findDebugLoc(MI);
  // POP undoes STK, so the last push is popped first. Each BuildMI inserts
  // at MI, which is the terminator, and inserting the last run first leaves
  // that POP nearest the return.
  if (IsSpill) {
    for (unsigned I = 0; I < N; ++I)
      emitRun(MBB, MI, DL, TII, true, Runs[I]);
  } else {
    for (unsigned I = N; I-- > 0;)
      emitRun(MBB, MI, DL, TII, false, Runs[I]);
  }
}

bool CPU6FrameLowering::spillCalleeSavedRegisters(
    MachineBasicBlock &MBB, MachineBasicBlock::iterator MI,
    ArrayRef<CalleeSavedInfo> CSI, const TargetRegisterInfo *) const {
  emitSaves(MBB, MI, CSI, /*IsSpill=*/true);
  return true;
}

// A tail jump through a register these POPs reload becomes a call and a
// return: JSR (r) in front of the POPs, and RSR in place of the jump. That is
// the code of a call that is not a tail call. LowerCall makes an indirect
// tail call only when the arguments are in A and B and the result fits in A
// and B, so the POPs touch neither.
// Returns where the POPs go.
static MachineBasicBlock::iterator untailJump(MachineBasicBlock &MBB,
                                              MachineInstr &Jump,
                                              ArrayRef<CalleeSavedInfo> CSI,
                                              const TargetRegisterInfo &TRI) {
  Register R = Jump.getOperand(0).getReg();
  if (none_of(CSI, [&](const CalleeSavedInfo &I) {
        return TRI.regsOverlap(I.getReg(), R);
      }))
    return Jump.getIterator();
  MachineFunction &MF = *MBB.getParent();
  const TargetInstrInfo &TII = *MF.getSubtarget().getInstrInfo();
  MachineInstrBuilder Call =
      BuildMI(MBB, Jump, Jump.getDebugLoc(), TII.get(CPU6::JSR_5_0))
          .addReg(R, RegState::Kill);
  for (const MachineOperand &MO : Jump.implicit_operands())
    if (MO.isReg() && MO.isUse())
      Call.addReg(MO.getReg(), RegState::Implicit);
  Call.addRegMask(
      TRI.getCallPreservedMask(MF, MF.getFunction().getCallingConv()));
  MachineInstr *Ret =
      BuildMI(MBB, Jump, Jump.getDebugLoc(), TII.get(CPU6::RSR));
  Jump.eraseFromParent();
  return Ret->getIterator();
}

bool CPU6FrameLowering::restoreCalleeSavedRegisters(
    MachineBasicBlock &MBB, MachineBasicBlock::iterator MI,
    MutableArrayRef<CalleeSavedInfo> CSI,
    const TargetRegisterInfo *TRI) const {
  if (MI != MBB.end() && MI->getOpcode() == CPU6::TAILJMPr)
    MI = untailJump(MBB, *MI, CSI, *TRI);
  emitSaves(MBB, MI, CSI, /*IsSpill=*/false);
  return true;
}

static bool isIndexedBignum(unsigned Opc) {
  CPU6BignumMode Mode;
  return classifyCPU6Bignum(Opc, Mode) && isCPU6BignumIndexed(Mode);
}

// Outgoing argument bytes reserved in the frame. Computed here because PEI
// fills MaxCallFrameSize after it has asked whether scavenging is required.
static uint64_t reservedCallBytes(const MachineFunction &MF) {
  if (!MF.getSubtarget().getFrameLowering()->hasReservedCallFrame(MF))
    return 0;
  const TargetInstrInfo &TII = *MF.getSubtarget().getInstrInfo();
  unsigned Setup = TII.getCallFrameSetupOpcode();
  uint64_t Max = 0;
  for (const MachineBasicBlock &MBB : MF)
    for (const MachineInstr &MI : MBB)
      if (MI.getOpcode() == Setup)
        Max = std::max(Max, static_cast<uint64_t>(TII.getFrameSize(MI)));
  return Max;
}

// A byte access's displacement is a signed byte with no wider form. A word
// access is XFR, STR, or ADDimm and can name a slot anywhere in the frame.
static bool isByteFrameAccess(unsigned Opc) {
  const CPU6FrameAccess *FA = getCPU6FrameAccess(Opc);
  return FA && FA->IsByte;
}

// The slots byte accesses and indexed bignum operands name. Both have a
// signed-byte displacement. AnyBignum is set by any indexed bignum
// instruction, with or without a slot operand.
struct FrameAccessClasses {
  SmallSet<int, 16> Byte, Bignum;
  bool AnyBignum = false;
};

static FrameAccessClasses collectFrameAccessClasses(const MachineFunction &MF) {
  FrameAccessClasses C;
  for (const MachineBasicBlock &MBB : MF)
    for (const MachineInstr &MI : MBB) {
      bool Byte = isByteFrameAccess(MI.getOpcode());
      bool Bignum = isIndexedBignum(MI.getOpcode());
      C.AnyBignum |= Bignum;
      if (!Byte && !Bignum)
        continue;
      for (const MachineOperand &MO : MI.operands()) {
        if (!MO.isFI())
          continue;
        if (Byte)
          C.Byte.insert(MO.getIndex());
        if (Bignum)
          C.Bignum.insert(MO.getIndex());
      }
    }
  return C;
}

void CPU6FrameLowering::orderFrameObjects(
    const MachineFunction &MF, SmallVectorImpl<int> &ObjectsToAllocate) const {
  // The stack grows down and objects are allocated from the front of this
  // list, so the front sits furthest from the final S. LDAB and STAB cannot
  // name a slot more than 127 bytes from that S. Objects they use go last
  // and land nearest it. Indexed bignum operands have the same signed byte,
  // but a slot that does not fit is materialized, so they sit just outside
  // the byte objects and a big alloca stays at the front. The outgoing
  // argument area, if any, sits below them and uses part of the same field.
  // With a variable-sized object the slots are addressed from X, at the top
  // of the frame, so the byte objects go first instead and bignum objects
  // follow them. A slot in both sets stays with the byte objects: those have
  // no register-form fallback.
  FrameAccessClasses C = collectFrameAccessClasses(MF);
  const SmallSet<int, 16> &ByteObjs = C.Byte, &BignumObjs = C.Bignum;
  bool FromX = MF.getFrameInfo().hasVarSizedObjects();
  auto ByteAt = std::stable_partition(
      ObjectsToAllocate.begin(), ObjectsToAllocate.end(),
      [&](int FI) { return ByteObjs.count(FI) == FromX; });
  if (FromX) {
    // Byte objects are already at the front. Bignum objects come next.
    std::stable_partition(ByteAt, ObjectsToAllocate.end(),
                          [&](int FI) { return BignumObjs.count(FI); });
  } else {
    // Non-byte objects are at the front. Push bignum objects to the end of
    // that range, immediately before the byte objects.
    std::stable_partition(ObjectsToAllocate.begin(), ByteAt,
                          [&](int FI) { return !BignumObjs.count(FI); });
  }
}

bool CPU6FrameLowering::bignumIndexedFrameMayOverflow(
    const MachineFunction &MF) const {
  const MachineFrameInfo &MFI = MF.getFrameInfo();
  FrameAccessClasses C = collectFrameAccessClasses(MF);
  // A variable-sized object moves S, and every slot is an offset from X at
  // the top of the frame. That offset is not the near-S window this estimates.
  if (MFI.hasVarSizedObjects())
    return !C.Bignum.empty();
  if (!C.AnyBignum)
    return false;
  // Every slot either kind names has to fit near S with the call area.
  // Fixed objects sit above the incoming S and cannot be moved next to it.
  uint64_t Near = reservedCallBytes(MF);
  SmallSet<int, 32> Seen;
  for (const SmallSet<int, 16> *Set : {&C.Byte, &C.Bignum})
    for (int FI : *Set) {
      if (!Seen.insert(FI).second)
        continue;
      if (FI < 0)
        return true;
      Near += static_cast<uint64_t>(MFI.getObjectSize(FI));
    }
  return Near > 127;
}

void CPU6FrameLowering::processFunctionBeforeFrameFinalized(
    MachineFunction &MF, RegScavenger *RS) const {
  if (!RS)
    return;
  // RS is set only when bignumIndexedFrameMayOverflow is true. The slots are
  // ordinary spill objects so orderFrameObjects puts them with the far
  // objects. Registering them with the scavenger would pin them next to S.
  const TargetRegisterInfo *TRI = MF.getSubtarget().getRegisterInfo();
  const TargetRegisterClass *RC = &CPU6::GPRRegClass;
  MachineFrameInfo &MFI = MF.getFrameInfo();
  int A = MFI.CreateSpillStackObject(TRI->getSpillSize(*RC),
                                     TRI->getSpillAlign(*RC));
  int B = MFI.CreateSpillStackObject(TRI->getSpillSize(*RC),
                                     TRI->getSpillAlign(*RC));
  MF.getInfo<CPU6FunctionInfo>()->setBignumScratchSlots(A, B);
}
