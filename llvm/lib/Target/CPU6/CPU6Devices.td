//===-- CPU6Devices.td - CPU6 processor definitions --------*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

// A target needs at least one processor. CPU6 has one and no features.
def : Processor<"CPU6", NoItineraries, []>;
