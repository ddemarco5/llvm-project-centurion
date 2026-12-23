---
name: cpu6-build
description: >-
  How to configure the CPU6 LLVM/Clang/lld build tree, where the Release
  binaries live, and how to rebuild only the CPU6 libraries and relink llc,
  llvm-mc, llvm-objdump, clang and ld.lld. Use when building, rebuilding, or
  compiling the CPU6 backend or Clang CPU6 target, before running llc or
  clang after a backend edit, or when rebuilding compiler-rt builtins for the
  CPU6 target.
---

# CPU6 build

There is one Visual Studio 2022 tree, `build\`, at the root of the main
checkout `C:\Users\Dominic\Desktop\centurion\llvm-project-centurion` (`/build*` is
gitignored). It
builds LLVM with Clang and lld enabled as projects, so `clang.exe` and
`ld.lld.exe` sit next to `llc.exe` and link the same freshly built
`LLVMCPU6*.lib`. The `llvm/utils/cpu6` scripts use `$env:CPU6_BUILD` if set,
else `<checkout>\build`.

**Configure with `-DCMAKE_INTERMEDIATE_DIR_STRATEGY=SHORT`** (CMake 4.2+).
It is not strictly needed in the main checkout, but keep it: under a deeper
path (a git worktree is about 100 characters before `build\` starts), with
the default `<target>.dir` intermediate directories, clang's deepest object
(`...\clangScalableStaticAnalysisSourceTransformation.dir\Release\SARIFTransformationReportFormat.obj`)
is 261 characters, over MSVC's 260 limit. `cl.exe` then fails with
`C1083: Cannot open compiler generated file: ''` and `D8040`. `SHORT` names
intermediate directories `.o\<hash>\` and hashes object names, so the tree
can stay in the checkout.

Always pass `--config Release`. Run every command from the checkout root.

## Configure (once per checkout)

CPU6 is an *experimental* target: it must go in
`LLVM_EXPERIMENTAL_TARGETS_TO_BUILD`. `LLVM_TARGETS_TO_BUILD=CPU6` is a CMake
error, and an empty `LLVM_TARGETS_TO_BUILD` keeps every other target out.

```powershell
cmake -S llvm -B build -G "Visual Studio 17 2022" -A x64 -T host=x64 `
  -DCMAKE_INTERMEDIATE_DIR_STRATEGY=SHORT `
  "-DLLVM_ENABLE_PROJECTS=clang;lld" "-DLLVM_TARGETS_TO_BUILD=" `
  -DLLVM_EXPERIMENTAL_TARGETS_TO_BUILD=CPU6 -DLLVM_ENABLE_ASSERTIONS=ON `
  -DLLVM_INCLUDE_BENCHMARKS=OFF -DLLVM_INCLUDE_EXAMPLES=OFF -DLLVM_INCLUDE_DOCS=OFF `
  -DLLVM_ENABLE_DIA_SDK=OFF -DCLANG_ENABLE_STATIC_ANALYZER=OFF `
  -DPython3_EXECUTABLE=C:/Users/Dominic/AppData/Local/Python/pythoncore-3.14-64/python.exe
```

Give `Python3_EXECUTABLE` with **forward slashes** (`py -3 -c "import sys;print(sys.executable)"`
finds it). A backslash path is copied raw into `build\test\lit.site.cfg.py`
and lit dies with `SyntaxError: (unicode error) 'unicodeescape'`.

`LLVM_ENABLE_DIA_SDK=OFF` replaces the old `preload-dia.cmake` workaround.
Assertions are on: this is a development tree.

First full build of what the tests need (about 45 minutes on 20 threads; run it in the background):

```powershell
cmake --build build --config Release --parallel 8 --target llc llvm-mc llvm-objdump llvm-objcopy llvm-nm llvm-readobj llvm-readelf llvm-size llvm-tblgen FileCheck not count split-file yaml2obj llvm-config clang lld
```

## Binaries

| Binary | Path |
|---|---|
| `llc`, `llvm-mc`, `llvm-objdump`, `llvm-objcopy`, `llvm-nm`, `llvm-readelf`, `llvm-size`, `llvm-tblgen` | `build\Release\bin` |
| `clang`, `clang++` | `build\Release\bin` |
| `ld.lld` (also `lld.exe`) | `build\Release\bin` |
| `FileCheck`, `not`, `count`, `split-file` | `build\Release\bin` |
| lit | `python build\Release\bin\llvm-lit.py` |
| CPU6 libraries | `build\Release\lib\LLVMCPU6*.lib` |

## Incremental rebuild

Pass `-- /p:BuildProjectReferences=false` on every command below. Without it,
`LLVMCPU6CodeGen` still checks and builds `LLVMCodeGen` and the rest of LLVM,
and `clang` builds every Clang library.

CMake target names are the vcxproj names. `add_llvm_target(CPU6CodeGen)`
creates `LLVMCPU6CodeGen`. `CPU6CodeGen` is not a target.

A `.td` change regenerates the shared `.inc` files, then every CPU6 library
that includes them:

```powershell
cmake --build build --config Release --target CPU6CommonTableGen -- /p:BuildProjectReferences=false
cmake --build build --config Release --target LLVMCPU6Info --target LLVMCPU6Desc --target LLVMCPU6AsmParser --target LLVMCPU6Disassembler --target LLVMCPU6CodeGen -- /p:BuildProjectReferences=false
```

A `.cpp` change under `llvm/lib/Target/CPU6/` compiles only the library that
owns the file. Skip tablegen.

| Sources | Target |
|---|---|
| `llvm/lib/Target/CPU6/*.cpp`, `CPU6*.h` next to them | `LLVMCPU6CodeGen` |
| `MCTargetDesc/` | `LLVMCPU6Desc` |
| `AsmParser/` | `LLVMCPU6AsmParser` |
| `Disassembler/` | `LLVMCPU6Disassembler` |
| `TargetInfo/` | `LLVMCPU6Info` |
| `lld/ELF/` | `lldELF`, then relink `lld` |
| `clang/lib/Basic/Targets/CPU6.*` | `clangBasic`, then relink `clang` |
| `clang/lib/CodeGen/Targets/CPU6.cpp` | `clangCodeGen`, then relink `clang` |

Then relink every tool that links the library you rebuilt. `llc` links
CodeGen, AsmParser, Desc and Info. `llvm-mc` links AsmParser, Desc,
Disassembler and Info. `llvm-objdump` links Desc, Disassembler and Info.
`clang` links all of them. `ld.lld` links them too, but uses them only for
LTO. Its CPU6 relocation code is `lld/ELF/Arch/CPU6.cpp`, so relink `lld`
after an lld change (or when testing LTO).

```powershell
cmake --build build --config Release --target llc --target llvm-mc --target llvm-objdump --target clang -- /p:BuildProjectReferences=false
```

If a `CMakeLists.txt` changed (a new source file, a new `tablegen(...)` line),
reconfigure first: `cmake build`. The commands above skip `ZERO_CHECK` and will
not pick up a new file.

## Compiler-rt builtins

compiler-rt is not built in `build`, and `clang.exe` does not contain the
builtin bodies.

The backend has no FPU. It softens a float operation to a call (`__addsf3`,
`__floatunsisf`, and the rest of the default set in
`llvm/include/llvm/IR/RuntimeLibcalls.td`). The body of each call is C in
`compiler-rt/lib/builtins/`. Compile those files with the CPU6 clang, then
pass the objects to `ld.lld` with the rest of the program. The math is static
in the final image because the link includes it.

Rebuild the builtins after relinking `clang`. They are CPU6 code, so the
clang that contains the backend under test has to compile them.

`__addsf3` calls `__fe_getround` and `__fe_raise_inexact`, which the generic
`fp_mode.c` defines as round-to-nearest and a no-op raise. `comparesf2.c`
defines `__gtsf2` and the other compare names. A double is the same scheme
with the `df` names: `__adddf3` returns in A, B, Y, Z.

```powershell
build\Release\bin\clang.exe -target cpu6 -O2 -ffreestanding -I compiler-rt\lib\builtins -c compiler-rt\lib\builtins\addsf3.c -o addsf3.o
```

The float set is `floatunsisf.c`, `addsf3.c`, `subsf3.c`, `mulsf3.c`,
`comparesf2.c`, and `fp_mode.c`. The double set adds `adddf3.c`, `subdf3.c`,
`muldf3.c`, `divdf3.c`, `comparedf2.c`, `extendsfdf2.c`, `truncdfsf2.c`,
`floatsidf.c`, `floatunsidf.c`, `fixdfsi.c`, and `fixunsdfsi.c`, with the same
`fp_mode.c`. `llvm\utils\cpu6\cenree\image.py --builtins float|double`
compiles and links them for an emulator image (see `cpu6-cenree-browser`).

## Linking

```powershell
build\Release\bin\ld.lld.exe -m elf32cpu6 -T lld\ELF\cpu6.ld --image-base=0x100 -e main -o prog.elf crt0.o prog.o
build\Release\bin\ld.lld.exe -m elf32cpu6 -T lld\ELF\cpu6.ld --image-base=0x100 -e main --oformat=binary -o prog.bin crt0.o prog.o
```

The raw image's first byte is address 0x100. `llvm-cpu6-ld` no longer exists;
`ld.lld` replaced it. `llvm/docs/CPU6Usage.rst` has the details.
