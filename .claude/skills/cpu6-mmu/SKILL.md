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
  - bit `[7]` = special page. `0` for ordinary RAM and devices: every Map 0
    entry after reset has it clear (CenREE, 2026-12-05). `1` sends the access
    through a microcode subroutine (the `~pbit` / register-file check); what
    that path does is not characterized. It is not a "present" bit.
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

The map comes from the hardware PTA register. Each level's **C** holds that
level's own saved context (verified on CenREE, 2026-12-05, with nested MUX
interrupts 0 -> 6 -> 9):

- `CL[7:4]` = this level's flags (V, M, F, L) and `CL[3:0]` = its map (low 3
  bits used). Written when this level is interrupted or executes `HLT`.
- `CH[7:4]` (C bits 15-12) = the level that was running when this level was
  entered; `RI` returns there. `CH[3:0]` read 5 in every test (status bits).

Interrupt entry to level L: the outgoing level's flags and map go into its own
CL, its PC stays in its own P, L's CH gets the previous level, and then the
flags and **map are loaded from L's CL**. A level whose C holds stale data
starts under the wrong map: seeding level 6's C with FFFF ran its handler
under map 7. Set a level's C (`SAR L,C`) before it is first entered.

`RI` returns to the level in CH[7:4] and reloads that level's flags and map
from its CL. After `RI`, the level that returned read CL = 00 although its
Fault flag had been set; whether `RI` clears CL is open. Software that
inspects C is looking at this saved state, not a live alias of PTA.

## Map 0 boot initialization

CPU6 init microcode programs **Map 0** only:

| Logical pages | Logical range | PTE frames | Physical range |
|---------------|---------------|------------|----------------|
| 0..29 | 0..60 KiB | `0x00`..`0x1D` | RAM 0..60 KiB (identity) |
| 30..31 | 60..64 KiB | `0x7E`, `0x7F` | I/O 252..256 KiB |

Other maps are not initialized by that boot sequence unless later software or
diag code fills them.

### Bit 7 after reset

Settled on CenREE (hosted v0.23, 2026-12-05): after the reset microcode, the
32 Map 0 entries read `00`..`1D`, `7E`, `7F` with bit 7 **clear**, as
EtchedPixels/Centurion's init has them, and ordinary RAM and device accesses
work through them. Treating bit 7 as "valid" (Discord) is wrong for this
path. Map 1 read all zero in the same run; the other maps were not read.

## Faults / invalid pages

Invalid-page and MMIO distinctions are consumed by microcode (sequencer
conditions on `~pbit` / `~MMIO`, abort/fault side paths). Do not invent a
fixed software trap vector without confirming the microcode path for that
access.

## Programming interface (ISA)

Verified on CenREE (hosted v0.23, 2026-12-22). `page-aperture.c` and
`dma-hawk.c` in `llvm/utils/cpu6/cenree/programs/` are the runnable examples.

### Page map (`0x2E`)

Each instruction takes a selector byte, `n << 3 | map`, then the memory that
holds the one-byte entries. That memory is a logical address in the current
map; there is no MMU bypass. No form changes a flag.

| Instruction | Moves | Microcycles (literal selector) |
|---|---|---|
| `LSM` | memory -> the entry of page n | 67 |
| `SSM` | the entry of page n -> memory | 70 |
| `LDM` | memory -> the entries of pages 0..n | 70 for 1, 94 for 4, 246 for 23 |
| `STM` | the entries of pages 0..n -> memory | 73 for 1, 106 for 4, 315 for 23 |
| `FLM` | memory -> all 32 entries, starting at page n and wrapping | 315 |
| `MFM` | unknown: all five forms tried trapped to level 15 | |

`LSM 176,(entry)` points page 22 of map 0 at the frame in the byte `entry`.
In the register form `LSM A,B`, both registers hold **addresses**: A of the
selector byte, B of the entry byte. An odd register nibble traps.

### DMA (`0x2F`)

The second byte is a register nibble, then a selector. No form changes a flag.
Selectors A-F, and an odd nibble in a word form, trap to level 15.

| Selector | Instruction | Effect |
|---|---|---|
| 0, 1 | `SAD r`, `RAD r` | set, read the address; it ends one past the last byte |
| 2, 3 | `SCT r`, `RCT r` | set, read the count, which is NOT(bytes); it ends at FFFF |
| 4 | `SDV n` | select the device from a constant, low 2 bits |
| 5 | `RDV r` | **select** the device from a register, low 2 bits; it reads nothing |
| 6, 7 | `EAB`, `DAB` | enable, disable the channel; the nibble is ignored |
| 8 | `SMN r` | set the page map DMA uses, 0-7, from the low byte of r |
| 9 | `RMN r` | read that map number, low 2 bits only, into the low byte of r |

- The address is logical and goes through the **`SMN` map**, not the map the
  program runs under. It is map 0 after reset. Each page is translated
  separately, so a transfer can cross onto a frame that is not adjacent.
- Never start a transfer of 0 bytes: a count of FFFF does not stop. On the
  Hawk it ran for 12,800 bytes, until the disk raised an address error.
- DMA to logical 0000-00FF through frame 0 reaches the RAM there, not the
  register file.
- The completion interrupt enters **level 2**, and only from level 0 or 1. It
  needs `EAB`, the device selected, and the device's interrupt gate on.
- In inline asm, give `SMN`/`RMN` a named low byte (`"{AL}"`), and add a
  `"memory"` clobber: the compiler cannot see the transfer.
- Not tested: real hardware, the FFC and CMD controllers, and CenREE's fast
  engine. CenREE's Hawk also moves data with the channel disabled or another
  device selected, so a working transfer there does not prove the setup.

## Verification checklist

When changing MMU-related assumptions in the backend:

1. State the expected VA -> PTE index -> PA mapping in bits, not prose alone.
2. If Discord and an emulator disagree, run CenREE at <=10k and inspect
   microcode + page-map RAM.
3. Prefer observed PTE bytes and PTA/C values over "reasonable" modern MMU
   analogies.