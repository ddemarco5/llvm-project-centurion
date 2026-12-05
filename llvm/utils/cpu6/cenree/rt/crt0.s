# Copied from cent_stdlibs/src/crt0.s so emulator images build from this repo.
#
# Image base must be at or above 0x0100. Addresses below that are the
# register file. Link crt0.o first so this instruction is the first byte.
#
# S grows down. JSR subtracts 2 and stores the return word at the new S,
# so an initial S of 0xF000 writes that word at 0xEFFE, under the device
# page. MUX0 lives at F200 and is not part of this image.
#
# The HLT after main stops the machine only at level 15. At level 0 it
# enters level 15 the way an interrupt does and runs from level 15's P, so
# the machine stops there only if that P addresses an HLT; an RI at level 15
# would resume after this HLT. The CenREE harness ends the run at this HLT
# before it executes.

	.globl _start
_start:
	XFR S, 0xF000
	JSR (main)
	HLT
