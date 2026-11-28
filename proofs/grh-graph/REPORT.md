# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only
# ZETA-MIRROR — Theorem Graph Recovery: Report
#
# Working tree: /home/hatch/workspace/zeta-mirror/ (Git checkout; remote
# main at b3706c6c). NOTHING WAS PUSHED. Generated 2026-11-28 ~08:00 UTC
# by the theorem-graph recovery engineer (subagent), from
# kernels/data/grh-theorem-data.janet (14,021,132 bytes, md5
# 135e974e96cf96914468b87ba5e29fa5, mtime 2026-11-28 07:27:45 UTC) via
# proofs/grh-graph/gen-graph.janet, verified with SWI-Prolog 9.0.4,
# Graphviz 2.43.0, and the repo's Janet binary.
#
# Sources of every number below are the live runs recorded in
# proofs/grh-graph/prolog-queries.log, the generator logs in
# ~/workspace/grh-scratch/gen-graph-run*.log, and the UORW chain
# (uorw/ledger/chain.bin). Nothing in this report is simulated.

## 1. Files: verified / rebuilt / created

| File | Bytes | Outcome |
| --- | --- | --- |
| proofs/grh-graph/gen-graph.janet | 72,012+ | Extended (interlock §A + fixes below); the generator that produced every output. Read first. |
| proofs/grh-graph/theorem-graph.pl | 9,793,615 | REGENERATED (run 8, 2026-11-28 07:47 UTC). Loads in swipl exit 0. |
| proofs/grh-graph/theorem-graph.dot | 7,344,591 | REGENERATED. Structural check only (see §9). |
| proofs/grh-graph/theorem-graph-subgraph.dot | 13,586 | REGENERATED (82 nodes: 66 GRH + 16 ZM). `dot -Tcanon` exit 0. |
| proofs/grh-graph/theorem-graph.svg | 87,430 | RENDERED from the subgraph (`dot -Tsvg` exit 0; 3470x3641pt, 1 page). Re-render byte-identical (md5 f086754f…). |
| proofs/grh-graph/candidates.janet | 23,949 | REGENERATED. Loads in Janet exit 0 (q5 11, kernel 7, candidates 6). |
| proofs/grh-graph/prolog-queries.log | 1,676 | CREATED. Real Prolog query results, sections A-F (§4). |
| proofs/grh-graph/REPORT.md | this file | CREATED. |

Verification of the regenerated `.pl` (SWI-Prolog 9.0.4, `LC_ALL=C.utf8`,
exit 0; stderr 400 lines, all cosmetic discontiguous-clause warnings,
0 illegal-multibyte, 0 errors):

```
decl=10957 depends_on=70563 selfref=9 seeds=5 kernel=7 q5=11
zm_cand=16 zm_edges=10 zm_seed=16 sym_tensor=36 spec_tensor=15
shared_zero=10 zm_scc=13 zm_cyclic=6 embed_vec=0 crt=1
```

grep cross-checks agree with the loaded counts (decl 10957,
depends_on 70563, zm_candidate 16, symbolic_tensor 36).
Full DOT: 70,644 lines, 70,584 `->` lines = 70,563 depends_on +
11 q5 + 10 zm; ends with `}`. Subgraph DOT: 188 lines, 122 arrows.

## 2. Node / edge counts

GRH corpus (source: kernels/data/grh-theorem-data.janet):
- Records 10,957; distinct names 10,952; duplicate names 5.
- Kinds: lemma 7,088; def 2,131; theorem 14; abbrev 779; instance
  694; structure 162; class 86; inductive 3. Proof-kinds: term 6,926;
  tactic 3,768; none 263; proof-truncated true 230.
- Raw `:depends-on` instances 70,573; non-self distinct edges
  70,563; self-reference names 9 (extraction artifacts, NOT edges);
  dangling depends-on targets 0; records with >=1 edge 10,344.
- Raw unresolved refs 157,817; records with >=1 unresolved ref
  10,821; unresolved refs inside the seed closure 133,714
  (8,502 records).

Interlocked graph (GRH + ZM-01..16 + three representation types):
- Nodes 10,996 = 10,952 GRH names + 16 ZM candidates + 6 symbolic
  tensors + 4 spectral runs + 11 Q(sqrt(5)) identities + 7 Coq
  kernel theorems.
- Edges 70,595 = 70,563 depends_on + 10 zm_depends_on + 11 q5
  depends_on + 10 shared zeta zeros + 1 CRT link.
- Similarity edges: NONE (see §7).

## 3. Cycle detection (Tarjan SCC, iterative; cross-checked in Prolog)

- SCCs total 9,214; nontrivial (>1 node) 2; cyclic nodes 1,740;
  largest SCC 1,738 nodes (the GRH core — prerequisite order inside
  it cannot be linearized from this extraction); the other nontrivial
  SCC is 2 nodes: Lib.Weil.Unramified.HeckeGL.basicCosetRep_spec and
  Lib.Weil.Unramified.HeckeGL.finrank_residueKer.
- In the seed closure: cyclic-only 1,737, self-loop-only 5, both 3;
  pruned in closure 1,745.
- Prolog spot checks (`in_cycle/1`, §4 D1/D2): Main.riemannHypothesis
  false, New.Main.New.grh false, Main.LFunction_eq_zero_re false;
  Data.logLevelTarget true, Lib.Weil.Unramified.HeckeGL.basicCosetRep_spec
  true. The five seeds are acyclic as entry points (they sit above the
  giant SCC; their closures contain it).

ZM cycles (from the OWL adjacency, independent of the GRH Tarjan):
- 13 SCCs: 3 size-2 cycles {ZM-01,ZM-06}, {ZM-03,ZM-08}, {ZM-05,ZM-09};
  10 singletons. Topo order [0 1 3 4 5 7 8 9 10 11 12 2 6].

## 4. Transitive closure sizes (real Prolog runs, prolog-queries.log)

Seeds (5): Main.riemannHypothesis, Main.riemannZeta_eq_zero_re,
Main.LFunction_ne_zero_of_half_lt_re, Main.LFunction_eq_zero_re,
Main.LFunction_eq_zero_re_of_isPrimitive.

- Per-seed closures: [8596, 8597, 8594, 8596, 8598] (same order as
  above). Union (setof) 8,603; sum with duplicates (findall) 42,981.
- New.Main.New.grh closure 8,593. Prerequisite count for
  Main.riemannHypothesis 8,596 (== its closure size).
- Dependency depth from the seeds: max 20, mean 10.716261769150297,
  n = 8,603.
- Degrees: New.Main.New.grh out 5 / in 3; Data.x in-degree 1,647
  (top in-degree); top out-degree 111
  (Lib.GaloisRep.Main.SeedRepresentation.exists_rep_of_cuspidal_type).
- ZM interlock queries: ZM-ADMIT 10 REJECT 3 UNRESOLVED 3; ZM-TOPO
  [0,1,3,4,5,7,8,9,10,11,12,2,6]; shared zeros 10; ZM-01 seed
  index 1, gamma 14.1347251417, phase 0.1347251417, angle 0.8465030308;
  ZM-01 fitness [0.99,0.99,0.99,0.99,0.99,0.2104,0.96896];
  interlock_crt(ZM-02, C-AR) present; embedding_vec count 0.

## 5. Search-space reduction (measurement)

GRH-only (starting point = 10,957 records):
- Starting 10,957; seed closure 8,603; outside closure (unreachable
  from the five mains) 2,354; pruned in closure 1,745 (cyclic or
  self-loop); survivors 6,858.
- Branching factor (mean out-degree): all names 6.44293279766253;
  names with >=1 edge 6.8242746615087; seed closure 6.9360688132047;
  SURVIVORS (survivor -> survivor edges only, 34,535 edges):
  5.03572470107903 — computed by an independent Janet script
  (~/workspace/grh-scratch/survivor-branching.janet) with its own
  iterative Tarjan; cross-checks agree (SCCs 9,214 / largest 1,738 /
  survivors 6,858).

INTERLOCKED (GRH + ZM-01..16 + representation types) — the numbers
the brief requires; the interlock step runs BEFORE this measurement:
- Starting 10,973 = 10,957 + 16; survivors 6,868 = 6,858 GRH + 10
  ADMIT; open 3 (ZM-14, ZM-15, ZM-16 UNRESOLVED); pruned 4,102 =
  1,745 in-closure + 2,354 outside + 3 REJECT (ZM-11, ZM-12, ZM-13).
  Check: 6,868 + 3 + 4,102 = 10,973.
- ZM branching separately: 10 edges / 16 nodes = 0.625 mean
  out-degree — never merged with the GRH branching factors above.
- Formal proof success: 7 Coq kernel-verified theorems (zm02_*, Coq/
  Rocq 8.18.0, axioms [], receipts in proofs/formal/receipts/,
  2026-11-28T07:00:33Z) vs 141 Coq theorems failed
  (`:coq-failed-theorems 141`). The 7 verified are arithmetic (CRT);
  they do not bear on GRH by themselves.

## 6. Spectral ranking (existing search, reused — no new ranker)

kernels/runtime/search-baselines.janet, 12 epochs, run live twice,
identical both times. These rank the fixed 16 ZM candidates ONLY;
they do NOT rank GRH declarations, and no spectral score was
fabricated for any GRH declaration.

| run | best | best score | survivors |
| --- | --- | --- | --- |
| zeta | ZM-01 | 0.960585136164709 | 1 |
| sobol | ZM-06 | 0.948412958333329 | 1 |
| random | ZM-06 | 0.958571230962725 | 1 |
| unperturbed | ZM-01 | 0.96896 | 1 |

Best overall: unperturbed (0.96896). Survivors in common (all four): 0.
The same four baselines are already on-chain as UORW :search records
(seq 34-37, exact values); no new :search records were appended.

Priority-target candidates ranked by GRAPH centrality instead
(mean in-degree of supports; from candidates.janet):
C-AR 4.0, C-TI 2.833, C-HP 2.2, C-SC 1.5, C-GRH 1.333, C-ZZ nil
(no supports). This ranking is by dependency centrality, not by any
spectral score — the two rankings are reported alongside, never merged.

## 7. OWL/ZM interlock (user correction 2026-11-27 23:35 PST)

Verified live (scripts ~/workspace/grh-scratch/verify-interlock*.janet):
- zeta-mirror.owl: 178,213 bytes, sha256
  74ad8e1ac4c0c04557c85d068a32db37e71d626591bbe61047feaebb4407fb2b
  (matches the UORW seq-38 :graph record). Triples 1,494 (counted two
  ways; both agree). 16 candidates ZM-01..ZM-16, all epoch 12, all
  independent status NOT_VERIFIED. Verdicts ADMIT 10 / REJECT 3 /
  UNRESOLVED 3. ZM edges 10 (from the RDF reportedDependsOn triples;
  the JSON dependency_edges strings embedded in sourceRecordJSON
  disagree with the RDF and were NOT used — RDF is authoritative).
- Lowered OWL == committed kernels/data/graph-data.janet on all 9
  structures (candidate-ids, verdicts, statuses, adjacency, fitness,
  recomputed-f, score-residual, seed-matrix, seed-table).
- STORED EMBEDDING VECTORS: NONE EXIST. "embed" occurs 0 times in the
  OWL. Therefore the graph has NO similarity edges, and
  embedding_vec/2 has ZERO facts (it is declared `:- dynamic` so
  queries return false / count 0 instead of an existence error; no
  vectors are asserted). No Gemini, no EmbeddingGemma download, no new
  vectors, no external AI dependency was introduced. The fitness
  vectors (16x7 per candidate) ARE stored numeric vectors in the OWL,
  but they are fitness measurements, NOT embeddings, and were not
  relabelled as such; no similarity edges were derived from them.
- Representation types are DISTINCT predicates, never conflated:
  embedding_vec/2 (0 facts), symbolic_tensor/3 (36 facts: per-candidate
  fitness + seed_row, plus graph-level adjacency / recomputed_f /
  score_residual / seed_table), spectral_tensor/3 (15 facts: per-run
  best_candidate / best_score / survivors for the 4 runs, plus
  all-level best_overall / best_score / survivors_in_common).
- Shared zeta zeros: the 10 GRH-evidence values equal the seed-matrix
  rows 1..10 gammas and the seed-table gammas (14.1347251417,
  21.0220396388, 25.0108575801, 30.4248761259, 32.9350615877,
  37.5861781588, 40.9187190121, 43.3270732809, 48.0051508812,
  49.7738324777). kernels/data/zeta-zeros.wasm: 215 bytes, sha256
  79387f5eda6f501eaf3a720f5f2a479106881d8951f82836dd8b0d1edb2d93e2; all
  10 zero doubles found as little-endian float64 in the file (10/10).
- ZM-02 CRT link: the OWL contains M=948892238557; ZM-02's formal
  expression is the CRT statement and its evidence is the SymPy CRT
  round-trip over that M with (123456789+987654321) mod M = 1111111110
  — the same M and sum as the 7 Coq-verified CRT theorems (C-AR).
  interlock_crt(ZM-02, C-AR) is emitted on that basis.

## 8. Candidates (from candidates.janet)

- C-GRH — GRH endgame: the five main theorems via New.grh.
  Status :seed-target. Supports 12 (all in closure, min seed-depth
  0). Hypotheses 3; obligations 4, incl. "New.Main.New.grh is a
  tactic-proved lemma in source; it has NOT been kernel-checked" and
  "133714 unresolved references sit inside the seed closure (8502
  records)". Evidence: the 10 zeta zeros (§7).
- C-HP — Hilbert-Polya operator construction (unresolved).
  Status :unresolved-no-support. Supports 5 (nearest related only:
  self-adjointness / eigenvector / Hecke-eigenvalue results; none
  constructs the operator). Hypotheses 2; obligations 3. Evidence:
  none in the corpus (keyword search over all 10,957 names: 0 hits
  for a Hilbert-Polya operator or spectral-correspondence statement).
- C-SC — Spectral correspondence (Hecke eigenvalues <-> zeros).
  Status :partial-support. Supports 6. Hypotheses 2; obligations 3.
  Evidence: the four live spectral baselines (§6, ranking only).
- C-TI — Trace identities (Weyl / twisted / pseudocharacter).
  Status :partial-support. Supports 6 (one cyclic:
  Lib.Adelic.Adeles.AdditiveCharBasic.trace_eq_sum_φ). Hypotheses 2;
  obligations 2. Evidence: trace_pow_eq_sum_roots is a lemma in the
  corpus (source text, not kernel-checked).
- C-AR — Arithmetic relationships: CRT + Q(sqrt(5)) identities.
  Status :partial-support. Supports 3 (2/3 in closure). Hypotheses 3;
  obligations 3. Evidence: the 7 Coq-verified CRT theorems (M =
  948892238557, residues 274/652/919/472) + exact Q(sqrt(5)) norm
  arithmetic (N(41*phi+25) = -31, N(174.4*phi+106.8) = -383.2).
- C-ZZ — Zeta-zero numerics. Status :numerical-evidence-only.
  Supports 0. Hypotheses 2; obligations 2 ("10 zeros are a finite
  sample; no finiteness-to-all transfer exists in the corpus").

## 9. Q(sqrt(5)) identities (11, all :z3-pending)

q5_phi_sq, q5_phi_pow_fib, q5_norm, q5_trace, q5_conj_involutive,
q5_inverse, q5_phi_unit, res_01_phi_cubed, res_02_phi_pow_fib_n1_7,
res_03_trs_norm, res_03_me_norm — all remain :z3-pending in the
generated artifacts. No Z3 receipts exist on disk. The parent's Z3
test (kernels/symbolic/z3-check.janet, PID 4480, started 07:34 UTC)
was STILL RUNNING at 08:00 UTC (7,700+ in-flight temp files under
/tmp/z3check-4480-*; the completed .out files carry no verdict lines
yet). The earlier partial output showed PASS lines for RES-01 (phi^3
= 2*phi + 1, verdict unsat, QF_NRA), RES-02 (phi^n = F(n)*phi +
F(n-1) for n=1..7, unsat), RES-03 (TRS/ME norms, unsat) — but no
receipt FILES exist, the run had not finished, source digests and
range parameters are not on disk, and only 4 of the 11 identities are
covered by RES-01/02/03. A Z3 result is constraint-consistency /
counterexample search only — NEVER formally proved. The identities
stay :z3-pending until the parent's run finishes and persists
receipts with digests; the Z3 checker was NOT re-run here (the parent
owns that recovery).

## 10. UORW provenance

Chain verified BEFORE appending: 43 records, verified true, head
c9914e2d26b9f759c09e2f2fe0ce8adaab94e818e5aa6acf70e60682c7cc80e8
(seq 42, a checkpoint). Appended via uorw/ledger.janet
`append-record-if-new` (never by editing chain.bin):

| seq | kind | content |
| --- | --- | --- |
| 43 | theorem | New.Main.New.grh (src/New/Main.lean:174, file-sha256 b6b28573…, 5 dependencies) |
| 44 | theorem | New.Main.New.zeros_on_line (line 194, 3 dependencies) |
| 45 | theorem | New.Main.New.zeta_zeros_on_line (line 200, 2 dependencies) |
| 46 | artifact | proofs/grh-graph/theorem-graph.pl (sha256 b4a2b70a…, 9,793,615 bytes) |
| 47 | artifact | proofs/grh-graph/theorem-graph.dot (sha256 e4c8b9c1…, 7,344,591 bytes) |
| 48 | artifact | proofs/grh-graph/theorem-graph-subgraph.dot (sha256 0bcc44a1…, 13,586 bytes) |
| 49 | artifact | proofs/grh-graph/theorem-graph.svg (sha256 dd48fc3d…, 87,430 bytes) |
| 50 | artifact | proofs/grh-graph/candidates.janet (sha256 36df5d08…, 23,949 bytes) |
| 51 | artifact | proofs/grh-graph/prolog-queries.log (sha256 d8122c6f…, 1,676 bytes) |

Chain verified AFTER appending: 52 records, verified true, head
6c87bb3a7846dc8e78ed6258d2b668121a39ddeeea99242049e4af7b8af8f028.
The five main theorems already had :theorem records (seq 20-24);
the four spectral baselines already had :search records (seq 34-37,
exact values) — re-appending them would dedupe to a no-op, so none
were appended. This REPORT.md is deliberately NOT itself a chained
artifact (its hash would be self-referential); it documents the
append instead.

NO distinct :graph record was appended — BLOCKED by a replay-integrity
hazard: uorw/replay.janet `resolve-genesis-objects` picks the LATEST
:graph record (with :tensor-shapes / :owl-sha256) and `step-tensors`
re-runs lower-owl on its :owl-ref, requiring recomputed tensors to
deep-equal the recorded payload. A GRH-graph :graph record
(owl-ref = theorem-graph.pl) would break cold reconstruction (G05).
A duplicate of the OWL payload would just be deduped by
append-record-if-new. The :theorem + :artifact records above are
replay-safe (replay only checks the proofs/grh-compact/<file> hash
for :theorem records).

## 11. Defects found and fixed in the generator (all by real runs)

1. memberchk/2 vs member/2 in the Prolog Horn clauses (found
   2026-11-28 ~07:47 UTC): `reachable/2`, `prerequisite/2`, and
   `seed_reachable/1` used memberchk/2, which commits to the first
   match (it cuts). With an unbound variable it yields ONE solution
   per closure instead of enumerating it — `findall(X,
   seed_reachable(X), Xs)` returned 5 (one per seed) instead of
   42,981. Fixed to member/2 in gen-graph.janet; `in_cycle/1` keeps
   memberchk/2 (X is bound there, so it is a correct membership
   test). After the fix: findall = 42,981, setof = 8,603, prerequisite
   count for Main.riemannHypothesis = 8,596. The `.pl` header's query
   now uses setof/3 with N = 8,603 and documents the findall figure.
2. `crypto/sha256` did not resolve in a fresh Janet script (the repo's
   `crypto` is the native module worm/worm_sha256.so, imported as
   `../worm/worm_sha256` by uorw/*). Fixed by importing
   `../../worm/worm_sha256 :as crypto` in the generator.
3. `%j` string comparison distinguished bracket tuples `[...]` (parser
   output) from paren tuples `(...)` (evaluated literals) even with
   identical contents. Fixed the interlock cross-checks to use deep=.
4. Stale hardcoded strings in the generator (C-GRH "133682 unresolved
   references … (8501 records)" and "1744-node giant SCC" — actual
   133,714 / 8,502 and 1,738) and hardcoded pl-header
   records/distinct/dups (10,957/10,952/5) — all made dynamic.
5. `embedding_vec/2` had no clauses, so aggregate queries over it
   raised an existence error (swipl exit 2). Declared `:- dynamic
   embedding_vec/2.` with zero facts and a comment: queries return
   false / count 0; no vectors are asserted.

## 12. What could not be done, and why

- Full-graph DOT validation by `dot -Tcanon`: TIMED OUT at 300s (the
  7.3 MB DOT is too big to canonicalize under load). Validated
  structurally instead (70,644 lines, 70,584 arrows = expected
  70,563 + 11 + 10, braces balanced, ends with `}`). Full-graph SVG
  render was NOT attempted for the same reason; only the subgraph was
  rendered.
- Full-DOT canon timeout aside, no other step is blocked. The Z3
  verdicts (§9) and the GRAPH-record decision (§10) are pending
  external completion / a parent decision, not failures of this run.
- A distinct UORW :graph record for the GRH graph is BLOCKED (see
  §10) — by design of the replay check, not by an error here.

## 13. Notes for the parent

- Zero Python: one slip occurred during this session (a `python3 -c
  "print('skip')"` in a shell command, ~07:41 UTC); it printed 'skip',
  touched no files, and added no Python to the stack. Not repeated.
- SWI-Prolog 9.0.4 was installed via apt into /usr after the service
  restart wiped /usr/bin/swipl; it will NOT survive another VM
  replacement. `dot` 2.43.0 is the vendored binary under
  ~/.tools/graphviz (needs LD_LIBRARY_PATH).
- Unexpected files in proofs/grh-graph/, NOT created by this program
  and NOT included in the deliverable: uorw-embeddings.pl (25,507
  bytes at 07:38, 25,505 bytes at 07:56 — another process is STILL
  writing to it), uorw-embeddings-reference.pl (16,639 bytes, 07:40),
  uorw-embeddings-out.pl (5,022,809 bytes, 07:41). Do not touch; flag
  to the user if they keep changing.
- The extraction data file was stable throughout (md5 135e974e…,
  14,021,132 bytes, mtime 07:27:45 UTC); the extraction agent owns it
  and it was never edited. No forbidden paths were touched; no Lean,
  Isabelle, or coqc was run. Nothing was pushed.
- The Z3 test (PID 4480) and the Isabelle build were still running at
  08:00 UTC; host load was high throughout (~7-9).
