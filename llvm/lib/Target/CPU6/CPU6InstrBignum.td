//===-- CPU6InstrBignum.td - CPU6 bignum (0x46) ------------*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

//===----------------------------------------------------------------------===//
// Bignum
//===----------------------------------------------------------------------===//

// Opcode family 0x46: `46 llllkkkk ssssmmnn`, then the operand tails, as
// webCenREE decodes them (cen.ts ex_decode; decode_exmode prints them).
//
//   llll, kkkk  Source and destination length-1. 3 is a 4-byte operand (an
//               i32), 7 is 8 bytes (an i64), and 15 is 16 bytes (an i128).
//               1 to 16 bytes are valid.
//               Memory is big-endian: the address names the most significant
//               byte.
//   ssss        Selector, see BigOps below.
//   mm, nn      Source and destination addressing mode:
//                 0 address   a 16-bit big-endian address word             (A)
//                 1 indexed   an index byte, then a disp8                  (X)
//                 2 register  one byte, source in the high nibble and
//                             destination in the low one. Two register
//                             operands share that byte.                    (R)
//                 3 literal   inline bytes, source only. See BNLit.
//   The tails follow the prefix, source first. Selectors 0-8 compute
//   Dest := Dest op Src. CFB (9) swaps the operand order.
//
// Index byte: the base register in the high nibble, whose low bit selects a
// disp16 instead of the disp8 used here, and a second register to add in the
// low nibble, 0 here. webCenREE rejects an odd register nibble.
//
// A def name ends in the source and destination mode: BNA_AA is two address
// words and BNA_RR is two registers. Assembly spells A as `(sym)`, X as
// `(reg),disp` and R as a bare register. Codegen selects every mode. The
// indexed displacement is the signed byte here; a slot that does not fit is
// materialized with ADD and the register form.
//
// Selectors:
//   0 BNA  ADD    Dest := Dest + Src                         F L M V
//   1 BNS  SUB    Dest := Dest - Src                         F L M V
//   2 BNC  CMP    flags of Dest - Src, Dest unchanged        F L M V
//   3 ZAD  MOV    Dest := Src, zero filled if Dest is wider  F M V
//   4 ZSU  NEG    Dest := -Src
//   5 M    SMUL   Dest := Dest * Src, the low bytes of the product
//   6 D    DIV    Dest := Dest / Src, signed, truncated toward zero
//   7 DRM  DIVREM Dest := Dest / Src as D does, and the remainder (sign of
//                 the dividend) is written to the Dest-sized bytes at the
//                 address in A. A is read and left unchanged.
//   8 CTB  TOBIN  9 CFB  FMBIN
// A, S and C are register names, so the first three are spelled BNA, BNS and
// BNC. cen.ts implements only ZAD and CTB. ZAD walks from the least
// significant byte: V is set when every byte written is zero, M follows the
// source sign byte, F is set when the source and final destination sign bytes
// differ in sign, and Link is untouched.
//
// The results of BNA, BNS, BNC, ZSU, M, D and DRM were confirmed on the machine
// (bignum*.c and bnprobe.c in cent_stdlibs), including where DRM puts its
// remainder. They were run on 4 and 8 bytes, with negative values, and with
// Src and Dest at one address (for DRM: the divisor, as the remainder's
// address). The one surprise: DRM writes the remainder after the quotient, but
// with the remainder sent to the Dest bytes the quotient's sign fix also hits
// it, so -22 % 7 gave +1 and 22 % -7 gave -1. A remainder sent to the Src
// bytes was right for every sign combination. The values of the flags other
// than what BNC's users read are not known, so every
// selector that computes lists all of F, L, M and V as clobbered. Codegen
// reads V for == and !=, and Link for unsigned order, as it does after SUB:
// Link set means no borrow.
//
// The 0x46 microcode gets some values wrong, more so at longer lengths, and
// M writes the wrong Fault for two kinds of product. llvm/docs/CPU6Usage.rst
// (Bignum microcode) has the details. A wrong result from an instruction
// whose selector, lengths, operand order and addresses are right is a
// microcode bug: leave the instruction in place, at the width of the IR
// value.

// The prefix shared by every layout: opcode, lengths, selector, modes.
class BNHead<bits<4> sel, bits<2> sm, bits<2> dm> {
  bits<8> Op = 0x46;
  bits<4> l;
  bits<4> k;
  bits<24> Head = {Op, l, k, sel, sm, dm};
}

class BN_AA<bits<4> sel, string name>
      : CPU6Inst56<(outs),
          (ins uimm4:$l, uimm4:$k, abs16_t2:$src, abs16:$dst),
          name, "$l,$k,(${src}),(${dst})">,
        BNHead<sel, 0, 0> {
  bits<16> src;
  bits<16> dst;
  let Inst{55-32} = Head;
  let Inst{31-16} = src;
  let Inst{15-0} = dst;
}

class BN_AX<bits<4> sel, string name>
      : CPU6Inst56<(outs),
          (ins uimm4:$l, uimm4:$k, abs16_t2:$src, GPR:$dbase, simm8:$ddisp),
          name, "$l,$k,(${src}),(${dbase}),$ddisp">,
        BNHead<sel, 0, 1> {
  bits<16> src;
  bits<4> dbase;
  bits<8> ddisp;
  let Inst{55-32} = Head;
  let Inst{31-16} = src;
  let Inst{15-0} = {dbase{3-1}, 0b0, 0b0000, ddisp};
}

class BN_AR<bits<4> sel, string name>
      : CPU6Inst48<(outs),
          (ins uimm4:$l, uimm4:$k, abs16_t1:$src, GPR:$dst),
          name, "$l,$k,(${src}),$dst">,
        BNHead<sel, 0, 2> {
  bits<16> src;
  bits<4> dst;
  let Inst{47-24} = Head;
  let Inst{23-8} = src;
  let Inst{7-0} = {0b0000, dst};
}

class BN_XA<bits<4> sel, string name>
      : CPU6Inst56<(outs),
          (ins uimm4:$l, uimm4:$k, GPR:$sbase, simm8:$sdisp, abs16:$dst),
          name, "$l,$k,(${sbase}),$sdisp,(${dst})">,
        BNHead<sel, 1, 0> {
  bits<4> sbase;
  bits<8> sdisp;
  bits<16> dst;
  let Inst{55-32} = Head;
  let Inst{31-16} = {sbase{3-1}, 0b0, 0b0000, sdisp};
  let Inst{15-0} = dst;
}

class BN_XX<bits<4> sel, string name>
      : CPU6Inst56<(outs),
          (ins uimm4:$l, uimm4:$k, GPR:$sbase, simm8:$sdisp,
               GPR:$dbase, simm8:$ddisp),
          name, "$l,$k,(${sbase}),$sdisp,(${dbase}),$ddisp">,
        BNHead<sel, 1, 1> {
  bits<4> sbase;
  bits<8> sdisp;
  bits<4> dbase;
  bits<8> ddisp;
  let Inst{55-32} = Head;
  let Inst{31-16} = {sbase{3-1}, 0b0, 0b0000, sdisp};
  let Inst{15-0} = {dbase{3-1}, 0b0, 0b0000, ddisp};
}

class BN_XR<bits<4> sel, string name>
      : CPU6Inst48<(outs),
          (ins uimm4:$l, uimm4:$k, GPR:$sbase, simm8:$sdisp, GPR:$dst),
          name, "$l,$k,(${sbase}),$sdisp,$dst">,
        BNHead<sel, 1, 2> {
  bits<4> sbase;
  bits<8> sdisp;
  bits<4> dst;
  let Inst{47-24} = Head;
  let Inst{23-8} = {sbase{3-1}, 0b0, 0b0000, sdisp};
  let Inst{7-0} = {0b0000, dst};
}

class BN_RA<bits<4> sel, string name>
      : CPU6Inst48<(outs),
          (ins uimm4:$l, uimm4:$k, GPR:$src, abs16:$dst),
          name, "$l,$k,$src,(${dst})">,
        BNHead<sel, 2, 0> {
  bits<4> src;
  bits<16> dst;
  let Inst{47-24} = Head;
  let Inst{23-16} = {src, 0b0000};
  let Inst{15-0} = dst;
}

class BN_RX<bits<4> sel, string name>
      : CPU6Inst48<(outs),
          (ins uimm4:$l, uimm4:$k, GPR:$src, GPR:$dbase, simm8:$ddisp),
          name, "$l,$k,$src,(${dbase}),$ddisp">,
        BNHead<sel, 2, 1> {
  bits<4> src;
  bits<4> dbase;
  bits<8> ddisp;
  let Inst{47-24} = Head;
  let Inst{23-16} = {src, 0b0000};
  let Inst{15-0} = {dbase{3-1}, 0b0, 0b0000, ddisp};
}

class BN_RR<bits<4> sel, string name>
      : CPU6Inst32<(outs),
          (ins uimm4:$l, uimm4:$k, GPR:$src, GPR:$dst),
          name, "$l,$k,$src,$dst">,
        BNHead<sel, 2, 2> {
  bits<4> src;
  bits<4> dst;
  let Inst{31-8} = Head;
  let Inst{7-0} = {src, dst};
}

// Every 0x46 selector, shared by the register/address forms and the literal
// forms below. Flags is what the selector writes.
defvar BigOps = [
    OpSel<"BNA", 0, FLMV>,
    OpSel<"BNS", 1, FLMV>,
    OpSel<"BNC", 2, FLMV>,
    OpSel<"ZAD", 3, [rF, rM, rV]>,
    OpSel<"ZSU", 4, FLMV>,
    OpSel<"M", 5, FLMV>,
    OpSel<"D", 6, FLMV>,
    OpSel<"DRM", 7, FLMV>,
    OpSel<"CTB", 8, [rL]>,
    OpSel<"CFB", 9>
];

// The operands are read from memory, and every selector but BNC writes the
// destination back. DRM also reads the remainder's address from A.
foreach OP = BigOps in {
  let Defs = OP.Flags, mayLoad = 1, mayStore = !ne(OP.Name, "BNC"),
      hasSideEffects = 0,
      Uses = !if(!eq(OP.Name, "DRM"), [rA], []<Register>) in {
    def OP.Name#_AA : BN_AA<OP.Sel, OP.Name>;
    def OP.Name#_AX : BN_AX<OP.Sel, OP.Name>;
    def OP.Name#_AR : BN_AR<OP.Sel, OP.Name>;
    def OP.Name#_XA : BN_XA<OP.Sel, OP.Name>;
    def OP.Name#_XX : BN_XX<OP.Sel, OP.Name>;
    def OP.Name#_XR : BN_XR<OP.Sel, OP.Name>;
    def OP.Name#_RA : BN_RA<OP.Sel, OP.Name>;
    def OP.Name#_RX : BN_RX<OP.Sel, OP.Name>;
    def OP.Name#_RR : BN_RR<OP.Sel, OP.Name>;
  }
}

// Each opcode above, by selector and addressing mode. The mode is
// CPU6BignumMode: the source kind times 3 plus the destination kind, with A
// (address) 0, X (indexed) 1 and R (register) 2. getCPU6BignumEntry finds an
// opcode's selector and mode; getCPU6BignumEntryBySelMode finds the opcode
// for a selector in another mode.
class CPU6BignumEntry<Instruction inst, bits<4> sel, bits<4> mode> {
  Instruction Opcode = inst;
  bits<4> Sel = sel;
  bits<4> Mode = mode;
}
defvar BNModes = ["AA", "AX", "AR", "XA", "XX", "XR", "RA", "RX", "RR"];
foreach OP = BigOps in
  foreach M = !range(9) in
    def : CPU6BignumEntry<
              !cast<Instruction>(!strconcat(OP.Name, "_", BNModes[M])),
              OP.Sel, M>;
def CPU6BignumTable : GenericTable {
  let FilterClass = "CPU6BignumEntry";
  let CppTypeName = "CPU6BignumEntry";
  let Fields = ["Opcode", "Sel", "Mode"];
  let PrimaryKey = ["Opcode"];
  let PrimaryKeyName = "getCPU6BignumEntry";
}
def getCPU6BignumEntryBySelMode : SearchIndex {
  let Table = CPU6BignumTable;
  let Key = ["Sel", "Mode"];
}

// Literal source (mode 3, one inline byte) into each destination mode.
// CenREE sign-extends that byte and adds it at the low byte: 0xFF into a
// zero i32 is -1, and 0x000000FF + 1 carries to 0x100. ZAD, M and D take it
// the same way (bn-lit.s, at 4 and 8 bytes): ZAD 0xFD writes -3, M by 0xFD
// multiplies by -3, and D by 0x80 divides by -128. M and D with the literal
// take 318-1009 microcycles against 728-2562 with a 4- or 8-byte source in
// memory. ZAD with the literal takes 131 (i32) and 195 (i64) against 62 and
// 106 for the word stores, so only code optimized for size uses it. The address word is
// the last two bytes, so its relocation is abs16 (tail 0). A number still
// assembles: BNA 1,255,(613).
class BNLitLen {
  bits<8> Op = 0x46;
  bits<4> k;
  dag KIns = (ins uimm4:$k);
}
// The lengths byte (source length 0, destination k), the selector and modes,
// the literal, then the destination.
multiclass BNLit<bits<4> sel, string name> {
  def _LitD : CPU6Inst48<(outs), (ins), name, "">, BNLitLen,
              ExtSrcL<i8imm>, ExtDstA {
    let Inst = {Op, 0b0000, k, sel, SMode, DMode, STail, DTail};
    let InOperandList = !con(KIns, SIns, DIns);
    let AsmString = name # "\t$k," # SAsm # "," # DAsm;
  }
  def _LitI8 : CPU6Inst48<(outs), (ins), name, "">, BNLitLen,
               ExtSrcL<i8imm>, ExtDstX8 {
    let Inst = {Op, 0b0000, k, sel, SMode, DMode, STail, DTail};
    let InOperandList = !con(KIns, SIns, DIns);
    let AsmString = name # "\t$k," # SAsm # "," # DAsm;
  }
  def _LitR : CPU6Inst40<(outs), (ins), name, "">, BNLitLen,
              ExtSrcL<i8imm>, ExtDstR {
    let Inst = {Op, 0b0000, k, sel, SMode, DMode, STail, DTail};
    let InOperandList = !con(KIns, SIns, DIns);
    let AsmString = name # "\t$k," # SAsm # "," # DAsm;
  }
  def _LitI16 : CPU6Inst56<(outs), (ins), name, "">, BNLitLen,
                ExtSrcL<i8imm>, ExtDstX16 {
    let Inst = {Op, 0b0000, k, sel, SMode, DMode, STail, DTail};
    let InOperandList = !con(KIns, SIns, DIns);
    let AsmString = name # "\t$k," # SAsm # "," # DAsm;
  }
}
foreach OP = BigOps in
  let Defs = OP.Flags, mayLoad = 1, mayStore = !ne(OP.Name, "BNC"),
      hasSideEffects = 0,
      Uses = !if(!eq(OP.Name, "DRM"), [rA], []<Register>) in
  defm OP.Name : BNLit<OP.Sel, OP.Name>;

//===----------------------------------------------------------------------===//
// Bignum patterns
//===----------------------------------------------------------------------===//

// Length-1 in the instruction: i32 → 3, i64 → 7, i128 → 15. Addressing:
// *_AA is two address words and *_RR is two registers. bnaddr / bnabs select
// the indexed and mixed forms when the address is not shared. A shared
// address stays a register so its add is emitted once. The indexed
// displacement is a signed byte; eliminateFrameIndex materializes a slot
// that does not fit.
//
// Implemented (combineBignumStore/SetCC and ReplaceNodeResults emit the
// nodes, selected below):
//   ZAD (MOV), BNA (ADD), BNS (SUB), BNC (CMP), ZSU (NEG), M (MUL),
//   D (SDIV), and DRM (SREM; the quotient goes to a stack temporary
//   unless the dividend is already at the destination).
//
// Lengths in use are 4, 8, and 16 bytes (length-1 of 3, 7, and 15).
// If a selected operation writes the wrong bytes, read the microcode-bug
// note above (and Bignum microcode in llvm/docs/CPU6Usage.rst) before
// changing the fold.
//
// TODO(cpu6): CTB (TOBIN) — ASCII/base string → bignum. Base = llll+2;
// source width in AL. Libc/runtime territory, not IR math.
//
// TODO(cpu6): CFB (FMBIN) — bignum → formatted base string. Op order
// swapped; AL/BL/A control width, pad, and end pointer. Format language
// (@/#) is not expressible as a normal store.

// One pattern per width (length-1 3 is an i32, 7 an i64, 15 an i128) and
// addressing form. The folded forms are more complex than RR, so a frame
// index or a base+disp is not first selected as its own ADD.
multiclass BNPats<SDPatternOperator op, string inst> {
  foreach len = [3, 7, 15] in {
    def : Pat<(op (absaddr abs16:$src), (absaddr abs16:$dst), (i8 len)),
              (!cast<Instruction>(inst # "_AA") (i8 len), (i8 len),
                                                abs16:$src, abs16:$dst)>;
    let AddedComplexity = 8 in {
      def : Pat<(op (bnaddr GPR:$sb, simm8:$sd),
                     (bnaddr GPR:$db, simm8:$dd), (i8 len)),
                (!cast<Instruction>(inst # "_XX") (i8 len), (i8 len),
                 GPR:$sb, simm8:$sd, GPR:$db, simm8:$dd)>;
      def : Pat<(op (bnabs abs16:$src), (bnaddr GPR:$db, simm8:$dd), (i8 len)),
                (!cast<Instruction>(inst # "_AX") (i8 len), (i8 len),
                 abs16:$src, GPR:$db, simm8:$dd)>;
      def : Pat<(op (bnaddr GPR:$sb, simm8:$sd), (bnabs abs16:$dst), (i8 len)),
                (!cast<Instruction>(inst # "_XA") (i8 len), (i8 len),
                 GPR:$sb, simm8:$sd, abs16:$dst)>;
    }
    let AddedComplexity = 4 in {
      def : Pat<(op (bnaddr GPR:$sb, simm8:$sd), GPR:$dst, (i8 len)),
                (!cast<Instruction>(inst # "_XR") (i8 len), (i8 len),
                 GPR:$sb, simm8:$sd, GPR:$dst)>;
      def : Pat<(op GPR:$src, (bnaddr GPR:$db, simm8:$dd), (i8 len)),
                (!cast<Instruction>(inst # "_RX") (i8 len), (i8 len),
                 GPR:$src, GPR:$db, simm8:$dd)>;
      def : Pat<(op (bnabs abs16:$src), GPR:$dst, (i8 len)),
                (!cast<Instruction>(inst # "_AR") (i8 len), (i8 len),
                 abs16:$src, GPR:$dst)>;
      def : Pat<(op GPR:$src, (bnabs abs16:$dst), (i8 len)),
                (!cast<Instruction>(inst # "_RA") (i8 len), (i8 len),
                 GPR:$src, abs16:$dst)>;
    }
    def : Pat<(op GPR:$src, GPR:$dst, (i8 len)),
              (!cast<Instruction>(inst # "_RR") (i8 len), (i8 len),
                                                GPR:$src, GPR:$dst)>;
  }
}

defm : BNPats<CPU6bnmov, "ZAD">;
defm : BNPats<CPU6bnadd, "BNA">;
defm : BNPats<CPU6bnsub, "BNS">;
defm : BNPats<CPU6bnneg, "ZSU">;
defm : BNPats<CPU6bnmul, "M">;
defm : BNPats<CPU6bndiv, "D">;
defm : BNPats<CPU6bndrm, "DRM">;
defm : BNPats<CPU6bncmp, "BNC">;

// Literal source, i32 and i64 only. The folded address forms are more complex
// than the register form, so a single-use global or frame index is not first
// materialized. A constant outside a signed byte is not this node.
multiclass BNLitPats<SDPatternOperator op, string inst> {
  foreach len = [3, 7] in {
    let AddedComplexity = 8 in {
      def : Pat<(op (i8 timm:$lit), (bnabs abs16:$dst), (i8 len)),
                (!cast<Instruction>(inst # "_LitD") (i8 len), timm:$lit,
                 abs16:$dst)>;
      def : Pat<(op (i8 timm:$lit), (bnaddr GPR:$db, simm8:$dd), (i8 len)),
                (!cast<Instruction>(inst # "_LitI8") (i8 len), timm:$lit,
                 GPR:$db, simm8:$dd)>;
    }
    def : Pat<(op (i8 timm:$lit), GPR:$dst, (i8 len)),
              (!cast<Instruction>(inst # "_LitR") (i8 len), timm:$lit,
               GPR:$dst)>;
  }
}

defm : BNLitPats<CPU6bnaddlit, "BNA">;
defm : BNLitPats<CPU6bnsublit, "BNS">;
defm : BNLitPats<CPU6bncmplit, "BNC">;
defm : BNLitPats<CPU6bnmullit, "M">;
defm : BNLitPats<CPU6bndivlit, "D">;
defm : BNLitPats<CPU6bnmovlit, "ZAD">;
