==============================
User Guide for the CPU6 Target
==============================

.. warning::
   The CPU6 backend is experimental. It is not built unless it is named in
   ``LLVM_EXPERIMENTAL_TARGETS_TO_BUILD``. It is not part of the default
   target list.

.. contents::
   :local:

Introduction
============

CPU6 is the Centurion minicomputer. Words are
16 bits, memory is byte-addressable, and integer data is big-endian. There
is no floating-point unit and no lock-free atomic instruction.

To build the backend, add ``CPU6`` to the ``LLVM_EXPERIMENTAL_TARGETS_TO_BUILD``
CMake option. See :doc:`CMake` for the rest of the LLVM build.

Target triple
=============

The architecture name is ``cpu6``. A freestanding triple is
``cpu6-unknown-none``. The object format is ELF. Pointers are 16 bits.
There is no 32-bit or 64-bit variant, and there is no little-endian
variant.

The data layout is byte-aligned for every type::

  E-P1-p:16:8-i8:8-i16:8-i32:8-i64:8-i128:8-f32:8-f64:8-n8-a:8

``int`` is 16 bits. ``long`` is 32 bits. ``long long`` is 64 bits.

Calling convention
==================

The first four argument words go in ``A``, ``B``, ``Y``, and ``Z``, in
that order. An ``i8`` uses one word. An ``i32`` uses two. Further words
go on the stack. A scalar return uses the same registers: ``i16`` in
``A``, ``i32`` in ``A:B``, and ``i64`` in ``A``, ``B``, ``Y``, ``Z``.
``S`` is the stack pointer.

The only processor name is ``CPU6``. ``-mcpu=`` may be omitted; ``cpu6``
and ``CPU6`` are the same processor.

Return and frame addresses
--------------------------

``JSR`` pushes the caller's ``X`` and leaves the return address in ``X``;
``RSR`` jumps to ``X`` and pops it back. ``__builtin_return_address(0)``
(``llvm.returnaddress``, Zig ``@returnAddress()``) is that value: ``X`` as
it was on entry, or, in a function whose frame pointer replaces ``X``, the
copy of it the prologue pushed. Nothing links one frame to the next, so a
deeper level is 0, and so is ``__builtin_frame_address`` at any level.
Code pointers are address space 1 and data pointers address space 0; both
are 16-bit addresses, and a cast between them keeps the bits.

Atomics
=======

``MaxAtomicInlineWidth`` and the backend's maximum atomic size are both
0. C ``_Atomic`` is not lock-free. Clang and ``AtomicExpand`` lower
atomic operations to ``__atomic_*`` libcalls (``__atomic_load_1``,
``__atomic_store_1``, ``__atomic_fetch_add_1``,
``__atomic_compare_exchange_1``, and the other sizes). The program must
provide those symbols. The backend does not inline them. ``DI`` and
``EI`` mask interrupts; they are not used as atomics.

Interrupts
==========

The machine has 16 interrupt levels, each with its own ``A``, ``B``, ``X``,
``Y``, ``Z``, ``S``, ``C`` and ``P``. A handler runs on its own level's
registers, so an interrupt leaves the interrupted code's registers alone,
except ``C``:

* Taking an interrupt writes the interrupted level's flags (``CL`` bits 7-4)
  and page map (bits 3-0) over the low byte of that level's ``C``. ``CU``
  keeps its value. On CenREE, ``C`` = ``0x1234`` reads ``0x1200`` after one
  interrupt, and ``0xFFFF`` with Link and Fault set reads ``0xFF30``.
* In the handler, the top four bits of ``CU`` are the level ``RI`` returns
  to. A handler that changes them returns to the wrong level. ``RI`` does not
  keep the handler's own ``CL`` either.

By default the compiler allocates ``C`` like any other caller-saved
register. A value it keeps there while interrupts are enabled is silently
corrupted. ``-ffixed-c`` keeps the compiler out of ``C``, ``CU`` and ``CL``::

   clang -target cpu6 -ffixed-c -O2 -c prog.c

It is the ``reserve-c`` target feature: ``llc -mattr=+reserve-c``,
``__attribute__((target("reserve-c")))`` on one C function, or
``"target-features"="+reserve-c"`` on a function in IR. The feature belongs to
each function, so it survives an LTO link and is not lost when objects built
with and without it are linked together.

* Build everything that can be interrupted with it, including libraries and
  the compiler-rt builtins, and everything a handler calls. The linker does
  not check. Code that runs only while interrupts are disabled does not need
  it.
* It does not look inside inline assembly. An asm statement may still name
  ``C``, and then the same rules apply to it. An operand tied to ``C``, such
  as ``"={C}"``, is moved out of ``C`` right after the asm and into it right
  before, so the value is not left there across other code.
* The code is somewhat larger and slower, because one register fewer means
  more saves and spills. Without the option, enable interrupts only inside one
  asm statement that lists ``"C"`` as a clobber.

Floating point and exceptions
=============================

There is no FPU. ``float`` and ``double`` are softened to integer
libcalls (``__addsf3``, ``__adddf3``, and the rest of the compiler-rt
soft-float set). The exception model is none: a C++ ``try`` is not
lowered to an EH runtime.

Relocation model
================

There is no position-independent code. The ELF relocations are
``R_CPU6_16`` and ``R_CPU6_32`` (absolute) and ``R_CPU6_8_PCREL`` (a branch
displacement), with no GOT, no PLT and no 16-bit PC-relative address, and
``ld.lld`` links one image at a fixed address. The backend therefore
compiles every relocation model as static: ``-fPIC``, ``-fPIE`` and
``-relocation-model=pic`` (Zig's default for objects) give the same code
and sections as ``-relocation-model=static``. A jump table is a list of
absolute 16-bit block addresses, and a constant table of pointers stays in
``.rodata``.

Linking
=======

``ld.lld`` links the relocatable ELF objects. The container is 32-bit
big-endian (``EM_CPU6``, 259), like the address fields, the ``.word`` /
``.long`` values, and the DWARF debug info in it. ``-m elf32cpu6`` selects
that target.
``OUTPUT_FORMAT(elf32-cpu6)`` does the same from a script. The default
image base is ``0x100``. Addresses below that are the register file.

The file to copy into memory is a raw image, not Intel HEX. Its first
byte is address ``0x100``. ``--oformat=binary`` skips a ``SHT_NOBITS``
section, and a reset does not clear RAM, so ``.bss`` and ``COMMON`` have
to be zeros in the file. ``lld/ELF/cpu6.ld`` places the image at
``0x100`` and folds those sections into a ``PROGBITS`` ``.data``:

.. code-block:: text

   OUTPUT_FORMAT(elf32-cpu6)
   SECTIONS {
     . = 0x100;
     .text : { *(.text .text.*) }
     .rodata : { *(.rodata .rodata.*) }
     .data (TYPE=SHT_PROGBITS) : {
       *(.data .data.*)
       *(.bss .bss.*)
       *(COMMON)
     }
   }

``(TYPE=SHT_PROGBITS)`` keeps the zeros when the program has no
initialized ``.data``. Input sections are concatenated in command-line
order, so the first object is the first byte of the image. ``-e`` names
the entry symbol stored in ``e_entry``.

An ELF::

   ld.lld -m elf32cpu6 -T cpu6.ld --image-base=0x100 -e main -o prog.elf prog.o

The raw image::

   ld.lld -m elf32cpu6 -T cpu6.ld --image-base=0x100 -e main --oformat=binary -o prog.bin prog.o

``llvm-objcopy -O ihex`` can turn the ELF into Intel HEX if a loader wants
address records. ``ld.lld`` does not write HEX.

Bignum microcode
================

The 0x46 bignum instructions (BNA, BNS, BNC, ZAD, ZSU, M, D, DRM) are
described in ``llvm/lib/Target/CPU6/CPU6InstrBignum.td``. This section
keeps the measurements behind the rule stated there: a wrong result from
an instruction whose selector, lengths, operand order and addresses are
right is a microcode bug, and the backend leaves the instruction in place.

People who have reverse engineered this machine report that the 0x46
arithmetic is wrong for some values, and that the bugs show up more as
the length grows (the hardware length goes to 16 bytes, 128 bits). CPL's
remedy is to run the operation at a higher length and then narrow to the
precision the program asked for. This backend does not do that.
``combineBignumStore`` / ``combineBignumSetCC`` select the operation at
the width of the IR value. A wrong result from an instruction whose
selector, lengths, operand order, and addresses are right is a microcode
bug. Leave the instruction in place. Do not drop the fold, retarget the
operation at compiler-rt, or synthesize a wider intermediate to hide it.
The DRM remainder placement (described in ``CPU6InstrBignum.td``) is
different: that one is understood, and the selector keeps the remainder
off the quotient's bytes. An uncharacterized wrong answer is not a
selection failure.

M (selector 5) is one of those, and the wrong part is Fault. Stepping
webCenREE's microcode (``cpu.step``; ``cen.ts`` does not implement this
selector) stored the low Dest bytes of the signed product on every
trial, big-endian two's complement. Trials: all 65536 one-byte pairs
with both operands in -128..127; the sign, zero, and power-of-two
corners at 2, 4, and 8 bytes, including unequal lengths, Src and Dest at
one address, and Fault both clear and set on entry; the same corners at
3, 5, 6, 7, and 16 bytes, including a 1-byte operand against a 16-byte
one. Same-address operands were part of the 1, 2, 4, and 8 byte runs.
Operands were absolute addresses. Value was set exactly when the stored
bytes were zero, and Minus followed their sign bit. A product of zero
was stored as zeros with Value set, and so was a product of exactly
-(2^(8*DestLen)), whose low Dest bytes are zero. The stored zero is the
right truncation. Link was clear after every multiply in those sweeps. M
also cleared an incoming Link: ADD of 0x8000 and 0x8000 leaves V, Fault,
and Link set, and the following one-byte M ended with Link clear for
2*3, for 0*-1, and for -128*2.

Fault is computed and written. The bit on entry does not stick: RF and
SF before the same multiply produce the same Fault, and the incoming
Link test above had Fault set and a fitting 2*3 cleared it. Two products
write the wrong Fault. Both show up at every Dest length tried, with the
negative factor on either side. The width below is the Dest length. A
1-byte Src against a 16-byte Dest, and a 16-byte Src against a 1-byte
Dest, followed these rules.

* The product is 0 and either operand is negative. Fault is set. 0*0, 0
  times a positive, and a positive times 0 leave Fault clear. All 256
  one-byte pairs of that shape set Fault, and no other one-byte pair
  whose product was 0 did. The bytes are zero and Value is set; only
  Fault is wrong. 0 is not negative, so a negative times a negative is
  not in this set.

* The product is exactly -(2^(8*DestLen)). Fault is clear. The stored
  bytes are zero and Value is set, but the product does not fit in a
  signed Dest, so Fault should be set. On one byte the only such pairs
  are the twelve factorizations of -256 that fit in a signed byte:
  2*-128, 4*-64, 8*-32, 16*-16, 32*-8, 64*-4, and each swap. Every other
  one-byte pair set Fault exactly when the product did not fit. The
  neighbors of this product do set Fault: +2^(8*DestLen) (the most
  negative Dest value times -2, and 4*2^(8*DestLen-2)),
  -(2^(8*DestLen+1)) (that value times 4, and -8*2^(8*DestLen-2)), and
  the most negative Dest value times -1, which overflows to
  +2^(8*DestLen-1). The most negative value itself fits (times 1, and
  -2*2^(8*DestLen-2)) and Fault stays clear. A 16-byte most-negative
  value times a 1-byte 2 misses Fault. A 1-byte 0 times a 16-byte -1
  sets it.

A branch on Fault after M therefore treats a negative times zero as
overflow, and treats an overflow to exactly -(2^(8*DestLen)) as a zero
result that fit. The stored bits and Value are still the low part of the
signed product. Selector, lengths, operand order, and addresses are
right. Leave M at the width of the IR value.
