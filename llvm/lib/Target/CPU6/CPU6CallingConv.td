//===-- CPU6CallingConv.td - Calling conventions for CPU6 --*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Which physical registers hold incoming arguments and the value `ret` hands
// back. TableGen turns each CallingConv into a C++ function
// (CC_CPU6 / RetCC_CPU6) that CCState::Analyze* calls.
//
// A CC action returns false when it handled the value. If every action
// declines, the generated function returns true and Analyze* reports
// "unable to allocate function argument/return".
//
// `ret void` does not consult these lists. A returned i16 does, once
// LowerReturn calls AnalyzeReturn.

// Incoming arguments. Word values are i16 because GPR holds 16 bits.
// A byte argument travels in the word register, extended per its signext or
// zeroext attribute, so the list stays one register per argument. Passing it
// in AL/BL/YL/ZL instead loses what signext/zeroext promise about the upper
// half, and makes the byte a live-in of the AL-only byte load/store class.
//
// The fifth word spills to the stack, one word per slot, aligned to a byte:
// a word store has no alignment requirement. These offsets are where the
// caller writes, relative to S just before JSR. JSR then pushes X, so the
// callee sees the same word at incoming S + offset + 2.
//
// A variadic call is the same assignment, after LowerCall and
// LowerFormalArguments have reserved an 8-byte home (one word per argument
// register) with CCState::AllocateStack. The first stack word is then at
// offset 8, immediately after Z's home, and va_arg walks that run. A
// non-variadic call does not reserve the home, so its fifth word stays at
// offset 0.
def CC_CPU6 : CallingConv<[
  CCIfType<[i8], CCPromoteToType<i16>>,
  CCIfType<[i16], CCAssignToReg<[rA, rB, rY, rZ]>>,
  CCIfType<[i16], CCAssignToStack<2, 1>>,
]>;

// Where `ret` places its value. A returned byte is promoted to a word.
// An i16 uses A. Wider values are split into i16 parts before this list is
// consulted, high half first: an i32 is A:B, an i64 (and a softened f64) is
// A, B, Y, Z. That is the big-endian order of the data layout. A fifth word
// makes CanLowerReturn decline, and the value is returned through memory.
//
// Y and Z are also callee-saved, below. A function that returns in one of
// them drops it from its save list, and a call that receives it clears it
// in that call's preserved mask. Otherwise the epilogue POP, or a caller
// that kept a value in Y, overwrites the result. A and B are caller-saved,
// which is why a two-word return needs none of this. MSP430, ARC, and
// Xtensa keep their return registers out of the callee-saved list entirely.
// CPU6 has no spare caller-saved GPR besides C, so Y and Z stay callee-saved
// for every function that does not return in them.

def RetCC_CPU6 : CallingConv<[
  CCIfType<[i8], CCPromoteToType<i16>>,
  CCIfType<[i16], CCAssignToReg<[rA, rB, rY, rZ]>>,
]>;

// Registers a callee must hand back unchanged. X, Y, and Z sit next to each
// other, so STK and POP can move a contiguous stretch in one instruction.
// A function that writes only Z saves Z. One that writes X and Z, but not Y,
// saves Y as well (determineCalleeSaves), so one STK X,5 covers all three;
// only when Y holds the return value does it save X and Z with two STKs.
// A, B, C, and P stay caller-saved. Y and Z are also argument registers:
// the incoming value is the argument, and the callee still restores it.
// X has to be here: it holds the return address that RSR jumps through.
// The order is Z, Y, X on purpose. The prologue inserter gives the first
// register in this list the slot nearest the incoming S, and STK leaves Z
// there with X at the lowest address.
def CSR : CalleeSavedRegs<(add rZ, rY, rX)>;
