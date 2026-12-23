//===-- CPU6InstrControl.td - CPU6 control and branches ----*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

//===----------------------------------------------------------------------===//
// Control
//===----------------------------------------------------------------------===//

// Most control ops change machine state no operand describes (interrupts,
// the halt, the teletype link): HLT, EI, DI, RI, RIM, SYN, DLY, and RSV.

// CenREE: HLT below level 15 enters level 15 the way an interrupt does and
// runs from level 15's P; an RI there resumes after the HLT. Only HLT at
// level 15 stops the machine. The backend treats code after HLT as
// unreachable: a barrier ends its block, so it is a terminator as well.
let isTerminator = 1, isBarrier = 1, hasSideEffects = 1 in
def HLT : OneByteOp<0x00, "HLT">;     // Halt
// llvm.trap is noreturn, so it is the terminating HLT; llvm.ubsantrap is
// legalized to it. llvm.debugtrap (Zig's @breakpoint) is HLT too, but the
// code after it runs once level 15 returns, so that HLT does not end the
// block. CenREE: it leaves the flags and page map of the level that ran it in
// that level's CL. CU, the other registers and the flags are unchanged after
// the RI.
def : Pat<(trap), (HLT)>;
let Defs = [rCL], isCodeGenOnly = 1, hasSideEffects = 1 in
def HLTdebug : OneByteOp<0x00, "HLT">;
def : Pat<(debugtrap), (HLTdebug)>;
let hasSideEffects = 0 in
def NOP : OneByteOp<0x01, "NOP">;     // No-op
// SF and RF write Fault and leave the other three bits alone.
let Defs = [rF], hasSideEffects = 0 in {
def SF : OneByteOp<0x02, "SF">;       // Set Fault
def RF : OneByteOp<0x03, "RF">;       // Reset Fault
}
let hasSideEffects = 1 in {
def EI : OneByteOp<0x04, "EI">;       // Enable Interrupt System
def DI : OneByteOp<0x05, "DI">;       // Disable Interrupt System
}
// SL and RL write Link. CL reads it as well, because it flips the bit.
let Defs = [rL], hasSideEffects = 0 in {
def SL : OneByteOp<0x06, "SL">;       // Set Link
def RL : OneByteOp<0x07, "RL">;       // Reset Link
}
let Uses = [rL], Defs = [rL], hasSideEffects = 0 in
def CL : OneByteOp<0x08, "CL">;       // Complement Link
// isReturn marks the function exit. isTerminator and isBarrier tell the
// machine verifier that control does not fall out of the block. The
// CPU6retglue pattern below selects this opcode. It pops the X that JSR
// saved, from the caller's side of S, after the epilogue has given back this
// function's frame. That pop is not marked mayLoad, as a return's own pop is
// not on other targets: shrink wrapping takes a load with no memory operand
// for a frame access, and the restore could then never come before the
// return.
let isReturn = 1, isTerminator = 1, isBarrier = 1, hasSideEffects = 0 in
def RSR : OneByteOp<0x09, "RSR">;     // Return from Subroutine
// RI is marked FLMV: it returns to the level in bits 15-12 of this level's
// C and reloads that level's flags and map from its own C (CenREE). It is not
// a terminator. Each interrupt level keeps its own PC, so a handler's code
// after RI runs the next time that level is entered; at level 0, whose C
// names level 0, RI goes straight on to the next instruction.
let Defs = FLMV, hasSideEffects = 1 in
def RI : OneByteOp<0x0A, "RI">;       // Return from Interrupt
// webCenREE's opcode table lists 0x0B as illegal. In CenREE it jumped to 0,
// so it is neither a return nor a plain fall-through; no flags are claimed.
let hasSideEffects = 1 in {
def RIM : OneByteOp<0x0B, "RIM">;     // Return from Interrupt Modified
def SYN : OneByteOp<0x0C, "SYN">;     // Enable link to teletype
}
// CenREE: X becomes the address of the next instruction; the flags are
// unchanged.
let Defs = [rX], hasSideEffects = 0 in
def PCX : OneByteOp<0x0D, "PCX">;     // Move PC to X
let hasSideEffects = 1 in
def DLY : OneByteOp<0x0E, "DLY">;     // Delay
// The return from SVC. CenREE: the PC comes from X, X is popped, and the
// other three bytes SVC pushed are dropped (S rises by 5). Control does not
// fall through.
let isReturn = 1, isTerminator = 1, isBarrier = 1, hasSideEffects = 1,
    mayLoad = 1 in
def RSV : OneByteOp<0x0F, "RSV">;     // Return from JSYS using stack

//===----------------------------------------------------------------------===//
// Branches
//===----------------------------------------------------------------------===//

// The operation code byte defines the condition being tested
// The displacement byte, b, contains an eight-bit signed value which specifies
// a jump location relative to PC
// Instruction: <| one |opcode|+127, -128|>
//               |  op code   | disp (b) |
// opcode = 8 bits (high half ones)
// displacement = 8 bits
//------------------------------------//
class Branch<bits<8> opcode, string opstr>
      : SingleArg16<opcode, (outs), (ins brtarget:$argbyte), opstr,
                    "$argbyte"> {
  let hasSideEffects = 0;
  let mayLoad = 0;
  let mayStore = 0;
}

// webCenREE f_branch tests one bit, or Minus|Value for BGZ and BLE.
// BGZ is taken when neither bit is set. BLE is taken when either is.
let isBranch = 1, isTerminator = 1 in {
let Uses = [rL] in {
def BL : Branch<0x10, "BL">;    // Branch if Link Set
def BNL : Branch<0x11, "BNL">;  // Branch if Link Not Set
}
let Uses = [rF] in {
def BF : Branch<0x12, "BF">;    // Branch if Fault Set
def BNF : Branch<0x13, "BNF">;  // Branch if Fault Not Set
}
let Uses = [rV] in {
def BZ : Branch<0x14, "BZ">;    // Branch if Equal to Zero
def BNZ : Branch<0x15, "BNZ">;  // Branch if Not Equal to Zero
}
let Uses = [rM] in {
def BM : Branch<0x16, "BM">;    // Branch if Minus Set
def BP : Branch<0x17, "BP">;    // Branch on Plus
}
let Uses = MV in {
def BGZ : Branch<0x18, "BGZ">;  // Branch if Greater than Zero
def BLE : Branch<0x19, "BLE">;  // Branch if Less Than or Equal to Zero
}
// The sense switches and the interrupt state are not registers here.
let hasSideEffects = 1 in {
def BS1 : Branch<0x1A, "BS1">;  // Branch if Sense Switch 1 Set
def BS2 : Branch<0x1B, "BS2">;  // Branch if Sense Switch 2 Set
def BS3 : Branch<0x1C, "BS3">;  // Branch if Sense Switch 3 Set
def BS4 : Branch<0x1D, "BS4">;  // Branch if Sense Switch 4 Set
def BI : Branch<0x1E, "BI">;    // Branch on interrupts enabled
// BCK: branch on AH at interrupt level 1 bit 0 set (probably).
def BCK : Branch<0x1F, "BCK">;
}
}

// Each flag test and its inverse, for branch analysis and for reversing a
// branch. The sense-switch tests above have no inverse.
class CPU6OppositeBranch<Instruction br, Instruction opposite> {
  Instruction Opcode = br;
  Instruction Opposite = opposite;
}
multiclass OppositeBranches<Instruction a, Instruction b> {
  def _a : CPU6OppositeBranch<a, b>;
  def _b : CPU6OppositeBranch<b, a>;
}
defm OppL : OppositeBranches<BL, BNL>;
defm OppF : OppositeBranches<BF, BNF>;
defm OppZ : OppositeBranches<BZ, BNZ>;
defm OppM : OppositeBranches<BM, BP>;
defm OppGZ : OppositeBranches<BGZ, BLE>;
def CPU6OppositeBranchTable : GenericTable {
  let FilterClass = "CPU6OppositeBranch";
  let CppTypeName = "CPU6OppositeBranch";
  let Fields = ["Opcode", "Opposite"];
  let PrimaryKey = ["Opcode"];
  let PrimaryKeyName = "getCPU6OppositeBranch";
}

// The byte is a service number, not a displacement. CenREE: SVC stays at the
// current level and jumps to 0x100. It pushes a word laid out like C (level
// and status, then flags and map), then X, then the service byte, and leaves
// the address after the SVC in X for RSV.
let hasSideEffects = 1, mayLoad = 0, mayStore = 0 in
def SVC : SingleArg16<0x66, (outs), (ins uimm8:$argbyte), "SVC",
                      "$argbyte">; // System call

//===----------------------------------------------------------------------===//
// Jumps and calls
//===----------------------------------------------------------------------===//

// JMP and JSR have no literal form. Direct is opcode 0x79/0x71 plus a
// big-endian address: webCenREE lea_dir reads it with pcfetchw, then f_jsr
// pushes X and sets X to the PC it just advanced past that word. RSR copies
// X into the PC and pops the saved X, so from the caller X is unchanged.
// X is callee-saved, which is that fact: listing it as a use here would
// demand a defined X even in a function that never touches it. S is a use
// because the push reads it. The call's register mask says which other
// registers the callee gives back.
// JMP and JSR use LDX's modes: the target is in the instruction, read from
// memory (the double parentheses), or a register, which an _I or _D form
// steps. JSR also pushes X, which is not marked as a store: isCall already
// orders it, and the call node its patterns match does not store.
//
// JMP (PC),b is the selected jump; JMP (addr) is its long form after branch
// relaxation.
let isBranch = 1, isTerminator = 1, isBarrier = 1, hasSideEffects = 0 in
defm JMP : MemModes<0x70, "JMP", 0, 0, /*indBr=*/1>;

let isCall = 1, hasSideEffects = 1, Uses = [rS] in
defm JSR : MemModes<0x78, "JSR", 0, 0>;

//===----------------------------------------------------------------------===//
// Control patterns
//===----------------------------------------------------------------------===//

// Select the return node LowerReturn builds. RSR is marked isReturn,
// isTerminator, and isBarrier above.
def : Pat<(CPU6retglue), (RSR)>;

// STK and POP are not selected here. A Pat matches one DAG node, and nothing
// in the DAG means "save whichever of X, Y, Z this function clobbers."
// That set is CSR in CPU6CallingConv.td. The prologue inserter asks
// CPU6FrameLowering::spillCalleeSavedRegisters, which emits one STK per
// contiguous stretch of X, Y, Z and a matching POP in front of RSR. Same
// split as MSP430 PUSH/POP.

def : Pat<(br bb:$dst), (JMP_3 bb:$dst)>;
def : Pat<(brind GPR:$r), (JMP_5_0 GPR:$r)>;

// A direct target: a named function is a target global or an external
// symbol, and a numeric address is the same encoding with an immediate.
multiclass CallTargets<SDNode node, Instruction inst> {
  def : Pat<(node (i16 tglobaladdr:$dst)), (inst tglobaladdr:$dst)>;
  def : Pat<(node (i16 texternalsym:$dst)), (inst texternalsym:$dst)>;
  def : Pat<(node (i16 imm:$dst)), (inst imm:$dst)>;
}
defm : CallTargets<CPU6call, JSR_1>;
// Indirect. webCenREE's indexed form with M' = 0 reads the word register
// and does not modify it. `JSR (X)` encodes as 7D 40.
def : Pat<(CPU6call GPR:$dst), (JSR_5_0 GPR:$dst)>;
