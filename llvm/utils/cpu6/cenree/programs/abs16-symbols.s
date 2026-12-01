# Phase 0.7: memory-to-memory forms with symbolic addresses. ld.lld fills the
# R_CPU6_16 words, including the first address of MVFR (src),(dst), which is
# followed by the second. MVFR copies AL + 1 bytes; INR (addr),0 adds 1 to
# the word there.
# CENREE-EXPECT: dst=11223344
# CENREE-EXPECT: cnt=0006

	.text
	.globl main
main:
	LDAB 3
	MVFR (src),(dst)
	INR (cnt),0
	RSR

	.data
src:
	.byte 0x11, 0x22, 0x33, 0x44
	.globl dst
dst:
	.byte 0, 0, 0, 0
	.globl cnt
cnt:
	.word 5
