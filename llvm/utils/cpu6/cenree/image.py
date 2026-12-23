#!/usr/bin/env python3
"""Build a CPU6 emulator image and a ready-to-paste CenREE run call.

  image.py SRC [SRC...] -o build/cenree/NAME [options]

Each SRC is .c (clang), .ll (llc) or .s (llvm-mc). By default rt/crt0.s is
linked first, so the image starts at 0x100 with `XFR S,0xF000; JSR main; HLT`.
The link is ld.lld -m elf32cpu6 -T lld/ELF/cpu6.ld --image-base=0x100.

Writes NAME.elf, NAME.bin, NAME.lst (llvm-objdump -d, to map logged PCs to
instructions), and NAME.run.js: one `await cpu6RunZ({...})` call to paste
into the CenREE page after harness.js (see the cpu6-cenree-browser skill).
The image travels zlib-compressed and base64-encoded, so a damaged copy fails
to inflate instead of running.

Self-checking programs report through globals the harness reads back:
  cpu6_status   16-bit word, 0x600D means pass (expected automatically)
  cpu6_result   optional buffer, shown in the result for debugging
Source comments add more:
  CENREE-EXPECT: <symbol>=<hex bytes>   required memory contents after HLT
  CENREE-SHOW: <symbol>                 read back without checking
  CENREE-STEPS: <n>                     microstep cap (default 5,000,000)
  CENREE-DISK: <n>                      n patterned sectors on Hawk unit 0
  CENREE-TRAPS: 1                       run through HLTs outside the entry
                                        function (level 15 must return)
"""

import argparse
import base64
import json
import os
import re
import subprocess
import sys
import zlib
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
EXE = ".exe" if os.name == "nt" else ""


def default_bin():
    """$CPU6_BUILD/Release/bin if set, else <checkout>/build/Release/bin."""
    return str(Path(os.environ.get("CPU6_BUILD") or ROOT / "build")
               / "Release" / "bin")


RT = ROOT / "compiler-rt/lib/builtins"
BUILTINS = {
    "float": ["floatunsisf", "addsf3", "subsf3", "mulsf3", "comparesf2",
              "fp_mode"],
    "double": ["floatunsisf", "addsf3", "subsf3", "mulsf3", "comparesf2",
               "fp_mode", "adddf3", "subdf3", "muldf3", "divdf3",
               "comparedf2", "extendsfdf2", "truncdfsf2", "floatsidf",
               "floatunsidf", "fixdfsi", "fixunsdfsi"],
}
PASS_WORD = "600d"


def sh(cmd):
    r = subprocess.run([str(c) for c in cmd], capture_output=True, text=True,
                       errors="replace")
    if r.returncode != 0:
        sys.exit(f"error: {' '.join(map(str, cmd))}\n{r.stderr}{r.stdout}")
    return r.stdout


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("srcs", nargs="+")
    ap.add_argument("-o", "--out", required=True,
                    help="output prefix, e.g. build/cenree/add")
    ap.add_argument("-O", "--opt", default="2", help="0, 1, 2, s, z (default 2)")
    ap.add_argument("--bin", default=default_bin())
    ap.add_argument("--no-crt0", action="store_true",
                    help="no startup code; entry is --entry (default _start)")
    ap.add_argument("--entry", default=None)
    ap.add_argument("--putchar", action="store_true",
                    help="link rt/putchar.c (MUX0 console output)")
    ap.add_argument("--builtins", choices=sorted(BUILTINS),
                    help="compile and link compiler-rt soft-float builtins")
    ap.add_argument("--cflags", default="", help="extra clang/llc flags")
    ap.add_argument("--expect", action="append", default=[],
                    help="SYMBOL=HEX required after HLT")
    ap.add_argument("--steps", type=int, default=None)
    args = ap.parse_args()

    b = Path(args.bin)
    clang, llc, mc = b / f"clang{EXE}", b / f"llc{EXE}", b / f"llvm-mc{EXE}"
    lld, nm, objdump = b / f"ld.lld{EXE}", b / f"llvm-nm{EXE}", b / f"llvm-objdump{EXE}"
    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    objdir = out.parent / (out.name + ".obj")
    objdir.mkdir(exist_ok=True)
    extra = args.cflags.split()

    srcs = [Path(s) for s in args.srcs]
    if not args.no_crt0:
        srcs.insert(0, HERE / "rt/crt0.s")
    if args.putchar:
        srcs.append(HERE / "rt/putchar.c")
    if args.builtins:
        srcs += [RT / f"{n}.c" for n in BUILTINS[args.builtins]]

    expects, shows, steps, disk, traps = {}, [], args.steps, None, False
    for e in args.expect:
        k, v = e.split("=", 1)
        expects[k] = v.lower()
    objs = []
    for i, src in enumerate(srcs):
        obj = objdir / f"{i:02d}-{src.stem}.o"
        if src.suffix == ".c":
            flags = ["-target", "cpu6", "-ffreestanding", f"-O{args.opt}", "-c"]
            if src.parent == RT:
                flags += ["-I", RT]
            sh([clang] + flags + extra + [src, "-o", obj])
        elif src.suffix == ".ll":
            sh([llc, "-mtriple=cpu6", f"-O{args.opt}", "-filetype=obj"] + extra
               + [src, "-o", obj])
        elif src.suffix == ".s":
            sh([mc, "-triple=cpu6", "-filetype=obj", src, "-o", obj])
        else:
            sys.exit(f"error: unknown source type {src}")
        objs.append(obj)
        if src.parent not in (HERE / "rt", RT):
            text = src.read_text(encoding="utf-8", errors="replace")
            for m in re.finditer(r"CENREE-EXPECT:\s*(\w+)\s*=\s*([0-9A-Fa-f]+)", text):
                expects[m.group(1)] = m.group(2).lower()
            shows += re.findall(r"CENREE-SHOW:\s*(\w+)", text)
            m = re.search(r"CENREE-STEPS:\s*(\d+)", text)
            if m and steps is None:
                steps = int(m.group(1))
            m = re.search(r"CENREE-DISK:\s*(\d+)", text)
            if m:
                disk = int(m.group(1))
            traps |= bool(re.search(r"CENREE-TRAPS:\s*1\b", text))

    entry_sym = args.entry or "_start"
    link = [lld, "-m", "elf32cpu6", "-T", ROOT / "lld/ELF/cpu6.ld",
            "--image-base=0x100", "-e", entry_sym]
    elf, binf = out.with_suffix(".elf"), out.with_suffix(".bin")
    sh(link + ["-o", elf] + objs)
    sh(link + ["--oformat=binary", "-o", binf] + objs)

    syms = {}
    for line in sh([nm, "-S", "--defined-only", elf]).splitlines():
        p = line.split()
        if len(p) == 4:
            syms[p[3]] = (int(p[0], 16), int(p[1], 16))
        elif len(p) == 3:
            syms[p[2]] = (int(p[0], 16), 0)
    if entry_sym not in syms:
        sys.exit(f"error: entry symbol {entry_sym} not found")

    lst = sh([objdump, "-d", elf])
    out.with_suffix(".lst").write_text(lst, encoding="utf-8")
    # Only HLTs inside the entry function count as a clean stop. Zero padding
    # elsewhere in .text also disassembles as HLT.
    halts, cur = [], None
    for line in lst.splitlines():
        f = re.match(r"^[0-9a-f]+ <([^>]+)>:", line)
        if f:
            cur = f.group(1)
            continue
        m = re.match(r"\s*([0-9a-f]+):\s+00\s+HLT\b", line)
        if m and cur == entry_sym:
            halts.append(int(m.group(1), 16))
    if not halts:
        sys.exit(f"error: no HLT in {entry_sym}; the run could not stop cleanly")

    results = {}
    if "cpu6_status" in syms:
        expects.setdefault("cpu6_status", PASS_WORD)
    for name in list(expects) + shows + ["cpu6_result"]:
        if name in syms and name not in results:
            addr, size = syms[name]
            if name in expects:
                size = max(size, len(expects[name]) // 2)
            results[name] = [addr, size or 2]
    for name in expects:
        if name not in syms:
            sys.exit(f"error: expected symbol {name} not in image")

    img = binf.read_bytes()
    call = {
        "name": out.name,
        "imgZ": base64.b64encode(zlib.compress(img, 9)).decode("ascii"),
        "imgLen": len(img),
        "base": 0x100,
        "entry": syms[entry_sym][0],
        "halts": halts,
        "results": results,
        "expect": expects,
    }
    if steps:
        call["steps"] = steps
    if disk:
        call["disk"] = disk
    if traps:
        call["traps"] = True
    js = "await cpu6RunZ(" + json.dumps(call) + ")\n"
    out.with_suffix(".run.js").write_text(js, encoding="utf-8")
    print(f"{binf}: {len(img)} bytes, entry 0x{call['entry']:x}, "
          f"HLT at {[hex(h) for h in halts]}, checks {sorted(expects)}")
    print(f"paste {out.with_suffix('.run.js')} into the CenREE page after harness.js")


if __name__ == "__main__":
    main()
