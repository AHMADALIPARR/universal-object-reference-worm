<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# Zeta Mirror — Headless Computational Engine

The zeta-mirror candidate ontology as a headless computational
engine. No frontend, no browser, no web server, no hosted service.
The CLI is the interface.

```
zeta-mirror.owl
  -> Clojure     graph ingestion, orchestration, scheduling
  -> Lisp        symbolic computation, semantic lowering
  -> AssemblyScript / WASM   typed numerical kernels
  -> JIT         compilation and specialization
  -> CLI         invocation, inspection, verification
```

## The ontology

`zeta-mirror.owl` — 16 candidates (ZM-01..ZM-16), epoch 12,
136 individuals, 1,494 RDF triples. Each candidate links to its
fitness vector, mirror analysis, reported evidence, spectral seed,
classification, domains, assumptions, counterexamples, and oracle
gates. The file is the input; it is never written by the engine.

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
ZM-13, ZM-15. The condensed DAG has 13 components and no cycles.

## The CLI

`./olsl.sh` is the whole interface. It resolves `wasmtime`,
`java`, the Clojure jars, and `dot` from PATH or from
`~/.tools/`. Every command performs its advertised computation.

```sh
./olsl.sh build                      # compile the AS engine, rebuild zeta-zeros.wasm
./olsl.sh ingest zeta-mirror.owl     # read the ontology: triples, candidates, edges
./olsl.sh graph validate             # 10 checks against the ontology
./olsl.sh graph topo                 # deterministic topological order
./olsl.sh graph inspect ZM-02        # the candidate's normalized EDN map
./olsl.sh tensor inspect             # adjacency, fitness, spectral tensors
./olsl.sh tensor export              # tensors as EDN, to olsl/state/tensors.edn
./olsl.sh compile ZM-02              # lower the candidate to IR, type-check it
./olsl.sh run ZM-02                  # run the independent oracle
./olsl.sh verify --all               # the full acceptance chain
./olsl.sh spectral inspect           # the ten zeta zeros from WASM memory
./olsl.sh search --seed zeta --epochs 12
./olsl.sh search --seed sobol --epochs 12
./olsl.sh compare                    # zeta search vs sobol search
./olsl.sh evidence export            # ZM-02 receipt + writeback + evidence graph
./olsl.sh replay                     # verify + both searches, twice, identical
./olsl.sh dot                        # 9 DOT graphs + 9 SVG renders, from runtime state
```

`compile` and `run` exit non-zero for candidates with no lowered
IR program or no implemented oracle — only ZM-02 has either. The
other 15 keep their reported verdict and `NOT_VERIFIED` status;
no verdict is overridden.

## The engine

`olsl/` holds the engine. AssemblyScript owns numerical computation
and typed WASM memory; Clojure owns graph orchestration;
Lisp owns symbolic expressions and oracle instruction semantics.

| File | Purpose |
| --- | --- |
| `engine.ts` | Entry, argv dispatch, the 82-check verification harness |
| `lisp.ts` | The Lisp reader + evaluator (the bridge runtime's confirmed surface) |
| `crt.ts` | The independent i64 CRT oracle for ZM-02 |
| `graph.ts` | Tarjan SCC, condensed DAG, Kahn topo, fitness, Sobol, search, DOT |
| `wasi.ts` | Raw WASI preview1 imports (fd_write, args, proc_exit, clock) |
| `graph-data.ts` | Lowered ontology data (generated, stdlib-only, from the OWL) |
| `lisp-sources.ts` | The five Lisp files verbatim (generated) |
| `zeros-bytes.ts` | The 215-byte zeta-zeros.wasm (generated) |
| `zeta-zeros.lisp` | The spectral seeds: the ten zeta zeros |
| `semantic-ir.lisp` | The typed IR: ten primitives, node constructors |
| `operator-registry.lisp` | Map mathematical symbols to runtime functions |
| `type-checker.lisp` | Validate types, dimensions, operator arity |
| `oracle.lisp` | Evaluate mathematical invariants (CRT, gcd, pairwise-coprime) |
| `owl-reader.clj` | Deserialize RDF triples (JDK DOM, no dependencies) |
| `graph-normalizer.clj` | Convert RDF into immutable EDN structures |
| `dag-scheduler.clj` | Resolve dependency ordering; cycles reported, not hidden |
| `wasm-abi.clj` | The memory layout contract (offsets, page size) |
| `writeback.clj` | Append verified results to the OWL graph |
| `verify.clj` | Execute the Clojure side against the ontology (16 checks) |
| `integrate.clj` | Append a receipt to a copy of the OWL, prove it landed (12 checks) |
| `graph.clj` | The Clojure CLI driver: ingest / validate / topo / inspect |
| `evidence-dot.clj` | The evidence-provenance DOT, from actual runtime state |
| `zeta-zeros.wat` / `zeta-zeros.wasm` | The zeros module (generated, 215 bytes) |
| `build.mjs` | Build `.wat` + `.wasm` from the defparameter (build-time only) |
| `receipt.edn` | The ZM-02 verification receipt (generated by `evidence export`) |

The only JavaScript in the tree is `build.mjs`, a build-time
script. There is no JavaScript at runtime. The runtime is
`wasmtime` + `java` + `clojure` + `dot`.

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
 :assumptions [:pairwise-coprime :bounded-inputs]}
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
the residues equals 1111111110 — checked in the native i64 oracle
and in the Lisp oracle under i64.

### WASM linear memory

The verify module runs with initial memory 32 pages and maximum
256 pages; the full verification workload uses about 8 MiB.
The zeta-zeros module is one 64 KiB page, f64 little-endian.

| Offset | Size | Contents |
| --- | --- | --- |
| 0 | 80 | the zeta zeros: 10 x f64 |
| 4096 | ... | scratch: marshalled arguments (i64 moduli, f64 operands) |
| 8192 | ... | result: one f64, or one i64 receipt code |

The module exports `memory`, `zero(i)` (0-based f64),
`zero-count()` (10), and `seed-gamma(i)` (1-based seed index,
traps outside 1..10). The zeros are built by `olsl/build.mjs`
from the `defparameter` in `olsl/zeta-zeros.lisp` — one source of
truth — and the engine re-parses the data segment and compares all
ten f64s bit-for-bit against the defparameter decimals.

### The search

The spectral search is defined here, not in the ontology. State is
a candidate's fitness F plus its spectral coordinate (gamma,
phase), starting at its seed. Score is

```
score(c) = F_c - 0.5 * (|dGamma| + |dPhase|)
```

Each epoch: perturb survivors by deterministic offsets (seed
`zeta`: offsets from the zeta zeros; seed `sobol`: offsets from a
2-D Sobol sequence), take one gradient-ascent step
(eta = 0.1 / (1 + epoch)), then contract: drop survivors below
the median score. Deterministic; 12 epochs by default.
`search --seed zeta --epochs 12` leaves survivor ZM-01
(best 0.9606); `--seed sobol` leaves ZM-06 (best 0.9484);
the two survivor sets have 0 in common.

## Graphs

`./olsl.sh dot` generates nine DOT graphs from actual runtime
state and renders each to SVG with Graphviz, into `graphs/`:
`dependency_dag`, `scc`, `tensors`, `search_zeta`,
`search_sobol`, `contraction`, `oracle_verdicts`, `jit_flow`,
`evidence`. They are local artifacts, regenerated from the
running engine — not published anywhere.

## Verification

```sh
./olsl.sh verify --all
```

The chain, in order:

1. **AssemblyScript engine** — 82 checks under wasmtime:
   WASM magic/version, one data segment at offset 0, the ten
   zeros bit-for-bit, phase == fractional part of gamma, the
   candidate/seed mapping, CRT native (M factors into 977 983
   991 997, pairwise coprime, product == M, reconstruction ==
   1111111110, direct mod == 1111111110), the five Lisp files
   loading, the 29 original Lisp battery assertions, the 11
   quotation regression checks, overflow / non-coprime /
   zero-modulus / invalid-index / malformed-expression /
   memory-bounds assertions, 13 SCCs (3 pairs + 10 singletons),
   condensed topo covering all 13 components, fitness in range
   with F the 6-decimal rounding of recomputedF, and both
   searches deterministic and contracting.
2. **Structure gate** — AGPL headers on every file that can take
   one (66 headed, 10 data/generated skipped), parens balanced
   in all `.lisp` and `.clj` files, all 29 key files present.
3. **Clojure** — `verify.clj`, 16 checks: 1494 triples, the
   ZM-02 EDN map, the schedule (8 order cleanly, the 3 cycles
   block 8), the WASM bytes, the writeback on a copy (9 triples
   appended, original untouched, copy parses at 1503 triples).
4. **Integration** — `evidence export` + `integrate.clj`,
   12 checks: the AS native oracle verdict -> `receipt.edn`
   (compiler hash, WASM module hash, input hash, result
   1111111110, tolerance 0, verdict PASS) -> writeback on a
   copy, proven by re-reading the copy.

Current results: **82/82, structure PASS, 16/16, 12/12, exit 0.**

Each verification carries the candidate ID, compiler hash, WASM
module hash, input hash, numerical results, tolerance, and
independent verdict. The original verdict remains intact through
verification. Reported verdicts and independently verified
verdicts are kept separate.

## The Lisp quotation fix

Quotation is verified in the AssemblyScript evaluator
(`olsl/lisp.ts`, 11 regression checks inside the 82): `'x`,
`'(1 2 3)`, `'(a (b c))`, `(quote (a b c))`, `''x`, `'()` all
lower to the equivalent explicit `quote` AST, nested expressions
and empty lists preserved, symbolic identity preserved. The
bridge's Rust parser (`backend/lisp-rs/parser.rs`) is preserved
byte-identical as an original file — its dead `parse` path
drops the quoted expression, and that is the original's
behavior, not something this tree rewrites. Quotation is
verified in the AssemblyScript evaluator, not by patching the
original.

## Runtime limits found while building this

- **No floats, no vectors in the Lisp runtime.** Its values are
  nil, bool, i64, string, symbol, cons, closure. The
  `defparameter` with `d0` doubles is the canonical typed
  definition and the single source of truth for the WAT builder,
  but it is not evaluable by the runtime. The f64 zeros live in
  WASM linear memory, and the Lisp side holds the exact decimals
  as strings plus the 1-based seed indices.
- **No dotted pairs.** The parser has no `.` handling, so
  `(a . 1)` is a three-element list, not a pair. The tables use
  two-element lists (`(const 0)`, `(zm-02 2)`).
- **Type tests are `null?` and `atom?` only.** The checker can
  tell a list from an atom but cannot tell an integer from a
  symbol from a string. Fine types (i64 vs f64 vs symbol) are
  enforced in the Clojure EDN and at the WASM ABI, where they
  exist.
- **i64 only, and it held.** The Lisp oracle covers i64-sized
  moduli. The CRT sum reduces mod M at every step, and the
  evidence-sized check passed in the Lisp oracle itself: M
  factors as 977 x 983 x 991 x 997, and `crt-check` on the
  evidence numbers returned true with no overflow.
- **The `.clj` files are executed, not just read.** They use only
  `clojure.core` and the JDK (`javax.xml`). `verify.clj` runs
  them against the ontology (16/16), and `integrate.clj` runs
  the end-to-end writeback (12/12).
- **The three dependency cycles are reported, not hidden**
  (`dag-scheduler.clj`): ZM-01 <-> ZM-06, ZM-03 <-> ZM-08,
  ZM-05 <-> ZM-09.

## Files

The tree holds the complete original bridge repository (999
files, preserved byte-identical — see `original-manifest.txt`
and `original-hashes.txt`; the structure gate verifies all 999
on every `verify --all`) plus the additive engine layer:

| Area | Files | Contents |
| --- | --- | --- |
| original bridge (999 files) | 999 | The full Sovereign Knowledge Engine source: Rust Lisp runtime, ClojureScript, Lisp, Forth, Coq, Lean, Haskell, Perl, Ruby, orchestrator, formalizations, docs, and committed build output — preserved byte-identical, including the worm-injected directories, which are never executed |
| `zeta-mirror.owl` | 1 | The ontology (untouched input) |
| `olsl/` | 29 | The engine: AssemblyScript, Lisp, Clojure, WASM, receipt |
| `clojure/` | 0 | The bridge's own `clojure/` (4 files) is part of the 999 originals |
| `graphs/` | 18 | 9 DOT + 9 SVG, generated from runtime state |
| `olsl.sh`, `build.sh` | 2 | The CLI and the build, at the root |
| `BUILD_SEQUENCE.md` | 1 | The build sequence, with done items checked |
| `ENGINE.md` | 1 | This document (the engine doc; the bridge's own `README.md` is preserved at the root) |
| `SOVEREIGN_KNOWLEDGE_ENGINE.md` | 1 | The bridge's architecture doc |
| `original-manifest.txt`, `original-hashes.txt` | 2 | The 999-file preservation manifests (paths, SHA-256) |

Total: 1,055 files, 102,512 text lines. The 999 originals
carry no AGPL headers — they are preserved byte-identical
under the preservation contract, and the structure gate
exempts them from the header check. AGPL-3.0-only headers
apply to the additive engine files.

## Build sequence

`BUILD_SEQUENCE.md` tracks the build sequence. All nine items
from the semantic-graph-compiler plan are done and verified, and
the headless migration (AssemblyScript engine, CLI, DOT graphs,
quotation verification) is done on top of them. The full
original bridge repository (999 files) was recovered
byte-identical on top of that; the engine is the additive layer,
not a replacement for the originals.

## License

AGPL-3.0-only. See `LICENSE`. Every file that can take a header
carries one: Copyright (C) 2026 AHMADALIPARR,
SPDX-License-Identifier: AGPL-3.0-only.
