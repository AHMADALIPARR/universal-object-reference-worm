<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# Reconciliation inventory — Phase 1 reachability audit

Reference: remote commit `3e951b44` (tree `3c39dd87`, 2,067 blobs),
fetched via the GitHub connector and counted from the returned
tree JSON (2,067 blobs, 2,537 entries).
Audit snapshot: 2026-11-28 05:04 UTC; counts FROZEN at 05:14 UTC.
Local HEAD `50bd20f`. Local disk at snapshot start: 2,145 files
(excluding `.git`) = the 3e951b44 tree + 78 coordinator additions;
at freeze: 1,578 files. The Wave 1 retirements (573 files, staged
by the parent during this audit: 545 `native/`, 16
`backend/lisp-rs/`, 11 `olsl/` + `olsl.sh`) landed mid-audit, and
the K10–K124 coordinator kept adding files throughout (1,575 at
05:11 UTC → 1,578 at 05:14 UTC). Three files landed during the
audit and are inventoried as late arrivals (§3.5):
`kernels/lowering/wasm-run.janet`, `kernels/constraints/proof-cert-codec.janet`
(K118), `kernels/memory/dump-restore.janet` (K115). One transient
file (`kernels/symbolic/dbg-call3.janet`) was observed at ~05:05
UTC and gone by ~05:10 UTC; it has no test, no README row, no git
record — coordinator scratch, not inventoried. `verify.sh`,
`build.sh`, and `tests/test-gate-negative.sh` on disk are NEWER
than their 3e951b44 blobs (rewritten after the push by concurrent
work — see §4 finding 2); where this inventory cites the old
versions it says so explicitly.

Scope: first-party computational files = everything in the active
tree EXCEPT the 999 preserved bridge originals (listed in
`original-manifest.txt`), `proofs/grh-compact/` (807 files, covered
by `audit/grh-corpus-receipt.md`), and `.git`. The 999 are covered
by `audit/inventory.md`, `audit/kernels.md`, `audit/counts.md`, and
`audit/migration-accounting.md`; they are not re-inventoried here
except where a first-party file replaces or depends on one.

Method: read the entry points in full; traced every Janet
`(import ...)`, every `dofile`, every shell invocation, every
`slurp`/file read with grep + reading; computed the transitive
import closure from the entry points with a script; ran
`janet main.janet verify` (25/25, exit 0, this audit); ran the worm
chain verifier directly (123 objects, verified true, exit 0);
executed 14 test files as a spot-check (all match their documented
counts). Did NOT run `pipeline.janet`, `build.sh`, or `verify.sh`
(they write state/ledger/graphs). Zero Python anywhere.

Definitions used here (per the directive):
- ACTIVE: reachable from `main.janet`, `build.sh`, `verify.sh`,
  or `pipeline.janet` through imports, `dofile`, or shell
  invocation. File existence is NOT evidence of integration.
- REQUIRED_DATA: data an ACTIVE file reads at runtime.
- FORMAL_PROOF: Lean/Coq proof artifacts, kept intact.
- VERIFIED_REPLACEMENT: a Janet implementation of a preserved
  original, with its own passing test file (counts in the table).
  Most of these are reachable ONLY from their test files, not
  from any production entry point — that is stated per row.
- HISTORICAL_REFERENCE: a retired implementation or document,
  kept in the tree (or in the preservation branch) as evidence.
- GENERATED_ARTIFACT: a file produced by a build step (committed
  binary, generated data, DOT/SVG output).
- DUPLICATE: the same operation or data implemented twice.
- UNREACHABLE: no production or verification caller.
- UNRESOLVED: no verified replacement, no test, or a known gap.

## 1. Before / after counts

| Measure | Before (3e951b44) | Now (local disk) | Delta |
|---|---|---|---|
| Tracked files (blobs) | 2,067 | 1,578 on disk (freeze 05:14 UTC) | −489 net (−573 retired, +84 added: 83 under `kernels/` + this file) |
| Preserved originals in tree | 999 | 438 | −561 retired (545 native + 16 lisp-rs) |
| GRH corpus files | 807 | 807 | 0 |
| First-party files | 261 | 333 | +72 net (−12 additive retired, +84 added) |
| Janet test files | 79 (78 `test-*.janet` + `janet/test.janet`) | 120 (119 `test-*.janet` + `test.janet`) | +41 |
| Test files invoked by verify.sh | 15 (hardcoded list, 3e951b44) | 120 (discovered at runtime — §4 finding 2, FIXED) | +105 |
| Test files invoked by NOTHING | 64 | 0 | −64 |
| Total test checks claimed | 4,738 (README-table basis; undercounts even then — see note) | 5,100 (see note) | +362 (K112–K114, baselines, oracle, K115, K118 — all outside the README table) |

Note on the checks total: 4,738 = 4,134 (sum of the Checks column
over the 102 rows of `kernels/README.md` — verified by summing the
column) + 186 (K1–K9) + 316 (K112–K114, measured by this audit:
117 + 107 + 92) + 102 (UORW: `test-uorw.janet` 92 +
`test-uorw-chain.janet` 10). That figure OMITS
`search-baselines.janet` (34) and `oracle.janet` (53), which have
no README rows; the full claimed total at freeze is 5,100 =
4,738 + 34 + 53 + 114 (K118 `proof-cert-codec`, landed during the
audit, measured) + 161 (K115 `dump-restore`, landed during the
audit, measured). 15 of the 4,134 are K100 stub-behavior
assertions (the original returns empty vectors; the test asserts
the stub). Spot-checked 14 test files by execution — all match
their documented counts. The full sweep is Phase 3's job; this
audit does not claim all 5,100 pass.

### 1.1 Language inventory, first-party files only

BEFORE (3e951b44, 261 files): janet 169, md 15, dot 11, svg 11,
clj 9, ts 8, c 6, lisp 5, sh 4, wasm 3, wat 3, txt 3, h 3,
jdn 3, owl 2, so 2, (no ext) 1, mjs 1, edn 1, bin 1.

AFTER (local freeze 05:14 UTC, 333 files): janet 252, md 16, dot 11,
svg 11, clj 9, c 6, lisp 5, sh 3, txt 3, jdn 3, h 3, owl 2,
wasm 2, wat 2, so 2, (no ext) 1, edn 1, bin 1. (Sums to 333; the
md count includes this file. The BEFORE inventory was recomputed
from the 3e951b44 tree JSON with the manifest excluded and matches
the figures above exactly; the AFTER inventory was computed the
same way from a disk walk.)

Retired from the first-party set by Wave 1: ts 8 → 0, mjs 1 → 0,
sh 4 → 3 (`olsl.sh` gone), wasm 3 → 2 (`olsl/verify.wasm` gone),
wat 3 → 2 (`olsl/verify.wat` gone). First-party .rs = 0 before and
after (all 63 `.rs` files at 3e951b44 are preserved originals; 45
remain on disk, all 45 in the manifest); first-party .py = 0
(the tree's single `.py` is the K111 original
`skclisp-formal/synthesize_lean.py`, preserved, never run).
No `node_modules/`, no `out/` on disk.

## 2. Call graph

Entry points and what they invoke (read in full):

- `main.janet` imports (main.janet:36-48): `kernels/arithmetic/crt`,
  `kernels/runtime/graph`, `kernels/runtime/search-baselines`,
  `kernels/lowering/owl-lower`, `kernels/lowering/wasm-build`,
  `kernels/symbolic/oracle`, `uorw/uorw`, `uorw/ledger`,
  `uorw/replay`, `./pipeline`, `./dot`, `janet/lisp-machine`,
  `worm/worm_sha256`. Commands: verify, crt, graph, compare,
  lower, wasm, oracle, uorw, pipeline, dot, help.
- `pipeline.janet` imports (pipeline.janet:17-27):
  `kernels/lowering/xml`, `kernels/lowering/wasm-build`,
  `kernels/lowering/owl-lower`, `kernels/symbolic/oracle`,
  `kernels/runtime/graph`, `kernels/runtime/search-baselines`,
  `uorw/uorw`, `uorw/ledger`, `uorw/replay`,
  `uorw/c11/uorw_chain`, `worm/worm_sha256`. Plus
  `(dofile "kernels/data/grh-declarations.janet")` at
  pipeline.janet:124 (inside `index-entry`, once per theorem).
- `dot.janet` imports: `uorw/ledger`, `kernels/lowering/owl-lower`,
  `kernels/symbolic/oracle`, `kernels/runtime/search-baselines`.
  Renders `graphs/pipeline.dot` + `graphs/uorw-chain.dot` (+ SVG
  via the `dot` binary when on PATH).
- `build.sh` invokes (Janet only): `kernels/lowering/owl-lower.janet`
  (emits `kernels/data/graph-data.janet`), `kernels/lowering/wasm-build.janet`
  (emits `kernels/data/zeta-zeros.wasm` + `.wat`),
  `kernels/lowering/test-lowering.janet`. It does NOT compile the
  C11 native modules (`worm/worm_sha256.so`,
  `uorw/c11/uorw_chain.so` are committed binaries with no build
  step in `build.sh`) — see §7, unresolved gap G2.
- `verify.sh` (REWRITTEN after 3e951b44 — local hash `dc330191`,
  18,690 bytes, vs the pushed blob `fe4511ad`, 14,822 bytes)
  invokes: `janet main.janet verify` (stage 1); the structure
  gate (stage 2: preservation via `git worktree add
  preserved/original-bridge`, AGPL header scan, paren scan over
  `olsl/*.lisp` + `olsl/*.clj`, a 47-entry key-file inventory —
  ALL present on disk, 0 missing — `worm/worm.janet verify`,
  DETERMINISTIC test discovery (every `test-*.janet` plus
  `janet/test.janet` found at run time, each run with a 300 s
  timeout, a missing CHECKS line is a FAILURE), a kernel
  inventory derived from the discovered tests (every non-test
  Janet module under `kernels/`, `janet/`, `uorw/` except `data/`
  must be imported by at least one discovered test), and the G01
  dependency-closure check (no executable reference to retired
  paths in `*.janet`/`*.sh`/`*.lisp`/`*.clj`, comments stripped,
  preserved originals excluded)); `janet pipeline.janet`
  (stage 3); `bash tests/test-gate-negative.sh` (stage 4).
  The 3e951b44 version had a 61-entry `want` list (8 retired
  files) and a hardcoded 15-test list — both superseded.

Transitive Janet-import closure from `main.janet` + `pipeline.janet`
+ `dot.janet`: **17 files** (plus `kernels/data/grh-declarations.janet`
via `dofile`, listed below).

```
main.janet, pipeline.janet, dot.janet
  kernels/arithmetic/crt.janet
  kernels/runtime/graph.janet
  kernels/runtime/search-baselines.janet
  kernels/lowering/owl-lower.janet
  kernels/lowering/wasm-build.janet
  kernels/lowering/xml.janet
  kernels/symbolic/oracle.janet
  janet/lisp-machine.janet
  uorw/uorw.janet, uorw/ledger.janet, uorw/replay.janet,
  uorw/canonical.janet, uorw/c11/uorw_chain.janet
  worm/worm_sha256.janet
  (via dofile) kernels/data/grh-declarations.janet
```

**113 impl files are UNREACHABLE from any production entry point**
(132 impl files at freeze: 252 `.janet` − 120 test files; 19
reachable — the 17 below + `grh-declarations.janet` via `dofile`
+ `worm/worm.janet` via the gate). They are reachable only from
their own test files (and, for a few, from each other — e.g.
`kernels/symbolic/lisp-machine-compose.janet` imports
`lisp-machine-rs`, `lisp-word`, `memory/lisp-heap`,
`memory/world-dump`, `memory/forge-registry`,
`memory/forge-engine`, `symbolic/holyc-interp`; `kernels/runtime/soulvm-runtime.janet`
imports `memory/capability-system`; `kernels/algebra/trs-ruby.janet`
imports `memory/world-serializer`, `symbolic/relational-pipeline`).
That secondary web never connects to `main.janet` / `pipeline.janet` /
`dot.janet`. The K10–K124 kernels are therefore a verified
replacement LIBRARY, not an integrated runtime: their only
integration point is their test suite. `verify.sh` now discovers
and runs every test file (rewritten after 3e951b44 — §4, finding
2), and its step 5b additionally requires each module to be
imported by at least one test — test-coverage, not production
reachability.

Shell-level reachability beyond the Janet closure:
- `worm/worm.janet` — invoked by `verify.sh` stage 2 (structure
  gate, UORW sub-step) only.
- `tests/test-gate-negative.sh` — invoked by `verify.sh` stage 4
  only. REWRITTEN after 3e951b44: it now copies the repo INCLUDING
  `.git` to a scratch dir and runs `./verify.sh --gate-only`
  there (6 tests: unbalanced parens, missing key file, corrupted
  UORW, missing AGPL header, corrupted original, failing test
  file). The 3e951b44 version targeted `./olsl.sh verify --all`
  and its test 5 (delete `backend/lisp-rs/parser.rs`) was vacuous.
- All 120 test files, discovered by `verify.sh` stage 2 step 5
  at run time, each importing its impl module (that is how K1–K9,
  CRT, graph, lowering, oracle, search-baselines, and the UORW
  core are test-reachable).
- `uorw/c11/test-chain.c` — invoked by NOTHING (no Makefile, no
  runner references it anywhere in the tree).
- `kernels/lowering/wasm-run.janet` — imported by NOTHING (landed
  during the audit; see §4 finding 5). It is a standalone CLI
  (`janet wasm-run.janet [wasm-path] [lisp-path]`).

## 3. Classification tables

Symbol-level note: every file below is classified. Computational
symbols (functions/entry points) are classified at module
granularity: the exported API of each module shares its module's
class, with the key exported symbols named for the ACTIVE modules
(the ones that matter for integration). Per-function symbol
inventory for the preserved originals lives in
`audit/migration-accounting.md` (501 rows); per-kernel contracts
and deviations live in `kernels/README.md`. A full per-`defn`
table for 100+ library modules would duplicate those files
without adding evidence.

### 3.1 Entry points and the ACTIVE core (17 modules + data)

| File | Class | Evidence |
|---|---|---|
| `main.janet` | ACTIVE | CLI dispatch (main.janet:36-48 imports; `main` at end). Commands verify/crt/graph/compare/lower/wasm/oracle/uorw/pipeline/dot/help. `janet main.janet verify` run by this audit: 25/25 PASS, exit 0. |
| `pipeline.janet` | ACTIVE | Invoked by `verify.sh` stage 3 and `main.janet pipeline`. Stages CORPUS→INDEX→OWL→LISP→WASM→ORACLE→UORW→REPLAY. See §4 findings 1, 3, 4, 5, 6 — it is ACTIVE and DEFECTIVE (not run by this audit). |
| `dot.janet` | ACTIVE | Invoked by `main.janet dot`. Reads live artifacts (ledger, lowering, oracle, baselines) and writes `graphs/pipeline.dot`, `graphs/uorw-chain.dot` (+ SVG). |
| `build.sh` | ACTIVE | The only maintained build entry point. Janet-only, 3 steps (§2). Header comment is stale in one line: it says the `native/build*.sh` scripts "under native/ are preserved originals" — `native/` no longer exists in the working tree (preserved on the branch, not under `native/`). |
| `verify.sh` | ACTIVE (REWRITTEN after 3e951b44) | The only maintained verification entry point. The on-disk file (hash `dc330191`, 18,690 bytes) differs from the pushed blob (`fe4511ad`, 14,822 bytes): 47-entry key-file inventory, ALL present on disk (0 missing); 4 stages (header lists them correctly); deterministic test discovery (all 120 test files, step 5); kernel inventory from discovered tests (step 5b); G01 dependency closure (step 6). The 3e951b44 version's 61-entry `want` list (8 retired files) and hardcoded 15-test list are superseded — see §4 finding 2. |
| `tests/test-gate-negative.sh` | ACTIVE (REWRITTEN after 3e951b44) | Invoked by `verify.sh` stage 4. Copies the repo INCLUDING `.git` to a scratch dir and runs `./verify.sh --gate-only` there. 6 tests (unbalanced parens, missing key file, corrupted UORW, missing AGPL header, corrupted original, failing test file). The 3e951b44 version targeted `./olsl.sh verify --all` and its test 5 was vacuous. |
| `kernels/arithmetic/crt.janet` | ACTIVE / VERIFIED_REPLACEMENT | Imported by `main.janet`, `pipeline.janet` (via oracle), `oracle.janet`. Replaces `olsl/crt.ts`. Test `test-crt.janet` 35/35 (README). Key symbols: `crt-reconstruct`, `crt-check`, `mod-pos`, `gcd`, `egcd`, `mod-inv`, `factor`, `direct-mod`, `zm02-a/b/m`, `moduli`. |
| `kernels/runtime/graph.janet` | ACTIVE / VERIFIED_REPLACEMENT | Imported by `main.janet`, `pipeline.janet`, `search-baselines.janet`. Replaces `olsl/graph.ts`. Test `test-graph.janet` 87/87. Key symbols: `scc`, `condensed-dag`, `topo-order`, `search`, `fitness-in-range`, `fitness-matches-recomputed`, `residuals-zero`. Note: its ontology tables are hardcoded copies of `olsl/graph-data.ts` values (see DUPLICATE D8). |
| `kernels/runtime/search-baselines.janet` | ACTIVE / VERIFIED_REPLACEMENT | Imported by `main.janet`, `pipeline.janet`, `dot.janet`. Test `test-search-baselines.janet` 34/34. Key symbols: `search-random`, `search-unperturbed`, `compare-all`, `baseline-report`. NOT in `kernels/README.md` (built by the baselines subagent, documented in the integration work). `:mode :perturbation-ranking` present (labeling fix, §4 finding 7). |
| `kernels/lowering/xml.janet` | ACTIVE / VERIFIED_REPLACEMENT | Imported by `owl-lower.janet`, `pipeline.janet`. Recursive-descent XML parser. Covered by `test-lowering.janet` 40/40 (shared with owl-lower + wasm-build). |
| `kernels/lowering/owl-lower.janet` | ACTIVE / VERIFIED_REPLACEMENT | Imported by `main.janet`, `pipeline.janet`, `dot.janet`, `build.sh`. Replaces `lower.py`. Covered by `test-lowering.janet` 40/40. |
| `kernels/lowering/wasm-build.janet` | ACTIVE / VERIFIED_REPLACEMENT | Imported by `main.janet`, `pipeline.janet`, `build.sh`. Replaces `olsl/build.mjs`. Covered by `test-lowering.janet` 40/40. Reads `olsl/zeta-zeros.lisp`. Emits byte-identical 215-byte module (sha256 `79387f5e…`). |
| `kernels/symbolic/oracle.janet` | ACTIVE / VERIFIED_REPLACEMENT | Imported by `main.janet`, `pipeline.janet`, `dot.janet`. Test `test-oracle.janet` 53/53. NOT in `kernels/README.md` (built by the oracle subagent). Source-level symbolic index ONLY — header lines 7-66 state L1–L6; `require-kernel-proof!` (line 689) FAILS by design; `:kernel-verified` unreachable by design (§4 finding 8, resolved in source). Key symbols: `oracle-load`, `oracle-retrieve`, `oracle-dependencies`, `oracle-typecheck`, `oracle-verify`, `oracle-axioms`, `oracle-seal`, `oracle-eval-form`. |
| `janet/lisp-machine.janet` | ACTIVE / VERIFIED_REPLACEMENT (K1) | Imported by `main.janet`, `oracle.janet`. Replaces `clojure/ahmad_lisp_machine.clj`. Covered by `janet/test.janet` 37/37 (K1's share of the 186). Key symbols: `make-machine`, `machine-eval!`, `word-str`. |
| `uorw/canonical.janet` | ACTIVE | Imported by `uorw.janet`, `ledger.janet`, `replay.janet`. Canonical payload serialization + `payload-digest`. Covered by `test-uorw.janet` 92/92 (shared). |
| `uorw/uorw.janet` | ACTIVE | Imported by `main.janet`, `pipeline.janet`, `ledger.janet`, `replay.janet`. 113-byte envelope, `make-record`, `genesis-record`, `verify-record`, `set-entry-hash-fn!`. Covered by `test-uorw.janet` 92/92. |
| `uorw/ledger.janet` | ACTIVE | Imported by `main.janet`, `pipeline.janet`, `dot.janet`, `replay.janet`. `init-ledger` refuses to overwrite an existing `chain.bin` (ledger.janet, `init-ledger`); `append-record` derives prev from the current head. Covered by `test-uorw.janet` 92/92. Gap: `append-record` does not verify the chain before appending (see §7 G3). |
| `uorw/replay.janet` | ACTIVE | Imported by `main.janet`, `pipeline.janet`. `replay` recomputes payload-hash + entry-hash + prev links only — hash-chain integrity, NOT mathematical recomputation (§4 finding 6). Covered by `test-uorw.janet` 92/92. |
| `uorw/c11/uorw_chain.janet` | ACTIVE | Janet binding for the C11 entry hash. Imported by `pipeline.janet` (as `c11`, set as the entry-hash authority). Covered by `test-uorw-chain.janet` 10/10 (measured by this audit). |
| `worm/worm_sha256.janet` | ACTIVE | The Janet module re-exporting the native `(sha256 ...)` binding. Imported by ~30 Janet files (main, pipeline, oracle, crt-adjacent kernels, uorw/*, worm.janet). The `.so` it loads is a committed binary (see §7 G2). |
| `kernels/data/grh-declarations.janet` | REQUIRED_DATA | 10,957 declarations, 3,471,100 bytes, sha256 `258912ef…`. Loaded via `dofile` by `oracle.janet:328` and `pipeline.janet:124`. Source-level index only. |
| `kernels/data/graph-data.janet` | GENERATED_ARTIFACT / UNREACHABLE | Emitted by `build.sh` step 1. NOTHING in the codebase imports or `dofile`s it (grep for `graph-data` across `*.janet` finds only comments naming `olsl/graph-data.ts`). Its values are duplicated inline in `kernels/runtime/graph.janet` (DUPLICATE D8). |
| `kernels/data/zeta-zeros.wasm` | REQUIRED_DATA / GENERATED_ARTIFACT | 215 bytes, sha256 `79387f5e…`, byte-identical to `olsl/zeta-zeros.wasm`. Emitted by `build.sh` step 2; the hash is asserted by `main.janet verify` and `pipeline.janet` stage-wasm. |
| `kernels/data/zeta-zeros.wat` | GENERATED_ARTIFACT | Emitted alongside the `.wasm` by `build.sh` step 2. Read by nothing at runtime. |
| `zeta-mirror.owl` | REQUIRED_DATA | 1,494 triples (measured by the Clojure reader at build time; the Janet pipeline does NOT measure it — §4 finding 4). Read by `owl-lower.janet` and the pipeline OWL stage. |
| `proofs/grh-oracle.owl` | REQUIRED_DATA | 27 descriptions, 8 classes, 19 individuals. Read by `pipeline.janet` stage-owl via `xml/parse-file`. |
| `olsl/zeta-zeros.lisp` | REQUIRED_DATA | The defparameter with the 10 zeta zeros. Read by `main.janet` (×2), `pipeline.janet`, `wasm-build.janet`. The only `olsl/` file any production code reads. |
| `original-manifest.txt`, `original-hashes.txt` | REQUIRED_DATA | Preservation inputs: 999 paths + SHA-256. Read by `verify.sh` step 0. |
| `LICENSE` | REQUIRED_DATA | Canonical AGPLv3, 661 lines. |

### 3.2 `janet/` — K1–K9 (VERIFIED_REPLACEMENT, test-backed)

All nine are `VERIFIED_REPLACEMENT` with passing tests (186 checks
total, per `janet/README.md`). Only `lisp-machine.janet` is
production-reachable (ACTIVE, §3.1); the other eight are reachable
only from their test files.

| File | Kernel | Original | Test | Checks | Class |
|---|---|---|---|---|---|
| `lisp-machine.janet` | K1 Lisp machine evaluator | `clojure/ahmad_lisp_machine.clj` | `test.janet` | 37/37 | ACTIVE |
| `resonance.janet` | K2 Fibonacci φ-power / TRS | `clojure/sovereign/resonance.clj` | `test-resonance.janet` | 36/36 | VERIFIED_REPLACEMENT |
| `chunking.janet` | K3 paragraph-aware chunker | `src/doomsun/solarium/chunking.cljs` | `test-chunking.janet` | 13/13 | VERIFIED_REPLACEMENT |
| `dedup.janet` | K4 chunk overlap dedup | `src/doomsun/solarium/dashboard/views/documents.cljs` + `.../views/random.cljs` (identical pair, consolidated) | `test-dedup.janet` | 17/17 | VERIFIED_REPLACEMENT |
| `sha1.janet` + `uuid-v5.janet` | K5 SHA-1 + UUID-v5-style IDs | `src/doomsun/solarium/util.cljs` (`uuid-v5`) | `test-sha1.janet` | 16/16 | VERIFIED_REPLACEMENT |
| `sha256-digest.janet` | K6 SHA-256 digest helpers | `src/snapkitty/lisp/mcp/util.cljs`, `.../dump/serializer.cljs`, `.../dump/restore.cljs` | `test-sha256.janet` | 10/10 | VERIFIED_REPLACEMENT |
| `embedding.janet` | K7 mean-pool + L2-normalize | `src/doomsun/solarium/embedding/pipeline.cljs`, `model.cljs` | `test-embedding.janet` | 19/19 | VERIFIED_REPLACEMENT |
| `onnx-embedding.janet` | K8 ONNX MiniLM embedding | `src/snapkitty/lisp/knowledge/embedding.cljs` | `test-onnx-embedding.janet` | 13/13 | VERIFIED_REPLACEMENT |
| `qdrant-search.janet` | K9 Qdrant cosine vector search | `src/snapkitty/lisp/knowledge/qdrant.cljs`, `src/doomsun/solarium/qdrant/points.cljs` | `test-qdrant-search.janet` | 25/25 | VERIFIED_REPLACEMENT |
| `test.janet` | K1 test runner | — | — | 37 (part of the 186) | Test (invoked by verify.sh) |
| `janet/README.md` | — | — | — | — | Docs |

### 3.3 `uorw/` and `worm/` — chains and native modules

| File | Class | Evidence |
|---|---|---|
| `uorw/c11/chain.c`, `chain.h` | ACTIVE | The 113-byte envelope (`uorw_entry_hash`), per spec. Compiled into `uorw_chain.so`. C tests 17/17 (per the builder's report; `test-chain.c` itself is UNREACHABLE — no runner invokes it). |
| `uorw/c11/uorw_chain.c` | ACTIVE | Janet binding `(uorw-entry-hash …)`, `(uorw-chain-id)`, `(uorw-envelope-size)`. Compiled into `uorw_chain.so`. |
| `uorw/c11/sha256.c`, `sha256.h` | DUPLICATE | Byte-identical copies of `worm/sha256.c` / `worm/sha256.h` (stated in `chain.h`). |
| `uorw/c11/test-chain.c` | UNREACHABLE | C test for `chain.c`. Zero references anywhere in the tree (grep for `test-chain` finds only its own file). No Makefile, no CI, no runner invokes it. |
| `uorw/c11/test-uorw-chain.janet` | VERIFIED_REPLACEMENT (test) | 10/10 PASS, measured by this audit. Discovered and run by `verify.sh` stage 2 step 5 like every test file (the rewritten gate — §4 finding 2). |
| `uorw/c11/uorw_chain.so` | GENERATED_ARTIFACT / ACTIVE | Compiled binary (16,864 bytes), committed. Loaded by `pipeline.janet` via the `uorw_chain` import. No build step in `build.sh` (§7 G2). |
| `uorw/ledger/chain.bin` | GENERATED_ARTIFACT / REQUIRED_DATA | The production v1 ledger: 19 records, 8,604 bytes, head `5acc416a20072dc0c47a41bf821497fdde655ccdd9b488c5ca7ec1680ed8133f`. Rebuilt (deleted + recreated) by every `pipeline.janet` run — §4 finding 1. |
| `uorw/ledger/checkpoints/5acc416a….jdn` | GENERATED_ARTIFACT | The checkpoint for the 19-record head. |
| `uorw/ledger/objects/` | (empty dir) | Reserved for artifact payloads; never used; 0 files. |
| `uorw/tests/test-uorw.janet` | VERIFIED_REPLACEMENT (test) | 92/92, measured by this audit (matches README). Invoked by `verify.sh` step 5. |
| `worm/worm.janet` | ACTIVE (gate-invoked) | The old-chain (123-object) verifier. Invoked ONLY by `verify.sh` stage 2 (structure gate, UORW sub-step) (`cd worm && janet worm.janet verify .. uorw.jdn`). Its quarantine list names `native/target/`, `native/build/`, `backend/bob/` — `native/` no longer exists; the sealed chain still verifies because no sealed object lived under `native/` or `backend/lisp-rs/` (sealed extensions exclude `.rs`). Verified by this audit: 123 objects, verified true, exit 0. |
| `worm/sha256.c`, `sha256.h`, `worm_sha256.c` | ACTIVE | FIPS 180-4 SHA-256 + the Janet binding. Source of `worm_sha256.so`. No build step in `build.sh` (§7 G2). |
| `worm/worm_sha256.so` | GENERATED_ARTIFACT / ACTIVE | Compiled binary, committed. Loaded by ~30 Janet files. No build step in `build.sh`. |
| `worm/uorw.jdn` | REQUIRED_DATA | The sealed 123-object chain (118 originals + 5 OLSL `.lisp` files), head `5eb9b447…`. 0 of 123 objects missing from disk after Wave 1 (measured). Verified true by this audit. |
| `worm/ledger.jdn` | HISTORICAL_REFERENCE | The earlier 173-file chain, kept as a historical artifact. |
| `worm/manifest.txt` | HISTORICAL_REFERENCE | The 173-file manifest for `ledger.jdn`. |
| `worm/README.md` | Docs | Documents the UORW spec + the 42-leak quarantine correction. |

### 3.4 `olsl/` — what remains after Wave 1 (18 files)

Only `zeta-zeros.lisp` is read by production code. Everything else
is read only by `verify.sh`'s paren gate / inventory, or by nothing.

| File | Class | Evidence |
|---|---|---|
| `zeta-zeros.lisp` | REQUIRED_DATA | §3.1. |
| `zeta-zeros.wasm`, `zeta-zeros.wat` | GENERATED_ARTIFACT / DUPLICATE | Byte-identical to `kernels/data/zeta-zeros.wasm` / `.wat` (sha256 `79387f5e…`). Nothing reads the `olsl/` copies now that `build.mjs` is gone. |
| `receipt.edn` | GENERATED_ARTIFACT / UNREACHABLE | The ZM-02 receipt from retired `olsl.sh evidence export`. Referenced only in docs (`BUILD_SEQUENCE.md`, `ENGINE.md`, `SOVEREIGN_KNOWLEDGE_ENGINE.md`, `olsl/README.md`). No code reads it. |
| `semantic-ir.lisp`, `operator-registry.lisp`, `type-checker.lisp`, `oracle.lisp` | HISTORICAL_REFERENCE | The semantic IR + Lisp sources of the retired AS engine. Read only by `verify.sh`'s paren gate. The Janet `lisp-machine` does not load them. |
| `owl-reader.clj`, `graph-normalizer.clj`, `dag-scheduler.clj`, `wasm-abi.clj`, `writeback.clj`, `verify.clj`, `integrate.clj`, `graph.clj`, `evidence-dot.clj` | HISTORICAL_REFERENCE | The Clojure modules of the retired engine/CLI. Read only by `verify.sh`'s paren gate (+ `integrate.clj`/`graph.clj`/`evidence-dot.clj` are in the inventory list). No production caller. |
| `olsl/README.md` | Docs (HISTORICAL_REFERENCE) | Documents the retired AS/Clojure engine and `olsl.sh` commands. |

### 3.5 `kernels/` — K10–K124 (VERIFIED_REPLACEMENT, test-backed)

Every row below is `VERIFIED_REPLACEMENT` unless noted: a Janet
implementation of the named original, with its own test file and
the check count from `kernels/README.md` (coordinator-reported;
spot-checked by this audit on 12 files, all match) or measured by
this audit where marked. NONE of these is reachable from a
production entry point (§2); their only integration is their test
file, which `verify.sh` stage 2 step 5 now discovers and runs
(rewritten after 3e951b44 — §4 finding 2), and step 5b requires
each module to be imported by at least one test. The per-kernel
originals, contracts, and deviations are in `kernels/README.md`;
the per-symbol original inventory is in
`audit/migration-accounting.md`.

| Kernel | Janet file | Test file | Checks |
|---|---|---|---|
| K10 rate limiter | `runtime/rate-limiter.janet` | `test-rate-limiter.janet` | 21/21 |
| K11 search dedup | `runtime/search-dedup.janet` | `test-search-dedup.janet` | 20/20 |
| K12 tags | `transforms/tags.janet` | `test-tags.janet` | 22/22 |
| K13 analytics | `runtime/analytics.janet` | `test-analytics.janet` | 15/15 |
| K14 hiccup | `transforms/hiccup.janet` | `test-hiccup.janet` | 28/28 |
| K15 SSE | `runtime/sse.janet` | `test-sse.janet` | 29/29 |
| K16 S-expr reader | `symbolic/sexp-reader.janet` | `test-sexp-reader.janet` | 33/33 |
| K17 form compiler | `transforms/form-compiler.janet` | `test-form-compiler.janet` | 19/19 |
| K18 EmojiScript lexer | `symbolic/emojiscript-lexer.janet` | `test-emojiscript-lexer.janet` | 40/40 |
| K19 EmojiScript VM | `symbolic/emojiscript-vm.janet` | `test-emojiscript-vm.janet` | 50/50 |
| K20 capability downgrade | `symbolic/capability-downgrade.janet` | `test-capability-downgrade.janet` | 15/15 |
| K21 world serializer | `memory/world-serializer.janet` | `test-world-serializer.janet` | 44/44 |
| K22 world restore | `memory/world-restore.janet` | `test-world-restore.janet` | 31/31 |
| K23 explicit state | `memory/explicit-state.janet` | `test-explicit-state.janet` | 29/29 |
| K24 mutation journal | `memory/mutation-journal.janet` | `test-mutation-journal.janet` | 26/26 |
| K25 patch validator | `memory/patch-validator.janet` | `test-patch-validator.janet` | 21/21 |
| K26 replay/rollback | `memory/replay.janet` | `test-replay.janet` | 16/16 |
| K27 native mutation gate | `memory/native-mutation-gate.janet` | `test-native-mutation-gate.janet` | 48/48 |
| K28 WASM crypto bridge | `memory/wasm-crypto-bridge.janet` | `test-wasm-crypto-bridge.janet` | 30/30 |
| K29 proof cert | `constraints/proof-cert.janet` | `test-proof-cert.janet` | 54/54 |
| K30 JIT ledger | `constraints/jit-ledger.janet` | `test-jit-ledger.janet` | 95/95 |
| K31 LTMS conflict | `constraints/ltms-conflict.janet` | `test-ltms-conflict.janet` | 25/25 |
| K32 LTMS decay | `constraints/ltms-decay.janet` | `test-ltms-decay.janet` | 27/27 |
| K33 LTMS subsumption | `constraints/ltms-subsumption.janet` | `test-ltms-subsumption.janet` | 27/27 |
| K34 LTMS rule limit | `constraints/ltms-rule-limit.janet` | `test-ltms-rule-limit.janet` | 41/41 |
| K35 REPL dispatch | `runtime/repl-dispatch.janet` | `test-repl-dispatch.janet` | 48/48 |
| K36 MCP dispatch | `runtime/mcp-dispatch.janet` | `test-mcp-dispatch.janet` | 50/50 |
| K37 UUID v4 | `runtime/uuid-gen.janet` | `test-uuid-gen.janet` | 24/24 |
| K38 emoji bench | `runtime/emoji-bench.janet` | `test-emoji-bench.janet` | 24/24 |
| K39 gravity score | `arithmetic/gravity-score.janet` | `test-gravity-score.janet` | 35/35 |
| K40 djb2 | `arithmetic/djb2.janet` | `test-djb2.janet` | 16/16 |
| K41 worm seal | `arithmetic/worm-seal.janet` | `test-worm-seal.janet` | 37/37 |
| K42 Forth VM | `symbolic/forth-vm.janet` | `test-forth-vm.janet` | 63/63 |
| K43 deed S-expr | `symbolic/deed-sexp.janet` | `test-deed-sexp.janet` | 45/45 |
| K44 deed validation | `algebra/deed-validation.janet` | `test-deed-validation.janet` | 63/63 |
| K45 WebSocket codec | `runtime/websocket-codec.janet` | `test-websocket-codec.janet` | 46/46 |
| K46 EmojiScript VM (orch) | `symbolic/emojiscript-vm-orch.janet` | `test-emojiscript-vm-orch.janet` | 56/56 |
| K47 Ed25519 watermark | `arithmetic/ed25519-watermark.janet` | `test-ed25519-watermark.janet` | 48/48 |
| K48 ICP drift | `runtime/icp-drift.janet` | `test-icp-drift.janet` | 25/25 |
| K49 Prolog gravity | `arithmetic/prolog-gravity.janet` | `test-prolog-gravity.janet` | 65/65 |
| K50 repo metrics | `runtime/repo-metrics.janet` | `test-repo-metrics.janet` | 43/43 |
| K51 Lisp machine (Rust) | `symbolic/lisp-machine-rs.janet` | `test-lisp-machine-rs.janet` | 107/107 |
| K52 Lisp parser (Rust) | `symbolic/lisp-parser-rs.janet` | `test-lisp-parser-rs.janet` | 59/59 |
| K53 Lisp heap | `memory/lisp-heap.janet` | `test-lisp-heap.janet` | 40/40 |
| K54 Lisp word/env | `symbolic/lisp-word.janet` | `test-lisp-word.janet` | 49/49 |
| K55 world dump | `memory/world-dump.janet` | `test-world-dump.janet` | 42/42 |
| K56 FORGE registry | `memory/forge-registry.janet` | `test-forge-registry.janet` | 27/27 |
| K57 FORGE engine | `memory/forge-engine.janet` | `test-forge-engine.janet` | 78/78 |
| K58 HolyC interp | `symbolic/holyc-interp.janet` | `test-holyc-interp.janet` | 42/42 |
| K59 miniKanren | `symbolic/minikanren.janet` | `test-minikanren.janet` | 76/76 |
| K60 relational pipeline | `symbolic/relational-pipeline.janet` | `test-relational-pipeline.janet` | 143/143 |
| K61 tree-invert | `symbolic/tree-invert.janet` | `test-tree-invert.janet` | 41/41 |
| K62 TRS/Ruby | `algebra/trs-ruby.janet` | `test-trs-ruby.janet` | 88/88 |
| K63 JIT gateway | `runtime/jit-gateway.janet` | `test-jit-gateway.janet` | 18/18 |
| K64 GitLab WORM chain | `arithmetic/gitlab-worm-chain.janet` | `test-gitlab-worm-chain.janet` | 31/31 |
| K65 GitLab webhook | `runtime/gitlab-webhook.janet` | `test-gitlab-webhook.janet` | 68/68 |
| K66 JS Lisp evaluator | `symbolic/lisp-bridge-js.janet` | `test-lisp-bridge-js.janet` | 94/94 |
| K67 Lisp REPL | `symbolic/lisp-repl.janet` | `test-lisp-repl.janet` | 25/25 |
| K68–K70 worm runtime | — (EXCLUDED, never translated) | — | — |
| K71 tag refinement | `transforms/tag-refinement.janet` | `test-tag-refinement.janet` | 93/93 |
| K72 LiquidHaskell | `algebra/liquid-haskell.janet` | `test-liquid-haskell.janet` | 70/70 |
| K73 machine handshake | `memory/machine-handshake.janet` | `test-machine-handshake.janet` | 30/30 |
| K74 semantic passes | `runtime/semantic-passes.janet` | `test-semantic-passes.janet` | 34/34 |
| K75 claimguard | `transforms/claimguard.janet` | `test-claimguard.janet` | 33/33 |
| K76 Bifrost policy | `constraints/bifrost-policy.janet` | `test-bifrost-policy.janet` | 89/89 |
| K77 Bifrost audit | `constraints/bifrost-audit.janet` | `test-bifrost-audit.janet` | 86/86 |
| K78 JIT compile policy | `constraints/jit-compile-policy.janet` | `test-jit-compile-policy.janet` | 43/43 |
| K79 context hydrator | `runtime/context-hydrator.janet` | `test-context-hydrator.janet` | 27/27 |
| K80 dialect compilers | `runtime/dialect-compilers.janet` | `test-dialect-compilers.janet` | 78/78 |
| K81 LispMachine compose | `symbolic/lisp-machine-compose.janet` | `test-lisp-machine-compose.janet` | 44/44 |
| K82 buddy allocator | `memory/buddy-alloc.janet` | `test-buddy-alloc.janet` | 46/46 |
| K83 soul agent + bus | `runtime/soul-agent.janet` | `test-soul-agent.janet` | 34/34 |
| K84 soul narrator | `runtime/soul-narrator.janet` | `test-soul-narrator.janet` | 19/19 |
| K85 SoulVM runtime | `runtime/soulvm-runtime.janet` | `test-soulvm-runtime.janet` | 70/70 |
| K86 Immix GC | `memory/immix-gc.janet` | `test-immix-gc.janet` | 33/33 |
| K87 capability system | `memory/capability-system.janet` | `test-capability-system.janet` | 51/51 |
| K88 BLAKE3 | `arithmetic/blake3.janet` | `test-blake3.janet` | 26/26 |
| K89 BLAKE3 verify (WASM) | `arithmetic/blake3-verify.janet` | `test-blake3-verify.janet` | 11/11 |
| K90 BLAKE3 verify (NASM stub) | `arithmetic/blake3-verify-stub.janet` | `test-blake3-verify-stub.janet` | 13/13 |
| K91 BLAKE3 verify (NASM prod) | `arithmetic/blake3-verify-prod.janet` | `test-blake3-verify-prod.janet` | 14/14 |
| K92 Ed25519 verify | `arithmetic/ed25519-verify.janet` | `test-ed25519-verify.janet` | 21/21 |
| K93 Ed25519 verify (stub) | `arithmetic/ed25519-verify-stub.janet` | `test-ed25519-verify-stub.janet` | 13/13 |
| K94 Ed25519 verify (prod) | `arithmetic/ed25519-verify-prod.janet` | `test-ed25519-verify-prod.janet` | 14/14 |
| K95 mutation gate (WASM) | `arithmetic/validate-mutation.janet` | `test-validate-mutation.janet` | 20/20 |
| K96 mutation gate (NASM) | `memory/mutation-validate-gate.janet` | `test-mutation-validate-gate.janet` | 18/18 |
| K97 generation monotonicity | `memory/generation-monotonic.janet` | `test-generation-monotonic.janet` | 10/10 |
| K98 proof cert (WASM) | `arithmetic/proof-cert-wasm.janet` | `test-proof-cert-wasm.janet` | 28/28 |
| K99 EmojiScript IR | `arithmetic/emojiscript-ir.janet` | `test-emojiscript-ir.janet` | 29/29 |
| K100 EmojiScript codegen | `arithmetic/emojiscript-codegen.janet` | `test-emojiscript-codegen.janet` | 15/15 — UNRESOLVED (EXCLUDED-STUB: all three original codegen entry points return `Ok(vec![])`, verified in `cranelift-backend.rs:224-228, :239-243, :254-258`; the Janet port reproduces the stub, so the "test" asserts stub behavior, not computation) |
| K101 WASM init | `arithmetic/init-wasm.janet` | `test-init-wasm.janet` | 6/6 |
| K102 Node binding wrappers | `arithmetic/binding-wrappers.janet` | `test-binding-wrappers.janet` | 32/32 |
| K103 SGML grove | `symbolic/sgml-grove.janet` | `test-sgml-grove.janet` | 39/39 |
| K104 miniKanren unify | `symbolic/minikanren-unify.janet` | `test-minikanren-unify.janet` | 51/51 |
| K105 DSSSL synthesis | `transforms/dsssl-synthesis.janet` | `test-dsssl-synthesis.janet` | 39/39 |
| K106 DSSSL rules | `transforms/dsssl-rules.janet` | `test-dsssl-rules.janet` | 31/31 |
| K107 append synthesis | `transforms/append-synthesis.janet` | `test-append-synthesis.janet` | 39/39 |
| K108 receipt signing | `lowering/receipt-signing.janet` | `test-receipt-signing.janet` | 33/33 |
| K109 receipt verification | `lowering/receipt-verification.janet` | `test-receipt-verification.janet` | 15/15 |
| K110 partition numbers | `arithmetic/partition-numbers.janet` | `test-partition-numbers.janet` | 29/29 |
| K111 Lean synthesizer | `lowering/lean-synthesizer.janet` | `test-lean-synthesizer.janet` | 24/24 |
| K112 step dispatch | `symbolic/lisp-step-dispatch.janet` | `test-lisp-step-dispatch.janet` | 117/117 — MEASURED by this audit. NOT in `kernels/README.md`; `audit/migration-accounting.md` still says PENDING. |
| K113 mutation gate + journal | `memory/mutation-gate-journal.janet` | `test-mutation-gate-journal.janet` | 107/107 — MEASURED by this audit. NOT in `kernels/README.md`; accounting still says PENDING. |
| K114 world construction | `memory/world-construction.janet` | `test-world-construction.janet` | 92/92 — MEASURED by this audit. NOT in `kernels/README.md`; accounting still says PENDING. |
| K115 dump/restore | `memory/dump-restore.janet` (850 lines, LANDED DURING THE AUDIT — dedicated K115 module, 161/161 MEASURED by this audit) + `memory/world-serializer.janet`, `memory/world-restore.janet` (K21/K22, per the README's original mapping) | `test-dump-restore.janet` (+ `test-world-serializer.janet`, `test-world-restore.janet`) | 161/161 + 44/44 + 31/31 |
| K116, K117, K123 | Lean / Coq formal artifacts | KEEP INTACT — not translated | — |
| K118 proof-cert codec | `constraints/proof-cert-codec.janet` (429 lines, LANDED DURING THE AUDIT — 157-byte binary format, 114/114 MEASURED by this audit) | `test-proof-cert-codec.janet` | 114/114 — MEASURED by this audit. NOT in `kernels/README.md`; `audit/migration-accounting.md` status unknown (not checked — the file landed after the accounting's last pass). |

Not in the table above but present on disk: `kernels/runtime/search-baselines.janet`
(34/34, §3.1 — built by the baselines subagent, not the coordinator,
so it has no `kernels/README.md` row) and `kernels/symbolic/oracle.janet`
(53/53, §3.1 — same reason). `kernels/data/graph-data.janet` and
`kernels/data/grh-declarations.janet` are data, not kernels (§3.1).

Late arrival, unnumbered (landed during the audit, no test file,
imported by NOTHING — see §4 finding 5): `kernels/lowering/wasm-run.janet`
(172 lines). It instantiates the zeta-zeros WASM module under
wasmtime and invokes `zero` / `zero-count` / `seed-gamma` with
concrete vectors, asserting exact return values and the trap
outside 1..10 — the fix for finding 5, written but UNWIRED (no
production caller, no test file, not in `kernels/README.md`).

### 3.6 `audit/`, docs, graphs, root files

| File | Class | Evidence |
|---|---|---|
| `audit/inventory.md`, `kernels.md`, `counts.md` | HISTORICAL_REFERENCE | The T4–T5 forensic audit evidence (999 originals, 147 kernels). |
| `audit/migration-accounting.md` | HISTORICAL_REFERENCE (STALE) | 501 rows. Now stale in several places: K112–K114 say PENDING but are translated (measured above); K115 has a dedicated module now (161/161) beyond the README mapping; K118 has no row at all; the §4 kernel cross-check says 132 PENDING but the coordinator has since translated K76–K87, K88–K102, K103–K111, K112–K114, K115, K118. Needs a recount after the coordinator finishes. |
| `audit/baseline-reproduction.md` | HISTORICAL_REFERENCE | The 110-vs-113 PASS-line reconciliation (measured at the time). |
| `audit/acceptance-constraints.md` | HISTORICAL_REFERENCE | 6 PASS / 6 VIOLATION against the 19:44 directive's constraints; predates the final directive's 23 constraints and the T3 runtime change. |
| `audit/integration-acceptance.md` | HISTORICAL_REFERENCE | The integration acceptance record. Note: the pushed blob at `3e951b44` lacks its AGPL header; the local file now carries it (local blob `133bff7a` vs remote `3e91185a`). |
| `audit/grh-corpus-receipt.md` | REQUIRED_DATA | Read by `pipeline.janet` stage-corpus (commit + license assertions). |
| `audit/reconciliation-inventory.md` | This file | Phase 1 audit output. |
| `ENGINE.md`, `BUILD_SEQUENCE.md`, `SOVEREIGN_KNOWLEDGE_ENGINE.md` | Docs (STALE) | Additive docs. They still describe the retired engine as current: `SOVEREIGN_KNOWLEDGE_ENGINE.md:280` references `olsl.sh evidence export`; `BUILD_SEQUENCE.md:143` lists `olsl/graph-data.ts`, `olsl/lisp-sources.ts`, `olsl/zeros-bytes.ts` as build outputs; `ENGINE.md:240` describes the AS integration (12 checks). All three carry AGPL notices. |
| `graphs/*.dot`, `graphs/*.svg` (22 files) | GENERATED_ARTIFACT | 9 pairs from the retired AS engine (`contraction`, `dependency_dag`, `jit_flow`, `oracle_verdicts`, `scc`, `search_sobol`, `search_zeta`, `tensors` + `evidence` from retired `evidence export`); 2 pairs from the ACTIVE `dot.janet` (`pipeline`, `uorw-chain`). The 9 retired pairs are stale artifacts of a deleted generator. |
| `proofs/grh-compact/` (807 files) | FORMAL_PROOF | Pinned corpus, preserved as-is (Apache 2.0). Out of scope for this inventory; covered by `audit/grh-corpus-receipt.md`. |
| `proofs/grh-oracle.owl` | REQUIRED_DATA | §3.1. |
| `zeta-mirror.owl` | REQUIRED_DATA | §3.1. |
| `LICENSE`, `original-manifest.txt`, `original-hashes.txt` | REQUIRED_DATA | §3.1. |

## 4. The eight audit findings — evidence and status

All eight were checked against the source as it stands now (local
disk at audit freeze, including the Wave 1 deletions and the
concurrent fixes that landed while this audit ran). Findings 7 and
8 were fixed in the tree while this audit ran; finding 2 was fixed
by the `verify.sh` rewrite (deterministic discovery); finding 5's
fix (`wasm-run.janet`) landed during the audit but is UNWIRED.
The evidence below cites the fixed source.

### Finding 1 — `pipeline.janet` deletes `chain.bin` before rebuilding

CONFIRMED, still present. `pipeline.janet`, `stage-uorw`:

```janet
(when (os/stat (string ledger-dir "/chain.bin"))
  (do (os/rm (string ledger-dir "/chain.bin"))
      (print "uorw: removed prior pipeline ledger (deterministic rebuild)")))
```

followed by `(ledger/init-ledger ledger-dir)`. The ledger layer
itself already enforces append-only (`ledger.janet`, `init-ledger`:
"chain already exists, refusing to overwrite"); the pipeline
bypasses that protection by deleting first. The current production
ledger (`uorw/ledger/chain.bin`, 19 records, head `5acc416a…`) is
therefore destroyed and recreated on every pipeline run. The fix
belongs in `pipeline.janet` (append-only + temp ledger for test
reconstruction), not in `ledger.janet`.

### Finding 2 — 79 test files vs 15 invoked by `verify.sh` (FIXED on disk)

CONFIRMED against `3e951b44`, FIXED on disk. The pushed
`verify.sh` blob (`fe4511ad`, 14,822 bytes — fetched and read by
this audit) had a 61-entry `want` list and a hardcoded list of 15
test files; at `3e951b44` there were 79 test files (78
`test-*.janet` + `janet/test.janet`), so 64 were invoked by
nothing. The on-disk `verify.sh` (hash `dc330191`, 18,690 bytes)
was rewritten after the push: stage 2 step 5 discovers EVERY
`test-*.janet` plus `janet/test.janet` at run time with `find`,
runs each with a 300 s timeout, and treats a nonzero exit or a
missing CHECKS line as a FAILURE (not a skip); step 5b derives a
kernel inventory from the discovered tests and fails if any
non-test module under `kernels/`, `janet/`, `uorw/` (except
`data/`) is imported by no test. At freeze there are 120 test
files and all 120 are discovered — uninvoked: 0. What remains is
Phase 3's job: RUN the rewritten gate end to end and confirm the
120 files actually pass (this audit executed 14 by hand, all
match) — the discovery code is read, not executed, here.

### Finding 3 — Pipeline stages do not consume the previous stage's output

CONFIRMED. `pipeline.janet` threads only three results forward
(`stage-uorw` takes `oracle-result`, `wasm-result`, `owl`) and
re-reads everything else independently:
- `stage-corpus` slurps `audit/grh-corpus-receipt.md`; `stage-uorw`
  slurps the same file again for its hash (pipeline.janet, ARTIFACT
  block).
- `stage-index` loads the index via `oracle-load` (which `dofile`s
  the 3.4 MB `grh-declarations.janet`); `stage-oracle`'s
  `oracle-verify` loads it again internally; `stage-uorw`'s
  `index-entry` `dofile`s it once more PER THEOREM (5×,
  pipeline.janet:124).
- `stage-uorw` re-runs `baselines/compare-all` independently of the
  ORACLE stage; the SEARCH records are built from a fresh
  computation, not from a stage output.
- No stage asserts the previous stage's digest or schema; `stage`
  only prints `OK <name>`. There is no lineage (no digest is passed
  from CORPUS to INDEX to OWL, etc.).

### Finding 4 — Hardcoded RDF triple count 1494

CONFIRMED, verbatim. `pipeline.janet`, `stage-uorw`, GRAPH record:

```janet
(ledger/append-record ledger-dir 7
  {:owl-sha256 (get owl-result :owl-sha256)
   :triples 1494 :candidates (get owl-result :candidates)})
```

The OWL stage (`stage-owl`) counts descriptions (27) and
candidates/edges from the lowering, but never counts triples. The
1494 figure comes from the Clojure reader at build time, not from
any measurement in the Janet pipeline. The fix is to count triples
from the parsed RDF/XML stream in the OWL stage and pass the
measured count forward (finding 3's fix carries it).

### Finding 5 — WASM verification hashes only

CONFIRMED for `pipeline.janet` and `main.janet` as written — but
the fix LANDED during this audit, UNWIRED. `pipeline.janet`,
`stage-wasm`, and `main.janet` `cmd-wasm` / `cmd-verify` build the
module with `wasm/build-wasm` and assert only `(length mod) == 215`
and `sha256 == expected-wasm-sha256`. No code in the tree
instantiates the module or invokes any export. The module exports
`memory`, `zero`, `zero-count`, `seed-gamma` (per
`kernels/data/zeta-zeros.wat`); `zero`/`seed-gamma` are never called
by any Janet, shell, or test file (grep for `seed-gamma` finds only
the `.wat`, the build module, and docs). NEW, landed during the
audit: `kernels/lowering/wasm-run.janet` (172 lines) instantiates
the module under wasmtime via `os/spawn` and invokes the exports
with concrete vectors, asserting exact f64 return values and the
`trap` outside 1..10 (`run-zeros-check`). It is imported by
NOTHING, has no test file, and is not called by `pipeline.janet`
or `main.janet` — the wiring (pipeline stage-wasm + a test file)
is still owed. Until it is wired, the pipeline's WASM stage still
proves hash-equality only.

### Finding 6 — Replay recomputes hashes; it does not rerun the math

CONFIRMED. `uorw/replay.janet`, `replay`: recomputes
`payload-digest` + `entry-hash` + prev-link checks per record and
reports `:identical`. No mathematical recomputation anywhere in
the replay path. `ledger.janet` `verify-chain` performs nearly the
same hash/linkage check a second time (the two functions are a
DUPLICATE of the integrity check, §6 D9). There is no
computational-replay mode in the tree: nothing re-runs the CRT
reconstruction, the oracle verdicts, or the search baselines from
committed inputs and compares them against the ledger's recorded
receipts. The pipeline's REPLAY stage therefore proves ledger
integrity only, and must not be reported as full re-execution.

### Finding 7 — Spectral search is perturbation, not discovery

CONFIRMED as a labeling matter; FIXED in source during this audit
by the labeling agent. `kernels/runtime/graph.janet`, `search`
(graph.janet:343-419): the candidate set is fixed at 16; each
epoch perturbs (gamma, phase) and scores
`F - 0.5*(|dGamma| + |dPhase|)` (`search-lambda` 0.5,
graph.janet:325), then contracts below the median score. No new
candidate is generated. The return value now carries
`:mode :perturbation-ranking` (graph.janet:417) and the header
states "It generates no new candidates and discovers…"
(graph.janet:308-312, 337-341). `kernels/runtime/search-baselines.janet`
carries the same `:mode` field and header (lines 12-18, 43).
What remains: `main.janet` `cmd-graph` / `cmd-compare` print
"survivor" language without the mode label, and the pipeline's
SEARCH records (`:objective "spectral-fitness"`) do not record
the mode — the pipeline agent owns those call sites.

### Finding 8 — The formal oracle is a source-level symbolic index

CONFIRMED as a limitation; ADDRESSED in source (already present
in `oracle.janet`'s header, lines 7-66, and verified by this
audit). The oracle loads `kernels/data/grh-declarations.janet`
(source text) via `dofile` (oracle.janet:328); `oracle-verify`
returns `:source-indexed` for the five theorems with their
RECORDED proof terms; `:kernel-verified` is defined but
unreachable BY DESIGN (oracle.janet:105-111); `require-kernel-proof!`
(oracle.janet:689) FAILS whenever a caller demands a
kernel-verified artifact; every return payload carries
`:source :source-text` (or `:source :seed`). The header's L1–L6
state the limits plainly (no Lean kernel on this host, no
elaborated-environment extraction, typecheck is syntactic,
retrieve is symbolic similarity, seal does not prove). No oracle
function claims proof discharge. Remaining risk is callers
mislabeling the verdicts (notably the pipeline's ORACLE stage,
which prints verdicts without the `:source` qualifier).

## 5. Retirement / replacement mapping

### 5.1 Wave 1 — already retired from the active tree (staged deletions, 573 files)

All preserved through the `preserved/original-bridge` branch
(and in the `3e951b44` tree) + `original-hashes.txt`.

| Retired | Count | Verified Janet replacement | Replacement test |
|---|---|---|---|
| `olsl.sh` (the AS/Clojure CLI) | 1 | `main.janet` (CLI dispatch) + `verify.sh` | `main.janet verify` 25/25 (measured) |
| `olsl/*.ts` (8: crt, engine, graph, graph-data, lisp-sources, lisp, wasi, zeros-bytes) | 8 | `kernels/arithmetic/crt.janet`, `kernels/runtime/graph.janet`, `janet/lisp-machine.janet`, `kernels/lowering/*` | 35/35 + 87/87 + 37/37 + 40/40 |
| `olsl/build.mjs` | 1 | `kernels/lowering/wasm-build.janet` + `build.sh` | 40/40 |
| `olsl/verify.wasm`, `olsl/verify.wat` | 2 | `kernels/data/zeta-zeros.wasm` / `.wat` (byte-identical) | hash asserted by `main.janet verify` |
| `backend/lisp-rs/` (16 files) | 16 | `kernels/symbolic/lisp-machine-rs.janet` (K51, 107/107), `lisp-parser-rs.janet` (K52, 59/59), `lisp-word.janet` (K54, 49/49), `memory/lisp-heap.janet` (K53, 40/40), `memory/world-dump.janet` (K55, 42/42), `memory/forge-registry.janet` (K56, 27/27), `memory/forge-engine.janet` (K57, 78/78), `symbolic/holyc-interp.janet` (K58, 42/42), `symbolic/lisp-repl.janet` (K67, 25/25), `symbolic/lisp-machine-compose.janet` (K81, 44/44), `symbolic/lisp-step-dispatch.janet` (K112, 117/117 measured) | per-row counts, §3.5 |
| `native/` (545 files: Cargo files, `binding.cc`, `binding.gyp`, 3 build scripts, `build/` Windows artifacts, `target/` Rust build output, `pkg/` wasm-bindgen glue, `src/lib.rs`, `crypto-wasm.rs`, `cranelift-backend.rs`, 3 `.asm` stubs) | 545 | `kernels/arithmetic/blake3.janet` (K88, 26/26), `blake3-verify.janet` (K89, 11/11), `blake3-verify-stub.janet` (K90, 13/13), `blake3-verify-prod.janet` (K91, 14/14), `ed25519-verify.janet` (K92, 21/21), `ed25519-verify-stub.janet` (K93, 13/13), `ed25519-verify-prod.janet` (K94, 14/14), `validate-mutation.janet` (K95, 20/20), `memory/mutation-validate-gate.janet` (K96, 18/18), `memory/generation-monotonic.janet` (K97, 10/10), `arithmetic/proof-cert-wasm.janet` (K98, 28/28), `arithmetic/emojiscript-ir.janet` (K99, 29/29), `arithmetic/init-wasm.janet` (K101, 6/6), `arithmetic/binding-wrappers.janet` (K102, 32/32). K100 (`emojiscript-codegen.janet`) is UNRESOLVED — the original is itself a stub (see §3.5). | per-row counts, §3.5 |

Note: the Wave 1 deletions did NOT break the worm chain
(`worm/uorw.jdn`, 123 objects, 0 missing from disk, verified true
by this audit) because no sealed object lived under `native/` or
`backend/lisp-rs/` — the sealed extensions exclude `.rs`.

### 5.2 Phase 6 — retirement candidates still in the tree

All of these are preserved bridge originals (in `original-manifest.txt`,
hence recoverable from `preserved/original-bridge`). Retirement
means removing them from the ACTIVE tree, not deleting them from
history. Each needs the parent's call where marked.

| Candidate | Files | Rationale / replacement | Status |
|---|---|---|---|
| Root `package.json`, `package-lock.json` | 2 | The Node/ClojureScript build (`solarium`, 23 scripts: shadow-cljs server/browser/dashboard, wasm-pack, tailwind). Replaced by `build.sh` (Janet-only). The products it built (server, browser, dashboard) are themselves retired (no frontend, no server). | RETIRE — no replacement needed beyond `build.sh` |
| `bin/clojure-to-bytecode.mjs` | 1 | Node build entry point, invoked by `package.json` scripts `compile:*`. Dead once `package.json` goes. | RETIRE with package.json |
| `shadow-cljs.edn`, `deps.edn` | 2 | ClojureScript build config (server/browser/test builds, `out/` targets). Dead once the Node build goes. | RETIRE with package.json |
| `docs/` (30 files) | 30 | The browser frontend: 10 `.html` demos (`sovereign-runtime.html`, `lisp-machine.html`, `soulvm-jit-demo.html`, …), `sw.js` (service worker), `lisp-machine.tsx`, `demo.mp4`, `demo-recording.sh`, manifests. The frontend is terminated; nothing in the Janet path reads `docs/`. | RETIRE — frontend is dead by directive |
| `.github/workflows/pages.yml` | 1 | Deploys `docs/` to GitHub Pages on push to `master`. The repo's branch is `main`, so it never triggers; Pages is disabled. The directive says retain Pages ONLY for static DOT/SVG publication from real CLI results — this workflow publishes the whole `docs/` frontend, which is the opposite. | RETIRE (or replace with a DOT/SVG-only publish — parent's call; see §7 G5) |
| `.github/workflows/build-clojurescript.yml` | 1 | Builds the ClojureScript runtime on push to `master` — never triggers. Dead with the Node build. | RETIRE |
| `.github/workflows/verify-lean-proofs.yml` | 1 | Verifies Lean 4 proofs on push to `master` — never triggers. The Lean corpus is KEEP INTACT; its verification entry point is the pinned toolchain, not this workflow. | RETIRE (or keep as a historical record — parent's call) |
| `.github/workflows/rocq_kernel_verification.yml` | 1 | Verifies Coq kernels. Unlike the others it triggers on push/PR to `main` for `coq/**` — it CAN run. The audit says the Coq/Lean layers do not compile as a set. | NEEDS A DECISION — the only workflow that can trigger on main; do not silently retire a live formal-verification gate |
| `demo-self-modifying-lisp.mjs`, `record-demo.mjs` | 2 | Root demo scripts (originals). `demo-self-modifying-lisp.mjs` is also a K104 original. Nothing invokes them. | RETIRE |
| `boot.sh`, `build-title-card.sh` | 2 | `boot.sh` is the curl-pipe cold boot (never run it); `build-title-card.sh` makes an ffmpeg GIF title card. Dead entry points. | RETIRE |
| `skclisp-formal/run_partition_proof.sh` | 1 | Runs the ASP/Clingo partition proof. Its computational content is replaced by `kernels/arithmetic/partition-numbers.janet` (K110, 29/29) + `kernels/lowering/lean-synthesizer.janet` (K111, 24/24). | RETIRE (replacement verified) |
| `docs/demo-recording.sh` | 1 (inside the docs/ 30 above, not additional) | Records the browser demo. Dead with `docs/`. | RETIRE with docs/ |
| Remaining 438 originals | 438 | Retire each as its Janet replacement lands and is verified (the coordinator is still translating; `audit/migration-accounting.md` is the tracker, now stale for K112–K114 — §3.6). Do NOT bulk-delete: each retirement needs its replacement row. | PENDING (coordinator) |

## 6. Duplicates (same operation or data, twice)

| # | Group | Files | Evidence / note |
|---|---|---|---|
| D1 | Lisp evaluators ×4 | `janet/lisp-machine.janet` (K1, ACTIVE) vs `kernels/symbolic/lisp-machine-rs.janet` (K51) vs `kernels/symbolic/lisp-bridge-js.janet` (K66) vs `kernels/symbolic/lisp-machine-compose.janet` (K81, composes K51–K58) | Distinct originals (Clojure / Rust / JS / composition), equivalence proven K51↔K1 and K66↔K1 on shared vectors (`kernels/README.md`). Redundant as operations; each is a required replacement for its own original per the accounting. Consolidation is a parent decision, not an audit finding. |
| D2 | S-expression parsers ×3 | `kernels/symbolic/sexp-reader.janet` (K16) vs `kernels/symbolic/deed-sexp.janet` (K43) vs `kernels/symbolic/lisp-parser-rs.janet` (K52) | Equivalence proven on shared vectors. Same note as D1. |
| D3 | EmojiScript VMs ×2 | `kernels/symbolic/emojiscript-vm.janet` (K19) vs `kernels/symbolic/emojiscript-vm-orch.janet` (K46) | Equivalence proven on shared vectors; the two differ (tokenization, div floor vs trunc, underflow). |
| D4 | miniKanren ×2 | `kernels/symbolic/minikanren.janet` (K59) vs `kernels/symbolic/minikanren-unify.janet` (K104) | Explicitly different semantics: K59 has NO occurs check (as written); K104 HAS one. Not interchangeable. |
| D5 | BLAKE3 verify ×3 | `kernels/arithmetic/blake3-verify.janet` (K89) vs `blake3-verify-stub.janet` (K90) vs `blake3-verify-prod.janet` (K91) | Three variants of one operation (WASM wrapper / NASM-stub model / NASM-prod shape). |
| D6 | Ed25519 verify ×3 | `kernels/arithmetic/ed25519-verify.janet` (K92) vs `ed25519-verify-stub.janet` (K93) vs `ed25519-verify-prod.janet` (K94) | Same pattern as D5. |
| D7 | Mutation gate ×3 | `kernels/memory/native-mutation-gate.janet` (K27) vs `kernels/arithmetic/validate-mutation.janet` (K95) vs `kernels/memory/mutation-validate-gate.janet` (K96) | Three variants of the 8-point gate. |
| D8 | Ontology data ×2 | `kernels/data/graph-data.janet` (generated by `build.sh`, read by NOTHING) vs the hardcoded tables in `kernels/runtime/graph.janet` (copied from `olsl/graph-data.ts`) | The generated file is dead; the live data is the hardcoded copy. One of the two should go (the generated file should be the source of truth, or be deleted). |
| D9 | Integrity check ×2 | `uorw/ledger.janet` `verify-chain` vs `uorw/replay.janet` `replay` | Both recompute payload-hash + entry-hash + prev links. `replay` adds the byte-identity comparison; `verify-chain` adds the sequence-order check. Two entry points for one check. |
| D10 | zeta-zeros WASM ×2 | `olsl/zeta-zeros.wasm` (+ `.wat`) vs `kernels/data/zeta-zeros.wasm` (+ `.wat`) | Byte-identical (sha256 `79387f5e…`). The `olsl/` copies are dead (nothing reads them since `build.mjs` was retired). |
| D11 | SHA-256 C sources ×2 | `worm/sha256.c` + `sha256.h` vs `uorw/c11/sha256.c` + `sha256.h` | Byte-identical copies, documented as copies in `uorw/c11/chain.h`. Intentional, but two copies to keep in sync. |
| D12 | Two UORW chains | `worm/uorw.jdn` (123 objects, old format) vs `uorw/ledger/chain.bin` (19 records, v1 format) | Different chains, different purposes (old provenance chain vs pipeline receipt chain) — not duplicates, but two ledgers in one repo; the relationship is documented only in comments. |
| D13 | World dump/restore ×4 | `memory/world-serializer.janet` (K21) + `memory/world-restore.janet` (K22) + `memory/world-dump.janet` (K55) + `memory/world-construction.janet` (K114) | Overlapping dump/restore/construction surface across four modules (K115 maps onto K21+K22). |

## 7. Unresolved items and things I could NOT classify

G1. **K100 (EmojiScript codegen) is a stub, not a computation.**
`kernels/arithmetic/emojiscript-codegen.janet` reproduces the
original's behavior exactly — and the original's behavior is to
return empty vectors (`cranelift-backend.rs:224-228, :239-243,
:254-258`). Its 15/15 "checks" assert stub behavior. There is no
real codegen to verify. Class: UNRESOLVED. It should not count
toward "kernels verified" without the stub flag attached.

G2. **The native modules have no reproducible build step.**
`worm/worm_sha256.so` and `uorw/c11/uorw_chain.so` are committed
binaries. `build.sh` does not compile them; the compile commands
exist only in docs/memory (e.g. `cc -O2 -shared -fPIC -I<janet>
worm_sha256.c sha256.c -o worm_sha256.so`). A fresh clone cannot
reproduce them from `build.sh`. The `.c` sources are present and
the `.so` files are byte-stable, but the build is not
reproducible from the maintained entry point. Class: UNRESOLVED
(build gap).

G3. **`append-record` does not verify the chain before appending.**
`uorw/ledger.janet` `append-record` reads the head and appends.
It does not call `verify-chain` first, so appending to a corrupted
chain extends the corruption silently. The pipeline's UORW stage
also does not verify-then-append. Class: UNRESOLVED (fail-open
append path; the fix belongs with finding 1).

G4. **`kernels/README.md` and `audit/migration-accounting.md` lag the tree.**
K112–K114 are translated and tested (117/107/92, measured here)
but have no README rows and the accounting still says PENDING.
`search-baselines.janet` (34/34) and `oracle.janet` (53/53) have no
README rows either (they were built outside the coordinator).
K115 now has a dedicated module (`memory/dump-restore.janet`,
161/161, measured) beyond the README's "covered by K21+K22" row;
K118 (`constraints/proof-cert-codec.janet`, 114/114, measured)
has no README row at all; `wasm-run.janet` (finding 5's fix) has
no README row and no K-number. The accounting's §4 cross-check
(132 PENDING) predates the K76–K111 landings. Class: UNRESOLVED
(stale inventories; recount owed after the coordinator finishes).

G5. **GitHub Pages: directive tension, no action taken by this audit.**
The reconciliation directive says "Retain GitHub Pages exclusively
for static Graphviz DOT/SVG publication derived from real CLI
results." The user's standing order (2026-11-27, repeated,
emphatic) killed Pages entirely ("GitHub pages does not fucking
serve this idiot", "Nothing on a GitHub's pages is real"; Pages
disabled, live site 404). The repo still contains
`.github/workflows/pages.yml`, which would publish the whole
`docs/` frontend — the opposite of the directive's narrow scope —
but it targets branch `master` while the repo's branch is `main`,
so it never triggers. This audit takes no Pages action and flags
the conflict for the parent: re-enabling Pages would republish the
whole tree as a static site (Pages serves root or `docs/`, it
cannot scope to `graphs/` alone).

G6. **The `rocq_kernel_verification.yml` workflow can trigger on main.**
It is the only workflow that can run on the current branch
(push/PR to `main` for `coq/**`). Whether a live Coq gate is
wanted — and whether it passes, given the audit's finding that the
Coq/Lean layers do not compile as a set — was not verified here
(no CI run was inspected). Class: UNRESOLVED (needs a decision).

G7. **Docs drift (3 files).** `ENGINE.md`, `BUILD_SEQUENCE.md`,
`SOVEREIGN_KNOWLEDGE_ENGINE.md` still describe the retired
`olsl.sh` / AS engine as current (§3.6). `build.sh`'s header
comment still says `native/build*.sh` "are preserved originals"
(`native/` is gone). `verify.sh`'s header comment miscounts its
stages (says 3, has 4). Class: UNRESOLVED (documentation only).

G8. **Could not classify: the 438 remaining originals, individually.**
They are covered as a class by `audit/migration-accounting.md`
(501 rows) and `audit/kernels.md` (147 kernels); this audit did
not re-read them file by file (out of scope per the brief). Their
individual retirement depends on the coordinator finishing and
the accounting being recounted (G4).

G9. **Could not verify: all 5,100 claimed checks pass.**
This audit executed 14 test files (all match) plus `main.janet
verify` (25/25) plus the worm verifier (123 objects). The full
sweep of 120 test files is Phase 3's job (the rewritten
`verify.sh` now discovers and runs all of them — §4 finding 2).
The 5,100 figure is therefore "claimed + spot-checked", not
"measured green" — it must not be reported as a passing total
until the Phase 3 runner executes every file. Note the figure
moved during the audit itself (4,738 → 5,100) as the coordinator
landed K115/K118; freeze it again at Phase 3.

## 8. Phase 7-ready numbers (measured by this audit)

- Before (3e951b44): 2,067 blobs = 999 originals + 807 GRH corpus
  + 261 first-party. After (local disk, freeze 05:14 UTC): 1,578
  files = 438 originals + 807 GRH corpus + 333 first-party.
- Retired in Wave 1: 573 files (545 `native/`, 16
  `backend/lisp-rs/`, 11 `olsl/`, 1 `olsl.sh`).
- First-party language inventory: §1.1 (TS 8→0, MJS 1→0, SH 4→3,
  WASM 3→2, WAT 3→2; Janet 169→252).
- Test files: 79 → 120 (119 `test-*.janet` + `test.janet`);
  invoked by `verify.sh`: all 120 via deterministic discovery
  (rewritten after 3e951b44 — §4 finding 2); uninvoked: 0.
- Total checks claimed: 5,100 at freeze (4,134 README table +
  186 K1–K9 + 316 K112–K114 measured + 102 UORW + 34 baselines +
  53 oracle + 114 K118 measured + 161 K115 measured), of which
  15 are K100 stub assertions. Spot-checked 14 files by
  execution, all match.
- Production-reachable Janet modules: 19 (17 modules +
  `grh-declarations.janet` via `dofile` + `worm.janet` via the
  gate). Unreachable impl files: 113 (all test-covered by
  design per `verify.sh` step 5b — not yet run end to end).
- `main.janet verify`: 25/25 PASS, exit 0 (run by this audit).
- Worm chain: 123 objects, verified true, exit 0 (run by this audit).
- Production ledger: 19 records, head
  `5acc416a20072dc0c47a41bf821497fdde655ccdd9b488c5ca7ec1680ed8133f`.
- `verify.sh` key-file inventory: old (3e951b44) 61 entries, 8
  missing; current (rewritten) 47 entries, 0 missing.
- Retirement candidates still in tree (§5.2): 44 files (2 + 1 +
  2 + 30 + 1 + 1 + 1 + 1 + 2 + 2 + 1; `docs/demo-recording.sh`
  is inside the docs/ 30), plus the 438 remaining originals
  pending their replacements.
- Duplicates: 13 groups (§6), of which D8 (dead generated
  `graph-data.janet` vs hardcoded tables) and D10 (dead
  `olsl/zeta-zeros.wasm`) are directly removable.
- Late arrivals during the audit (not in the 3e951b44 baseline):
  K115 `dump-restore.janet` (161/161), K118
  `proof-cert-codec.janet` (114/114), `wasm-run.janet` (finding
  5's fix, UNWIRED — no test, no caller).
- Unresolved: G1–G9 above.
