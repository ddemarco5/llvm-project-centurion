# CPU6 backend optimization plan

## Context

The cleanup plan (`llvm/utils/cpu6/CLEANUP_PLAN.md`) left the backend readable, deduplicated and covered by quality gates. This plan makes LLVM generate better CPU6 code in two ways:

- **Describe the target to LLVM.** Give the generic optimizers (LSR, CodeGenPrepare, constant hoisting, unrolling, switch lowering, register allocation, prologue placement) an accurate picture of CPU6, so they make good choices on their own.
- **Use the ISA.** Select instruction forms the backend already encodes, or can encode, but never generates.

Per-instruction cycle weights are out of scope: no scheduling model and no cost tables built from microcycles.

A read-only survey of `llvm/lib/Target/CPU6/` (2026-12-02) found the following.

- **Already in place:**
  - LLVM's default `BasicTTIImpl` (from `CodeGenTargetMachineImpl`), which forwards to the `TargetLowering` defaults;
  - the machine outliner, at minsize only;
  - branch relaxation, and post-RA `CPU6ShrinkInstrs`;
  - post-increment and pre-decrement loads and stores;
  - the bignum (0x46) and block (0x47) DAG combines;
  - tail calls to direct callees.
- **Left at LLVM defaults:**
  - every addressing, extend and truncate cost hook in `TargetLowering`;
  - no CPU6 TTI: no LSR, constant-hoisting or unrolling preferences;
  - jump tables off (`setMinimumJumpTableEntries(UINT_MAX)`, `CPU6ISelLowering.cpp:185`);
  - no shrink wrapping;
  - no `foldMemoryOperandImpl`;
  - no allocation-order tuning: `GPR` is A B X Y Z S C P (`CPU6RegisterInfo.td:81`), so the callee-saved X, Y and Z come before the caller-saved C;
  - no `mayBeEmittedAsTailCall`;
  - no BypassSlowDivision.
- **Seen in the output:**
  - `mandelbrot-16.c` `main` spills five stack-slot addresses (`ADD S,B,n`). The `frameaddr` pattern's `ADDimm` (`CPU6InstrMemory.td:206`) is not rematerializable; `isReMaterializableImpl` accepts only `XFRimm` (`CPU6InstrInfo.cpp:485`).
  - Word accesses split their displacement at 8 bits (`SelectAddr`, `CPU6ISelDAGToDAG.cpp:186`), although `XFR`/`STR (r),d` take a 16-bit displacement. `addr.ll` `far` (:34-37) locks in `ADD A,A,200; XFR (A),A,0` (8 bytes) where `XFR (A),A,200` (4 bytes) would do.
- **ISA forms never selected:**
  - memory INR, DCR, CLR, IVR and SRR (`CPU6InstrALU.td:144-186`);
  - the 3-byte LDA/LDB/LDX/STA/STB/STX forms, where a 4-byte XFR/STR is used, and the 2-byte LDAB/LDBB literal forms;
  - FILR;
  - indirect `((abs))` addressing and `JSR ((abs))`;
  - BF and BNF (a signed compare biases both operands with ORE instead, 8 bytes per compare, `br.ll:64-68`);
  - the word ALU memory-source modes, which the `.td` does not define at all;
  - the SCN, CPV and MVV block selectors.

**Decisions from the user:**

1. **A more complete target description is a win.** Description tasks are tagged `[desc]`: hooks, the TTI, allocation order and similar. They are judged on the corpus, not per function. Per-function regressions are accepted and listed in the task's notes. Stop and investigate only when something egregious happens: a large jump in instruction count, or spills and reloads growing out of proportion. That points to a bug elsewhere, or to an edge case that needs its own custom lowering, which becomes a new task.
2. **Speed may cost bytes at -O2.** A `[speed]` task may grow -O2 code when CenREE shows a clear cycle win. -Os and -Oz must never grow.
3. **Microcode-dependent items are the final phase (O5).** Each starts with a CenREE characterization program and becomes a dead end if the hardware does not behave as needed.
4. **New lowering keeps the strict rule.** Tasks tagged `[lower]` add patterns, inserters or C++ lowering. They should win by construction, so any per-function regression is a bug in the new lowering.

---

## Ground rules for every task

1. **Main checkout, user commits.** Work directly in the main checkout on `23.x-cpu6`. No worktrees, no branches, no commits or pushes. Keep each numbered task one reviewable change, suggest a commit title (`[CPU6] O1.1: 16-bit word displacement`), and stop for review.
2. **Worth-it pass first.** Before editing, estimate the size of the change and what it should gain. If it is not a win for code quality, size, speed or completeness, record it as a dead end in the row and stop.
3. **Skills.** Use `cpu6-build`, `cpu6-tests`, `cpu6-asm-listing`, `cpu6-cenree-browser`, and, before relying on any instruction's behavior, `cpu6-architecture` and `cpu6-cenree-validation`. Microcode is the authority.
4. **Lit before and after:** `llvm/test/CodeGen/CPU6`, `llvm/test/MC/CPU6`, `clang/test/CodeGen/CPU6`, and `lld/test/ELF --filter cpu6`. Change CHECK lines only when output changes on purpose, and say why.
5. **Metrics gate, by tag.** Use `codegen-metrics.py compare llvm\utils\cpu6\baselines\codegen.json` with the mode from T.1:
   - `[desc]`: the corpus totals at each opt level (bytes, instructions, spills+reloads) must not get worse. Investigate every function T.1 flags as egregious. List the accepted regressions in the row, and refresh the baseline with a note.
   - `[lower]`: strict per function, as in the cleanup plan.
   - `[speed]`: at -O2, growth is allowed with a CenREE cycle win; -Os and -Oz stay strict.
   - `.td` changes also run `td-encoding-dump.py compare`. A behavior-preserving change also runs `diff-asm`.
6. **CenREE before and after** for every task that changes generated code. Reuse `llvm/utils/cpu6/cenree/programs/` and add small targeted programs as needed. Pass `run.js` to the page exactly as `image.py` wrote it. Report pass/fail and the microcycles before and after.
7. **Comments describe what the code does now.** History goes in the row's notes and the change summary.
8. **No re-proposing dead ends** from the cleanup plan (listed under "Not in this plan").

---

## Phase T: tooling

| # | Task | Done when |
|---|---|---|
| T.1 | **Metrics modes.** `codegen-metrics.py compare` gains:<br>• `--summary`: totals at each opt level (bytes, instructions, spills+reloads), before and after;<br>• flags for egregious per-function changes. Starting thresholds: bytes up at least 25% and 16 bytes; spills+reloads up at least 50% and 4;<br>• `--gate desc\|strict\|speed`, which picks the exit status for ground rule 5. `strict` stays the default. | On the current tree every mode exits 0 with no flags; the skill `cpu6-tests` documents the modes. **Done.** `compare --gate strict|desc|speed`, `--summary` (totals per opt level over the units that compile in both), `--now SNAP.json` (compare a saved snapshot without compiling), and `FLAG_RULES` for the egregious thresholds. Checked on the 6.9 `list-burr` snapshot against `source`: `strict` fails (48 regressions); `desc` lists the 48 and fails on one flag (`__floatunsisf` spills+reloads 12 -> 18); `speed` accepts the -O2 growth and fails on the one -Os regression. **Baseline refreshed** (`baselines/codegen.json`) as the starting point for this plan: the old one predated 6.7's accepted `carry.ll` growth and 6.3-6.10's improvements. Per opt level now: -O0 15,192 bytes / 4,788 instructions / 937 spills+reloads; -O2 41,537 / 13,254 / 2,069; -Os 4,502 / 1,689 / 130. All three gates pass on it. |
| T.2 | **CenREE speed set.** Small self-checking programs in `cenree/programs/`:<br>• a loop over an array with an index and a pointer (LSR, unrolling);<br>• a switch with 8 or more dense cases (jump tables);<br>• a function with an early exit before any call (shrink wrapping);<br>• i32 division and remainder with small operands (division bypass). | All pass; baseline microcycles are recorded in this row. **Done.** `speed-loop.c` (4 loops over 40 words), `speed-switch.c` (10 cases plus default, 40 calls), `speed-early-exit.c` (`f` saves with `STK X,5` before its zero test; 28 of 32 calls exit), `speed-div32.c` (8 `__udivsi3`/`__umodsi3` pairs; links those two compiler-rt files, command in its header). Baselines (hosted CenREE v0.23, `-O2`, the tree at this task), instructions / microcycles: `speed-loop` 1,574 / 31,737; `speed-switch` 1,077 / 34,006; `speed-early-exit` 614 / 13,892; `speed-div32` 5,251 / 116,667. |

## Phase O1: visible quick wins `[lower]`

| # | Task | Done when |
|---|---|---|
| O1.1 | **16-bit word displacement.** Split an address by access width: a word access (`XFRidx`, `STRidx`, and the word pseudos) keeps up to 16 bits; a byte access keeps a signed byte. Use either a second ComplexPattern (`waddr`), or a width argument shared through `splitBaseOffset` (`CPU6ISelDAGToDAG.cpp:186`). Fix the header comment in `addr.ll` and the comment at `CPU6InstrInfo.td:375-385`. | `addr.ll` `far` is `XFR (A),A,200`; metrics strict; CenREE program with a struct field beyond 127 bytes. **Done.** `SelectWordAddr` (`CPU6ISelDAGToDAG.cpp`) splits at 16 bits and backs a new `waddr` ComplexPattern, which the `XFRidx`/`STRidx` patterns use (`CPU6InstrMemory.td`). Byte accesses and inline-asm `m` operands keep the signed-byte `addr`. Address-mode comment in `CPU6InstrInfo.td` rewritten. **Tests:** `addr.ll` `far` is `XFR (A),A,200`; new `farst` (`STR B,(A),-300`) and `farb` (a byte at 200 still adds first). **Gates:** lit 72/72 + lld 11/11. Metrics strict: no function regresses; `far` 9 -> 5 bytes at -O0 and -O2. The only flags are the `addr.ll` unit totals, which grow by the two new functions. No other corpus function has a word offset outside a signed byte, so the corpus total does not otherwise move. `td-encoding-dump` compare shows only 5 differences that predate this task (6.4/6.6 renamed `SPILLB`/`RELOADB`/`MULHUb` and added `STBYTEfi`/`STBYTEabs`; that baseline was never refreshed). **CenREE:** new `cenree/programs/far-field.c` (fields 200 and 300 bytes into a struct, read in a loop and written back): 442 -> 422 bytes, 51 -> 43 instructions, 1,350 -> 1,164 microcycles, passing before and after. |
| O1.2 | **Rematerialize stack-slot addresses.** An `ADDimm` of a frame index (the `frameaddr` pattern, `CPU6InstrMemory.td:206`) whose M/V defs are dead is rematerializable. Do this with either a dedicated pseudo flagged `isReMaterializable` and `isAsCheapAsAMove`, or the flag plus a frame-index check in `isReMaterializableImpl` (`CPU6InstrInfo.cpp:485`). | The five slot-address spills in `mandelbrot-16.c` `main` are gone; metrics strict; CenREE `mandelbrot-16` or a smaller program with several live slot addresses. **Done.** `ADDimm` carries `isReMaterializable`; `isReMaterializableImpl` (`CPU6InstrInfo.cpp`) accepts it only for a frame-index operand with dead flag defs, and rejects every other `ADDimm`. `reMaterialize` stops with a fatal error if a recomputed slot address would land where Fault or Link is provably live: no flag-free instruction forms S+k, and Link is live only inside shift and rotate chains, which never use a slot address. Also tried declaring the slot address `isAsCheapAsAMove`: byte-identical corpus, so not kept. **Gates:** lit 72/72 + lld 11/11; `td-encoding-dump` shows the one intended difference (`ADDimm` `isReMaterializable` 0 -> 1). Metrics against the O1.1 tree: -O2 41,546 -> 41,481 bytes, 13,258 -> 13,243 instructions, 2,069 -> 2,049 spills+reloads; -O0 and -Os unchanged. `mandelbrot-16 main` 520 -> 483 bytes and 23 -> 13 spills+reloads (its five slot-address spills are gone); `mandelbrot-fixed main` 929 -> 899 and 65 -> 58; `__muldf3` 3,416 -> 3,409 and 296 -> 294. **Accepted regression:** `__divdf3` 5,297 -> 5,306 bytes (+0.17%) and 1,768 -> 1,772 instructions, with one fewer spill+reload (441 -> 440). The user accepted it; the baseline is refreshed (it also picks up O1.1's new `addr.ll` functions). It is register-assignment churn far from any slot address (a 2-byte `AAB` becomes a 4-byte `ADD`, plus one more spill site). **CenREE:** new `cenree/programs/slot-addr.c` (four stack arrays passed by address on each of 10 iterations, more addresses than callee-saved registers): 587 -> 544 bytes, 463 -> 434 instructions, 17,539 -> 16,606 microcycles, same results before and after. **Guard widened (after O1.3):** `reMaterialize` checked only Fault and Link, and only for a slot address, with `computeRegisterLiveness`, which looks a few instructions ahead and ignores flags live into a successor. It now checks every flag the original writes (Minus and Value for `XFRimm` too) with `isFlagLiveAt`, the same scan `copyPhysReg` uses. No output change: the strict totals match, and a probe of eight constant selects under register pressure compiles at -O0 to -Oz without tripping it. |
| O1.3 | `[lower]` **Bug: byte load at a large offset crashes.** At -O2, `unsigned char buf[600]; unsigned sumb(unsigned n) { unsigned s = 0; for (unsigned i = 0; i < n; ++i) s += buf[i + 200]; return s; }` fails in post-RA pseudo expansion with `CPU6 byte access needs AL or BL, and its data register is part of its base`. It predates this plan (the O1.2 tree fails the same way). Find why the allocator gives the byte load's data and base the same register, fix it, and add the reproducer as a CodeGen test. | The reproducer compiles at -O0, -O2 and -Os; new CodeGen test; metrics strict; CenREE run of the loop. **Done.** The allocator was right to reuse the register: the load kills its pointer `X` and writes `XL`, which is legal. `expandByteAccess` (`CPU6InstrInfo.cpp`) could only route the byte through AL or BL by swapping one with the data register, and with A and B both live that swap would change the address first, so it stopped with a fatal error. Now, when the data register is part of the base, the accumulator outside the base is saved with `STK` and restored with `POP` around the access (`STK A,1; LDAB (X),0; XAXB; POP A,1`); STK and POP leave the flags alone. The same path covers a store of the base's own low byte, which the swap also got wrong (it wrote the base before the store). Tests: `load_into_base` and `store_from_base` in `spill-byte.mir`, and `byte-load-base.ll` (the reproducer as IR). Metrics strict: pass, no function changed (the only difference is the new unit). CenREE: new program `byte-base.c` (sums `buf[200..299]`), passes, 5,421 instructions / 97,300 microcycles; no before figure, since the old compiler crashed on it. |

## Phase O2: describe the target to LLVM `[desc]`

O2.4, O2.5 and O2.7 are `[speed]`.

| # | Task | Done when |
|---|---|---|
| O2.1 | **`isLegalAddressingMode`:**<br>• byte: (r)+simm8;<br>• word: (r)+simm16 (after O1.1);<br>• a global plus a constant: absolute;<br>• no r+r and no scale.<br>LSR and CodeGenPrepare's address sinking read this through `BasicTTIImpl`. | Metrics `desc`; CenREE T.2 loop program. **Done, no output change.** `CPU6TargetLowering::isLegalAddressingMode` (`CPU6ISelLowering.cpp`) accepts a global plus a 16-bit constant with no register, a bare constant, or one register plus a constant (signed byte for a 1-byte access, 16 bits otherwise), and rejects register plus register and any scale. LLVM's default already allowed register plus constant up to 16 bits, so the differences (globals accepted, r+r and scaled forms rejected, byte offsets limited) change no decision on the current corpus. `diff-asm` against the O1.2 tree: all 114 units byte-identical; also identical on `speed-loop.c` and on probe loops with word offsets of 200 and byte offsets of 150 and 300. Kept as a correct description for the TTI work (O2.3) and later lowering. No CenREE run: no code changed. **Follow-up noted:** the word displacement can hold a global's address (`g[i]` as `XFR (r),dst,g`), but the selector does not form that mode yet, so the hook does not claim it. **Found while probing:** a pre-existing crash in byte loads at a large offset, now task O1.3. |
| O2.2 | **Conversion costs:**<br>• `isTruncateFree` i16→i8, a byte subregister;<br>• `isZExtFree` only where the extend really is free (check byte loads);<br>• `isNarrowingProfitable`;<br>• `shouldReduceLoadWidth`: a big-endian byte load of either half is cheap. | Metrics `desc`. **Done.** In `CPU6ISelLowering.h`: `isTruncateFree` (both the `Type` and `EVT` forms) is true for an integer truncated to 8, 16 or 32 bits, since that only picks a byte half or a word out of registers already there; `isNarrowingProfitable` follows it. `isZExtFree` stays false (zero-extending a byte is `ANDimm 255` or a `CLRB` of the high half, and LDAB fills only the low byte), and `shouldReduceLoadWidth` already defaults to true for scalars, so neither needed a change. Metrics `desc`: pass; -O2 total -4 bytes / -1 instruction, all in `__mulsf3`, where a test of bit 7 of the low byte (`AND C,B,128; XFR B,B; BNZ`) became a byte sign test (`XFRB CL,CL; BM`). No other function changed. `isNarrowingProfitable` alone changed nothing (`diff-asm`: 115 units identical); nearly every DAG narrowing also requires `isZExtFree`. Kept as the right description for later tasks. CenREE `fmul.c` (`__mulsf3` and `__muldf3`): 3,385 -> 3,380 instructions, 126,084 -> 125,954 microcycles, both pass. |
| O2.3 | **CPU6 TTI.** Add `CPU6TargetTransformInfo.{h,cpp}` (pattern: `llvm/lib/Target/AVR/AVRTargetTransformInfo.*` and `Lanai`), add it to CMake, and override `getTargetTransformInfo` in `CPU6TargetMachine`. Hooks:<br>• `isLSRCostLess`, instructions first;<br>• `getNumberOfRegisters` and `getRegisterBitWidth` (16);<br>• `getIntImmCost`: an i16 immediate is free, a wider one costs per word, which feeds ConstantHoisting;<br>• `getArithmeticInstrCost` for i32/i64 multiply, divide and shift, which become bignum instructions, loops or calls. | Metrics `desc`; CenREE T.2 loop program and `fadd`. **Done.** New `CPU6TargetTransformInfo.{h,cpp}` (`CPU6TTIImpl` on `BasicTTIImplBase`), in CMake, returned by `CPU6TargetMachine::getTargetTransformInfo`. The bare class is byte-identical to the default `BasicTTIImpl` on all 115 units. Hooks kept, each measured on its own: `getNumberOfRegisters` (6 scalar, 0 vector) and `getRegisterBitWidth` (16 scalar, 0 vector): no output change; `isLSRCostLess` (instructions, then registers, as AVR): no output change, no corpus loop had a tie it breaks; `getArithmeticInstrCost`: an i32/i64 multiply, signed divide or remainder costs `TCC_Expensive` per word, an unsigned divide or remainder of those widths (a libcall) twice that, and a shift by a variable count (a loop at any width) `TCC_Expensive` per word. That gave -7 bytes, -1 instruction and -5 spills+reloads in `__truncdfsf2` (smaller frame, from no longer speculating a wide shift). Corpus `desc` against the baseline (with O2.2): -O2 -11 bytes, -2 instructions, -5 spills+reloads; -O0 and -Os unchanged; no regressions. **Dead end: `getIntImmCost`.** Pricing a wider constant per 16-bit word (with `getIntImmCostInst` following it) turns on ConstantHoisting, which today never fires because the default `getIntImmCostInst` is free. It was egregious: -O2 +2,181 bytes, +713 instructions, +338 spills+reloads; `__fixdfsi` 175 -> 521 bytes; `__addsf3` spills+reloads 82 -> 141. A hoisted i32 holds two of the six registers. Not kept. **CenREE.** New `ftrunc.c` (`__truncdfsf2`: exact, rounded, ties, overflow, subnormal, underflow, NaN): 1,372 -> 1,380 instructions, 28,177 -> 28,115 microcycles, both pass. `speed-loop`, `speed-switch` and `speed-early-exit` compile identically; `fadd`'s builtins did not change. `speed-div32` changed: with the libcall priced, the 8-trip loop is no longer fully unrolled. Image 2,876 -> 1,932 bytes (-33%), 5,251 -> 5,402 instructions, 116,667 -> 119,557 microcycles (+2.5%), both pass. Unrolling preferences are O2.4. |
| O2.4 | `[speed]` **Unrolling and peeling** (`getUnrollingPreferences`, `getPeelingPreferences`): partial and runtime unrolling at -O2 only, with small thresholds; nothing at -Os or -Oz. | CenREE T.2 loop program faster; -Os unchanged. **Done.** `CPU6TTIImpl::getUnrollingPreferences` turns on partial and runtime unrolling with `PartialThreshold` 64 and `MaxCount` 2 (the default turns both off without a scheduling model), with the OptSize thresholds at 0 so -Os and -Oz are untouched. A loop is left alone if it has a call, a floating-point operation (a soft-float libcall) or an operation `getArithmeticInstrCost` prices as expensive (wide multiply or divide, variable shift). `getPeelingPreferences` keeps the default. **Tuning** (CenREE `speed-loop`, bytes / microcycles): no unrolling 382 / 31,737; threshold 32 with runtime 664 / 25,302; threshold 64, runtime, at most x2 502 / 25,179 (chosen, -21%); threshold 64, runtime, any count 822 / 23,272. The first cut without the float and expensive-op rule unrolled the soft-float loop in the `mandelbrot` demo (+207 bytes, spills+reloads 43 -> 65), which is all libcalls; the rule removed that. **Metrics `speed`:** -O0 and -Os unchanged; -O2 +39 bytes, all in `vararg.c` `sum_n` (79 -> 118), flagged as an egregious size change and accepted on cycles. **CenREE:** new `vararg-sum.c` (`sum_n` over 12 arguments, 20 calls): 312 -> 351 bytes, 3,479 -> 2,499 instructions, 72,628 -> 53,048 microcycles (-27%). `speed-loop` 382 -> 502 bytes, 1,574 -> 1,191 instructions, 31,737 -> 25,179 microcycles. `speed-switch`, `speed-early-exit` and `speed-div32` are unchanged. Before figures use `-mllvm -unroll-allow-partial=false -mllvm -unroll-runtime=false`, which reproduces the O2.3 output exactly. Baseline refreshed for the `sum_n` growth. |
| O2.5 | `[speed]` **`addBypassSlowDiv(32, 16)`** at -O2, so an i32 divide or remainder whose operands fit in 16 bits uses the hardware DIV. First confirm with CenREE what DIV does with each operand width. | CenREE T.2 division program faster; -Os unchanged. |
| O2.6 | **`mayBeEmittedAsTailCall`**, so CodeGenPrepare duplicates returns into predecessors and more calls become `TAILJMP`. Must agree with `isEligibleForTailCall` (`CPU6ISelLowering.cpp:1315`). | Metrics `desc`; `tail.ll` gains a case. |
| O2.7 | `[speed]` **Jump tables:**<br>• `BR_JT` lowered to an indirect `JMP` through a table of absolute 16-bit entries;<br>• tune the minimum entry count per opt level, so that -Os picks a table only when it is smaller than the compare chain. | CenREE T.2 switch program faster; -Os strict. |
| O2.8 | **Compare and arithmetic hook sweep.** One hook at a time; keep a hook only if it wins:<br>• `preferZeroCompareBranch`;<br>• `isMaskAndCmp0FoldingBeneficial`;<br>• `convertSetCCLogicToBitwiseLogic`;<br>• `shouldFoldConstantShiftPairToMask`;<br>• `isDesirableToCommuteWithShift`;<br>• `decomposeMulByConstant`, which is `[speed]` because MUL is a long microcode instruction.<br>`shouldFormOverflowOp` is excluded: it repeats the 6.7 UADDO dead end. | Each hook kept or dead-ended in the notes. |

## Phase O3: machine-level features

| # | Task | Done when |
|---|---|---|
| O3.1 | `[desc]` **Allocation order and CSR cost.** Put the caller-saved C ahead of the callee-saved X, Y and Z (an `AltOrder` on `GPR`, or `getRegAllocationHints`), and set `getCSRFirstUseCost` so that saving a callee-saved register is weighed against a spill. | Metrics `desc`; fewer `STK`/`POP` in leaf functions. |
| O3.2 | `[desc]` **Shrink wrapping** (`enableShrinkWrapping` in `CPU6FrameLowering`). First confirm that a prologue or epilogue placed in a non-entry block is safe: `ADD S` writes flags, compares are terminators, and `STK`/`POP` runs come from `spillCalleeSavedRegisters`. | CenREE T.2 early-exit program faster; lit green. |
| O3.3 | `[lower]` **`foldMemoryOperandImpl`.** A reload, then INR/DCR/CLR/IVR/SRR, then a spill of the same slot becomes the memory form on `(S),d`. | Metrics strict; a CodeGen test with register pressure. |
| O3.4 | `[lower]` **Constant-amount wide shifts** (a cleanup follow-up). A shift of i32 or wider by a multiple of 16 is a word move; a small constant amount is an SLR/RLR chain through Link. Both replace the `EmitWideShift` loop for constant counts. | Metrics strict; CenREE `fadd`, `fmul`, `wide-shl`. |

## Phase O4: ISA forms not yet selected `[lower]`

O4.3 is `[speed]`.

| # | Task | Done when |
|---|---|---|
| O4.1 | **Shorter transfer forms in `CPU6ShrinkInstrs`,** when the register is A, B or X (AL or BL for bytes):<br>• `XFRimm` → `LDA/LDB/LDX #imm` (3 bytes);<br>• an i8 constant above 15 → `LDAB/LDBB #imm` (2 bytes);<br>• `XFRabs`/`STRmem` → `LDA/STA (abs)` (3 bytes);<br>• `XFRidx`/`STRidx` → `(r),d8` (3 bytes) or `(r)` (2 bytes).<br>First confirm with CenREE that the flag effects match the XFR they replace. | Metrics strict; `addr.ll` CHECK lines updated; CenREE `add`, `call`, `loop`. |
| O4.2 | **Memory read-modify-write.** Patterns for INR/DCR/CLR/IVR/SRR on `(abs)` and `(r),d`:<br>• `store(add(load p, k), p)` with \|k\| ≤ 16;<br>• `store 0..15`;<br>• `store(xor(load p, -1), p)`;<br>• a shift by one in memory.<br>Check the memory forms' flag writes against the patterns' implicit defs. | Metrics strict; new CodeGen test; CenREE program with global counters. |
| O4.3 | `[speed]` **FILR** for a memset of a constant byte with a run-time length; today that is a stored byte plus an overlapping `MVFR` (`CPU6SelectionDAGInfo.cpp`). | CenREE memset program faster; `memops.ll` updated. |
| O4.4 | **Indirect modes:**<br>• a load through a global pointer as `LDA ((g))`;<br>• a call through a global function pointer as `JSR ((g))`;<br>• indirect tail calls where the stack rules of `isEligibleForTailCall` allow them. | Metrics strict; CenREE program. |

## Phase O5: microcode-gated

Each task starts with a CenREE characterization program. If the hardware does not behave as the task needs, the task is a dead end.

| # | Task | Done when |
|---|---|---|
| O5.1 | **Word ALU with a memory source.** Opcodes 0x50-0x54, modes 1 (`dst = src op mem[abs]`) and 3 (`dst = mem[base+disp] op dst`), per webCenREE `rrfetchw`. Characterize the operand order and flags; define the encodings (with a `td-encoding-dump` update); then add patterns for an operation with a memory operand and for compare-with-memory through SUB. | Characterization recorded; metrics strict; MC and CodeGen tests. |
| O5.2 | **Signed compare on Fault.** If SUB's Fault flag is signed overflow, select BF/BNF-based signed compares instead of biasing both operands with `ORE r,r,-32768` (`CPU6ISelLowering.cpp:1494-1503`). | Characterization recorded; `br.ll` `slt` shorter; CenREE signed-compare program. |
| O5.3 | **String operations** through the `SelectionDAGTargetInfo` hooks (`EmitTargetCodeForStrlen`, `EmitTargetCodeForStrcmp`, `EmitTargetCodeForStrcpy`, `EmitTargetCodeForMemchr`), using the SCN, CPV and MVV block selectors (webCenREE `cen.ts:9112-9116`). | Characterization recorded; CenREE string program. |
| O5.4 | **Literal bignum forms.** ZAD with a literal for small i32/i64 constant stores (check zero-fill versus sign-fill), and M and D with a literal. | Characterization recorded; metrics strict. |

## Suggested order

1. T.1 and T.2.
2. O1.1 and O1.2: small and certain.
3. O2.1 to O2.3: the description core.
4. O4.1, O4.2 and O3.4: the largest size wins.
5. The rest of O2 to O4.
6. O5.

## Not in this plan

- **Excluded by the user:** a SchedMachineModel or per-instruction microcycle weights. MachineScheduler, EarlyIfConversion and MachineCombiner need a scheduling model, so they are out too.
- **Dead ends from the cleanup plan:**
  - other pre-RA schedulers (6.9);
  - custom UADDO/USUBO, and reading carries from ADD/SUB's Link (6.7);
  - memory operands on bignum and block nodes (6.5);
  - `isCopyInstrImpl`, which would only affect debug info (6.4);
  - MUL/DIV/MULAB as patterns (6.6);
  - a separate pseudo-expansion pass (6.2).
- **Not optimizations:** CTB and CFB have no IR equivalent. byval support and the out-of-range byte-frame fallback are features or correctness work; they stay in the cleanup plan's follow-ups.
