---
name: cpu6-cenree-validation
description: >-
  Validate disputed CPU6 instruction behavior with CenREE (webCenREE) and the
  Centurion emulator. Use when deciding opcode results, flag side effects,
  sequencing, or before changing CPU6Instr*.td / lowering / lit tests.
---

# Validating CPU6 Behavior

## Prefer CenREE for accuracy

[Meisaka/webCenREE](https://github.com/Meisaka/webCenREE) (CenREE = Centurion Reverse Engineering Environment) does **not** emulate the ISA directly. It simulates RTL effects of the Am2901 bit-slice ALUs and Am2909 sequencers that run CPU6 microcode. Low-level behaviors seen there are likely present on real hardware.

**Final verdict is microcode.** When CenREE's TypeScript helpers, high-level ISA emulator paths, and microcode disagree, trust the microcode path (and the page-map / register state it produces). Do not treat convenience reset/init code as authoritative.

Use CenREE when deciding disputed opcode results, flag side effects, sequencing oddities, or MMU/PTE behavior.

### CenREE simulation speed

CenREE switches RTL implementations by selected simulation speed:

- Prefer **"10k" or lower** for testing - more accurate simulation.
- Higher speeds use a secondary implementation with a known interrupt-handling bug (can halt the CPU or make terminal output very slow). Do not trust high-speed runs for correctness.

## Centurion emulator

[EtchedPixels/Centurion](https://github.com/EtchedPixels/Centurion) is useful for running diag ROMs, raw binaries, and broader system behavior. Prefer it for integration-style checks; prefer CenREE microcode when micro-architectural truth matters.

## Workflow

To run a linked binary in the hosted CenREE from an agent (browser tab,
`Runtime.evaluate`, load at 0x100, step the microcode, count cycles), follow
the `cpu6-cenree-browser` skill.

1. Reproduce the instruction sequence in CenREE at <=10k (or Centurion for coarser checks).
2. Capture observed registers/flags/memory (and page-map RAM when relevant).
3. If behavior is disputed, confirm against the microcode path, not only helper/emulator code.
4. Only then update `CPU6Instr*.td`, lowering, or lit tests to match.