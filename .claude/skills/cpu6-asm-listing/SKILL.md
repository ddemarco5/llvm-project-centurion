---
name: cpu6-asm-listing
description: >-
  Produce a CPU6 assembly listing with source lines and Folded Spill / Folded
  Reload comments, and count them. Use when profiling generated code, measuring
  register spills or stack traffic, or asking for a clang listing of CPU6
  output.
---

# CPU6 assembly listing

Profile generated code from the assembly listing, not from `llvm-objdump` of a relocatable object. The object dump drops the spill comments and prints unresolved branches as `JMP (0)`.

## Generate it

Use the project clang. `-S` is what prints the comments. `-gline-tables-only` is what adds the `.loc` source lines without a `# DEBUG_VALUE` on every register. `-O2` is the level the existing listings were built at; change it only when the comparison is across levels.

```
build\Release\bin\clang.exe -target cpu6 -O2 -gline-tables-only -ffreestanding -S -o prog.s prog.c
```

Add `-I` when the source includes project headers. A successful listing has all of these:

- `.loc` comments naming `file:line:column`
- `prologue_end` on the first instruction of the body
- `# 2-byte Folded Spill` and `# 2-byte Folded Reload` on the allocator's stack traffic

Plain `-g` is a different listing. It records variables and can fail the machine verifier. Do not count spills from it.

## What to count

An instruction is a line that starts with a tab and whose body is not a `.` directive. `.loc`, labels, and debug sections are not instructions.

Per function, from the label to the next function label:

| Comment or opcode | Meaning |
|---|---|
| `# N-byte Folded Spill` | Register allocator stored a live value to the frame |
| `# N-byte Folded Reload` | Register allocator loaded that value back |
| `STK` / `POP` | Callee-saved save and restore. One instruction, not a folded spill |
| `DCR S,n`, `INR S,n`, `ADD S,S,n` | Frame allocation. Record the byte count; do not add it to the spill count |

Spill percentage is `(Folded Spill + Folded Reload) / instructions` in that function. Reloads run higher than spills when one slot is reloaded more than once. Report the two counts separately, and report the frame adjustment next to them.

For a hot loop, restrict the count to blocks whose comment contains `in Loop:`. That is the body that actually repeats. A function-wide percentage hides a loop that is mostly reloads.
