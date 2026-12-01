# Copied from cent_stdlibs/src/crt0.s so emulator images build from this repo.
#
# Image base must be at or above 0x0100. Addresses below that are the
# register file. Link crt0.o first so this instruction is the first byte.
#
# S grows down. JSR subtracts 2 and stores the return word at the new S,
# so an initial S of 0xF000 writes that word at 0xEFFE, under the device
# page. MUX0 lives at F200 and is not part of this image.

	.globl _start
_start:
	XFR S, 0xF000
	JSR (main)
	HLT
