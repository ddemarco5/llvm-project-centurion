//===-- CPU6MCTargetDesc.h - CPU6 target descriptions -----------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This file provides CPU6 specific target descriptions.
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_LIB_TARGET_CPU6_MCTARGETDESC_CPU6MCTARGETDESC_H
#define LLVM_LIB_TARGET_CPU6_MCTARGETDESC_CPU6MCTARGETDESC_H

#include "llvm/ADT/StringRef.h"
#include "llvm/MC/MCTargetOptions.h"
#include "llvm/Support/DataTypes.h"
#include <memory>

namespace llvm {
class MCAsmBackend;
class MCCodeEmitter;
class MCContext;
class MCInstrDesc;
class MCInstrInfo;
class MCObjectTargetWriter;
class MCRegisterInfo;
class MCSubtargetInfo;
class Target;

MCCodeEmitter *createCPU6MCCodeEmitter(const MCInstrInfo &MCII, MCContext &Ctx);

MCAsmBackend *createCPU6AsmBackend(const Target &T, const MCSubtargetInfo &STI,
                                   const MCRegisterInfo &MRI,
                                   const MCTargetOptions &Options);

std::unique_ptr<MCObjectTargetWriter> createCPU6ELFObjectWriter(uint8_t OSABI);

// The only processor in CPU6Devices.td is "CPU6". An empty CPU, and the
// "cpu6" spelling Clang and llc accept, both mean that processor. The
// subtarget constructors look the name up, so they have to see "CPU6".
StringRef getCPU6ProcessorName(StringRef CPU);

// Whether the instruction's PC-relative byte locates the place it jumps to:
// a conditional branch, JMP (PC),b or JSR (PC),b. The ((PC),b) forms read
// their target from that place instead, so it is a data address for them.
bool isCPU6PCRelJump(const MCInstrDesc &Desc);
} // namespace llvm

// Defines symbolic names for CPU6 registers.
#define GET_REGINFO_ENUM
#include "CPU6GenRegisterInfo.inc"

// Defines symbolic names for CPU6 instructions.
#define GET_INSTRINFO_ENUM
#include "CPU6GenInstrInfo.inc"

// LLVM requires at least one subtarget
#define GET_SUBTARGETINFO_ENUM
#include "CPU6GenSubtargetInfo.inc"

#endif