// Copyright (C) 2026 AHMADALIPARR
// SPDX-License-Identifier: AGPL-3.0-only

// oracle-receipt.mjs -- Run the independent oracle for ZM-02 and write
// the verification receipt (receipt.edn) that the Clojure writeback
// consumes. The oracle here is the BigInt CRT reconstruction, independent
// of the Lisp oracle in verify.mjs, which proves the same invariant
// under i64. Run: node oracle-receipt.mjs
// Exit 0 only when the reconstruction equals (a+b) mod M.
import { readFileSync, writeFileSync } from "node:fs";
import { createHash } from "node:crypto";

const sha256 = (b) => createHash("sha256").update(b).digest("hex");
const wasmPath = new URL("./zeta-zeros.wasm", import.meta.url);
const buildPath = new URL("./build.mjs", import.meta.url);

// The ZM-02 evidence, as the OWL states it.
const a = 123456789n;
const b = 987654321n;
const M = 948892238557n;
const moduli = [977n, 983n, 991n, 997n];

function egcd(x, y) {
  if (y === 0n) return [x, 1n, 0n];
  const [g, s, t] = egcd(y, x % y);
  return [g, t, s - (x / y) * t];
}
function modInv(x, m) {
  const [g, s] = egcd(((x % m) + m) % m, m);
  if (g !== 1n) throw new Error("moduli are not coprime");
  return ((s % m) + m) % m;
}

const sum = a + b;
const expected = sum % M;
const residues = moduli.map((m) => sum % m);
// CRT reconstruction: x = sum_i r_i * (M/m_i) * inv(M/m_i mod m_i), mod M.
let x = 0n;
for (let i = 0; i < moduli.length; i++) {
  const mi = moduli[i];
  const Mi = M / mi;
  x = (x + residues[i] * Mi * modInv(Mi % mi, mi)) % M;
}
const pass = x === expected && expected === 1111111110n;
const inputString = `ZM-02:${a}+${b} mod ${M} moduli ${moduli.join("x")}`;
const receipt = {
  "candidate-id": ":ZM-02",
  "compiler-hash": sha256(readFileSync(buildPath)),
  "wasm-module-hash": sha256(readFileSync(wasmPath)),
  "input-hash": sha256(Buffer.from(inputString, "utf8")),
  result: 1111111110,
  tolerance: 0,
  verdict: pass ? ":pass" : ":fail",
};
const edn = `; Copyright (C) 2026 AHMADALIPARR
; SPDX-License-Identifier: AGPL-3.0-only
{${Object.entries(receipt)
  .map(([k, v]) => `:${k} ${typeof v === "number" ? v : v.startsWith(":") ? v : `"${v}"`}`)
  .join(" ")}}`;
writeFileSync(new URL("./receipt.edn", import.meta.url), edn + "\n");
console.log(`oracle: (a+b) mod M = ${expected}, CRT reconstruction = ${x}`);
console.log(`oracle: verdict ${pass ? "PASS" : "FAIL"} -- receipt written to receipt.edn`);
console.log(edn);
if (!pass) process.exit(1);
