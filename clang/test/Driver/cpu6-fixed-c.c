// RUN: %clang -### --target=cpu6 -ffixed-c -c %s 2>&1 | FileCheck %s
// RUN: %clang -### --target=cpu6 -c %s 2>&1 | FileCheck %s --check-prefix=DEFAULT
// RUN: not %clang -### --target=msp430 -ffixed-c -c %s 2>&1 | FileCheck %s --check-prefix=OTHER

// CHECK: "-target-feature" "+reserve-c"
// DEFAULT-NOT: "+reserve-c"
// OTHER: error: unsupported option '-ffixed-c' for target 'msp430'
