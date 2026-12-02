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
// (`2e 1c 78 80 d3`, `2e 30 a1 fc a0 fb`). They change the MMU's page map,
// and each moves map entries to or from memory; which way FLM and MFM go is
// not characterized, so every form is marked as both loading and storing.
// The literal-source forms are the _M3 ones.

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

// ------------------
// Opcode byte is 0x2F. Phire's WIPL encodes these as 2F 00/02/04/06.
// Second byte is | r | s | (register nibble, then selector). The wiki
// form text says `2e rs`. 0x2E is the page-table group above.
// ------------------
class SingleReg16DMA<bits<8> opcode, bits<4> sel, string opstr>
      : SingleArg16DMA<opcode, sel, (outs), (ins GPR:$argnib), opstr,
                       "$argnib"> {
  let hasSideEffects = 1;
  let mayLoad = 0;
  let mayStore = 0;
}
// SDV's high nibble is the DMA mode constant. Mode 0 is `2f 04`;
// that constant is not a GPR (register A only happens to encode as 0).
class SingleImm16DMA<bits<8> opcode, bits<4> sel, string opstr>
      : SingleArg16DMA<opcode, sel, (outs), (ins uimm4:$argnib), opstr,
                       "$argnib"> {
  let hasSideEffects = 1;
  let mayLoad = 0;
  let mayStore = 0;
}

def SAD : SingleReg16DMA<0x2F, 0x0, "SAD">;
def RAD : SingleReg16DMA<0x2F, 0x1, "RAD">;
def SCT : SingleReg16DMA<0x2F, 0x2, "SCT">;
def RCT : SingleReg16DMA<0x2F, 0x3, "RCT">;
def SDV : SingleImm16DMA<0x2F, 0x4, "SDV">;
def RDV : SingleReg16DMA<0x2F, 0x5, "RDV">;
def EAB : SingleReg16DMA<0x2F, 0x6, "EAB">;
def DAB : SingleReg16DMA<0x2F, 0x7, "DAB">;
def SMN : SingleReg16DMA<0x2F, 0x8, "SMN">;
def RMN : SingleReg16DMA<0x2F, 0x9, "RMN">;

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
