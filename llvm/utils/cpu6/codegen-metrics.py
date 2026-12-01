#!/usr/bin/env python3
"""CPU6 codegen quality gate.

Compiles a fixed corpus with the CPU6 backend in build/Release/bin and records,
per function: object bytes, instruction count, and register-allocator
Folded Spill / Folded Reload counts (the rules in the cpu6-asm-listing skill).

  snapshot OUT.json [--asm-dir DIR]   record metrics (and the .s files)
  compare  BASE.json                  fail (exit 1) if any function or unit
                                      got bigger / longer / spillier, or a
                                      unit that compiled now fails
  diff-asm DIR                        fail if any .s differs from DIR (NFC
                                      check; DIR comes from snapshot --asm-dir)

Corpus:
  * llvm/test/CodeGen/CPU6/*.ll at every llc opt level / outliner setting its
    RUN lines use, plus -O2 (MIR and -stop-after runs are skipped)
  * clang/test/CodeGen/CPU6/*.c at -O0, -O2, -Os
  * compiler-rt float and double soft-float builtins at -O2
  * cent_stdlibs demos at -O2, when C:/Users/Dominic/Desktop/cent_stdlibs
    (or $CPU6_STDLIBS) exists
"""

import argparse
import concurrent.futures as cf
import difflib
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
EXE = ".exe" if os.name == "nt" else ""


def default_bin():
    """$CPU6_BUILD/Release/bin if set, else <checkout>/build/Release/bin."""
    return str(Path(os.environ.get("CPU6_BUILD") or ROOT / "build")
               / "Release" / "bin")


FLOAT_BUILTINS = ["floatunsisf", "addsf3", "subsf3", "mulsf3", "comparesf2",
                  "fp_mode"]
DOUBLE_BUILTINS = ["adddf3", "subdf3", "muldf3", "divdf3", "comparedf2",
                   "extendsfdf2", "truncdfsf2", "floatsidf", "floatunsidf",
                   "fixdfsi", "fixunsdfsi"]


class Unit:
    """One compilation: a source file at one configuration."""

    def __init__(self, name, kind, src, args):
        self.name = name      # stable key, e.g. "CodeGen/call.ll@O2"
        self.kind = kind      # "llc" or "clang"
        self.src = src
        self.args = args

    def file_stem(self):
        return re.sub(r"[^A-Za-z0-9_.@-]", "_", self.name)


def tool(bindir, name):
    p = Path(bindir) / (name + EXE)
    if not p.exists():
        sys.exit(f"error: {p} not found (build it, see the cpu6-build skill)")
    return str(p)


def llc_configs(path):
    """Distinct llc configurations named by a test's RUN lines."""
    text = path.read_text(encoding="utf-8", errors="replace")
    runs, cur = [], ""
    for line in text.splitlines():
        m = re.search(r"RUN:\s?(.*)$", line)
        if not m:
            continue
        body = m.group(1)
        if body.rstrip().endswith("\\"):
            cur += body.rstrip()[:-1] + " "
            continue
        runs.append(cur + body)
        cur = ""
    configs = set()
    for run in runs:
        first = run.split("|")[0].strip()
        if first.startswith("not "):
            first = first[4:].strip()
        if not first.startswith("llc"):
            continue
        if re.search(r"-(stop|start)-(after|before)|-run-pass", first):
            continue
        opt = re.search(r"\s-O([0-3s])\b", first)
        level = "O" + (opt.group(1) if opt else "2")
        extra = tuple(sorted(re.findall(r"-enable-machine-outliner(?:=\S+)?",
                                        first)))
        configs.add((level,) + extra)
    configs.add(("O2",))
    return sorted(configs)


def corpus():
    units = []
    for p in sorted((ROOT / "llvm/test/CodeGen/CPU6").glob("*.ll")):
        for cfg in llc_configs(p):
            name = f"CodeGen/{p.name}@{'+'.join(c.lstrip('-') for c in cfg)}"
            args = ["-mtriple=cpu6", "-" + cfg[0]] + list(cfg[1:])
            units.append(Unit(name, "llc", p, args))
    for p in sorted((ROOT / "clang/test/CodeGen/CPU6").glob("*.c")):
        for lvl in ("O0", "O2", "Os"):
            units.append(Unit(f"clang/{p.name}@{lvl}", "clang", p,
                              ["-target", "cpu6", "-ffreestanding", "-" + lvl]))
    rt = ROOT / "compiler-rt/lib/builtins"
    for b in FLOAT_BUILTINS + DOUBLE_BUILTINS:
        units.append(Unit(f"builtins/{b}.c@O2", "clang", rt / f"{b}.c",
                          ["-target", "cpu6", "-ffreestanding", "-O2",
                           "-I", str(rt)]))
    std = Path(os.environ.get("CPU6_STDLIBS",
                              "C:/Users/Dominic/Desktop/cent_stdlibs"))
    if std.is_dir():
        for p in sorted(list(std.glob("*.c")) + list((std / "src").glob("*.c"))):
            units.append(Unit(f"stdlibs/{p.name}@O2", "clang", p,
                              ["-target", "cpu6", "-ffreestanding", "-O2",
                               "-I", str(std / "include")]))
    return units


def normalize_asm(text):
    """Drop lines that change with the commit, not the codegen (.ident)."""
    return "\n".join(l for l in text.splitlines()
                     if not l.lstrip().startswith(".ident")) + "\n"


def run(cmd):
    r = subprocess.run(cmd, capture_output=True, text=True, errors="replace")
    return r.returncode, r.stdout, r.stderr


def parse_asm(text):
    """Instruction and spill counts per function from a .s listing."""
    funcs = set(re.findall(r"^\s*\.type\s+([^,\s]+),\s*@function", text, re.M))
    out, cur = {}, None
    for line in text.splitlines():
        lab = re.match(r"^([^\s#:]+):", line)
        if lab:
            name = lab.group(1)
            if name in funcs:
                cur = out.setdefault(name, {"insts": 0, "spills": 0,
                                            "reloads": 0})
            elif name.startswith(".Lfunc_end"):
                cur = None
            continue
        if cur is None:
            continue
        if "Folded Spill" in line:
            cur["spills"] += 1
        if "Folded Reload" in line:
            cur["reloads"] += 1
        if not line[:1].isspace():
            continue
        body = line.strip()
        if not body or body[0] in ".#;" or body.endswith(":"):
            continue
        cur["insts"] += 1
    return out


def parse_nm(text):
    """Function byte sizes from `llvm-nm -S --defined-only` output."""
    syms = []
    for line in text.splitlines():
        parts = line.split()
        if len(parts) == 4 and parts[2] in "Tt":
            syms.append((int(parts[0], 16), int(parts[1], 16), parts[3]))
        elif len(parts) == 3 and parts[1] in "Tt":
            syms.append((int(parts[0], 16), None, parts[2]))
    syms.sort()
    sizes = {}
    for i, (addr, size, name) in enumerate(syms):
        if size is None:
            nxt = syms[i + 1][0] if i + 1 < len(syms) else None
            size = (nxt - addr) if nxt is not None else 0
        sizes[name] = size
    return sizes


def measure(unit, bindir, workdir, asm_dir):
    stem = Path(workdir) / unit.file_stem()
    s_file, o_file = str(stem) + ".s", str(stem) + ".o"
    if unit.kind == "llc":
        base = [tool(bindir, "llc")] + unit.args + [str(unit.src)]
        cmds = [base + ["-o", s_file], base + ["-filetype=obj", "-o", o_file]]
    else:
        base = [tool(bindir, "clang")] + unit.args + [str(unit.src)]
        cmds = [base + ["-S", "-o", s_file], base + ["-c", "-o", o_file]]
    for cmd in cmds:
        rc, _, err = run(cmd)
        if rc != 0:
            lines = err.strip().splitlines() or ["(no output)"]
            errs = [l for l in lines if "error" in l.lower()]
            msg = (errs or lines)[0][:300]
            return unit.name, {"status": "error", "msg": msg}, {}, None
    asm = normalize_asm(Path(s_file).read_text(encoding="utf-8",
                                               errors="replace"))
    rc, nm_out, _ = run([tool(bindir, "llvm-nm"), "-S", "--defined-only", o_file])
    sizes = parse_nm(nm_out)
    counts = parse_asm(asm)
    funcs = {}
    for name in sorted(set(counts) | set(sizes)):
        c = counts.get(name, {"insts": 0, "spills": 0, "reloads": 0})
        funcs[name] = {"bytes": sizes.get(name, 0), **c}
    if asm_dir:
        (Path(asm_dir) / (unit.file_stem() + ".s")).write_text(
            asm, encoding="utf-8")
    return unit.name, {"status": "ok"}, funcs, asm


def collect(bindir, asm_dir=None, jobs=None):
    units = corpus()
    result = {"units": {}, "functions": {}}
    asms = {}
    with tempfile.TemporaryDirectory(prefix="cpu6-metrics-") as tmp:
        with cf.ThreadPoolExecutor(max_workers=jobs or os.cpu_count()) as ex:
            futs = [ex.submit(measure, u, bindir, tmp, asm_dir) for u in units]
            for f in cf.as_completed(futs):
                name, status, funcs, asm = f.result()
                result["units"][name] = status
                if asm is not None:
                    asms[name] = asm
                if status["status"] == "ok":
                    status["bytes"] = sum(v["bytes"] for v in funcs.values())
                    status["insts"] = sum(v["insts"] for v in funcs.values())
                for fn, m in funcs.items():
                    result["functions"][f"{name}|{fn}"] = m
    result["units"] = dict(sorted(result["units"].items()))
    result["functions"] = dict(sorted(result["functions"].items()))
    return result, asms


def totals(res):
    t = {"bytes": 0, "insts": 0, "spills": 0, "reloads": 0}
    for m in res["functions"].values():
        for k in t:
            t[k] += m[k]
    return t


def cmd_snapshot(args):
    if args.asm_dir:
        Path(args.asm_dir).mkdir(parents=True, exist_ok=True)
    res, _ = collect(args.bin, args.asm_dir, args.jobs)
    errors = [n for n, u in res["units"].items() if u["status"] != "ok"]
    res["totals"] = totals(res)
    Path(args.out).parent.mkdir(parents=True, exist_ok=True)
    Path(args.out).write_text(json.dumps(res, indent=1) + "\n", encoding="utf-8")
    print(f"{len(res['units'])} units ({len(errors)} fail to compile), "
          f"{len(res['functions'])} functions, totals {res['totals']}")
    for n in errors:
        print(f"  compile error: {n}: {res['units'][n]['msg']}")
    print(f"wrote {args.out}")


def cmd_compare(args):
    base = json.loads(Path(args.base).read_text(encoding="utf-8"))
    res, _ = collect(args.bin, None, args.jobs)
    bad, good = [], []
    for name, u in res["units"].items():
        b = base["units"].get(name)
        if b is None:
            print(f"  new unit (not in baseline): {name}")
            continue
        if b["status"] == "ok" and u["status"] != "ok":
            bad.append(f"{name}: now fails to compile: {u['msg']}")
        elif b["status"] != "ok" and u["status"] == "ok":
            good.append(f"{name}: now compiles")
        elif u["status"] == "ok":
            for k in ("bytes", "insts"):
                ub, bb = u.get(k, 0), b.get(k, 0)
                if ub > bb:
                    bad.append(f"{name}: unit {k} {bb} -> {ub}")
                elif ub < bb:
                    good.append(f"{name}: unit {k} {bb} -> {ub}")
    for key, m in res["functions"].items():
        b = base["functions"].get(key)
        if b is None:
            continue
        for k in ("bytes", "insts"):
            if m[k] > b[k]:
                bad.append(f"{key}: {k} {b[k]} -> {m[k]}")
            elif m[k] < b[k]:
                good.append(f"{key}: {k} {b[k]} -> {m[k]}")
        sb, sm = b["spills"] + b["reloads"], m["spills"] + m["reloads"]
        if sm > sb:
            bad.append(f"{key}: spills+reloads {sb} -> {sm}")
        elif sm < sb:
            good.append(f"{key}: spills+reloads {sb} -> {sm}")
    for name in base["units"]:
        if name not in res["units"]:
            print(f"  unit missing from corpus: {name}")
    bt, nt = base.get("totals") or totals(base), totals(res)
    print(f"totals: baseline {bt}\n        now      {nt}")
    if good:
        print(f"{len(good)} improvements:")
        for g in good[: args.limit]:
            print("  + " + g)
        if len(good) > args.limit:
            print(f"  ... {len(good) - args.limit} more")
    if bad:
        print(f"{len(bad)} REGRESSIONS:")
        for b in bad:
            print("  - " + b)
        sys.exit(1)
    print("no regressions")


def cmd_diff_asm(args):
    ref = Path(args.dir)
    res, asms = collect(args.bin, None, args.jobs)
    diffs = 0
    for name, asm in sorted(asms.items()):
        f = ref / (Unit(name, "", None, []).file_stem() + ".s")
        if not f.exists():
            print(f"  no reference for {name}")
            diffs += 1
            continue
        old = f.read_text(encoding="utf-8", errors="replace").splitlines()
        new = asm.splitlines()
        if old != new:
            diffs += 1
            print(f"--- {name}")
            for line in list(difflib.unified_diff(old, new, lineterm="", n=1))[2:args.limit + 2]:
                print("    " + line)
    for name, u in res["units"].items():
        if u["status"] != "ok" and (ref / (Unit(name, "", None, []).file_stem() + ".s")).exists():
            print(f"  {name} no longer compiles: {u['msg']}")
            diffs += 1
    if diffs:
        print(f"{diffs} units differ")
        sys.exit(1)
    print(f"all {len(asms)} units byte-identical")


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--bin", default=default_bin(),
                    help="directory with llc, clang, llvm-nm")
    ap.add_argument("-j", "--jobs", type=int, default=None)
    ap.add_argument("--limit", type=int, default=40,
                    help="max improvement / diff lines to print")
    sub = ap.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("snapshot")
    s.add_argument("out")
    s.add_argument("--asm-dir")
    c = sub.add_parser("compare")
    c.add_argument("base")
    d = sub.add_parser("diff-asm")
    d.add_argument("dir")
    args = ap.parse_args()
    {"snapshot": cmd_snapshot, "compare": cmd_compare,
     "diff-asm": cmd_diff_asm}[args.cmd](args)


if __name__ == "__main__":
    main()
