---
name: cpu6-architecture
description: >-
  CPU6 / EE200 architecture reference guidance and known deltas. Use when
  implementing or changing opcodes, flags, addressing modes, or other ISA
  semantics in the CPU6 LLVM target.
---

# CPU6 Architecture Sources

CPU6 descends from the Eldorado Electrodata **EE200**. Much opcode/flag/addressing knowledge comes from EE200 docs plus Centurion-specific differences.

Use [EtchedPixels/Centurion](https://github.com/EtchedPixels/Centurion) for architecture notes and a practical instruction-set emulator. Known CPU6-vs-EE200 deltas called out there include DMA (`2F`), MMU (`2E`; its notes also list `47xx`/`35xx`/`7Exx`/`7Fxx`, but those are block operations, `SLR` on memory, `STK` and `POP`), syscall-like `0x0F`, IPL jump `0x76`, and V-flag quirks (e.g. `22 32`).

When implementing or changing the LLVM target:

- Check EE200 baseline behavior first, then apply documented CPU6 differences.
- Do not assume modern flag models (Z/N/C/V) without confirming CPU6/EE200 rules.
- Prefer existing diag/self-test expectations over speculative cleanup of "odd" semantics.
- If docs conflict, escalate to microcode-accurate simulation (see `cpu6-cenree-validation` / `cpu6-mmu` skills) before changing TableGen or lowering.
- 0x46 bignum arithmetic has known microcode bugs, worse toward 128-bit lengths. CPL widens, computes, then narrows. The LLVM backend does not: it selects the operation at the IR width. A wrong result with the right selector, lengths, and operands stays a hardware bug. The rule is in `CPU6InstrBignum.td`; the measurements are under Bignum microcode in `llvm/docs/CPU6Usage.rst`.
