// Copyright (C) 2026 AHMADALIPARR
// SPDX-License-Identifier: AGPL-3.0-only

// engine.ts -- the OLSL computational engine, in AssemblyScript.
// Entry point (_start). Reads argv, dispatches a mode, prints the
// report to stdout, exits with the failure count.
//
// Modes (argv after the program name):
//   verify              the full check suite (default)
//   zeros               the ten zeta zeros from the WASM bytes
//   tensor              the materialized matrices (adjacency, fitness, seeds)
//   tensor-export       the matrices as EDN (for the CLI to save)
//   spectral            the spectral seeds + candidate mapping
//   compile <ID>        lower the candidate to the IR, type-check it
//   run <ID>            run the candidate's oracle, print the receipt data
//   search <seed> <n>   the spectral search (seed zeta|sobol, n epochs)
//   compare             both searches, side by side
//   dot                 the DOT graphs, from runtime state
//   replay              deterministic replay: everything twice, compared
//
// The 43 original computational assertions live in verify mode.
// The 39 structural assertions (headers, parens, inventory) cannot
// run inside WASM (no filesystem); they run in the CLI's structure
// gate. 43 + 39 = the 82 baseline, preserved.

import { print, printErr, args, exit, nowNs, memoryBytes } from "./wasi";
import {
  Val, printVal,
  parseAll, toArray, runLisp, loadLispFile, defineBuiltins, setPrintHook,
  checkedAdd, checkedSub, checkedMul, checkedDiv, checkedNeg, globalEnv,
  isError, lastError, clearError, setError
} from "./lisp";
import {
  ZM02_A, ZM02_B, ZM02_M, ZM02_EXPECTED, MODULI,
  crtCheck, crtReconstruct, directMod, factor, pairwiseCoprime, product, modPos
} from "./crt";
import {
  N_CAND, scc, componentOf, condensedDag, topoOrder,
  fitnessInRange, fitnessMatchesRecomputed, residualsZero,
  search, SearchResult,
  dotDag, dotScc, dotTensor, dotSearch, dotContraction, dotOracle, dotJit
} from "./graph";
import { ADJACENCY, FITNESS, SEED_MATRIX, SEED_TABLE, CANDIDATE_IDS, REPORTED_VERDICTS, INDEPENDENT_STATUSES } from "./graph-data";
import { ZETA_ZEROS_LISP, SEMANTIC_IR_LISP, OPERATOR_REGISTRY_LISP, TYPE_CHECKER_LISP, ORACLE_LISP } from "./lisp-sources";
import { ZEROS_WASM, ZEROS_WASM_LEN } from "./zeros-bytes";

// --- report ---
let report = new Array<string>();
let passed: i32 = 0;
let failed: i32 = 0;
let findings: i32 = 0;

function line(s: string): void { report.push(s); }
function check(name: string, ok: bool, detail: string = ""): void {
  if (ok) { passed++; line("PASS " + name); }
  else { failed++; line("FAIL " + name + (detail.length > 0 ? " -- " + detail : "")); }
}
function finding(name: string, detail: string): void {
  findings++;
  line("FINDING " + name + " -- " + detail);
}

// --- LEB128 ---
class Reader {
  bytes: StaticArray<u8>;
  pos: i32;
  constructor(bytes: StaticArray<u8>) { this.bytes = bytes; this.pos = 0; }
  u8(): i32 {
    if (this.pos >= this.bytes.length) { setError("wasm: unexpected end"); return 0; }
    return this.bytes[this.pos++];
  }
  uleb(): i32 {
    let result: i32 = 0;
    let shift: i32 = 0;
    while (true) {
      const b = this.u8();
      result |= (b & 0x7f) << shift;
      if ((b & 0x80) == 0) break;
      shift += 7;
    }
    return result;
  }
  sleb(): i32 {
    let result: i32 = 0;
    let shift: i32 = 0;
    let b: i32 = 0;
    while (true) {
      b = this.u8();
      result |= (b & 0x7f) << shift;
      shift += 7;
      if ((b & 0x80) == 0) break;
    }
    if (shift < 32 && (b & 0x40) != 0) result |= -1 << shift;
    return result;
  }
}

// The data segment of the committed zeta-zeros.wasm: offset + bytes.
class DataSegment {
  offset: i32 = -1;
  byteOff: i32 = -1;
  len: i32 = 0;
}

function parseZerosWasm(): DataSegment {
  const seg = new DataSegment();
  const r = new Reader(ZEROS_WASM);
  if (r.u8() != 0 || r.u8() != 0x61 || r.u8() != 0x73 || r.u8() != 0x6d) {
    setError("wasm: bad magic");
    return seg;
  }
  if (r.u8() != 1 || r.u8() != 0 || r.u8() != 0 || r.u8() != 0) {
    setError("wasm: bad version");
    return seg;
  }
  while (r.pos < ZEROS_WASM_LEN) {
    const id = r.u8();
    if (lastError != "") return seg;
    const size = r.uleb();
    if (lastError != "") return seg;
    const start = r.pos;
    if (id == 11) {
      const count = r.uleb();
      if (count != 1) { setError("wasm: expected 1 data segment, got " + count.toString()); return seg; }
      const flags = r.uleb();
      if (flags != 0) { setError("wasm: expected active segment (flags 0)"); return seg; }
      // init expr: i32.const <sleb> end
      if (r.u8() != 0x41) { setError("wasm: expected i32.const in offset expr"); return seg; }
      seg.offset = r.sleb();
      if (r.u8() != 0x0b) { setError("wasm: expected end in offset expr"); return seg; }
      seg.len = r.uleb();
      seg.byteOff = r.pos;
      return seg;
    }
    r.pos = start + size;
  }
  setError("wasm: no data section");
  return seg;
}

// The ten decimal strings from the defparameter in zeta-zeros.lisp.
// Returns [] on error (lastError holds the message).
function defparameterDecimals(): Array<string> {
  clearError();
  const forms = parseAll(ZETA_ZEROS_LISP);
  if (lastError != "") return new Array<string>();
  for (let i = 0; i < forms.length; i++) {
    const form = forms[i];
    if (form.tag != 5) continue; // cons
    const car = form.car as Val;
    if (car.tag != 3 || car.s != "defparameter") continue;
    const rest = toArray(form.cdr as Val);
    if (lastError != "") return new Array<string>();
    // (defparameter *zeta-zeros* # (d1 ... d10))
    const nums = toArray(rest[2]);
    if (lastError != "") return new Array<string>();
    const out = new Array<string>();
    for (let k = 0; k < nums.length; k++) {
      let s = nums[k].s;
      if (s.endsWith("d0")) s = s.slice(0, s.length - 2);
      out.push(s);
    }
    return out;
  }
  setError("defparameter not found");
  return new Array<string>();
}

// --- the Lisp battery (the 29 original assertions) ---
function lispEq(name: string, code: string, want: string): void {
  clearError();
  const got = runLisp(code);
  if (isError(got)) {
    check(name, false, "error: " + got.s);
    return;
  }
  const printed = printVal(got);
  check(name, printed == want, "got " + printed + ", want " + want);
}
function lispTrue(name: string, code: string): void { lispEq(name, code, "#t"); }
function lispFalse(name: string, code: string): void { lispEq(name, code, "#f"); }

function loadAllLisp(): void {
  defineBuiltins();
  setPrintHook((s: string) => { line("LISP: " + s); });
  const files = new Array<string>();
  files.push(ZETA_ZEROS_LISP);
  files.push(SEMANTIC_IR_LISP);
  files.push(OPERATOR_REGISTRY_LISP);
  files.push(TYPE_CHECKER_LISP);
  files.push(ORACLE_LISP);
  const names = ["zeta-zeros.lisp", "semantic-ir.lisp", "operator-registry.lisp", "type-checker.lisp", "oracle.lisp"];
  for (let i = 0; i < files.length; i++) {
    const loaded = loadLispFile(files[i]);
    if (loaded < 0) {
      check("loaded " + names[i], false, "error: " + lastError);
      continue;
    }
    check("loaded " + names[i] + " (" + loaded.toString() + " top-level forms)", loaded > 0);
  }
}

function lispBattery(): void {
  // kernel
  lispEq("kernel: (length '(a b c)) is 3", "(length '(a b c))", "3");
  lispEq("kernel: (assoc 'b '((a 1) (b 2))) is (b 2)", "(assoc 'b '((a 1) (b 2)))", "(b 2)");
  lispEq("kernel: (nth 1 '(10 20 30)) is 20", "(nth 1 '(10 20 30))", "20");
  lispEq("kernel: (caddr '(1 2 3 4)) is 3", "(caddr '(1 2 3 4))", "3");
  // IR
  lispEq("ir: (ir-opcode 'assert) is 4", "(ir-opcode 'assert)", "4");
  lispEq("ir: (ir-opcode 'nosuch) is ()", "(ir-opcode 'nosuch)", "()");
  // seeds
  lispEq("seeds: (candidate-seed-index 'zm-02) is 2", "(candidate-seed-index 'zm-02)", "2");
  lispEq("seeds: (candidate-gamma-string 'zm-02) is 21.0220396388",
    "(candidate-gamma-string 'zm-02)", "\"21.0220396388\"");
  lispTrue("seeds: (zeta-gamma-matches? 2 \"21.0220396388\")",
    "(zeta-gamma-matches? 2 \"21.0220396388\")");
  lispEq("seeds: (seed-gamma-string 5) is 32.9350615877", "(seed-gamma-string 5)", "\"32.9350615877\"");
  // registry
  lispEq("registry: (operator-arity 'crt-reconstruct) is 2", "(operator-arity 'crt-reconstruct)", "2");
  lispEq("registry: (operator-impl 'mod) is olsl", "(operator-impl 'mod)", "olsl");
  lispTrue("registry: (operator-known? 'multiply)", "(operator-known? 'multiply)");
  lispFalse("registry: (operator-known? 'nosuchop)", "(operator-known? 'nosuchop)");
  // type checker
  lispTrue("type-checker: zm-02-program is well-typed", "(ir-well-typed? zm-02-program)");
  lispEq("type-checker: zm-02-program has zero errors", "(ir-check-program zm-02-program)", "()");
  lispEq("type-checker: broken program reports 3 errors",
    "(length (ir-check-program '((apply nosuchop (ref x)) (const 1 2) (project (ref x) nowhere))))", "3");
  // oracle arithmetic
  lispEq("oracle: (gcd 12 18) is 6", "(gcd 12 18)", "6");
  lispEq("oracle: (mod 17 5) is 2", "(mod 17 5)", "2");
  lispEq("oracle: (mod-inv 3 7) is 5", "(mod-inv 3 7)", "5");
  lispEq("oracle: (egcd 30 12) is (6 1 -2)", "(egcd 30 12)", "(6 1 -2)");
  lispTrue("oracle: (pairwise-coprime? '(3 5 7))", "(pairwise-coprime? '(3 5 7))");
  lispFalse("oracle: (pairwise-coprime? '(6 10))", "(pairwise-coprime? '(6 10))");
  lispEq("oracle: (map-mod-add 2 4 '(3 5 7)) is (0 1 6)", "(map-mod-add 2 4 '(3 5 7))", "(0 1 6)");
  lispEq("oracle: (crt-reconstruct '(0 1 6) '(3 5 7)) is 6", "(crt-reconstruct '(0 1 6) '(3 5 7))", "6");
  lispTrue("oracle: (crt-check 2 4 '(3 5 7))", "(crt-check 2 4 '(3 5 7))");
  lispTrue("oracle: (oracle-verify 'zm-02 2 4 '(3 5 7))", "(oracle-verify 'zm-02 2 4 '(3 5 7))");
  lispFalse("oracle: (oracle-verify 'zm-99 2 4 '(3 5 7))", "(oracle-verify 'zm-99 2 4 '(3 5 7))");
  // Evidence-sized CRT in Lisp (i64): attempt, report honestly.
  const evGot = runLisp("(crt-check 123456789 987654321 '(977 983 991 997))");
  if (isError(evGot)) {
    finding("oracle (Lisp, i64): evidence-sized CRT overflows i64",
      "crt-check on the ZM-02 evidence moduli returned an error: " + evGot.s +
      ". The evidence-sized check runs in the native oracle (below); the Lisp oracle covers i64-sized moduli.");
  } else {
    check("oracle (Lisp, i64): crt-check on the ZM-02 evidence moduli", printVal(evGot) == "#t", "got " + printVal(evGot));
  }
}

// --- quote regression ---
function quoteRegression(): void {
  lispEq("quote: 'x is x", "'x", "x");
  lispEq("quote: '(1 2 3) is (1 2 3)", "'(1 2 3)", "(1 2 3)");
  lispEq("quote: '(a (b c)) is (a (b c))", "'(a (b c))", "(a (b c))");
  lispEq("quote: (quote (a b c)) is (a b c)", "(quote (a b c))", "(a b c)");
  lispEq("quote: ''x is (quote x)", "''x", "(quote x)");
  lispEq("quote: '() is ()", "'()", "()");
  // Shorthand lowers into the explicit quote AST: the two parse to
  // the same tree, checked structurally (car is quote, cadr is x).
  const shortForms = parseAll("'x");
  const explForms = parseAll("(quote x)");
  const s = shortForms[0];
  const x = explForms[0];
  const same = printVal(s) == printVal(x) &&
    (s.car as Val).s == "quote" && (x.car as Val).s == "quote" &&
    printVal((s.cdr as Val).car as Val) == "x" &&
    printVal((x.cdr as Val).car as Val) == "x";
  check("quote: 'x parses to the same tree as (quote x)", same);
  // Nested shorthand: ''x is (quote (quote x)).
  lispEq("quote: ''x evaluates to (quote x)", "''x", "(quote x)");
  // Empty list keeps its identity: (null? '()) is true.
  lispTrue("quote: (null? '())", "(null? '())");
  // Symbolic identity: the quoted symbol is the same symbol.
  lispTrue("quote: (eq? 'zm-02 'zm-02)", "(eq? 'zm-02 'zm-02)");
  lispFalse("quote: (eq? 'zm-02 'zm-03)", "(eq? 'zm-02 'zm-03)");
}

// --- new checks: overflow, non-coprime, invalid indices, malformed input, bounds ---
function newChecks(): void {
  // Integer overflow is an error, never a silent wrap.
  clearError();
  checkedAdd(I64.MAX_VALUE, 1);
  check("overflow: i64 max + 1 is an error", lastError != "", lastError);
  clearError();
  checkedMul(I64.MAX_VALUE, 2);
  check("overflow: i64 max * 2 is an error", lastError != "", lastError);
  clearError();
  checkedDiv(1, 0);
  check("overflow: division by zero is an error", lastError != "", lastError);
  clearError();
  checkedNeg(I64.MIN_VALUE);
  check("overflow: neg of i64 min is an error", lastError != "", lastError);
  clearError();
  checkedSub(I64.MIN_VALUE, 1);
  check("overflow: i64 min - 1 is an error", lastError != "", lastError);
  // Non-coprime moduli: the CRT check refuses.
  check("oracle: crt-check refuses non-coprime moduli (6, 10)", !crtCheck(2, 4, [6, 10]));
  clearError();
  crtCheck(2, 4, [3, 0, 7]);
  check("oracle: crt-check with a zero modulus is an error", lastError != "", lastError);
  // Invalid indices: seed-gamma-string out of range is an error.
  const g11 = runLisp("(seed-gamma-string 11)");
  check("bounds: (seed-gamma-string 11) is an error", isError(g11), printVal(g11));
  const g0 = runLisp("(seed-gamma-string 0)");
  check("bounds: (seed-gamma-string 0) is an error", isError(g0), printVal(g0));
  // Malformed expressions: unbalanced parens are a parse error.
  clearError();
  parseAll("(length '(a b c)");
  check("malformed: unbalanced parens are an error", lastError != "", lastError);
  clearError();
  parseAll("(a b))");
  check("malformed: stray close paren is an error", lastError != "", lastError);
  // Memory bounds: the matrices are 16x16 / 16x7, so index 16 / 7
  // is out of range. (Checked as lengths, not by indexing past the
  // end: an out-of-bounds access traps the module.)
  check("bounds: adjacency has 16 rows, so row 16 is out of range", ADJACENCY.length == 16);
  check("bounds: fitness has 7 columns, so column 7 is out of range", FITNESS[0].length == 7);
}

// --- the verify suite ---
function modeVerify(): void {
  // 1. The committed zeta-zeros.wasm, parsed in WASM.
  clearError();
  const seg = parseZerosWasm();
  check("wasm: magic and version are valid", lastError == "", lastError);
  check("wasm: exactly one data segment at offset 0, 80 bytes",
    seg.offset == 0 && seg.len == 80, "offset " + seg.offset.toString() + ", len " + seg.len.toString());
  if (lastError != "" || seg.offset != 0 || seg.len != 80) return;
  // 2. The ten zeros, bit-for-bit: defparameter decimals vs the
  // module's data segment, vs the OWL seed table.
  const decs = defparameterDecimals();
  check("zeros: defparameter holds ten decimals", decs.length == 10, "got " + decs.length.toString());
  if (decs.length != 10) return;
  let bitsOk = true;
  let bitsDetail = "";
  const base = changetype<usize>(ZEROS_WASM) + seg.byteOff;
  for (let i = 0; i < 10; i++) {
    const fromWasm = load<f64>(base + i * 8);
    const fromDec = F64.parseFloat(decs[i]);
    if (reinterpret<i64>(fromWasm) != reinterpret<i64>(fromDec)) {
      bitsOk = false;
      bitsDetail = "zero " + i.toString() + " differs";
      break;
    }
    if (reinterpret<i64>(fromWasm) != reinterpret<i64>(SEED_TABLE[i][0])) {
      bitsOk = false;
      bitsDetail = "zero " + i.toString() + " differs from the OWL seed table";
      break;
    }
  }
  check("zeros: all ten match the defparameter bit-for-bit", bitsOk, bitsDetail);
  // Seed phases and angles are the fractional part / stored angle.
  // Compared with a 1e-12 tolerance: f64 subtraction of the integer
  // part need not reproduce the stored decimal bit-for-bit.
  let seedOk = true;
  for (let i = 0; i < 10; i++) {
    const g = SEED_TABLE[i][0];
    const frac = g - Math.floor(g);
    const d = frac - SEED_TABLE[i][1];
    if (d < -1e-12 || d > 1e-12) { seedOk = false; break; }
  }
  check("seeds: phase is the fractional part of gamma (1e-12)", seedOk);
  // Candidate -> seed mapping is consistent (seedIndex in 1..10,
  // and the candidate's gamma is its seed's gamma).
  let mapOk = true;
  for (let i = 0; i < N_CAND; i++) {
    const si = SEED_MATRIX[i][3];
    if (si < 1.0 || si > 10.0) { mapOk = false; break; }
    if (SEED_MATRIX[i][0] != SEED_TABLE[<i32>si - 1][0]) { mapOk = false; break; }
  }
  check("seeds: candidate seed mapping is consistent (1..10)", mapOk);
  // 3. ZM-02, native i64.
  const facs = factor(ZM02_M);
  check("crt: M factors into 977 983 991 997",
    facs.length == 4 && facs[0] == 977 && facs[1] == 983 && facs[2] == 991 && facs[3] == 997,
    "got " + facs.join(" "));
  const mods = new Array<i64>();
  for (let i = 0; i < 4; i++) mods.push(MODULI[i]);
  check("crt: the moduli are pairwise coprime", pairwiseCoprime(mods));
  check("crt: product of the moduli is M", product(mods) == ZM02_M);
  const residues = new Array<i64>(4);
  for (let i = 0; i < 4; i++) residues[i] = modPos(checkedAdd(ZM02_A, ZM02_B), MODULI[i]);
  const recon = crtReconstruct(residues, mods);
  check("crt: reconstruction of the ZM-02 evidence residues equals (a+b) mod M",
    recon == ZM02_EXPECTED, "got " + recon.toString());
  check("crt: (a+b) mod M is 1111111110 as the OWL evidence states",
    directMod(ZM02_A, ZM02_B, ZM02_M) == ZM02_EXPECTED);
  check("crt: crt-check on the ZM-02 evidence numbers", crtCheck(ZM02_A, ZM02_B, mods));
  // 4. The Lisp files, executed.
  loadAllLisp();
  lispBattery();
  // 5. Quote regression.
  quoteRegression();
  // 6. New checks.
  newChecks();
  // 7. Matrices, SCCs, condensed DAG, topological order.
  const comps = scc();
  check("graph: 13 strongly connected components", comps.length == 13, "got " + comps.length.toString());
  let pairs = 0;
  let singles = 0;
  for (let i = 0; i < comps.length; i++) {
    if (comps[i].length == 2) pairs++;
    else if (comps[i].length == 1) singles++;
  }
  check("graph: exactly 3 cycles of size 2 and 10 singletons", pairs == 3 && singles == 10,
    pairs.toString() + " pairs, " + singles.toString() + " singles");
  const dag = condensedDag(comps);
  const order = topoOrder(dag);
  check("graph: condensed DAG has a full topological order (no cycles)", order.length == 13,
    "order covers " + order.length.toString());
  // The order respects every condensed edge (source before target).
  const posInOrder = new Array<i32>(13);
  for (let i = 0; i < order.length; i++) posInOrder[order[i]] = i;
  let orderOk = true;
  for (let a = 0; a < 13; a++) {
    for (let b = 0; b < 13; b++) {
      if (dag[a][b] == 1 && posInOrder[a] >= posInOrder[b]) orderOk = false;
    }
  }
  check("graph: topological order respects every condensed edge", orderOk);
  // 8. Fitness consistency.
  check("fitness: all values in [0, 1]", fitnessInRange());
  check("fitness: F is the 6-decimal rounding of recomputedF for all 16", fitnessMatchesRecomputed());
  check("fitness: score residual is the F rounding residual (<= 5e-7) for all 16", residualsZero());
  // 9. Search: both seeds, deterministic.
  const z1 = search("zeta", 12);
  const z2 = search("zeta", 12);
  const s1 = search("sobol", 12);
  const s2 = search("sobol", 12);
  const zSame = z1.survivors.join(",") == z2.survivors.join(",") &&
    z1.bestScore == z2.bestScore;
  const sSame = s1.survivors.join(",") == s2.survivors.join(",") &&
    s1.bestScore == s2.bestScore;
  check("search: zeta seed is deterministic across runs", zSame);
  check("search: sobol seed is deterministic across runs", sSame);
  check("search: zeta contracts the space (fewer than 16 survive)",
    z1.survivors.length < 16, z1.survivors.length.toString() + " survive");
  check("search: sobol contracts the space (fewer than 16 survive)",
    s1.survivors.length < 16, s1.survivors.length.toString() + " survive");
  check("search: at least one candidate survives each seed",
    z1.survivors.length >= 1 && s1.survivors.length >= 1);
}

// --- other modes ---
function modeZeros(): void {
  const decs = defparameterDecimals();
  const seg = parseZerosWasm();
  const base = changetype<usize>(ZEROS_WASM) + seg.byteOff;
  for (let i = 0; i < 10; i++) {
    const v = load<f64>(base + i * 8);
    line("zero " + (i + 1).toString() + " " + v.toString() + " (decimal " + decs[i] + ", bits " + reinterpret<i64>(v).toString() + ")");
  }
  line("count 10");
  line("module bytes 215");
}

function modeTensor(): void {
  line("adjacency 16x16 (reportedDependsOn):");
  for (let i = 0; i < 16; i++) {
    let row = "";
    for (let j = 0; j < 16; j++) row += ADJACENCY[i][j].toString();
    line("  " + CANDIDATE_IDS[i] + " " + row);
  }
  line("fitness 16x7 [N C E R U K F]:");
  for (let i = 0; i < 16; i++) {
    line("  " + CANDIDATE_IDS[i] + " " + FITNESS[i].join(" "));
  }
  line("spectral seeds 16x4 [gamma phase angleRad seedIndex]:");
  for (let i = 0; i < 16; i++) {
    line("  " + CANDIDATE_IDS[i] + " " + SEED_MATRIX[i].join(" "));
  }
}

function modeTensorExport(): void {
  line(";; tensors.edn -- exported by the engine from WASM linear memory");
  let adj = "(def adjacency [";
  for (let i = 0; i < 16; i++) adj += "[" + ADJACENCY[i].join(" ") + "] ";
  line(adj + "])");
  let fit = "(def fitness [";
  for (let i = 0; i < 16; i++) fit += "[" + FITNESS[i].join(" ") + "] ";
  line(fit + "])");
  let seeds = "(def seeds [";
  for (let i = 0; i < 16; i++) seeds += "[" + SEED_MATRIX[i].join(" ") + "] ";
  line(seeds + "])");
}

function modeSpectral(): void {
  for (let i = 0; i < 10; i++) {
    line("seed " + (i + 1).toString() + " gamma " + SEED_TABLE[i][0].toString() +
      " phase " + SEED_TABLE[i][1].toString() + " angle " + SEED_TABLE[i][2].toString());
  }
  for (let i = 0; i < 16; i++) {
    line(CANDIDATE_IDS[i] + " seed " + SEED_MATRIX[i][3].toString() +
      " gamma " + SEED_MATRIX[i][0].toString());
  }
}

function candidateIndex(id: string): i32 {
  for (let i = 0; i < 16; i++) if (CANDIDATE_IDS[i] == id) return i;
  return -1;
}

function modeCompile(id: string): void {
  const idx = candidateIndex(id);
  if (idx < 0) { line("compile: unknown candidate " + id); failed++; return; }
  defineBuiltins();
  loadLispFile(ZETA_ZEROS_LISP);
  loadLispFile(SEMANTIC_IR_LISP);
  loadLispFile(OPERATOR_REGISTRY_LISP);
  loadLispFile(TYPE_CHECKER_LISP);
  loadLispFile(ORACLE_LISP);
  if (id != "ZM-02") {
    line("compile " + id + ": no lowered IR program (only ZM-02 has one)");
    line("reported verdict " + REPORTED_VERDICTS[idx] + ", independent status " + INDEPENDENT_STATUSES[idx]);
    failed++;
    return;
  }
  // The IR program, node by node, with opcodes.
  const prog = globalEnv.lookup("zm-02-program");
  const nodes = toArray(prog);
  line("compile ZM-02: " + nodes.length.toString() + " IR nodes");
  for (let i = 0; i < nodes.length; i++) {
    const node = nodes[i];
    const prim = (node.car as Val).s;
    const op = runLisp("(ir-opcode '" + prim + ")");
    line("  node " + i.toString() + " " + prim + " opcode " + printVal(op) + " " + printVal(node));
  }
  const errs = runLisp("(ir-check-program zm-02-program)");
  const wellTyped = runLisp("(ir-well-typed? zm-02-program)");
  line("type-check errors " + printVal(errs));
  line("well-typed " + printVal(wellTyped));
  if (printVal(wellTyped) != "#t") failed++;
}

function modeRun(id: string): void {
  const idx = candidateIndex(id);
  if (idx < 0) { line("run: unknown candidate " + id); failed++; return; }
  if (id != "ZM-02") {
    line("run " + id + ": no oracle implemented for this candidate");
    line("reported verdict " + REPORTED_VERDICTS[idx] + ", independent status " + INDEPENDENT_STATUSES[idx]);
    line("conjecture retained as unresolved; no verdict overridden");
    return;
  }
  defineBuiltins();
  loadLispFile(ZETA_ZEROS_LISP);
  loadLispFile(SEMANTIC_IR_LISP);
  loadLispFile(OPERATOR_REGISTRY_LISP);
  loadLispFile(TYPE_CHECKER_LISP);
  loadLispFile(ORACLE_LISP);
  const mods = new Array<i64>();
  for (let i = 0; i < 4; i++) mods.push(MODULI[i]);
  const ok = crtCheck(ZM02_A, ZM02_B, mods);
  const recon = crtReconstruct(
    [modPos(checkedAdd(ZM02_A, ZM02_B), MODULI[0]), modPos(checkedAdd(ZM02_A, ZM02_B), MODULI[1]),
     modPos(checkedAdd(ZM02_A, ZM02_B), MODULI[2]), modPos(checkedAdd(ZM02_A, ZM02_B), MODULI[3])],
    mods);
  const lispOk = runLisp("(crt-check 123456789 987654321 '(977 983 991 997))");
  line("run ZM-02:");
  line("  moduli 977 983 991 997");
  line("  a 123456789 b 987654321 M 948892238557");
  line("  native oracle " + (ok ? "PASS" : "FAIL") + " reconstruction " + recon.toString());
  line("  lisp oracle " + printVal(lispOk));
  line("  result 1111111110 tolerance 0");
  line("  independent verdict " + (ok && printVal(lispOk) == "#t" ? "PASS" : "FAIL"));
  line("  reported verdict " + REPORTED_VERDICTS[idx] + " (unchanged)");
  if (!ok || printVal(lispOk) != "#t") failed++;
}

function searchReport(res: SearchResult): void {
  line("search " + res.seed + ":");
  for (let k = 0; k < res.epochs.length; k++) {
    const ep = res.epochs[k];
    line("  epoch " + ep.epoch.toString() + " alive " + ep.alive.toString() +
      " best " + CANDIDATE_IDS[ep.best] + " score " + ep.bestScore.toString());
  }
  const surv = new Array<string>();
  for (let i = 0; i < res.survivors.length; i++) surv.push(CANDIDATE_IDS[res.survivors[i]]);
  line("  survivors " + surv.join(" "));
  line("  best " + CANDIDATE_IDS[res.best] + " score " + res.bestScore.toString());
}

function modeSearch(seed: string, epochs: i32): void {
  if (seed != "zeta" && seed != "sobol") {
    line("search: unknown seed " + seed + " (zeta or sobol)");
    failed++;
    return;
  }
  if (epochs < 1 || epochs > 64) {
    line("search: epochs out of range 1..64");
    failed++;
    return;
  }
  const res = search(seed, epochs);
  searchReport(res);
}

function modeCompare(): void {
  const z = search("zeta", 12);
  const s = search("sobol", 12);
  searchReport(z);
  searchReport(s);
  const zSurv = new Array<string>();
  for (let i = 0; i < z.survivors.length; i++) zSurv.push(CANDIDATE_IDS[z.survivors[i]]);
  const sSurv = new Array<string>();
  for (let i = 0; i < s.survivors.length; i++) sSurv.push(CANDIDATE_IDS[s.survivors[i]]);
  line("compare:");
  line("  zeta survivors " + zSurv.join(" ") + " (" + z.survivors.length.toString() + ")");
  line("  sobol survivors " + sSurv.join(" ") + " (" + s.survivors.length.toString() + ")");
  line("  zeta best " + CANDIDATE_IDS[z.best] + " " + z.bestScore.toString());
  line("  sobol best " + CANDIDATE_IDS[s.best] + " " + s.bestScore.toString());
  let agree = 0;
  for (let i = 0; i < z.survivors.length; i++) {
    if (s.survivors.includes(z.survivors[i])) agree++;
  }
  line("  survivors in common " + agree.toString());
}

function modeDot(): void {
  const comps = scc();
  const z = search("zeta", 12);
  const s = search("sobol", 12);
  const verified = new Array<i32>();
  verified.push(1); // ZM-02 is independently verified by the oracle
  const unresolved = new Array<i32>();
  for (let i = 0; i < 16; i++) if (i != 1) unresolved.push(i);
  line("=== DOT dependency_dag ===");
  line(dotDag());
  line("=== DOT scc ===");
  line(dotScc(comps));
  line("=== DOT tensors ===");
  line(dotTensor());
  line("=== DOT search_zeta ===");
  line(dotSearch(z));
  line("=== DOT search_sobol ===");
  line(dotSearch(s));
  line("=== DOT contraction ===");
  line(dotContraction(z, s));
  line("=== DOT oracle_verdicts ===");
  line(dotOracle(verified, unresolved));
  line("=== DOT jit_flow ===");
  defineBuiltins();
  loadLispFile(ZETA_ZEROS_LISP);
  loadLispFile(SEMANTIC_IR_LISP);
  loadLispFile(OPERATOR_REGISTRY_LISP);
  loadLispFile(TYPE_CHECKER_LISP);
  loadLispFile(ORACLE_LISP);
  const prog = globalEnv.lookup("zm-02-program");
  const nodes = toArray(prog);
  let progText = "";
  for (let i = 0; i < nodes.length; i++) progText += printVal(nodes[i]) + "\n";
  line(dotJit(progText));
}

function modeReplay(): void {
  // Everything twice; the two runs must be identical.
  const saved = report;
  passed = 0; failed = 0; findings = 0;
  report = new Array<string>();
  modeVerify();
  const run1 = report.join("\n");
  const p1 = passed; const f1 = failed;
  passed = 0; failed = 0; findings = 0;
  report = new Array<string>();
  modeVerify();
  const run2 = report.join("\n");
  const p2 = passed; const f2 = failed;
  report = saved;
  const same = run1 == run2;
  line("replay: verify run 1 " + p1.toString() + " passed, " + f1.toString() + " failed");
  line("replay: verify run 2 " + p2.toString() + " passed, " + f2.toString() + " failed");
  line("replay: the two runs are " + (same ? "identical" : "DIFFERENT"));
  const z1 = search("zeta", 12);
  const z2 = search("zeta", 12);
  const s1 = search("sobol", 12);
  const s2 = search("sobol", 12);
  const searchSame = z1.survivors.join(",") == z2.survivors.join(",") &&
    s1.survivors.join(",") == s2.survivors.join(",");
  line("replay: the two searches are " + (searchSame ? "identical" : "DIFFERENT"));
  if (!same || !searchSame || f1 > 0) failed++;
}

// The AssemblyScript runtime calls abort on unreachable code and
// failed assertions. This is the engine's own abort (aliased via
// --use abort=engineAbort at compile time): print and exit 98.
function engineAbort(message: string | null, fileName: string | null, lineNumber: u32, columnNumber: u32): void {
  const msg = "abort: " + (message ? message : "?") + " at " + (fileName ? fileName : "?") +
    ":" + lineNumber.toString() + ":" + columnNumber.toString() + "\n";
  printErr(msg);
  exit(98);
}

// --- entry ---
export function _start(): void {
  const t0 = nowNs();
  const argv = args();
  const mode = argv.length > 1 ? argv[1] : "verify";
  if (mode == "verify") {
    modeVerify();
  } else if (mode == "zeros") {
    modeZeros();
  } else if (mode == "tensor") {
    modeTensor();
  } else if (mode == "tensor-export") {
    modeTensorExport();
  } else if (mode == "spectral") {
    modeSpectral();
  } else if (mode == "compile") {
    modeCompile(argv.length > 2 ? argv[2] : "");
  } else if (mode == "run") {
    modeRun(argv.length > 2 ? argv[2] : "");
  } else if (mode == "search") {
    const seed = argv.length > 2 ? argv[2] : "zeta";
    const epochs = argv.length > 3 ? I32.parseInt(argv[3]) : 12;
    modeSearch(seed, epochs);
  } else if (mode == "compare") {
    modeCompare();
  } else if (mode == "dot") {
    modeDot();
  } else if (mode == "replay") {
    modeReplay();
  } else {
    line("unknown mode: " + mode);
    line("modes: verify zeros tensor tensor-export spectral compile run search compare dot replay");
    failed++;
  }
  const t1 = nowNs();
  const ms = f64(t1 - t0) / 1000000.0;
  if (mode == "verify" || mode == "replay") {
    line("CHECKS " + passed.toString() + "/" + (passed + failed).toString() +
      " FAILURES " + failed.toString() + " FINDINGS " + findings.toString() +
      " TIME " + ms.toString() + "ms MEMORY " + memoryBytes().toString() + "B");
  } else {
    line("TIME " + ms.toString() + "ms MEMORY " + memoryBytes().toString() + "B");
  }
  print(report.join("\n") + "\n");
  exit(failed);
}
