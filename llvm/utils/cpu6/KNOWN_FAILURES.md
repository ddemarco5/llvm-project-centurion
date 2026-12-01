# CPU6 known test failures

Baseline taken on branch `cpu6-cleanup/phase-B` (2026-11-30), tree configured
as in the `cpu6-build` skill (assertions on).

| Suite | Result |
|---|---|
| `llvm/test/CodeGen/CPU6` + `llvm/test/MC/CPU6` | 48 / 48 pass |
| `clang/test/CodeGen/CPU6` | 11 / 11 pass |
| `lld/test/ELF --filter cpu6` | 10 / 10 pass |

No pre-existing failures.

## Expected compile errors in the metrics corpus

`codegen-metrics.py` records these units as `error` in the baseline. They are
not regressions:

- `CodeGen/byte-frame-range.ll` (`-O0`, `-O2`): `LLVM ERROR: CPU6 byte frame
  access is out of displacement range`. The test asserts this fatal error on
  purpose: there is no fallback for an out-of-range byte frame access yet
  (see "Not in this cleanup" in `CLEANUP_PLAN.md`).

## Portability notes

- `clang/test/CodeGen/CPU6/memops.c` has a RUN line with `-o NUL`, so it
  passes only on Windows. Use `%t` if the suite ever runs elsewhere.
