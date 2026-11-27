// Copyright (C) 2026 AHMADALIPARR
// SPDX-License-Identifier: AGPL-3.0-only

// lisp.ts -- the Lisp reader + evaluator, in AssemblyScript.
// Exactly the bridge runtime's confirmed surface (backend/lisp-rs):
// special forms quote if lambda define set! begin let cond and or;
// builtins cons car cdr + - * / eq? = null? atom? list not print < >.
// Values: nil, bool, i64, string, symbol, cons, closure.
// No floats, no vectors, no eval/apply, no dotted pairs -- the same
// limits as the Rust runtime.
//
// Errors: AssemblyScript has no exceptions, so errors are values.
// A failed operation returns an error Val (tag T_ERROR, message in
// .s), and every caller propagates it. Checked i64 arithmetic sets
// lastError and returns 0; the caller converts it to an error Val.
// Overflow and division by zero are errors, never silent wraps.
// The reader lowers 'x into (quote x), the same tree as the
// explicit form, with nested expressions, empty lists and symbolic
// identity preserved. This is the fixed quotation the bridge parser
// now implements (backend/lisp-rs/parser.rs).

// --- value tags ---
export const T_NIL: i32 = 0;
export const T_BOOL: i32 = 1;
export const T_INT: i32 = 2;
export const T_SYM: i32 = 3;
export const T_STR: i32 = 4;
export const T_CONS: i32 = 5;
export const T_CLOSURE: i32 = 6;
export const T_BUILTIN: i32 = 7;
export const T_ERROR: i32 = 8;

// --- builtin ids (match the Rust opcodes in word.rs) ---
export const B_CONS: i32 = 0;
export const B_CAR: i32 = 1;
export const B_CDR: i32 = 2;
export const B_ADD: i32 = 3;
export const B_SUB: i32 = 4;
export const B_MUL: i32 = 5;
export const B_DIV: i32 = 6;
export const B_EQ: i32 = 7;
export const B_NULL_P: i32 = 8;
export const B_ATOM_P: i32 = 9;
export const B_LIST: i32 = 10;
export const B_NOT: i32 = 11;
export const B_PRINT: i32 = 12;
export const B_LT: i32 = 13;
export const B_GT: i32 = 14;

export class Val {
  tag: i32;
  b: bool = false;
  n: i64 = 0;
  s: string = "";
  car: Val | null = null;
  cdr: Val | null = null;
  params: Array<string> = new Array<string>();
  body: Val | null = null;
  env: Env | null = null;
  builtin: i32 = -1;
  constructor(tag: i32) { this.tag = tag; }
}

export const NIL: Val = new Val(T_NIL);

export function mkBool(b: bool): Val { const v = new Val(T_BOOL); v.b = b; return v; }
export const TRUE: Val = mkBool(true);
export const FALSE: Val = mkBool(false);
export function mkInt(n: i64): Val { const v = new Val(T_INT); v.n = n; return v; }
export function mkSym(name: string): Val { const v = new Val(T_SYM); v.s = name; return v; }
export function mkStr(s: string): Val { const v = new Val(T_STR); v.s = s; return v; }
export function mkCons(car: Val, cdr: Val): Val {
  const v = new Val(T_CONS); v.car = car; v.cdr = cdr; return v;
}
export function mkBuiltin(id: i32): Val { const v = new Val(T_BUILTIN); v.builtin = id; return v; }
export function mkError(msg: string): Val { const v = new Val(T_ERROR); v.s = msg; return v; }
export function isError(v: Val): bool { return v.tag == T_ERROR; }

// The last arithmetic/lookup error message ("" = none).
export let lastError: string = "";
export function clearError(): void { lastError = ""; }
export function setError(msg: string): void { lastError = msg; }
function setErr(msg: string): void { lastError = msg; }

export function truthy(v: Val): bool {
  return !(v === NIL || (v.tag == T_BOOL && !v.b));
}
export function isAtom(v: Val): bool { return v.tag != T_CONS; }

// Value equality: by value for atoms, by identity for cons cells --
// the same as the Rust EQ (cons cells compare by pointer).
export function valEq(a: Val, b: Val): bool {
  if (a.tag != b.tag) return false;
  switch (a.tag) {
    case T_NIL: return true;
    case T_BOOL: return a.b == b.b;
    case T_INT: return a.n == b.n;
    case T_SYM: case T_STR: return a.s == b.s;
    case T_CONS: return a === b;
    default: return a === b;
  }
}

export function printVal(v: Val): string {
  switch (v.tag) {
    case T_NIL: return "()";
    case T_BOOL: return v.b ? "#t" : "#f";
    case T_INT: return v.n.toString();
    case T_STR: return "\"" + v.s + "\"";
    case T_SYM: return v.s;
    case T_BUILTIN: return "#<builtin:" + v.builtin.toString() + ">";
    case T_CLOSURE: return "#<closure>";
    case T_ERROR: return "#<error: " + v.s + ">";
    case T_CONS: {
      let parts = new Array<string>();
      let cur: Val = v;
      let steps = 0;
      while (cur.tag == T_CONS) {
        parts.push(printVal(cur.car as Val));
        cur = cur.cdr as Val;
        if (++steps > 10000) return "#<list too long or circular>";
      }
      if (cur !== NIL) { parts.push("."); parts.push(printVal(cur)); }
      return "(" + parts.join(" ") + ")";
    }
    default: return "?";
  }
}

// --- checked i64 arithmetic (overflow and /0 set lastError) ---
export function checkedAdd(a: i64, b: i64): i64 {
  if (b > 0 && a > I64.MAX_VALUE - b) { setErr("i64 overflow: add"); return 0; }
  if (b < 0 && a < I64.MIN_VALUE - b) { setErr("i64 overflow: add"); return 0; }
  return a + b;
}
export function checkedSub(a: i64, b: i64): i64 {
  if (b < 0 && a > I64.MAX_VALUE + b) { setErr("i64 overflow: sub"); return 0; }
  if (b > 0 && a < I64.MIN_VALUE + b) { setErr("i64 overflow: sub"); return 0; }
  return a - b;
}
export function checkedMul(a: i64, b: i64): i64 {
  if (a == 0 || b == 0) return 0;
  if (a == -1 && b == I64.MIN_VALUE) { setErr("i64 overflow: mul"); return 0; }
  if (b == -1 && a == I64.MIN_VALUE) { setErr("i64 overflow: mul"); return 0; }
  const q = I64.MAX_VALUE / a;
  if (a > 0) {
    if (b > q || b < I64.MIN_VALUE / a) { setErr("i64 overflow: mul"); return 0; }
  } else {
    if (b < q || b > I64.MIN_VALUE / a) { setErr("i64 overflow: mul"); return 0; }
  }
  return a * b;
}
export function checkedDiv(a: i64, b: i64): i64 {
  if (b == 0) { setErr("division by zero"); return 0; }
  if (a == I64.MIN_VALUE && b == -1) { setErr("i64 overflow: div"); return 0; }
  return a / b;
}
export function checkedNeg(a: i64): i64 {
  if (a == I64.MIN_VALUE) { setErr("i64 overflow: neg"); return 0; }
  return -a;
}

// --- reader ---
function stripComments(text: string): string {
  const lines = text.split("\n");
  const out = new Array<string>();
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    let s = "";
    let inStr = false;
    for (let j = 0; j < line.length; j++) {
      const c = line.charAt(j);
      if (c == "\"" && (j == 0 || line.charAt(j - 1) != "\\")) inStr = !inStr;
      if (c == ";" && !inStr) break;
      s += c;
    }
    out.push(s);
  }
  return out.join("\n");
}

function isSpace(c: string): bool {
  return c == " " || c == "\t" || c == "\n" || c == "\r";
}
function isDelim(c: string): bool {
  return isSpace(c) || c == "(" || c == ")" || c == "'" || c == "\"";
}

export function tokenize(text: string): Array<string> {
  const clean = stripComments(text);
  const tokens = new Array<string>();
  let i = 0;
  while (i < clean.length) {
    const c = clean.charAt(i);
    if (isSpace(c)) { i++; continue; }
    if (c == "(" || c == ")" || c == "'") { tokens.push(c); i++; continue; }
    if (c == "\"") {
      let j = i + 1;
      let s = "";
      while (j < clean.length && clean.charAt(j) != "\"") {
        if (clean.charAt(j) == "\\" && j + 1 < clean.length) { s += clean.charAt(j + 1); j += 2; }
        else { s += clean.charAt(j); j++; }
      }
      tokens.push("\"" + s + "\"");
      i = j + 1;
      continue;
    }
    let j = i;
    while (j < clean.length && !isDelim(clean.charAt(j))) j++;
    tokens.push(clean.slice(i, j));
    i = j;
  }
  return tokens;
}

function isIntToken(tok: string): bool {
  if (tok.length == 0) return false;
  let i = 0;
  if (tok.charAt(0) == "-") { if (tok.length == 1) return false; i = 1; }
  for (; i < tok.length; i++) {
    const c = tok.charCodeAt(i);
    if (c < 48 || c > 57) return false;
  }
  return true;
}

class Parser {
  tokens: Array<string>;
  pos: i32 = 0;
  constructor(tokens: Array<string>) { this.tokens = tokens; }
  parseExpr(): Val {
    if (this.pos >= this.tokens.length) { setErr("unexpected end of input"); return NIL; }
    const tok = this.tokens[this.pos++];
    if (tok == "(") {
      const items = new Array<Val>();
      while (this.pos < this.tokens.length && this.tokens[this.pos] != ")") {
        const item = this.parseExpr();
        if (lastError != "") return NIL;
        items.push(item);
      }
      if (this.pos >= this.tokens.length) { setErr("unexpected end of input in list"); return NIL; }
      this.pos++;
      let out: Val = NIL;
      for (let k = items.length - 1; k >= 0; k--) out = mkCons(items[k], out);
      return out;
    }
    if (tok == ")") { setErr("unexpected ')'"); return NIL; }
    // Reader shorthand lowers into the explicit quote AST.
    if (tok == "'") {
      const q = this.parseExpr();
      if (lastError != "") return NIL;
      return mkCons(mkSym("quote"), mkCons(q, NIL));
    }
    if (tok == "#t" || tok == "true") return TRUE;
    if (tok == "#f" || tok == "false") return FALSE;
    if (tok == "nil" || tok == "null") return NIL;
    if (isIntToken(tok)) return mkInt(I64.parseInt(tok));
    if (tok.length >= 2 && tok.charAt(0) == "\"") return mkStr(tok.slice(1, tok.length - 1));
    return mkSym(tok);
  }
}

export function parseAll(text: string): Array<Val> {
  clearError();
  const p = new Parser(tokenize(text));
  const forms = new Array<Val>();
  while (p.pos < p.tokens.length) {
    const f = p.parseExpr();
    if (lastError != "") break;
    forms.push(f);
  }
  return forms;
}

export function toArray(list: Val): Array<Val> {
  const out = new Array<Val>();
  let cur: Val = list;
  let steps = 0;
  while (cur.tag == T_CONS) {
    out.push(cur.car as Val); cur = cur.cdr as Val;
    if (++steps > 10000) { setErr("toArray: list too long or circular"); return new Array<Val>(); }
  }
  if (cur !== NIL) { setErr("improper list where a proper list was required"); return new Array<Val>(); }
  return out;
}
export function fromArray(arr: Array<Val>): Val {
  let out: Val = NIL;
  for (let k = arr.length - 1; k >= 0; k--) out = mkCons(arr[k], out);
  return out;
}

// --- environments ---
export class Env {
  map: Map<string, Val> = new Map<string, Val>();
  parent: Env | null;
  constructor(parent: Env | null) { this.parent = parent; }
  lookup(name: string): Val {
    if (this.map.has(name)) return this.map.get(name);
    if (this.parent) return (this.parent as Env).lookup(name);
    setErr("unbound symbol: " + name);
    return NIL;
  }
  define(name: string, value: Val): void { this.map.set(name, value); }
}

export const globalEnv: Env = new Env(null);

function noopPrint(s: string): void {}
let printFn: (s: string) => void = noopPrint;
export function setPrintHook(fn: (s: string) => void): void { printFn = fn; }

function builtinName(id: i32): string {
  switch (id) {
    case B_CONS: return "cons";
    case B_CAR: return "car";
    case B_CDR: return "cdr";
    case B_ADD: return "+";
    case B_SUB: return "-";
    case B_MUL: return "*";
    case B_DIV: return "/";
    case B_EQ: return "eq?";
    case B_NULL_P: return "null?";
    case B_ATOM_P: return "atom?";
    case B_LIST: return "list";
    case B_NOT: return "not";
    case B_PRINT: return "print";
    case B_LT: return "<";
    case B_GT: return ">";
    default: return "?";
  }
}

export function defineBuiltins(): void {
  const ids = [B_CONS, B_CAR, B_CDR, B_ADD, B_SUB, B_MUL, B_DIV,
    B_EQ, B_NULL_P, B_ATOM_P, B_LIST, B_NOT, B_PRINT, B_LT, B_GT];
  for (let i = 0; i < ids.length; i++) {
    globalEnv.define(builtinName(ids[i]), mkBuiltin(ids[i]));
  }
  // "=" is an alias for eq? in the runtime.
  globalEnv.define("=", mkBuiltin(B_EQ));
}

function needInt(v: Val, op: string): i64 {
  if (v.tag != T_INT) { setErr(op + " of non-integer"); return 0; }
  return v.n;
}

function applyBuiltin(id: i32, args: Array<Val>): Val {
  switch (id) {
    case B_CONS: {
      if (args.length != 2) return mkError("cons takes 2 arguments");
      return mkCons(args[0], args[1]);
    }
    case B_CAR: {
      if (args[0].tag != T_CONS) return mkError("car of non-cons");
      return args[0].car as Val;
    }
    case B_CDR: {
      if (args[0].tag != T_CONS) return mkError("cdr of non-cons");
      return args[0].cdr as Val;
    }
    case B_ADD: {
      let s: i64 = 0;
      for (let i = 0; i < args.length; i++) {
        s = checkedAdd(s, needInt(args[i], "+"));
        if (lastError != "") return mkError(lastError);
      }
      return mkInt(s);
    }
    case B_SUB: {
      if (args.length == 1) {
        const r = checkedNeg(needInt(args[0], "-"));
        if (lastError != "") return mkError(lastError);
        return mkInt(r);
      }
      if (args.length == 2) {
        const r = checkedSub(needInt(args[0], "-"), needInt(args[1], "-"));
        if (lastError != "") return mkError(lastError);
        return mkInt(r);
      }
      return mkError("- takes 1 or 2 arguments");
    }
    case B_MUL: {
      let s: i64 = 1;
      for (let i = 0; i < args.length; i++) {
        s = checkedMul(s, needInt(args[i], "*"));
        if (lastError != "") return mkError(lastError);
      }
      return mkInt(s);
    }
    case B_DIV: {
      if (args.length != 2) return mkError("/ takes 2 arguments");
      const r = checkedDiv(needInt(args[0], "/"), needInt(args[1], "/"));
      if (lastError != "") return mkError(lastError);
      return mkInt(r);
    }
    case B_EQ: {
      for (let i = 1; i < args.length; i++) {
        if (!valEq(args[0], args[i])) return FALSE;
      }
      return TRUE;
    }
    case B_NULL_P: {
      if (args.length == 0 || args[0] === NIL) return TRUE;
      return FALSE;
    }
    case B_ATOM_P: return isAtom(args[0]) ? TRUE : FALSE;
    case B_LIST: return fromArray(args);
    case B_NOT: return truthy(args[0]) ? FALSE : TRUE;
    case B_LT: {
      const a = needInt(args[0], "<");
      if (lastError != "") return mkError(lastError);
      const b = needInt(args[1], "<");
      if (lastError != "") return mkError(lastError);
      return a < b ? TRUE : FALSE;
    }
    case B_GT: {
      const a = needInt(args[0], ">");
      if (lastError != "") return mkError(lastError);
      const b = needInt(args[1], ">");
      if (lastError != "") return mkError(lastError);
      return a > b ? TRUE : FALSE;
    }
    case B_PRINT: {
      const parts = new Array<string>();
      for (let i = 0; i < args.length; i++) parts.push(printVal(args[i]));
      printFn(parts.join(" "));
      return args.length > 0 ? args[args.length - 1] : NIL;
    }
    default: return mkError("unknown builtin: " + id.toString());
  }
}

function applyFn(fn: Val, args: Array<Val>): Val {
  if (fn.tag == T_BUILTIN) return applyBuiltin(fn.builtin, args);
  if (fn.tag == T_CLOSURE) {
    if (fn.params.length != args.length) {
      return mkError("arity: expected " + fn.params.length.toString() + ", got " + args.length.toString());
    }
    const env = new Env(fn.env);
    for (let i = 0; i < fn.params.length; i++) env.define(fn.params[i], args[i]);
    return ev(fn.body as Val, env);
  }
  return mkError("not a function: " + printVal(fn));
}

function evInner(expr: Val, env: Env): Val {
  switch (expr.tag) {
    case T_NIL: case T_BOOL: case T_INT: case T_STR: case T_BUILTIN: case T_CLOSURE:
      return expr;
    case T_SYM: {
      const v = env.lookup(expr.s);
      if (lastError != "") return mkError(lastError);
      return v;
    }
    case T_CONS: {
      const head = expr.car as Val;
      if (head.tag == T_SYM) {
        const args = toArray(expr.cdr as Val);
        if (lastError != "") return mkError(lastError);
        const name = head.s;
        if (name == "quote") return args[0];
        if (name == "if") {
          const test = ev(args[0], env);
          if (isError(test)) return test;
          if (truthy(test)) return ev(args[1], env);
          return args.length > 2 ? ev(args[2], env) : NIL;
        }
        if (name == "lambda") {
          const ps = toArray(args[0]);
          if (lastError != "") return mkError(lastError);
          const params = new Array<string>();
          for (let i = 0; i < ps.length; i++) {
            if (ps[i].tag != T_SYM) return mkError("lambda parameter must be a symbol");
            params.push(ps[i].s);
          }
          const cl = new Val(T_CLOSURE);
          cl.params = params; cl.body = args[1]; cl.env = env;
          return cl;
        }
        if (name == "define") {
          const value = ev(args[1], env);
          if (isError(value)) return value;
          globalEnv.define(args[0].s, value);
          return value;
        }
        if (name == "set!") {
          const value = ev(args[1], env);
          if (isError(value)) return value;
          let e: Env | null = env;
          while (e !== null && !e.map.has(args[0].s)) e = e.parent;
          if (e === null) return mkError("set! of unbound symbol: " + args[0].s);
          (e as Env).define(args[0].s, value);
          return value;
        }
        if (name == "begin") {
          let out: Val = NIL;
          for (let i = 0; i < args.length; i++) {
            out = ev(args[i], env);
            if (isError(out)) return out;
          }
          return out;
        }
        if (name == "let") {
          const bindings = toArray(args[0]);
          if (lastError != "") return mkError(lastError);
          const vals = new Array<Val>();
          for (let i = 0; i < bindings.length; i++) {
            const v = ev(toArray(bindings[i])[1], env);
            if (isError(v)) return v;
            vals.push(v);
          }
          const child = new Env(env);
          for (let i = 0; i < bindings.length; i++) child.define(toArray(bindings[i])[0].s, vals[i]);
          return ev(args[1], child);
        }
        if (name == "cond") {
          for (let i = 0; i < args.length; i++) {
            const parts = toArray(args[i]);
            if (lastError != "") return mkError(lastError);
            if (parts[0].tag == T_SYM && parts[0].s == "else") return ev(parts[1], env);
            const t = ev(parts[0], env);
            if (isError(t)) return t;
            if (truthy(t)) return ev(parts[1], env);
          }
          return NIL;
        }
        if (name == "and") {
          let out: Val = TRUE;
          for (let i = 0; i < args.length; i++) {
            out = ev(args[i], env);
            if (isError(out)) return out;
            if (!truthy(out)) return out;
          }
          return out;
        }
        if (name == "or") {
          let out: Val = FALSE;
          for (let i = 0; i < args.length; i++) {
            out = ev(args[i], env);
            if (isError(out)) return out;
            if (truthy(out)) return out;
          }
          return out;
        }
      }
      const fn = ev(head, env);
      if (isError(fn)) return fn;
      const argVals = new Array<Val>();
      const argExprs = toArray(expr.cdr as Val);
      if (lastError != "") return mkError(lastError);
      for (let i = 0; i < argExprs.length; i++) {
        const a = ev(argExprs[i], env);
        if (isError(a)) return a;
        argVals.push(a);
      }
      return applyFn(fn, argVals);
    }
    default:
      return mkError("cannot evaluate: " + printVal(expr));
  }
}

// Safety bound on evaluator recursion: a runaway evaluation returns
// an error naming the expression instead of growing memory until the
// module traps. Legitimate evaluation here stays well under 1000.
let evDepth: i32 = 0;
export function ev(expr: Val, env: Env): Val {
  evDepth++;
  if (evDepth > 1000) {
    evDepth--;
    return mkError("ev recursion depth exceeded at: " + printVal(expr).slice(0, 100));
  }
  const r = evInner(expr, env);
  evDepth--;
  return r;
}

// Evaluate one top-level form from source text.
export function runLisp(code: string): Val {
  clearError();
  const forms = parseAll(code);
  if (lastError != "") return mkError(lastError);
  if (forms.length != 1) return mkError("expected one form, got " + forms.length.toString());
  return ev(forms[0], globalEnv);
}

// Load a Lisp file's forms into the global environment.
// Returns the number of top-level forms loaded, or -1 on error
// (lastError holds the message).
// (defparameter ...) forms are skipped, not evaluated: the runtime
// has no floats or vectors, so the defparameter is the canonical
// typed definition only; the f64 values live in WASM memory.
export function loadLispFile(text: string): i32 {
  clearError();
  const forms = parseAll(text);
  if (lastError != "") return -1;
  let loaded = 0;
  for (let i = 0; i < forms.length; i++) {
    const form = forms[i];
    if (form.tag == T_CONS && (form.car as Val).tag == T_SYM && (form.car as Val).s == "defparameter") {
      continue;
    }
    const r = ev(form, globalEnv);
    if (isError(r)) { setErr(r.s); return -1; }
    loaded++;
  }
  return loaded;
}
