---
name: cpu6-mmu
description: >-
  CPU6 MMU address translation, page-table format, map levels, C-register
  caching on interrupts, and Map 0 boot init. Use when implementing or
  debugging paging, 0x2E page ops, physical addressing, privilege maps, or
  MMU-related codegen/runtime assumptions.
---

# CPU6 MMU

Working model from Centurion Discord reverse-engineering. Treat it as the
default truth for this project. When a detail is ambiguous or conflicts with
docs/emulators, verify in [Meisaka/webCenREE](https://github.com/Meisaka/webCenREE)
by inspecting **microcode behavior** (not only TypeScript helper/emulator
shortcuts). See also the `cpu6-cenree-validation` skill.

## Address translation

- Logical (CPU) addresses are 16-bit (64 KiB).
- Page size is 2 KiB:
  - bits `[10:0]` = offset within page
  - bits `[15:11]` = page number (0..31)
- Current **map** (page-table base / PTA) is a 3-bit hardware register (0..7).
  There are 8 maps x 32 pages = 256 PTE bytes of page-map RAM.
- PTE lookup index: `(map << 5) | page`.
- Each PTE is one byte:
  - bits `[6:0]` = high 7 bits of the physical address (physical page frame)
  - bit `[7]` = page valid/present (`1` = valid in the webCenREE hardware path)
- Physical address (18-bit, 256 KiB):
  - `PA = (pte[6:0] << 11) | offset`

Do not confuse **map/PTA (0..7)** with **interrupt level / IPL (0..15)**. They
are separate registers.

## Supervisor maps

Maps **0..3** are supervisor mode and may execute privileged instructions,
including the instructions that write page-table entries. Maps **4..7** are
non-supervisor.

If privilege trapping looks wrong in an emulator, confirm against microcode
before changing the LLVM target.

## C register cache on interrupt

The map comes from the hardware PTA register. On interrupt / IPL switch,
microcode caches state in the current level's **C** register roughly as:

- `CL[3:0]` holds the map (low 3 bits used) together with CCR flag bits in
  `CL[7:4]` (V/M/F/L packing as used by interrupt entry)
- `CH` high nibble holds the previous IPL so `RI` / `RIM` can return

On return from interrupt, PTA is restored from the saved C low bits. Software
that inspects C after an interrupt is looking at this cached snapshot, not a
live alias of PTA at all times.

## Map 0 boot initialization

CPU6 init microcode programs **Map 0** only:

| Logical pages | Logical range | PTE frames | Physical range |
|---------------|---------------|------------|----------------|
| 0..29 | 0..60 KiB | `0x00`..`0x1D` | RAM 0..60 KiB (identity) |
| 30..31 | 60..64 KiB | `0x7E`, `0x7F` | I/O 252..256 KiB |

Other maps are not initialized by that boot sequence unless later software or
diag code fills them.

### Ambiguity: valid bit on init

Discord and the webCenREE page-map path treat PTE bit 7 as valid/present.
EtchedPixels/Centurion's documented microcode-style Map 0 init writes frames
`0..29`, `0x7E`, `0x7F` **without** forcing bit 7, and its high-level mapper
historically ignored that bit. If validity or I/O decode matters, step the
**reset microcode** in CenREE and read the page-map RAM rather than trusting
either project's simplified reset helper.

## Faults / invalid pages

Invalid-page and MMIO distinctions are consumed by microcode (sequencer
conditions on `~pbit` / `~MMIO`, abort/fault side paths). Do not invent a
fixed software trap vector without confirming the microcode path for that
access.

## Programming interface (ISA)

Page-map transfers are the `0x2E` page group (`LDM`/`STM`/`LSM`/`SSM`/`FLM`/`MFM`
and related encodings in `CPU6InstrSystem.td`). Transfers use virtual addresses;
there is no MMU bypass for the data being moved. DMA is a separate `0x2F`
engine.

## Verification checklist

When changing MMU-related assumptions in the backend:

1. State the expected VA -> PTE index -> PA mapping in bits, not prose alone.
2. If Discord and an emulator disagree, run CenREE at <=10k and inspect
   microcode + page-map RAM.
3. Prefer observed PTE bytes and PTA/C values over "reasonable" modern MMU
   analogies.