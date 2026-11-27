<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# Zeta Mirror — remaining build sequence

Semantic graph compiler: OWL is the knowledge representation, Lisp is the
instruction representation, Clojure is the orchestration plane, and JIT/WASM
provide the computational substrate. The missing component is the OWL-LISP
Semantic Lowering Bridge (OLSL).

## Already in place (claimed complete from the existing runtime)

- Gemini JSONL dataset
- OWL semantic ontology (`zeta-mirror.owl`: 16 candidates, 1494 triples)
- Condensed DAG
- Existing Lisp runtime
- Existing Clojure infrastructure
- Existing WASM runtime
- Existing JIT

Note: the seven items above were marked complete from description, not from
verification against the code. Their exact exported ABI and instruction
definitions still need to be matched against the code in this repo before the
items below can be trusted to plug in.

## Remaining

- [x] RDF-to-EDN adapter — `olsl/owl-reader.clj` + `olsl/graph-normalizer.clj`, executed under Clojure 1.11.1: 1494 triples, ZM-02 normalizes to the expected EDN map (verify.clj 16/16)
- [x] Typed semantic IR — `olsl/semantic-ir.lisp`, 10 primitives, ZM-02 program well-typed (verify.mjs 94/94)
- [x] Lisp operator registry — `olsl/operator-registry.lisp`, lookups verified (verify.mjs 94/94)
- [x] DAG scheduling and composite-component evaluation — `olsl/dag-scheduler.clj`, executed: 8 order cleanly, the 3 cycles block 8 (cycles + dependents), no unresolved deps (verify.clj 16/16)
- [x] WASM argument marshalling — `olsl/wasm-abi.clj` + `zeta-zeros.wasm`, zeros read back exact from linear memory
- [x] Independent oracle integration — end-to-end driver `olsl/run-integration.sh`: `oracle-receipt.mjs` runs the BigInt CRT oracle (verdict :pass, receipt.edn with compiler/wasm/input hashes) and `integrate.clj` appends it to a copy and proves it landed (12/12, original OWL untouched)
- [x] Spectral tensor projection — 10 zeta zeros in WASM linear memory at offset 0 + PROJECT primitive, verified
- [x] OWL evidence writeback — `olsl/writeback.clj`, executed: 9 triples appended on a copy (original untouched), copy parses at 1503 triples, receipt has 8 triples, status flips to VERIFIED (verify.clj 16/16)
- [x] Deterministic replay tests — `olsl/verify.mjs` (94/94) + `olsl/verify.clj` (16/16) + `olsl/run-integration.sh` (12/12): rebuild byte-identical, CRT replay, Lisp battery, Clojure battery, end-to-end integration

Done 2026-11-27: the OLSL bridge (`olsl/`, 20 files) and all nine
remaining items. The ZM-02 CRT invariant proved with the OWL's own numbers: M = 977 x 983 x 991 x 997,
(a+b) mod M = 1111111110 == CRT reconstruction. Two findings recorded
in `olsl/README.md`: the bridge parser's quote arm drops the quoted
expression (needs a parser fix), and the Lisp runtime has no floats
or vectors, so the defparameter is the canonical definition only and
the f64 zeros live in WASM memory.

## Verification standard

Each verification carries the candidate ID, compiler hash, WASM module hash,
input hash, numerical results, tolerance, and independent verdict. The
original verdict remains intact through verification.
