# RUN: not llvm-mc -triple=cpu6 %s -o /dev/null 2>&1 | FileCheck %s

# Every operand diagnostic gives a located error. A simm16 out of range used
# to reach llvm_unreachable ("Unknown match type detected!").

# The 16-bit displacement of MVFR/CPFR (base),(wdisp),count is simm16.
MVFR (A),(-32768),B
MVFR (A),(32767),B
# CHECK-NOT: :[[@LINE-2]]:
# CHECK-NOT: :[[@LINE-2]]:

# CHECK: :[[@LINE+1]]:11: error: signed 16 bit integer must be between -32768 and 32767
MVFR (A),(32768),B
# CHECK: :[[@LINE+1]]:11: error: signed 16 bit integer must be between -32768 and 32767
CPFR (A),(-32769),B

# CHECK: :[[@LINE+1]]:7: error: unsigned 4 bit integer must be between 0 and 15
STK X,16
# CHECK: :[[@LINE+1]]:4: error: branch target out of range for an 8-bit displacement
BZ 200

# Every parenthesized operand form has to close. Each line gives one error.
# CHECK: :[[@LINE+1]]:11: error: expected ')'
LDA (48879
# CHECK: :[[@LINE+1]]:11: error: expected ')'
LDA (48879]
# CHECK: :[[@LINE+1]]:9: error: expected ')'
LDA ((X)
# CHECK: :[[@LINE+1]]:11: error: expected ')'
LDA ((X),5
# CHECK: :[[@LINE+1]]:14: error: expected ')'
LDA ((PC),205
# CHECK: :[[@LINE+1]]:13: error: unexpected token, expected end of line
LDA (PC),205)
# CHECK-NOT: error:

# DMA: EAB and DAB take no register. SMN and RMN take a low byte register;
# the word forms take a word register.
# CHECK: :[[@LINE+1]]:5: error: invalid operand for instruction
EAB A
# CHECK: :[[@LINE+1]]:5: error: invalid operand for instruction
SMN A
# CHECK: :[[@LINE+1]]:5: error: invalid operand for instruction
RMN AU
# CHECK: :[[@LINE+1]]:5: error: invalid operand for instruction
SAD AL
# CHECK: :[[@LINE+1]]:5: error: unsigned 4 bit integer must be between 0 and 15
SDV 16
# CHECK-NOT: error:
