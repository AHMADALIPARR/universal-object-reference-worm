<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# Zeta Mirror — build sequence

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

## The nine items

- [x] RDF-to-EDN adapter — `olsl/owl-reader.clj` + `olsl/graph-normalizer.clj`, executed under Clojure 1.11.1: 1494 triples, ZM-02 normalizes to the expected EDN map (verify.clj 16/16)
- [x] Typed semantic IR — `olsl/semantic-ir.lisp`, 10 primitives, ZM-02 program well-typed (engine 82/82)
- [x] Lisp operator registry — `olsl/operator-registry.lisp`, lookups verified (engine 82/82)
- [x] DAG scheduling and composite-component evaluation — `olsl/dag-scheduler.clj`, executed: 8 order cleanly, the 3 cycles block 8 (cycles + dependents), no unresolved deps (verify.clj 16/16)
- [x] WASM argument marshalling — `olsl/wasm-abi.clj` + `zeta-zeros.wasm`, zeros read back exact from linear memory
- [x] Independent oracle integration — end-to-end driver `olsl.sh evidence export`: the AS native i64 oracle runs (verdict PASS, receipt.edn with compiler/wasm/input hashes) and `integrate.clj` appends it to a copy and proves it landed (12/12, original OWL untouched)
- [x] Spectral tensor projection — 10 zeta zeros in WASM linear memory at offset 0 + PROJECT primitive, verified
- [x] OWL evidence writeback — `olsl/writeback.clj`, executed: 9 triples appended on a copy (original untouched), copy parses at 1503 triples, receipt has 8 triples, status flips to VERIFIED (verify.clj 16/16)
- [x] Deterministic replay tests — `olsl.sh replay`: verify + both searches, twice, identical output (82/82)

Done 2026-11-27: the OLSL bridge (`olsl/`) and all nine items. The ZM-02 CRT invariant proved with the OWL's own numbers: M = 977 x 983 x 991 x 997,
(a+b) mod M = 1111111110 == CRT reconstruction.

## Headless migration (2026-11-27)

On top of the nine items, the bridge was migrated to a headless
computational engine with a native CLI:

- **AssemblyScript engine** (`olsl/engine.ts`, `lisp.ts`, `crt.ts`,
  `graph.ts`, `wasi.ts`): the JavaScript verifier is gone. The
  82-check verification harness, the Lisp reader/evaluator, the
  independent i64 CRT oracle, Tarjan SCC, condensed DAG, Kahn
  topo, fitness checks, the Sobol sequence, the spectral search,
  and the 8 DOT generators all run as compiled WASM under
  wasmtime. No JavaScript at runtime; the only JavaScript left
  in the tree is `olsl/build.mjs`, build-time only.
- **Lisp quotation fixed** (`backend/lisp-rs/parser.rs`): the
  live path always lowered `'` correctly; the dead path dropped
  the quoted expression. `parse` now delegates to
  `parse_and_alloc`; the dead list builder is deleted. The fix
  is source-correct against the heap/eval API; the Rust crate
  has not been compiled on this host (no cargo). Quotation is
  verified in the AssemblyScript evaluator (11 regression
  checks inside the 82).
- **CLI** (`olsl.sh`, at the root): the 15 contract commands —
  ingest, graph validate/topo/inspect, tensor inspect/export,
  compile, run, verify --all, spectral inspect, search
  (zeta/sobol), compare, evidence export, replay — plus `dot`
  (9 DOT + 9 SVG from runtime state) and `build`.
- **Repo slim-down**: 493 files / 8.1 MB down to 71 core files.
  The bridge dump (backend/bob, backend/snap-os,
  orchestrator, docs, src, coq, governance, lean-formalization,
  dsssl-synthesis, pli-formalization, skclisp-formal, .github,
  the loose top-level bridge docs/scripts) was removed; every
  removed file still lives in the source bridge repo. The
  frontend (index.html, template.html, graph.json) and GitHub
  Pages were removed. No Pages, no Three.js, no WebGL, no
  browser-side computation.
- **Verification chain** (`olsl.sh verify --all`): AS engine
  82/82, structure gate (AGPL headers, paren balance, key
  files), Clojure verify.clj 16/16, integration 12/12, exit 0.

## Verification standard

Each verification carries the candidate ID, compiler hash, WASM module hash,
input hash, numerical results, tolerance, and independent verdict. The
original verdict remains intact through verification.
