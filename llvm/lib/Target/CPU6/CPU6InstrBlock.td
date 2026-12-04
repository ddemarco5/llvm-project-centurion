//===-- CPU6InstrBlock.td - CPU6 block move ----------------*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

//===----------------------------------------------------------------------===//
// Block move
//===----------------------------------------------------------------------===//

// Opcode families 0x47 (immediate count-1) and 0x67 (count in AL), built on
// the extended-mode operands in CPU6InstrFormats.td (4- through 7-byte
// encodings). WIPL / load7 reference forms:
//   `47 4c 00 ff 02 65`  MVF (1)=0xFF, /0x0265   (mode 0xC, lit + abs)
//   `47 9c 09 a0 03 65`  FIL (10)=0xA0, /0x0365
//   `67 4a 86`           MVFR -Z,-Y              (mode 0xA, two regs)
//   `67 4a 64`           memcpy AL, [Y], [X]
//
// MVF is selector 4, FIL is 9, CPF is 8. A 0x47 length is immediate
// count-1 (at most 256 bytes); MVFR/FILR/CPFR take that length in AL.
// Codegen selects the register forms and, for a single-use address, the
// absolute and indexed 0x47 forms. MVFR is the variable-length copy and
// FILR_R the variable-length fill of a constant byte. CPFR_RR is the
// variable-length compare; the other 0x67 compare forms stay in the
// assembler.
//
// Run in the CenREE microcode simulator: the copy goes one byte at a time
// from the lowest address up, so a destination one byte above its source
// repeats the first byte. Register operands are only read. MVFR and FILR
// ignore AU. MVF and MVFR set Minus and Value from the bytes copied. FIL and
// FILR leave Fault, Link, Minus and Value as they were. Each costs about 60
// microcycles plus 8 per byte copied or 5 per byte filled
// (cenree/programs/filr.s).

// 0x47: the opcode, the selector and modes, count-1, then the tails.
class Blk47Count {
  bits<8> Op = 0x47;
  bits<8> count;
  dag CountIns = (ins uimm8:$count);
}
multiclass Blk47Mem<bits<4> sel, string name> {
  def _RR : CPU6Inst32<(outs), (ins uimm8:$count, GPR:$sreg, GPR:$dreg),
                            name, "$count,$sreg,$dreg">, Blk47Count {
    bits<4> sreg;
    bits<4> dreg;
    let Inst = {Op, sel, 0b10, 0b10, count, sreg, dreg};
  }
  def _RD : CPU6Inst48<(outs), (ins), name, "">, Blk47Count, ExtSrcR,
            ExtDstA {
    let Inst = {Op, sel, SMode, DMode, count, STail, DTail};
    let InOperandList = !con(CountIns, SIns, DIns);
    let AsmString = name # "\t$count," # SAsm # "," # DAsm;
  }
  def _DR : CPU6Inst48<(outs), (ins), name, "">, Blk47Count,
            ExtSrcA<abs16_t1>, ExtDstR {
    let Inst = {Op, sel, SMode, DMode, count, STail, DTail};
    let InOperandList = !con(CountIns, SIns, DIns);
    let AsmString = name # "\t$count," # SAsm # "," # DAsm;
  }
  def _DD : CPU6Inst56<(outs), (ins), name, "">, Blk47Count,
            ExtSrcA<abs16_t2>, ExtDstA {
    let Inst = {Op, sel, SMode, DMode, count, STail, DTail};
    let InOperandList = !con(CountIns, SIns, DIns);
    let AsmString = name # "\t$count," # SAsm # "," # DAsm;
  }
  def _I8D : CPU6Inst56<(outs), (ins), name, "">, Blk47Count, ExtSrcX8,
             ExtDstA {
    let Inst = {Op, sel, SMode, DMode, count, STail, DTail};
    let InOperandList = !con(CountIns, SIns, DIns);
    let AsmString = name # "\t$count," # SAsm # "," # DAsm;
  }
  def _DI8 : CPU6Inst56<(outs), (ins), name, "">, Blk47Count,
             ExtSrcA<abs16_t2>, ExtDstX8 {
    let Inst = {Op, sel, SMode, DMode, count, STail, DTail};
    let InOperandList = !con(CountIns, SIns, DIns);
    let AsmString = name # "\t$count," # SAsm # "," # DAsm;
  }
  def _I8I8 : CPU6Inst56<(outs), (ins), name, "">, Blk47Count, ExtSrcX8,
              ExtDstX8 {
    let Inst = {Op, sel, SMode, DMode, count, STail, DTail};
    let InOperandList = !con(CountIns, SIns, DIns);
    let AsmString = name # "\t$count," # SAsm # "," # DAsm;
  }
  def _I8R : CPU6Inst48<(outs), (ins), name, "">, Blk47Count, ExtSrcX8,
             ExtDstR {
    let Inst = {Op, sel, SMode, DMode, count, STail, DTail};
    let InOperandList = !con(CountIns, SIns, DIns);
    let AsmString = name # "\t$count," # SAsm # "," # DAsm;
  }
  def _RI8 : CPU6Inst48<(outs), (ins), name, "">, Blk47Count, ExtSrcR,
             ExtDstX8 {
    let Inst = {Op, sel, SMode, DMode, count, STail, DTail};
    let InOperandList = !con(CountIns, SIns, DIns);
    let AsmString = name # "\t$count," # SAsm # "," # DAsm;
  }
  def _I16R : CPU6Inst56<(outs), (ins), name, "">, Blk47Count,
              ExtSrcX16, ExtDstR {
    let Inst = {Op, sel, SMode, DMode, count, STail, DTail};
    let InOperandList = !con(CountIns, SIns, DIns);
    let AsmString = name # "\t$count," # SAsm # "," # DAsm;
  }
  def _RI16 : CPU6Inst56<(outs), (ins), name, "">, Blk47Count, ExtSrcR,
              ExtDstX16 {
    let Inst = {Op, sel, SMode, DMode, count, STail, DTail};
    let InOperandList = !con(CountIns, SIns, DIns);
    let AsmString = name # "\t$count," # SAsm # "," # DAsm;
  }
}

// A literal byte (FIL's fill byte) into a register or an indexed destination.
// The address destination is FIL itself, below.
multiclass Blk47Lit<bits<4> sel, string name> {
  def _R : CPU6Inst40<(outs), (ins), name, "">, Blk47Count,
           ExtSrcL<i8imm>, ExtDstR {
    let Inst = {Op, sel, SMode, DMode, count, STail, DTail};
    let InOperandList = !con(CountIns, SIns, DIns);
    let AsmString = name # "\t$count," # SAsm # "," # DAsm;
  }
  def _I8 : CPU6Inst48<(outs), (ins), name, "">, Blk47Count,
            ExtSrcL<i8imm>, ExtDstX8 {
    let Inst = {Op, sel, SMode, DMode, count, STail, DTail};
    let InOperandList = !con(CountIns, SIns, DIns);
    let AsmString = name # "\t$count," # SAsm # "," # DAsm;
  }
  def _I16 : CPU6Inst56<(outs), (ins), name, "">, Blk47Count,
             ExtSrcL<i8imm>, ExtDstX16 {
    let Inst = {Op, sel, SMode, DMode, count, STail, DTail};
    let InOperandList = !con(CountIns, SIns, DIns);
    let AsmString = name # "\t$count," # SAsm # "," # DAsm;
  }
}

// A literal byte into an address, with count-1: MVF and FIL.
class Blk47LitD<bits<4> sel, string name>
      : CPU6Inst48<(outs), (ins), name, "">, Blk47Count, ExtSrcL<i8imm>,
        ExtDstA {
  let Inst = {Op, sel, SMode, DMode, count, STail, DTail};
  let InOperandList = !con(CountIns, SIns, DIns);
  let AsmString = name # "\t$count," # SAsm # "," # DAsm;
}

// MVF clears Minus and Value, then sets them from the bytes it copied.
// Fault and Link are left alone. FIL does not touch the flags. The absolute
// FIL is the memset of a global; MVF's literal form is assembler-only.
let Defs = MV, hasSideEffects = 0, mayLoad = 1, mayStore = 1 in
def MVF : Blk47LitD<4, "MVF">;
let mayStore = 1, mayLoad = 0, hasSideEffects = 0 in
def FIL : Blk47LitD<9, "FIL">;

// MVF copies and CPF compares, count-1 bytes at a time. CPF only reads.
foreach OP = [OpSel<"MVF", 4, MV>, OpSel<"CPF", 8, FLMV>] in
  let Defs = OP.Flags, mayLoad = 1, mayStore = !ne(OP.Name, "CPF"),
      hasSideEffects = 0 in
  defm OP.Name : Blk47Mem<OP.Sel, OP.Name>;
let mayLoad = 0, mayStore = 1, hasSideEffects = 0 in
defm FIL : Blk47Lit<9, "FIL">;

// 0x67 takes the length in AL. MVFR copies, CPFR compares (reading only),
// and FILR fills.
let Uses = [rAL], Defs = MV, mayLoad = 1, mayStore = 1, hasSideEffects = 0 in
def MVFR : ExtRR<0x67, 4, "MVFR">;
let Uses = [rAL], Defs = FLMV, mayLoad = 1, mayStore = 0,
    hasSideEffects = 0 in
def CPFR_RR : ExtRR<0x67, 8, "CPFR">;
foreach OP = [OpSel<"MVFR", 4>, OpSel<"CPFR", 8>] in
  let hasSideEffects = 0, mayLoad = 1, mayStore = !ne(OP.Name, "CPFR") in
  defm OP.Name : ExtMem<0x67, OP.Sel, OP.Name>;
let Uses = [rAL], hasSideEffects = 0, mayLoad = 0, mayStore = 1 in
defm FILR_ : ExtLit<0x67, 9, "FILR", i8imm>;

//===----------------------------------------------------------------------===//
// Block patterns
//===----------------------------------------------------------------------===//

// MVF count,src,dst and FIL count,lit,dst with both addresses in registers.
// A single-use absolute or indexed address folds into the instruction. Two
// frame indexes stay here: there is no disp16 form of two indexes. Added
// complexity keeps the folded form ahead of materializing the address.
multiclass BlkPats<SDNode node, string inst> {
  def : Pat<(node GPR:$src, GPR:$dst, (i8 timm:$cnt)),
            (!cast<Instruction>(inst # "_RR") timm:$cnt, GPR:$src, GPR:$dst)>;
  let AddedComplexity = 8 in {
    def : Pat<(node (blkabs abs16:$src), (blkabs abs16:$dst), (i8 timm:$cnt)),
              (!cast<Instruction>(inst # "_DD") timm:$cnt, abs16:$src,
               abs16:$dst)>;
    def : Pat<(node (blkabs abs16:$src), GPR:$dst, (i8 timm:$cnt)),
              (!cast<Instruction>(inst # "_DR") timm:$cnt, abs16:$src,
               GPR:$dst)>;
    def : Pat<(node GPR:$src, (blkabs abs16:$dst), (i8 timm:$cnt)),
              (!cast<Instruction>(inst # "_RD") timm:$cnt, GPR:$src,
               abs16:$dst)>;
    def : Pat<(node (blkidx GPR:$sb, simm8:$sd), (blkidx GPR:$db, simm8:$dd),
                    (i8 timm:$cnt)),
              (!cast<Instruction>(inst # "_I8I8") timm:$cnt, GPR:$sb,
               simm8:$sd, GPR:$db, simm8:$dd)>;
    def : Pat<(node (blkidx GPR:$sb, simm8:$sd), GPR:$dst, (i8 timm:$cnt)),
              (!cast<Instruction>(inst # "_I8R") timm:$cnt, GPR:$sb,
               simm8:$sd, GPR:$dst)>;
    def : Pat<(node GPR:$src, (blkidx GPR:$db, simm8:$dd), (i8 timm:$cnt)),
              (!cast<Instruction>(inst # "_RI8") timm:$cnt, GPR:$src,
               GPR:$db, simm8:$dd)>;
    def : Pat<(node (blkidx GPR:$sb, simm8:$sd), (blkabs abs16:$dst),
                    (i8 timm:$cnt)),
              (!cast<Instruction>(inst # "_I8D") timm:$cnt, GPR:$sb,
               simm8:$sd, abs16:$dst)>;
    def : Pat<(node (blkabs abs16:$src), (blkidx GPR:$db, simm8:$dd),
                    (i8 timm:$cnt)),
              (!cast<Instruction>(inst # "_DI8") timm:$cnt, abs16:$src,
               GPR:$db, simm8:$dd)>;
    def : Pat<(node (blkframe GPR:$sb, simm8:$sd), GPR:$dst, (i8 timm:$cnt)),
              (!cast<Instruction>(inst # "_I8R") timm:$cnt, GPR:$sb,
               simm8:$sd, GPR:$dst)>;
    def : Pat<(node GPR:$src, (blkframe GPR:$db, simm8:$dd), (i8 timm:$cnt)),
              (!cast<Instruction>(inst # "_RI8") timm:$cnt, GPR:$src,
               GPR:$db, simm8:$dd)>;
  }
}
defm : BlkPats<CPU6blkcopy, "MVF">;
def : Pat<(CPU6blkfill (i8 timm:$byte), GPR:$dst, (i8 timm:$cnt)),
          (FIL_R timm:$cnt, timm:$byte, GPR:$dst)>;
let AddedComplexity = 8 in {
  def : Pat<(CPU6blkfill (i8 timm:$byte), (blkabs abs16:$dst), (i8 timm:$cnt)),
            (FIL timm:$cnt, timm:$byte, abs16:$dst)>;
  def : Pat<(CPU6blkfill (i8 timm:$byte), (blkidx GPR:$b, simm8:$d),
                         (i8 timm:$cnt)),
            (FIL_I8 timm:$cnt, timm:$byte, GPR:$b, simm8:$d)>;
  def : Pat<(CPU6blkfill (i8 timm:$byte), (blkframe GPR:$b, simm8:$d),
                         (i8 timm:$cnt)),
            (FIL_I8 timm:$cnt, timm:$byte, GPR:$b, simm8:$d)>;
}

// CPF count,src,dst. The address folds are the MVF ones. count-1 is the
// immediate, so 4 bytes is CPF 3.
defm : BlkPats<CPU6blkcmp, "CPF">;
