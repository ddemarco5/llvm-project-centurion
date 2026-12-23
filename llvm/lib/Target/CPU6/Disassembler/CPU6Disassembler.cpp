//===-- CPU6Disassembler.cpp - Disassemble CPU6 instructions ----*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This file implements the CPU6Disassembler class.
//
//===----------------------------------------------------------------------===//

#include "MCTargetDesc/CPU6MCTargetDesc.h"
#include "TargetInfo/CPU6TargetInfo.h"
#include "llvm/MC/MCContext.h"
#include "llvm/MC/MCDecoder.h"
#include "llvm/MC/MCDecoderOps.h"
#include "llvm/MC/MCDisassembler/MCDisassembler.h"
#include "llvm/MC/MCInst.h"
#include "llvm/MC/MCRegisterInfo.h"
#include "llvm/MC/MCSubtargetInfo.h"
#include "llvm/MC/TargetRegistry.h"
#include "llvm/Support/Debug.h"
#include "llvm/Support/Endian.h"
#include "llvm/Support/MathExtras.h"

using namespace llvm;
using namespace llvm::MCD;

#define DEBUG_TYPE "cpu6-disassembler"

typedef MCDisassembler::DecodeStatus DecodeStatus;

namespace {
class CPU6Disassembler : public MCDisassembler {

public:
  CPU6Disassembler(const MCSubtargetInfo &STI, MCContext &Ctx)
      : MCDisassembler(STI, Ctx) {}

  DecodeStatus getInstruction(MCInst &Instr, uint64_t &Size,
                              ArrayRef<uint8_t> Bytes, uint64_t Address,
                              raw_ostream &CStream) const override;
};
} // end anonymous namespace

static MCDisassembler *createCPU6Disassembler(const Target &T,
                                              const MCSubtargetInfo &STI,
                                              MCContext &Ctx) {
  return new CPU6Disassembler(STI, Ctx);
}

extern "C" LLVM_EXTERNAL_VISIBILITY void LLVMInitializeCPU6Disassembler() {
  // Register the disassembler for each target.
  TargetRegistry::RegisterMCDisassembler(getTheCPU6Target(),
                                         createCPU6Disassembler);
}

// The register field: even numbers are the word registers, and within the
// byte registers an even number is the high byte and the odd number after it
// the low byte of the same word.
static const MCPhysReg WordRegs[] = {CPU6::rA, CPU6::rB, CPU6::rX, CPU6::rY,
                                     CPU6::rZ, CPU6::rS, CPU6::rC, CPU6::rP};
static const MCPhysReg ByteRegs[] = {
    CPU6::rAU, CPU6::rAL, CPU6::rBU, CPU6::rBL, CPU6::rXU, CPU6::rXL,
    CPU6::rYU, CPU6::rYL, CPU6::rZU, CPU6::rZL, CPU6::rSU, CPU6::rSL,
    CPU6::rCU, CPU6::rCL, CPU6::rPU, CPU6::rPL};

static DecodeStatus DecodeGPRRegisterClass(MCInst &Inst, uint64_t RegNo,
                                           uint64_t Address,
                                           const MCDisassembler *Decoder) {
  if (RegNo > 14 || RegNo % 2)
    return MCDisassembler::Fail;
  Inst.addOperand(MCOperand::createReg(WordRegs[RegNo / 2]));
  return MCDisassembler::Success;
}

// GPRNoA: a word register other than A. Number 0 in that field is the
// absolute form, which decodes as a separate instruction.
static DecodeStatus DecodeGPRNoARegisterClass(MCInst &Inst, uint64_t RegNo,
                                              uint64_t Address,
                                              const MCDisassembler *Decoder) {
  if (RegNo == 0)
    return MCDisassembler::Fail;
  return DecodeGPRRegisterClass(Inst, RegNo, Address, Decoder);
}

// GPRlo: the low bytes only, the odd numbers.
static DecodeStatus DecodeGPRloRegisterClass(MCInst &Inst, uint64_t RegNo,
                                             uint64_t Address,
                                             const MCDisassembler *Decoder) {
  if (RegNo > 15 || RegNo % 2 == 0)
    return MCDisassembler::Fail;
  Inst.addOperand(MCOperand::createReg(ByteRegs[RegNo]));
  return MCDisassembler::Success;
}

// The low byte of a register pair, from either number of the pair: SMN and RMN
// ignore the field's low bit.
static DecodeStatus decodeLowHalf(MCInst &Inst, uint64_t RegNo,
                                  uint64_t Address,
                                  const MCDisassembler *Decoder) {
  return DecodeGPRloRegisterClass(Inst, RegNo | 1, Address, Decoder);
}

static DecodeStatus DecodeGPRBRegisterClass(MCInst &Inst, uint64_t RegNo,
                                            uint64_t Address,
                                            const MCDisassembler *Decoder) {
  if (RegNo > 15)
    return MCDisassembler::Fail;
  Inst.addOperand(MCOperand::createReg(ByteRegs[RegNo]));
  return MCDisassembler::Success;
}

template <unsigned N>
static DecodeStatus decodeUImmOperand(MCInst &Inst, uint64_t Imm,
                                      int64_t Address,
                                      const MCDisassembler *Decoder) {
  assert(isUInt<N>(Imm) && "Invalid immediate");
  Inst.addOperand(MCOperand::createImm(Imm));
  return MCDisassembler::Success;
}

template <
    unsigned N> // unsigned N because this is the bit size we're looking for
static DecodeStatus decodeSImmOperand(MCInst &Inst, int64_t Imm,
                                      int64_t Address,
                                      const MCDisassembler *Decoder) {

  // We're asserting against Uint here because it gets parsed as unsigned data
  // and passed to us
  assert(isUInt<N>(Imm) && "Invalid immediate");
  // Turn that unsigned value into a signed one with an llvm math helper
  // function
  Inst.addOperand(MCOperand::createImm(SignExtend64<N>(Imm)));
  return MCDisassembler::Success;
}

#include "CPU6GenDisassemblerTables.inc"

// An instruction is 1 to 7 bytes, and the first byte does not give the
// length: one opcode can have a short and a long form. So try the tables from
// shortest to longest, each only while that many bytes remain. The word for
// the N-byte table is the first N bytes, big-endian. A byte that starts no
// known encoding, or an encoding cut short by the end of the input, fails
// with Size 1, so the caller skips that byte and resynchronises.
DecodeStatus CPU6Disassembler::getInstruction(MCInst &MI, uint64_t &Size,
                                              ArrayRef<uint8_t> Bytes,
                                              uint64_t Address,
                                              raw_ostream &CS) const {
  static const uint8_t *const Tables[] = {
      DecoderTable8,  DecoderTable16, DecoderTable24, DecoderTable32,
      DecoderTable40, DecoderTable48, DecoderTable56};
  uint64_t Insn = 0;
  for (size_t N = 1; N <= std::size(Tables) && N <= Bytes.size(); ++N) {
    Insn = (Insn << 8) | Bytes[N - 1];
    DecodeStatus Result =
        decodeInstruction(Tables[N - 1], MI, Insn, Address, this, STI);
    if (Result != MCDisassembler::Fail) {
      Size = N;
      return Result;
    }
  }
  Size = 1;
  return MCDisassembler::Fail;
}
