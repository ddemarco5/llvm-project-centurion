#!/usr/bin/env python3
"""CPU6 TableGen encoding dump: proves a .td refactor kept every instruction.

  snapshot OUT.json         dump every CPU6 Instruction record
  compare  BASE.json [--rename OLD=NEW ...]
                            exit 1 if any record appeared, vanished, or changed
                            its encoding bits, size, asm string, operand types,
                            Defs/Uses, or behavior flags

Operand variables are named by position (%0, %1, ... over outs then ins), so
renaming an operand from $arghnibble to $rs is not a change, but moving it to
a different bit or a different position is.
"""

import argparse
import json
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
EXE = ".exe" if os.name == "nt" else ""


def default_bin():
    """$CPU6_BUILD/Release/bin if set, else <checkout>/build/Release/bin."""
    return str(Path(os.environ.get("CPU6_BUILD") or ROOT / "build")
               / "Release" / "bin")


TD = ROOT / "llvm/lib/Target/CPU6/CPU6.td"

FLAGS = ["isPseudo", "isCodeGenOnly", "isAsmParserOnly", "mayLoad", "mayStore",
         "hasSideEffects", "isBranch", "isIndirectBranch", "isTerminator",
         "isReturn", "isCall", "isBarrier", "isCompare", "isMoveImm",
         "isAsCheapAsAMove", "isReMaterializable", "usesCustomInserter",
         "isCommutable", "isConvertibleToThreeAddress", "hasDelaySlot",
         "isNotDuplicable", "hasNoSchedulingInfo", "isCompressOnly"]


def defname(v):
    if isinstance(v, dict):
        return v.get("def") or v.get("printable")
    return v


def operands(rec):
    """[(name, type)] over outs then ins."""
    ops = []
    for field in ("OutOperandList", "InOperandList"):
        dag = rec.get(field) or {}
        for val, name in dag.get("args", []):
            ops.append((name, defname(val)))
    return ops


def bit(b, index):
    if b is None:
        return "?"
    if isinstance(b, int):
        return str(b)
    if isinstance(b, dict):
        if b.get("kind") == "varbit":
            v = b["var"]
            return f"{index.get(v, v)}[{b['index']}]"
        if b.get("kind") == "var":
            return index.get(b["var"], b["var"])
        return b.get("printable", "?")
    return str(b)


def normalize(rec):
    ops = operands(rec)
    index = {name: f"%{i}" for i, (name, _) in enumerate(ops) if name}
    inst = rec.get("Inst")
    bits = None
    if isinstance(inst, list):
        # TableGen lists bit 0 first; print MSB first like the .td does.
        bits = " ".join(bit(b, index) for b in reversed(inst))
    asm = rec.get("AsmString") or ""
    cons = rec.get("Constraints") or ""
    for name in sorted(index, key=len, reverse=True):
        asm = asm.replace("${" + name + "}", "${" + index[name] + "}")
        asm = asm.replace("$" + name, "$" + index[name])
        cons = cons.replace("$" + name, "$" + index[name])
    out = {
        "Inst": bits,
        "Size": rec.get("Size"),
        "AsmString": asm,
        "Operands": [t for _, t in ops],
        "Defs": sorted(defname(d) for d in rec.get("Defs") or []),
        "Uses": sorted(defname(u) for u in rec.get("Uses") or []),
        "Constraints": cons,
        "DecoderNamespace": rec.get("DecoderNamespace") or "",
    }
    for f in FLAGS:
        if f in rec:
            out[f] = rec[f]
    return out


def dump(bindir):
    tblgen = Path(bindir) / ("llvm-tblgen" + EXE)
    if not tblgen.exists():
        sys.exit(f"error: {tblgen} not found (see the cpu6-build skill)")
    r = subprocess.run([str(tblgen), "-I", str(ROOT / "llvm/include"),
                        "-I", str(TD.parent), str(TD), "--dump-json"],
                       capture_output=True, text=True, errors="replace")
    if r.returncode != 0:
        sys.exit("llvm-tblgen failed:\n" + r.stderr[-3000:])
    data = json.loads(r.stdout)
    names = data["!instanceof"]["Instruction"]
    recs = {}
    for n in names:
        rec = data[n]
        if rec.get("Namespace") != "CPU6":
            continue
        recs[n] = normalize(rec)
    return dict(sorted(recs.items()))


def cmd_snapshot(args):
    recs = dump(args.bin)
    Path(args.out).parent.mkdir(parents=True, exist_ok=True)
    Path(args.out).write_text(json.dumps(recs, indent=1) + "\n",
                              encoding="utf-8")
    print(f"{len(recs)} CPU6 instruction records -> {args.out}")


def cmd_compare(args):
    base = json.loads(Path(args.base).read_text(encoding="utf-8"))
    rename = dict(r.split("=", 1) for r in args.rename)
    base = {rename.get(k, k): v for k, v in base.items()}
    now = dump(args.bin)
    bad = 0
    for k in sorted(set(base) - set(now)):
        print(f"  removed: {k}")
        bad += 1
    for k in sorted(set(now) - set(base)):
        print(f"  added:   {k}")
        bad += 1
    for k in sorted(set(base) & set(now)):
        if base[k] != now[k]:
            bad += 1
            print(f"  changed: {k}")
            for f in sorted(set(base[k]) | set(now[k])):
                if base[k].get(f) != now[k].get(f):
                    print(f"      {f}: {base[k].get(f)!r}\n"
                          f"   -> {f}: {now[k].get(f)!r}")
    if bad:
        print(f"{bad} differences")
        sys.exit(1)
    print(f"all {len(now)} CPU6 instruction records identical")


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--bin", default=default_bin())
    sub = ap.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("snapshot")
    s.add_argument("out")
    c = sub.add_parser("compare")
    c.add_argument("base")
    c.add_argument("--rename", action="append", default=[],
                   help="OLD=NEW record rename the task allows")
    args = ap.parse_args()
    {"snapshot": cmd_snapshot, "compare": cmd_compare}[args.cmd](args)


if __name__ == "__main__":
    main()
