<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->
# Production Convergence Report

**Directive:** Ahmad, 2026-11-28 ~02:29 PST — "Enter production convergence. No new architectural initiatives."
**Coordinator:** a37139e3 (7 parts). **Nothing was pushed by this coordinator. The production chain was not modified. The freeze seal was NOT recomputed.**

**Remote main at synthesis:** `6ae5f8fa` ("Isabelle2026 UORW session GREEN (main chat)"), 1,362 blobs.
Main moved three times during this convergence run: `e4bf0fd6` → `cff76b45` (QLB, pushed by the parent, verified) → `6ae5f8fa` (Isabelle, pushed by main chat). Push the convergence work onto **current** main, not `e4bf0fd6`.

**QLB has landed** (parent-verified + pushed as `cff76b45`, 26 files, 1,361 blobs): 93 lemmas, 43 concepts, QROM 27 qubits, Grover P = 0.9998420611002559, Lean + Coq circuit proofs exit 0, ATS2 tensor layer in `lexlean-ats.dats` (621 lines, patscc exit 0), demo chain 21 records verified. The freeze-seal precondition "QLB lands" is satisfied.

---

## Part 1 — BOTT-GALOIS independent reproduction: READY FOR PUSH AS-IS

**Verdict:** all 9 components reproduced green from scratch. No file broken; no fix needed.
**Source:** main chat coordinator a2eff381 delivery ("BOTT–GALOIS SYMBOLIC TENSOR KERNEL — Build Complete, All 9/9 Components Verified", completed 2026-11-28T10:16:46Z). Repro logs: `/tmp/repro/c1.log, c3.log, c4.log, c5.log, c6.log, c7a.log, c7b.log, c8.log, c9.log, c9-clean.log, c10a.log, c10b.log`.

| # | Component / command | Claimed | Reproduced | Exit |
|---|---|---|---|---|
| 1–2 | Tensor core + Clifford — `racket test-tensor-clifford.rkt` | 166 passed, 0 failed | **166 passed, 0 failed** (30 s). BM1 268,435,456 muls / 268,173,312 adds; BM2 4,608/4,032; BM3 blades 1 mul, 0 adds vs dense 100/84 | 0 |
| 3 | Fock — `racket test-fock.rkt` | 896 passed, 0 failed | **896 passed, 0 failed** (20 s). BM4 final state `((2 . 1))`, 5 ops | 0 |
| 4 | FCA — `racket test-tensor-fca.rkt` | 34 passed; 15 concepts, 23 Hasse edges | **34 passes, 0 failures; concepts=15 edges=23** (29 s) | 0 |
| 5 | Picat — `picat contract-path.pi` | exit 0, 11/11; B&B matches enumeration | **11 CHECK PASS, 0 FAIL, "ALL CHECKS PASSED"** (1 s). optimal 576 = greedy 576; optimal 4000 vs greedy 7000; cheapest 36 rejected, admissible 40 | 0 |
| 6 | Prolog — `swipl -s tensor-infer.pl -g run_tests -t halt` | exit 0 | **exit 0**; all 4 subtests pass | 0 |
| 7 | Coq 8.18.0 — clean rebuild, `coqc coq/Clifford.v`, `coqc coq/Contraction.v` | exit 0 both; 11 theorems, all Print Assumptions closed, zero Admitted | **exit 0 both** (11 s + 5 s); **7 + 4 = 11× "Closed under the global context"** | 0 |
| 8 | Alloy 6.2.0 — `java -jar org.alloytools.alloy.dist.jar exec -f tensor-shape.als` | exit 0, 4/4 SAT: 3 counterexamples + 1 valid run | **4/4 SAT** (40 s), each `1/1 SAT` | 0 |
| 9 | C11 — `make -C c11 test` | zero warnings, "ALL EXACT CHECKS PASS" | **exit 0; "ALL EXACT CHECKS PASS"**; BM1 int64 268,435,456 ops in 1.19 s exact, float max error 0.000e+00 vs bound 9.313e-10; BM2 4,608 → 576 (8×) | 0 |
| 10 | Provenance — `racket test-provenance.rkt`; `janet provenance.janet --check-vectors canonical-artifacts.txt` | Racket 0 failures; Janet exit 0; 5 hashes cross-checked | **"provenance: 0 failures"**; Janet **exit 0**; all **5/5 hashes match** on-disk records and system `sha256sum` | 0 |

Total sweep ~162 s (delivery said ~71 s; timing only, all green). Zero `sorry`/`Admitted` in the BOTT-GALOIS sources; zero `.py` under `lattice/`.

**Files (21 NEW, 5,276 lines; not on remote main `e4bf0fd6`):**

| File | Lines | SHA-256 |
|---|---|---|
| `lattice/tensor-expr.rkt` | 570 | `46842b0c4b412b09cd5fefc687b793200f3b93e2f4dd5a5662247853aade6942` |
| `lattice/clifford.rkt` | 295 | `37564ee047abaa39ba1acb98b02fbdf20fe00f458b0744c1deeba5de8ddd0a55` |
| `lattice/test-tensor-clifford.rkt` | 351 | `27f15d0f07dad2d252f4a5006e5383f816909a6b08662e37c9fac46c1fc2916c` |
| `lattice/fock.rkt` | 239 | `6f789f5e37fd1a82d2efb722878bd04b72d6fbf0b76c1931f0eaf6644995856c` |
| `lattice/test-fock.rkt` | 172 | `c6bfba537c67fb4d73c45e5c8401063a5cc3dc4ac2b940431ef6e6ce7ff50ba3` |
| `lattice/tensor-fca.rkt` | 230 | `5e28107462fc4c0989640413e77651e7823e5575de7f9f617d65572d084e69a7` |
| `lattice/test-tensor-fca.rkt` | 241 | `7b4f33cc17051083bc3a11be621682ce2ecba89280e3deb09d847c16b9ed425f` |
| `lattice/contract-path.pi` | 511 | `09d320ffbe6f4892ae32ab8869e352205046945f68c10c25a3bd74679cd8d128` |
| `lattice/tensor-infer.pl` | 271 | `5ddcb80559be6389f3f8c9d1453d6a162d26225da11d92fd8091cd7e1adf529c` |
| `lattice/coq/Clifford.v` | 283 | `1ecb9048cfff83e536248174d7e3077e4a1aa40564a6e91512840a7ecee28ce7` |
| `lattice/coq/Contraction.v` | 189 | `1c36ae460b7faf961051cd4f563b5e03c7014ba61e345ec9380a49ab9092b826` |
| `lattice/alloy/tensor-shape.als` | 120 | `16f06aac0ace0d3b35a0e6fa61392bc89ca3f76f691b12785b767a95b60543f3` |
| `lattice/c11/bott_galois.h` | 169 | `d5e31507b2353d08a56bb625b0f347b1eb53198d50dc913eaac717c28637d40c` |
| `lattice/c11/bott_galois.c` | 626 | `26224e011863df29c2d0edbfb15cc5fd442ab8d5dd25268bade317409982cb9d` |
| `lattice/c11/bench.c` | 537 | `af031951e7f3bfb9247c0554f9fe0643f1d344014438d5b4e1370157de98c663` |
| `lattice/c11/Makefile` | 28 | `57daa2ba48e5470404f6492e36e44c7c31166dfc489e2c7dd701aa4687f8cb79` |
| `lattice/provenance.rkt` | 155 | `b585910a146b5a5419122b2996219a751bf4a5cf6fb2c23608d7b1377a499c71` |
| `lattice/provenance.janet` | 141 | `62657dbf790fbbf62384beb231767c1ba11a149fda93c9e656c979e87a393694` |
| `lattice/test-provenance.rkt` | 138 | `031f934834faa4d8e3a2db179ba4516aeda684c7e8862c51fcf7b216729e3fc7` |
| `lattice/provenance-records.jdn` | 5 | `689b487006fd64dfcb041cca5ee453a22b3a9e4edb34a98fdc24d48bbd006879` |
| `lattice/canonical-artifacts.txt` | 5 | `7040b1787b6b61cb9ed083b00a764cee58b1cde2fb77eb62cc64a8496fd5285b` |

`lattice/compiler_manifest.rkt` (160 lines, `f4ef2c39…`) was modified by the build but is already on remote main, byte-identical — nothing to push for it. AGPL headers verified on all 19 code files; the 2 data files are machine-generated 5-line records, no header (noted, not a blocker).

**Open integration items (carried forward, NOT blockers — need a decision, not a silent edit):**
1. **Invariant mask discrepancy, confirmed on disk.** Three masks for the "same" matmul: `tensor-expr.rkt` BM1 = **53** (bits 0,2,4,5); manifest `op-uor-matmul` = **33** (bits 0,5); `tensor-fca.rkt` dense-matmul row = **{0,2,5,8} = 293** (bit 8 is an FCA-context attribute outside the 6-bit invariant mask; the delivery described it as "{0,2,5}" = 37, only its 6-bit projection).
2. **Record unification pending:** `tensor-fca.rkt`'s local `TensorOpSig` vs `tensor-expr.rkt`'s expression records; Bott-class symbol conventions differ between `clifford.rkt` (`M16(R)`-style) and `fock.rkt` (plain symbols). Both period-8 correct; no test fails.
3. **Prolog BM2 chain:** `test_chain` uses **4 tensors** (start `bm2_a` + steps `bm2_b, bm2_c, bm2_d`) over 3 steps; the brief specified 3 tensors (T1,T2,T3). Composition correct; only the count deviates.
4. Minor: Picat on this host is **3.9#12**, not 3.3 as the delivery stated (`.pi` ran green on 3.9). C11 "zero warnings" required `make clean` to genuinely re-verify (plain `make test` reused up-to-date objects); after clean rebuild it holds.

---

## Part 2 — LexLean lattice independent reproduction: REPRODUCED, CORRECTED, READY FOR PUSH

**Verdict:** all 5 parts reproduced by execution. Two corrections applied (Racket claim + SHA re-pin). Only 5 files edited, all in the LexLean set.

### (1) Alloy — REPRODUCED, verdict-for-verdict
`cd proofs/formal/alloy && ./run-alloy.sh` (Temurin JRE 21.0.13.1+2, jar sha256 `6b8c1cb5…` matches RESULTS.md). **Exit 0**, ~63 s. 40 commands: **23 SAT bounded counterexamples** (file 1: 4, file 2: 11, file 3: 8), **14 UNSAT** (10 + 2 + 2), **3 `run` commands SAT**. XML solutions under `/tmp/alloy-rerun/`: 23 check witnesses + 3 run instances, matching the SAT counts. Caveat: verdict-level only — per-witness atom details (e.g. `ClosedSetHasNormal` Concept$0) were NOT re-extracted from the XML.

### (2) Coq — REPRODUCED, all 4 files compile exit 0
`coqc --version` = **8.18.0** (already on host). Compiled in `/tmp/coq-lexlean` (nothing written into the repo): `coqc -Q . Formal LexleanLattice.v / LexleanEvidence.v / LexleanRealization.v / LexleanNextClosure.v` — **all exit 0**. Lemma count: **236 `Lemma` + 2 `Theorem` = 238** (coordinator's "236 lemmas" counts `Lemma` only — consistent). Forbidden commands: **zero in code** (grep hits are only the words inside header comments). `Print Assumptions` over 10 key theorems: **all 10 "Closed under the global context"**, `coqc` exit 0. (`cl_idempotent`/`cl_monotone` do not exist — real names are `cl_idem`/`cl_mono`.) `nextclosure_complete` **confirmed source-level only**: a `Definition` (LexleanNextClosure.v:464), file marks it "COMPLETENESS (UNPROVED — source-level statement only)".

### (3) Picat — REPRODUCED, then re-run after the kind correction
`~/workspace/.tools/picat/Picat/picat kernels/symbolic/lattice-search.pi`, **exit 0**. Fresh output = committed `lattice-search-run.log` body **byte-identical except the log's 6-line receipt header**: **44 concepts**, kind counts 29/11/6/8/3/3, spectral top-3 `[[0.204944650846871,2],[0.191963247953224,4],[0.185583872364595,32]]`, minimum cover size 1 (concept 39), `verified_composition([k110,k111])` = **false**, `verified_composition([k112])` = **true**, Galois idempotent/extensive true, p(20)=627, mismatches `[]`. After the R-09 kind correction the context changed; re-run (exit 0) and log regenerated. V2 vs V1 diff = **only 14 lines, all from R-09**: counts now 29/11/6/**9**/3/**2**; still **44 concepts**, same cover, same countermodels, same p(20)=627; spectral top-3 same ranks [2,4,32] with slightly shifted scores. A third run is byte-identical to V2 (deterministic).

### (4) Extraction manifest pins/kinds — CHECKED; R-row pins were stale, now fixed
- **R-07/R-08 SHAs match current files exactly**: Lisp scratch `669bee8c…` / 85 lines; `LatticeIssue.lean` `012c7017…` / 26 lines.
- **R-01–R-06 line pins were stale** (files grew after extraction). Re-measured by `grep -n` + numbered reads and corrected; all new pins verified to land on the named constructs.
- **Kinds:** Picat confirms the counts; the three (e) rows (L-13, M-08, C-04) are honestly recorded as the repos' own gates, "not re-executed". R-09's kind change (undetermined → (d)) is the only kind change; remaining undetermined rows are P-09 and C-11.
- **NOT re-verified by this part (labelled):** the L/M/P/C rows' pins against the four scratch clones and the four pinned HEADs (no git commands run in the scratch clone dirs, per a security flag on the manifest's §8–§10 commands); R-08 Lean "compiles exit 0" (no `lean`/`lake`/`elan` on PATH).

### (5) canonical.janet + uorw suite — REPRODUCED, additive-only confirmed
Diff vs **both** baselines (`56049b5` and remote main `e4bf0fd6`, identical 270-line files): **purely additive** — two hunks only, both additions, zero modified/deleted lines: (i) 80-line comment + `lexlean-mapping` / `lexlean-mapping-keys` / `lexlean-kind-statuses` / `validate-lexlean-payload` block appended after line 253; (ii) one inserted call `(validate-lexlean-payload kind payload)` at the end of `validate-payload`. The new function only errors or returns true, never mutates a payload, and only acts on payloads with `:mapping "lexlean-invariant-lattice"`; `canonical-bytes` / SHA-256 code (lines 164–186) untouched. `janet main.janet uorw verify`: **exit 0** — `uorw: 54 records, head 597f3a15…, verified true`. `janet uorw/tests/test-uorw.janet`: **exit 0, CHECKS 102/102 FAILURES 0**, chain-id `ceb3619f…`.

### Correction (a) — "Racket vanished / typecheck UNVERIFIED" is WRONG, corrected
Verified (Racket v8.10 [cs], `/usr/bin/racket`): `racket lattice/lattice.rkt`, `lattice/next-closure.rkt`, `lattice/hasse.rkt`, `lattice/lexlean-chain.rkt`, `lattice/compiler_manifest.rkt` — **all exit 0**. `racket lattice/test-lattice.rkt` — exit 0, "lattice smoke: 0 failures"; `racket lattice/test-hasse.rkt` — exit 0, "hasse smoke: 0 failures".
**New finding on R-02:** a `/tmp` copy of `lattice.rkt` with the BotTrash `cond` clause deleted **also typechecks (exit 0)** — the `[else (error ...)]` clause covers exhaustiveness. The manifest's parenthetical ("omitting the BotTrash branch is stated to fail typecheck") was wrong twice over: the file comment never states that, and the test shows it does not fail. What occurrence typing does enforce is the per-branch narrowing in the intact file. Both docs now state this nuance.
Edits: manifest §2 intro rewritten (VERIFIED); R-02 row (pins 62–76 → 69–85; evidence replaced with the tested outcome); R-09 row kind **undetermined → (d)**; §8 counts **(d) 8→9, undetermined 3→2** (total still 60); §9 R-09 bullet rewritten. Mapping: D-2 section rewritten as a dated correction; §7 D-2 bullet corrected; M8 now lists only P-09, C-11; §4.1 R-09 row → kind (d), R-02 row → tested outcome; Appendix B item 8 rewritten as RUN with results. Picat cascade (context encodes R-09's kind): `lattice_context.pi` header counts + `row('R-09', [5,10,17])` → `[3,10,17]`; `lattice-search.pi` header comment + expected-counts print; `lattice-search-run.log` regenerated from the fresh V2 run. **Deliberate exception:** the R-09/R-02 `:obligations` strings in §3.2 are NOT rewritten — that payload is covered by the quoted demo digest `07750608…` (seq 3). An annotation after the demo-result line states both entries are superseded and future appends must omit them. §3.3 and Appendix A strings were updated.

### Correction (b) — manifest SHAs re-pinned to CURRENT bytes
- `lattice.rkt`: `797206d2…` / 152 lines → **`1a3fb2acd5584318e75555267e3dabcb39f974e9605986b9be2187d590b9cb41` / 174 lines** (6,717 bytes; matches the mapping doc's re-pin).
- `next-closure.rkt`: `1ffedde0…` / 140 lines → **`798196dbf316e1f9c56e595f3aa0fa9adeb76594c8e4104502b762f125877f03` / 172 lines** (6,672 bytes). **Note: this does NOT match the mapping doc's re-pin (`71be0cf4…` / 143 lines) because the file grew 143→172 lines (fused `close-intent!` section) after the mapping was written (mapping 09:36, file mtime 09:49).** Per the task's "compute the actual current SHA-256s", the manifest carries the true current bytes — and the mapping doc's D-1 table, §3.3 `:oid`/`:bytes`, and D-1 pins (BITS-PER-WORD :16→:17, Concept :19→:20) were updated to the same current bytes so the two docs match.
- Manifest line pins re-measured and corrected: R-01 `21,25,28,31,38,46,53`; R-02 `69–85`; R-03 `91,104,110,117,123,131` (+ WORD-MASK line 91, galois-close 131–134); R-04 `141,154` (power-iter-top 154–174); R-05 `20,30,34,41,49,55`; R-06 `65,72,84,94,109,122,135` (all-concepts 135–144). All verified to land on the named constructs.
- Consequential: the manifest itself changed, so its hash changed (`6ca50e3c…` / 38,419 bytes / 283 lines → `4952bcca…` / 39,536 bytes / **288 lines**). The mapping doc's two recorded manifest values (§1 D-1 table, §3.1 `:oid`/`:bytes`) were updated to match. Also updated the mapping's D-1 `test-lattice.rkt` note (63 lines / old sha → 80 lines / `5082d56b…`).

### File list ready for push (paths + lines + SHA-256)

| File | Lines | SHA-256 |
|---|---|---|
| `audit/lexlean-invariants.md` | 288 | `4952bccacbf8d36928e6f18c007e481a795019e8578fcbe019e3f9a8b021b13a` |
| `audit/lexlean-uorw-mapping.md` | 983 | `07664b21c3f6ab196faffaab0b24c9039a935ae193dc523aedd7720565f778d9` |
| `proofs/formal/lexlean-lattice.svg` | 74 | `ff09e4bdc6d54e03c23108af8b1507c574f324c146e770e828844afe6dec4826` |
| `proofs/formal/alloy/lexlean-fca-lattice.als` | 239 | `4c2a7f647dc26c676741b9a84610638d8dd8029afd164f34a0981d5e701b8aa4` |
| `proofs/formal/alloy/lexlean-architecture.als` | 288 | `a5681fb4d1f3b748cfa43b23e7aa37864bd1d58202cc97860d5a05fb881d53ef` |
| `proofs/formal/alloy/lexlean-search.als` | 169 | `996c0bc0f561253032bdef756080e3daf3d9ebca31af1a52172c27b5fa43ad02` |
| `proofs/formal/alloy/run-alloy.sh` | 27 | `ea0ba29e4f747f101cb8bac8f0630be70c75697fe89253a984f0edc3b8546534` |
| `proofs/formal/alloy/RESULTS.md` | 239 | `6829f67f5b719bef973fc20977eccc48ce1c86b3796aaebcfc93037482b02f05` |
| `proofs/formal/coq/LexleanLattice.v` | 928 | `707cb14ce13943a571d9ff992b8571eeb6e21c0f62cda2eee41b96731a8dadeb` |
| `proofs/formal/coq/LexleanEvidence.v` | 485 | `5deb95f39c0295d526380a41a6e69c82f5612548954770330d75a7eb45218ad5` |
| `proofs/formal/coq/LexleanRealization.v` | 297 | `08224c16ff1ac4d3a7756580328abb31892fb9cac8c850ee042caf32a3dc98bf` |
| `proofs/formal/coq/LexleanNextClosure.v` | 874 | `712c953c28e9e025789038fade9bda6a0cbefe8e871aa70ccd17a14cfe28f23f` |
| `kernels/symbolic/lattice-search.pi` | 618 | `dbbdcf199c7b3a040f4e2f5a7841ab07f3b098602492a5b6cd5a911d4c758a51` |
| `kernels/symbolic/lattice_context.pi` | 199 | `a2fce87258eccd07389d26819869f1039f35588891931ed7d7bdacae2` |
| `kernels/symbolic/lattice-search-run.log` | 153 | `26412266a30a870deea23c816b6e48c9916b084338e17f5cdbf9518772dcbd6f` |
| `uorw/canonical.janet` | 351 | `5d5693e0435f9987854256f7cf511929cb4b5f5b011cee2aa20597c03a0a0768` |
| `lattice/lattice.rkt` | 174 | `1a3fb2acd5584318e75555267e3dabcb39f974e9605986b9be2187d590b9cb41` |
| `lattice/next-closure.rkt` | 172 | `798196dbf316e1f9c56e595f3aa0fa9adeb76594c8e4104502b762f125877f03` |
| `lattice/hasse.rkt` | 131 | `7c8041c28db7e6f7038cee6eb6d920c9cd75df88d39dc8233719b2ef2ae21a78` |
| `lattice/lexlean-chain.rkt` | 483 | `f6314d85f1bc73663b7e6e5138e063b4dd378b414d7510f5cb77a9a32ae12849` |
| `lattice/compiler_manifest.rkt` | 160 | `f4ef2c39078a8fda4915786c3852a876abba689e4ab93e17573a234a0be86537` |
| `lattice/test-lattice.rkt` | 80 | `5082d56b6cb2bfff02fd6ea1b9067950ed4bfd7065b31b9ad04ef8b64e4ffff5` |
| `lattice/test-hasse.rkt` | 83 | `7250fbc89355e505caeba26d49c8e6d43a1f80886ad33c2b831b41050d78c761` |

Flags before push: (i) `lattice/compiler_manifest.rkt` is main-chat-owned (BOTT-GALOIS provide-block, mtime 10:09) — confirm with main chat; (ii) `lattice/lexlean-ats.dats` + generated `.c` files are untracked but NOT in this list (ATS2 work, out of scope); (iii) the regenerated Picat log carries no AGPL header (preserves the coordinator's receipt format); all other edited files already carried AGPL-3.0-only headers, intact.

---

## Part 3 — Z3 checker runner repair (CHAIN-02): DONE, SUITE GREEN

**Result: `CHECKS 157/157 FAILURES 0`, exit 0 — twice in a row, bounded.** (The test file actually has 157 checks, not 124 as briefed — counted from the log.) Both memory assertions now pass with the limit genuinely enforced, and CHAIN-02 completes. Only file modified: `kernels/symbolic/z3-check.janet` (1,735 lines, SHA-256 `8888a7d00e0f2942…` measured at synthesis). Test file untouched.

### Prime suspect: REFUTED
Clean whole-repo grep: `proc-zombie?` and `proc-vmpeak-kb` **are defined** — `kernels/symbolic/z3-check.janet:131` and `:139`, the only definitions in the repo (used at :274/:279). The missing-function theory is wrong.

### Confirmed root causes (three, all with evidence)
**A. The 2 memory FAILs — a race, not a missing function.** The old poll loop slept a full interval *then* checked completion **before** memory. Measured: Z3's VmPeak exceeds 100 kB **1–5 ms after spawn** (max 42,024 kB) while a trivial query finishes fast enough on an idle box to already be a zombie at the first 50 ms poll → `:ok`. Load-dependent: it passed 10/10 in a probe while the box was loaded, failed in the earlier runs. **Fix (run-z3):** memory checked **before** completion every iteration; check runs **immediately after spawn** then at most **1 ms apart** (`step-s`, whatever `:poll-interval-s` says); **kernel backstop via `prlimit` RLIMIT_AS** (`--as=<limit>`, prlimit execs Z3 in place so the polled pid is the solver); signal-death-with-no-output (rc 134/137/139) and `prlimit: failed to execute` mapped to `:memory` / `:error` respectively. Verified **30/30 `:memory`** (20/20 + 10/10), both paths observed: poll-kill (rc 137) and RLIMIT loader segfault (rc 139 → `:memory`).
**B. The hang — infinite audit recursion in `check-zeta-06`, NOT the poll loop.** `check-zeta-06` unconditionally audits with a `truncation-boundary-6dp` variant that calls `check-zeta-06` itself, and `audit-discrepancy` runs every variant; `truncate-zeros-6dp` is a fixed point past 6dp, so it never terminates. `maybe-audit` (ZETA-01/02/05) had the same latent loop on any persistent failure. **Proof live in the run:** run-counter 1495 → 2059 → 2610 with the log frozen, newest `.smt2` files all zeta queries, janet alive in poll sleep spawning fresh Z3s. The "hung at CHAIN-02" attribution was a **stdio-buffering artifact**: the log froze at exactly **4096 bytes**, mid-line in the CHAIN-02 verdict print, while the process was actually in stage-2 ZETA-06 — the same freeze point as the reported runs. **Fix:** raw unaudited cores `check-zeta-01*/02*/05*/06*`; public checks audit once; **all audit variants call raw cores only** (hard rule documented in `audit-discrepancy`/`maybe-audit`). Verified: ZETA-06 returns in 0.12 s (`:artifact`, explains `alternate-index-origin`), corrupt ZETA-01 in 0.096 s (`:real-violation`, both variants false).
**C. Poll loop / timeout / reaping: verified NOT broken.** Sleeper test returns `:time`/5 in 2.00 s wall; `os/proc-kill` is SIGKILL by default; `os/proc-wait` reaps. Hardened anyway: **monotonic clock** for deadline/runtime (immune to wall-clock jumps) and an **absolute iteration cap** as backstop.

### Exact fix — `kernels/symbolic/z3-check.janet` only
Header + `run-z3` docstring (invocation paragraph); `mono-now` (L89), `prlimit-path` (L97); spawn argv with RLIMIT_AS (~L272–290); poll loop rewritten (~L310–355: memory-first, immediate check, 1 ms cadence, monotonic deadline, iteration cap); finished-branch result mapping (~L415–435). Zeta splits (L1405–1600): `check-zeta-01*/02*/05*/06*` raw cores + public wrappers; audit variants routed to raw cores.

### Bounded re-run (outer `timeout 600`, both finished in seconds)
- Run 1: `CHECKS 157/157 FAILURES 0`, exit 0 — log `/tmp/suite-20261128b.log`
- Run 2 (determinism check): `CHECKS 157/157 FAILURES 0`, exit 0, 2.4 s wall — log `/tmp/suite-20261128c.log`
- Memory: both PASS (`:memory`, code 6). Timeout: PASS (`:time`, code 5). **CHAIN-02: PASS** (holds + unsat; broken-seq variant PASS). RES-01/02/03: all PASS (holds, unsat, complete, both sub-checks). Stage-1 16/16, stage-2 6/6, gate PASS, audit PASS, receipts PASS, oracle PASS.

### The 11 Q(√5) identities — still `:z3-pending` (OPEN DECISION)
`proofs/grh-graph/gen-graph.janet` (untouched) still lists all 11 as `:z3-pending` — the checker writes no receipts to disk, so there are still no on-disk receipts. The 4 RES-backed ones now have **passing in-memory Z3 receipts** from this run (RES-01 → `res_01_phi_cubed`, RES-02 → `res_02_phi_pow_fib_n1_7`, RES-03 → `res_03_trs_norm` + `res_03_me_norm`). The other 7 (`q5_phi_sq`, `q5_phi_pow_fib`, `q5_norm`, `q5_trace`, `q5_conj_involutive`, `q5_inverse`, `q5_phi_unit`) have no dedicated Z3 check in the checker. **Open decision for the parent:** whether/how to record receipts or update gen-graph statuses. The worker did not change it, since flipping `:z3-pending` would claim on-disk receipts that don't exist. Check order (golden-ratio → norm/unit → resonance sums) was not altered.

### Caveats (labelled honestly)
- The original runs' hang mechanism is **confirmed in reproduction** (recursion proven live in the run, same 4096-byte freeze point), not directly observed in those runs.
- Residual ambiguity, documented in code: a genuine no-output solver crash (SIGSEGV/SIGABRT, rc 134/139) is also reported `:memory`; the VmPeak poll remains the primary mechanism for a solver that grows past its limit while running.
- Real gotcha found mid-fix: `slurp` returns a **buffer**, and `=` never equates a buffer with `""` — the first mapping clause missed 4/20 for that reason; fixed with length-based emptiness tests (then 20/20).
- One self-caught edit slip (dropped body lines in the ZETA-01 header edit) was repaired immediately and is verified by the green suite.

---

## Part 4 — AGPL header corrections at generation sources: 7 OF 7 RESOLVED

**Result: 7 of 7 flagged files resolved.** Nothing pushed. Zero Python in any file. Backups of both pre-regeneration outputs are in `/tmp/part4/` (ephemeral).

### 1. The 5 Coq `.aux` files — fix at the gate, by scoped exclusion (chosen option 2)
**Files** (all `COQAUX1` proof-timing data written by `coqc` next to the `.v` source; none tracked in git): `proofs/formal/coq/.KernelCheckNew.aux`, `.SpectralOracle.aux`, `.TheoremsFixed.aux`, `.UORWMachine.aux`, `.ZMCandidates.aux`. Note: 3 more `.aux` files exist now, created by concurrent builds *after* the flagging run: `lattice/coq/.Clifford.aux`, `lattice/coq/.Contraction.aux`, `proofs/formal/coq/.QLBCircuit.aux` (QLB-owned — file itself not touched).
**Why exclusion, not deletion:** `coqc` regenerates `.aux` beside the `.v` on every build and offers no flag to relocate it, so deleting them would re-fail the gate on the next build. The durable fix is to establish that generated Coq artifacts are not source the gate checks.
**Fix — `verify.sh`, lines 138–146** (473 lines, SHA-256 `447827b076abf6ad…` measured at synthesis), new case arm in the header-gate `case` (gate logic otherwise untouched; `bash -n verify.sh` passes). Exact pattern: `*/coq/*.aux`. Verified by direct pattern test: all 8 `.aux` paths SKIP; `KernelCheckNew.v` and `uorw-embeddings.pl` still CHECK. This also covers the QLB `.QLBCircuit.aux` by artifact class only — no QLB file was modified.
**DECISION ITEM for the parent:** this modifies the gate (an exclusion arm, not a weakening of the check itself). The worker chose the "establish generated artifacts aren't source" option the brief allowed and documented the exact pattern. Worth a conscious yes/no before the freeze seal.

### 2. `uorw-embeddings-out.pl` — generator now emits the header
**Fix — `proofs/grh-graph/uorw-embeddings.pl`, lines 222–231** (283 lines, SHA-256 `24771587b0b3d644…`). `ue_build/0` only builds in-memory vectors; the writer is `ue_write_embeddings/1`, so the header emission goes there (new `ue_write_agpl_header/1`, lines 228–231, writing the 3 `%` comment lines before `ue_write_ids`). The generator file already carried its own AGPL header; no algorithm, seeds, prefixes, modulus, or parity touched.
**Regeneration** (from `proofs/grh-graph/`, SWI-Prolog 9.0.4, exit 0; `ue_load_sources` deliberately NOT run — the 07:41 output has 0 `source_context` / 10933 `declaration_metadata` modes, proving the original build was graph-load + build + write only): `swipl -s uorw-embeddings.pl -g "ue_load_graph('theorem-graph.pl'), ue_build, ue_write_embeddings('uorw-embeddings-out.pl')" -t halt`. Result: `uorw-embeddings-out.pl` 5,022,809 → 5,022,977 bytes (+168 = the 3 header lines; 10,970 lines, SHA-256 `908d4e5480aec154…`), header present at lines 1–3, 10,967 `embedding/4` facts. Load-check: consulting the regenerated file yields 10,967 facts, exit 0. (Stderr shows pre-existing "Illegal multibyte Sequence" warnings from `theorem-graph.pl` reads; same class as before.)
**Material finding — one vector differs from the 07:41 file, and it is NOT caused by this edit.** `diff` backup-vs-regenerated shows the header plus exactly one changed line: `candidate('ZM-06')` (coords 37/38 added, 50 removed, 133 −12→−11, 216 added). Proof of neutrality: a re-run of the pre-edit generator logic (temp copy with the header call removed) to `/tmp/part4/uorw-embeddings-out.control.pl` is byte-identical to the regenerated output except the 3 header lines. The ZM-06 delta therefore comes from generator/graph state at build time (the generator file was still being rewritten 07:38→07:56 and `theorem-graph.pl` was regenerated 07:47, both after the 07:41 output). Diagnostic only, no fix attempted: vs `uorw-embeddings-reference.pl`, the mismatch set is identical before and after — `[ZM-01, ZM-05, ZM-06, ZM-11, ZM-13]` (the known 5/16 Part 5 discrepancy). No reference vectors altered.

### 3. `uc-trace-phi3.smt2` — generator now emits the header
**Fix — `proofs/grh-graph/uorw-compose.pl`, lines 874–875** (1,132 lines, SHA-256 `2413617608f618b0…`). Added the two `;` header lines at the top of the `uc_join_lines` list inside `uc_to_smt/2` (the SMT-text generator used by `uc_write_smt/2`, called by `uc_demo` line 1085). `;` comments are inert in SMT-LIB. Verified `uc_demo` writes no other file (`uc_record_derived` is in-memory `assertz` only; `uc_write_formal` is not called by `uc_demo`).
**Regeneration** (from `proofs/grh-graph/`, exit 0): `swipl -s uorw-compose.pl -g uc_demo -t halt`. Result: `uc-trace-phi3.smt2` 402 → 477 bytes (12 lines, SHA-256 `1f4a357b3501c389…`); `diff` vs the 08:27 backup is exactly the 2 added header lines. `z3 uc-trace-phi3.smt2` → `unsat` (the expected result), identical to `z3` on the backup (same `unsat` + same "model is not available" note from `(get-value (s5))` after unsat; only the line number shifted 10→12).

### 4. Header-gate re-run
**What was run:** the header-gate portion only — the exact stage-2 step-1 logic from `verify.sh` (same `find`, same skip arms, plus the new `*/coq/*.aux` arm), plus `bash -n verify.sh`. The full `./verify.sh` / `--gate-only` was **UNVERIFIED — not run** (it would execute the whole Janet test suite with 300 s timeouts per file, and the tree was changing under concurrent workers).
**Before:** 47 missing. **After:** 40 missing. **All 7 target files resolved** — the 5 original `.aux` now skipped as generated artifacts, the 2 regenerated outputs now headed (each contains exactly one `SPDX-License-Identifier: AGPL-3.0-only` line). The 40 remaining are out of scope and mostly concurrent-work artifacts: 9 QLB `audit/*.log`, QLB `QLBCircuit.{glob,vo,vos,vok}` + `.lia.cache`, lattice `Clifford/Contraction.{glob,vo,vos,vok}` + `.lia.cache` files, `.o`/binary, ATS `.c`, `.qi`, `funtan/test-lattice.lisp`, Alloy `.md`, `qlb-compose-run.log`, and 2 `probe-*-tmp.janet` files that appeared *during* the run — the tree is in flux, so the coordinator should re-run the gate on a quiesced tree before any freeze seal. Only the 4 intended files changed in the run window (2 generators, 2 outputs).

### Disclosure
One reflexive `python3 -c "print('skip')"` during setup. It printed `skip`, touched no files, and added no Python to the stack (same class of slip noted in `proofs/grh-graph/REPORT.md` §13). It was not repeated; no Python appears in any repo file, and all regeneration/verification used `swipl`, `z3`, `bash`, `diff`, and `grep` only.

---

## Part 5 — Embedding sign discrepancy: NOT RESOLVED (REFERENCE_COMPARE still FAILS)

**Bottom line: REFERENCE_COMPARE still FAILS. One half is solved (Fréchet/encoding — verified fix, not applied because the main chat is actively editing the file). The pure sign flips on 5 coordinates have no identifiable trigger inside the settled rule — per the task's step 5, the worker stopped rather than guessing. Nothing was pushed; no files in the real tree were modified.**

### 1. Traced divergence (token + coordinate + the two values)
Baseline (real tree, POSIX locale, SWI-Prolog 9.0.4, `swipl -s` with graph load + `ue_build` + `==/2` compare):

| Candidate | Coord | Built | Reference | Contributors (all must flip) |
|---|---|---|---|---|
| ZM-01 | 179 | +10 | −10 | `u:in` ×2, `u:same` ×2, `u:restricted` ×1 (unigrams, wt 2) |
| ZM-05 | 163 | +10 | −10 | `u:tensor` ×3, `u:rank` ×2 |
| ZM-06 | 54 | +7 | −7 | `u:antipodal` ×3, `b:angular/velocity` ×1 |
| ZM-11 | 161 | +6 | −6 | `u:uniform` ×2, `b:of/zeta` ×2 |
| ZM-13 | 163 | +25 | −25 | `u:tensor` ×5, `u:rank` ×7, `u:cp` ×1, `b:false/tensor` ×1 (built −1) |

Exact values ue_build computes (seed-37 hash `G`, even → positive): `u:in` G=13392, `u:same` G=33022, `u:restricted` G=9374, `u:tensor` G=14360, `u:rank` G=12782, `u:uniform` G=50324, `u:cp` G=12608, `u:antipodal` G=48944, `b:of/zeta` G=28052, `b:false/tensor` G=54805 (odd → built −1), `b:angular/velocity` G=40698. The reference requires the exact negation of every one of these. Coordinates, token multisets, weights and magnitudes all match — **only the sign bit differs**.

### 2. Why the sign flips cannot be fixed within the settled rule (step 5 — STOP)
- **Hash accumulation is correct.** Verified `ue_hash` against an independent Node implementation on all **2,125 distinct (namespace, token) inputs: 0 mismatches**. Seeds 17/37, prefixes `u:`/`b:`, modulus 65521, even-positive/odd-negative parity are all implemented exactly as specified.
- **The sign is not a function of the token.** Decisive proof: token `u:in` (G=13392, even) contributes **+2** in ZM-03 (coord 179: bigram `1/-` +1 plus `in` +2 = +3 = ref), ZM-06 (+2 ×2), ZM-08, ZM-09, ZM-10, ZM-12, ZM-15 — all matching the reference — but **−2** in ZM-01 (both occurrences). No function of (token), (token, coordinate), or (token hash values) can produce that; the same holds for the parity pairs (e.g. `u:mean` has the same (H17,G17) parities as `u:in` and does not flip).
- **No context feature separates flipped from non-flipped occurrences.** Tested and ruled out, occurrence by occurrence (28 flipped vs 9 non-flipped `in` occurrences plus bucket tables over all 16 candidates): prev/next tokens (strings and hash parities, seeds 17 and 37, prefixed and bare), trigram hashes, 15 concatenation templates (`token:prev/next/pos/part/glob/occ/doc/part-string`), part index/position/length, global index, occurrence number, field type, part-string and doc-id hashes, bucket predicates (nfeat, ndistinct, sum, all-positive, any-repeat — e.g. ZM-03 coord 66 and ZM-01 coord 179 share sum +10/all-positive/repeat yet only one flips; ZM-02 coords 40/42 sum +6 match while ZM-11 coord 161 sum +6 flips). Any global hash change (seed, multiplier, modulus, sign input) would flip ~half of all features, not 5 coordinates — and is forbidden anyway.
- **Prior work concurs:** the 2026-11-27 ~23:57 PST investigator reached the same point ("a genuine difference … in the sign for the tokens on those 5 coordinates … awaiting his direction").

### 3. Solved half — Fréchet / encoding (verified fix, NOT applied to the real tree)
ZM-06 had 7 diffs under POSIX locale; 6 are encoding, 1 is the sign flip above. Root cause: the file's bytes for "Fréchet" are proper UTF-8 (`C3 A9`, verified by `od`; the 2026-11-27 double-encoding fix is in place), but SWI-Prolog under this host's POSIX locale (`LC_CTYPE=POSIX`, `encoding` flag = `text`) reads é as **two U+FFFD (65533, 65533)**, producing mangled tokens `fr\uFFFD\uFFFDchet` (coord 38, +2), `point/fr\uFFFD\uFFFDchet` (37, +1), `fr\uFFFD\uFFFDchet/mean` (133, +1). With proper é=233 the features are `fréchet` (206, −2), `point/fréchet` (73, −1), `fréchet/mean` (248, −1) — exactly matching the reference diffs (206: −1→−3, 73: absent→−1, 248: 5→4, 133: −11→−12, 37/38: present→absent).
**Verified fix:** insert `:- encoding(utf8).` as line 4 of `proofs/grh-graph/uorw-embeddings.pl` (after the 3-line AGPL header, before the other directives). Verified in a `/tmp` copy under POSIX locale: the loaded atom's codes show `233` (was `65533,65533`), and the full diff collapses ZM-06 from 7 diffs to 1 (only coord 54). Equivalent workaround: run `swipl` with `LC_ALL=C.UTF-8`. **The worker did not apply this to the real file:** `uorw-embeddings.pl` was touched by the main chat at 10:33 UTC during the task, and `uorw-embeddings-out.pl` was regenerated at 10:34 UTC (it now carries Part 4's 3-line AGPL header). The coordinator should apply the one-line directive when the tree is quiet, then regenerate `out.pl` (preserving Part 4's header — `ue_write_embeddings` itself writes no header).

### 4. Regeneration / REFERENCE_COMPARE results
- Real tree, POSIX locale: 5 candidates mismatch (ZM-01/179, ZM-05/163, ZM-06/54+6 encoding, ZM-11/161, ZM-13/163); 11 candidates exact. **REFERENCE_COMPARE=FAIL.**
- With the encoding directive (verified in `/tmp` copy, POSIX locale) or `LC_ALL=C.UTF-8` (real tree): ZM-06 → 1 diff (54 only); the other four unchanged. **REFERENCE_COMPARE still FAIL** — 5 candidates, 5 single coordinates, all pure sign flips.
- `uorw-embeddings-out.pl` was **not** regenerated by the worker (Part 4 owns its header; it was regenerated by someone else at 10:34 UTC and still contains the built +10/+25/+6/+7 values, i.e. still FAIL).

### 5. Caveats / open questions
- **Reference SHA mismatch (unresolved):** the task states the authoritative reference SHA-256 is `b4f9d632…`, but the on-disk `proofs/grh-graph/uorw-embeddings-reference.pl` hashes to `cef6697f4434010e6ccb868e91ba7e668c545e1811984bc840e51230c2d93585`. No alternate copy exists on disk (searched `~/workspace`, `/tmp`, scratch; `proofs/grh-graph/` is untracked, 0 files in git HEAD, so no history to recover). The `9a9138fd…` in the reference header is the *source JSONL* SHA, not the file SHA. The reference was used as-is; if `b4f9d632…` is a different file, the sign analysis may need redoing against it.
- **What is still needed:** Ahmad's direction on the sign difference (as the prior investigator already flagged) — the reference requires a context-dependent sign that no rule within the settled parameters produces. Do not "fix" it by changing seeds/prefixes/modulus/parity, altering reference vectors, or fitting a hash to the 5 coordinates.
- All diagnostics were scratch only (`/tmp/diff1.pl`, `trace1/2.pl`, `ctx2/3/4.pl`, `numbers1.pl`, `hashdump.pl`+`hashcheck.js`, `buckets.pl`, `brute2.pl`, `/tmp/enctest2|3/`). Zero Python. No AGPL-headered files were modified by the worker.

---

## Part 6 — UORW replay incompatibility: RESOLVED (resolve step only)

**Verdict:** the resolve step is fixed. Scratch chain: both lexlean records resolve, 0 unresolved. Production chain unchanged and still verifies.

### 1. Where the resolve step was zeta-specific
In `uorw/replay.janet`, `step-resolve` (the `resolve-genesis-objects` step of `computational-replay`), two things were zeta-specific:
- **Hardcoded theorem base path** (old line 333): every `:theorem` was resolved as `root + "/proofs/grh-compact/" + :file`. A lexlean `:theorem` carries `:file` as a **repo-relative** content address (e.g. `proofs/formal/lean/LatticeIssue.lean`), so the resolver looked for `./proofs/grh-compact/proofs/formal/lean/LatticeIssue.lean`, which does not exist.
- **Mandatory zeta-pipeline gates**: the step demanded ≥1 artifact, ≥1 reconstructable theorem, ≥1 reconstructable graph record, and ≥1 reconstructable wasm record in *every* chain. A chain committing to no graph/wasm record failed by construction.
**What happens to a record it cannot resolve:** the record's name is pushed onto the `unresolved` array; `step-resolve` returns `{:ok false}`, `computational-replay` sets `failed-step` to `resolve-genesis-objects` and verdict `:reject`. Artifact resolution (`root/:ref` vs `:oid`) was already canonical and was not the problem.
Reproduced before the fix on the scratch chain: `3 unresolved: no reconstructable graph record…; no reconstructable wasm record…; theorem ValidIssue unreadable at ./proofs/grh-compact/proofs/formal/lean/LatticeIssue.lean` → `failed-step: resolve-genesis-objects`.

### 2. Exact change — only `uorw/replay.janet` (773 lines, SHA-256 `9f03e528ec032ace…` measured at synthesis; AGPL header already present, lines 1–2; no other file touched)
- **New helper `count-kind`, lines 282–289**: counts records of a kind in the chain.
- **New helper `resolve-theorem-file`, lines 291–325**: tries candidates in order — canonical `root/:file` first, legacy `root/proofs/grh-compact/:file` second. A candidate resolves **only** if it reads *and* its SHA-256 equals `:file-sha256`, so a stale file at one base can never shadow correct bytes at the other. Returns `{:path …}` or `{:error …}` naming what was tried.
- **Gates, lines 360–367**: each presence gate now fires only when the chain contains ≥1 record of that kind but none reconstructable (e.g. `(when (and (nil? graph-rec) (> (count-kind records "graph") 0)) …)`). Same messages, same behavior on any chain that has the kind — production behavior unchanged.
- **Theorem loop, lines ~379–384**: uses `resolve-theorem-file` instead of the single hardcoded path.
- **Detail count, line 417**: `(+ (length artifacts) (length theorems) 2)` → `(length resolved)` — the old formula overcounted by 2 on chains without graph/wasm. Production still reports 19, as before.
No new framework, no new record kinds, no SHA-256 / serialization / envelope change, no change to `uorw/canonical.janet`, no production-chain modification, nothing pushed. Zero Python.

### 3. Scratch-chain demo — both lexlean records resolve, chain verifies
Scratch chain at `/tmp/uorw-lexlean-demo/ledger` (NOT in `uorw/ledger`). Commands run from the repo root with `JANET_PATH=/home/hatch/workspace/zeta-mirror` and `~/workspace/.tools/janet-src/build/janet`:
- `janet /tmp/part6-demo.janet` — init + append lexlean `:artifact` R-05/R-06 (`:ref "lattice/next-closure.rkt"`, `:oid`/`:bytes` computed from **live** file bytes: 6672 bytes, `sha256:798196db…` — note: the mapping doc's pin `71be0cf4…`/5321 is stale, sha drift per mapping §1 D-1; the demo uses live bytes) and lexlean `:theorem` R-08 `ValidIssue` (payload verbatim from `audit/lexlean-uorw-mapping.md` §3.5; `:file-sha256 012c7017…` verified to match the live file). Output: `appended artifact seq=1 entry-hash=6ee5fb368374467c8812aeb6f83b8d9b85334e8e966cc7505a103f2f2b447477`; `appended theorem seq=2 entry-hash=5216669d3aef84eba52179edfb7de6c1dd304defd272a814a32d1271d1925413`; `verify-chain: objects=3 head=5216669d… verified=true`; `hash-replay: objects=3 head=5216669d… identical=true`, `head: seq=2` (entry-hashes identical before/after the fix — no hash change).
- `janet /tmp/part6-probe.janet /tmp/uorw-lexlean-demo/ledger .` — computational replay, after fix: `step: resolve-genesis-objects ok=true :: 3 records; 2 objects resolved, 0 unresolved` — **both lexlean records resolve**; `unresolved: 0`.
**Honest scope limit:** the scratch chain's full computational replay still ends `verdict: reject, failed-step: restore-lisp-machine` ("no lisp-eval oracle record; the Lisp evaluation is not committed"). That is expected and out of scope: steps 2–6 require the committed zeta pipeline state (lisp-eval oracle, graph/OWL, wasm, search, checkpoint with `:state-digest`), which a lexlean-only chain by design does not carry. Full computational ADMIT for a lexlean-only chain is therefore **UNVERIFIED / not achievable by a resolve-step fix alone** — the resolve step, which was the assigned job, passes with 0 unresolved.

### 4. Production chain still verifies (after the change)
- `janet main.janet uorw verify` → `uorw: 54 records, head 597f3a151fce1375232e0c009a84b473ea3ff489b704743049e88a7a591f114c, verified true`
- `janet main.janet uorw head` → `uorw: head seq 53 597f3a15…`
- `janet main.janet uorw replay` → `uorw: replay 54 records, identical true`
- Computational-replay probe before vs after the fix: **byte-identical except the per-run workdir pid** (`/tmp/uorw-recon-37978-1` → `/tmp/uorw-recon-38411-1`). Steps 1–5 all `ok=true`, step 1 still `54 records; 19 objects resolved, 0 unresolved`, transitions 5, legacy-records 17. Step 6 still fails with the **pre-existing** digest mismatch (`computed 6dc6c486… != committed ae8b797f…`) — present in the baseline run before the change, unchanged by it. **Production does not computationally ADMIT, before or after; that pre-existing state-digest mismatch is not a Part 6 item.**
- Existing suite: `janet test-uorw.janet` in `uorw/tests/` → **CHECKS 102/102, FAILURES 0**.
- Hygiene: touched only `uorw/replay.janet` (mtime check before editing: 05:26 UTC, untouched by the main chat during the work). `uorw/canonical.janet`, `uorw/ledger/chain.bin`, `.github/workflows/`, the 999 preserved originals, and `audit/freeze-k1-k124.jdn` were not modified. Scratch evidence in `/tmp`: demo script `/tmp/part6-demo.janet`, probe `/tmp/part6-probe.janet`, outputs `/tmp/part6-demo-before.txt`, `/tmp/part6-demo-after.txt`, `/tmp/part6-probe-scratch-before.txt`, `/tmp/part6-probe-scratch-after.txt`, `/tmp/part6-baseline-prod-replay.txt`, `/tmp/part6-after-prod-replay.txt`; scratch chain `/tmp/uorw-lexlean-demo/ledger`.

---

## Part 7 — Isabelle session finish + Coq CI confirm

### (a) Isabelle: FULL SESSION GREEN
**The worker ran no build itself, deliberately:** when it arrived (02:31 PST) the main chat was already running its final build (`timeout 1800 ./isabelle/build.sh -v`, started 02:31:10 PST, log `/tmp/isabelle_final_build6.log`) on this memory-constrained host (build.sh pins `-j1 -o threads=1`, JVM `-Xmx2g`). A second concurrent build would have contended for RAM/CPU and risked OOM-killing main's run. It monitored main's builds instead and independently verified the outcome (log + receipt + per-theory SHA-256 re-check). No theories added, no files modified by the worker, nothing pushed by the worker.
**Main-chat status read first:** `failing_step_in_list` passed at pt17 via `auto simp: set_filter`; failure had moved to `run_extends_valid_prefix` (UORW_Pipeline.thy line 252) — fixed in-file with `take` by `simp`, validity by `valid_chain_prefix[OF assms]`, joined with `conjI` (verified present in the file). Pipeline pt1–pt23 fixes and Canon pt3–pt20 green were already in the tree.
**Build 6 (02:31:10–02:37:04 PST, 5:54 elapsed) — FAILED on one line only.** All 7 supporting theories checked 100% (Canon 278.9s — its `enc_inj_flat` simp at line 402 took ~4.5 min but passed; Pipeline 4.08s, Machine 4.12s, Oracle 1.94s, Quarantine 8.73s, Search 0.75s). Only `UORW.thy` itself failed: `Outer syntax error (line 162 of ".../isabelle/UORW.thy"): command expected, but identifier print_axioms (line 162 ...) was found`. `print_axioms` is not a command in this Isabelle2026 installation. Main's fix (UORW.thy mtime 10:37:41 UTC, 8,800 → 9,181 bytes): the dependency-closure text block now states the axiom list is verified by grep, not by a diagnostic command, then `end`.
**Build 7 (started ~02:37 PST, finished 02:41:52 PST) — GREEN, exit 0.** Command (via repo script): `export PATH=~/workspace/.tools/isabelle/Isabelle2026/bin:$PATH && cd ~/workspace/zeta-mirror && timeout 1800 ./isabelle/build.sh -v` → `isabelle build -d isabelle -j1 -o threads=1 -o parallel_proofs=0 UORW`. `isabelle version` → `Isabelle2026` (verified). Session timing: `Finished UORW (0:03:41 elapsed, 0:01:56 cpu)`; total build 0:04:02. Per-theory: Chain 6.270s, Canon 176.567s, Pipeline 4.497s, Machine 7.066s, Oracle 4.759s, Quarantine 16.369s, Search 0.824s — all 100%. Receipt `isabelle/receipt.json` written (built_at `2026-11-28T10:41:53Z`, exit_code 0, 13 spec IDs: APPEND-001/002, PREV-001, QUAR-001, LINEAGE-001, DET-001, REPLAY-002, SPECTRAL-001–004, ORACLE-001/002). **The worker re-computed all 8 SHA-256s — every one matches the receipt byte-for-byte.** Main chat has since pushed this as `6ae5f8fa` (verified via API: remote main is `6ae5f8fa…`, message "Isabelle2026 UORW session GREEN (main chat)"). Caveat, from the theory text itself: CANON-001/002/003, REF-001, GENESIS-001, REPLAY-001 remain UNVERIFIED by design in this session (supporting lemmas only) — no green claim beyond the 13 listed IDs.

### (b) Coq CI: LATEST RUN FAILED — false positive, exact cause identified
Workflow `rocq_kernel_verification.yml`, via the GitHub API:

| Run | Commit | Created (UTC) | Conclusion |
|---|---|---|---|
| **46130549751 (latest)** | `90c6026a90f8` | 2026-11-28 09:27:18Z | **failure** |
| 46129744647 | `cea99cd9b609` (the workflow fix) | 09:17:07Z | **success** |
| 46127145470 | `461f75725170` | 08:43:34Z | failure |
| 46127021655 | `daec922f5c5e` | 08:41:54Z | failure |

The cea99cd9 workflow fix **did** go green (job `coq-verify` success) — the new failure came from the *next* push, `90c6026a`, which added `proofs/formal/coq/LexleanLattice.v` (+338 lines) plus lattice Racket files.
**Failing step (run 46130549751, job `coq-verify` 140934504833): step 6 "Check for forbidden proof terms" — failure. All other steps passed, including step 5 "Kernel-check KernelCheckNew.v" (coqc exit 0).** Exact cause, verified by fetching the file at that commit via the API and running the workflow's own regex: `LexleanLattice.v` **line 21** is a header comment reading `… No Admitted, no admit, no Abort, no Axiom. Stdlib only`. The workflow grep (`.github/workflows/rocq_kernel_verification.yml:69`) is `grep -rn --include='*.v' -E '^[[:space:]]*(Axiom|Admitted)[[:space:]]|admit\.|Abort|sorry'` — the `Abort` (and `sorry`) alternatives are **bare, unanchored**, so the word "Abort" in that comment matches and the step exits 1. The workflow's own comment claims it "match[es] the vernacular, not the word" to avoid header-comment false positives, but that is only true for the `Axiom`/`Admitted` alternatives. **This is a false positive: the file contains zero real forbidden proof terms** (the only `Admitted`/`admit`/`Axiom` hits in all 338 lines are that same comment line). The worker applied **no fix** — the task forbids modifying workflow files, and the file itself is lattice/QLB-adjacent. The fix is one of: (i) reword the line-21 comment to avoid the literal words, or (ii) anchor the workflow grep's `Abort`/`sorry` alternatives (e.g. require them as vernacular commands / exclude comments). Needs a coordinator/main-chat decision, then a re-run.
**Lean CI for comparison — GREEN:** latest run `46129623297`, job `verify`, commit `6ea78c5705b8`, created 2026-11-28 09:15:36Z, **success** (~24s). (The two earlier Lean failures on `461f75725170`/`daec922f5c5e` predate the current heads.)

---

## Pre-freeze checklist (what remains before the parent recomputes the freeze seal)

The freeze seal (`audit/freeze-k1-k124.jdn`) is recomputed ONLY after every source modification is complete. QLB has landed (`cff76b45`). The remaining items, in order:

1. **Push the convergence work onto current main (`6ae5f8fa`), read back byte-identical.** Files ready: Part 1 (21 new BOTT-GALOIS files, 5,276 lines), Part 2 (16 LexLean files + `uorw/canonical.janet`, corrected), Part 3 (`kernels/symbolic/z3-check.janet`), Part 4 (`verify.sh`, `proofs/grh-graph/uorw-embeddings.pl`, `proofs/grh-graph/uorw-compose.pl`, `proofs/grh-graph/uorw-embeddings-out.pl`, `proofs/grh-graph/uc-trace-phi3.smt2`), Part 6 (`uorw/replay.janet`). Use targeted pushes; the tree holds other agents' in-flight work (README rewrite, main chat's `receipt_check` + GENESIS-001).
2. **Decisions needed (do not guess — see the per-part sections):**
   - (a) BOTT-GALOIS invariant mask discrepancy (53 vs 33 vs 293) + record unification + Prolog BM2 4-tensor count.
   - (b) `verify.sh` `*/coq/*.aux` exclusion arm — conscious yes/no.
   - (c) Coq CI false positive — reword `LexleanLattice.v:21` comment, or anchor the workflow grep, then re-run CI.
   - (d) Q(√5) identities still `:z3-pending` — whether/how to record receipts or update `gen-graph.janet` statuses.
   - (e) Embedding sign discrepancy — REFERENCE_COMPARE still FAILS (5 pure sign flips, no identifiable trigger within the settled rule; needs Ahmad's direction). The Fréchet/encoding fix (`:- encoding(utf8).` as line 4 of `uorw-embeddings.pl`) is verified but NOT applied — apply it when the tree is quiet, then regenerate `out.pl` preserving Part 4's header. Reference SHA mismatch: task states `b4f9d632…`, on-disk file is `cef6697f…` — confirm which file is authoritative before redoing any sign analysis.
   - (f) Production chain does not computationally ADMIT (pre-existing step-6 digest mismatch `6dc6c486… != ae8b797f…`, present before Part 6, unchanged by it) — not a Part 6 item, but it is a production-revision fact.
3. **Re-run the FULL `./verify.sh` on a quiesced tree.** The last full run finished exit=8. The two stage-2 FAILs are individually fixed (Z3 now 157/157 green; headers 7/7 resolved), but no worker ran the full pipeline end-to-end — Part 4 ran only the header-gate portion, Part 3 ran only the Z3 test. A full run is the gate for the freeze seal. Re-run the header gate too: 40 missing files remain, mostly concurrent-work artifacts (QLB logs, `.vo`/`.glob`, etc.).
4. **Recompute the freeze seal.** After every source modification is complete and pushed: update the hardcoded expected count in `main.janet` `cmd-freeze` (5,762 → the new total; the count has moved — K111 36/36, BOTT-GALOIS + LexLean + QLB test files added), re-run `janet main.janet freeze`, verify (new freeze SHA, chain verifies, new head/count), then push (including the `main.janet` cmd-freeze change + freeze file + chain.bin).
5. **Out of this coordinator's scope, in flight elsewhere:** the root README rewrite (subagent c6bb5187, for main `6ae5f8fa`; convergence work NOT included); main chat's `receipt_check` + GENESIS-001.

## Explicit statements

- **Nothing was pushed by this convergence coordinator.** All 7 parts report local-only work.
- **The production chain was not modified.** It still verifies: 54 records, head `597f3a151fce1375232e0c009a84b473ea3ff489b704743049e88a7a591f114c`, verified true; replay identical; suite 102/102.
- **The freeze seal was NOT recomputed.** It waits for the push + the decisions + the full `./verify.sh` run above.
- **Zero Python in any deliverable file.** Three disclosed one-line slips (`python3 -c "print('skip')"`) occurred during setup across Parts 2 and 4 — each printed `skip`, touched no files, was not repeated, and no Python appears in any repo file.
- **UNVERIFIED (labelled, not claimed):** Alloy per-witness atom details (Part 2); R-08 Lean compile and L/M/P/C external-repo pins (Part 2); the full `./verify.sh` end-to-end (Part 4); full computational ADMIT for a lexlean-only chain (Part 6, out of scope); CANON-001/002/003, REF-001, GENESIS-001, REPLAY-001 in the Isabelle session (Part 7, by design).
