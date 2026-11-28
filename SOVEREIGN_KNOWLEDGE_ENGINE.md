<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->
# Sovereign Knowledge Engine

A headless computational engine and CLI. Not a website, not a
browser application, not a demo. There is no frontend, no
GitHub Pages deployment, and no browser runtime in this
repository. The engine runs locally, from the command line,
against a real ontology, real Lisp/Clojure computation, a
compiled WASM numerical core, and a native Janet synthesis.

## What this is

The OWL ontology becomes the knowledge substrate. Lisp
becomes the computational representation. Clojure manages
graph state and orchestration. AssemblyScript, compiled to
WASM and run under wasmtime, owns numerical computation and
typed linear memory. Janet is the native synthesis of the
original kernels. A hash-chained ledger (UORW) seals the
provenance of every computational object in the tree.

```
zeta-mirror.owl (1,494 triples, 16 candidates)
  -> Clojure graph ingestion (owl-reader, normalizer, scheduler)
  -> Lisp semantic IR (10 opcodes) + type checker + oracle
  -> AssemblyScript/WASM numerical core (verify.wasm, wasmtime)
  -> Janet synthesis (janet/, kernels K1-K9 and counting)
  -> UORW provenance chain (worm/uorw.jdn, 123 objects)
  -> CLI (olsl.sh) + verification (verify --all)
```

## The ontology substrate

`zeta-mirror.owl` is the embedding and the knowledge
substrate: **1,494 triples, 136 individuals, 16 candidates
ZM-01..ZM-16**, all epoch 12, all `independentStatus`
NOT_VERIFIED. Reported verdicts: ADMIT 10, REJECT 3,
UNRESOLVED 3.

Dependency structure (`reportedDependsOn`): 10 edges,
including three 2-cycles — ZM-01↔ZM-06, ZM-03↔ZM-08,
ZM-05↔ZM-09. The condensed DAG has 13 strongly connected
components (3 pairs + 10 singletons) and a full topological
order with no cycles:

```
order   = [:ZM-02 :ZM-04 :ZM-07 :ZM-10 :ZM-11 :ZM-12 :ZM-13 :ZM-15]
blocked = #{ZM-01 ZM-06 ZM-03 ZM-08 ZM-05 ZM-09 ZM-14 ZM-16}
```

The three cycles block themselves and their dependents
(ZM-14, ZM-16). Nothing is hidden: cycles are reported, not
resolved by fiat.

### Spectral seeds

The ten spectral seeds are the imaginary parts of the first
ten non-trivial zeros of the Riemann zeta function, stored in
`olsl/zeta-zeros.lisp` as the `*zeta-zeros*` defparameter and
in WASM linear memory at offset 0 (10 × f64 = 80 bytes,
`zeta-zeros.wasm`, 215 bytes, sha256 `79387f5e...`). Phase is
the fractional part of gamma; angleRad is the spectral angle.

| Seed | gamma | phase | angleRad |
| --- | --- | --- | --- |
| seed-01 | 14.1347251417 | 0.1347251417 | 0.8465030308 |
| seed-02 | 21.0220396388 | 0.0220396388 | 0.1384791347 |
| seed-03 | 25.0108575801 | 0.0108575801 | 0.0682201878 |
| seed-04 | 30.4248761259 | 0.4248761259 | 2.6695754316 |
| seed-05 | 32.9350615877 | 0.9350615877 | 5.8751652291 |
| seed-06 | 37.5861781588 | 0.5861781588 | 3.6830659948 |
| seed-07 | 40.9187190121 | 0.9187190121 | 5.7724817983 |
| seed-08 | 43.3270732809 | 0.3270732809 | 2.0550620329 |
| seed-09 | 48.0051508812 | 0.0051508812 | 0.0323639411 |
| seed-10 | 49.7738324777 | 0.7738324777 | 4.8621328541 |

Candidate → seed: ZM-01→1, ZM-02→2, ZM-03→3, ZM-04→4,
ZM-05→5, ZM-06→6, ZM-07→7, ZM-08→8, ZM-09→9, ZM-10→10,
ZM-11→1, ZM-12→2, ZM-13→3, ZM-14→4, ZM-15→5, ZM-16→6.
`seedIndex` is 1-based; gamma == zeros[seedIndex−1] exactly.

## The Lisp computation

### The Lisp machine

The kernel that powered the original bridge is a McCarthy
Lisp machine: a reader, an evaluator, a symbol table
(interned, bijective id ↔ name), a lexical environment chain
(immutable frames after creation), and a world seal — the
complete machine state, hashable, restorable from any tick.

The original implementation is `clojure/ahmad_lisp_machine.clj`
(141 lines), preserved byte-identical. Its surface: special
forms `quote if lambda define set! begin let cond and or`;
builtins `cons car cdr + - * / eq? = null? atom? list not
print < >` (numeric opcodes 0–14 in the Rust original);
values tagged `:int :bool :nil :sym :cons`; unbound symbols
and unknown functions raise errors; integers are 64-bit.

The native Janet synthesis is `janet/lisp-machine.janet`
(K1, 37/37 equivalence checks). It found a real defect in
the original: builtins were never pre-bound, so no call
could ever run (the car of every call is evaluated, and an
unbound builtin throws "Unbound: +"). The Janet machine
binds builtins; a non-builtin unbound symbol still throws
"Unbound: …". Other documented deviations: a depth guard of
1000 (the original has none), checked integer arithmetic
(error on overflow; the original wraps silently), and a
SHA-256 world seal (the original used Clojure's non-portable
JVM `hash`).

The AssemblyScript evaluator (`olsl/lisp.ts`) implements the
same surface with an error-value model (AssemblyScript has no
try/catch): failures return an error value, checked
arithmetic sets the exported `lastError` string.

### The semantic IR

`olsl/semantic-ir.lisp` defines the typed intermediate
representation: ten primitives with opcodes in this order —
CONST 0, REF 1, APPLY 2, BIND 3, ASSERT 4, DEPEND 5, REDUCE 6,
PROJECT 7, VERIFY 8, SEAL 9. `olsl/operator-registry.lisp`
maps operator names to implementations and arities.
`olsl/type-checker.lisp` checks IR programs and reports
errors. `olsl/oracle.lisp` holds the oracle instruction
semantics (gcd, modular inverse, CRT reconstruction).

Quotation is verified in the AssemblyScript evaluator, not
by patching the original: `'x`, `'(1 2 3)`, `'(a (b c))`,
`(quote (a b c))`, `''x`, `'()` all lower to the equivalent
explicit `quote` AST (11 regression checks inside the 82).
The original Rust parser is preserved byte-identical; its
dead parse path drops the quoted expression, and that is the
original's behavior.

### ZM-02 and the CRT

ZM-02 is the one candidate with an implemented oracle and a
lowered IR program. Its record: domains number theory and
semiconductor architecture, classification ISOMORPHISM,
reported verdict ADMIT, independent status NOT_VERIFIED.

The claim is the Chinese remainder theorem: for pairwise
coprime moduli m_i, Z / (∏ m_i) Z ≅ ∏ (Z / m_i Z). The OWL's
own numbers: a = 123456789, b = 987654321,
M = 948892238557 = 977 × 983 × 991 × 997, and
(a+b) mod M = 1111111110, which equals the CRT
reconstruction of the residues. The native i64 oracle
(`olsl/crt.ts`) and the Lisp oracle both prove it. The other
15 candidates keep their reported verdict and NOT_VERIFIED
status; no verdict is overridden without an implemented
oracle.

Assumptions carried from the OWL: pairwise coprime moduli,
and inputs bounded within the dynamic range M. The
counterexample is exact: non-coprime moduli (e.g. m1=6,
m2=10) collapse the dynamic range to lcm(6,10)=30 < 60.
Failure conditions: overflow beyond M, or
division/comparison without CRT reconstruction.

Fitness data is exact about its rounding: the OWL's `F`
values are rounded to 6 decimals while `recomputedF` has full
precision (differences up to 4e-07), and `scoreResidual` is
exactly F − recomputedF. The checks assert F ==
recomputedF within 1e-6 and the residual within 1e-12 with
|residual| ≤ 5e-7.

## The Janet synthesis

`janet/` is the additive native Janet implementation of the
computational kernels found in the 999 original bridge files.
The originals are preserved byte-identical and never
modified; this tree translates their actual computation into
Janet, one kernel at a time, with a reference equivalence
test for every translated function. No placeholders, no
harness that merely references missing computation.

| Kernel | Original | Janet | Tests |
| --- | --- | --- | --- |
| K1 — Lisp machine evaluator | `clojure/ahmad_lisp_machine.clj` | `lisp-machine.janet` | 37/37 |
| K2 — Fibonacci φ-power / TRS | `clojure/sovereign/resonance.clj` | `resonance.janet` | 36/36 |
| K3 — Paragraph-aware chunker | `src/doomsun/solarium/chunking.cljs` | `chunking.janet` | 13/13 |
| K4 — Chunk overlap dedup | `dashboard/views/documents.cljs` + `random.cljs` | `dedup.janet` | 17/17 |
| K5 — SHA-1 UUID-v5-style IDs | `src/doomsun/solarium/util.cljs` | `uuid-v5.janet` + `sha1.janet` | 16/16 |
| K6 — SHA-256 digest helpers | `mcp/util.cljs` + `dump/serializer.cljs` + `dump/restore.cljs` | `sha256-digest.janet` | 10/10 |
| K7 — Embedding mean-pool + L2-normalize | `embedding/pipeline.cljs` + `embedding/model.cljs` | `embedding.janet` | 19/19 |
| K8 — ONNX MiniLM embedding, 384-dim | `knowledge/embedding.cljs` | `onnx-embedding.janet` | 13/13 |
| K9 — Cosine vector search (Qdrant) | `knowledge/qdrant.cljs` + `qdrant/points.cljs` | `qdrant-search.janet` | 25/25 |

186 checks total, all green, wired into the `verify --all`
structure gate. K10–K124 remain; they are mapped in
`audit/kernels.md` (147 kernels: 124 original + 23 additive,
each with a 13-point analysis) and translated in the same
pattern.

Where the original is broken, the synthesis says so and
tests the break rather than hiding it. K6: the
serializer/restore round-trip is broken as written (the
serializer hashes the concatenation of the sections, the
restore hashes the stringified sections vector — different
strings, different digests). K8: the original `embed` returns
the raw `last_hidden_state` tensor while the collection
schema claims 384-dim vectors, and its `verify-model-sha256`
is never invoked; the Janet contract mean-pools to a
fixed-dim vector and verifies the model hash before creating
the session. The 384-dim (MiniLM) vs 768-dim (Solarium)
schema conflict is carried explicitly, not resolved silently.

`kernels/` is the canonical computational kernel directory
(arithmetic, algebra, symbolic, constraints, transforms,
memory, runtime, lowering). Its eight subdirectories exist as
the architectural target; they contain no modules yet, and
none are claimed. Only modules supported by actual existing
computational functionality go there. The real computation
today lives in `janet/` and `olsl/`.

## The UORW chain

`worm/` holds the Universal Object Reference Worm: an
append-only provenance chain for the repository's
computational objects. Janet control plane + a tiny C11
SHA-256 native module (`worm_sha256.c`, FIPS 180-4, all 3
test vectors pass). No shell glue, no Rust, no Node, no
OpenSSL, no external libraries.

Every entry binds a canonical object reference to its exact
byte payload and prior chain digest:

- `:oid` — content-addressed digest (`sha256:<hex>`) from the
  raw bytes; identity from content, not a mutable path.
- `:ref` — repository-relative canonical path, kept as a
  reference label alongside `:oid`, so renames and moves are
  visible rather than silently mutating history.
- `:seq`, `:prev`, `:block-hash` — strictly monotonic
  sequence, previous block hash, and the current block hash
  sealing `:seq`, `:prev`, `:oid`, `:ref`, `:kind`, `:bytes`.
- `:status` — explicit `:verified` vs `:quarantined`
  classification. Only `:verified` objects are sealed.

Sealed: **123 objects** (118 original manifest computational
files + 5 OLSL engine `.lisp` files), `worm/uorw.jdn`,
chmod 0444. Genesis block-hash `e9a7da23...`
(`backend/relational-engine/Refinement.hs`); head
`5eb9b447703dc0dcac7e301cdbe80857b28560256c150f66f1fb656d9ff6116d`
(`test/snapkitty/lisp/mcp_test.cljs`).

The quarantine is measured, not assumed: the as-written
prefix list would have sealed 42 worm-injected files from
`backend/bob/worm/meta-repos/`; the corrected list seals 123
with zero leaks. Tamper tests pass: corrupting a block-hash
fails "Block hash mismatch" (exit 1); appending a byte to a
tracked object fails "Byte length mismatch" (exit 1). The
earlier 173-file `worm/ledger.jdn` is kept as a historical
chain.

## The CLI

`./olsl.sh` is the headless engine's CLI. Every command
performs its advertised computation against the real backend.
Clojure owns graph ingestion, orchestration and scheduling;
AssemblyScript/WASM owns numerical computation and typed
memory; Lisp owns symbolic expressions and oracle instruction
semantics.

| Command | What it does |
| --- | --- |
| `olsl.sh build` | Rebuild the engine from source (`build.sh`) |
| `olsl.sh ingest [owl]` | Read the OWL into triples (1,494) and candidates (16) |
| `olsl.sh graph validate` | Check the ontology: triples, candidates, epochs, verdicts |
| `olsl.sh graph topo` | Dependency order + blocked set (8 order, 8 blocked) |
| `olsl.sh graph inspect ZM-02` | Print one candidate's normalized EDN |
| `olsl.sh tensor inspect` | Print adjacency, fitness, seed matrices from WASM memory |
| `olsl.sh tensor export` | Write the tensors to `olsl/state/tensors.edn` |
| `olsl.sh compile ZM-02` | Print the lowered IR program (6 nodes, opcodes, type errors) |
| `olsl.sh run ZM-02` | Run the native i64 oracle + Lisp oracle, print the receipt |
| `olsl.sh verify [--all]` | Run the engine checks; `--all` adds the structure gate, Clojure verify, and integration |
| `olsl.sh spectral inspect` | Print the 10 zeta zeros and seed coordinates |
| `olsl.sh search --seed zeta\|sobol --epochs N` | Deterministic spectral search (zeta survivor ZM-01 best 0.9606; sobol survivor ZM-06 best 0.9484; 0 survivors in common) |
| `olsl.sh compare` | Compare the two search seeds |
| `olsl.sh evidence export` | Write `olsl/receipt.edn`, run integration, emit `graphs/evidence.dot` + `.svg` |
| `olsl.sh replay` | Run verify + both searches twice; assert identical output |
| `olsl.sh dot` | Emit 9 DOT + 9 SVG graphs from runtime state (`graphs/`) |

`compile` and `run` exit 1 for candidates with no IR
program or oracle (only ZM-02 has either); the other 15 keep
their reported verdict and NOT_VERIFIED status.

## Verification

Measured by actually running `./olsl.sh verify --all` in this
tree (2026-11-27):

- AssemblyScript engine: **82/82, 0 failures**, ~20–60 ms,
  8,388,608 B. Includes the 11 quote-regression checks, the
  overflow / non-coprime / zero-modulus / bounds assertions,
  the 13-SCC and condensed-DAG checks, the fitness rounding
  checks, and the deterministic search checks.
- Janet synthesis: **186/186** (37 + 36 + 13 + 17 + 16 + 10
  + 19 + 13 + 25), all green.
- Preservation: **999/999** original files present and
  byte-identical (SHA-256 against `original-hashes.txt`).
- UORW chain: verified, 123 objects, head `5eb9b447...`.
- Paren balance: the gate now counts real parentheses
  (the `close` → `nclose` awk fix; `close` is a built-in awk
  function name and gawk rejected it, which made the old
  check a fake PASS on empty counts).

Current state, stated plainly: `verify --all` exits 1 at
present, because the structure gate fails on one missing
AGPL header in `audit/migration-accounting.md` — a file
created by other in-flight work, not by this engine. The
engine, Janet, preservation, paren, and UORW checks all pass;
the Clojure verify (16/16) and integration (12/12) stages
run after the gate and did not execute in that run. They were
last measured green at the 50bd20f9 verification. The gate
fails closed: a failed check stops the run instead of
printing green.

Verification standard: each verification carries the
candidate ID, compiler hash, WASM module hash, input hash,
numerical results, tolerance, and independent verdict. The
original verdict remains intact through verification.

## Preserved originals

The full original bridge repository (999 files) is preserved
byte-identical in this tree (`original-manifest.txt`,
`original-hashes.txt`), with a forensic audit in `audit/`
(inventory, kernels, counts). The additive layer — the OLSL
engine, the Janet synthesis, the UORW chain, the CLI — sits
on top of it. The 999 originals carry no AGPL headers and
are exempt from the header check for exactly that reason.

Formal verification artifacts are intact and preserved, not
discarded: `lean-formalization/skclisp/Skclisp/` (Machine,
Mutation, Equivalence, ProofCertificate, PrimitiveTypes,
Basic — the M01/M02/M03 machine models and 11 equivalence
theorems) and `coq/` (Capability, Dump, Machine, Mutation,
Proofs). Honest limit, from the audit: the Coq/Lean layers
do not compile as a set, and the Rust Lisp crate as declared
does not compile (no cargo on this host; the Rust sources are
preserved, never executed, and Rust is not a runtime
dependency). The ASM digest verifiers are always-pass stubs,
preserved as written.

Other preserved original components, not active computation:
the EmojiScript 15-opcode bytecode dialect
(`src/snapkitty/lisp/emojiscript.cljs`); the LTMS truth
maintenance system in three implementations (Clojure, Prolog,
Haskell) with its five domains (conflict resolution, outdated
detection with exponential decay, ambiguous-concept
disambiguation, the 80-rule maintainability guard, hybrid
symbolic + embedding fallback); the Funtan trust-deed DSL
(`funtan/`); the NASM mutation/digest validators
(`native/`). The worm-injected files under
`orchestrator/shadow/worm/meta-repos/` and `backend/bob/worm/`
are preserved byte-identical as injected content and never
executed.

## What this repository is not

- No frontend. No GitHub Pages. No browser runtime. No
  `index.html`, no `template.html`, no `graph.json`.
- No `curl ... | bash` install. No npm install in the repo.
- No Python at runtime. Python (stdlib only) still runs two
  build-time steps — the OWL lowering (`lower.py`, outside
  the repo) and one exact-string `.wat` patch — and Node
  still runs the zeros rebuild (`olsl/build.mjs`,
  build-time only). Those are being replaced by Janet; they
  are not gone yet. See `BUILD_SEQUENCE.md`.
- No Rust at runtime. Rust sources are preserved originals
  only.
- No TypeScript or AssemblyScript at runtime. They are
  build-time only: the engine is compiled to WASM once and
  runs under wasmtime.
- The runtime needs only wasmtime + Java/Clojure + Janet.

## License

AGPL-3.0-only. See `LICENSE`.
