// CPU6 run harness for CenREE (https://eciv.net/meisaka/cen/cen.html).
//
// Paste this whole file into the page once (built-in browser,
// mcp__Claude_Browser__javascript_tool). It defines window.cpu6Run and
// window.cpu6RunZ; then paste a <name>.run.js written by
// llvm/utils/cpu6/cenree/image.py, which is one `await cpu6RunZ({...})`
// call. See the cpu6-cenree-browser skill.
//
// Page globals used (webCenREE src/cen.ts, v0.20):
//   cpu     microcode simulator: reset(), step(), at_boundry, memaddr,
//           set_pc(va), cc
//   bpl     backplane: readbyte(pa), writebyte(pa, v). Map 0 is identity
//           below 60 KiB, so a physical address is the logical address.
//   io_mux  MUX card: muxports[0] is CRT0 / MUX0 (F200 status, F201 data).
//   io_dsk2 DSK2 Hawk controller (F140): run(n), reset(), units[0].image
//
// cpu.step() runs one microinstruction, so the step count between two
// instruction boundaries is that instruction's cost in microcycles.

(() => {
  const R = (a) => bpl.readbyte(a);
  const W = (a, v) => bpl.writebyte(a, v & 0xff);
  const hex = (a, n) =>
    Array.from({ length: n }, (_, i) => R(a + i).toString(16).padStart(2, '0')).join('');

  // Hawk unit 0 for one run: `sectors` 400-byte sectors, where byte i of
  // sector s is (s * 37 + i + (i >> 8) * 64) & 255, so a program can check
  // what it read. The model finishes a command only when run() ticks it, and
  // it moves data even when the DMA channel is disabled or set to another
  // device. A program that relies on that is wrong, so it goes in `errors`.
  function mountDisk(sectors, errors) {
    const data = new Uint8Array(sectors * 400);
    for (let s = 0; s < sectors; s++)
      for (let i = 0; i < 400; i++) data[s * 400 + i] = s * 37 + i + (i >> 8) * 64;
    const unit = io_dsk2.units[0], old = unit.image;
    unit.image = { type: 'hawk', filename: 'cpu6Run', stride: 400,
                   backing_data: data.buffer, protect: false, data };
    io_dsk2.reset();
    io_dsk2.clear_errors();
    io_dsk2.sel_address = unit.sel_address = 0;
    io_dsk2.seek_done = false;
    const write = io_dsk2.writebyte;
    io_dsk2.writebyte = function (a, v) {
      if (a === 8 && [0, 1, 4, 5].includes(v & 7) && !this.dma_selected)
        errors.push(`disk command ${v & 7} without EAB and device 0 selected`);
      return write.call(this, a, v);
    };
    return () => {
      delete io_dsk2.writebyte;            // back to the class's own method
      io_dsk2.reset();
      unit.image = old;
    };
  }

  // opts:
  //   img      hex string; byte 0 is loaded at `base`
  //   base     load address (default 0x100)
  //   entry    PC to start at (default base)
  //   halts    addresses of the HLT instructions that count as a clean stop
  //   inputs   {addr: hexString} bytes written after the image
  //   results  {name: [addr, len]} memory read back after the run
  //   expect   {name: hexString} required contents of results (sets pass)
  //   steps    microstep cap (default 5,000,000)
  //   clear    zero RAM from base to 0xEFFF before loading (default true)
  //   log      keep [pc, cc, cycles] per instruction in window.__log (default true)
  //   console  bind a recorder to MUX0 and program it 0xC5 like WIPL
  //            (default true); captured text has bit 7 stripped
  //   disk     sectors on Hawk unit 0 (default none, and the disk is not run)
  //   traps    execute an HLT that is not in `halts` instead of stopping at it
  //            (default false); the program must have set up level 15
  window.cpu6Run = function cpu6Run(opts) {
    const base = opts.base ?? 0x100;
    const entry = opts.entry ?? base;
    const cap = opts.steps ?? 5000000;
    const keepLog = opts.log ?? true;
    const t0 = performance.now();

    cpu.reset();
    let n = 0;
    while (!cpu.at_boundry && n < 100000) { cpu.step(); n++; }
    if (!cpu.at_boundry) return JSON.stringify({ error: 'reset never reached a boundary' });

    // A reset does not clear RAM: zero it so bytes from an earlier run can't
    // be executed or read as results. Below `base` is the register file;
    // 0xF000 up is the device page.
    if (opts.clear ?? true) for (let a = base; a < 0xF000; a++) W(a, 0);
    const img = opts.img.replace(/\s+/g, '');
    for (let i = 0; i < img.length / 2; i++) W(base + i, parseInt(img.substr(i * 2, 2), 16));
    for (const [a, h] of Object.entries(opts.inputs ?? {}))
      for (let i = 0; i < h.length / 2; i++) W(Number(a) + i, parseInt(h.substr(i * 2, 2), 16));

    // MUX0 console. cpu.step() does not run the MUX baud timer; run_tx() does.
    const port = io_mux.muxports[0];
    const oldDev = port.get_dev();
    let out = '';
    const useConsole = opts.console ?? true;
    const stopsAt = (pc) => R(pc) === 0 && (!opts.traps || (opts.halts ?? []).includes(pc));
    if (useConsole) {
      port.reset();
      port.write_control(0xC5);   // WIPL's baud/framing byte; CRT0 is "already up"
      port.bind_dev({
        rts: true,
        set_cts() {}, check_send() {}, can_receive() { return true; },
        receive(c) { out += String.fromCharCode(c & 0x7f); },
      });
    }

    const diskErrors = [];
    const unmount = opts.disk ? mountDisk(opts.disk, diskErrors) : null;

    cpu.set_pc(entry);
    const log = [];
    let prevB = true, last = 0, s = 0, instrs = 0, halted = false;
    try {
      for (; s < cap; s++) {
        if (unmount) io_dsk2.run(1);       // once per microstep, as the page does
        cpu.step();
        if (useConsole && (s & 63) === 0) port.run_tx();
        const b = cpu.at_boundry;
        if (b && !prevB) {                   // rising edge: an instruction finished
          instrs++;
          if (keepLog) log.push([cpu.memaddr, cpu.cc, s + 1 - last]);
          last = s + 1;
          if (stopsAt(cpu.memaddr)) { halted = true; s++; break; }  // next opcode is HLT
        }
        prevB = b;
      }
      if (useConsole) for (let i = 0; i < 64; i++) port.run_tx();  // flush the last byte
    } finally {
      if (useConsole) port.bind_dev(oldDev);
      if (unmount) unmount();
    }

    const finalPc = cpu.memaddr;
    const halts = opts.halts ?? [];
    const cleanHalt = halted && (halts.length === 0 || halts.includes(finalPc));
    const mem = {};
    for (const [name, [a, len]] of Object.entries(opts.results ?? {})) mem[name] = hex(a, len);
    let pass = cleanHalt;
    const mismatches = [];
    for (const [name, want] of Object.entries(opts.expect ?? {})) {
      if ((mem[name] ?? '') !== want.toLowerCase()) { pass = false; mismatches.push(name); }
    }
    if (diskErrors.length) pass = false;
    window.__log = log;
    const res = {
      pass, halted, cleanHalt,
      finalPc: '0x' + finalPc.toString(16),
      instrs, microcycles: s, mem, mismatches,
      console: out,
      ms: Math.round(performance.now() - t0),
    };
    if (diskErrors.length) res.diskErrors = diskErrors;
    if (opts.name) res.name = opts.name;
    window.__last = res;
    return JSON.stringify(res);
  };

  // cpu6Run with the image packed: opts.imgZ is the image zlib-compressed and
  // base64-encoded, opts.imgLen its length in bytes. This is what image.py
  // writes. The text to paste is about a third the size of the hex, and a
  // copy that loses or changes characters fails zlib's checksum or the
  // length check instead of running a damaged image. Returns a promise of
  // cpu6Run's JSON string, so call it with await.
  window.cpu6RunZ = async function cpu6RunZ(opts) {
    const fail = (error) => JSON.stringify({ pass: false, error, name: opts.name });
    let img;
    try {
      const z = Uint8Array.from(atob(opts.imgZ.replace(/\s+/g, '')), (c) => c.charCodeAt(0));
      const s = new Blob([z]).stream().pipeThrough(new DecompressionStream('deflate'));
      img = new Uint8Array(await new Response(s).arrayBuffer());
    } catch (e) {
      return fail('imgZ does not inflate (bad copy?): ' + e);
    }
    if (img.length !== opts.imgLen)
      return fail(`imgZ inflates to ${img.length} bytes, expected ${opts.imgLen}`);
    const { imgZ, imgLen, ...rest } = opts;
    rest.img = Array.from(img, (b) => b.toString(16).padStart(2, '0')).join('');
    return cpu6Run(rest);
  };

  // Microcycles spent at PCs in [lo, hi) from the last run, e.g. one loop body.
  // Log entries are [next PC, cc, cycles of the instruction that just finished],
  // so this sums by the address *after* each instruction.
  window.cpu6CyclesIn = function (lo, hi) {
    let c = 0, k = 0;
    for (const [pc, , cyc] of window.__log ?? []) if (pc >= lo && pc < hi) { c += cyc; k++; }
    return JSON.stringify({ instrs: k, microcycles: c });
  };

  return 'cpu6Run loaded';
})();
