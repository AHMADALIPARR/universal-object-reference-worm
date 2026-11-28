<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# QLB PART 1 — EXTRACTION MANIFEST (LexLean + PrismPM + manifest/LCF)

QLB Part 1 worker (extraction + FCA + Racket lattice extension).
Extends `audit/lexlean-invariants.md` (60 rows, QLB-001..QLB-060, carried
verbatim into `lattice/qlb-lemmas.rkt`) with 33 new rows found in this
pass (QLB-061..QLB-093). Canonical lemma table:
`lattice/qlb-lemmas.rkt` (93 rows). Lattice extension:
`lattice/qlb.rkt` + `lattice/test-qlb.rkt`. No push was made. Zero
Python. No changes to `.github/workflows/`, the 999 preserved
originals, the freeze seal, or `uorw-contracts.pl`. Quarantined runtime
code (K68–K70) excluded. `lattice/lattice.rkt`,
`lattice/next-closure.rkt`, `lattice/hasse.rkt` reused by `require`,
not copied and not edited.

## 0. Kind discipline (strict, as in audit/lexlean-invariants.md)

- (a) implemented behavior — code or configuration read in the source
  that does the thing.
- (b) documented claim — a statement in a README / SPEC / CONFORMANCE /
  generated doc, or a manifest record of a claimed system. Not an
  implementation by itself.
- (c) proposed milestone — scoped future work, an open issue, a release
  criterion not yet met.
- (d) measured result — a number / outcome recorded in the repo as the
  result of a run. Recorded here as the repo states it; NOT re-executed
  in this extraction.
- (e) kernel-verified proposition — a Lean kernel check (elaborate +
  `leanchecker` replay + `#print axioms` audit) recorded as having
  passed. Nothing is marked (e) on the strength of a spec requirement
  alone.
- undetermined — kind could not be fixed from the source; reason given.
  Never guessed.

## 1. Pinned revisions (verified by reading each clone's HEAD)

Clones at `~/workspace/.scratch/lexlean-extract/`.

| Repo | Pinned HEAD |
| --- | --- |
| LexLean | `8d3ab0a55a3d4ac6357403c03760e79c5d22f64a` |
| PrismPM | `93f5640c6014c9a4700ec5f5c0069b3f6e50d444` |
| lexlean-mcp | `bea7b6dc4cac540b653e13e995b0ddcc320e0b55` |
| compression | `f3587217f2a6ee41ee096a0573f18f38221957a8` |

File paths in the tables below are relative to the respective clone
root, except `lattice/…` and `lisp/…` paths, which are relative to
`~/workspace/zeta-mirror/`.

## 2. The LCF-thm / mask distinction (preserved in every record)

The Racket mask comparison establishes COMPATIBILITY between
registered invariant sets; the LCF thm is the SEMANTIC PROOF that an
implementation actually preserves those invariants. A certified FCA
bit is earned ONLY by an LCF thm, never by a mask alone. In
`lattice/qlb-lemmas.rkt` this is carried by the `lcf-thm` field (`#f`
when no LCF thm exists). Only four rows carry one (QLB-090..QLB-093),
and all four are theorems about the Boyer-Moore applicative MODEL in
`lisp/uor_lcf_kernel.lisp`, not about absent Rust source. The SBCL run
that mints them was re-executed in this pass (see §9): exit 0,
`(CONTRACTION-ASSOC UOR-MATMUL-E8)` → bits `#b100001` (33),
`(BIT-EXACT-LUT HOLOGRAM-LUT-U8 256)` → bits `#b000100` (4).

## 3. Hologram / UOR-Matmul / UOR-R4 — claimed source, manifest as spec

Ahmad confirmed 2026-11-28 ~02:17 PST: use the manifest
(`lattice/compiler_manifest.rkt`) as the source for Hologram /
UOR-Matmul / UOR-R4. Those repos are CLAIMS — their published
benchmarks and architectural claims are not verified by us and must
not be presented as measured results. The manifest records + the specs
in it are what the QLB builds from. The QLB itself IS the real novel
system, implemented from those specs — not a mirror of the repos. The
QLB's own Racket lattice extension (`lattice/qlb.rkt`) is the novel
implementation built from those specs.

Consequences applied to every Hologram / UOR-Matmul / UOR-R4 row
(QLB-083..QLB-092):

- kind is (b) documented claim — never (a) implemented behavior.
- revision is `manifest-record` (the 7 `SourceModule` records) or
  `lcf-model` (the LCF Boyer-Moore model + certified ops).
- The Rust source still does not exist on this host and no public
  GitHub repo was found for it; no extraction from it is claimed. This
  limitation is NOT softened: the manifest is the authoritative spec
  source by Ahmad's confirmation, and that is exactly what the rows
  record.
- QLB-090 / QLB-091 carry `lcf-thm`s, but those thms prove properties
  of the applicative model (exact accumulation / 256-entry LUT), not
  of the claimed Rust implementations. Their kind stays (b).

## 4. New rows found in this pass (33)

### 4.1 LexLean — wasm-prover driver + tensor schema (X-01..X-10)

| ID | Object | Source file + line | Kind | Notes |
| --- | --- | --- | --- | --- |
| X-01 | `kindOf` declaration-kind classifier (axiom/def/theorem/opaque/quot/inductive/ctor/rec) | `lean/wasm-prover/driver/Elab.lean:10` | (a) | |
| X-02 | `axiomsOf` axiom collection via `collectAxioms`, sorted by name | `lean/wasm-prover/driver/Elab.lean:16` | (a) | |
| X-03 | `one`: elaborate module, write `.olean`, replay every added declaration into a fresh kernel environment (`Environment.replay`) | `lean/wasm-prover/driver/Elab.lean:21` | (a) | Second kernel pass over imports alone |
| X-04 | `checkStored`: stored-result check, replay constants into a fresh kernel environment over the module's imports | `lean/wasm-prover/driver/Elab.lean:55` | (a) | |
| X-05 | `Resident` structure: keys/snaps/bases/verdicts/accepted hash maps | `lean/wasm-prover/driver/Elab.lean:103` | (a) | |
| X-06 | `kernelAdd`: opaque extern `lean_environment_add`, unchecked kernel-environment insert | `lean/wasm-prover/driver/Elab.lean:113` | (a) | |
| X-07 | `sameConst`: declaration identity incl. inductive `numParams`/`numIndices`/`ctors`, ctor `induct`/`cidx` | `lean/wasm-prover/driver/Elab.lean:117` | (a) | Inductive comparison is the closest in-repo analogue of an inductive-family identity check |
| X-08 | SymList `main`: extern symbol table for Init/Std/Lean (boxed + mangled + export names) | `lean/wasm-prover/driver/SymList.lean:10` | (a) | `gen-symtab.py` keeps the link-defined names |
| X-09 | `int_tensor` closed schema: int8..uint64, nonempty shape of at most 16 extents, row-major; generated `W.decoded` theorem (by `decide`) | `SPEC.md:3451` | (b) | Normative spec text; the `W.decoded` theorem is a spec requirement, not a recorded kernel pass — hence (b), not (e) |
| X-10 | `tensorMatches` decoder + generated sound/complete theorems `C.<predicate>_sound` / `C.<predicate>_complete`, `E.<theorem>` | `SPEC.md:3726` | (b) | Spec text (cross-checks + fixed model semantics) |

### 4.2 PrismPM — Holo contract, lean4-prod, stdlib (X-11..X-15)

| ID | Object | Source file + line | Kind | Notes |
| --- | --- | --- | --- | --- |
| X-11 | Canonical Holo contract (README §3): two exports in one run produce byte-identical `kernel.ir`, `roots.json`, `coverage.json` | `README.md:310` | (b) | Documented contract |
| X-12 | Vendored `lean4-prod` upstream | `vendor/lean4-prod` (directory) | (a) | Vendored dependency, pinned; see `docs/adr/006-lean4-prod-upstream.md` |
| X-13 | stdlib LexLean sources: 115 `.lex.tex` files under `stdlib/src` (Foundation incl. Holo/Browser) | `stdlib/src` (directory) | (a) | Count measured by `find … -name '*.lex.tex' \| wc -l` in this pass |
| X-14 | `prod-ir` parses the entire LCNF file; `prod-codegen` generates byte-identical Rust twice before pinned rustfmt + optimized rustc | `SPEC.md:1193` | (b) | Spec text |
| X-15 | Strict binary Hologram v4 fat archive, validated and executed with the pinned Hologram Live oracle | `README.md:106` | (b) | Documented claim; the Hologram side is itself a claimed system (see §3) |

### 4.3 lexlean-mcp — Admission inductives/theorems, Nfc family (X-16..X-19)

| ID | Object | Source file + line | Kind | Notes |
| --- | --- | --- | --- | --- |
| X-16 | Admission `Refusal` inductive | `src/Admission.lex.tex:9` | (a) | LexLean source declaration |
| X-17 | Admission `Verdict` inductive (`Admitted \| Refused Refusal`) | `src/Admission.lex.tex:28` | (a) | |
| X-18 | Admission `andTrue` theorem (`(x && true) = x`), proof by cases | `src/Admission.lex.tex:52` | (a) | Source declaration; whole-model verification is recorded at M-08 (QLB-033), not per-theorem |
| X-19 | Nfc theorem family: 38 `theorem{` in `Nfc.lex.tex`, first `decomposedLetterIsNotNfc` | `src/Nfc.lex.tex:528` | (a) | Family representative row (first theorem + count). Full per-theorem enumeration not done: `Admission.lex.tex` alone holds 89 `theorem{`; counts per file were measured by `grep -c 'theorem{'` (Admission 89, Nfc 38, Security 13, Quality 15, Identity 106, Store 70, Observability 54, Effects 40, Profiles 38) |

### 4.4 compression — Claims / Performance theorems, claim-disposition (X-20..X-22)

| ID | Object | Source file + line | Kind | Notes |
| --- | --- | --- | --- | --- |
| X-20 | Uorc Claims first theorem (`Claims.lex.tex`, 53 `theorem{` in file) | `src/Uorc/Claims.lex.tex:197` | (a) | Family representative row |
| X-21 | Uorc Performance first theorem (`Performance.lex.tex`, 64 `theorem{` in file) | `src/Uorc/Performance.lex.tex:76` | (a) | Family representative row |
| X-22 | Claim-disposition evidence: 48 closed theorem cases, empty axiom allowances, locked SDK builds and kernel-verifies the complete graph | `docs/governance/claim-disposition-evidence.md:12` | (e) | Kernel-verified proposition as recorded by the repo's own doc; NOT re-run here. Resolves the C-11 gap in one respect: the doc states no measurement or external-record receipt exists in this slice, and UC-PERF-01 / UC-REC-01 remain `open`/`none`/`not_measured` |

### 4.5 Hologram / UOR-Matmul / UOR-R4 — manifest records + LCF model (H-01..H-11)

All kind (b) except H-10/H-11 (see note). All per §3.

| ID | Object | Source file + line | Kind | Revision | Mask | LCF thm |
| --- | --- | --- | --- | --- | --- | --- |
| H-01 | hologram source module 1 (claimed): frontends txt/py/ts/rs, tensor-extraction | `lattice/compiler_manifest.rkt:34` | (b) | manifest-record | 0 | — |
| H-02 | hologram source module 2 (claimed): hologram-graph + hologram-ops, dag-ir-and-fusion | `lattice/compiler_manifest.rkt:38` | (b) | manifest-record | 0 | — |
| H-03 | hologram source module 3 (claimed): hologram-archive (.holo + BLAKE3 kappa), content-addressing | `lattice/compiler_manifest.rkt:42` | (b) | manifest-record | 0 | — |
| H-04 | uor-matmul source module 1 (claimed): uor-matmul-core + codec (E8), exact-coded-contraction | `lattice/compiler_manifest.rkt:46` | (b) | manifest-record | 0 | — |
| H-05 | uor-matmul source module 2 (claimed): uor-matmul-gemm + kernels, simd-table-kernels | `lattice/compiler_manifest.rkt:50` | (b) | manifest-record | 0 | — |
| H-06 | uor-r4 source module (claimed): uor-r4-core `bott_fock.rs`, clifford-fock-contraction | `lattice/compiler_manifest.rkt:54` | (b) | manifest-record | 0 | — |
| H-07 | prismpm manifest record: lean4-prod LCNF named-root exporter, proof-carrying-lowering | `lattice/compiler_manifest.rkt:58` | (b) | manifest-record | 0 | — |
| H-08 | uor-matmul-e8 certified op (claimed Rust op; LCF thm over Boyer-Moore model): mask 33 | `lattice/compiler_manifest.rkt:126` | (b) | lcf-model | 33 | `contraction-assoc` |
| H-09 | hologram-lut-u8 certified op (claimed Rust op; LCF thm over 256-entry LUT model): mask 4 | `lattice/compiler_manifest.rkt:130` | (b) | lcf-model | 4 | `bit-exact-lut` |
| H-10 | `ax-sum-append-assoc`: LCF thm, exact accumulation associative over partitions (model of uor-matmul) | `lisp/uor_lcf_kernel.lisp:91` | (a) | lcf-model | 32 | `sum-append-assoc` |
| H-11 | `ax-ring-homomorphism`: LCF thm, modulo-2^w wrapping homomorphism (model of uor-matmul codec) | `lisp/uor_lcf_kernel.lisp:96` | (a) | lcf-model | 0 | `homomorphic-wrap` |

H-10 / H-11 kind note: (a) applies to the LCF kernel code itself
(which ran under SBCL, exit 0 — see §9), NOT to any Rust
implementation. The Rust op those theorems model remains a kind (b)
claim. `rule-contraction-assoc` (`lisp/uor_lcf_kernel.lisp:111`),
`rule-lut-bit-exact` (`:118`) and `defop-certified` (`:178`) are the
derivation/gate machinery behind H-08/H-09 and are not separate lemma
rows; their behavior is exercised by the demo run in §9.

## 5. Counts

93 lemmas total (60 prior + 33 new).

Counts by kind (whole table, computed by `lattice/qlb.rkt`):

| Kind | Prior 60 | New 33 | Total 93 |
| --- | --- | --- | --- |
| (a) implemented behavior | 29 | 18 | 47 |
| (b) documented claim | 11 | 14 | 25 |
| (c) proposed milestone | 6 | 0 | 6 |
| (d) measured result | 8 | 0 | 8 |
| (e) kernel-verified proposition | 3 | 1 | 4 |
| undetermined | 3 | 0 | 3 |

Counts by repo (whole table, computed by `lattice/qlb.rkt`):

| Repo | Total |
| --- | --- |
| lexlean | 35 |
| prismpm | 16 |
| lexlean-mcp | 18 |
| compression | 14 |
| hologram | 4 |
| uor-matmul | 5 |
| uor-r4 | 1 |
| **Total** | **93** |

New-row counts by repo: lexlean 10, prismpm 5, lexlean-mcp 4,
compression 3, hologram 4, uor-matmul 5, uor-r4 1, prismpm-manifest 1
(H-07, counted under prismpm).

## 6. FCA context, concept list, Hasse edges, address table

Computed by `lattice/qlb.rkt` (NextClosure via
`lattice/next-closure.rkt`, Hasse covers via `lattice/hasse.rkt`).
Formal context (G, M, I): G = the 93 lemmas; M = 19 attributes — the
6 invariant bits (0 linearity, 1 symmetry, 2 rank-preserving,
3 norm-preserving, 4 group-equivariant, 5 contraction-assoc) + 6
evidence-kind attributes (`kind-a` … `kind-undetermined`) + 7
source-repo attributes (`repo-lexlean` … `repo-uor-r4`). Every object
carries exactly one kind attribute and exactly one repo attribute,
plus the invariant bits of its mask. Sizes, computed by execution:
**objects 93, attributes 19, concepts 43, Hasse edges 93.**
Canonical address of a lemma = lectic index of its own object-concept
(the concept whose intent is the Galois closure of the lemma's row);
address equals concept-index. Stored values in
`lattice/qlb-lemmas.rkt` were recomputed by `lattice/qlb.rkt` and
match (see §9). Concept list, Hasse edges, and the full address table
follow, copied verbatim from the computed output
(`/tmp/qlb-dump.txt`, `/tmp/qlb-run3.txt`).
### 6.1 Concept list (43 concepts, lectic order)

```
C0 intent=() extent-size=93 extent=(QLB-001 QLB-002 QLB-003 QLB-004 QLB-005 QLB-006 QLB-007 QLB-008 QLB-009 QLB-010 QLB-011 QLB-012 QLB-013 QLB-014 QLB-015 QLB-016 QLB-017 QLB-018 QLB-019 QLB-020 QLB-021 QLB-022 QLB-023 QLB-024 QLB-025 QLB-026 QLB-027 QLB-028 QLB-029 QLB-030 QLB-031 QLB-032 QLB-033 QLB-034 QLB-035 QLB-036 QLB-037 QLB-038 QLB-039 QLB-040 QLB-041 QLB-042 QLB-043 QLB-044 QLB-045 QLB-046 QLB-047 QLB-048 QLB-049 QLB-050 QLB-051 QLB-052 QLB-053 QLB-054 QLB-055 QLB-056 QLB-057 QLB-058 QLB-059 QLB-060 QLB-061 QLB-062 QLB-063 QLB-064 QLB-065 QLB-066 QLB-067 QLB-068 QLB-069 QLB-070 QLB-071 QLB-072 QLB-073 QLB-074 QLB-075 QLB-076 QLB-077 QLB-078 QLB-079 QLB-080 QLB-081 QLB-082 QLB-083 QLB-084 QLB-085 QLB-086 QLB-087 QLB-088 QLB-089 QLB-090 QLB-091 QLB-092 QLB-093)
C1 intent=(repo-uor-matmul) extent-size=5 extent=(QLB-086 QLB-087 QLB-090 QLB-092 QLB-093)
C2 intent=(repo-compression) extent-size=14 extent=(QLB-050 QLB-051 QLB-052 QLB-053 QLB-054 QLB-055 QLB-056 QLB-057 QLB-058 QLB-059 QLB-060 QLB-080 QLB-081 QLB-082)
C3 intent=(repo-lexlean-mcp) extent-size=18 extent=(QLB-026 QLB-027 QLB-028 QLB-029 QLB-030 QLB-031 QLB-032 QLB-033 QLB-034 QLB-035 QLB-036 QLB-037 QLB-038 QLB-039 QLB-076 QLB-077 QLB-078 QLB-079)
C4 intent=(repo-prismpm) extent-size=16 extent=(QLB-040 QLB-041 QLB-042 QLB-043 QLB-044 QLB-045 QLB-046 QLB-047 QLB-048 QLB-049 QLB-071 QLB-072 QLB-073 QLB-074 QLB-075 QLB-089)
C5 intent=(repo-lexlean) extent-size=35 extent=(QLB-001 QLB-002 QLB-003 QLB-004 QLB-005 QLB-006 QLB-007 QLB-008 QLB-009 QLB-010 QLB-011 QLB-012 QLB-013 QLB-014 QLB-015 QLB-016 QLB-017 QLB-018 QLB-019 QLB-020 QLB-021 QLB-022 QLB-023 QLB-024 QLB-025 QLB-061 QLB-062 QLB-063 QLB-064 QLB-065 QLB-066 QLB-067 QLB-068 QLB-069 QLB-070)
C6 intent=(kind-undetermined) extent-size=3 extent=(QLB-009 QLB-048 QLB-060)
C7 intent=(kind-undetermined repo-compression) extent-size=1 extent=(QLB-060)
C8 intent=(kind-undetermined repo-prismpm) extent-size=1 extent=(QLB-048)
C9 intent=(kind-undetermined repo-lexlean) extent-size=1 extent=(QLB-009)
C10 intent=(kind-e) extent-size=4 extent=(QLB-022 QLB-033 QLB-053 QLB-082)
C11 intent=(kind-e repo-compression) extent-size=2 extent=(QLB-053 QLB-082)
C12 intent=(kind-e repo-lexlean-mcp) extent-size=1 extent=(QLB-033)
C13 intent=(kind-e repo-lexlean) extent-size=1 extent=(QLB-022)
C14 intent=(kind-d) extent-size=8 extent=(QLB-017 QLB-018 QLB-027 QLB-031 QLB-032 QLB-043 QLB-044 QLB-056)
C15 intent=(kind-d repo-compression) extent-size=1 extent=(QLB-056)
C16 intent=(kind-d repo-lexlean-mcp) extent-size=3 extent=(QLB-027 QLB-031 QLB-032)
C17 intent=(kind-d repo-prismpm) extent-size=2 extent=(QLB-043 QLB-044)
C18 intent=(kind-d repo-lexlean) extent-size=2 extent=(QLB-017 QLB-018)
C19 intent=(kind-c) extent-size=6 extent=(QLB-020 QLB-030 QLB-039 QLB-042 QLB-049 QLB-057)
C20 intent=(kind-c repo-compression) extent-size=1 extent=(QLB-057)
C21 intent=(kind-c repo-lexlean-mcp) extent-size=2 extent=(QLB-030 QLB-039)
C22 intent=(kind-c repo-prismpm) extent-size=2 extent=(QLB-042 QLB-049)
C23 intent=(kind-c repo-lexlean) extent-size=1 extent=(QLB-020)
C24 intent=(kind-b) extent-size=25 extent=(QLB-013 QLB-015 QLB-019 QLB-025 QLB-029 QLB-037 QLB-040 QLB-041 QLB-045 QLB-052 QLB-055 QLB-069 QLB-070 QLB-071 QLB-074 QLB-075 QLB-083 QLB-084 QLB-085 QLB-086 QLB-087 QLB-088 QLB-089 QLB-090 QLB-091)
C25 intent=(kind-b repo-uor-r4) extent-size=1 extent=(QLB-088)
C26 intent=(kind-b repo-uor-matmul) extent-size=3 extent=(QLB-086 QLB-087 QLB-090)
C27 intent=(kind-b repo-hologram) extent-size=4 extent=(QLB-083 QLB-084 QLB-085 QLB-091)
C28 intent=(kind-b repo-compression) extent-size=2 extent=(QLB-052 QLB-055)
C29 intent=(kind-b repo-lexlean-mcp) extent-size=2 extent=(QLB-029 QLB-037)
C30 intent=(kind-b repo-prismpm) extent-size=7 extent=(QLB-040 QLB-041 QLB-045 QLB-071 QLB-074 QLB-075 QLB-089)
C31 intent=(kind-b repo-lexlean) extent-size=6 extent=(QLB-013 QLB-015 QLB-019 QLB-025 QLB-069 QLB-070)
C32 intent=(kind-a) extent-size=47 extent=(QLB-001 QLB-002 QLB-003 QLB-004 QLB-005 QLB-006 QLB-007 QLB-008 QLB-010 QLB-011 QLB-012 QLB-014 QLB-016 QLB-021 QLB-023 QLB-024 QLB-026 QLB-028 QLB-034 QLB-035 QLB-036 QLB-038 QLB-046 QLB-047 QLB-050 QLB-051 QLB-054 QLB-058 QLB-059 QLB-061 QLB-062 QLB-063 QLB-064 QLB-065 QLB-066 QLB-067 QLB-068 QLB-072 QLB-073 QLB-076 QLB-077 QLB-078 QLB-079 QLB-080 QLB-081 QLB-092 QLB-093)
C33 intent=(kind-a repo-uor-matmul) extent-size=2 extent=(QLB-092 QLB-093)
C34 intent=(kind-a repo-compression) extent-size=7 extent=(QLB-050 QLB-051 QLB-054 QLB-058 QLB-059 QLB-080 QLB-081)
C35 intent=(kind-a repo-lexlean-mcp) extent-size=10 extent=(QLB-026 QLB-028 QLB-034 QLB-035 QLB-036 QLB-038 QLB-076 QLB-077 QLB-078 QLB-079)
C36 intent=(kind-a repo-prismpm) extent-size=4 extent=(QLB-046 QLB-047 QLB-072 QLB-073)
C37 intent=(kind-a repo-lexlean) extent-size=24 extent=(QLB-001 QLB-002 QLB-003 QLB-004 QLB-005 QLB-006 QLB-007 QLB-008 QLB-010 QLB-011 QLB-012 QLB-014 QLB-016 QLB-021 QLB-023 QLB-024 QLB-061 QLB-062 QLB-063 QLB-064 QLB-065 QLB-066 QLB-067 QLB-068)
C38 intent=(contraction-assoc repo-uor-matmul) extent-size=2 extent=(QLB-090 QLB-092)
C39 intent=(contraction-assoc kind-a repo-uor-matmul) extent-size=1 extent=(QLB-092)
C40 intent=(rank-preserving kind-b repo-hologram) extent-size=1 extent=(QLB-091)
C41 intent=(linearity contraction-assoc kind-b repo-uor-matmul) extent-size=1 extent=(QLB-090)
C42 intent=(linearity symmetry rank-preserving norm-preserving group-equivariant contraction-assoc kind-a kind-b kind-c kind-d kind-e kind-undetermined repo-lexlean repo-prismpm repo-lexlean-mcp repo-compression repo-hologram repo-uor-matmul repo-uor-r4) extent-size=0 extent=()
```

Notes: C0 is the top concept (empty intent, all 93 objects). C42 is the bottom concept (full intent, empty extent — no object carries all 19 attributes; the six kind attributes are mutually exclusive, so their meet is empty). The only concepts carrying invariant-bit attributes are C38–C41, the four LCF-model rows: C38 `(contraction-assoc repo-uor-matmul)` = {QLB-090, QLB-092}, C39 `(contraction-assoc kind-a repo-uor-matmul)` = {QLB-092}, C40 `(rank-preserving kind-b repo-hologram)` = {QLB-091}, C41 `(linearity contraction-assoc kind-b repo-uor-matmul)` = {QLB-090}. Every other concept intent is a kind/repo combination only — i.e. no extracted LexLean/PrismPM/mcp/compression object is recorded as carrying any of the 6 invariant bits. That is a finding, not a gap in the computation.

### 7. Hasse cover edges (93 edges, parent -> child, parent intent ⊂ child intent)

```
7 -> 42
8 -> 42
9 -> 42
11 -> 42
12 -> 42
13 -> 42
15 -> 42
16 -> 42
17 -> 42
18 -> 42
20 -> 42
21 -> 42
22 -> 42
23 -> 42
25 -> 42
28 -> 42
29 -> 42
30 -> 42
31 -> 42
34 -> 42
35 -> 42
36 -> 42
37 -> 42
39 -> 42
40 -> 42
41 -> 42
26 -> 41
38 -> 41
27 -> 40
33 -> 39
38 -> 39
1 -> 38
5 -> 37
32 -> 37
4 -> 36
32 -> 36
3 -> 35
32 -> 35
2 -> 34
32 -> 34
1 -> 33
32 -> 33
0 -> 32
5 -> 31
24 -> 31
4 -> 30
24 -> 30
3 -> 29
24 -> 29
2 -> 28
24 -> 28
24 -> 27
1 -> 26
24 -> 26
24 -> 25
0 -> 24
5 -> 23
19 -> 23
4 -> 22
19 -> 22
3 -> 21
19 -> 21
2 -> 20
19 -> 20
0 -> 19
5 -> 18
14 -> 18
4 -> 17
14 -> 17
3 -> 16
14 -> 16
2 -> 15
14 -> 15
0 -> 14
5 -> 13
10 -> 13
3 -> 12
10 -> 12
2 -> 11
10 -> 11
0 -> 10
5 -> 9
6 -> 9
4 -> 8
6 -> 8
2 -> 7
6 -> 7
0 -> 6
0 -> 5
0 -> 4
0 -> 3
0 -> 2
0 -> 1
```

### 8. Canonical lemma address table (93 rows: id concept-index address)

```
QLB-001 37 37
QLB-002 37 37
QLB-003 37 37
QLB-004 37 37
QLB-005 37 37
QLB-006 37 37
QLB-007 37 37
QLB-008 37 37
QLB-009 9 9
QLB-010 37 37
QLB-011 37 37
QLB-012 37 37
QLB-013 31 31
QLB-014 37 37
QLB-015 31 31
QLB-016 37 37
QLB-017 18 18
QLB-018 18 18
QLB-019 31 31
QLB-020 23 23
QLB-021 37 37
QLB-022 13 13
QLB-023 37 37
QLB-024 37 37
QLB-025 31 31
QLB-026 35 35
QLB-027 16 16
QLB-028 35 35
QLB-029 29 29
QLB-030 21 21
QLB-031 16 16
QLB-032 16 16
QLB-033 12 12
QLB-034 35 35
QLB-035 35 35
QLB-036 35 35
QLB-037 29 29
QLB-038 35 35
QLB-039 21 21
QLB-040 30 30
QLB-041 30 30
QLB-042 22 22
QLB-043 17 17
QLB-044 17 17
QLB-045 30 30
QLB-046 36 36
QLB-047 36 36
QLB-048 8 8
QLB-049 22 22
QLB-050 34 34
QLB-051 34 34
QLB-052 28 28
QLB-053 11 11
QLB-054 34 34
QLB-055 28 28
QLB-056 15 15
QLB-057 20 20
QLB-058 34 34
QLB-059 34 34
QLB-060 7 7
QLB-061 37 37
QLB-062 37 37
QLB-063 37 37
QLB-064 37 37
QLB-065 37 37
QLB-066 37 37
QLB-067 37 37
QLB-068 37 37
QLB-069 31 31
QLB-070 31 31
QLB-071 30 30
QLB-072 36 36
QLB-073 36 36
QLB-074 30 30
QLB-075 30 30
QLB-076 35 35
QLB-077 35 35
QLB-078 35 35
QLB-079 35 35
QLB-080 34 34
QLB-081 34 34
QLB-082 11 11
QLB-083 27 27
QLB-084 27 27
QLB-085 27 27
QLB-086 26 26
QLB-087 26 26
QLB-088 25 25
QLB-089 30 30
QLB-090 41 41
QLB-091 40 40
QLB-092 39 39
QLB-093 33 33
```

## 9. Verification (exact commands, real outputs)

All run from `~/workspace/zeta-mirror/` unless noted. Racket 8.10, SBCL 2.2.9.

```
$ racket lattice/qlb.rkt
=== QLB FCA context ===
objects (G) = 93 lemmas
attributes (M) = 19
concepts = 43
hasse edges = 93
counts by kind: ((a 47) (b 25) (c 6) (d 8) (e 4) (undetermined 3))
counts by repo: ((lexlean 35) (prismpm 16) (lexlean-mcp 18) (compression 14) (hologram 4) (uor-matmul 5) (uor-r4 1))
lemmas with an LCF thm: (QLB-090 QLB-091 QLB-092 QLB-093)
stored concept-index/address values: all match recomputation
EXIT=0

$ racket lattice/test-qlb.rkt
test-qlb: 0 failure(s) / 93 lemmas, 43 concepts, 93 Hasse edges
EXIT=0

$ sbcl --non-interactive --load lisp/uor_lcf_kernel.lisp
Minted thm 1: (CONTRACTION-ASSOC UOR-MATMUL-E8)
Minted thm 2: (BIT-EXACT-LUT HOLOGRAM-LUT-U8 256)
Certified UOR-MATMUL-E8 -> FCA bits #b100001
Certified HOLOGRAM-LUT-U8 -> FCA bits #b000100
uor-matmul-e8 -> uor-matmul-e8: :CERTIFIED (bits=#b100001)
uor-matmul-e8 -> hologram-lut-u8 (requiring assoc): :BOT-TRASH (lost=#b100001)
EXIT=0
```

Extraction greps (all read-only, from `~/workspace/.scratch/lexlean-extract/`): `grep -n` line pins for every row in §4; `find … -name "*.lex.tex" | wc -l` = 115 (PrismPM stdlib); `grep -c "theorem{"` per `.lex.tex` file (lexlean-mcp Admission 89, Nfc 38, Security 13, Quality 15, Identity 106, Store 70, Observability 54, Effects 40, Profiles 38; compression Claims 53, Performance 64); `grep "^suite" model/ids.toml | sort | uniq -c` (LexLean ids suites, 519 total — already L-07). No builds or tests were run in any of the four UOR-Foundation repos.

## 10. What was NOT extractable, and why

- Hologram / UOR-Matmul / UOR-R4 Rust source: does NOT exist on this host and no public GitHub repo was found for them. Nothing was extracted from Rust source that is not here. Their representation is ONLY the 7 `SourceModule` manifest records (H-01..H-07), the 2 manifest `TensorSig` records (H-08/H-09), and the LCF Boyer-Moore applicative model (H-10/H-11). Per Ahmad 2026-11-28 ~02:17 PST the manifest is the authoritative spec source for those three, and the QLB lattice extension is the novel system built from those specs — but the underlying repos remain CLAIMS: no benchmark, architecture, or implementation claim from them is presented here as measured or implemented.
- No tensor operator, contraction expression, or geometric transformation was found implemented in the LexLean / PrismPM / lexlean-mcp / compression clones beyond the two LexLean spec items X-09 (`int_tensor` schema) and X-10 (`tensorMatches` decoder) and the PrismPM spec items X-14/X-15 (`prod-ir`/`prod-codegen`, Hologram v4 archive). No geometric-transformation implementation (rotation/equivariance operator) was found in any inspected source; the only group-equivariance content in the QLB is the LCF `rule-equivariance` derivation used by the model, and it mints no row of its own because no op instantiates it.
- Per-theorem enumeration: lexlean-mcp holds 400+ `theorem{` declarations across its `.lex.tex` sources and compression holds 200+; only family-representative rows (first theorem + count) are carried here (X-19, X-20, X-21). A full per-theorem table is future work, not claimed done.
- LexLean uninspected areas from the prior pass carry over unchanged: `tests/` (4,480 files), `examples/` (3,015), `bootstrap/` (1,233), `compiler/` (1,230), `stdlib/` (621) and the `language/` remainder were NOT content-searched. A lattice piece hiding in an example or test fixture cannot be ruled out.
- No (d) measured rows were added in this pass: no new runs were executed in the four repos, and no benchmark numbers were found beyond those already recorded (L-08/L-09, M-02/M-06/M-07, P-04/P-05, C-07). The compression claim-disposition doc (X-22) confirms no measurement receipt exists in its slice.
- R-09 (QLB-009) remains undetermined: the Racket typecheck status of `lattice.rkt` / `next-closure.rkt` at extraction time. This pass DID typecheck and run the new lattice files (`racket lattice/qlb.rkt` and `racket lattice/test-qlb.rkt`, both exit 0), which exercises those two modules as dependencies, but that is not a standalone re-verification of R-09 as recorded.

## 11. Files delivered by this pass

- `lattice/qlb-lemmas.rkt` — canonical lemma table, 93 `qlb-lemma` structs, `qlb-lemma-count` = 93.
- `lattice/qlb.rkt` — FCA context (93×19), 43 concepts, 93 Hasse edges, canonical address table, stored-index self-check (exits 1 on mismatch).
- `lattice/test-qlb.rkt` — 0 failures, exit 0.
- `audit/qlb-extraction.md` — this manifest.
