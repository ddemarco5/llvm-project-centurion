---
name: cpu6-cenree-browser
description: >-
  Run CPU6 code on the CenREE microcode simulator in Claude's built-in
  browser: build an image with llvm/utils/cpu6/cenree/image.py, open the
  hosted CenREE page, load harness.js, run the generated cpu6Run call, and
  read back pass/fail, memory, console output, and microcycle counts. Use when
  validating or debugging CPU6 instruction semantics, flag effects, or the
  speed of generated code, and for the targeted emulator check a codegen
  change needs (cpu6-tests).
---

# Running CPU6 code in CenREE

CenREE simulates the Am2901/Am2909 hardware running the real CPU6 microcode.
See `cpu6-cenree-validation` for why the microcode path is the authority.

Use the hosted build, https://eciv.net/meisaka/cen/cen.html. It is static
JavaScript: the simulator runs entirely in the page, so after the one page
load nothing goes back to the server. The hosted page was v0.23
(`window.cen_ts_version`) on 2026-11-30. The local checkout
`C:\Users\Dominic\Desktop\centurion\webCenREE` is v0.20 and unbuilt (no Node), but its
`src/cen.ts` is still the readable reference for the page's objects; every
global the harness uses is the same in both.

## 1. Build the image

```powershell
py -3 llvm\utils\cpu6\cenree\image.py llvm\utils\cpu6\cenree\programs\add.c -o build\cenree\add
```

- Sources may be `.c` (clang), `.ll` (llc) or `.s` (llvm-mc); several can be
  given. `-O 0|1|2|s|z` sets the level (default 2); `--cflags "..."` adds
  clang/llc flags (e.g. `-mllvm -enable-machine-outliner=always`).
- `rt/crt0.s` is linked first, so the image starts at 0x100 with
  `XFR S,0xF000; JSR main; HLT`. `--no-crt0 --entry sym` for bare assembly.
- `--putchar` links `rt/putchar.c` (MUX0 console). `--builtins float|double`
  compiles and links the compiler-rt soft-float builtins.
- Output: `add.elf`, `add.bin`, `add.lst` (`llvm-objdump -d`, to match logged
  PCs to instructions), and `add.run.js`, one `await cpu6RunZ({...})` call
  holding the image (zlib-compressed, base64), entry, HLT addresses, and the
  memory to check.

### Writing a test program

Programs check themselves. Put inputs in `volatile` globals so the compiler
cannot fold the computation, compute, then store to

- `volatile unsigned cpu6_status`: `0x600D` means pass. The harness
  requires it whenever the symbol exists.
- `volatile ... cpu6_result`: optional; always read back for debugging.

Source comments add checks: `// CENREE-EXPECT: cpu6_result=002a` (hex bytes,
big-endian, so an `int` 42 is `002a`), `// CENREE-SHOW: sym`,
`// CENREE-STEPS: 20000000` for a long run (default cap 5,000,000
microsteps), and `// CENREE-DISK: 64` for a disk (below). `.bss` is zero in
the image (`lld/ELF/cpu6.ld` stores it), so zero-initialised globals need no
startup code.

`CENREE-DISK: n` puts n 400-byte sectors on Hawk unit 0 for the run. Byte i
of sector s is `(s * 37 + i + (i >> 8) * 64) & 255`, so a program can check
what it read. Without it the disk model does not run, and a program that
polls the Hawk's busy bit never ends. The model would move data even with
the DMA channel disabled or set to another device; the harness fails such a
run and lists it in `diskErrors`. `dma-hawk.c` and `page-aperture.c` show
DMA (0x2F) and the page map (0x2E) from inline asm.

`CENREE-TRAPS: 1` makes the run execute the `HLT`s outside `_start` (such as
`__builtin_debugtrap`) instead of stopping at the first one. The program must
first give level 15 a handler that ends in `RI`: `debugtrap.c` shows how.

Keep a targeted program small: exercise the one path a change touched (one
wide multiply, one shift loop, one memcmp), not a whole application. Runs
cost real time: the simulator steps each microinstruction in JavaScript.
Keep useful programs in `llvm/utils/cpu6/cenree/programs/`.

## 2. Open the page

Built-in browser tools (`mcp__Claude_Browser__*`):

1. `tabs_context`: reuse an existing `eciv.net/meisaka/cen` tab if there is one.
2. Otherwise `preview_start` with `url: "https://eciv.net/meisaka/cen/cen.html"`.
   The person approves the site the first time.
3. Do all of the work with `javascript_tool` (`action: "javascript_exec"`).
   Never click through the UI and never mix with the page's Run button:
   the harness drives `cpu.step()` directly.

## 3. Load the harness, then run

1. Read `llvm\utils\cpu6\cenree\harness.js` and pass its whole text to
   `javascript_tool`. It returns `"cpu6Run loaded"` and stays loaded until the
   page reloads (check with `typeof cpu6Run`).
2. Pass the contents of `build\cenree\<name>.run.js` to `javascript_tool`
   exactly as written. Copy the text whole; never retype or reformat the
   image. A copy that loses characters returns `pass: false` with an `error`
   (`imgZ does not inflate` or a length mismatch) instead of running a
   damaged image. The page cannot fetch files from localhost, so pasting is
   the only way in. The result is JSON:

```json
{"pass":true,"halted":true,"cleanHalt":true,"finalPc":"0x107",
 "instrs":12,"microcycles":262,"mem":{"cpu6_result":"002a","cpu6_status":"600d"},
 "mismatches":[],"console":"","ms":1,"name":"add"}
```

Several `run.js` calls can go in one `javascript_tool` call:
`JSON.stringify([await cpu6RunZ(...), await cpu6RunZ(...)])`.

Bring-up baseline (2026-11-30, hosted v0.23, the backend as of
`23.x-cpu6` at `a9438640`, `-O2`):

| Program | Image bytes | Instructions | Microcycles | Console |
|---|---|---|---|---|
| `add.c` | 49 | 12 | 262 | |
| `call.c` | 69 | 20 | 462 | |
| `loop.c` | 138 | 229 | 3973 | |
| `hello.c` (`--putchar`) | 110 | 59 | 1010 | `OK\r\n` |

- `pass` needs a clean halt (the PC stopped at one of the image's `HLT`s)
  and every expected memory value.
- `microcycles` is the whole run from the entry point to the `HLT`.
  This is the number a codegen change must not increase. Record it before
  and after the change, in the change summary.
- `console` is the MUX0 output with bit 7 stripped (`putchar` sends
  `'\n'` as CR LF).
- `window.__log` holds `[next PC, cc, cycles]` for every instruction of
  the last run. `cpu6CyclesIn(lo, hi)` sums the entries whose PC falls in
  `[lo, hi)`, e.g. one loop body from `<name>.lst`. Each entry describes the
  instruction that *just finished*, logged at the address after it.

## Simulator API (page globals)

| Global | Use |
|---|---|
| `cpu.reset()` | Reset. About 200 `step()` calls reach the first boundary. |
| `cpu.step()` | Runs one microinstruction. Count calls to get microcycles. |
| `cpu.at_boundry` | True between instructions (spelled this way in the source). |
| `cpu.memaddr` | At a boundary, the address of the next instruction. |
| `cpu.set_pc(a)` | Sets the PC. Only at a boundary (it throws otherwise). |
| `cpu.cc` | Condition code byte. M = 0x40; V = 0x80 is set when the result was zero. |
| `cpu.page_ram`, `cpu.map`, `cpu.level` | MMU page table, current map, and interrupt level. |
| `bpl.readbyte(a)` / `bpl.writebyte(a, v)` | Physical memory. Map 0 is identity below 60 KiB, so physical address = logical address. |
| `io_mux.muxports[0]` | MUX0/CRT0 (`F200` status, `F201` data): `write_control`, `run_tx`, `receive(c)`, `bind_dev`, `get_dev`. |

If the hosted build changes, rediscover the API and compare with `cen.ts`:

```js
(()=>{const f=o=>Object.getOwnPropertyNames(Object.getPrototypeOf(o)).join(',')+' || '+Object.keys(o).join(',');
return 'cpu: '+f(cpu)+'\n\nbpl: '+f(bpl);})()
```

`String(cpu.step)`, or `Object.getOwnPropertyDescriptor(Object.getPrototypeOf(cpu),'cc').get`,
prints what a member does.

## Gotchas

- A boundary lasts more than one microstep. The harness logs only the rising
  edge; hand-written loops must do the same or count instructions twice.
- A reset does not clear RAM. The harness zeroes 0x100–0xEFFF before each
  load (`clear: false` turns that off), so a run never executes or reads
  bytes left by the previous one.
- The stop test is "the next opcode is 0x00 (HLT)". That also fires when a
  program jumps into zeroed memory, so the harness also checks that the PC is
  one of the image's real `HLT` addresses (`cleanHalt`).
- `cpu.step()` does not run the MUX baud timer. The harness calls
  `run_tx()` every 64 microsteps. After `cpu.reset()` the port's baud is 0
  and a transmit never completes, so the harness writes `0xC5` (WIPL's
  baud/framing byte) to the port first, standing in for the boot ROM.
  Programs only poll F200 bit 1 and write F201, like `putchar.c`.
- Console input: `io_mux.muxports[0].receive(0x41)` queues one keystroke
  (plain ASCII, Enter is 13); a program reads it from F201 after bit 0 of F200.
- Seed registers with instructions in the program, not by poking `cpu`
  state. The program is then also a test you can rerun.
- When validating disputed semantics through the page UI instead, keep the
  speed selector at 10k or lower (`cpu6-cenree-validation`).
