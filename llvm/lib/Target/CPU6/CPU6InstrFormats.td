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

// Instruction: <|opcode|>
// opcode = 8 bits
//------------------------------------//
// The whole instruction is the opcode: the control ops, the one-byte
// accumulator and A-to-register forms, and the register-direct loads and
// stores. Each def states its registers and whether it has side effects.
class OneByteOp<bits<8> opcode, string opstr>
        : CenturionInst8<(outs), (ins), opstr> {
    let Inst{7-0} = opcode;
    let mayLoad = 0;
    let mayStore = 0;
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
// depending on M (the mode table is in CPU6InstrMemory.td).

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

// The direct and indexed modes of one opcode: M 1-5 and every m'. Base is
// the opcode byte with M = 0. A direct mode reads or writes the operand as
// the instruction does (isLoad, isStore); an indirect one (M 2 and 4, m' 4-6
// and C-E) also reads the pointer first. indBr marks the forms whose target
// comes from a register or memory as indirect branches, for JMP.
// A post-increment or pre-decrement m' (the _I and _D forms) also writes the
// register back, as $wb tied to it.
multiclass MemModes<int base, string name, bit isLoad, bit isStore,
                    bit indBr = 0> {
  defvar M5 = !add(base, 5);
  let mayLoad = isLoad, mayStore = isStore in {
    def _1 : MemOp24<!add(base, 1), (outs), (ins abs16:$arg), name,
                     "(${arg})">;
    def _3 : MemOp16<!add(base, 3), (outs), (ins pcoff8:$arg), name,
                     "(PC),$arg">;
    let isIndirectBranch = indBr in {
      def _5_0 : MemIdx16<M5, 0x0, (outs), (ins GPR:$arg), name, "(${arg})">;
      let Constraints = "$wb = $arg" in {
        def _5_1 : MemIdx16<M5, 0x1, (outs GPR:$wb), (ins GPR:$arg),
                            name # "_I", "(${arg})">;
        def _5_2 : MemIdx16<M5, 0x2, (outs GPR:$wb), (ins GPR:$arg),
                            name # "_D", "(${arg})">;
      }
      def _5_8 : MemIdx24<M5, 0x8, (outs), (ins GPR:$r, i8imm:$arg), name,
                          "(${r}),$arg">;
      let Constraints = "$wb = $r" in {
        def _5_9 : MemIdx24<M5, 0x9, (outs GPR:$wb), (ins GPR:$r, i8imm:$arg),
                            name # "_I", "(${r}),$arg">;
        def _5_A : MemIdx24<M5, 0xA, (outs GPR:$wb), (ins GPR:$r, i8imm:$arg),
                            name # "_D", "(${r}),$arg">;
      }
    }
  }
  let mayLoad = 1, mayStore = isStore, isIndirectBranch = indBr in {
    def _2 : MemOp24<!add(base, 2), (outs), (ins abs16:$arg), name,
                     "((${arg}))">;
    def _4 : MemOp16<!add(base, 4), (outs), (ins pcoff8:$arg), name,
                     "((PC),${arg})">;
    def _5_4 : MemIdx16<M5, 0x4, (outs), (ins GPR:$arg), name, "((${arg}))">;
    let Constraints = "$wb = $arg" in {
      def _5_5 : MemIdx16<M5, 0x5, (outs GPR:$wb), (ins GPR:$arg),
                          name # "_I", "((${arg}))">;
      def _5_6 : MemIdx16<M5, 0x6, (outs GPR:$wb), (ins GPR:$arg),
                          name # "_D", "((${arg}))">;
    }
    def _5_C : MemIdx24<M5, 0xC, (outs), (ins GPR:$r, i8imm:$arg), name,
                        "((${r})),$arg">;
    let Constraints = "$wb = $r" in {
      def _5_D : MemIdx24<M5, 0xD, (outs GPR:$wb), (ins GPR:$r, i8imm:$arg),
                          name # "_I", "((${r})),$arg">;
      def _5_E : MemIdx24<M5, 0xE, (outs GPR:$wb), (ins GPR:$r, i8imm:$arg),
                          name # "_D", "((${r})),$arg">;
    }
  }
}

//-----------  Extended-mode operands  --------------//
// These groups share one layout: the opcode, a selector nibble, a mode nibble
// (source mode times 4 plus destination mode), then the source tail and the
// destination tail. 0x47 puts count-1 between the mode byte and the tails;
// 0x46 puts its lengths before the selector. webCenREE ex_decode /
// decode_exmode:
//   mode 0  A    a big-endian 16-bit address.
//   mode 1  X    an index byte and a displacement. The index byte is the
//                register in bits 7-5 and, in bit 4, 0 for a signed byte
//                displacement (X8) or 1 for a word (X16). Its low nibble is 0
//                here; webCenREE also allows a second even register there.
//   mode 2  R    a register byte. A source keeps the register in the high
//                nibble and a destination in the low one; two register sides
//                share one byte (ExtRR).
//   mode 3  L    an inline literal byte. Source only.
// The mixins give each side its fields, tail, operands and assembly text; each
// def joins them after its group's head. An address source's relocation sits
// ahead of the destination tail, so its operand is the abs16 with that tail's
// length.
//
// OpSel names one selector of a group, with the condition bits it writes
// (empty means none).
class OpSel<string name, bits<4> sel, list<Register> flags = []> {
  string Name = name;
  bits<4> Sel = sel;
  list<Register> Flags = flags;
}

class ExtSrcA<DAGOperand op> {
  bits<2> SMode = 0;
  bits<16> sa;
  bits<16> STail = sa;
  dag SIns = (ins op:$sa);
  string SAsm = "(${sa})";
}
class ExtSrcX8 {
  bits<2> SMode = 1;
  bits<4> sbase;
  bits<8> sdisp;
  bits<16> STail = {sbase{3-1}, 0b0, 0b0000, sdisp};
  dag SIns = (ins GPR:$sbase, simm8:$sdisp);
  string SAsm = "(${sbase}),$sdisp";
}
class ExtSrcX16 {
  bits<2> SMode = 1;
  bits<4> sbase;
  bits<16> swdisp;
  bits<24> STail = {sbase{3-1}, 0b1, 0b0000, swdisp};
  dag SIns = (ins GPR:$sbase, simm16:$swdisp);
  string SAsm = "(${sbase}),(${swdisp})";
}
class ExtSrcR {
  bits<2> SMode = 2;
  bits<4> sreg;
  bits<8> STail = {sreg, 0b0000};
  dag SIns = (ins GPR:$sreg);
  string SAsm = "$sreg";
}
class ExtSrcL<DAGOperand op> {
  bits<2> SMode = 3;
  bits<8> slit;
  bits<8> STail = slit;
  dag SIns = (ins op:$slit);
  string SAsm = "$slit";
}
class ExtDstA {
  bits<2> DMode = 0;
  bits<16> da;
  bits<16> DTail = da;
  dag DIns = (ins abs16:$da);
  string DAsm = "(${da})";
}
class ExtDstX8 {
  bits<2> DMode = 1;
  bits<4> dbase;
  bits<8> ddisp;
  bits<16> DTail = {dbase{3-1}, 0b0, 0b0000, ddisp};
  dag DIns = (ins GPR:$dbase, simm8:$ddisp);
  string DAsm = "(${dbase}),$ddisp";
}
class ExtDstX16 {
  bits<2> DMode = 1;
  bits<4> dbase;
  bits<16> dwdisp;
  bits<24> DTail = {dbase{3-1}, 0b1, 0b0000, dwdisp};
  dag DIns = (ins GPR:$dbase, simm16:$dwdisp);
  string DAsm = "(${dbase}),(${dwdisp})";
}
class ExtDstR {
  bits<2> DMode = 2;
  bits<4> dreg;
  bits<8> DTail = {0b0000, dreg};
  dag DIns = (ins GPR:$dreg);
  string DAsm = "$dreg";
}

// Two registers in one byte, for the groups with no count or length.
class ExtRR<bits<8> op, bits<4> sel, string name>
      : CenturionInst24<(outs), (ins GPR:$sreg, GPR:$dreg), name,
                        "$sreg,$dreg"> {
  bits<4> sreg;
  bits<4> dreg;
  let Inst = {op, sel, 0b10, 0b10, sreg, dreg};
}

// 0x2E and 0x67: the opcode, the selector and modes, then the tails. Every
// pair of the A, X8, X16 and R sides except register-register (ExtRR) and
// X16 on both sides.
multiclass ExtMem<bits<8> op, bits<4> sel, string name> {
  def _RD : CenturionInst40<(outs), (ins), name, "">, ExtSrcR, ExtDstA {
    let Inst = {op, sel, SMode, DMode, STail, DTail};
    let InOperandList = !con(SIns, DIns);
    let AsmString = name # "\t" # SAsm # "," # DAsm;
  }
  def _DR : CenturionInst40<(outs), (ins), name, "">, ExtSrcA<abs16_t1>,
            ExtDstR {
    let Inst = {op, sel, SMode, DMode, STail, DTail};
    let InOperandList = !con(SIns, DIns);
    let AsmString = name # "\t" # SAsm # "," # DAsm;
  }
  def _DD : CenturionInst48<(outs), (ins), name, "">, ExtSrcA<abs16_t2>,
            ExtDstA {
    let Inst = {op, sel, SMode, DMode, STail, DTail};
    let InOperandList = !con(SIns, DIns);
    let AsmString = name # "\t" # SAsm # "," # DAsm;
  }
  def _I8R : CenturionInst40<(outs), (ins), name, "">, ExtSrcX8, ExtDstR {
    let Inst = {op, sel, SMode, DMode, STail, DTail};
    let InOperandList = !con(SIns, DIns);
    let AsmString = name # "\t" # SAsm # "," # DAsm;
  }
  def _RI8 : CenturionInst40<(outs), (ins), name, "">, ExtSrcR, ExtDstX8 {
    let Inst = {op, sel, SMode, DMode, STail, DTail};
    let InOperandList = !con(SIns, DIns);
    let AsmString = name # "\t" # SAsm # "," # DAsm;
  }
  def _I8D : CenturionInst48<(outs), (ins), name, "">, ExtSrcX8, ExtDstA {
    let Inst = {op, sel, SMode, DMode, STail, DTail};
    let InOperandList = !con(SIns, DIns);
    let AsmString = name # "\t" # SAsm # "," # DAsm;
  }
  def _DI8 : CenturionInst48<(outs), (ins), name, "">, ExtSrcA<abs16_t2>,
             ExtDstX8 {
    let Inst = {op, sel, SMode, DMode, STail, DTail};
    let InOperandList = !con(SIns, DIns);
    let AsmString = name # "\t" # SAsm # "," # DAsm;
  }
  def _I8I8 : CenturionInst48<(outs), (ins), name, "">, ExtSrcX8, ExtDstX8 {
    let Inst = {op, sel, SMode, DMode, STail, DTail};
    let InOperandList = !con(SIns, DIns);
    let AsmString = name # "\t" # SAsm # "," # DAsm;
  }
  def _I16R : CenturionInst48<(outs), (ins), name, "">, ExtSrcX16, ExtDstR {
    let Inst = {op, sel, SMode, DMode, STail, DTail};
    let InOperandList = !con(SIns, DIns);
    let AsmString = name # "\t" # SAsm # "," # DAsm;
  }
  def _RI16 : CenturionInst48<(outs), (ins), name, "">, ExtSrcR, ExtDstX16 {
    let Inst = {op, sel, SMode, DMode, STail, DTail};
    let InOperandList = !con(SIns, DIns);
    let AsmString = name # "\t" # SAsm # "," # DAsm;
  }
  def _I16D : CenturionInst56<(outs), (ins), name, "">, ExtSrcX16, ExtDstA {
    let Inst = {op, sel, SMode, DMode, STail, DTail};
    let InOperandList = !con(SIns, DIns);
    let AsmString = name # "\t" # SAsm # "," # DAsm;
  }
  def _DI16 : CenturionInst56<(outs), (ins), name, "">, ExtSrcA<abs16_t3>,
              ExtDstX16 {
    let Inst = {op, sel, SMode, DMode, STail, DTail};
    let InOperandList = !con(SIns, DIns);
    let AsmString = name # "\t" # SAsm # "," # DAsm;
  }
  def _I8I16 : CenturionInst56<(outs), (ins), name, "">, ExtSrcX8,
               ExtDstX16 {
    let Inst = {op, sel, SMode, DMode, STail, DTail};
    let InOperandList = !con(SIns, DIns);
    let AsmString = name # "\t" # SAsm # "," # DAsm;
  }
  def _I16I8 : CenturionInst56<(outs), (ins), name, "">, ExtSrcX16,
               ExtDstX8 {
    let Inst = {op, sel, SMode, DMode, STail, DTail};
    let InOperandList = !con(SIns, DIns);
    let AsmString = name # "\t" # SAsm # "," # DAsm;
  }
}

// A literal source byte into each destination side, for 0x2E and 0x67. The
// defs are NAME followed by D, R, I8 or I16.
multiclass ExtLit<bits<8> op, bits<4> sel, string name, DAGOperand lit> {
  def NAME # "D" : CenturionInst40<(outs), (ins), name, "">, ExtSrcL<lit>,
                   ExtDstA {
    let Inst = {op, sel, SMode, DMode, STail, DTail};
    let InOperandList = !con(SIns, DIns);
    let AsmString = name # "\t" # SAsm # "," # DAsm;
  }
  def NAME # "R" : CenturionInst32<(outs), (ins), name, "">, ExtSrcL<lit>,
                   ExtDstR {
    let Inst = {op, sel, SMode, DMode, STail, DTail};
    let InOperandList = !con(SIns, DIns);
    let AsmString = name # "\t" # SAsm # "," # DAsm;
  }
  def NAME # "I8" : CenturionInst40<(outs), (ins), name, "">, ExtSrcL<lit>,
                    ExtDstX8 {
    let Inst = {op, sel, SMode, DMode, STail, DTail};
    let InOperandList = !con(SIns, DIns);
    let AsmString = name # "\t" # SAsm # "," # DAsm;
  }
  def NAME # "I16" : CenturionInst48<(outs), (ins), name, "">, ExtSrcL<lit>,
                     ExtDstX16 {
    let Inst = {op, sel, SMode, DMode, STail, DTail};
    let InOperandList = !con(SIns, DIns);
    let AsmString = name # "\t" # SAsm # "," # DAsm;
  }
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
