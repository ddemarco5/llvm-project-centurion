//===-- CPU6TargetInfo.h - CPU6 target registration -------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_LIB_TARGET_CPU6_TARGETINFO_CPU6TARGETINFO_H
#define LLVM_LIB_TARGET_CPU6_TARGETINFO_CPU6TARGETINFO_H

namespace llvm {

class Target;

Target &getTheCPU6Target();

} // namespace llvm

#endif // LLVM_LIB_TARGET_CPU6_TARGETINFO_CPU6TARGETINFO_H