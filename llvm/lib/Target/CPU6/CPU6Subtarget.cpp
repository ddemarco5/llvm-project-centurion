//===-- CPU6Subtarget.cpp - CPU6 Subtarget Information ----------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "CPU6Subtarget.h"
#include "MCTargetDesc/CPU6MCTargetDesc.h"
#include "llvm/CodeGen/LibcallLoweringInfo.h"

// The generated ParseSubtargetFeatures logs under DEBUG_TYPE.
#define DEBUG_TYPE "cpu6-subtarget"

#define GET_SUBTARGETINFO_TARGET_DESC
#define GET_SUBTARGETINFO_CTOR
#include "CPU6GenSubtargetInfo.inc"

using namespace llvm;

// The only processor in CPU6Devices.td is "CPU6". An empty -mcpu, and the
// "cpu6" spelling Clang accepts, both mean that processor. The base
// constructor looks the name up before this runs, so it has to see "CPU6".
static StringRef getCPU6ProcessorName(StringRef CPU) {
  if (CPU.empty() || CPU.equals_insensitive("cpu6"))
    return "CPU6";
  return CPU;
}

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

// memcpy, memmove, and memset are part of the CPU6 runtime libcall set.
// Naming them here keeps PreISelIntrinsicLowering from rewriting them as IR
// loops, so they reach CPU6SelectionDAGInfo, which expands them inline. No
// call to these three symbols is emitted. Soft-float operations use the
// other calls in that set.
//
// Wide shifts and signed multiply, divide, and remainder are lowered to
// WSHIFTn or 0x46. A libcall for those would be the routine the legalizer is
// building. Unsigned divide has no 0x46 opcode (D is signed), so UDIV_I64
// and UREM_I64 stay libcalls. Float-to-i64 conversions are libcalls too:
// the four-word result fits in A, B, Y, and Z, and the compiler_rt bodies
// are integer shifts rather than another fptosi.
void CPU6Subtarget::initLibcallLoweringInfo(LibcallLoweringInfo &Info) const {
  Info.setLibcallImpl(RTLIB::MEMCPY, RTLIB::impl_memcpy);
  Info.setLibcallImpl(RTLIB::MEMMOVE, RTLIB::impl_memmove);
  Info.setLibcallImpl(RTLIB::MEMSET, RTLIB::impl_memset);

  for (RTLIB::Libcall LC :
       {RTLIB::SHL_I64, RTLIB::SRL_I64, RTLIB::SRA_I64, RTLIB::MUL_I64,
        RTLIB::SDIV_I32, RTLIB::SREM_I32, RTLIB::SDIV_I64, RTLIB::SREM_I64,
        RTLIB::MUL_I128, RTLIB::SDIV_I128, RTLIB::SREM_I128, RTLIB::NEG_I64,
        RTLIB::MULO_I64})
    Info.setLibcallImpl(LC, RTLIB::Unsupported);
}
