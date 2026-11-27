<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# Zeta Mirror

Semantic digital twin of the zeta-mirror candidate ontology, on the
Sovereign Knowledge Engine backend, with the OWL-LISP Semantic
Lowering Bridge (OLSL) compiling candidates into verified WASM
executions. 493 files, 76,366 lines.

Live: https://ahmadaliparr.github.io/zeta-mirror/

## What this is

Three parts, one repo:

1. **The ontology** (`zeta-mirror.owl`) — 16 candidates (ZM-01..ZM-16),
   epoch 12, 136 individuals, 1,494 RDF triples. Each candidate links
   to its fitness vector, mirror analysis, reported evidence, spectral
   seed, classification, domains, assumptions, counterexamples, and
   oracle gates.
2. **The backend** — the Sovereign Knowledge Engine: a McCarthy LISP
   machine, EmojiScript bytecode, LTMS, and a Rust/WASM runtime
   (`backend/`, `clojure/`, `src/`, `native/`). Curated from
   SNAPKITTYWEST/snapkitty-clojure-lisp-bridge (master `6a631b18`),
   excluding the committed build output (`native/target/`,
   `native/build/`, `native/pkg/`, `*.rlib`, `*.pdb`, `*.dll`).
3. **The bridge** (`olsl/`) — the OWL-LISP Semantic Lowering Bridge:
   OWL is the knowledge representation, Lisp is the instruction
   representation, Clojure is the orchestration plane, and JIT/WASM
   provide the computational substrate.

## The candidates

| | |
| --- | --- |
| Candidates | 16, all epoch 12, all `NOT_VERIFIED` |
| Reported verdicts | ADMIT 10, REJECT 3, UNRESOLVED 3 |
| Domains | 20 (first + second domain per candidate) |
| Spectral seeds | 10 (the first ten Riemann zeta zeros) |
| Oracle gates | 8, oracle verdicts 3 |
| Audit findings | 11, cyclic components 3, singleton vertices 10 |
| Dependency edges | 10 reported, 4 DAG |

Dependency cycles are reported, not hidden: ZM-01 <-> ZM-06,
ZM-03 <-> ZM-08, ZM-05 <-> ZM-09. Two further candidates
(ZM-14, ZM-16) are blocked behind the ZM-03 cycle. The scheduler
orders the other 8: ZM-02, ZM-04, ZM-07, ZM-10, ZM-11, ZM-12,
ZM-13, ZM-15.

## The frontend

`index.html` + `graph.json` (136 nodes, 279 links), Three.js 0.169.0.
An illustrative 3D brain — the two-hemisphere point-cloud map — in
the WASM runtime's console style (near-black, glowing cyan/violet,
mono type). Search, verdict and domain filters, candidate list, and a
node inspector that resolves linked fitness, mirror analysis,
evidence, and seed nodes. A 2D canvas fallback renders when WebGL
is unavailable. `template.html` is the build template; `index.html`
is the generated page.

## The OLSL bridge

```
zeta-mirror.owl
  -> owl-reader.clj        RDF triples (JDK DOM parser, no dependencies)
  -> graph-normalizer.clj  immutable EDN candidate maps
  -> dag-scheduler.clj     dependency order; cycles reported, not hidden
  -> semantic-ir.lisp      mathematical expressions -> typed S-expressions
  -> operator-registry.lisp  symbols -> runtime functions
  -> type-checker.lisp    types, dimensions, operator arity
  -> wasm-abi.clj         marshal arguments and results (f64 / i64)
  -> oracle.lisp          evaluate mathematical invariants
  -> writeback.clj        append verified results to the OWL graph
```

### The IR

One primitive per node; a node is a list headed by the primitive.

| Primitive | Purpose | Opcode |
| --- | --- | --- |
| CONST | Numeric and symbolic constants | 0 |
| REF | Reference an ontology entity | 1 |
| APPLY | Apply a registered mathematical operator | 2 |
| BIND | Create a typed binding | 3 |
| ASSERT | Check an invariant | 4 |
| DEPEND | Declare graph dependencies | 5 |
| REDUCE | Aggregate numerical values | 6 |
| PROJECT | Project numerical representations | 7 |
| VERIFY | Invoke an independent oracle | 8 |
| SEAL | Record an immutable result receipt | 9 |

### Worked example: ZM-02

The Chinese remainder theorem candidate. The OWL stores the
mathematical assertion; Clojure converts it into a structured
representation:

```clojure
{:id :ZM-02
 :epoch 12
 :domains [:number-theory :semiconductor]
 :operator :crt
 :classification :isomorphism
 :reported-verdict :admit
 :verification-state :pending
 :dependencies []
 :assumptions [:pairwise-coprime]}
```

The Lisp bridge lowers it into typed S-expressions:

```lisp
(candidate ZM-02
  (requires (pairwise-coprime moduli))
  (define M (reduce multiply moduli))
  (define residues (map-mod-add a b moduli))
  (assert-equal (crt-reconstruct residues moduli)
                (mod (+ a b) M)))
```

The OWL evidence pins the numbers: `a = 123456789`,
`b = 987654321`, `M = 948892238557`, `(a + b) mod M = 1111111110`.
M factors as 977 x 983 x 991 x 997, and the CRT reconstruction of
the residues equals 1111111110 — checked in BigInt and in the Lisp
oracle under i64.

### The zeta zeros in WASM linear memory

The ten spectral seeds are the imaginary parts of the first ten
non-trivial Riemann zeta zeros. They live in WASM linear memory at
offset 0 (10 x f64, 80 bytes), built by `olsl/build.mjs` from the
`defparameter` in `olsl/zeta-zeros.lisp` — one source of truth.
The module (`olsl/zeta-zeros.wasm`, 215 bytes) exports `memory`,
`zero(i)` (0-based), `zero-count()` (10), and `seed-gamma(i)`
(1-based, traps outside 1..10). Memory layout: zeros at 0, scratch
at 4096, result at 8192.

## Verification

```sh
cd olsl
node build.mjs    # rebuild zeta-zeros.wat + zeta-zeros.wasm from the defparameter
node verify.mjs   # 94 checks: rebuild determinism, WASM memory, CRT, seeds,
                  #   Lisp execution, parens, headers, inventory
java -cp /usr/share/java/clojure.jar clojure.main verify.clj
                  # 16 checks: 1494 triples, ZM-02 EDN, scheduling,
                  #   WASM bytes, writeback on a copy (original untouched)
./run-integration.sh
                  # 12 checks end to end: oracle verdict -> receipt.edn ->
                  #   writeback on a copy, proven by re-reading the copy
```

Results: `verify.mjs` 94/94, `verify.clj` 16/16, integration 12/12,
all exit 0.
The frontend check (`node check.js` in scratch, headless Chrome)
reaches Three.js / WebGL interactive mode, 16 candidate buttons,
ZM-01 formal/verdict/fitness in the inspector, UNRESOLVED filter
3, search `tensor` 3, no page errors besides the favicon 404.

Each verification carries the candidate ID, compiler hash, WASM
module hash, input hash, numerical results, tolerance, and
independent verdict. The original verdict remains intact through
verification.

## Files

| Area | Files | Contents |
| --- | --- | --- |
| `zeta-mirror.owl` | 1 | The ontology (untouched input; its SHA is shown in the footer) |
| `index.html`, `template.html`, `graph.json` | 3 | The Pages frontend (generated from the OWL) |
| `olsl/` | 20 | The bridge: 5 Lisp, 5 Clojure, WAT + WASM, build/verify/integration scripts, receipt, README |
| `backend/` | — | lisp-rs (Rust evaluator/parser/machine), relational-engine |
| `clojure/` | — | The Lisp machine in Clojure, sovereign runtime |
| `src/`, `native/` | — | SnapKitty sources, Rust/WASM bindings (build output excluded) |
| `lean-formalization/`, `coq/`, `pli-formalization/`, `skclisp-formal/` | — | Formalization sources |
| `docs/` | — | The WASM runtime consoles (`sovereign-runtime.html`, `ltms-console.html`, `soulvm-debugger.html`) |
| `BUILD_SEQUENCE.md` | 1 | The remaining build sequence, with done items checked |

Total: 493 files, 76,366 lines, 8.1 MB. AGPL-3.0-only headers on
436 files; the rest cannot take one (JSON, generated, binary, data,
config) and are listed by the header pass in the build notes.

Not placed: `skclisp-formal/synthesize_lean.py` from the source
bridge is a Python script and stays out per the zero-Python rule.

## Findings

Recorded, not worked around in silence (`olsl/README.md` has the
detail):

- The bridge parser's `quote` is simplified: it parses the quoted
  expression and drops it, returning the bare symbol `quote`. The
  OLSL data tables need working quote; the fix belongs in the
  parser (`backend/lisp-rs/parser.rs`).
- The Lisp runtime has no floats and no vectors (values are nil,
  bool, i64, string, symbol, cons, closure). The `defparameter`
  with `d0` doubles is the canonical definition only; the f64 zeros
  live in WASM memory, and Lisp holds the exact decimals as strings
  plus the 1-based seed indices.
- The type tests are `null?` and `atom?` only. Fine types (i64 vs
  f64 vs symbol) are enforced in the Clojure EDN and at the WASM
  ABI, where they exist.
- No dotted pairs in the parser. The tables here use two-element
  lists.

## Build sequence

`BUILD_SEQUENCE.md` tracks the nine remaining items from the
semantic-graph-compiler plan. All nine are done and verified; the
last one, independent oracle integration, is the end-to-end driver
`olsl/run-integration.sh` (oracle verdict -> `receipt.edn` ->
writeback on a copy, 12/12).

## License

AGPL-3.0-only. See `LICENSE`. Every file that can take a header
carries one: Copyright (C) 2026 AHMADALIPARR,
SPDX-License-Identifier: AGPL-3.0-only.
