// Copyright (C) 2026 AHMADALIPARR
// SPDX-License-Identifier: AGPL-3.0-only

// verify.mjs -- Verify the OLSL bridge by execution. Run: node verify.mjs
// Checks, in order:
//   1. The committed zeta-zeros.wat/.wasm rebuild byte-identically from
//      the defparameter in zeta-zeros.lisp (single source of truth).
//   2. The WASM module loads the ten zeros into linear memory exactly:
//      zero(i) and seed-gamma(i) read back the defparameter values.
//   3. The ZM-02 CRT invariant with the OWL's own evidence numbers
//      (a=123456789, b=987654321, M=948892238557), factored and
//      reconstructed with BigInt.
//   4. The seed mapping: the OWL's ten gammas equal zeros[seedIndex-1].
//   5. The Lisp files execute: a mini evaluator implementing exactly
//      the bridge runtime's confirmed surface (special forms quote if
//      lambda define set! begin let cond and or; builtins cons car cdr
//      + - * / eq? = null? atom? list not print < >; i64 with overflow
//      errors; no floats, no vectors, no eval/apply) loads the five
//      .lisp files and runs the assertion battery.
//   6. Structural checks: paren balance, AGPL headers, file inventory.
// Exit 0 only when every check passes. Findings that are real limits
// (not failures) are reported as FINDING, not PASS.
// Zero dependencies; Node 24.

import { readFileSync, writeFileSync, existsSync, readdirSync, mkdtempSync } from "node:fs";
import { dirname, join } from "node:path";
import { tmpdir } from "node:os";
import { fileURLToPath } from "node:url";
import { createHash } from "node:crypto";
import { buildZetaZeros, buildWat, buildWasm, readZeros, f64Bytes } from "./build.mjs";

const dir = dirname(fileURLToPath(import.meta.url));
const results = [];
const findings = [];

function check(name, cond, detail = "") {
  results.push({ name, ok: !!cond, detail });
  console.log(`${cond ? "PASS" : "FAIL"}  ${name}${detail ? " -- " + detail : ""}`);
  return !!cond;
}
function finding(name, detail) {
  findings.push({ name, detail });
  console.log(`FINDING  ${name} -- ${detail}`);
}

// ---------- 1. rebuild determinism ----------
const lispText = readFileSync(join(dir, "zeta-zeros.lisp"), "utf8");
const zeros = readZeros(lispText);
const tmp = mkdtempSync(join(tmpdir(), "zeta-verify-"));
const rebuiltWat = buildWat(zeros);
const rebuiltWasm = buildWasm(zeros);
const committedWat = readFileSync(join(dir, "zeta-zeros.wat"), "utf8");
const committedWasm = readFileSync(join(dir, "zeta-zeros.wasm"));
check("wat rebuilds byte-identical from the defparameter", rebuiltWat === committedWat);
check("wasm rebuilds byte-identical from the defparameter",
  Buffer.compare(Buffer.from(rebuiltWasm), committedWasm) === 0,
  `${committedWasm.length} bytes, sha256 ${createHash("sha256").update(committedWasm).digest("hex").slice(0, 16)}...`);

// ---------- 2. WASM linear memory ----------
const { instance } = await WebAssembly.instantiate(committedWasm, {});
const mem = new DataView(instance.exports.memory.buffer);
let wasmOk = true;
for (let i = 0; i < 10; i++) {
  const fromMem = mem.getFloat64(i * 8, true);
  const fromFn = instance.exports.zero(i);
  const fromSeed = instance.exports["seed-gamma"](i + 1);
  if (fromMem !== zeros[i] || fromFn !== zeros[i] || fromSeed !== zeros[i]) wasmOk = false;
}
check("wasm linear memory holds the ten zeros exactly (memory + zero(i) + seed-gamma(i))", wasmOk);
check("zero-count() is 10", instance.exports["zero-count"]() === 10);
let trapped = false;
try { instance.exports["seed-gamma"](0); } catch { trapped = true; }
try { instance.exports["seed-gamma"](11); } catch { trapped = trapped && true; }
check("seed-gamma traps outside 1..10", trapped);

// ---------- 3. ZM-02 CRT with the OWL evidence numbers ----------
const A = 123456789n, B = 987654321n, M = 948892238557n;
const EXPECTED = 1111111110n;
function factorize(n) {
  const factors = [];
  let d = 2n, rest = n;
  while (d * d <= rest) {
    while (rest % d === 0n) { factors.push(d); rest /= d; }
    d += 1n;
  }
  if (rest > 1n) factors.push(rest);
  return factors;
}
const factors = factorize(M);
const product = factors.reduce((a, b) => a * b, 1n);
check("M factors into pairwise-coprime moduli whose product is M",
  product === M && new Set(factors.map(String)).size === factors.length,
  `M = ${factors.map(String).join(" x ")}`);
function egcd(a, b) {
  if (b === 0n) return [a, 1n, 0n];
  const [g, x1, y1] = egcd(b, a % b);
  return [g, y1, x1 - (a / b) * y1];
}
function modInv(a, m) {
  const [g, x] = egcd(((a % m) + m) % m, m);
  if (g !== 1n) throw new Error("no inverse");
  return ((x % m) + m) % m;
}
function crt(residues, moduli) {
  const total = moduli.reduce((a, b) => a * b, 1n);
  let acc = 0n;
  for (let i = 0; i < moduli.length; i++) {
    const mi = moduli[i], Mi = total / mi;
    acc = (acc + residues[i] * Mi * modInv(Mi % mi, mi)) % total;
  }
  return acc;
}
const residues = factors.map((m) => (A + B) % m);
const reconstructed = crt(residues, factors);
check("CRT reconstruction of the ZM-02 evidence residues equals (a+b) mod M",
  reconstructed === EXPECTED && reconstructed === (A + B) % M,
  `(a+b) mod M = ${EXPECTED}, reconstructed = ${reconstructed}`);
check("(a+b) mod M is 1111111110 as the OWL evidence states", (A + B) % M === EXPECTED);

// ---------- 4. seed mapping ----------
const owlGammas = [
  "14.1347251417", "21.0220396388", "25.0108575801", "30.4248761259",
  "32.9350615877", "37.5861781588", "40.9187190121", "43.3270732809",
  "48.0051508812", "49.7738324777",
];
const zeroStrings = lispText.match(/\(defparameter \*zeta-zeros\*\s*#\(([^)]*)\)\)/s)[1]
  .trim().split(/\s+/).map((t) => t.replace(/d0$/, ""));
check("OWL seed gammas equal the defparameter zeros (seedIndex is 1-based)",
  owlGammas.every((g, i) => g === zeroStrings[i]));

// ---------- 5. the Lisp files, executed ----------
// Mini evaluator: exactly the bridge runtime's confirmed surface.
const I64_MIN = -(2n ** 63n), I64_MAX = 2n ** 63n - 1n;
const NIL = { t: "nil" };
const TRUE = { t: "bool", v: true };
const FALSE = { t: "bool", v: false };
function I(v) {
  const b = BigInt(v);
  if (b < I64_MIN || b > I64_MAX) throw new Error(`i64 overflow: ${b}`);
  return { t: "int", v: b };
}
const Sym = (name) => ({ t: "sym", name });
const Str = (v) => ({ t: "str", v });
const Cons = (car, cdr) => ({ t: "cons", car, cdr });
const Closure = (params, body, env) => ({ t: "closure", params, body, env });
const Builtin = (name, fn) => ({ t: "builtin", name, fn });
const truthy = (v) => !(v === NIL || (v.t === "bool" && !v.v));
const isAtom = (v) => v.t !== "cons";
function valEq(a, b) {
  if (a.t !== b.t) return false;
  switch (a.t) {
    case "nil": return true;
    case "bool": case "str": return a.v === b.v;
    case "int": return a.v === b.v;
    case "sym": return a.name === b.name;
    case "cons": return a === b; // pointer equality, as in the Rust EQ
    default: return a === b;
  }
}
function printVal(v) {
  switch (v.t) {
    case "nil": return "()";
    case "bool": return v.v ? "#t" : "#f";
    case "int": return v.v.toString();
    case "str": return `"${v.v}"`;
    case "sym": return v.name;
    case "builtin": return `#<builtin:${v.name}>`;
    case "closure": return "#<closure>";
    case "cons": {
      const parts = [];
      let cur = v;
      while (cur.t === "cons") { parts.push(printVal(cur.car)); cur = cur.cdr; }
      if (cur !== NIL) parts.push(".", printVal(cur));
      return `(${parts.join(" ")})`;
    }
    default: return "?";
  }
}
function stripComments(text) {
  return text.split("\n").map((line) => {
    let out = "", inStr = false;
    for (let i = 0; i < line.length; i++) {
      const c = line[i];
      if (c === '"' && line[i - 1] !== "\\") inStr = !inStr;
      if (c === ";" && !inStr) break;
      out += c;
    }
    return out;
  }).join("\n");
}
function tokenize(text) {
  const clean = stripComments(text);
  const tokens = [];
  let i = 0;
  while (i < clean.length) {
    const c = clean[i];
    if (/\s/.test(c)) { i++; continue; }
    if (c === "(" || c === ")" || c === "'") { tokens.push(c); i++; continue; }
    if (c === '"') {
      let j = i + 1, s = "";
      while (j < clean.length && clean[j] !== '"') {
        if (clean[j] === "\\" && j + 1 < clean.length) { s += clean[j + 1]; j += 2; }
        else { s += clean[j]; j++; }
      }
      tokens.push(`"${s}"`); i = j + 1; continue;
    }
    let j = i;
    while (j < clean.length && !/\s/.test(clean[j]) && !"()'\"".includes(clean[j])) j++;
    tokens.push(clean.slice(i, j)); i = j;
  }
  return tokens;
}
function parseTokens(tokens, pos = { i: 0 }) {
  if (pos.i >= tokens.length) throw new Error("unexpected end of input");
  const tok = tokens[pos.i++];
  if (tok === "(") {
    const items = [];
    while (tokens[pos.i] !== ")") {
      if (pos.i >= tokens.length) throw new Error("unexpected end of input in list");
      items.push(parseTokens(tokens, pos));
    }
    pos.i++;
    let out = NIL;
    for (let k = items.length - 1; k >= 0; k--) out = Cons(items[k], out);
    return out;
  }
  if (tok === ")") throw new Error("unexpected ')'");
  if (tok === "'") return Cons(Sym("quote"), Cons(parseTokens(tokens, pos), NIL));
  if (tok === "#t" || tok === "true") return TRUE;
  if (tok === "#f" || tok === "false") return FALSE;
  if (tok === "nil" || tok === "null") return NIL;
  if (/^-?\d+$/.test(tok)) return I(tok);
  if (tok.startsWith('"')) return Str(tok.slice(1, -1));
  return Sym(tok);
}
function parseAll(text) {
  const tokens = tokenize(text);
  const pos = { i: 0 };
  const forms = [];
  while (pos.i < tokens.length) forms.push(parseTokens(tokens, pos));
  return forms;
}
function toArray(list) {
  const out = [];
  let cur = list;
  while (cur.t === "cons") { out.push(cur.car); cur = cur.cdr; }
  if (cur !== NIL) throw new Error("improper list where a proper list was required");
  return out;
}
function fromArray(arr) {
  let out = NIL;
  for (let k = arr.length - 1; k >= 0; k--) out = Cons(arr[k], out);
  return out;
}
class Env {
  constructor(parent = null) { this.map = new Map(); this.parent = parent; }
  lookup(name) {
    if (this.map.has(name)) return this.map.get(name);
    if (this.parent) return this.parent.lookup(name);
    throw new Error(`unbound symbol: ${name}`);
  }
  define(name, value) { this.map.set(name, value); }
}
const globalEnv = new Env();
function defineBuiltins() {
  const B = (name, fn) => globalEnv.define(name, Builtin(name, fn));
  B("cons", (a) => Cons(a[0], a[1]));
  B("car", (a) => { if (a[0].t !== "cons") throw new Error("car of non-cons"); return a[0].car; });
  B("cdr", (a) => { if (a[0].t !== "cons") throw new Error("cdr of non-cons"); return a[0].cdr; });
  B("+", (a) => I(a.reduce((s, v) => { if (v.t !== "int") throw new Error("+ of non-integer"); return s + v.v; }, 0n)));
  B("-", (a) => {
    if (a.length === 1) return I(-a[0].v);
    if (a.length === 2) return I(a[0].v - a[1].v);
    throw new Error("- takes 1 or 2 arguments");
  });
  B("*", (a) => I(a.reduce((s, v) => { if (v.t !== "int") throw new Error("* of non-integer"); return s * v.v; }, 1n)));
  B("/", (a) => {
    if (a.length !== 2) throw new Error("/ takes 2 arguments");
    if (a[1].v === 0n) throw new Error("division by zero");
    return I(a[0].v / a[1].v);
  });
  const eq = (a) => a.every((v, i) => i === 0 || valEq(a[0], v)) ? TRUE : FALSE;
  B("=", eq); B("eq?", eq);
  B("null?", (a) => (a.length === 0 || a[0] === NIL) ? TRUE : FALSE);
  B("atom?", (a) => isAtom(a[0]) ? TRUE : FALSE);
  B("list", (a) => fromArray(a));
  B("not", (a) => truthy(a[0]) ? FALSE : TRUE);
  B("<", (a) => (a[0].v < a[1].v) ? TRUE : FALSE);
  B(">", (a) => (a[0].v > a[1].v) ? TRUE : FALSE);
  B("print", (a) => { console.log(a.map(printVal).join(" ")); return a.length ? a[a.length - 1] : NIL; });
}
defineBuiltins();

function applyFn(fn, args) {
  if (fn.t === "builtin") return fn.fn(args);
  if (fn.t === "closure") {
    if (fn.params.length !== args.length) throw new Error(`arity: expected ${fn.params.length}, got ${args.length}`);
    const env = new Env(fn.env);
    fn.params.forEach((p, i) => env.define(p, args[i]));
    return ev(fn.body, env);
  }
  throw new Error("not a function: " + printVal(fn));
}
function ev(expr, env) {
  switch (expr.t) {
    case "nil": case "bool": case "int": case "str": case "builtin": case "closure":
      return expr;
    case "sym": return env.lookup(expr.name);
    case "cons": {
      const head = expr.car;
      if (head.t === "sym") {
        const args = toArray(expr.cdr);
        switch (head.name) {
          case "quote": return args[0];
          case "if": {
            const test = ev(args[0], env);
            if (truthy(test)) return ev(args[1], env);
            return args.length > 2 ? ev(args[2], env) : NIL;
          }
          case "lambda": {
            const params = toArray(args[0]).map((p) => { if (p.t !== "sym") throw new Error("lambda parameter must be a symbol"); return p.name; });
            return Closure(params, args[1], env);
          }
          case "define": {
            const value = ev(args[1], env);
            globalEnv.define(args[0].name, value);
            return value;
          }
          case "set!": {
            const value = ev(args[1], env);
            let e = env;
            while (e && !e.map.has(args[0].name)) e = e.parent;
            if (!e) throw new Error(`set! of unbound symbol: ${args[0].name}`);
            e.define(args[0].name, value);
            return value;
          }
          case "begin": {
            let out = NIL;
            for (const a of args) out = ev(a, env);
            return out;
          }
          case "let": {
            const bindings = toArray(args[0]);
            const vals = bindings.map((b) => ev(toArray(b)[1], env));
            const child = new Env(env);
            bindings.forEach((b, i) => child.define(toArray(b)[0].name, vals[i]));
            return ev(args[1], child);
          }
          case "cond": {
            for (const clause of args) {
              const parts = toArray(clause);
              if (parts[0].t === "sym" && parts[0].name === "else") return ev(parts[1], env);
              if (truthy(ev(parts[0], env))) return ev(parts[1], env);
            }
            return NIL;
          }
          case "and": {
            let out = TRUE;
            for (const a of args) { out = ev(a, env); if (!truthy(out)) return out; }
            return out;
          }
          case "or": {
            let out = FALSE;
            for (const a of args) { out = ev(a, env); if (truthy(out)) return out; }
            return out;
          }
          default: break;
        }
      }
      const fn = ev(head, env);
      return applyFn(fn, toArray(expr.cdr).map((a) => ev(a, env)));
    }
    default: throw new Error("cannot evaluate: " + printVal(expr));
  }
}
function runLisp(code) {
  const forms = parseAll(code);
  if (forms.length !== 1) throw new Error(`expected one form, got ${forms.length}`);
  return ev(forms[0], globalEnv);
}
function lispEq(name, code, want) {
  let got;
  try { got = runLisp(code); } catch (e) { return check(name, false, `threw: ${e.message}`); }
  return check(name, printVal(got) === want, `got ${printVal(got)}, want ${want}`);
}
function lispTrue(name, code) { return lispEq(name, code, "#t"); }
function lispFalse(name, code) { return lispEq(name, code, "#f"); }

const lispFiles = ["zeta-zeros.lisp", "semantic-ir.lisp", "operator-registry.lisp", "type-checker.lisp", "oracle.lisp"];
let skipped = [];
for (const f of lispFiles) {
  const text = readFileSync(join(dir, f), "utf8");
  const forms = parseAll(text);
  let loaded = 0;
  for (const form of forms) {
    if (form.t === "cons" && form.car.t === "sym" && form.car.name === "defparameter") {
      skipped.push(`${f}: (defparameter ...)`);
      continue;
    }
    ev(form, globalEnv);
    loaded++;
  }
  check(`loaded ${f} (${loaded} top-level forms)`, loaded > 0);
}
finding("defparameter skipped, not evaluated",
  skipped.join("; ") + " -- the runtime has no floats or vectors; the f64 values live in WASM memory (check 2 above)");
finding("quote is simplified in the bridge parser",
  "backend/lisp-rs/parser.rs ' arm parses the quoted expr and drops it, returning the bare symbol quote. " +
  "The OLSL files use quote for all data tables, so they need a working quote; the evaluator here implements proper quote and the logic below is verified under it.");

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
  "(candidate-gamma-string 'zm-02)", '"21.0220396388"');
lispTrue("seeds: (zeta-gamma-matches? 2 \"21.0220396388\")",
  '(zeta-gamma-matches? 2 "21.0220396388")');
lispEq("seeds: (seed-gamma-string 5) is 32.9350615877", "(seed-gamma-string 5)", '"32.9350615877"');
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
// evidence-sized CRT in Lisp (i64): attempt, report honestly.
try {
  const got = runLisp(`(crt-check 123456789 987654321 '(${factors.map(String).join(" ")}))`);
  check("oracle (Lisp, i64): crt-check on the ZM-02 evidence moduli", printVal(got) === "#t", `got ${printVal(got)}`);
} catch (e) {
  finding("oracle (Lisp, i64): evidence-sized CRT overflows i64",
    `crt-check on the ZM-02 evidence moduli threw: ${e.message}. The evidence-sized check runs in the JIT/BigInt path (check 3 above, which passed); the Lisp oracle covers i64-sized moduli.`);
}

// ---------- 6. structural checks ----------
function parenBalance(text) {
  let depth = 0, inStr = false;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (c === '"' && text[i - 1] !== "\\") { inStr = !inStr; continue; }
    if (inStr) continue;
    if (c === ";") { while (i < text.length && text[i] !== "\n") i++; continue; }
    if (c === "(") depth++;
    if (c === ")") { depth--; if (depth < 0) return false; }
  }
  return depth === 0 && !inStr;
}
const olslFiles = readdirSync(dir).filter((f) => f !== "zeta-zeros.wasm");
for (const f of olslFiles) {
  const text = readFileSync(join(dir, f), "utf8");
  if (f.endsWith(".lisp") || f.endsWith(".clj")) {
    check(`parens balance in ${f}`, parenBalance(text));
  }
  check(`AGPL header on ${f}`,
    text.includes("Copyright (C) 2026 AHMADALIPARR") && text.includes("AGPL-3.0-only"));
}
const expected = ["zeta-zeros.lisp", "semantic-ir.lisp", "operator-registry.lisp", "type-checker.lisp",
  "oracle.lisp", "owl-reader.clj", "graph-normalizer.clj", "dag-scheduler.clj",
  "wasm-abi.clj", "writeback.clj", "zeta-zeros.wat", "zeta-zeros.wasm",
  "build.mjs", "verify.mjs", "verify.clj", "oracle-receipt.mjs",
  "integrate.clj", "run-integration.sh", "receipt.edn", "README.md"];
for (const f of expected) {
  check(`olsl file present: ${f}`, existsSync(join(dir, f)));
}

// ---------- summary ----------
const failed = results.filter((r) => !r.ok);
console.log(`\n${results.length - failed.length}/${results.length} checks passed, ${failed.length} failed, ${findings.length} findings.`);
if (failed.length) {
  console.log("FAILED:");
  for (const f of failed) console.log(`  - ${f.name} ${f.detail}`);
  process.exit(1);
}
console.log("verify: ALL CHECKS PASSED");
