//===-- CPU6CodeGenPassBuilder.cpp - CPU6 code gen pipeline -----*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// The code generation pipeline for the new pass manager, which llc uses
// with -enable-new-pm (the default is CPU6PassConfig in
// CPU6TargetMachine.cpp). The base builder runs IR legalization, register
// allocation, and prologue insertion. This file adds the target passes:
// atomic expansion, instruction selection, instruction shrinking, branch
// relaxation, and the assembly printer. The output is the same as the legacy
// pipeline's, except that the machine outliner has no new-PM port yet
// (MachineOutlinerPass is a dummy), so nothing is outlined.

#include "CPU6.h"
#include "CPU6AsmPrinter.h"
#include "CPU6TargetMachine.h"
#include "llvm/CodeGen/AtomicExpand.h"
#include "llvm/CodeGen/BranchRelaxation.h"
#include "llvm/MC/MCStreamer.h"
#include "llvm/Passes/CodeGenPassBuilder.h"
#include "llvm/Passes/PassBuilder.h"
#include "llvm/Target/CGPassBuilderOption.h"

using namespace llvm;

namespace {

class CPU6CodeGenPassBuilder
    : public CodeGenPassBuilder<CPU6CodeGenPassBuilder, CPU6TargetMachine> {
  using Base = CodeGenPassBuilder<CPU6CodeGenPassBuilder, CPU6TargetMachine>;

public:
  explicit CPU6CodeGenPassBuilder(CPU6TargetMachine &TM,
                                  const CGPassBuilderOption &Opts,
                                  PassInstrumentationCallbacks *PIC)
      : CodeGenPassBuilder(TM, Opts, PIC) {}

  void addIRPasses(PassManagerWrapper &PMW) const;
  Error addInstSelector(PassManagerWrapper &PMW) const;
  void addPreEmitPass(PassManagerWrapper &PMW) const;
  void addAsmPrinterBegin(PassManagerWrapper &PMW) const;
  void addAsmPrinter(PassManagerWrapper &PMW) const;
  void addAsmPrinterEnd(PassManagerWrapper &PMW) const;
};

// No atomic instruction is legal (max size 0). This pass turns every atomic
// into an __atomic_* libcall before instruction selection sees it.
void CPU6CodeGenPassBuilder::addIRPasses(PassManagerWrapper &PMW) const {
  addFunctionPass(AtomicExpandPass(TM), PMW);
  Base::addIRPasses(PMW);
}

Error CPU6CodeGenPassBuilder::addInstSelector(PassManagerWrapper &PMW) const {
  addMachineFunctionPass(CPU6ISelDAGToDAGPass(TM, getOptLevel()), PMW);
  return Error::success();
}

// The shrinking pass settles the two-byte forms first. Then a short branch
// or JMP (PC),b that cannot reach its block is rewritten, once block sizes
// are final.
void CPU6CodeGenPassBuilder::addPreEmitPass(PassManagerWrapper &PMW) const {
  addMachineFunctionPass(CPU6ShrinkInstrsPass(), PMW);
  addMachineFunctionPass(BranchRelaxationPass(), PMW);
}

void CPU6CodeGenPassBuilder::addAsmPrinterBegin(PassManagerWrapper &PMW) const {
  addModulePass(CPU6AsmPrinterBeginPass(), PMW, /*Force=*/true);
}

void CPU6CodeGenPassBuilder::addAsmPrinter(PassManagerWrapper &PMW) const {
  addMachineFunctionPass(CPU6AsmPrinterPass(), PMW);
}

void CPU6CodeGenPassBuilder::addAsmPrinterEnd(PassManagerWrapper &PMW) const {
  addModulePass(CPU6AsmPrinterEndPass(), PMW, /*Force=*/true);
}

} // namespace

void CPU6TargetMachine::registerPassBuilderCallbacks(PassBuilder &PB){
#define GET_PASS_REGISTRY "CPU6PassRegistry.def"
#include "llvm/Passes/TargetPassRegistry.inc"
}

Error CPU6TargetMachine::buildCodeGenPipeline(
    ModulePassManager &MPM, ModuleAnalysisManager &MAM, raw_pwrite_stream &Out,
    raw_pwrite_stream *DwoOut, CodeGenFileType FileType,
    const CGPassBuilderOption &Opt, MCContext &Ctx,
    PassInstrumentationCallbacks *PIC) {
  CPU6CodeGenPassBuilder CGPB(*this, Opt, PIC);
  return CGPB.buildPipeline(MPM, MAM, Out, DwoOut, FileType, Ctx);
}
