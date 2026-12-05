//===-- CPU6Devices.td - CPU6 processor definitions --------*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

// A target needs at least one processor. CPU6 has one and no features.
// No per-instruction scheduling data. The model only says CPU6 has no
// latency to hide: one instruction at a time, and every result, a load's
// included, is ready for the next instruction. Without it the
// MachineScheduler assumes a load takes four cycles and fills them with
// other work, which can stretch an incoming argument register across a
// byte access that needs AL or BL.
def CPU6Model : SchedMachineModel {
  let IssueWidth = 1;
  let MicroOpBufferSize = 0;
  let LoadLatency = 1;
  let CompleteModel = 0;
}

def : ProcessorModel<"CPU6", CPU6Model, []>;
