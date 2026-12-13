//===-- CPU6InstrCompiler.td - CPU6 codegen-only records ---*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

//===----------------------------------------------------------------------===//
//
// Records only instruction selection and the code generator use: pseudos,
// which are replaced before emission, and codegen-only forms of real
// encodings, which the assembler does not parse. Their patterns are here too,
// and the tables that name instructions from every file come last.
//
//===----------------------------------------------------------------------===//

//===----------------------------------------------------------------------===//
// Compares
//===----------------------------------------------------------------------===//

// Every CPU6 move, load, store, and spill writes Minus and Value, so nothing
// may come between a compare and the branch that reads it. These compares
// are terminators: copies, spills, and PHI moves all go in front of the first
// terminator. They are the assembler's SUB, SUBB, SUB literal, and XFR r,r.
// CPU6InstrInfo::analyzeBranch leaves them in place when it rewrites the
// branches after them.
class Test16<bits<8> op, RegisterClass RC, string opstr>
      : CPU6Inst16<(outs), (ins RC:$r), opstr, "$r,$r"> {
  bits<4> r;
  let Inst{15-8} = op;
  let Inst{7-4} = r;
  let Inst{3-0} = r;
}
let isCodeGenOnly = 1, isTerminator = 1, isCompare = 1 in {
let Defs = FLMV in {
def CMP : DoubleReg16RMW<0x51, "SUB">;
def CMPB : DoubleReg16BRMW<0x41, "SUBB">;
}
def CMPimm : DoubleRegImm32<0x51, "SUB", GPR, sabs16>;
// The spill fold's compare with a slot (foldMemoryOperandImpl).
def CMPidx : AluIdx32<0x51, "SUB">;
let hasSideEffects = 0, mayLoad = 0, mayStore = 0, Defs = MV in {
def TST : Test16<0x55, GPR, "XFR">;
def TSTB : Test16<0x45, GPRB, "XFRB">;
}
}

// SUB src,dst sets the flags of src - dst. The literal form is imm - src.
def : Pat<(CPU6cmp GPR:$a, GPR:$b), (CMP GPR:$a, GPR:$b)>;
def : Pat<(CPU6cmp (i16 imm:$c), GPR:$x), (CMPimm GPR:$x, imm:$c)>;
def : Pat<(CPU6cmp GPRB:$a, GPRB:$b), (CMPB GPRB:$a, GPRB:$b)>;
def : Pat<(CPU6tst GPR:$r), (TST GPR:$r)>;
def : Pat<(CPU6tst GPRB:$r), (TSTB GPRB:$r)>;

//===----------------------------------------------------------------------===//
// Saturating subtract
//===----------------------------------------------------------------------===//

// a -| b (llvm.usub.sat). SUB and ADD set Link when nothing is borrowed or
// something is carried, so after a - b, or a + (-b), Link set means a >= b
// and the difference is the answer. Otherwise the answer is 0. The
// AsmPrinter emits each as three instructions with a local label, which
// keeps the flags and the branch together where no copy or spill can come
// between them:
//   USUBSAT     SUB a,dst      BL 1f   CLR dst,0   1:   (dst holds b)
//   USUBSATB    SUBB a,dst     BL 1f   CLRB dst,0  1:
//   USUBSATimm  ADD dst,a,-b   BL 1f   CLR dst,0   1:
// SUB A,B is SAB and CLR A,0 is CLA, one byte each
// (CPU6InstrInfo::getInstSizeInBytes). Size is the longest form. A byte
// constant has no ADDB literal, so it uses USUBSATB with b in a register.
// ADD of 0 never carries, so b = 0 (a -| 0 is a) keeps the register form.
def nonzero_imm16 : ImmLeaf<i16, [{ return Imm != 0; }]>;
def neg_imm16 : SDNodeXForm<imm, [{
  return CurDAG->getSignedTargetConstant(int16_t(-N->getSExtValue()),
                                         SDLoc(N), MVT::i16);
}]>;
let hasSideEffects = 0, mayLoad = 0, mayStore = 0, Defs = FLMV in {
let Constraints = "$dst = $b", Size = 6 in {
def USUBSAT : CPU6Pseudo<(outs GPR:$dst), (ins GPR:$a, GPR:$b), "#USUBSAT",
                         "$dst,$a,$b">;
def USUBSATB : CPU6Pseudo<(outs GPRB:$dst), (ins GPRB:$a, GPRB:$b),
                          "#USUBSATB", "$dst,$a,$b">;
}
let Size = 8 in
def USUBSATimm : CPU6Pseudo<(outs GPR:$dst), (ins GPR:$a, sabs16:$negb),
                            "#USUBSATimm", "$dst,$a,$negb">;
}
def : Pat<(usubsat GPR:$a, GPR:$b), (USUBSAT GPR:$a, GPR:$b)>;
def : Pat<(usubsat GPRB:$a, GPRB:$b), (USUBSATB GPRB:$a, GPRB:$b)>;
def : Pat<(usubsat GPR:$a, nonzero_imm16:$b),
          (USUBSATimm GPR:$a, (neg_imm16 imm:$b))>;

// a +| b (llvm.uadd.sat), the same way: ADD sets Link on a carry, and then
// the answer is all ones. The branch is BNL, and the fill is CLR then DCR
// (CLA and DCA, one byte each, when dst is A):
//   UADDSAT     ADD a,dst      BNL 1f  CLR dst,0  DCR dst,0  1:
//   UADDSATB    ADDB a,dst     BNL 1f  CLRB dst,0 DCRB dst,0 1:
//   UADDSATimm  ADD dst,a,b    BNL 1f  CLR dst,0  DCR dst,0  1:
// ADD A,B is AAB. Adding 0 never carries, which is the answer for b = 0.
let hasSideEffects = 0, mayLoad = 0, mayStore = 0, Defs = FLMV in {
let Constraints = "$dst = $b", Size = 8, isCommutable = 1 in {
def UADDSAT : CPU6Pseudo<(outs GPR:$dst), (ins GPR:$a, GPR:$b), "#UADDSAT",
                         "$dst,$a,$b">;
def UADDSATB : CPU6Pseudo<(outs GPRB:$dst), (ins GPRB:$a, GPRB:$b),
                          "#UADDSATB", "$dst,$a,$b">;
}
let Size = 10 in
def UADDSATimm : CPU6Pseudo<(outs GPR:$dst), (ins GPR:$a, sabs16:$b),
                            "#UADDSATimm", "$dst,$a,$b">;
}
def : Pat<(uaddsat GPR:$a, GPR:$b), (UADDSAT GPR:$a, GPR:$b)>;
def : Pat<(uaddsat GPRB:$a, GPRB:$b), (UADDSATB GPRB:$a, GPRB:$b)>;
def : Pat<(uaddsat GPR:$a, (i16 imm:$b)), (UADDSATimm GPR:$a, imm:$b)>;

//===----------------------------------------------------------------------===//
// Select and step
//===----------------------------------------------------------------------===//

// A select becomes a branch around nothing and a PHI
// (CPU6TargetLowering::EmitInstrWithCustomInserter). $cc is the branch
// opcode, taken to keep $t.
let Uses = FLMV in {
def SELECT : CPU6CustomPseudo<(outs GPR:$dst), (ins GPR:$t, GPR:$f, i16imm:$cc),
                              "#SELECT", "$dst,$t,$f,$cc">;
def SELECTB : CPU6CustomPseudo<(outs GPRB:$dst),
                               (ins GPRB:$t, GPRB:$f, i16imm:$cc),
                               "#SELECTB", "$dst,$t,$f,$cc">;
}
def : Pat<(CPU6selectcc GPR:$t, GPR:$f, timm:$cc),
          (SELECT GPR:$t, GPR:$f, timm:$cc)>;
def : Pat<(CPU6selectcc GPRB:$t, GPRB:$f, timm:$cc),
          (SELECTB GPRB:$t, GPRB:$f, timm:$cc)>;

// A step is a branch around an ADDimm
// (CPU6TargetLowering::EmitInstrWithCustomInserter). $skip is the branch
// opcode, taken to leave $x as it is.
let Uses = FLMV in
def STEPCC : CPU6CustomPseudo<(outs GPR:$dst),
                              (ins GPR:$x, i16imm:$delta, i16imm:$skip),
                              "#STEPCC", "$dst,$x,$delta,$skip">;
def : Pat<(CPU6stepcc GPR:$x, timm:$delta, timm:$skip),
          (STEPCC GPR:$x, timm:$delta, timm:$skip)>;

//===----------------------------------------------------------------------===//
// Multiply and divide
//===----------------------------------------------------------------------===//

// Same encoding as MUL. The tied destination is MulLo, so the register that
// holds the i16 result is the one the hardware fills with the low half.
let Constraints = "$arglnibble = $base", hasSideEffects = 0,
    mayLoad = 0, mayStore = 0, Defs = FLMV, isCodeGenOnly = 1 in
def MULlo : SingleArg16HL<0x77, (outs MulLo:$arglnibble),
                          (ins GPR:$arghnibble, MulLo:$base), "MUL",
                          "$arghnibble,$arglnibble">;
// Same encoding as MUL with destination A. The operand in A is one factor
// and is overwritten with the high half. B receives the low half and is
// not read. The other factor is $src and may be A or B: both are read
// before either is written.
let Uses = [rA], Defs = [rA, rB, rF, rL, rM, rV], isCodeGenOnly = 1,
    hasSideEffects = 0, mayLoad = 0, mayStore = 0 in
def MULAB : CPU6Inst16<(outs), (ins GPR:$src), "MUL", "$src,A"> {
  bits<4> src;
  let Inst{15-8} = 0x77;
  let Inst{7-4} = src;
  let Inst{3-0} = 0;
}
// Destination B. The nibble's low bit is set, so B is written with the low
// half and A is left alone. B is read as the other factor.
let Uses = [rB], Defs = [rB, rF, rL, rM, rV], isCodeGenOnly = 1,
    hasSideEffects = 0, mayLoad = 0, mayStore = 0 in
def MULB : CPU6Inst16<(outs), (ins GPR:$src), "MUL", "$src,B"> {
  bits<4> src;
  let Inst{15-8} = 0x77;
  let Inst{7-4} = src;
  let Inst{3-0} = 2;
}
// Destination B. The nibble's low bit is set, so B is written with the
// quotient and A is left alone. B is read as the dividend.
let Uses = [rB], Defs = [rB, rF, rL, rM, rV], isCodeGenOnly = 1,
    hasSideEffects = 0, mayLoad = 0, mayStore = 0 in
def DIVB : CPU6Inst16<(outs), (ins GPR:$src), "DIV", "$src,B"> {
  bits<4> src;
  let Inst{15-8} = 0x78;
  let Inst{7-4} = src;
  let Inst{3-0} = 2;
}
// Destination A, the first register of the A:B pair. A is read as the
// dividend, and only A: B is not part of it. The remainder is written to A
// and the quotient to B.
let Uses = [rA], Defs = [rA, rB, rF, rL, rM, rV], isCodeGenOnly = 1,
    hasSideEffects = 0, mayLoad = 0, mayStore = 0 in
def DIVA : CPU6Inst16<(outs), (ins GPR:$src), "DIV", "$src,A"> {
  bits<4> src;
  let Inst{15-8} = 0x78;
  let Inst{7-4} = src;
  let Inst{3-0} = 0;
}
// Literal MUL and DIV with the destination restricted the same way:
// dst = src * imm or src / imm, and only B or Y are selected, so the written
// register is the low half or the quotient.
let isCodeGenOnly = 1 in {
def MULimmLo : DoubleRegImm32<0x77, "MUL", MulLo>;
def DIVimmLo : DoubleRegImm32<0x78, "DIV", MulLo>;
}

// The i16 product is the low half of the 32-bit unsigned MUL. EmitMulLow
// copies one operand into B and uses MULB, so the written register is the
// low half. B is fixed rather than allocated from MulLo: B and Y are the
// only such destinations, and they are where a wider argument arrives.
let Defs = FLMV in
def MULrr : CPU6CustomPseudo<(outs GPR:$dst), (ins GPR:$a, GPR:$b),
                             "#MUL", "$dst,$a,$b">;
def : Pat<(mul GPR:$a, GPR:$b), (MULrr GPR:$a, GPR:$b)>;
// The i16 quotient is the low half of the 32-bit DIV, and the remainder is
// the high half. EmitDiv copies the dividend into B and uses DIVB, so the
// written register is the quotient. A pair destination would leave the
// remainder in the named register.
let Defs = FLMV in
def DIVrr : CPU6CustomPseudo<(outs GPR:$dst), (ins GPR:$a, GPR:$b),
                             "#DIV", "$dst,$a,$b">;
def : Pat<(udiv GPR:$a, GPR:$b), (DIVrr GPR:$a, GPR:$b)>;
// The i16 remainder is the other half of the same DIV. EmitRem copies the
// dividend into A and uses DIVA, which leaves the remainder in A. With a
// constant divisor it is the literal DIV with destination A, A = src % imm
// (B takes the quotient), and the dividend may be in any register.
let Defs = FLMV in {
def REMrr : CPU6CustomPseudo<(outs GPR:$dst), (ins GPR:$a, GPR:$b),
                             "#REM", "$dst,$a,$b">;
def REMimm : CPU6CustomPseudo<(outs GPR:$dst), (ins GPR:$a, i16imm:$imm),
                              "#REM", "$dst,$a,$imm">;
}
def : Pat<(urem GPR:$a, GPR:$b), (REMrr GPR:$a, GPR:$b)>;
// A quotient and remainder of the same operands are both halves of one DIVA.
let Defs = FLMV in
def DIVREMrr : CPU6CustomPseudo<(outs GPR:$q, GPR:$r), (ins GPR:$a, GPR:$b),
                                "#DIVREM", "$q,$r,$a,$b"> {
  let Pattern = [(set GPR:$q, GPR:$r, (udivrem GPR:$a, GPR:$b))];
}
def : Pat<(urem GPR:$a, (i16 imm:$imm)), (REMimm GPR:$a, imm:$imm)>;
// umul_lohi is the node the type legalizer emits when it splits a multiply
// wider than i16. An i32 mul becomes one i16 umul_lohi of the low halves
// plus i16 muls for the cross terms. An i64 mul splits into i32 muls, and
// each of those splits again into the same node. EmitMulLoHi copies one
// operand into A and uses MULAB, which writes the high half back to A and
// the low half to B.
let Defs = FLMV in
def MULlohi : CPU6CustomPseudo<(outs GPR:$lo, GPR:$hi), (ins GPR:$a, GPR:$b),
                               "#MULLOHI", "$lo,$hi,$a,$b"> {
  let Pattern = [(set GPR:$lo, GPR:$hi, (umullohi GPR:$a, GPR:$b))];
}
// Bits [15:8] of an unsigned 8x8 product: both bytes zero-extended, the
// word MUL, and SRR by 8 (the count nibble is the distance minus one). An
// i16 mulhu would be bits [31:16] of a 32-bit product, and those are zero
// for a pair of zero-extended bytes. The sign bits SRR writes above bit 7
// are dropped with the byte extract.
class ZExtByte<dag byte> {
  dag Val = (ANDimm (REG_SEQUENCE GPR, byte, sub_lo,
                                  (i8 (IMPLICIT_DEF)), sub_hi),
                    255);
}
def : Pat<(mulhu GPRB:$a, GPRB:$b),
          (EXTRACT_SUBREG
               (SRR (MULlo ZExtByte<(i8 GPRB:$a)>.Val,
                           ZExtByte<(i8 GPRB:$b)>.Val),
                    7),
               sub_lo)>;

def : Pat<(mul GPR:$src, (i16 imm:$imm)), (MULimmLo GPR:$src, imm:$imm)>;
def : Pat<(udiv GPR:$src, (i16 imm:$imm)), (DIVimmLo GPR:$src, imm:$imm)>;

//===----------------------------------------------------------------------===//
// Variable shifts
//===----------------------------------------------------------------------===//

// A variable count cannot use the count nibble of SLR/SRR. EmitOneBitLoop
// replaces the pseudo with a one-bit loop. The count is i16 for a byte shift
// as well: that is getShiftAmountTy on this target. A constant count is an
// immediate, so it matches the SLR/SRR patterns (CPU6InstrALU.td) and not
// these. The loop's shifts, TST and DCR write all four flags.
class VarShift<string name, SDNode node> {
  string Name = name;
  SDNode Node = node;
}
// SHLrr, SRArr, SRLrr, ROTLrr, ROTRrr and the br byte forms.
foreach S = [VarShift<"SHL", shl>, VarShift<"SRA", sra>,
             VarShift<"SRL", srl>, VarShift<"ROTL", rotl>,
             VarShift<"ROTR", rotr>] in {
  let Defs = FLMV in {
    def S.Name # "rr" : CPU6CustomPseudo<(outs GPR:$dst),
                                         (ins GPR:$src, GPR:$cnt),
                                         "#" # S.Name # "rr", "$dst,$src,$cnt">;
    def S.Name # "br" : CPU6CustomPseudo<(outs GPRB:$dst),
                                         (ins GPRB:$src, GPR:$cnt),
                                         "#" # S.Name # "br", "$dst,$src,$cnt">;
  }
  def : Pat<(S.Node GPR:$src, GPR:$cnt),
            (!cast<Instruction>(S.Name # "rr") GPR:$src, GPR:$cnt)>;
  def : Pat<(S.Node GPRB:$src, GPR:$cnt),
            (!cast<Instruction>(S.Name # "br") GPRB:$src, GPR:$cnt)>;
}

// Variable shift of a value wider than a word. Words are low to high.
// $k is 0 for left, 1 for logical right, 2 for arithmetic right.
// EmitWideShift walks the defs, so every width shares one loop. Its shifts,
// rotates, TST and DCR write all four flags.
let Defs = FLMV in {
def WSHIFT2 : CPU6CustomPseudo<(outs GPR:$d0, GPR:$d1),
                               (ins GPR:$s0, GPR:$s1, GPR:$c, i16imm:$k),
                               "#WSHIFT2", ""> {
  let Pattern = [(set GPR:$d0, GPR:$d1,
                      (CPU6wshift2 GPR:$s0, GPR:$s1, GPR:$c,
                                   (i16 timm:$k)))];
}
def WSHIFT4 : CPU6CustomPseudo<(outs GPR:$d0, GPR:$d1, GPR:$d2, GPR:$d3),
                               (ins GPR:$s0, GPR:$s1, GPR:$s2, GPR:$s3, GPR:$c,
                                    i16imm:$k),
                               "#WSHIFT4", ""> {
  let Pattern = [(set GPR:$d0, GPR:$d1, GPR:$d2, GPR:$d3,
                      (CPU6wshift4 GPR:$s0, GPR:$s1, GPR:$s2, GPR:$s3,
                                   GPR:$c, (i16 timm:$k)))];
}
def WSHIFT8 : CPU6CustomPseudo<(outs GPR:$d0, GPR:$d1, GPR:$d2, GPR:$d3,
                                     GPR:$d4, GPR:$d5, GPR:$d6, GPR:$d7),
                               (ins GPR:$s0, GPR:$s1, GPR:$s2, GPR:$s3,
                                    GPR:$s4, GPR:$s5, GPR:$s6, GPR:$s7,
                                    GPR:$c, i16imm:$k),
                               "#WSHIFT8", ""> {
  let Pattern = [(set GPR:$d0, GPR:$d1, GPR:$d2, GPR:$d3,
                      GPR:$d4, GPR:$d5, GPR:$d6, GPR:$d7,
                      (CPU6wshift8 GPR:$s0, GPR:$s1, GPR:$s2, GPR:$s3,
                                   GPR:$s4, GPR:$s5, GPR:$s6, GPR:$s7,
                                   GPR:$c, (i16 timm:$k)))];
}
}

// Wide shift by a constant $n of 1 to 15 bits. EmitWideShiftConst writes
// $n one-bit steps that carry from word to word through Link.
// The operand lists are N GPRs named $d0.. and $s0.., built with !dag.
let Defs = FLMV in
foreach N = [2, 3, 4, 5, 8] in {
  defvar Regs = !listsplat(GPR, N);
  defvar Ds = !foreach(I, !range(N), "d" # I);
  defvar Ss = !foreach(I, !range(N), "s" # I);
  def WSHIFTK # N
      : CPU6CustomPseudo<!dag(outs, Regs, Ds),
                         !con(!dag(ins, Regs, Ss), (ins i16imm:$n, i16imm:$k)),
                         "#WSHIFTK" # N, ""> {
    let Pattern = [!con(!dag(set, Regs, Ds),
                        (set !con(!dag(!cast<SDNode>("CPU6wshiftk" # N), Regs,
                                       Ss),
                                  (? (i16 timm:$n), (i16 timm:$k)))))];
  }
}

//===----------------------------------------------------------------------===//
// Loads and stores
//===----------------------------------------------------------------------===//

// The accumulator loads and stores: LDA/STA move A, LDAB/STAB move AL. The
// assembler records (LDA_5_8, LDA_1, ...) have no result operand, because
// the mnemonic already means A. These are the same encodings with the
// register named, so selection can use them. isCodeGenOnly: the assembler
// keeps parsing `LDA (X),21`.
// ldBase and stBase are the opcode bytes with M = 0. A frame load can be
// repeated in place of a spill when it reads an incoming argument slot
// (isReMaterializableImpl), and a word one folds into an ALU source there
// (foldMemoryOperandImpl).
multiclass AccMemory<int ldBase, int stBase, RegisterClass RC> {
  let isCodeGenOnly = 1, hasSideEffects = 0, Defs = MV in {
    let mayLoad = 1, mayStore = 0 in {
      let isReMaterializable = 1, canFoldAsLoad = 1 in
      def "LD"#NAME#"fi" : MemIdx24<!add(ldBase, 5), 0x8, (outs RC:$dst),
                                    (ins GPR:$r, i16imm:$arg), "LD"#NAME,
                                    "(${r}),$arg">;
      def "LD"#NAME#"abs" : MemOp24<!add(ldBase, 1), (outs RC:$dst),
                                    (ins abs16:$arg), "LD"#NAME, "(${arg})">;
    }
    let mayLoad = 0, mayStore = 1 in {
      def "ST"#NAME#"fi" : MemIdx24<!add(stBase, 5), 0x8, (outs),
                                    (ins RC:$src, GPR:$r, i16imm:$arg),
                                    "ST"#NAME, "(${r}),$arg">;
      def "ST"#NAME#"abs" : MemOp24<!add(stBase, 1), (outs),
                                    (ins RC:$src, abs16:$arg), "ST"#NAME,
                                    "(${arg})">;
    }
  }
}
// LDAfi, STAfi, LDAabs, STAabs: opcode rows 0x9 and 0xB. The absolute word
// patterns are not these. LDA writes only A, so two absolute loads cannot
// both be live. XFRabs is rrfetchw mode 1 and writes any word register.
// STRmem is the matching store.
defm A : AccMemory<0x90, 0xB0, Acc>;
// LDABfi, STABfi, LDABabs, STABabs: opcode rows 0x8 and 0xA. The BL forms
// are rows 0xC and 0xE. webCenREE's rrfetchb has no memory mode, so a byte
// load or store cannot name an arbitrary register the way XFR does. These
// are what expandPostRAPseudo emits for LDBYTE* and STBYTE*.
defm AB : AccMemory<0x80, 0xA0, AccB>;
defm BB : AccMemory<0xC0, 0xE0, AccBL>;
// Byte loads and stores of any byte register, selected and used for spills
// and reloads. The data register is any byte register, so two loads can be
// live at a CMPB. expandPostRAPseudo turns them into LDAB/STAB or LDBB/STBB.
// Operands match LDABfi/STABfi, so eliminateFrameIndex treats a frame index
// alike. Five bytes covers the access plus an XFRB when the register is
// neither accumulator. The expanded access sets Minus and Value, so the
// pseudo does too.
let Defs = MV, Size = 5 in {
let mayLoad = 1, mayStore = 0 in {
def LDBYTEfi : CPU6Pseudo<(outs GPRB:$dst), (ins GPR:$base, i16imm:$disp),
                          "#LDBYTE", "(${base}),$dst,$disp">;
def LDBYTEabs : CPU6Pseudo<(outs GPRB:$dst), (ins abs16:$addr),
                           "#LDBYTE", "(${addr}),$dst">;
}
let mayLoad = 0, mayStore = 1 in {
def STBYTEfi : CPU6Pseudo<(outs), (ins GPRB:$src, GPR:$base, i16imm:$disp),
                          "#STBYTE", "$src,(${base}),$disp">;
def STBYTEabs : CPU6Pseudo<(outs), (ins GPRB:$src, abs16:$addr),
                           "#STBYTE", "$src,(${addr})">;
}
}

// Post-increment and pre-decrement load/store. The real opcodes write a fixed
// accumulator and the index, so LDA_I (A) cannot carry both results. These
// name the data register. expandPostRAPseudo picks LDA_I / LDB_I / LDX_I (or
// the _D form) whose accumulator does not overlap the pointer, and falls back
// to a plain load plus INR/DCR when every accumulator is busy.
//
// The pseudo claims all four flags, as the fallback's INR or DCR does, so the
// selector does not keep a compare live across it. The other expansions
// write Minus and Value only. Size is the largest expansion, so a short
// branch relaxed against the pseudo still reaches: a word fallback is XFR
// plus INR (6); a byte both-live expansion parks the accumulator, does the
// opcode, and swaps back (14).
let Defs = FLMV in {
let mayLoad = 1, mayStore = 0, Constraints = "$wb = $base,@earlyclobber $dst",
    Size = 6 in {
def LDW_POST : CPU6Pseudo<(outs GPR:$dst, GPR:$wb), (ins GPR:$base),
                          "#LDW_I", "$dst,(${base})">;
def LDW_PRE : CPU6Pseudo<(outs GPR:$dst, GPR:$wb), (ins GPR:$base),
                         "#LDW_D", "$dst,(${base})">;
}
let mayLoad = 1, mayStore = 0, Constraints = "$wb = $base,@earlyclobber $dst",
    Size = 14 in {
def LDB_POST : CPU6Pseudo<(outs GPRB:$dst, GPR:$wb), (ins GPR:$base),
                          "#LDB_I", "$dst,(${base})">;
def LDB_PRE : CPU6Pseudo<(outs GPRB:$dst, GPR:$wb), (ins GPR:$base),
                         "#LDB_D", "$dst,(${base})">;
}
let mayLoad = 0, mayStore = 1, Constraints = "$wb = $base,@earlyclobber $wb",
    Size = 6 in {
def STW_POST : CPU6Pseudo<(outs GPR:$wb), (ins GPR:$base, GPR:$val),
                          "#STW_I", "$val,(${base})">;
def STW_PRE : CPU6Pseudo<(outs GPR:$wb), (ins GPR:$base, GPR:$val),
                         "#STW_D", "$val,(${base})">;
}
let mayLoad = 0, mayStore = 1, Constraints = "$wb = $base,@earlyclobber $wb",
    Size = 14 in {
def STB_POST : CPU6Pseudo<(outs GPR:$wb), (ins GPR:$base, GPRB:$val),
                          "#STB_I", "$val,(${base})">;
def STB_PRE : CPU6Pseudo<(outs GPR:$wb), (ins GPR:$base, GPRB:$val),
                         "#STB_D", "$val,(${base})">;
}
}

// The indexed stores getPreIndexedAddressParts / getPostIndexedAddressParts
// make: the offset is the access size, negative for a pre-decrement. The
// indexed loads are selected in CPU6ISelDAGToDAG.cpp (selectIndexedLoad).
def : Pat<(post_store GPR:$val, GPR:$base, (i16 2)),
          (STW_POST GPR:$base, GPR:$val)>;
def : Pat<(pre_store GPR:$val, GPR:$base, (i16 -2)),
          (STW_PRE GPR:$base, GPR:$val)>;
def : Pat<(post_store GPRB:$val, GPR:$base, (i16 1)),
          (STB_POST GPR:$base, GPRB:$val)>;
def : Pat<(pre_store GPRB:$val, GPR:$base, (i16 -1)),
          (STB_PRE GPR:$base, GPRB:$val)>;

// The real opcode for each pseudo and accumulator: A, B, X for a word, AL
// and BL (A and B columns) for a byte. A byte has no X form; its X column
// names the pseudo itself. expandIndexedMem tries them in that order.
class CPU6IndexedMem<Instruction pseudo, Instruction a, Instruction b,
                     Instruction x, bit isStore, bit isPre, bit isByte> {
  Instruction Pseudo = pseudo;
  Instruction A = a;
  Instruction B = b;
  Instruction X = x;
  bit IsStore = isStore;
  bit IsPre = isPre;
  bit IsByte = isByte;
}
//                     pseudo    A         B         X         St Pre Byte
def : CPU6IndexedMem<LDW_POST, LDA_5_1,  LDB_5_1,  LDX_5_1,  0, 0, 0>;
def : CPU6IndexedMem<LDW_PRE,  LDA_5_2,  LDB_5_2,  LDX_5_2,  0, 1, 0>;
def : CPU6IndexedMem<LDB_POST, LDAB_5_1, LDBB_5_1, LDB_POST, 0, 0, 1>;
def : CPU6IndexedMem<LDB_PRE,  LDAB_5_2, LDBB_5_2, LDB_PRE,  0, 1, 1>;
def : CPU6IndexedMem<STW_POST, STA_5_1,  STB_5_1,  STX_5_1,  1, 0, 0>;
def : CPU6IndexedMem<STW_PRE,  STA_5_2,  STB_5_2,  STX_5_2,  1, 1, 0>;
def : CPU6IndexedMem<STB_POST, STAB_5_1, STBB_5_1, STB_POST, 1, 0, 1>;
def : CPU6IndexedMem<STB_PRE,  STAB_5_2, STBB_5_2, STB_PRE,  1, 1, 1>;
def CPU6IndexedMemTable : GenericTable {
  let FilterClass = "CPU6IndexedMem";
  let CppTypeName = "CPU6IndexedMem";
  let Fields = ["Pseudo", "A", "B", "X", "IsStore", "IsPre", "IsByte"];
  let PrimaryKey = ["Pseudo"];
  let PrimaryKeyName = "getCPU6IndexedMem";
}

// Byte loads and stores. A byte load's result is any byte register, so two
// loaded values can be live together: CMPB needs both operands at once, and
// a result pinned to AL makes the second one impossible. The expanded form
// is LDAB or LDBB, and an XFRB when the register is neither accumulator. A
// selected store keeps its byte in AL or BL, so it is a lone STAB or STBB,
// and the allocator, not the expansion, pays for any copy.
def : Pat<(i8 (load (absaddr abs16:$a))), (LDBYTEabs abs16:$a)>;
def : Pat<(store GPRB:$src, (absaddr abs16:$a)),
          (STBYTEabs GPRB:$src, abs16:$a)>;
def : Pat<(i8 (load (addr GPR:$r, i16imm:$d))),
          (LDBYTEfi GPR:$r, i16imm:$d)>;
def : Pat<(store AccB:$src, (addr GPR:$r, i16imm:$d)),
          (STABfi AccB:$src, GPR:$r, i16imm:$d)>;

//===----------------------------------------------------------------------===//
// Block memory loops
//===----------------------------------------------------------------------===//

// A run-time length (CPU6TargetLowering::EmitMemLoop). A zero count skips
// the copy. Otherwise it is MVFR with count-1 in AL, 256 bytes at a time,
// or under optsize a byte loop through AL with post-incremented pointers.
// MEMMOVELOOP compares the pointers first: a destination above the source
// copies from the top down, a byte at a time with pre-decremented pointers.
// MEMSETLOOP stores the byte at dst and copies forward from dst to dst+1,
// which repeats it; under optsize it is a byte loop that only stores.
// MEMFILLLOOP is a constant byte: FILR with count-1 in AL, 256 bytes at a
// time. A is the count or the byte in flight.
let mayLoad = 1, mayStore = 1, Defs = [rA, rF, rL, rM, rV] in {
def MEMFILLLOOP : CPU6CustomPseudo<(outs), (ins GPR:$dst, i8imm:$byte, GPR:$n),
                                   "#MEMFILLLOOP", "$dst,$byte,$n">;
def MEMCPYLOOP : CPU6CustomPseudo<(outs), (ins GPR:$src, GPR:$dst, GPR:$n),
                                  "#MEMCPYLOOP", "$src,$dst,$n">;
def MEMMOVELOOP : CPU6CustomPseudo<(outs), (ins GPR:$src, GPR:$dst, GPR:$n),
                                   "#MEMMOVELOOP", "$src,$dst,$n">;
def MEMSETLOOP : CPU6CustomPseudo<(outs), (ins GPR:$dst, GPRB:$byte, GPR:$n),
                                  "#MEMSETLOOP", "$dst,$byte,$n">;
}
def : Pat<(CPU6memcpyloop GPR:$src, GPR:$dst, GPR:$n),
          (MEMCPYLOOP GPR:$src, GPR:$dst, GPR:$n)>;
def : Pat<(CPU6memmoveloop GPR:$src, GPR:$dst, GPR:$n),
          (MEMMOVELOOP GPR:$src, GPR:$dst, GPR:$n)>;
def : Pat<(CPU6memsetloop GPR:$dst, GPRB:$byte, GPR:$n),
          (MEMSETLOOP GPR:$dst, GPRB:$byte, GPR:$n)>;
def : Pat<(CPU6memsetloop GPR:$dst, timm:$byte, GPR:$n),
          (MEMFILLLOOP GPR:$dst, timm:$byte, GPR:$n)>;

// -1/0/1 from the compare glued to this (EmitCmpRes). $less is the branch
// taken when the first buffer is less. CLR of the result happens after
// that branch: CLR itself clears Link.
let Uses = FLMV in
def CMPRES : CPU6CustomPseudo<(outs GPR:$dst), (ins i16imm:$less),
                              "#CMPRES", "$dst,$less">;
def : Pat<(CPU6cmpres timm:$less), (CMPRES timm:$less)>;

// EmitMemCmpLoop. Kind 0 is 0/1, kind 1 is -1/0/1. A holds the CPFR count.
let mayLoad = 1, mayStore = 0, Defs = [rA, rF, rL, rM, rV] in
def MEMCMPLOOP : CPU6CustomPseudo<(outs GPR:$dst),
                                  (ins GPR:$lhs, GPR:$rhs, GPR:$n,
                                       i16imm:$kind),
                                  "#MEMCMPLOOP", "$lhs,$rhs,$n,$kind">;
def : Pat<(CPU6memcmploop GPR:$lhs, GPR:$rhs, GPR:$n, timm:$kind),
          (MEMCMPLOOP GPR:$lhs, GPR:$rhs, GPR:$n, timm:$kind)>;

//===----------------------------------------------------------------------===//
// Calls
//===----------------------------------------------------------------------===//

// Tail call. Same transfer as JMP (addr): X is left holding this function's
// return address, and the callee's RSR returns to our caller. isReturn puts
// the epilogue in front of it. It is not a branch, because branch relaxation
// treats every unconditional branch as a jump to a block. It is emitted as
// JMP_1 (the PseudoInstExpansion), so the disassembler, which already knows
// JMP (addr), does not grow a second copy of those bits. Size is 3 so a
// short branch that jumps over this call measures it.
let isReturn = 1, isTerminator = 1, isBarrier = 1, isCodeGenOnly = 1,
    isPseudo = 1, hasSideEffects = 1, mayLoad = 0, mayStore = 0, Size = 3 in
def TAILJMP : CPU6Inst<(outs), (ins abs16:$dst), "JMP", "(${dst})">,
              PseudoInstExpansion<(JMP_1 abs16:$dst)>;
// Indirect tail calls: JMP (r), and JMP ((addr)) when CPU6ShrinkInstrs folds
// the load of a function pointer from a global into the jump. When r is one
// the epilogue reloads, restoreCalleeSavedRegisters makes it JSR (r) and RSR.
let isReturn = 1, isTerminator = 1, isBarrier = 1, isCodeGenOnly = 1,
    isPseudo = 1, hasSideEffects = 1, mayStore = 0 in {
let mayLoad = 0, Size = 2 in
def TAILJMPr : CPU6Inst<(outs), (ins GPR:$dst), "JMP", "(${dst})">,
               PseudoInstExpansion<(JMP_5_0 GPR:$dst)>;
let mayLoad = 1, Size = 3 in
def TAILJMPm : CPU6Inst<(outs), (ins abs16:$dst), "JMP", "((${dst}))">,
               PseudoInstExpansion<(JMP_2 abs16:$dst)>;
}

// CALLSEQ_START/END. The outgoing area is reserved in the prologue, so
// CPU6FrameLowering::eliminateCallFramePseudoInstr deletes these.
let isPseudo = 1, isCodeGenOnly = 1, hasSideEffects = 1, mayLoad = 0,
    mayStore = 0, Uses = [rS], Defs = [rS] in {
def ADJCALLSTACKDOWN : CPU6Inst<(outs), (ins i16imm:$amt1, i16imm:$amt2),
                                    "#ADJCALLSTACKDOWN", "$amt1, $amt2">;
def ADJCALLSTACKUP   : CPU6Inst<(outs), (ins i16imm:$amt1, i16imm:$amt2),
                                    "#ADJCALLSTACKUP", "$amt1, $amt2">;
}

def : Pat<(CPU6callseq_start timm:$amt1, timm:$amt2),
          (ADJCALLSTACKDOWN timm:$amt1, timm:$amt2)>;
def : Pat<(CPU6callseq_end timm:$amt1, timm:$amt2),
          (ADJCALLSTACKUP timm:$amt1, timm:$amt2)>;
defm : CallTargets<CPU6tcret, TAILJMP>;
def : Pat<(CPU6tcret GPR:$dst), (TAILJMPr GPR:$dst)>;

// llvm.returnaddress at depth 0. CPU6TargetLowering::finalizeLowering
// replaces it with a copy of X from the entry or a load from (X)+0, once
// hasFP is known, before any pass that tracks flags or memory runs.
let mayLoad = 0, mayStore = 0 in
def RETADDR : CPU6Pseudo<(outs GPR:$dst), (ins), "#RETADDR", "$dst">;

//===----------------------------------------------------------------------===//
// Frame accesses
//===----------------------------------------------------------------------===//

// The instructions that name a frame slot as (frame index, displacement),
// other than the 0x46 bignum forms (CPU6BignumTable), and what the frame code
// needs to know about each:
//   Disp16  the displacement is a word, so any slot in the frame fits.
//   Wide    otherwise the displacement is a signed byte; this is the same
//           access with a word displacement, used when the slot is out of
//           range. An entry with no such form names itself.
//   IsByte  a byte access. Its slots are placed nearest the final S
//           (orderFrameObjects), since a byte access has no wider form.
//   IsLoad, IsStore  reported by isLoadFromStackSlot / isStoreToStackSlot.
class CPU6FrameAccess<Instruction inst, bit disp16, Instruction wide,
                      bit isByte, bit isLoad, bit isStore> {
  Instruction Opcode = inst;
  bit Disp16 = disp16;
  Instruction Wide = wide;
  bit IsByte = isByte;
  bit IsLoad = isLoad;
  bit IsStore = isStore;
}
class FrameWord<Instruction I, bit L = 0, bit S = 0>
      : CPU6FrameAccess<I, 1, I, 0, L, S>;
class FrameNarrow<Instruction I, Instruction W, bit L = 0, bit S = 0>
      : CPU6FrameAccess<I, 0, W, 0, L, S>;
class FrameByte<Instruction I, bit L = 0, bit S = 0>
      : CPU6FrameAccess<I, 0, I, 1, L, S>;

def : FrameWord<XFRidx, /*Load*/ 1>;
def : FrameWord<STRidx, 0, /*Store*/ 1>;
def : FrameWord<ADDimm>;
// The memory forms foldMemoryOperandImpl puts on a spill slot, and the
// read-modify-write patterns on a local. Their displacement is a word.
def : FrameWord<INRidx>;
def : FrameWord<DCRidx>;
def : FrameWord<CLRidx>;
def : FrameWord<IVRidx>;
def : FrameWord<SRRidx>;
def : FrameWord<SLRidx>;
// The ALU ops with a memory source, on a local or a folded reload.
def : FrameWord<ADDidx>;
def : FrameWord<SUBidx>;
def : FrameWord<ANDidx>;
def : FrameWord<ORIidx>;
def : FrameWord<OREidx>;
def : FrameWord<CMPidx>;
def : FrameNarrow<LDAfi, XFRidx, /*Load*/ 1>;
def : FrameNarrow<STAfi, STRidx, 0, /*Store*/ 1>;
def : FrameNarrow<FIL_I8, FIL_I16>;
def : FrameNarrow<MVF_I8R, MVF_I16R>;
def : FrameNarrow<MVF_RI8, MVF_RI16>;
def : FrameNarrow<BNA_LitI8, BNA_LitI16>;
def : FrameNarrow<BNS_LitI8, BNS_LitI16>;
def : FrameNarrow<BNC_LitI8, BNC_LitI16>;
def : FrameNarrow<ZAD_LitI8, ZAD_LitI16>;
def : FrameNarrow<M_LitI8, M_LitI16>;
def : FrameNarrow<D_LitI8, D_LitI16>;
def : FrameByte<LDABfi, /*Load*/ 1>;
def : FrameByte<LDBBfi>;
def : FrameByte<STABfi, 0, /*Store*/ 1>;
def : FrameByte<STBBfi>;
def : FrameByte<LDBYTEfi, /*Load*/ 1>;
def : FrameByte<STBYTEfi, 0, /*Store*/ 1>;

def CPU6FrameAccessTable : GenericTable {
  let FilterClass = "CPU6FrameAccess";
  let CppTypeName = "CPU6FrameAccess";
  let Fields = ["Opcode", "Disp16", "Wide", "IsByte", "IsLoad", "IsStore"];
  let PrimaryKey = ["Opcode"];
  let PrimaryKeyName = "getCPU6FrameAccess";
}
