//===-- CPU6MCTargetDesc.cpp - CPU6 target descriptions ---------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
///
/// This file provides CPU6-specific target descriptions.
///
//===----------------------------------------------------------------------===//

#include "CPU6MCTargetDesc.h"
#include "CPU6InstPrinter.h"
#include "CPU6MCAsmInfo.h"
#include "TargetInfo/CPU6TargetInfo.h"
#include "llvm/MC/MCAsmInfo.h"
#include "llvm/MC/MCInst.h"
#include "llvm/MC/MCInstrAnalysis.h"
#include "llvm/MC/MCInstrInfo.h"
#include "llvm/MC/MCObjectFileInfo.h"
#include "llvm/MC/MCRegisterInfo.h"
#include "llvm/MC/MCSubtargetInfo.h"
#include "llvm/MC/TargetRegistry.h"
#include "llvm/Support/ErrorHandling.h"
#include "llvm/Support/MathExtras.h"

#define GET_INSTRINFO_MC_DESC
#include "CPU6GenInstrInfo.inc"

#define GET_REGINFO_MC_DESC
#include "CPU6GenRegisterInfo.inc"

#define GET_SUBTARGETINFO_MC_DESC
#include "CPU6GenSubtargetInfo.inc"

using namespace llvm;

static MCInstrInfo *createCPU6MCInstrInfo() {
  MCInstrInfo *X = new MCInstrInfo();
  InitCPU6MCInstrInfo(X);
  return X;
}

// The return-address register, the CIE's return-address column. JSR puts the
// return address in X (see CPU6RegisterInfo's constructor, which CodeGen
// uses)
static MCRegisterInfo *createCPU6MCRegisterInfo(const Triple &TT) {
  MCRegisterInfo *X = new MCRegisterInfo();
  InitCPU6MCRegisterInfo(X, CPU6::rX);
  return X;
}

StringRef llvm::getCPU6ProcessorName(StringRef CPU) {
  if (CPU.empty() || CPU.equals_insensitive("cpu6"))
    return "CPU6";
  return CPU;
}

static MCSubtargetInfo *createCPU6MCSubtargetInfo(const Triple &TT,
                                                  StringRef CPU, StringRef FS) {
  StringRef CPUName = getCPU6ProcessorName(CPU);
  return createCPU6MCSubtargetInfoImpl(TT, CPUName, CPUName, FS);
}

static MCAsmInfo *createCPU6MCAsmInfo(const MCRegisterInfo &MRI,
                                      const Triple &TT,
                                      const MCTargetOptions &Options) {
  return new CPU6MCAsmInfo(TT, Options);
}

namespace {
// Instructions have no alignment, so .text starts byte-aligned (llvm-mc).
// CPU6TargetMachine's object file lowering does the same for compiled code.
class CPU6MCObjectFileInfo : public MCObjectFileInfo {
  unsigned getTextSectionAlignment() const override { return 1; }
};
} // namespace

static MCObjectFileInfo *createCPU6MCObjectFileInfo(MCContext &Ctx, bool PIC,
                                                    bool LargeCodeModel) {
  MCObjectFileInfo *MOFI = new CPU6MCObjectFileInfo();
  MOFI->initMCObjectFileInfo(Ctx, PIC, LargeCodeModel);
  return MOFI;
}

bool llvm::isCPU6PCRelJump(const MCInstrDesc &Desc) {
  unsigned Opc = Desc.getOpcode();
  return Desc.isConditionalBranch() || Opc == CPU6::JMP_3 ||
         Opc == CPU6::JSR_3;
}

namespace {
// What llvm-objdump asks of a decoded instruction: where a jump or call
// goes, and which address a PC-relative data reference uses. It prints the
// symbol at that address after the instruction.
class CPU6MCInstrAnalysis : public MCInstrAnalysis {
public:
  explicit CPU6MCInstrAnalysis(const MCInstrInfo *Info)
      : MCInstrAnalysis(Info) {}

  bool evaluateBranch(const MCInst &Inst, uint64_t Addr, uint64_t Size,
                      uint64_t &Target) const override {
    unsigned Opc = Inst.getOpcode();
    if (Opc == CPU6::JMP_1 || Opc == CPU6::JSR_1) {
      const MCOperand &MO = Inst.getOperand(0);
      if (!MO.isImm())
        return false;
      Target = MO.getImm() & 0xFFFF;
      return true;
    }
    return isCPU6PCRelJump(Info->get(Opc)) &&
           evaluatePCRel(Inst, Addr, Size, Target);
  }

  // A PC-relative load or store, or the pointer a ((PC),b) form reads.
  // Absolute addresses are left out: objdump would name the nearest symbol
  // below even a device register, and the operand already shows the address.
  std::optional<uint64_t>
  evaluateMemoryOperandAddress(const MCInst &Inst, const MCSubtargetInfo *STI,
                               uint64_t Addr, uint64_t Size) const override {
    uint64_t Target;
    if (isCPU6PCRelJump(Info->get(Inst.getOpcode())) ||
        !evaluatePCRel(Inst, Addr, Size, Target))
      return std::nullopt;
    return Target;
  }

private:
  // The byte is signed and counts from the end of the instruction.
  bool evaluatePCRel(const MCInst &Inst, uint64_t Addr, uint64_t Size,
                     uint64_t &Target) const {
    const MCInstrDesc &Desc = Info->get(Inst.getOpcode());
    for (unsigned I = 0, E = Desc.getNumOperands(); I != E; ++I) {
      if (Desc.operands()[I].OperandType != MCOI::OPERAND_PCREL)
        continue;
      const MCOperand &MO = Inst.getOperand(I);
      if (!MO.isImm())
        return false;
      Target = (Addr + Size + SignExtend64<8>(MO.getImm())) & 0xFFFF;
      return true;
    }
    return false;
  }
};
} // namespace

static MCInstrAnalysis *createCPU6MCInstrAnalysis(const MCInstrInfo *Info) {
  return new CPU6MCInstrAnalysis(Info);
}

static MCInstPrinter *createCPU6MCInstPrinter(const Triple &T,
                                              unsigned SyntaxVariant,
                                              const MCAsmInfo &MAI,
                                              const MCInstrInfo &MII,
                                              const MCRegisterInfo &MRI) {
  return new CPU6InstPrinter(MAI, MII, MRI);
}

extern "C" LLVM_EXTERNAL_VISIBILITY void LLVMInitializeCPU6TargetMC() {
  for (Target *T : {&getTheCPU6Target()}) { // Can put more targets here in the
                                            // future if needed
    TargetRegistry::RegisterMCAsmInfo(*T, createCPU6MCAsmInfo);
    TargetRegistry::RegisterMCObjectFileInfo(*T, createCPU6MCObjectFileInfo);
    TargetRegistry::RegisterMCInstrInfo(*T, createCPU6MCInstrInfo);
    TargetRegistry::RegisterMCRegInfo(*T, createCPU6MCRegisterInfo);
    TargetRegistry::RegisterMCSubtargetInfo(*T, createCPU6MCSubtargetInfo);
    TargetRegistry::RegisterMCAsmBackend(*T, createCPU6AsmBackend);
    TargetRegistry::RegisterMCCodeEmitter(*T, createCPU6MCCodeEmitter);
    TargetRegistry::RegisterMCInstPrinter(*T, createCPU6MCInstPrinter);
    TargetRegistry::RegisterMCInstrAnalysis(*T, createCPU6MCInstrAnalysis);
  }
}