// Copyright (C) 2026 AHMADALIPARR
// SPDX-License-Identifier: AGPL-3.0-only

// crt.ts -- the independent numerical oracle, in AssemblyScript.
// Native i64 arithmetic with checked intermediate operations
// (every multiply and add goes through the checked ops in lisp.ts).
// ZM-02: the Chinese remainder theorem candidate. The OWL evidence
// pins a = 123456789, b = 987654321, M = 948892238557,
// (a + b) mod M = 1111111110, and M factors as 977 x 983 x 991 x 997.
// The reconstruction is verified against direct modular arithmetic;
// the two must agree, or the oracle fails.

import { checkedAdd, checkedSub, checkedMul, checkedDiv, checkedNeg, lastError, setError } from "./lisp";

export const ZM02_A: i64 = 123456789;
export const ZM02_B: i64 = 987654321;
export const ZM02_M: i64 = 948892238557;
export const ZM02_EXPECTED: i64 = 1111111110;

// The four pairwise-coprime moduli.
export const MODULI: StaticArray<i64> = [977, 983, 991, 997];

// mod for possibly negative a, in [0, m).
export function modPos(a: i64, m: i64): i64 {
  const r = a % m;
  return r < 0 ? checkedAdd(r, m) : r;
}

export function gcd(a: i64, b: i64): i64 {
  let x = a < 0 ? checkedNeg(a) : a;
  let y = b < 0 ? checkedNeg(b) : b;
  while (y != 0) {
    const t = x % y;
    x = y;
    y = t;
  }
  return x;
}

// (g, x, y) with g = gcd(a, b) and a*x + b*y = g.
export function egcd(a: i64, b: i64): StaticArray<i64> {
  if (b == 0) return [a, 1, 0];
  const rec = egcd(b, a % b);
  const g = rec[0];
  const x = rec[2];
  const y = checkedSub(rec[1], checkedMul(checkedDiv(a, b), rec[2]));
  return [g, x, y];
}

export function modInv(a: i64, m: i64): i64 {
  const rec = egcd(a, m);
  if (rec[0] != 1) return -1; // no inverse
  return modPos(rec[1], m);
}

export function product(xs: Array<i64>): i64 {
  let p: i64 = 1;
  for (let i = 0; i < xs.length; i++) p = checkedMul(p, xs[i]);
  return p;
}

// Every pair coprime.
export function pairwiseCoprime(moduli: Array<i64>): bool {
  for (let i = 0; i < moduli.length; i++) {
    for (let j = i + 1; j < moduli.length; j++) {
      if (gcd(moduli[i], moduli[j]) != 1) return false;
    }
  }
  return true;
}

// CRT reconstruction with per-step mod-M reduction, so the
// accumulator stays below M. The raw sum can exceed i64 for large
// moduli; the reduced sum is congruent to it, so the reconstruction
// is unchanged.
export function crtReconstruct(residues: Array<i64>, moduli: Array<i64>): i64 {
  const mTotal = product(moduli);
  let acc: i64 = 0;
  for (let i = 0; i < residues.length; i++) {
    const mi = moduli[i];
    const miBar = checkedDiv(mTotal, mi);
    const term1 = modPos(checkedMul(modPos(residues[i], mTotal), miBar), mTotal);
    const inv = modInv(modPos(miBar, mi), mi);
    if (inv < 0) { setError("crt: no modular inverse"); return -1; }
    const term = modPos(checkedMul(term1, inv), mTotal);
    acc = modPos(checkedAdd(acc, term), mTotal);
  }
  return modPos(acc, mTotal);
}

// The ZM-02 invariant as a boolean: reconstruction of the residues
// of (a + b) equals (a + b) mod M. Requires pairwise-coprime moduli.
// A zero or negative modulus is an error, not a verdict.
export function crtCheck(a: i64, b: i64, moduli: Array<i64>): bool {
  for (let i = 0; i < moduli.length; i++) {
    if (moduli[i] <= 0) { setError("crt: modulus must be positive, got " + moduli[i].toString()); return false; }
  }
  if (!pairwiseCoprime(moduli)) return false;
  const m = product(moduli);
  const residues = new Array<i64>(moduli.length);
  for (let i = 0; i < moduli.length; i++) residues[i] = modPos(checkedAdd(a, b), moduli[i]);
  return crtReconstruct(residues, moduli) == modPos(checkedAdd(a, b), m);
}

// Factor n by trial division; returns the prime factors in order.
export function factor(n: i64): Array<i64> {
  const out = new Array<i64>();
  let x = n;
  let d: i64 = 2;
  while (checkedMul(d, d) <= x) {
    while (x % d == 0) {
      out.push(d);
      x = checkedDiv(x, d);
    }
    d = d == 2 ? 3 : checkedAdd(d, 2);
  }
  if (x > 1) out.push(x);
  return out;
}

// Direct modular arithmetic: (a + b) mod M, no CRT.
export function directMod(a: i64, b: i64, m: i64): i64 {
  return modPos(checkedAdd(a, b), m);
}
