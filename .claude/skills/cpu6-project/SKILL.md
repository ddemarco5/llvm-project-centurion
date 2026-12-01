---
name: cpu6-project
description: >-
  Centurion CPU6 LLVM backend project context, primary paths, reference
  repositories, and where the cleanup plan and tooling live. Use when
  starting CPU6/EE200 backend work, navigating the Target/CPU6 tree, or
  deciding which external sources are authoritative.
---

# CPU6 LLVM backend

This repo is an LLVM 23 fork (branch `23.x-cpu6`, a private fork) adding a
backend for the Centurion **CPU6** minicomputer (Eldorado Electrodata EE200
lineage).

When changing instruction encoding, semantics, flags, addressing, or codegen,
treat external reverse-engineering sources as authoritative over guesswork.
Prefer matching known hardware/diag behavior over inventing "reasonable"
RISC-like semantics. Architecture notes are in `cpu6-architecture` and
`cpu6-mmu`; how to settle a disputed behavior is in `cpu6-cenree-validation`.

## Paths

| What | Where |
|---|---|
| Backend | `llvm/lib/Target/CPU6/` |
| CodeGen tests | `llvm/test/CodeGen/CPU6/` |
| MC tests | `llvm/test/MC/CPU6/` |
| Linker | `lld/ELF/Arch/CPU6.cpp`, `lld/ELF/cpu6.ld`, tests `lld/test/ELF/cpu6-*.s` |
| Clang target | `clang/lib/Basic/Targets/CPU6.*`, `clang/lib/CodeGen/Targets/CPU6.cpp`, tests `clang/test/CodeGen/CPU6/` |
| Triple, ELF, relocs | `llvm/lib/TargetParser/Triple.cpp`, `llvm/include/llvm/BinaryFormat/ELFRelocs/CPU6.def` |
| Libcalls | `llvm/include/llvm/IR/RuntimeLibcalls.td` (`CPU6SystemLibrary`) |
| Generic LLVM change | `TargetFrameLowering::orderFrameObjectsForCorrectness` + `PrologEpilogInserter.cpp` (kept on purpose) |
| User docs | `llvm/docs/CPU6Usage.rst` |
| Cleanup tooling | `llvm/utils/cpu6/` (metrics, TableGen dump, CenREE harness, emulator programs, baselines) |
| Runtime support (outside repo) | `C:\Users\Dominic\Desktop\cent_stdlibs` (`src/crt0.s`, `src/putchar.c`, mandelbrot demos) |
| CenREE source (outside repo, unbuilt) | `C:\Users\Dominic\Desktop\webCenREE\src\cen.ts` |

How to build is in `cpu6-build`. How to run tests and the quality gates is in
`cpu6-tests`. How to run code on the emulator is in `cpu6-cenree-browser`.

## Cleanup plan

A phased cleanup of the backend is under way: bugs first, then hygiene,
then TableGen infrastructure, then consolidation and deduplication, then
changes that alter output. The full plan, with the audit findings and line
references, is `llvm/utils/cpu6/CLEANUP_PLAN.md`. Read it before starting
a phase.

Work directly in the main checkout on `23.x-cpu6`: no worktrees, no new
branches, no commits or pushes. The user reviews the uncommitted changes and
commits them from their own GitHub GUI.

# Reference repositories

- [EtchedPixels/Centurion](https://github.com/EtchedPixels/Centurion): emulator and notes for CPU6 / EE200 (diag ROM oriented).
- [Meisaka/webCenREE](https://github.com/Meisaka/webCenREE): microcode-level RTL simulation (prefer for disputed instruction behavior). Hosted build: https://eciv.net/meisaka/cen/cen.html
