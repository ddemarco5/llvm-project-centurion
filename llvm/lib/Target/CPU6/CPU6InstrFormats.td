//===-- CPU6InstrFormats.td - CPU6 instruction formats -----*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

// Instruction formats. A CPU6 instruction is 1 to 7 bytes: up to 3 for most
// forms, and more for the 0x46 bignum and 0x47 block operations.

// Generic Centurion instruction
class CenturionInst<dag outs, dag ins, string opstr, string argstr> : Instruction {
    let Namespace = "CPU6";

    dag OutOperandList = outs;
    dag InOperandList = ins;
    let AsmString = opstr # "\t" # argstr;
}


// A one byte instruction
class CenturionInst8<dag outs, dag ins, string opstr>
      : CenturionInst<outs, ins, opstr, ""> {

    field bits<8> Inst;

    let Size = 1;
}

// A two byte instruction
class CenturionInst16<dag outs, dag ins, string opstr, string argstr>
      : CenturionInst<outs, ins, opstr, argstr> {

    field bits<16> Inst;

    let Size = 2;
}

// And three byte instruction
class CenturionInst24<dag outs, dag ins, string opstr, string argstr>
      : CenturionInst<outs, ins, opstr, argstr> {

    field bits<24> Inst;

    let Size = 3;
}

// Four byte instruction. 5x literal ADD and XFR are an opcode, a
// register byte, and a big-endian imm16.
class CenturionInst32<dag outs, dag ins, string opstr, string argstr>
      : CenturionInst<outs, ins, opstr, argstr> {

    field bits<32> Inst;

    let Size = 4;
}

// An opcode, a register byte, and a big-endian word. The register byte is a
// high and a low nibble, usually a word register with a mode in its low bit;
// the word is an address, a literal, or a displacement. Users set Hi, Lo and
// Word from their operands.
class RRW32<bits<8> op, dag outs, dag ins, string opstr, string argstr>
      : CenturionInst32<outs, ins, opstr, argstr> {
    bits<4> Hi;
    bits<4> Lo;
    bits<16> Word;
    let Inst = {op, Hi, Lo, Word};
}

// Five-byte instruction. webCenREE's page and block-move tails use this
// width. The emitter writes Inst big-endian.
class CenturionInst40<dag outs, dag ins, string opstr, string argstr>
      : CenturionInst<outs, ins, opstr, argstr> {

    field bits<40> Inst;

    let Size = 5;
}

// Six-byte instruction. The emitter writes Inst big-endian.
class CenturionInst48<dag outs, dag ins, string opstr, string argstr>
      : CenturionInst<outs, ins, opstr, argstr> {

    field bits<48> Inst;

    let Size = 6;
}

// Seven-byte instruction. BIGNUM uses this for the 3-byte prefix plus
// two 2-byte operand tails. The emitter writes Inst big-endian.
class CenturionInst56<dag outs, dag ins, string opstr, string argstr>
      : CenturionInst<outs, ins, opstr, argstr> {

    field bits<56> Inst;

    let Size = 7;
}

class SingleArg16<bits<8> op, dag outs, dag ins, string opstr, string argstr>
      : CenturionInst16<outs, ins, opstr, argstr> {


    bits<8> argbyte;
    let Inst{15-8} = op;
    let Inst{7-0} = argbyte;
}

class SingleArg16DMA<bits<8> op, bits<4> sel, dag outs, dag ins, string opstr, string argstr>
      : CenturionInst16<outs, ins, opstr, argstr> {


    bits<4> argnib;
    let Inst{15-8} = op;
    let Inst{7-4} = argnib;
    let Inst{3-0} = sel;
}


// A 16 bit opcode, where the high and low nibble of our 2nd byte are the arguments
class SingleArg16HL<bits<8> op, dag outs, dag ins, string opstr, string argstr>
      : CenturionInst16<outs, ins, opstr, argstr> {


    bits<4> arghnibble;
    bits<4> arglnibble;
    let Inst{15-8} = op;
    let Inst{7-4} = arghnibble;
    let Inst{3-0} = arglnibble;
}

// A 16 bit opcode, where the high and low nibble of our 2nd byte are the arguments
class SingleArg16H<bits<8> op, dag outs, dag ins, string opstr, string argstr>
      : CenturionInst16<outs, ins, opstr, argstr> {


    bits<4> arghnibble;
    let Inst{15-8} = op;
    let Inst{7-4} = arghnibble;
}

// A 24 bit opcode with two 8 bit args
class DoubleArg24<bits<8> op, dag outs, dag ins, string opstr, string argstr>
      : CenturionInst24<outs, ins, opstr, argstr> {


    bits<8> arg1;
    bits<8> arg2;
    let Inst{23-16} = op;
    let Inst{15-8} = arg1;
    let Inst{7-0} = arg2;
}


//-----------  Memory  --------------//
// Memory reference instructions access an operand in addressable memory, as
// a byte (the low half of the register) or a word. The first byte is the
// opcode and the addressing mode M: a 4-bit opcode and 4-bit M for the
// accumulator loads and stores, a 5-bit opcode and 3-bit M for LDX, STX, JMP
// and JSR. These classes take that byte whole. Zero to two more bytes follow,
// depending on M (the mode table is in CPU6InstrInfo.td).

// The opcode byte and a byte operand: a literal or a PC-relative
// displacement.
class MemOp16<bits<8> op, dag outs, dag ins, string opstr, string argstr>
      : CenturionInst16<outs, ins, opstr, argstr> {
    bits<8> arg;
    let Inst = {op, arg};
}

// The opcode byte and a word operand: a literal or an address.
class MemOp24<bits<8> op, dag outs, dag ins, string opstr, string argstr>
      : CenturionInst24<outs, ins, opstr, argstr> {
    bits<16> arg;
    let Inst = {op, arg};
}

// M = 5: the second byte is the index register and m', the indexed mode.
class MemIdx16<bits<8> op, bits<4> mprime, dag outs, dag ins, string opstr,
               string argstr>
      : CenturionInst16<outs, ins, opstr, argstr> {
    bits<4> arg;
    let Inst = {op, arg, mprime};
}

// The same with a displacement byte after it.
class MemIdx24<bits<8> op, bits<4> mprime, dag outs, dag ins, string opstr,
               string argstr>
      : CenturionInst24<outs, ins, opstr, argstr> {
    bits<4> r;
    bits<8> arg;
    let Inst = {op, r, mprime, arg};
}

//-----------  Pseudos  --------------//
// An instruction that only exists before emission: expandPostRAPseudo or
// the frame code replaces it with real ones.
class CPU6Pseudo<dag outs, dag ins, string opstr, string argstr>
      : CenturionInst<outs, ins, opstr, argstr> {
    let isPseudo = 1;
    let isCodeGenOnly = 1;
    let hasSideEffects = 0;
}

// A pseudo that CPU6TargetLowering::EmitInstrWithCustomInserter expands
// into blocks and real instructions right after selection.
class CPU6CustomPseudo<dag outs, dag ins, string opstr, string argstr>
      : CPU6Pseudo<outs, ins, opstr, argstr> {
    let usesCustomInserter = 1;
}
