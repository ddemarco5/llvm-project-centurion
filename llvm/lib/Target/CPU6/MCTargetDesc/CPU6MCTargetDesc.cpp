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
#include "llvm/MC/MCInstrInfo.h"
#include "llvm/MC/MCObjectFileInfo.h"
#include "llvm/MC/MCRegisterInfo.h"
#include "llvm/MC/MCSubtargetInfo.h"
#include "llvm/MC/TargetRegistry.h"
#include "llvm/Support/ErrorHandling.h"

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
  }
}