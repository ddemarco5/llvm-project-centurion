//===-- CPU6InstrInfo.td - CPU6 instruction definitions ----*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

//===----------------------------------------------------------------------===//
//
// The CPU6 instruction set: the operands, the CPU6ISD nodes, and the
// predicates and transforms the patterns share, then the instructions:
//
//   CPU6InstrFormats.td   encoding classes and the addressing-mode multiclasses
//   CPU6InstrControl.td   control ops, branches, jumps and calls
//   CPU6InstrALU.td       register/count, ALU, transfers, multiply and divide
//   CPU6InstrMemory.td    the stack, and loads and stores
//   CPU6InstrBlock.td     block move, fill and compare (0x47, 0x67)
//   CPU6InstrBignum.td    bignum (0x46)
//   CPU6InstrSystem.td    page table (0x2E), DMA (0x2F), interrupt level, MMIO
//                         and status
//   CPU6InstrCompiler.td  pseudos and codegen-only records, and the frame
//                         access and indexed memory tables
//
// Each file's selection patterns follow its instructions. CPU6DAGToDAGISel::
// Select calls SelectCode, which TableGen generates from them; a node with no
// pattern dies in llc as "Cannot select:". Patterns match the assembler defs
// directly. A register the instruction always reads or writes, such as A for
// LDA or the flags, is an implicit Uses/Defs entry rather than an operand.
// isCodeGenOnly marks a second form the assembler must not parse.
//
//===----------------------------------------------------------------------===//

//===----------------------------------------------------------------------===//
// Operands
//===----------------------------------------------------------------------===//

class ImmAsmOperand<string prefix, int width, string suffix> : AsmOperandClass {
  let Name = prefix # "Imm" # width # suffix;
  let RenderMethod = "addImmOperands";
  let DiagnosticType = !strconcat("Invalid", Name);
}

class UImmAsmOperand<int width, string suffix = "">
      : ImmAsmOperand<"U", width, suffix> {
}
class SImmAsmOperand<int width, string suffix = "">
      : ImmAsmOperand<"S", width, suffix> {
}

// Define operands that don't derive definitions elsewhere
// unsigned 4 bit immediate. The parser class limits it to 0-15; the i8 type
// is what instruction selection builds the constant as. Every use is a count
// or a length, so it prints in decimal even where other immediates are hex.
def uimm4 : Operand<i8> {
  let ParserMatchClass = UImmAsmOperand<4>;
  let DecoderMethod = "decodeUImmOperand<4>";
  let PrintMethod = "printDecOperand";
}
// unsigned 8 bit immediate
def uimm8 : Operand<i8> {
  let ParserMatchClass = UImmAsmOperand<8>;
  let DecoderMethod = "decodeUImmOperand<8>";
}
// signed 8 bit immediate
def simm8 : Operand<i8> {
  let ParserMatchClass = SImmAsmOperand<8>;
  let DecoderMethod = "decodeSImmOperand<8>";
}
// signed 16 bit immediate
def simm16 : Operand<i16> {
  let ParserMatchClass = SImmAsmOperand<16>;
  let DecoderMethod = "decodeSImmOperand<16>";
}
// Byte and word displacements that the hardware adds as signed values but
// that the assembler takes in any form (i8imm, i16imm). The field decodes
// unsigned; the printer shows the signed value, as code generation writes it.
def disp8 : Operand<i8> {
  let OperandType = "OPERAND_IMMEDIATE";
  let PrintMethod = "printSImmOperand<8>";
}
def disp16 : Operand<i16> {
  let OperandType = "OPERAND_IMMEDIATE";
  let PrintMethod = "printSImmOperand<16>";
}

// A branch target or other PC-relative byte. A symbol is fixup_cpu6_pcrel_8:
// the displacement is from the next instruction. The field is the last byte
// of the instruction, which is true of every 2-byte branch and (PC)+b form.
// OtherVT lets selection put a basic block here. OPERAND_PCREL tells the
// machine outliner the displacement does not survive being moved.
def BRTargetAsmOperand : AsmOperandClass {
  let Name = "BRTarget";
  let RenderMethod = "addImmOperands";
  let DiagnosticType = "InvalidBRTarget";
}
def brtarget : Operand<OtherVT> {
  let ParserMatchClass = BRTargetAsmOperand;
  let EncoderMethod = "getPCRel8OpValue";
  let DecoderMethod = "decodeSImmOperand<8>";
  let OperandType = "OPERAND_PCREL";
}
// (PC)+b accepts the same signed range and also the unsigned byte the
// numeric tests already use (LDA (PC),205 is the bit pattern of -51).
// OtherVT for the same reason as brtarget: JMP (PC),b is the short jump.
def PCOff8AsmOperand : AsmOperandClass {
  let Name = "PCOff8";
  let RenderMethod = "addImmOperands";
  let DiagnosticType = "InvalidPCOff8";
}
def pcoff8 : Operand<OtherVT> {
  let ParserMatchClass = PCOff8AsmOperand;
  let EncoderMethod = "getPCRel8OpValue";
  let DecoderMethod = "decodeUImmOperand<8>";
  let OperandType = "OPERAND_PCREL";
}
// Big-endian address or address immediate. A symbol is fixup_cpu6_abs_16,
// placed by the Abs16Operand's tail (below).
def Abs16AsmOperand : AsmOperandClass {
  let Name = "Abs16";
  let RenderMethod = "addImmOperands";
  let DiagnosticType = "InvalidAbs16";
}
// A 16-bit absolute address word. Tail is how many bytes of the instruction
// follow the word, which is where a symbol's relocation has to point. Most
// instructions end in the word, so Tail is 0 and the relocation sits at
// Size - 2. Memory-to-memory and page forms put more after the word: a
// register byte (1), a second address or a base and byte displacement
// (2), a base and word displacement (3).
class Abs16Operand<int tail> : Operand<i16> {
  let ParserMatchClass = Abs16AsmOperand;
  let EncoderMethod = "getAbs16OpValue<" # tail # ">";
}
def abs16 : Abs16Operand<0>;
def abs16_t1 : Abs16Operand<1>;
def abs16_t2 : Abs16Operand<2>;
def abs16_t3 : Abs16Operand<3>;
// The same word used as a signed quantity: an ADD or SUB literal, or an
// indexed word displacement. It prints signed; an address prints unsigned.
def sabs16 : Abs16Operand<0> {
  let PrintMethod = "printSImmOperand<16>";
}

// The encoding classes. They come after the operands, which the memory-mode
// and extended-mode multiclasses name.
include "CPU6InstrFormats.td"

//===----------------------------------------------------------------------===//
// Target nodes
//===----------------------------------------------------------------------===//

// Every CPU6ISD node is defined here; -gen-sd-node-info builds the CPU6ISD
// enum, the debug names, and the descriptions SelectionDAG verifies each node
// against (CPU6SelectionDAGInfo). A node with no pattern is still defined, so
// it is in the enum: BR_CC is selected by hand.
class CPU6SDNode<string Name, SDTypeProfile Profile,
                 list<SDNodeProperty> Props = []>
    : SDNode<"CPU6ISD::" # Name, Profile, Props>;

// Return. LowerReturn builds this node; the pattern turns it into RSR.
// Optional glue keeps the copies into the return register attached to the
// RSR. SDNPVariadic lets the node also list the physical registers that were
// copied into, which is how the register allocator learns they are live-out.
def CPU6retglue : CPU6SDNode<"RET_GLUE", SDTNone,
                             [SDNPHasChain, SDNPOptInGlue, SDNPVariadic]>;

// LowerCall builds CPU6ISD::CALL. The callee is an absolute address (JSR
// direct, 0x79 plus a big-endian word) or a register (JSR (r), 0x7D). Glue
// keeps the argument copies on the call.
def SDT_CPU6Call : SDTypeProfile<0, -1, [SDTCisVT<0, iPTR>]>;
def SDT_CPU6CallSeqStart : SDCallSeqStart<[SDTCisVT<0, i16>, SDTCisVT<1, i16>]>;
def SDT_CPU6CallSeqEnd : SDCallSeqEnd<[SDTCisVT<0, i16>, SDTCisVT<1, i16>]>;

def CPU6call : CPU6SDNode<"CALL", SDT_CPU6Call,
                          [SDNPHasChain, SDNPOutGlue, SDNPOptInGlue,
                           SDNPVariadic]>;
// Direct JMP in return position. The epilogue restores S and X first, so the
// callee's RSR returns to this function's caller. No output glue: the jump
// does not return into this function.
def CPU6tcret : CPU6SDNode<"TC_RETURN", SDT_CPU6Call,
                           [SDNPHasChain, SDNPOptInGlue, SDNPVariadic]>;
def CPU6callseq_start : SDNode<"ISD::CALLSEQ_START", SDT_CPU6CallSeqStart,
                               [SDNPHasChain, SDNPOutGlue]>;
def CPU6callseq_end : SDNode<"ISD::CALLSEQ_END", SDT_CPU6CallSeqEnd,
                             [SDNPHasChain, SDNPOptInGlue, SDNPOutGlue]>;

// Flags from a compare, glued to the one node that reads them. CMP a,b
// sets them from a - b and also yields that difference; TST sets Minus and
// Value from its operand.
def CPU6cmp : CPU6SDNode<"CMP",
                         SDTypeProfile<1, 2, [SDTCisInt<0>, SDTCisSameAs<0, 1>,
                                              SDTCisSameAs<0, 2>]>,
                         [SDNPOutGlue]>;
def CPU6tst : CPU6SDNode<"TST", SDTypeProfile<0, 1, [SDTCisInt<0>]>,
                         [SDNPOutGlue]>;
// The condition operand is the opcode of the branch that tests it. BR_CC
// is (chain, block, branch opcode, glue) and has no pattern:
// CPU6DAGToDAGISel::Select turns it into that branch.
def CPU6brcc : CPU6SDNode<"BR_CC",
                          SDTypeProfile<0, 2, [SDTCisVT<0, OtherVT>,
                                               SDTCisVT<1, i16>]>,
                          [SDNPHasChain, SDNPInGlue]>;
def CPU6selectcc : CPU6SDNode<"SELECT_CC",
                              SDTypeProfile<1, 3, [SDTCisSameAs<0, 1>,
                                                   SDTCisSameAs<0, 2>,
                                                   SDTCisVT<3, i16>]>,
                              [SDNPInGlue]>;
// x + delta, or x if the branch in $skip is taken. This is what the carry or
// borrow of a wide add or subtract becomes, so the 0 and 1 of a select are
// never made. delta is 1 or -1. See combineCarryStep.
def CPU6stepcc : CPU6SDNode<"STEP_CC",
                            SDTypeProfile<1, 3, [SDTCisVT<0, i16>,
                                                 SDTCisSameAs<0, 1>,
                                                 SDTCisVT<2, i16>,
                                                 SDTCisVT<3, i16>]>,
                            [SDNPInGlue]>;

// Two pointers and a byte count minus one (i8 target constant). The bignum
// ops (0x46) take the source then the destination, and the count is the
// length minus one: 3 for an i32, 7 for an i64, 15 for an i128. MVF and CPF
// (0x47) take the same operands. See CPU6InstrBignum.td and
// CPU6InstrBlock.td.
//
// These memory nodes, and the block and loop nodes below, carry no memory
// operand: the lowering orders them by chain alone, and their instructions,
// with no memoperands, count as touching any memory. The MachineScheduler
// therefore moves no load or store across one, and the DAGCombiner's alias
// walk stops at a target node either way.
def SDT_CPU6Bignum : SDTypeProfile<0, 3,
    [SDTCisVT<0, iPTR>, SDTCisVT<1, iPTR>, SDTCisVT<2, i8>]>;
// A bignum op that reads both operands and writes the destination.
class CPU6BNNode<string Name, list<SDNodeProperty> Extra = []>
      : CPU6SDNode<Name, SDT_CPU6Bignum,
                 !listconcat([SDNPHasChain], Extra,
                             [SDNPMayLoad, SDNPMayStore])>;
def CPU6bnmov : CPU6BNNode<"BN_MOV">; // ZAD
def CPU6bnadd : CPU6BNNode<"BN_ADD">; // BNA
def CPU6bnsub : CPU6BNNode<"BN_SUB">; // BNS
def CPU6bnneg : CPU6BNNode<"BN_NEG">; // ZSU
def CPU6bnmul : CPU6BNNode<"BN_MUL">; // M
def CPU6bndiv : CPU6BNNode<"BN_DIV">; // D, signed
// Divide with remainder. The remainder's address is in A, copied there by the
// node that creates this one, and arrives as glue.
def CPU6bndrm : CPU6BNNode<"BN_DRM", [SDNPInGlue]>;
// Compare: chain and glue out. BNC only reads memory.
def CPU6bncmp : CPU6SDNode<"BN_CMP", SDT_CPU6Bignum,
                           [SDNPHasChain, SDNPOutGlue, SDNPMayLoad]>;
// Literal source: the sign-extended byte, the destination pointer, and the
// destination length-1. The byte is applied at the low byte, so the constant
// is -128..127. The source length is fixed at one byte in the encoding.
def SDT_CPU6BignumLit : SDTypeProfile<0, 3,
    [SDTCisVT<0, i8>, SDTCisVT<1, iPTR>, SDTCisVT<2, i8>]>;
def CPU6bnaddlit : CPU6SDNode<"BN_ADD_LIT", SDT_CPU6BignumLit,
                              [SDNPHasChain, SDNPMayLoad, SDNPMayStore]>;
def CPU6bnsublit : CPU6SDNode<"BN_SUB_LIT", SDT_CPU6BignumLit,
                              [SDNPHasChain, SDNPMayLoad, SDNPMayStore]>;
def CPU6bncmplit : CPU6SDNode<"BN_CMP_LIT", SDT_CPU6BignumLit,
                              [SDNPHasChain, SDNPOutGlue, SDNPMayLoad]>;
def CPU6bnmullit : CPU6SDNode<"BN_MUL_LIT", SDT_CPU6BignumLit,
                              [SDNPHasChain, SDNPMayLoad, SDNPMayStore]>;
def CPU6bndivlit : CPU6SDNode<"BN_DIV_LIT", SDT_CPU6BignumLit,
                              [SDNPHasChain, SDNPMayLoad, SDNPMayStore]>;
// ZAD: the destination becomes the sign-extended byte.
def CPU6bnmovlit : CPU6SDNode<"BN_MOV_LIT", SDT_CPU6BignumLit,
                              [SDNPHasChain, SDNPMayStore]>;

// Block copy and fill (0x47). CPU6SelectionDAGInfo builds these for a
// constant-size memcpy, memmove, or memset. One node moves at most 256
// bytes. BLK_COPY is src, dst, count-1 (MVF); BLK_FILL is the byte, dst,
// count-1 (FIL).
def CPU6blkcopy : CPU6SDNode<"BLK_COPY", SDT_CPU6Bignum,
                             [SDNPHasChain, SDNPMayLoad, SDNPMayStore]>;
def CPU6blkfill : CPU6SDNode<"BLK_FILL",
                             SDTypeProfile<0, 3, [SDTCisVT<0, i8>,
                                                  SDTCisVT<1, iPTR>,
                                                  SDTCisVT<2, i8>]>,
                             [SDNPHasChain, SDNPMayStore]>;
// CPF. Same operands as a block copy: source, destination, count-1.
// Glue carries V and Minus to the flag reader. Nothing is stored. CenREE
// sets V when every compared byte matches and Minus when the destination's
// first differing byte is unsigned-less than the source. Link stays clear:
// this is not BNC.
def CPU6blkcmp : CPU6SDNode<"BLK_CMP", SDT_CPU6Bignum,
                            [SDNPHasChain, SDNPOutGlue, SDNPMayLoad]>;
// -1/0/1 from the glued compare. $less is the branch taken when the first
// buffer is less: BNL after SUB or BNC, BM after CPF.
def CPU6cmpres : CPU6SDNode<"CMP_RES",
                            SDTypeProfile<1, 1, [SDTCisVT<0, i16>,
                                                 SDTCisVT<1, i16>]>,
                            [SDNPInGlue]>;
// A run-time memcmp: lhs, rhs, byte count, and 0 for a 0/1 equality result
// or 1 for -1/0/1. See EmitMemCmpLoop.
def CPU6memcmploop : CPU6SDNode<"MEMCMP_LOOP",
                                SDTypeProfile<1, 4, [SDTCisVT<0, i16>,
                                                     SDTCisVT<1, iPTR>,
                                                     SDTCisVT<2, iPTR>,
                                                     SDTCisVT<3, i16>,
                                                     SDTCisVT<4, i16>]>,
                                [SDNPHasChain, SDNPMayLoad]>;
// A copy or fill of a run-time length: the operands are src, dst, and the
// byte count (memcpy, memmove), or dst, the byte, and the count (memset).
// See EmitMemLoop.
def SDT_CPU6MemLoop : SDTypeProfile<0, 3,
    [SDTCisVT<0, iPTR>, SDTCisVT<1, iPTR>, SDTCisVT<2, i16>]>;
def CPU6memcpyloop : CPU6SDNode<"MEMCPY_LOOP", SDT_CPU6MemLoop,
                                [SDNPHasChain, SDNPMayLoad, SDNPMayStore]>;
def CPU6memmoveloop : CPU6SDNode<"MEMMOVE_LOOP", SDT_CPU6MemLoop,
                                 [SDNPHasChain, SDNPMayLoad, SDNPMayStore]>;
def CPU6memsetloop : CPU6SDNode<"MEMSET_LOOP",
                                SDTypeProfile<0, 3, [SDTCisVT<0, iPTR>,
                                                     SDTCisVT<1, i8>,
                                                     SDTCisVT<2, i16>]>,
                                [SDNPHasChain, SDNPMayLoad, SDNPMayStore]>;
// Variable shift of N i16 words, low word first: one result per word. The
// operands are the N words, the count, and a target constant for the
// direction (0 shl, 1 lshr, 2 ashr). N is 2 for an i32, 4 for an i64, and 8
// for an i128. Every value is an i16. See EmitWideShift.
class SDT_CPU6WShift<int N>
      : SDTypeProfile<N, !add(N, 2),
                    !foreach(I, !range(!add(N, N, 2)), SDTCisVT<I, i16>)>;
def CPU6wshift2 : CPU6SDNode<"WSHIFT2", SDT_CPU6WShift<2>>;
def CPU6wshift4 : CPU6SDNode<"WSHIFT4", SDT_CPU6WShift<4>>;
def CPU6wshift8 : CPU6SDNode<"WSHIFT8", SDT_CPU6WShift<8>>;
// The same shift by a constant of 1 to 15 bits: the count is a target
// constant as well. Besides 2, 4 and 8 words, a funnel shift of an i32 or
// i64 moves 3 or 5 (the top word of the low operand, then the high operand).
// See EmitWideShiftConst.
foreach N = [2, 3, 4, 5, 8] in
def CPU6wshiftk # N : CPU6SDNode<"WSHIFTK" # N, SDT_CPU6WShift<N>>;

//===----------------------------------------------------------------------===//
// Predicates and transforms
//===----------------------------------------------------------------------===//

def imm16_0to15 : ImmLeaf<i16, [{ return Imm >= 0 && Imm <= 15; }]>;
def shamt16_1to15 : ImmLeaf<i16, [{ return Imm >= 1 && Imm <= 15; }]>;

// The register/count family is two bytes. The count nibble n means n + 1
// for INR, DCR, SLR, SRR and their byte twins, and n itself for CLR and CLRB.
def count_minus1 : SDNodeXForm<imm, [{
  return CurDAG->getTargetConstant(N->getSExtValue() - 1, SDLoc(N), MVT::i8);
}]>;
def neg_count_minus1 : SDNodeXForm<imm, [{
  return CurDAG->getTargetConstant(-N->getSExtValue() - 1, SDLoc(N), MVT::i8);
}]>;
def count_as_i8 : SDNodeXForm<imm, [{
  return CurDAG->getTargetConstant(N->getSExtValue(), SDLoc(N), MVT::i8);
}]>;

// SRR sign-fills. These are the bits that are still real data afterwards.
def srl_mask16 : SDNodeXForm<imm, [{
  return CurDAG->getTargetConstant((1u << (16 - N->getZExtValue())) - 1,
                                   SDLoc(N), MVT::i16);
}]>;
def srl_mask8 : SDNodeXForm<imm, [{
  return CurDAG->getTargetConstant((1u << (8 - N->getZExtValue())) - 1,
                                   SDLoc(N), MVT::i16);
}]>;
// The other half of a rotate. A word rotate by n shifts the other way by
// 16 - n, and that count nibble is 15 - n. A byte rotate uses 7 - n.
// The bits an arithmetic shift sign-fills on a rotl are the low n bits.
def rot16_other_count : SDNodeXForm<imm, [{
  return CurDAG->getTargetConstant(15 - N->getZExtValue(), SDLoc(N), MVT::i8);
}]>;
def rot8_other_count : SDNodeXForm<imm, [{
  return CurDAG->getTargetConstant(7 - N->getZExtValue(), SDLoc(N), MVT::i8);
}]>;
def rot_low_mask : SDNodeXForm<imm, [{
  return CurDAG->getTargetConstant((1u << N->getZExtValue()) - 1, SDLoc(N),
                                   MVT::i16);
}]>;

// An i8 literal as the i16 operand of a word instruction. Only the low byte
// of the result is used. getTargetConstant takes a uint64_t and builds an
// unsigned APInt of that width. getSExtValue() of 0x80..0xFF is negative,
// and that value does not fit in 16 unsigned bits, so the constructor
// asserts. Zero-extending keeps the i8 bit pattern.
def imm8_as_16 : SDNodeXForm<imm, [{
  return CurDAG->getTargetConstant(N->getZExtValue(), SDLoc(N), MVT::i16);
}]>;

// A byte in the low half of an otherwise undefined word. REG_SEQUENCE, not
// INSERT_SUBREG into IMPLICIT_DEF: at -O0 nothing marks that IMPLICIT_DEF
// undef, so the word looks live above the insert and pins A while AL is
// still needed for the byte. REG_SEQUENCE writes sub_lo as a fresh def.
defvar ByteInWord = (REG_SEQUENCE GPR, GPRB:$src, sub_lo,
                                  (i8 (IMPLICIT_DEF)), sub_hi);

// The word in $src with its two bytes exchanged. The halves are already byte
// registers, and XFRB copies any one to any other. The i8 casts are what
// give the extracts a type: without them TableGen drops the pattern.
defvar SwapHalves = (REG_SEQUENCE GPR,
                         (i8 (EXTRACT_SUBREG GPR:$src, sub_lo)), sub_hi,
                         (i8 (EXTRACT_SUBREG GPR:$src, sub_hi)), sub_lo);

def imm8_1to16 : ImmLeaf<i8, [{ return Imm >= 1 && Imm <= 16; }]>;
def imm8_m16tom1 : ImmLeaf<i8, [{ return Imm >= -16 && Imm <= -1; }]>;
def imm8_0to15 : ImmLeaf<i8, [{ return Imm >= 0 && Imm <= 15; }]>;
// i8 shift amounts are i16, the pointer width. 8 and up are poison.
def shamt8_1to7 : ImmLeaf<i16, [{ return Imm >= 1 && Imm <= 7; }]>;

// The read-modify-write patterns on memory (CPU6InstrMemory.td) fold a load,
// one operation and a store into one instruction. Each piece must have no
// other user, or the load or the operation would be selected a second time
// for it. A load's chain is a use of its own, so only its value is counted.
def imm16_1to16 : ImmLeaf<i16, [{ return Imm >= 1 && Imm <= 16; }]>;
def imm16_m16tom1 : ImmLeaf<i16, [{ return Imm >= -16 && Imm <= -1; }]>;
def load_1u : PatFrag<(ops node:$p), (load node:$p), [{
  return N->hasNUsesOfValue(1, 0);
}]>;
class OneUse<SDPatternOperator Op>
      : PatFrag<(ops node:$a, node:$b), (Op node:$a, node:$b), [{
  return N->hasOneUse();
}]>;
def add_1u : OneUse<add>;
def xor_1u : OneUse<xor>;
def shl_1u : OneUse<shl>;
def sra_1u : OneUse<sra>;
// A store of 1-15 is CLR on memory only when nothing else uses the constant:
// a shared one is cheaper as one CLR and a store of the register each time.
// 0 stays a register store: CLA is one byte, and CLA with STA beats the
// memory CLR in size and in microcycles.
def imm16_1to15_1u : PatLeaf<(i16 imm), [{
  int64_t V = N->getSExtValue();
  return V >= 1 && V <= 15 && N->hasOneUse();
}]>;

//===----------------------------------------------------------------------===//
// Address modes
//===----------------------------------------------------------------------===//

// A load or store address is one of these modes (CPU6ISelDAGToDAG.cpp):
//   waddr    `(r),disp` for a word. A register or a frame index plus any
//            constant, or an index plus a jump table's address: XFR/STR
//            name the data register and take a word displacement.
//   addr     `(r),disp` for a byte, through LDBYTE (expanded to LDAB or
//            LDBB), whose displacement is a signed byte; a larger constant
//            is added to the base first. orderFrameObjects places byte
//            objects nearest the final S.
//   absaddr  `(addr)`, M = 1. A global, an external symbol, a block
//            address, a jump table, or a number. A word is XFRabs/STRmem,
//            any register. A byte is LDBYTEabs, expanded to LDAB or LDBB.
// eliminateFrameIndex replaces a frame index with S and adds the slot's
// distance from S. absaddr is tried first. Otherwise waddr or addr would take
// a global as its base and load through a register holding its address.
def addr : ComplexPattern<i16, 2, "SelectAddr">;
def waddr : ComplexPattern<i16, 2, "SelectWordAddr">;
def absaddr : ComplexPattern<i16, 1, "SelectAbsAddr",
                             [globaladdr, externalsym, blockaddress, jumptable],
                             [], 10>;
// Indexed bignum operand. A frame index, or a register plus a nonzero simm8,
// and only when this instruction is the address's only user. SelectBignumAddr
// rejects a bare register and an address word; those stay RR or AA.
def bnaddr : ComplexPattern<i16, 2, "SelectBignumAddr",
                            [frameindex, add, or], [], 10>;
// Absolute bignum operand with the same single-user rule. AA keeps absaddr.
def bnabs : ComplexPattern<i16, 1, "SelectBignumAbs",
                           [globaladdr, externalsym, blockaddress], [], 10>;
// Block-move addresses. blkidx is a register plus a nonzero simm8. blkframe
// is a frame index. A frame index is not paired with another index or with
// an absolute: those encodings have no 16-bit twin, and a slot past simm8
// would need a scavenged register.
def blkabs : ComplexPattern<i16, 1, "SelectBignumAbs",
                            [globaladdr, externalsym, blockaddress], [], 10>;
def blkidx : ComplexPattern<i16, 2, "SelectBlkIdx", [add, or], [], 10>;
def blkframe : ComplexPattern<i16, 2, "SelectBlkFrame",
                              [frameindex, add, or], [], 10>;
// The address itself, S plus a word. Also tried before the add patterns, so
// a slot plus a constant is one ADD.
def frameaddr : ComplexPattern<i16, 2, "SelectFrameAddr", [frameindex, add, or],
                               [], 10>;

include "CPU6InstrControl.td"
include "CPU6InstrALU.td"
include "CPU6InstrMemory.td"
include "CPU6InstrBlock.td"
include "CPU6InstrBignum.td"
include "CPU6InstrSystem.td"
include "CPU6InstrCompiler.td"
