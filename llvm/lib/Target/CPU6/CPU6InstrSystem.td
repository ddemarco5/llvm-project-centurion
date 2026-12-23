//===-- CPU6InstrSystem.td - CPU6 system instructions ------*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

//===----------------------------------------------------------------------===//
// Page table
//===----------------------------------------------------------------------===//

// 0x2E page-table ops, on the extended-mode operands (CPU6InstrFormats.td):
// the wiki form is `2E ssssmmnn`, and load7 uses both 5-byte and 6-byte tails
// (`2e 1c 78 80 d3`, `2e 30 a1 fc a0 fb`). The literal-source forms are the
// _M3 ones.
//
// The first operand is a selector byte, n << 3 | map, and the second is where
// the one-byte map entries are in memory. In the register form both registers
// hold addresses. Checked on the CenREE microcode, where no form changes a
// flag:
//   LSM, SSM  load or store the entry of page n
//   LDM, STM  load or store the entries of pages 0 to n
//   FLM       load all 32 entries, starting at page n and wrapping
//   MFM       trapped to level 15 in every form tried; its use is unknown
// Every form is marked as both loading and storing, which is safe for all.

foreach OP = [OpSel<"LDM", 0>, OpSel<"STM", 1>, OpSel<"LSM", 2>,
              OpSel<"SSM", 3>, OpSel<"FLM", 4>, OpSel<"MFM", 5>] in
  let hasSideEffects = 1, mayLoad = 1, mayStore = 1 in {
    defm OP.Name : ExtMem<0x2E, OP.Sel, OP.Name>;
    def OP.Name # "_RR" : ExtRR<0x2E, OP.Sel, OP.Name>;
    defm OP.Name # "_M3" : ExtLit<0x2E, OP.Sel, OP.Name, uimm8>;
  }

//===----------------------------------------------------------------------===//
// DMA
//===----------------------------------------------------------------------===//

// 0x2F: `2F rs`, a register nibble then a selector. One channel moves blocks
// between memory and a disk controller. These set it up; the transfer starts
// when the program writes the controller's command register. They are for
// inline assembly only, and nothing selects them. The transfer itself is
// invisible to the compiler, so the asm needs a "memory" clobber.
//
// Checked on the CenREE microcode. No form changes a flag. An odd nibble in a
// word form, or a selector above 9, traps to level 15.
class DMAOp<bits<4> sel, dag outs, dag ins, string opstr, string argstr>
      : SingleArg16DMA<0x2F, sel, outs, ins, opstr, argstr> {
  let hasSideEffects = 1;
  let mayLoad = 0;
  let mayStore = 0;
}
class DMASet<bits<4> sel, string opstr, DAGOperand src>
      : DMAOp<sel, (outs), (ins src:$argnib), opstr, "$argnib">;
class DMARead<bits<4> sel, string opstr, DAGOperand dst>
      : DMAOp<sel, (outs dst:$argnib), (ins), opstr, "$argnib">;
// The hardware ignores the nibble: it assembles as 0 and decodes from any
// value.
class DMAControl<bits<4> sel, string opstr>
      : DMAOp<sel, (outs), (ins), opstr, ""> {
  let Inst{7-4} = {?, ?, ?, ?};
}

// Address: a logical address, translated through the map SMN selects.
def SAD : DMASet<0x0, "SAD", GPR>;
def RAD : DMARead<0x1, "RAD", GPR>;
// Count: the one's complement of the number of bytes.
def SCT : DMASet<0x2, "SCT", GPR>;
def RCT : DMARead<0x3, "RCT", GPR>;
// Device: SDV takes a constant, RDV a word register. Both set it, and both
// use only the low two bits.
def SDV : DMASet<0x4, "SDV", uimm4>;
def RDV : DMASet<0x5, "RDV", GPR>;
// Enable and disable the channel.
def EAB : DMAControl<0x6, "EAB">;
def DAB : DMAControl<0x7, "DAB">;
// Page map for the address, 0-7, from or to a low byte register. It is
// separate from the map the program runs under. RMN returns only the low two
// bits and leaves the high byte of the register pair alone. In inline asm,
// name the register ("{AL}"): "r" may pick a high byte, which has no encoding.
def DMAMapReg : RegisterOperand<GPRlo> {
  let DecoderMethod = "decodeLowHalf";
}
def SMN : DMASet<0x8, "SMN", DMAMapReg>;
def RMN : DMARead<0x9, "RMN", DMAMapReg>;

//===----------------------------------------------------------------------===//
// Interrupt level and MMIO
//===----------------------------------------------------------------------===//

// High nibble is the interrupt level. Low nibble is the word register.
// `d7 6e` stores A into P at level 6. `e6 60` loads A from A at level 6.
class ILMove16<bits<8> opcode, string opstr>
      : SingleArg16HL<opcode, (outs), (ins uimm4:$arghnibble, GPR:$arglnibble),
                     opstr, "$arghnibble,$arglnibble"> {
  let hasSideEffects = 1;
  let mayLoad = 0;
  let mayStore = 0;
}
// fl is ArithFLMV. The interpreter does not implement the body.
let Defs = FLMV in {
def SAR : ILMove16<0xD7, "SAR">;
def LAR : ILMove16<0xE6, "LAR">;
}

// F6 byte move between a low byte register and MMIO[base + disp8].
// The base nibble's low bit is 0 for load and 1 for store.
// `f6 18 00` loads AL from Device[Z]. `f6 19 0d` stores AL to Device[Z+0x0d].
class MMIO24<bit dir, string opstr>
      : CPU6Inst24<(outs), (ins GPRlo:$sr, GPR:$base, i8imm:$disp),
                        opstr, "$sr,$base,$disp"> {
  bits<4> sr;
  bits<4> base;
  bits<8> disp;
  let Inst{23-16} = 0xF6;
  let Inst{15-12} = sr;
  let Inst{11} = base{3};
  let Inst{10} = base{2};
  let Inst{9} = base{1};
  let Inst{8} = dir;
  let Inst{7-0} = disp;
  // Device space is not memory.
  let hasSideEffects = 1;
  let mayLoad = 0;
  let mayStore = 0;
}
def LIO : MMIO24<0, "LIO">;
def SIO : MMIO24<1, "SIO">;

//===----------------------------------------------------------------------===//
// Status
//===----------------------------------------------------------------------===//

class TwoArg24<bits<8> opcode, string opstr, string argstr="$arg1,$arg2">
      : DoubleArg24<opcode, (outs), (ins i8imm:$arg1, i8imm:$arg2), opstr,
                    argstr> {
  let hasSideEffects = 1;
  let mayLoad = 0;
  let mayStore = 0;
}

let Defs = FLMV in {
def LST : TwoArg24<0x6E, "LST", "(${arg1}),(${arg2})">;
def SST : TwoArg24<0x6F, "SST", "(${arg1}),(${arg2})">;
}
