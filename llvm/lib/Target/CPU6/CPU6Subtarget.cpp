//===-- CPU6Subtarget.cpp - CPU6 Subtarget Information ----------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "CPU6Subtarget.h"
#include "MCTargetDesc/CPU6MCTargetDesc.h"

// The generated ParseSubtargetFeatures logs under DEBUG_TYPE.
#define DEBUG_TYPE "cpu6-subtarget"

#define GET_SUBTARGETINFO_TARGET_DESC
#define GET_SUBTARGETINFO_CTOR
#include "CPU6GenSubtargetInfo.inc"

using namespace llvm;

CPU6Subtarget &CPU6Subtarget::initializeSubtargetDependencies(StringRef CPU,
                                                              StringRef FS) {
  StringRef CPUName = getCPU6ProcessorName(CPU);
  ParseSubtargetFeatures(CPUName, /*TuneCPU=*/CPUName, FS);
  return *this;
}

CPU6Subtarget::CPU6Subtarget(const Triple &TT, StringRef CPU, StringRef FS,
                             const TargetMachine &TM)
    : CPU6GenSubtargetInfo(TT, getCPU6ProcessorName(CPU),
                           /*TuneCPU=*/getCPU6ProcessorName(CPU), FS),
      InstrInfo(initializeSubtargetDependencies(CPU, FS)), FrameLowering(),
      TLInfo(TM, *this) {}

CPU6Subtarget::~CPU6Subtarget() = default;

// The generic scheduler, bottom-up with its default policy, orders each
// block to keep fewer values live. Order alone does not change CPU6's cycle
// count (one microcoded instruction at a time, no pipeline), but a value that
// need not be spilled saves a stack store and reload.
bool CPU6Subtarget::enableMachineScheduler() const { return true; }
