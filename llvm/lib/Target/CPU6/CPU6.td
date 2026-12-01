//===-- CPU6.td - CPU6 target description ------------------*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

include "llvm/Target/Target.td"
include "llvm/TableGen/SearchableTable.td"

// Register file description
include "CPU6RegisterInfo.td"

// Which registers carry arguments and results.
include "CPU6CallingConv.td"

// For subtargets
include "CPU6Devices.td"

// Instruction description
include "CPU6InstrInfo.td"

// Patterns that map SelectionDAG nodes onto the instructions above.
include "CPU6InstrPatterns.td"
// Every instruction states hasSideEffects, mayLoad, and mayStore, or a
// pattern implies them; TableGen does not guess.
def CPU6InstrInfo : InstrInfo {
  let guessInstructionProperties = 0;
}


// Assembly Printers
def CPU6AsmWriter : AsmWriter {
    string AsmWriterClassName = "InstPrinter";
    bit isMCAsmWriter = 1;
    // The compress emitter (CompressPat) requires it.
    bit PassSubtarget = 1;
}

// Assembly Parsers
def CPU6AsmParser : AsmParser {
  let ShouldEmitMatchRegisterName = 1;
}


// Target Declaration
def CPU6 : Target {
  let InstructionSet = CPU6InstrInfo;
  let AssemblyWriters = [CPU6AsmWriter];
  let AssemblyParsers = [CPU6AsmParser];
}

// LLVM 23 requires every target to remap standard pseudos that use
// PointerLikeRegClass onto a concrete register class. CPU6 pointers are
// 16-bit GPRs. These are not new CPU6 instructions.
defm : RemapAllTargetPseudoPointerOperands<GPR>;