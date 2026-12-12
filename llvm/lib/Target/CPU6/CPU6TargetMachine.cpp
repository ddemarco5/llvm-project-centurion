//===-- CPU6TargetMachine.cpp - Define TargetMachine for CPU6 ---*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// The CPU6 TargetMachine. llc and clang use the legacy pass manager by
// default, through CPU6PassConfig below: atomic expansion, the instruction
// selector, instruction shrinking, and branch relaxation.
// CPU6CodeGenPassBuilder.cpp adds the same passes for the new pass manager
// (llc -enable-new-pm).

#include "CPU6TargetMachine.h"
#include "CPU6.h"
#include "CPU6MachineFunctionInfo.h"
#include "CPU6TargetTransformInfo.h"
#include "TargetInfo/CPU6TargetInfo.h"
#include "llvm/CodeGen/Passes.h"
#include "llvm/CodeGen/TargetLoweringObjectFileImpl.h"
#include "llvm/CodeGen/TargetPassConfig.h"
#include "llvm/MC/TargetRegistry.h"

using namespace llvm;

static Reloc::Model getEffectiveRelocModel(std::optional<Reloc::Model> RM) {
  return RM.value_or(Reloc::Static);
}

namespace {
// Instructions have no alignment, so .text starts byte-aligned and a link
// leaves no zero bytes (HLT) between one object's code and the next. The
// MCObjectFileInfo registered for llvm-mc does the same.
class CPU6ELFTargetObjectFile : public TargetLoweringObjectFileELF {
  unsigned getTextSectionAlignment() const override { return 1; }
};
} // namespace

CPU6TargetMachine::CPU6TargetMachine(const Target &T, const Triple &TT,
                                     StringRef CPU, StringRef FS,
                                     const TargetOptions &Options,
                                     std::optional<Reloc::Model> RM,
                                     std::optional<CodeModel::Model> CM,
                                     CodeGenOptLevel OL, bool)
    : CodeGenTargetMachineImpl(T, TT.computeDataLayout(), TT, CPU, FS, Options,
                               getEffectiveRelocModel(RM),
                               getEffectiveCodeModel(CM, CodeModel::Small), OL),
      TLOF(std::make_unique<CPU6ELFTargetObjectFile>()),
      Subtarget(TT, CPU, FS, *this) {
  initAsmInfo();
  // JSR is 3 bytes and RSR is 1. Outlining wins on size and loses a call,
  // so the default is minsize functions. -enable-machine-outliner=always
  // still outlines every function.
  setMachineOutliner(true);
  setSupportsDefaultOutlining(true);
}

TargetTransformInfo
CPU6TargetMachine::getTargetTransformInfo(const Function &F) const {
  return TargetTransformInfo(std::make_unique<CPU6TTIImpl>(this, F));
}

namespace {

class CPU6PassConfig : public TargetPassConfig {
public:
  CPU6PassConfig(CPU6TargetMachine &TM, PassManagerBase &PM)
      : TargetPassConfig(TM, PM) {}

  CPU6TargetMachine &getCPU6TargetMachine() const {
    return getTM<CPU6TargetMachine>();
  }

  void addIRPasses() override;
  bool addInstSelector() override;
  void addPreEmitPass() override;
};

} // namespace

TargetPassConfig *CPU6TargetMachine::createPassConfig(PassManagerBase &PM) {
  return new CPU6PassConfig(*this, PM);
}

MachineFunctionInfo *CPU6TargetMachine::createMachineFunctionInfo(
    BumpPtrAllocator &Allocator, const Function &F,
    const TargetSubtargetInfo *STI) const {
  return CPU6FunctionInfo::create<CPU6FunctionInfo>(Allocator, F, STI);
}

void CPU6PassConfig::addIRPasses() {
  // Same libcall expansion as CPU6CodeGenPassBuilder::addIRPasses.
  addPass(createAtomicExpandLegacyPass());
  TargetPassConfig::addIRPasses();
}

bool CPU6PassConfig::addInstSelector() {
  addPass(createCPU6ISelDag(getCPU6TargetMachine(), getOptLevel()));
  return false;
}

// Same order as CPU6CodeGenPassBuilder::addPreEmitPass.
void CPU6PassConfig::addPreEmitPass() {
  addPass(createCPU6ShrinkInstrsPass());
  addPass(&BranchRelaxationPassID);
}

extern "C" LLVM_EXTERNAL_VISIBILITY void LLVMInitializeCPU6Target() {
  RegisterTargetMachine<CPU6TargetMachine> X(getTheCPU6Target());
  PassRegistry &PR = *PassRegistry::getPassRegistry();
  initializeCPU6AsmPrinterPass(PR);
  initializeCPU6DAGToDAGISelLegacyPass(PR);
  initializeCPU6ShrinkInstrsLegacyPass(PR);
}
