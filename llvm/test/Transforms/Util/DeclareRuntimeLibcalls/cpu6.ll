; RUN: opt -S -passes=declare-runtime-libcalls -mtriple=cpu6 < %s > %t.ll
; RUN: FileCheck %s < %t.ll
; RUN: FileCheck %s --check-prefix=ABSENT < %t.ll

; Soft float, unsigned 64-bit divide and the memory routines are libcalls.
; CHECK-DAG: declare {{.*}} @__adddf3(
; CHECK-DAG: declare {{.*}} @__udivdi3(
; CHECK-DAG: declare {{.*}} @__umoddi3(
; CHECK-DAG: declare {{.*}} @memcpy(
; CHECK-DAG: declare {{.*}} @memset(

; Wide shifts and signed multiply, divide, remainder and negate are lowered
; inline (WSHIFTn, 0x46), so they are not.
; ABSENT-NOT: @__ashldi3(
; ABSENT-NOT: @__lshrdi3(
; ABSENT-NOT: @__ashrdi3(
; ABSENT-NOT: @__muldi3(
; ABSENT-NOT: @__negdi2(
; ABSENT-NOT: @__divsi3(
; ABSENT-NOT: @__modsi3(
; ABSENT-NOT: @__divdi3(
; ABSENT-NOT: @__moddi3(
; ABSENT-NOT: @__divti3(
; ABSENT-NOT: @__modti3(
; ABSENT-NOT: @__multi3(
