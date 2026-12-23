---
name: cpu6-tests
description: >-
  Where CPU6 LLVM/Clang/lld lit tests live, how to run them, and the cleanup
  quality gates (codegen metrics, TableGen encoding dump, targeted emulator
  runs). Use when adding, updating, or running CodeGen/MC/linker/clang CPU6
  tests, when diagnosing lit failures, or before handing a backend change
  to the user for review.
---

# CPU6 tests

Run lit from the checkout root against `build\Release` (see `cpu6-build`).

```powershell
python build\Release\bin\llvm-lit.py -v llvm\test\CodeGen\CPU6 llvm\test\MC\CPU6
python build\Release\bin\llvm-lit.py -v clang\test\CodeGen\CPU6
python build\Release\bin\llvm-lit.py -v lld\test\ELF --filter cpu6
```

Pass one file instead of a directory for a single test. Add `-a` to print a
failure's commands. Each directory's `lit.local.cfg` (or `REQUIRES: cpu6` /
`cpu6-registered-target`) skips a test when the build lacks the CPU6 target.
Pre-existing failures are listed in `llvm/utils/cpu6/KNOWN_FAILURES.md`.

- `llvm/test/CodeGen/CPU6/`: `.ll` and `.mir`. `RUN` lines call
  `llc -mtriple=cpu6` and `FileCheck`; `.mir` adds `-run-pass=`. The
  optimization level is the one on that file's `RUN` line. CHECK lines are
  hand-written: `update_llc_test_checks.py` has no CPU6 support. Change a
  CHECK line only when output changes on purpose, and say why in the change
  summary.
- `llvm/test/MC/CPU6/`: assembly and encodings via `llvm-mc -triple=cpu6`,
  sometimes `llvm-objdump`. `WIPL_DMP.bin` is a real ROM image the
  disassembler must round-trip.
- `lld/test/ELF/cpu6-*.s` (inputs in `lld/test/ELF/Inputs/cpu6-*.s`):
  assemble with `llvm-mc`, link with
  `ld.lld -m elf32cpu6 -T %S/../../ELF/cpu6.ld --image-base=0x100`, check the
  ELF or the `--oformat=binary` bytes. The old `llvm/test/tools/llvm-cpu6-ld`
  suite and `llvm-cpu6-ld` tool are gone.
- `clang/test/CodeGen/CPU6/*.c` (`REQUIRES: cpu6-registered-target`). Each
  file's `RUN` lines compile it at `-O0` and `-O2` with
  `-verify-machineinstrs`. They do not lock opcodes and have no `FileCheck`
  lines. `// TODO(cpu6)` blocks are cases codegen rejects: leave them
  commented until they compile, then uncomment them.

To run one clang RUN line by hand:

```powershell
build\Release\bin\clang.exe -target cpu6 -ffreestanding -O2 -S -mllvm -verify-machineinstrs -o NUL clang\test\CodeGen\CPU6\abi-word.c
```

## Quality gates for backend changes

The backend must never emit worse code as the price of a cleaner source.
Every backend change runs these on top of lit:

1. **Codegen metrics.** `python llvm\utils\cpu6\codegen-metrics.py compare llvm\utils\cpu6\baselines\codegen.json`
   compiles the corpus (the CodeGen `.ll` tests, the clang `.c` tests at
   `-O0/-O2/-Os`, the compiler-rt float/double builtins) and fails if any
   function grows in bytes, instructions, or folded spills+reloads. A
   behavior-preserving (NFC) change must also show no assembly difference:
   `snapshot --asm-dir <dir>` before, then `diff-asm <dir>` after. Refresh
   the baseline (`snapshot`) only at the end of a phase, or with a note in the
   change summary explaining an accepted regression (e.g. a correctness fix).

   Every unit is compiled twice, as is and with `reserve-c` (clang
   `-ffixed-c`, for code that runs with interrupts enabled; see "Interrupts"
   in `llvm/docs/CPU6Usage.rst`). The second unit's name ends in
   `+reserve-c`. Every gate and `diff-asm` cover both, so a change may not
   make either configuration worse.

   `--gate` picks what fails, matching the task tags in
   `llvm/utils/cpu6/OPTIMIZATION_PLAN.md`:
   - `strict` (default, `[lower]` tasks): the rule above.
   - `desc` (`[desc]` tasks: hooks, the TTI, allocation order): the
     totals at any opt level grow, or a function changes egregiously
     (`FLAG_RULES`: bytes or instructions +25% and at least +16 bytes or +8
     instructions; spills+reloads +50% and at least +4). Other per-function
     regressions are printed with `~` and go in the task's notes.
   - `speed` (`[speed]` tasks): strict, except -O2 may grow; CenREE cycles
     are the gate there.

   `--summary` prints totals per opt level and configuration, then what
   `reserve-c` costs over the default (always on for `desc` and `speed`).
   `--now SNAP.json` compares a saved snapshot instead of
   compiling, which is handy for weighing variants side by side.
2. **TableGen encoding dump** for `.td` refactors.
   `python llvm\utils\cpu6\td-encoding-dump.py compare llvm\utils\cpu6\baselines\td-encodings.json`
   fails if any instruction's encoding bits, size, asm string, Defs/Uses, or
   load/store/side-effect flags changed, or a record appeared or vanished.
   Pass `--rename OLD=NEW` for a rename the task allows.
3. **Targeted emulator run** for any change that alters generated code or
   restructures lowering (custom inserters, bignum/block lowering, flags,
   calling convention, instruction semantics). Write or reuse a small,
   self-checking program in `llvm/utils/cpu6/cenree/programs/` that exercises
   just the changed path, build it with `image.py`, and run it in CenREE before
   and after the change (`cpu6-cenree-browser`). It must still pass, and its
   microcycle count must not go up. Report both counts in the change summary.
   Don't run the whole folder routinely; emulator runs are slow.
