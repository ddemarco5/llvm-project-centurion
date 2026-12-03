# CPU6 LLVM fork

This is a private LLVM 23 fork (`23.x-cpu6`) that adds a backend for the
Centurion CPU6 minicomputer. Nearly all work here is on that target; leave
the rest of LLVM alone unless the task needs it.

- Start with the `cpu6-project` skill (paths, references), then `cpu6-build`
  (one Visual Studio tree in `build\`, configured with
  `CMAKE_INTERMEDIATE_DIR_STRATEGY=SHORT` for MSVC's path limit; incremental
  CPU6-only rebuilds) and
  `cpu6-tests` (lit suites plus the quality gates).
- The backend cleanup plan, with audit findings and line references, is
  `llvm/utils/cpu6/CLEANUP_PLAN.md`. The optimization plan that follows it
  (target description, unused ISA forms, gates by task tag) is
  `llvm/utils/cpu6/OPTIMIZATION_PLAN.md`.
- **Workflow:** work directly in this checkout on `23.x-cpu6`. No git
  worktrees, no new branches, no commits or pushes. Leave changes
  uncommitted; the user reviews, commits and pushes from their GitHub GUI.
  Keep each plan task a separately reviewable change, and end with a
  summary of what changed and the gate results.
- Generated code must never get worse. Check every backend change with
  `py -3 llvm\utils\cpu6\codegen-metrics.py compare llvm\utils\cpu6\baselines\codegen.json`.
  Behavior-preserving changes must also pass `diff-asm`, and `.td` refactors
  must pass `td-encoding-dump.py compare`. Pre-existing test failures are in
  `llvm/utils/cpu6/KNOWN_FAILURES.md`.
- Changes to generated code or lowering get a small targeted run on the
  CenREE microcode simulator (`cpu6-cenree-browser`); report the
  microcycles before and after in the change summary.
- Instruction semantics: hardware and microcode are the authority
  (`cpu6-architecture`, `cpu6-cenree-validation`, `cpu6-mmu`), not
  RISC-style guesses.
- Use `py -3` for Python on this machine; the bare `python` from Git Bash is
  a Windows Store stub.
