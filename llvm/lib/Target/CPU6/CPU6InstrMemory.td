//===-- CPU6InstrMemory.td - CPU6 stack and memory ---------*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

//===----------------------------------------------------------------------===//
// Stack
//===----------------------------------------------------------------------===//

// Push or pop a run of bytes through S. The high nibble names the first
// register. The low nibble is one less than the number of bytes moved, so
// 5 means 6 bytes and 1 means 2. An even count covers whole words:
// `7e 45` is `STK X,5` and pushes X, Y, Z; `7e 81` is `STK Z,1` and pushes Z.
// STK walks down from the end of that run and leaves S pointing at the
// first byte. POP uses the same operand byte (`7f 45`, `7f 81`), fills the
// registers from S upward, and moves S back.
// STK reads the named register (and, at the prologue, the rest of the run as
// implicit uses). POP writes it. S is both: the instruction reads the old
// pointer and leaves the new one. The assembler syntax stays `STK X,5`.
let Uses = [rS], Defs = [rS], hasSideEffects = 0, mayLoad = 0, mayStore = 1 in
def STK : SingleArg16HL<0x7E, (outs),
                        (ins GPR:$arghnibble, uimm4:$arglnibble),
                        "STK", "$arghnibble,$arglnibble">;
let Uses = [rS], Defs = [rS], hasSideEffects = 0, mayLoad = 1, mayStore = 0 in
def POP : SingleArg16HL<0x7F, (outs GPR:$arghnibble),
                        (ins uimm4:$arglnibble),
                        "POP", "$arghnibble,$arglnibble">;

//===----------------------------------------------------------------------===//
// Memory
//===----------------------------------------------------------------------===//

//------------------------------------//
// Memory reference instructions in CPU6 are a bit strange. They range from
// 3 instruction lengths. 8, 16, and 24 bits. They are separated in the EE200
// book as 4 bit opcodes and an M code. The M code will dictate the 
// possible length of instructions (there can be multiple), as well as
// how to interpret the operands. The M codes are as follows:
//  ----------   M -------------
// 0 - Literal "op"; Operand is an immediate and is 16 bits
// 1 - Direct "(op)"; Operand is a 16 bit address pointer, and as such is 16 bits
// 2 - Indirect "((op))"; Operand is a 16 bit address pointer that will be dereferenced.
//               Meaning the address we're pointing to will be followed once more
//               and data will be read from there. It's also 16 bits in length
// 3 - Relative "(PC)+b"; Operand is an 8 bit address that is treated as a displacement to
//               be applied to the program counter
// 4 - Relative Indirect; "((PC)+b)"; Same as above, but the data at address+displacement 
//                        will be treated as a pointer which will be accessed.
// 5 - Indexed Addressing; This is how all register addressing and modes
//                         of doing so are defined. The layout looks like this.
// | opcode  |   5    |   r   |    M'   |   displacement   |
// |    upper byte    |    middle byte  |    lower byte    |
// 
//         ----------   M' -------------
//         r is the register operand and M' is as follows:
//         0 "(r)" - Use register directly as address
//         1 "(r)" - Use register as address and increment after use
//         2 "(r-dec)" - Decrement register and use as address
//         3 - Unused
//         4 "((r))" - Use register as indirect address
//         5 "((r)), inc" - Use register as indirect address and increment after use
//         6 "((r-dec))" - Decrement register and use as indirect address
//         7 - Not used
//		--- 16 bit instructions above, 24 bit below
//         8 "(r+disp)" - Add displacement byte to register and use as direct address
//         9 "(r+disp), inc" - Add displacement byte and use as direct address, then increment register
//         A "(r-dec+disp)" - Decrement register, add displacement byte, and use as direct address
//         B - Not used
//         C "((r+disp))" - Add displacement byte to register, and use as indirect address
//         D "((r+disp)), inc" - Add displacement to register, and use as indirect address, the increment register after
//         E "((r-dec+disp))" - Decrement register, add displacement byte, and use as indirect address
//         F - Not used
//     webCenREE lea_mod: bit 3 of m' adds the displacement byte, bit 2 reads
//     the address from memory (a word), and the low two bits step the
//     register (1 increment after, 2 decrement before). CenREE: mode C on X
//     loaded through the word at X+disp and left X unchanged.
//     !!IMPORTANT!! - Inc/decrementing will be by 1 or 2, depending on if instruction
//                     is used in byte or word mode
// 
// 8 - Register addressing; Operation layout is as follows
// | opcode | 8-F  |        The low order nibble is used as follows:
// |     byte      |            8 - A Register
//                              9 - B Register
//                              A - X Register
//                              B - Y Register
//                              C - Z Register
//                              D - S Register
//                              E - C Register
//                              F - P Register
//  
//------------------------------------//
// Loads and stores through A and B. Byte: LDAB 0x8x and STAB 0xAx move AL,
// LDBB 0xCx and STBB 0xEx move BL. Word: LDA 0x9x, STA 0xBx, LDB 0xDx and
// STB 0xFx move A and B (webCenREE dr/sr: REG.AL, REG.BL, REG.A, REG.B). The
// data register is fixed, so it is an implicit def or use rather than an
// operand.
//
// The literal form is the opcode and the value: one byte for the byte ops, a
// big-endian word for the word ops. The load reads it; the store writes it,
// patching the instruction stream.
//
// Modes 1, 2, 9, A, 5 and 6, D and E post-increment or pre-decrement the
// index register (by the operand size, or by two when indirect: the pointer
// is a word), so it is also an output tied to the index. Modes with bit 2
// set (4, 5, 6, C, D, E) and the ((ptr)) forms read a pointer first, so a
// store through them loads as well.
// Opcode is the opcode byte with M = 0.
class DataMemop<string name, int opc, Register reg, bit isload, bit isword> {
    string Name = name;
    int Opcode = opc;
    Register Reg = reg;
    bit IsLoad = isload;
    bit IsWord = isword;
}
// 0x88-0x8F style: the address is the named word register.
class RegDirect<string sfx, Register reg, bits<4> m> {
    string Sfx = sfx;
    Register Reg = reg;
    bits<4> M = m;
}

foreach OP = [
            DataMemop<"LDAB", 0x80, rAL, 1, 0>,
            DataMemop<"LDA",  0x90, rA,  1, 1>,
            DataMemop<"STAB", 0xA0, rAL, 0, 0>,
            DataMemop<"STA",  0xB0, rA,  0, 1>,
            DataMemop<"LDBB", 0xC0, rBL, 1, 0>,
            DataMemop<"LDB",  0xD0, rB,  1, 1>,
            DataMemop<"STBB", 0xE0, rBL, 0, 0>,
            DataMemop<"STB",  0xF0, rB,  0, 1>
        ] in {
  defvar DataDefs = !if(OP.IsLoad, [OP.Reg], []<Register>);
  defvar DataUses = !if(OP.IsLoad, []<Register>, [OP.Reg]);
  defvar IsStore = !not(OP.IsLoad);
  // Every one of these is AOP.XFR: Minus and Value follow the value moved.
  let Defs = !listconcat(DataDefs, MV), Uses = DataUses, hasSideEffects = 0 in {
    let mayLoad = 0, mayStore = IsStore in {
      if OP.IsWord then
        def OP.Name#_0 : MemOp24<OP.Opcode, (outs), (ins abs16:$arg), OP.Name,
                                 "$arg">;
      else
        def OP.Name#_0 : MemOp16<OP.Opcode, (outs), (ins i8imm:$arg), OP.Name,
                                 "$arg">;
    }
    defm OP.Name : MemModes<OP.Opcode, OP.Name, OP.IsLoad, IsStore>;
  }

  foreach R = [RegDirect<"A", rA, 0x8>, RegDirect<"B", rB, 0x9>,
               RegDirect<"X", rX, 0xA>, RegDirect<"Y", rY, 0xB>,
               RegDirect<"Z", rZ, 0xC>, RegDirect<"S", rS, 0xD>,
               RegDirect<"C", rC, 0xE>, RegDirect<"P", rP, 0xF>] in
    let Defs = !listconcat(DataDefs, MV), Uses = !listconcat(DataUses, [R.Reg]),
        hasSideEffects = 0, mayLoad = OP.IsLoad, mayStore = IsStore in
    def OP.Name#_#R.Sfx : OneByteOp<!add(OP.Opcode, R.M), OP.Name#"_"#R.Sfx>;
}

// LDX 0x6x and STX 0x6x+8 move X (webCenREE dr/sr: REG.X) with the same
// modes and operand rules as LDA/STA, minus register-direct: 0x66 is SVC and
// 0x67 is the MEM. group.
foreach OP = [
            DataMemop<"LDX", 0x60, rX, 1, 1>,
            DataMemop<"STX", 0x68, rX, 0, 1>
        ] in {
  defvar IsStore = !not(OP.IsLoad);
  let Defs = !listconcat(!if(OP.IsLoad, [OP.Reg], []<Register>), MV),
      Uses = !if(OP.IsLoad, []<Register>, [OP.Reg]), hasSideEffects = 0 in {
    let mayLoad = 0, mayStore = IsStore in
    def OP.Name#_0 : MemOp24<OP.Opcode, (outs), (ins abs16:$arg), OP.Name,
                             "$arg">;
    defm OP.Name : MemModes<OP.Opcode, OP.Name, OP.IsLoad, IsStore>;
  }
}

// D6. The wiki (OpC_D0-DF) and webCenREE rrsrfetchw agree: the low nibble
// is the value being stored, and the high nibble's low bit picks the mode.
// High even, low odd: store low to a direct address. `d6 89 92 b7` is
// st Z, [0x92b7]. Both odd: store low to (high + big-endian imm16), the
// inverse of the 5x XFR indexed load. `d6 35 00 05` stores X to [B+5]:
// webCenREE writes get_rw(low) to imm + get_rw(high), and its disassembler
// prints the base first. load7's text for that byte reads the nibbles the
// other way round.
// Both-even and left-odd/right-even are the webCenREE rrsrfetchw modes
// added below.
// STR is AOP.XFR, so it sets Minus and Value from the stored word.
let Defs = MV, hasSideEffects = 0, mayLoad = 0, mayStore = 1 in
def STRmem : RRW32<0xD6, (outs), (ins GPR:$src, abs16:$addr), "STR",
                   "$src,(${addr})"> {
  bits<4> src;
  bits<16> addr;
  let Hi = {src{3-1}, 0};
  let Lo = {src{3-1}, 1};
  let Word = addr;
}
// storeRegToStackSlot emits this with S as the base and a frame index as
// the displacement.
let hasSideEffects = 0, mayLoad = 0, mayStore = 1, Defs = MV in
def STRidx : RRW32<0xD6, (outs), (ins GPR:$src, GPR:$base, i16imm:$disp),
                   "STR", "$src,(${base}),$disp"> {
  bits<4> src;
  bits<4> base;
  bits<16> disp;
  let Hi = {base{3-1}, 1};
  let Lo = {src{3-1}, 1};
  let Word = disp;
}

let Defs = MV, hasSideEffects = 0, mayLoad = 0, mayStore = 1 in {
def STRReg : CenturionInst16<(outs), (ins GPR:$src, GPR:$dst), "STR",
                             "$src,$dst"> {
  bits<4> src;
  bits<4> dst;
  let Inst{15-8} = 0xD6;
  let Inst{7-0} = {src, dst};
}
def STRLit : RRW32<0xD6, (outs), (ins GPR:$dst, abs16:$imm), "STR",
                   "$dst,$imm"> {
  bits<4> dst;
  bits<16> imm;
  let Hi = 0b0001;
  let Lo = dst;
  let Word = imm;
}
}

//===----------------------------------------------------------------------===//
// Memory patterns
//===----------------------------------------------------------------------===//

def : Pat<(i16 (load (absaddr abs16:$a))), (XFRabs abs16:$a)>;
def : Pat<(store GPR:$src, (absaddr abs16:$a)),
          (STRmem GPR:$src, abs16:$a)>;

// Word indexed load/store. XFR and STR name the data register, so two loaded
// values can be live together. The byte loads and stores are with LDBYTE in
// CPU6InstrCompiler.td.
def : Pat<(i16 (load (addr GPR:$r, i16imm:$d))),
          (XFRidx GPR:$r, i16imm:$d)>;
def : Pat<(store GPR:$src, (addr GPR:$r, i16imm:$d)),
          (STRidx GPR:$src, GPR:$r, i16imm:$d)>;

def : Pat<(frameaddr GPR:$r, i16imm:$d), (ADDimm GPR:$r, i16imm:$d)>;
// XFRimm's immediate is abs16, so a symbol is fixup_cpu6_abs_16.
def : Pat<(absaddr abs16:$a), (XFRimm abs16:$a)>;
