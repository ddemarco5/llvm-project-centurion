//===-- CPU6InstrALU.td - CPU6 register and ALU ops --------*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

//===----------------------------------------------------------------------===//
// Register and count
//===----------------------------------------------------------------------===//

// There are two types of single-register operations, explicit and implicit.
// Explicit register instructions are two-byte instructions with the source
// register address contained in the second byte.
// Instruction: <| 3(2) |      | sr | #  |>
//               |   opcode    |
// opcode = 8 bits
// sr = 4 bits
// # = 4 bits, a count; the word and byte flavors below give its bias per
// opcode
//------------------------------------//
// Word operation flavor of opcode. webCenREE rcfetchw reads the word
// register in the high nibble (an odd nibble is the memory form, CountMem32
// and CountIdx32 below) and writes the result back to it. The count is the
// low nibble plus the opcode's bias: 1 for INR, DCR, SRR, SLR, RRR, RLR.
// IVR ignores it.
class SingleReg16<bits<8> opcode, string opstr>
      : SingleArg16HL<opcode, (outs GPR:$arghnibble),
                      (ins GPR:$src, uimm4:$arglnibble),
                      opstr, "$arghnibble,$arglnibble"> {
  let Constraints = "$arghnibble = $src";
  let hasSideEffects = 0;
  let mayLoad = 0;
  let mayStore = 0;
}

// CLR has no bias: CLR r,n writes n (0-15), as CLRB does. It also writes
// all four flags (AOP.CLR), so it cannot be rematerialized: a second copy
// would clobber flags the first one produced.
class SingleReg16W<bits<8> opcode, string opstr>
      : SingleArg16HL<opcode, (outs GPR:$arghnibble), (ins uimm4:$arglnibble),
                      opstr, "$arghnibble,$arglnibble"> {
  let hasSideEffects = 0;
  let mayLoad = 0;
  let mayStore = 0;
  let isMoveImm = 1;
  let isAsCheapAsAMove = 1;
}

// Byte operation flavor. webCenREE rcfetchb reads the byte register in the
// high nibble, adds the opcode's bias to the low nibble (1 for INRB, DCRB,
// SRRB, SLRB, RRRB, RLRB; 0 for CLRB), and writes the result back to the
// same register. $src is the register's incoming value.
class SingleReg16B<bits<8> opcode, string opstr>
      : SingleArg16HL<opcode, (outs GPRB:$arghnibble),
                      (ins GPRB:$src, uimm4:$arglnibble),
                      opstr, "$arghnibble,$arglnibble"> {
  let Constraints = "$arghnibble = $src";
  let hasSideEffects = 0;
  let mayLoad = 0;
  let mayStore = 0;
}

// CLRB r,n writes n (0-15) into r without reading it: AOP.CLR stores the
// count field. Same flag write as CLR, so not rematerializable.
class SingleReg16WB<bits<8> opcode, string opstr>
      : SingleArg16HL<opcode, (outs GPRB:$arghnibble), (ins uimm4:$arglnibble),
                      opstr, "$arghnibble,$arglnibble"> {
  let hasSideEffects = 0;
  let mayLoad = 0;
  let mayStore = 0;
  let isMoveImm = 1;
  let isAsCheapAsAMove = 1;
}

class SingleReg16HB<bits<8> opcode, string opstr>
      : SingleArg16H<opcode, (outs GPRB:$arghnibble), (ins GPRB:$src),
                     opstr, "$arghnibble"> {
  let Constraints = "$arghnibble = $src";
  let hasSideEffects = 0;
  let mayLoad = 0;
  let mayStore = 0;
}

// A count op on a word register (0x3n) and its byte twin (0x2n).
multiclass CountOp<bits<4> lo, string name> {
  def NAME : SingleReg16<{0b0011, lo}, name>;
  def NAME # "B" : SingleReg16B<{0b0010, lo}, name # "B">;
}

// CenREE microcode (word forms): INR and DCR set Fault, Minus and Value as
// ADD does and leave Link unchanged, matching the ArithFMV label in
// webCenREE's table (its ISA handler replaces all four bits instead). Defs
// still lists rL: claiming the write is safe, and nothing relies on Link
// surviving.
let Defs = FLMV in {
defm INR : CountOp<0x0, "INR">;          // Increment Register
defm DCR : CountOp<0x1, "DCR">;          // Decrement Register
}
// The low nibble is the value, not forced to 0. load7 `32 01` is
// clr A, #1 and `32 02` is clr A, #2. f1 `22 32` is clr BL, #2.
// Phire prints that nibble as the count; the encoded nibble is the value.
// CLR writes Fault and Link as 0 and sets Minus and Value from the result.
let Defs = FLMV in {
def CLR : SingleReg16W<0x32, "CLR">;     // Clear Register
def CLRB : SingleReg16WB<0x22, "CLRB">;  // Clear Register (Byte mode)
}
// NOT only updates Minus and Value (flags_*vm keeps Fault and Link).
let Defs = MV in {
def IVR : SingleReg16<0x33, "IVR">;      // Invert Register
def IVRB : SingleReg16HB<0x23, "IVRB">;  // Invert Register (Byte mode)
}
// Shifts compute a new Fault and Link from the data and write all four bits.
// They do not read the old flags. SLR shifts left and SRR shifts right
// arithmetically; the count nibble n means a shift of n + 1.
let Defs = FLMV in {
defm SRR : CountOp<0x4, "SRR">;          // Shift Register Right
defm SLR : CountOp<0x5, "SLR">;          // Shift Register Left
}
// Rotate through Link, count nibble n meaning n + 1 bits. The bit shifted
// out of the register becomes the new Link, and the old Link is shifted in,
// so this is a 17-bit (or 9-bit) rotate: a longer count brings those bits
// back. With Link clear, a count of 0 is a logical shift of one. The diag
// ROM checks that an RR of 0xFF then leaves Minus clear, which is 0x7F.
// CenREE's live interpreter has no handler. Its dead 0x36 path is the
// one-bit case; the dead 0x26 loop refills from the original Link and does
// not match that diag.
let Uses = [rL], Defs = FLMV in {
defm RRR : CountOp<0x6, "RRR">;          // Rotate Register Right
defm RLR : CountOp<0x7, "RLR">;          // Rotate Register Left
}

// Odd high nibble: the operation is on memory. Wiki OpC_30-3F and load7.
// Nibble 1 is direct and the next word is a big-endian address:
// `30 10 8e cd` inc [0x8ecd], #1; `32 10 90 35` clr [0x9035], #0;
// `33 11 cf 1b` not [0xcf1b], #1.
// Any other odd nibble is indexed from that register, and the next word
// is a big-endian displacement: `31 70 00 35` dec [Y+0x0035], #1;
// `32 90 00 10` clr [Z+0x0010], #0; `34 97 83 00` srl [Z+0x8300], #8.
// A would encode as nibble 1, the direct form, so the base is GPRNoA.
// The low nibble is the same count field as the register form.
// A 2-byte def only matches an even register, so it does not swallow these.
// They read, modify and write the memory word; CLR only writes it.
class CountMem32<bits<8> opcode, string opstr>
      : RRW32<opcode, (outs), (ins abs16:$addr, uimm4:$count), opstr,
              "(${addr}),$count"> {
  let hasSideEffects = 0;
  let mayLoad = 1;
  let mayStore = 1;
  bits<16> addr;
  bits<4> count;
  let Hi = 0b0001;
  let Lo = count;
  let Word = addr;
}
class CountIdx32<bits<8> opcode, string opstr>
      : RRW32<opcode, (outs), (ins GPRNoA:$base, disp16:$disp, uimm4:$count),
              opstr, "(${base}),$disp,$count"> {
  let hasSideEffects = 0;
  let mayLoad = 1;
  let mayStore = 1;
  bits<4> base;
  bits<16> disp;
  bits<4> count;
  let Hi = {base{3-1}, 1};
  let Lo = count;
  let Word = disp;
}
let Defs = FLMV in {
def INRmem : CountMem32<0x30, "INR">;
def INRidx : CountIdx32<0x30, "INR">;
def DCRmem : CountMem32<0x31, "DCR">;
def DCRidx : CountIdx32<0x31, "DCR">;
}
let mayLoad = 0, Defs = FLMV in {
def CLRmem : CountMem32<0x32, "CLR">;
def CLRidx : CountIdx32<0x32, "CLR">;
}
let Defs = MV in {
def IVRmem : CountMem32<0x33, "IVR">;
def IVRidx : CountIdx32<0x33, "IVR">;
}
let Defs = FLMV in {
def SRRmem : CountMem32<0x34, "SRR">;
def SRRidx : CountIdx32<0x34, "SRR">;
}
// CenREE (rmw-mem.s): 0x35 with an odd high nibble is SLR on memory, direct
// and indexed. Link takes the bit shifted out and Fault is set when the sign
// changes, as for the register SLR.
let Defs = FLMV in {
def SLRmem : CountMem32<0x35, "SLR">;
def SLRidx : CountIdx32<0x35, "SLR">;
}

//===----------------------------------------------------------------------===//
// One-byte forms
//===----------------------------------------------------------------------===//

// OneByteOp, as for the control ops.
// The byte forms work on AL (webCenREE dr: REG.AL). INAB/DCAB add or subtract
// 1, CLAB writes 0, IVAB inverts, SRAB is an arithmetic shift right by 1 and
// SLAB a shift left by 1. They are one byte shorter than the explicit
// INRB AL,0 family, which selection uses because it takes any byte register.
// The word forms do the same to A, and INX/DCX to X.
//
// The AsmPrinter swaps one of these in (compressInst) once registers are
// known: the count op on A or AL with a count of 0 has the same result and
// sets the same flags, so nothing that reads the flags can tell them apart
// (for SRR/SRA, checked in CenREE: webCenREE's ISA table gets SRR wrong).
// ADD A,A,1 is not INA: one adds a literal, the other adds 1.
// Hand-written assembly is emitted as written.
multiclass AccUnary<bits<4> lo, string name, Instruction wordOp,
                    Instruction byteOp, list<Register> flags, bit reads = 1> {
  let Uses = !if(reads, [rA], []<Register>), Defs = !listconcat([rA], flags),
      hasSideEffects = 0 in
  def NAME : OneByteOp<{0b0011, lo}, name>;
  let Uses = !if(reads, [rAL], []<Register>), Defs = !listconcat([rAL], flags),
      hasSideEffects = 0 in
  def NAME # "B" : OneByteOp<{0b0010, lo}, name # "B">;
  let isCompressOnly = true in {
    def : CompressPat<(wordOp rA, 0), (!cast<Instruction>(NAME))>;
    def : CompressPat<(byteOp rAL, 0), (!cast<Instruction>(NAME # "B"))>;
  }
}
defm INA : AccUnary<0x8, "INA", INR, INRB, FLMV>;  // Increment Accumulator by 1
defm DCA : AccUnary<0x9, "DCA", DCR, DCRB, FLMV>;  // Decrement Accumulator by 1
// Clear Accumulator
defm CLA : AccUnary<0xA, "CLA", CLR, CLRB, FLMV, /*reads=*/0>;
// IVRB has no count field.
let Uses = [rA], Defs = [rA, rM, rV], hasSideEffects = 0 in
def IVA : OneByteOp<0x3B, "IVA">;        // Invert Accumulator
let Uses = [rAL], Defs = [rAL, rM, rV], hasSideEffects = 0 in
def IVAB : OneByteOp<0x2B, "IVAB">;      // Invert Accumulator (Byte mode)
let isCompressOnly = true in {
def : CompressPat<(IVR rA, 0), (IVA)>;
def : CompressPat<(IVRB rAL), (IVAB)>;
}
defm SRA : AccUnary<0xC, "SRA", SRR, SRRB, FLMV>;  // Shift Accumulator Right
defm SLA : AccUnary<0xD, "SLA", SLR, SLRB, FLMV>;  // Shift Accumulator Left
let Uses = [rX], Defs = [rX, rF, rL, rM, rV], hasSideEffects = 0 in {
def INX : OneByteOp<0x3E, "INX">;        // Increment X Register
def DCX : OneByteOp<0x3F, "DCX">;        // Decrement X Register
}
let isCompressOnly = true in {
def : CompressPat<(INR rX, 0), (INX)>;
def : CompressPat<(DCR rX, 0), (DCX)>;
}

//===----------------------------------------------------------------------===//
// ALU
//===----------------------------------------------------------------------===//

// There are two types of double-register operations, explicit and implicit.
// Explicit register instructions are two-byte instructions with the source
// register and destination addresses contained in the second byte.
// Instruction: <| 5(4) |opcode| sr | dr |>
// opcode = 8 bits
// sr = 4 bits
// dr = 4 bits
//------------------------------------//
// Word operation flavor of opcode. Both nibbles even: webCenREE rrfetchw
// mode 0 reads two word registers. Odd nibbles are the literal and indexed
// forms (DoubleRegImm32, XFRidx and friends).
class DoubleReg16<bits<8> opcode, string opstr>
      : SingleArg16HL<opcode, (outs GPR:$arglnibble), (ins GPR:$arghnibble),
                     opstr, "$arghnibble,$arglnibble"> { }
// Word ALU ops read the destination too, with the same operand order as the
// byte forms: SUB src,dst is dst = src - dst.
class DoubleReg16RMW<bits<8> opcode, string opstr>
      : SingleArg16HL<opcode, (outs GPR:$arglnibble),
                      (ins GPR:$arghnibble, GPR:$base),
                      opstr, "$arghnibble,$arglnibble"> {
  let Constraints = "$arglnibble = $base";
  let hasSideEffects = 0;
  let mayLoad = 0;
  let mayStore = 0;
}
// Byte operation flavor. webCenREE rrfetchb reads both nibbles as byte
// register numbers (AL is 1, BU is 2); the byte form has no literal or
// indexed modes, so odd nibbles are registers here.
class DoubleReg16B<bits<8> opcode, string opstr>
      : SingleArg16HL<opcode, (outs GPRB:$arglnibble), (ins GPRB:$arghnibble),
                     opstr, "$arghnibble,$arglnibble"> { }
// Byte ALU ops read the destination as well as writing it: dst = dst op src,
// except SUBB, which is dst = src - dst (flags_a8vmfl(src, dst, 1)). $base is
// the incoming value of the destination register.
class DoubleReg16BRMW<bits<8> opcode, string opstr>
      : SingleArg16HL<opcode, (outs GPRB:$arglnibble),
                      (ins GPRB:$arghnibble, GPRB:$base),
                      opstr, "$arghnibble,$arglnibble"> {
  let Constraints = "$arglnibble = $base";
  let hasSideEffects = 0;
  let mayLoad = 0;
  let mayStore = 0;
}

// A word ALU op (0x5n) and its byte twin (0x4n).
multiclass AluOp<bits<4> lo, string name> {
  def NAME : DoubleReg16RMW<{0b0101, lo}, name>;
  def NAME # "B" : DoubleReg16BRMW<{0b0100, lo}, name # "B">;
}

// The two-address pass may swap source and destination of all but SUB to
// leave the result where it is wanted.
// ADD and SUB replace all four flags (flags_a*vmfl). AND, OR and XOR do
// too: flags_n*vmfl clears Link and sets Fault from a sign change, even
// though the fl label on those opcodes says MV.
let Defs = FLMV in {
let isCommutable = 1 in
defm ADD : AluOp<0x0, "ADD">;            // Add
defm SUB : AluOp<0x1, "SUB">;            // Subtract
let isCommutable = 1 in {
defm AND : AluOp<0x2, "AND">;            // AND
defm ORI : AluOp<0x3, "ORI">;            // OR Inclusive
defm ORE : AluOp<0x4, "ORE">;            // OR Exclusive
}
}

// 5x extended form. The low bit of each nibble is a mode, not a register.
// This def is mode 2: source nibble odd, destination nibble even, then a
// big-endian imm16. webCenREE rrfetchw reads $src (low bit ignored) and the
// literal, and writes $dst. ADD is dst = src + imm. Phire `50 54 ff ec` is
// ADD X, X, 0xffec. The even/even register form is DoubleReg16, so the two
// encodings do not alias. The literal forms write the same flags as the
// register forms.
// DstRC narrows the destination for MULimmLo and DIVimmLo. ImmOp is sabs16
// for ADD and SUB, whose literal is an addend, so it prints signed.
class DoubleRegImm32<bits<8> opcode, string opstr,
                     RegisterClass DstRC = GPR, Operand ImmOp = abs16>
      : RRW32<opcode, (outs DstRC:$dst), (ins GPR:$src, ImmOp:$imm), opstr,
              "$src,$dst,$imm"> {
  let hasSideEffects = 0;
  let mayLoad = 0;
  let mayStore = 0;
  let Defs = FLMV;
  bits<4> src;
  bits<4> dst;
  bits<16> imm;
  let Hi = {src{3-1}, 1};
  let Lo = dst;
  let Word = imm;
}
// isReMaterializable lets isReMaterializableImpl accept the one ADDimm that
// is safe to repeat: a stack slot's address (frame index plus a constant)
// whose flag writes are dead. Any other ADDimm stays rejected.
let isReMaterializable = 1 in
def ADDimm : DoubleRegImm32<0x50, "ADD", GPR, sabs16>;
// Same literal tail: odd high nibble, even destination, big-endian imm16.
// load7: `51 10 7f ff` sub A,A; `52 10 00 02` and A,A; `53 10 00 01` or A,A;
// `53 32 00 03` or B,B; `54 10 00 02` xor A,A. `77 32 00 0a` is multiply
// and `78 32 01 90` is divide. load7's text swaps those two names; the
// wiki's 0x78 row is DIV.
def SUBimm : DoubleRegImm32<0x51, "SUB", GPR, sabs16>;
def ANDimm : DoubleRegImm32<0x52, "AND">;
def ORIimm : DoubleRegImm32<0x53, "ORI">;
def OREimm : DoubleRegImm32<0x54, "ORE">;

// The memory-source modes of the same opcodes (rrfetchw). The word read
// takes the place of the register form's source: the result is
// mem op reg, and SUB is mem - reg.
//   Mode 1, source nibble even, destination odd, then a big-endian address:
//   dst = mem[addr] op src. `50 21 29 8f` is ADD (0x298f),B,A.
//   Mode 3, both odd, then a big-endian displacement:
//   dst = mem[base + disp] op dst. `50 51 00 04` is ADD (X),A,4.
// CenREE (alu-mem.s): for each of the five operations in both modes, the
// result and all four flags equal the register form OP r,dst with the
// memory word in r. A memory form takes 28 or 29 microcycles against 43 or
// 44 for a load and the register form. Code generation uses only mode 3,
// in the spill fold (foldMemoryOperandImpl); mode 1 is for the assembler.
class AluMem32<bits<8> opcode, string opstr>
      : RRW32<opcode, (outs GPR:$dst), (ins GPR:$src, abs16:$addr), opstr,
              "(${addr}),$src,$dst"> {
  let hasSideEffects = 0;
  let mayLoad = 1;
  let mayStore = 0;
  let Defs = FLMV;
  bits<4> src;
  bits<4> dst;
  bits<16> addr;
  let Hi = {src{3-1}, 0};
  let Lo = {dst{3-1}, 1};
  let Word = addr;
}
class AluIdx32<bits<8> opcode, string opstr>
      : RRW32<opcode, (outs GPR:$dst), (ins GPR:$base, sabs16:$disp, GPR:$in),
              opstr, "(${base}),$dst,$disp"> {
  let Constraints = "$dst = $in";
  let hasSideEffects = 0;
  let mayLoad = 1;
  let mayStore = 0;
  let Defs = FLMV;
  bits<4> base;
  bits<4> dst;
  bits<16> disp;
  let Hi = {base{3-1}, 1};
  let Lo = {dst{3-1}, 1};
  let Word = disp;
}
def ADDmem : AluMem32<0x50, "ADD">;
def ADDidx : AluIdx32<0x50, "ADD">;
def SUBmem : AluMem32<0x51, "SUB">;
def SUBidx : AluIdx32<0x51, "SUB">;
def ANDmem : AluMem32<0x52, "AND">;
def ANDidx : AluIdx32<0x52, "AND">;
def ORImem : AluMem32<0x53, "ORI">;
def ORIidx : AluIdx32<0x53, "ORI">;
def OREmem : AluMem32<0x54, "ORE">;
def OREidx : AluIdx32<0x54, "ORE">;

//===----------------------------------------------------------------------===//
// Transfers
//===----------------------------------------------------------------------===//

// XFR sets Minus and Value from the value moved and leaves Fault and Link.
let hasSideEffects = 0, mayLoad = 0, mayStore = 0, Defs = MV in
def XFR : DoubleReg16<0x55, "XFR">;     // Transfer
let hasSideEffects = 0, mayLoad = 0, mayStore = 0, Defs = MV in
def XFRB : DoubleReg16B<0x45, "XFRB">;  // Transfer (Byte mode)

// XFR literal ignores the source register. Phire writes the destination
// into both nibbles and sets the source nibble's low bit: `55 98 f2 00`
// is mov Z, 0xf200. $dst is an output so the assembler and instruction
// selection share this record. The pattern is under Constants below.
// Same Minus/Value update as XFR. A dead Minus/Value write is not a
// result, so a second copy is safe and smaller than a spill plus reload.
// isReMaterializableImpl allows those dead defs; a live one still is not.
let hasSideEffects = 0, mayLoad = 0, mayStore = 0, isMoveImm = 1,
    isAsCheapAsAMove = 1, isReMaterializable = 1, Defs = MV in
def XFRimm : RRW32<0x55, (outs GPR:$dst), (ins abs16:$imm), "XFR",
                   "$dst,$imm"> {
  bits<4> dst;
  bits<16> imm;
  let Hi = {dst{3-1}, 1};
  let Lo = dst;
  let Word = imm;
}

// Mode 3, both nibbles odd: dst <- word at (base + big-endian imm16).
// webCenREE rrfetchw adds get_rw(high) to the literal and loads low from
// there. The inverse of STRidx, and loadRegFromStackSlot's reload with S
// as the base and a frame index as the displacement. A load of an incoming
// argument slot can be repeated in place of a spill (isReMaterializableImpl)
// or folded into an ALU source there (foldMemoryOperandImpl).
let hasSideEffects = 0, mayLoad = 1, mayStore = 0, Defs = MV,
    isReMaterializable = 1, canFoldAsLoad = 1 in
def XFRidx : RRW32<0x55, (outs GPR:$dst), (ins GPR:$base, sabs16:$disp),
                   "XFR", "(${base}),$dst,$disp"> {
  bits<4> dst;
  bits<4> base;
  bits<16> disp;
  let Hi = {base{3-1}, 1};
  let Lo = {dst{3-1}, 1};
  let Word = disp;
}

// Mode 1 of rrfetchw: high nibble even, low nibble odd, then a big-endian
// address. The low bit of each nibble is the mode. rrfetchw fetches the
// address word, loads the word at that address, and set_rw writes it to
// the low nibble (bit 0 ignored). XFR replaces that with the loaded word,
// so the high nibble is not a second operand. Both nibbles name the
// destination, matching STRmem (`d6 89 92 b7` stores Z; `55 89 92 b7`
// loads Z). The result is any word register, not only A.
let hasSideEffects = 0, mayLoad = 1, mayStore = 0, Defs = MV in
def XFRabs : RRW32<0x55, (outs GPR:$dst), (ins abs16:$addr), "XFR",
                   "(${addr}),$dst"> {
  bits<4> dst;
  bits<16> addr;
  let Hi = {dst{3-1}, 0};
  let Lo = {dst{3-1}, 1};
  let Word = addr;
}

//===----------------------------------------------------------------------===//
// Multiply and divide
//===----------------------------------------------------------------------===//

// Register form is the two-address word ALU: both nibbles even, the
// destination is read and written, and all four flags are replaced
// (ArithFLMV). MUL src,dst is an unsigned 32-bit product of dst * src.
// webCenREE prints a pair when the destination nibble has bit 1 clear:
//   A:B, X:Y, Z:S, C:P — high 16 in the named register, low 16 in the next.
// B, Y, S, and P are written alone, and that register is the low 16.
// Z would clobber S and C would clobber P. The assembler still accepts
// every word register. An i16 product is the low half, so codegen uses
// MULlo / MULimmLo and only allocates B or Y as the destination.
// A widened multiply needs both halves. MULAB is that form with the
// destination fixed as A, so the low half is written to B. An i16 product
// is MULB, destination fixed as B, so only the low half is written. B and
// Y are the only registers that receive a low half, and they are also
// argument registers, so a MulLo class cannot be allocated while those
// arguments are still live.
// DIV uses the same pair write as MUL. The 32-bit result is the remainder
// in the high half and the quotient in the low half. A destination whose
// nibble has bit 1 clear (A, X, Z, C) leaves the remainder in that register
// and the quotient in the next one. B, Y, S, and P are written alone, and
// that register is the quotient. rem-O0's DIV B,X left i % 10 in X; treating
// X as the quotient made the reconstructed remainder i - (i % 10) * 10.
// An i16 quotient therefore uses DIVB / DIVimmLo, the same way an i16
// product uses MULB / MULimmLo. The register form still reads the dividend
// from the destination: DIVB is B = B / src. The literal form is
// three-address, like ADDimm: dst = src / imm. MULlo, MULAB, MULB, DIVB and
// the Lo literal forms are in CPU6InstrCompiler.td.
let Defs = FLMV, isCommutable = 1 in
def MUL : DoubleReg16RMW<0x77, "MUL">;
let Defs = FLMV in
def DIV : DoubleReg16RMW<0x78, "DIV">;
def MULimm : DoubleRegImm32<0x77, "MUL">;
def DIVimm : DoubleRegImm32<0x78, "DIV">;
// Odd/odd is indexed, not another imm16. load7 `78 93 00 1c` is
// div B, [Z+0x001c], B. Wiki: dest <- dest / index(src). High nibble
// is the index with its low bit set. Low nibble is the destination
// with its low bit set. The tail is a big-endian displacement.
// The literal form keeps the destination even, so the two do not alias.
let Defs = FLMV, hasSideEffects = 0, mayLoad = 1, mayStore = 0 in
def DIVidx : RRW32<0x78, (outs), (ins GPR:$src, GPR:$dst, disp16:$disp),
                   "DIV", "(${src}),$dst,$disp"> {
  bits<4> src;
  bits<4> dst;
  bits<16> disp;
  let Hi = {src{3-1}, 1};
  let Lo = {dst{3-1}, 1};
  let Word = disp;
}

//===----------------------------------------------------------------------===//
// One-byte register forms
//===----------------------------------------------------------------------===//

// OneByteOp, as for the control ops.
// webCenREE sr: REG.A, dr: the named register; the byte forms use the low
// bytes. AAB is B = A + B, SAB is B = A - B (same src - dst order as SUB),
// NAB is B = A & B, and XAx copies A into x. XAS/XASB write the stack
// pointer (or its low byte). Each is the two-register op from A into that
// register, which the AsmPrinter swaps for it (see AccUnary).
multiclass RegPairOp<bits<4> lo, string name, Register dst, Register dstL,
                     list<Register> flags, bit readsDst, Instruction wordOp,
                     Instruction byteOp> {
  let Uses = !if(readsDst, [rA, dst], [rA]), Defs = !listconcat([dst], flags),
      hasSideEffects = 0 in
  def NAME : OneByteOp<{0b0101, lo}, name>;
  let Uses = !if(readsDst, [rAL, dstL], [rAL]),
      Defs = !listconcat([dstL], flags), hasSideEffects = 0 in
  def NAME # "B" : OneByteOp<{0b0100, lo}, name # "B">;
  let isCompressOnly = true in {
    def : CompressPat<(wordOp dst, rA), (!cast<Instruction>(NAME))>;
    def : CompressPat<(byteOp dstL, rAL), (!cast<Instruction>(NAME # "B"))>;
  }
}
defm AAB : RegPairOp<0x8, "AAB", rB, rBL, FLMV, 1, ADD, ADDB>; // Add A to B
defm SAB : RegPairOp<0x9, "SAB", rB, rBL, FLMV, 1, SUB, SUBB>; // Subtract
defm NAB : RegPairOp<0xA, "NAB", rB, rBL, FLMV, 1, AND, ANDB>; // AND A and B
defm XAX : RegPairOp<0xB, "XAX", rX, rXL, MV, 0, XFR, XFRB>;   // A to X
defm XAY : RegPairOp<0xC, "XAY", rY, rYL, MV, 0, XFR, XFRB>;   // A to Y
defm XAB : RegPairOp<0xD, "XAB", rB, rBL, MV, 0, XFR, XFRB>;   // A to B
defm XAZ : RegPairOp<0xE, "XAZ", rZ, rZL, MV, 0, XFR, XFRB>;   // A to Z
defm XAS : RegPairOp<0xF, "XAS", rS, rSL, MV, 0, XFR, XFRB>;   // A to S

//===----------------------------------------------------------------------===//
// Constants
//===----------------------------------------------------------------------===//

// An i16 constant selects the same XFRimm the assembler parses.
def : Pat<(i16 imm:$imm), (XFRimm imm:$imm)>;

// CLR r,n writes n (0-15) in two bytes. It beats the four-byte XFR.
let AddedComplexity = 1 in
def : Pat<(i16 imm16_0to15:$n), (CLR (count_as_i8 $n))>;

// There is no byte literal form outside AL and BL, so a byte constant is the
// low half of a word XFR. CLRB r,n writes 0-15 and beats that.
def : Pat<(i8 imm:$imm),
          (EXTRACT_SUBREG (XFRimm (imm8_as_16 imm:$imm)), sub_lo)>;
let AddedComplexity = 1 in
def : Pat<(i8 imm8_0to15:$n), (CLRB imm:$n)>;

//===----------------------------------------------------------------------===//
// Extensions and subregisters
//===----------------------------------------------------------------------===//

def : Pat<(i16 (anyext GPRB:$src)), ByteInWord>;
def : Pat<(i8 (trunc GPR:$src)), (EXTRACT_SUBREG GPR:$src, sub_lo)>;

// A byte in the low half sign-extends with a shift of 8 each way. SLR moves
// bit 7 into bit 15 and the arithmetic SRR fills from it. The count nibble
// is the distance minus one, so 7 shifts by 8. That is four bytes; the
// AND/ORE/ADD sequence was twelve. Zero-extend stays AND with 255. When that
// AND is already in place, the assembler printer clears the high byte with
// CLRB instead: a copy plus CLRB is the same four bytes as the AND and adds
// a live range. CLRB writes Value from the 0 it stored, so those flags are
// not a test of the word. setcc expands to its own compare.
def : Pat<(i16 (zext GPRB:$src)), (ANDimm ByteInWord, 255)>;
def : Pat<(sext_inreg GPR:$src, i8), (SRR (SLR GPR:$src, 7), 7)>;
def : Pat<(i16 (sext GPRB:$src)), (SRR (SLR ByteInWord, 7), 7)>;

// bswap of a word exchanges the two byte halves. RLR and RRR rotate through
// Link, so a count of 8 is a 17-bit rotate and not this. An i32 or wider
// bswap is split by the type legalizer into these, with the halves swapped.
// The combiner also rewrites (x << 8) | (x >> 8) into this node while it is
// legal, so it has to select.
def : Pat<(bswap GPR:$src), SwapHalves>;

//===----------------------------------------------------------------------===//
// Word arithmetic
//===----------------------------------------------------------------------===//

// A commutative ALU op (add, and, or, xor) on words and bytes.
// Register/register ALU is two-address: `ADD B,X` reads and writes X. The
// first operand is the source nibble, the second the destination's incoming
// value. With a literal, mode 2 writes dst = src op imm. A byte with a
// literal runs the word literal form on the containing register and keeps
// the low byte; the carry out of bit 7 lands in the upper half, which
// nothing reads.
multiclass AluPats<SDNode op, Instruction rr, Instruction rrB,
                   Instruction rimm> {
  def : Pat<(op GPR:$a, GPR:$b), (rr GPR:$a, GPR:$b)>;
  def : Pat<(op GPRB:$a, GPRB:$b), (rrB GPRB:$a, GPRB:$b)>;
  def : Pat<(op GPR:$src, (i16 imm:$imm)), (rimm GPR:$src, imm:$imm)>;
  def : Pat<(op GPRB:$src, (i8 imm:$imm)),
            (EXTRACT_SUBREG (rimm ByteInWord, (imm8_as_16 imm:$imm)), sub_lo)>;
}

// A register minus a constant is an add of the negated constant; the
// AsmPrinter emits INR/DCR when that add is in place and the magnitude is at
// most 16. Selection keeps ADDimm so the allocator may give the result its
// own register.
defm : AluPats<add, ADD, ADDB, ADDimm>;
defm : AluPats<and, AND, ANDB, ANDimm>;
defm : AluPats<or, ORI, ORIB, ORIimm>;
defm : AluPats<xor, ORE, OREB, OREimm>;
// SUB is dst = src - dst, so a - b keeps b in the destination. Its literal
// form is dst = imm - src.
def : Pat<(sub GPR:$a, GPR:$b), (SUB GPR:$a, GPR:$b)>;
def : Pat<(sub (i16 imm:$imm), GPR:$src), (SUBimm GPR:$src, imm:$imm)>;
// IVR ignores its count nibble. SLR r,n shifts left by n + 1, and SRR r,n
// shifts right arithmetically by n + 1. There is no logical right shift: a
// constant one is SRR plus a mask (below), and a variable one is the one-bit
// loop in EmitOneBitLoop.
let AddedComplexity = 1 in {
def : Pat<(not GPR:$r), (IVR GPR:$r, 0)>;
def : Pat<(shl GPR:$r, shamt16_1to15:$n), (SLR GPR:$r, (count_minus1 $n))>;
def : Pat<(sra GPR:$r, shamt16_1to15:$n), (SRR GPR:$r, (count_minus1 $n))>;
// Built here rather than by rewriting the node to an arithmetic shift and an
// AND. That rewrite is turned back into a logical shift by the combiner, and
// legalization never finishes. A longer RRR is not this either: it rotates
// the shifted-out bits back through Link.
def : Pat<(srl GPR:$r, shamt16_1to15:$n),
          (ANDimm (SRR GPR:$r, (count_minus1 $n)), (srl_mask16 $n))>;
// RLR and RRR rotate through Link, so they are not rotl or rotr. The other
// distance is 16 - n. SLR shifts zeros in. SRR sign-fills, and the mask
// keeps the bits that wrapped. A rotate by 8 is the byte exchange below.
def : Pat<(rotl GPR:$r, shamt16_1to15:$n),
          (ORI (SLR GPR:$r, (count_minus1 $n)),
               (ANDimm (SRR GPR:$r, (rot16_other_count $n)),
                       (rot_low_mask $n)))>;
def : Pat<(rotr GPR:$r, shamt16_1to15:$n),
          (ORI (ANDimm (SRR GPR:$r, (count_minus1 $n)), (srl_mask16 $n)),
               (SLR GPR:$r, (rot16_other_count $n)))>;
}

// rotl and rotr by 8 are a byte exchange, the same node as bswap. This has
// to beat the shift-or above, which also matches a count of 8.
let AddedComplexity = 16 in {
def : Pat<(rotl GPR:$src, (i16 8)), SwapHalves>;
def : Pat<(rotr GPR:$src, (i16 8)), SwapHalves>;
}

//===----------------------------------------------------------------------===//
// Byte arithmetic
//===----------------------------------------------------------------------===//

// The byte result of an AND with a word literal: the mask is applied to a
// word that holds the byte in its low half. The high half is undefined and
// the extract keeps only the byte.
class AndInWord<dag byte, dag mask> {
  dag Val = (EXTRACT_SUBREG
                (ANDimm (REG_SEQUENCE GPR, byte, sub_lo,
                                      (i8 (IMPLICIT_DEF)), sub_hi),
                        mask),
                sub_lo);
}

// add, and, or and xor are AluPats above. SUBB is dst = src - dst, so a - b
// keeps b in the destination. SUB's literal form on the containing register
// is a constant minus a byte.
def : Pat<(sub GPRB:$a, GPRB:$b), (SUBB GPRB:$a, GPRB:$b)>;
def : Pat<(sub (i8 imm:$imm), GPRB:$src),
          (EXTRACT_SUBREG (SUBimm ByteInWord, (imm8_as_16 imm:$imm)), sub_lo)>;

// INRB/DCRB/IVRB/SLRB/SRRB are two bytes and beat the four-byte word literal
// forms. INRB and DCRB add or subtract n + 1. IVRB has no count. SLRB r,n
// shifts left by n + 1, and SRRB r,n shifts right arithmetically by n + 1.
// Amounts of 8 and up are poison for i8.
let AddedComplexity = 1 in {
def : Pat<(add GPRB:$r, imm8_1to16:$n), (INRB GPRB:$r, (count_minus1 $n))>;
def : Pat<(add GPRB:$r, imm8_m16tom1:$n),
          (DCRB GPRB:$r, (neg_count_minus1 $n))>;
def : Pat<(not GPRB:$r), (IVRB GPRB:$r)>;
def : Pat<(shl GPRB:$r, shamt8_1to7:$n), (SLRB GPRB:$r, (count_minus1 $n))>;
def : Pat<(sra GPRB:$r, shamt8_1to7:$n), (SRRB GPRB:$r, (count_minus1 $n))>;
def : Pat<(srl GPRB:$r, shamt8_1to7:$n),
          AndInWord<(SRRB GPRB:$r, (count_minus1 $n)), (srl_mask8 $n)>.Val>;
// Same shift-or as a word, on the byte.
def : Pat<(rotl GPRB:$r, shamt8_1to7:$n),
          (ORIB (SLRB GPRB:$r, (count_minus1 $n)),
                AndInWord<(SRRB GPRB:$r, (rot8_other_count $n)),
                          (rot_low_mask $n)>.Val)>;
def : Pat<(rotr GPRB:$r, shamt8_1to7:$n),
          (ORIB AndInWord<(SRRB GPRB:$r, (count_minus1 $n)),
                          (srl_mask8 $n)>.Val,
                (SLRB GPRB:$r, (rot8_other_count $n)))>;
}
