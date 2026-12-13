# CPU6 backend TODO

Known gaps that are not part of `CLEANUP_PLAN.md` or `OPTIMIZATION_PLAN.md`.
Each item says what fails today, why, and the suggested fix. Changes made
for an item follow the usual gates (`cpu6-tests` skill): lit, `codegen-metrics
compare`, and a targeted CenREE run for anything that changes generated code.

## 1. Computed goto with a label address in a variable

**What fails** (found 2026-12-12, clang at `-O0` and `-O2`): a label
address held in a local crashes an assertions build in
`ConstantFolding.cpp`: `CastInst::castIsValid(Instruction::BitCast, C,
DestTy) && "Invalid constantexpr bitcast!"`:

```c
int g(int i) { void *p = i ? &&a : &&b; goto *p; a: return 10; b: return 20; }
```

A static table of labels works:

```c
int f(int i) {
  static void *const lbl[] = { &&a, &&b };
  goto *lbl[i];
a: return 10;
b: return 20;
}
```

**Why.** The data layout puts code in address space 1 (`P1`), and data
pointers are address space 0. A block address is a code pointer, but C's
`void *` is a data pointer, so clang wraps every `&&label` in an
`addrspacecast` from 1 to 0. `CPU6TargetMachine::isNoopAddrSpaceCast`
says a cast between 0 and 1 keeps the bits, which is what lets the
AsmPrinter emit the table and SelectionDAG drop the cast. The local form
reaches a constant fold that tries a plain bitcast across the two address
spaces and trips the assertion before code generation.

**Suggested fix.**

- Find the fold that builds the bitcast (run `clang -mllvm
  -print-after-all`, or bisect with `opt`) and make it emit an
  `addrspacecast` there, or keep the select from being folded through the
  cast.
- Tests: a CodeGen `.ll` with a constant `blockaddress` table and an
  `indirectbr`, the two C cases above in `clang/test/CodeGen/CPU6/`, and a
  CenREE program that jumps through both forms.

Zig has no computed goto. Whether its LLVM output ever uses `indirectbr`
(for example for a labelled `switch` with `continue :sw`) on CPU6 is
untested.

## 2. Position-independent code and relocatable images

**Today.** There is no PIC. `CPU6TargetMachine` compiles every relocation
model as static, and the Zig fork defaults CPU6 objects to non-PIC
(`hasPic` in `zig/src/target.zig`). `ld.lld` links one image at a fixed
address, `0x100` by default. `llvm/docs/CPU6Usage.rst` ("Relocation model")
and `llvm/test/CodeGen/CPU6/reloc-model.ll` describe and pin this.

**Why PIC can't simply be turned on.** The pieces it needs do not exist:

- The ELF relocations (`CPU6.def`) are `R_CPU6_16` and `R_CPU6_32`
  (absolute) and `R_CPU6_8_PCREL` (a branch byte). There is no 16-bit
  PC-relative relocation, no GOT or PLT relocation, and no dynamic
  relocation (`R_*_RELATIVE`).
- The ISA's only PC-relative addressing is `(PC)+b` and `((PC),b)`, an
  8-bit signed displacement. Data is reached by a 16-bit absolute address
  or by a register plus a 16-bit displacement.
- Code can read its own address only through a call: `JSR` pushes X and
  leaves the return address in X (`CPU6InstrControl.td`, from webCenREE's
  `f_jsr`).

**Decide first whether it is needed.** The MMU (`cpu6-mmu` skill) maps
pages per map level, so an operating system can give each program the same
virtual addresses, and a program linked at a fixed address runs wherever
its pages live in physical memory. PIC matters only for loading code at an
address chosen at run time without remapping: several programs in one map,
overlays, or shared code.

**Option A: relocatable images (load-time fixups). Suggested first.** Code
stays absolute. The linker keeps a list of every absolute address in the
image, and a small loader adds the load offset to each one before jumping
to the entry. This is how most 16-bit systems loaded relocatable programs.

- lld: emit a position-independent executable (`-pie`) for CPU6 with
  dynamic relocations. Add a relative relocation (for example
  `R_CPU6_RELATIVE`) to `CPU6.def`, and set `relativeRel`,
  `symbolicRel = R_CPU6_16` and `getDynamicRelocType` in
  `lld/ELF/Arch/CPU6.cpp`. `--oformat=binary` drops the relocation
  section, so either ship the ELF or define a small "raw image plus fixup
  table" format, written by a script like `cenree/image.py`.
- Backend: none. Absolute `R_CPU6_16` fields are what get fixed up.
- Runtime: a loader (Zig or assembly) that walks the fixup table; and
  `cpu6.ld` / `lld/ELF/cpu6.ld` variants without the fixed `. = 0x100`.
- Tests: lld tests that check the dynamic relocations, and a CenREE run
  that loads one image at two addresses and checks both work.

**Option B: true PC-relative code.** Code runs unmodified at any address.

- A base register per function: `JSR` to the next instruction, then take X
  (and restore it), like x86-32's `__x86.get_pc_thunk`. That costs a call
  and a register in every function that touches globals, a lot on CPU6.
- A new 16-bit PC-relative relocation (`S + A - P` into a 16-bit
  displacement) for `reg + disp16` accesses to globals, in `CPU6.def`,
  the MC fixups and `lld/ELF/Arch/CPU6.cpp`.
- Jump tables of 16-bit label differences: `getJumpTableEncoding` returning
  `EK_Custom32` with `LowerCustomJumpTableEntry` emitting `.word L - base`,
  plus `getPICJumpTableRelocBase`. The generic `EK_LabelDifference32` (32-bit
  entries) is what crashed selection before PIC was made static.
- Constant pointer tables still need load-time fixups (Option A) unless
  they are rewritten as offsets. Without shared libraries there is no need
  for a GOT or PLT: every symbol is local to the one image.
- Only after this exists should `getEffectiveRelocModel` honor
  `Reloc::PIC_` again, and `reloc-model.ll` change to check PIC output.
