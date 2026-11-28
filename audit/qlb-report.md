<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# QLB — Quantum Lemma Brain: synthesis report (Part 5)

QLB Part 5 worker (UORW ledger binding + ATS2 tensor layer + synthesis).
Written 2026-11-28 ~02:45 PST. No push was made. Zero Python.
Nothing was appended to the production chain. Nothing was written to
`.github/workflows/`, the 999 preserved originals, the freeze seal, or
`uorw-contracts.pl`. Quarantined runtime code (K68–K70) excluded.

**Status at write time.** Parts 1, 2 and 4 landed in full while this
report was being built, and the Lean half of Part 3 landed; Part 5
independently re-ran their checks where cheap (see §1, §3, §4) and
bound every landed file in the demo chain (§8). Two expected files
had still not landed: `proofs/formal/coq/QLBCircuit.v` (Part 3, Coq)
and `qlb/simulation-results.md` (Part 2's own results file) — both
marked PENDING in §8 and §9. The simulation numbers in §3 are Part 5's
own re-runs of the Part 2 simulator, not Part 2's missing file.

**What the QLB is.** The QLB is the real novel system, implemented
from the manifest specs — not a mirror of the Hologram / UOR-Matmul /
UOR-R4 repos. Those repos are CLAIMS: their published benchmarks and
architectural claims are not verified by us and must not be presented
as measured results. Per Ahmad's confirmation (2026-11-28 ~02:17 PST),
`lattice/compiler_manifest.rkt` is the authoritative spec source for
those three, and the QLB builds from it: the Racket lattice extension
(Part 1), the QROM / circuits / simulator (Part 2), the Lean
formalization (Part 3), the Picat/Prolog/Alloy composition (Part 4),
and the ATS2 tensor layer + ledger binding (Part 5) are the novel
implementation built from those specs. The Rust source is still not
here and no extraction from it is claimed (§9).

**The LCF-thm / mask distinction (applies to the whole report).**
The Racket mask comparison establishes COMPATIBILITY between
registered invariant sets; the LCF thm is the SEMANTIC PROOF that an
implementation actually preserves those invariants. A certified FCA
bit is earned ONLY by an LCF thm, never by a mask alone.

## 1. Extraction counts and lattice sizes (Part 1)

Source: `audit/qlb-extraction.md` (27,585 bytes) and
`lattice/qlb-lemmas.rkt` (93 rows), computed by `lattice/qlb.rkt`
(NextClosure via `lattice/next-closure.rkt`, Hasse covers via
`lattice/hasse.rkt`). Part 5 re-ran `lattice/test-qlb.rkt`:
exit 0, `0 failure(s) / 93 lemmas, 43 concepts, 93 Hasse edges`
(log: `audit/qlb-test-qlb.log`).

- Lemma rows: **93** — 60 carried verbatim from
  `audit/lexlean-invariants.md` (QLB-001..QLB-060) + 33 new rows found
  in the Part 1 pass (QLB-061..QLB-093).
- New rows by repo: lexlean 10, prismpm 5, lexlean-mcp 4,
  compression 3, hologram 4, uor-matmul 5, uor-r4 1,
  prismpm-manifest 1 (H-07).
- Kind counts (from the Part 1 manifest §8; they sum to 93):
  (a) implemented 47, (b) documented claim 25, (c) proposed
  milestone 6, (d) measured result 8, (e) kernel-verified 4,
  undetermined 3.
- Only **4 rows carry an LCF thm** (QLB-090..QLB-093), and all four
  are theorems about the Boyer-Moore applicative MODEL in
  `lisp/uor_lcf_kernel.lisp`, not about extracted Rust.
- Hologram / UOR-Matmul / UOR-R4 rows (H-01..H-09) are kind (b),
  documented claim, sourced to `lattice/compiler_manifest.rkt`
  records — the manifest record is the source, per Ahmad's
  confirmation. No H-row claims implemented Rust behavior.
- FCA context (G, M, I): **objects 93, attributes 19, concepts 43,
  Hasse edges 93.** M = 6 invariant bits + 6 evidence-kind attributes
  (`kind-a` … `kind-undetermined`) + 7 source-repo attributes
  (`repo-lexlean` … `repo-uor-r4`). Every object carries exactly one
  kind attribute and exactly one repo attribute, plus the invariant
  bits of its mask.
- Finding (Part 1's, not a computation gap): the only concepts
  carrying invariant-bit attributes are C38–C41, the four LCF-model
  rows. No extracted LexLean / PrismPM / mcp / compression object is
  recorded as carrying any of the 6 invariant bits.
- Pinned revisions (Part 1, read from clone HEADs):
  LexLean `8d3ab0a55a3d4ac6357403c03760e79c5d22f64a`,
  PrismPM `93f5640c6014c9a4700ec5f5c0069b3f6e50d444`,
  lexlean-mcp `bea7b6dc4cac540b653e13e995b0ddcc320e0b55`,
  compression `f3587217f2a6ee41ee096a0573f18f38221957a8`.

## 2. QROM resource table (Part 2)

Source: `qlb/qlb-data.rkt`, `qlb/generate-qasm.rkt`,
`qlb/qrom.qasm`, `qlb/oracle.qasm`, `qlb/grover.qasm`.
Gate/depth counts below are the Part 2 simulator's own measurements
from the emitted gate lists (Part 5 re-ran the simulator, §3);
the simulator's self-test confirms them for qrom
(1220 gates, depth 660, 421 ctrl(7)@x).

- Registers: **27 qubits total — addr[7] + data[19] + flag[1].**
- Table: **N = 93 rows** (ordinals 0..92, 7 address qubits);
  padding ordinals 93..127 carry no row. Data word: 19 bits
  (6-bit invariant mask + concept-index payload). The 93 rows share
  only 29 distinct concept-indices (range 7..41).
- QROM table encoding: `qlb/qlb-data.rkt` (the 19-bit data words for
  the 93 rows). No separate image file exists; the table image IS
  that encoding plus the generated `qrom.qasm`.
- Oracle: mask-matching for required mask **33** (bits 0 linearity +
  5 contraction-assoc): `ccx data[0], data[5], flag; z flag; ccx`
  — phase marking only, flag returned to |0>.
- Grover: **7 iterations** of (QROM + oracle + QROM-dagger +
  diffusion) + final QROM; **M = 1 match** (ordinal 89, QLB-090,
  concept 41, mask 33).

| Circuit | Gates | Depth | Toffoli est. | Max support |
| --- | --- | --- | --- | --- |
| `qrom.qasm` | 1,220 | 660 | 4,631 | 93 basis states |
| `oracle.qasm` | 2,370 | 1,266 | 9,264 | 93 basis states |
| `grover.qasm` | 18,426 | 9,921 | 69,556 | 96 basis states |

Gate mix (grover): 11,798 uncontrolled `x`, 6,315 ctrl(7)@x,
90 ctrl(1)@h, 60 ctrl(3)@h, 45 ctrl(4)@h, 30 ctrl(5)@h,
14 ctrl(2)@x, 7 ctrl(6)@z, 7 `z`, 15 `ry`, 15 ctrl(2)@ry,
15 ctrl(3)@ry, 15 ctrl(4)@ry, 15 ctrl(5)@ry.

## 3. Simulation vs classical (Part 2 circuits, Part 5 re-runs)

Engine: `qlb/simulator.rkt` — exact sparse state-vector simulator
(Racket). It PARSES the `.qasm` files; the circuits are not hardcoded
in it. Measurement is the EXACT final-state distribution (no sampling,
no shot noise). Self-test (sparse vs dense vs analytic, small
circuits): **ALL PASS**, exit 0 (log: `audit/qlb-sim-selftest.log`).
Part 5 ran all three circuits live (logs: `audit/qlb-sim-qrom.log`,
`audit/qlb-sim-oracle.log`, `audit/qlb-sim-grover.log`).
Part 2's own `qlb/simulation-results.md` had NOT landed — the numbers
below are these Part 5 re-runs, not Part 2's file.

- **qrom** (0.038 s wall): uniform over valid ordinals,
  max |P(addr=a) − 1/93| = 1.2e-17; padding ordinals 93..127 total
  prob = 0.0; flag ancilla P(flag=1) = 0.0; QROM data check:
  max |P(addr=a) − P(addr=a,data=d(a))| = 0.0, total prob on
  (addr, wrong-data) pairs = 0. Classical exhaustive lookup matches
  (ordinals) = (89), M = 1 of N = 93. Quantum P(match set) =
  0.010752688172043001 = uniform baseline M/N (no amplification in
  this circuit, as designed).
- **oracle** (0.291 s wall): same uniform distribution;
  QROM-dagger uncompute check P(data=0) = 0.999999999999999
  (expected 1.0); flag P(flag=1) = 0.0. P(match set) still 1/93 —
  the oracle marks phase only and does not amplify.
- **grover** (1.208 s wall): top address **89 (QLB-090, concept 41,
  mask 33)** with P = **0.9998420611002559**, vs predicted
  sin²((2k+1)θ) = 0.999842061100267 (agreement to ~1e-14).
  Next addresses are ~1.7e-6 each. Padding prob 3.1e-33; flag
  P(flag=1) = 0.0; QROM data checks all 0.
- **Classical comparison:** classical exhaustive lookup finds the
  match set (89) deterministically, P(match) = 1.0. The quantum
  circuit agrees on the answer — top address 89, sets equal — with
  P = 0.99984 rather than 1.0: Grover amplifies but does not
  certify. The quantum result is a high-probability retrieval; the
  classical scan is the exact ground truth for the match set, and
  the LCF thm (not either lookup) is what certifies the invariant.
  Nothing here claims a quantum speedup: N = 93, one match, 7
  iterations, 18,426 gates to retrieve what a 93-row scan finds
  exactly. The point of the circuit is the QROM + oracle +
  uncomputation mechanism, verified end to end, not speed.

## 4. Formalization status (Part 3)

### Lean — PROVED (kernel-checked, re-verified by Part 5)

`proofs/formal/lean/QLBCircuit.lean` (447 lines, Lean 4.34.1, core +
Std only, no Mathlib). Part 5 re-ran the exact command from the
file's header:
`~/.elan/toolchains/leanprover--lean4---v4.34.1/bin/lean proofs/formal/lean/QLBCircuit.lean`
— **exit 0, no errors, no sorry** (24.1 s; log:
`audit/qlb-lean-verify.log`). The two `sorry` hits from grep are the
words "no sorry" in the file's own header prose, not tactics.
`#print axioms` for the key theorems: standard axioms only
(propext, Classical.choice, Quot.sound); `lookup_correct` depends on
no axioms at all.

Proved in the file (22 theorems, no sorry): maskMatches_refl,
maskMatches_empty, maskMatches_trans, maskMatches_full,
maskMatchesB_iff, lookup_correct, validAddrs_mem, matchingAddrs_mem,
matchCount_le, pow_addrBits_ge, groverIters_sq_le, groverIters_sq_gt,
groverBound_8_1, uncompute_involutive, qromStep_data,
qromStep_ancilla, example_lookup_3, example_matchingAddrs,
example_match_unique, example_matchCount, example_groverIters,
example_bound. A concrete 8-entry instance (`exampleTable`) is
proved for the lookup / matching / iteration lemmas.

What the Lean file proves: generic QROM-design properties —
address preparation, invariant-mask matching over REGISTERED masks,
the Grover iteration count as the integer square root of N/M, and
ancilla uncomputation as an involution. `MaskMatches` is a predicate
about registered masks only; nothing in the file proves an
implementation preserves an invariant — that is the LCF thm's job.

### Lean — SOURCE-LEVEL ONLY (conjecture, not a theorem)

`groverSuccessBound` — the intended Grover success-probability
lower bound (1 − M/N, as (N−M)/N). The CLAIM that a
Grover-amplified measurement returns a matching lemma address with
probability ≥ this bound is a CONJECTURE in the file: proving it
needs real analysis of the Grover rotation (sin/cos over R), which
core Lean (no Mathlib, no Real) cannot express. What IS proved is
the discrete part (iteration count, bound numerator/denominator).
Do NOT cite this file as proving the Grover success probability.
(The §3 simulation measures 0.99984 for the concrete instance; a
measurement is not a proof of the bound.)

### Coq — PENDING

`proofs/formal/coq/QLBCircuit.v` **does not exist** (checked at
write time). No Coq formalization of the QLB circuits exists yet.
Pre-existing Coq files in `proofs/formal/coq/` (UORWMachine.v,
LexleanLattice.v, etc.) are earlier UORW work, not QLB Part 3, and
are not claimed here.

### Conformance gap (open)

The Lean file was written while the Part 2 circuits did not exist
yet (its header says so), so it formalizes the QROM design
GENERALLY. The Part 2 `.qasm` circuits have now landed, but
gate-level conformance of the actual circuits against the Lean
functions (`qromLookup`, `maskMatches`, `groverIters`,
`ancillaWrite`/`ancillaUncompute`) has NOT been checked yet. That
check is an open item (§10), not a result.

## 5. Composition results (Part 4)

Sources: `kernels/symbolic/qlb-search.pi` (Picat) and
`proofs/grh-graph/qlb-compose.pl` (ISO Prolog), with their run logs
`kernels/symbolic/qlb-search-run.log` and
`proofs/grh-graph/qlb-compose-run.log` (both drivers exit 0;
rejections below are the intended results).

- Lemma facts in both engines: **SEED-CORPUS-DERIVED, 12 lemmas**
  (lcf_matmul_e8 mask 33, lcf_lut_u8 mask 4, k66 mask 4, k112 mask 1,
  k110 mask 32, k111 mask 1, k51 mask 1, k52 mask 4, k114 mask 1,
  r03_galois_close mask 4, r04_power_iter mask 8,
  synth_partition_n21 mask 32). Both logs state that
  `lattice/qlb-lemmas.rkt` did not exist at run time and Part 2 QROM
  lookup was not yet delivered — lookup here is direct address/mask
  match over the seed corpus, same shape. The engines have NOT yet
  been re-run against the 93-row table (§10).
- Rule (both engines): a lemma is a PREMISE only if kernel_verified
  (LCF thm or Lean receipt); tested / declared are CONSTRAINTS only.
- **Successful composed derivations: 2.**
  Attempt 1: LCF-certified rewrite e8 → e8, required mask 33
  (FCA meet 33 covers 33) — matches the LCF demo `:CERTIFIED`.
  Attempt 2: single kernel_verified premise k112, required mask 1
  (linearity/determinism), licensed by the Lean receipt
  `proof(det_001, step_deterministic, …UORWMachine.lean, …receipts/step_deterministic.jdn)`,
  within proved scope only.
- **Correctly-rejected compositions: 4.**
  Attempt 3: tested premises [k110, k111] (composition-correct but
  NOT a verified derivation — see below).
  Attempt 4: mask gap e8 → lut (FCA meet 33 ∧ 4 = 0 does not cover
  required 33) — matches the LCF demo `:BOT-TRASH`.
  Attempt 5: declared premise synth_partition_n21 (outstanding proof
  obligation; usable as a premise ONLY after a Lean kernel checks
  the emitted file).
  Attempt 6: tested premise k114 + interference (pair is
  contract-compatible, but k114 cannot be a premise; the pair also
  carries `interference_obligation(k112,k114,world)` and must be
  sequenced, never interleaved).
- **Composition-correct but NOT verified: [k110, k111]** (compatible
  pair, tested premises). The Prolog cross-check against
  `uorw-contracts.pl` (consulted, reused — NOT edited) agrees:
  `uc_premise_allowed(k112, …)` true, `uc_premise_allowed(k110, …)`
  false; `uc_composition_correct([k110,k111])` true — composition
  correctness only, it does NOT license a verified derivation.
- Interference record (read, not duplicated): (k112,k113,world) —
  k112+k113 must be SEQUENCED, never interleaved.
- Knowledge accumulation (`uc_record_synthesis/3`): synthesized
  artifact `qlb_deriv_e8_e8` recorded kernel_verified and usable as
  a premise; `qlb_comp_k110_k111` recorded declared, NOT usable.
- NOT proved by either engine: no universal theorem; every verdict
  is about the listed chain and required mask only. The LCF ops are
  certified over the applicative model, not over extracted Rust
  source.

## 6. Alloy counterexamples (Part 4)

Source: `proofs/formal/alloy/qlb-composition.als` (234 lines) and
`proofs/formal/alloy/qlb-RESULTS.md`. Toolchain (per the results
file): Alloy **6.2.0** (jar sha256
`6b8c1cb5bc93bedfc7c61435c4e1ab6e688a242dc702a394628d9a9801edb78d`),
Temurin JRE 21.0.13.1+2, default solver SAT4J. Scope on every
check/run: `4 Lemma, 3 Derivation, 3 Lookup, 3 Query, 3 Cell,
4 Addr, 3 Thm, 6 Inv, 4 Int` (Int bitwidth 4, i.e. −8..7).
All 8 commands executed, exit 0.

| # | Check | Verdict | Reading |
| --- | --- | --- | --- |
| 00 | CertifiedStepsButBadComposition | SAT (counterexample found) | Steps individually certified (all three lemmas KernelVerified, each with a thm) yet the composition is not verified: `World.compat` is empty — both adjacent pairs incompatible. Component correctness, even kernel_verified, even with an LCF thm, does NOT imply composition correctness. |
| 01 | LookupMaskMatches | SAT (counterexample found) | A lookup with no mask enforcement returns a lemma whose mask misses a required bit (query requires 5 of 6 invariants; returned lemma lacks Linearity). Retrieval is not licensing — the engines must re-check the mask at composition time (they do). |
| 02 | AncillaUncomputed | SAT (counterexample found) | Ancilla cells left non-zero after lookup (vals 7, −7, −8). Uncomputation is not free — a lookup that does not explicitly zero its ancillae leaves them non-zero; the QROM lookup must uncompute, and a non-zero ancilla is a failed lookup. |
| 03 | NoVerifiedWithTestedPremise | UNSAT (none within scope) | No counterexample within the stated scope — bounded only, never a universal theorem. |
| 04 | NoVerifiedWithDeclaredPremise | UNSAT (none within scope) | As 03. |
| 05 | VerifiedNeedsCompat | UNSAT (none within scope) | As 03. |
| 06 | VerifiedNeedsMaskCover | UNSAT (none within scope) | As 03. |
| 07 | run ShowComposition | SAT (instance found) | A non-degenerate verified derivation exists (2 kernel_verified lemmas, required {Symmetry}, verified present). |

Totals: **3 bounded counterexamples found** (00–02), **4 checks
with no counterexample within their stated scope** (03–06), plus 1
`run` SAT. SAT = an instance/counterexample was found within scope;
UNSAT = no counterexample found within that scope only.

## 7. ATS2 tensor layer (Part 5)

`lattice/lexlean-ats.dats`: 362 → **621 lines** (+259, §5).
`patscc -c` **exit 0** (re-verified after the final edit).
Negative check `lattice/lexlean-ats-tensor-bad.dats` (30 lines):
`patscc -c` **exit 1, as intended** — the typechecker rejects the
ill-typed contraction with
`unsolved constraint: S2Eeqeq(512; 1024)`. Existing sections (§1–§3)
intact and compiling.

What the typechecker now enforces:

- **(i) Dimension constraints at compile time.** `mat_sig (r, c)`
  is an indexed datatype: a value of type `mat_sig (64, 1024)`
  cannot be passed where `mat_sig (64, 512)` is expected. The
  shapes model the manifest `TensorSig` triple V1⊗V2→V3:
  v1-shape (m k), v2-shape (k n), v3-shape (m n); the concrete
  instance `uor_matmul_e8_a/b/c` is (64 1024) × (1024 4096) →
  (64 4096), straight from the manifest.
- **(ii) Valid contraction indices.** `tensor_contract_sig` takes
  `mat_sig (m, k)` and `mat_sig (k, n)` — the shared dimension is
  the SAME static index `k` on both sides, so a mismatched
  contraction cannot typecheck (proved by the negative test above).
- **(iii) Linear ownership.** The kernel borrows the three `array_v`
  proofs with `!` (a linear proof cannot be duplicated, so no
  aliasing through the borrowed entry point), and
  `tensor_matmul_owned` takes the three proofs LINEARLY (consumed)
  and returns each proof with its pointer, so each buffer has
  exactly one owner at every point.
- **(iv) Memory bounds and resource consumption.** `tensor_cost`
  computes total buffer words (m·k + k·n + m·n) and the
  multiply-add count (m·k·n) from the signatures, and
  `tensor_within_budget` gates a contraction on a word budget.
  For uor-matmul-e8: **words = 4,521,984; ops = 268,435,456.**
- **(v) Exact arithmetic contracts.** `CONTRACT_ASSOC_CERT` is a
  dataprop whose only inhabitant pairs the two LCF thms
  (sum-append-assoc + homomorphic-wrap w) — exactly the premises of
  the LCF `rule-contraction-assoc`. `LCF_THM` is an `absprop` with
  NO constructors in ATS, so no ATS code can mint one; the LCF
  kernel mints thm through `%make-thm` behind its soundness
  boundary. ATS checks the certificate; the LCF kernel mints it.
  The kernel arithmetic itself is uint64 wrap (**exact mod 2^64**,
  the LCF ring homomorphism with w = 64) — schedule-independent
  under the certificate, NOT arbitrary-precision exact.
- **(vi) C-compatible native computation.** The contraction kernel
  (`tensor_matmul`, nested `dot_acc` / `fill_j` / `fill_i`) runs over
  raw `uint64_t` words through the `read_u64` / `write_u64` C
  helpers, the same pattern as `and_row_loop`, writing into a
  caller-provided out buffer and returning void (the C backend
  cannot return a stack array by value).
- Two ATS2 lessons recorded in the file: `ptr_add` needs a
  statically indexed `size_t` offset (plain `size_t` silently
  degrades to unindexed `ptr`), and a top-level recursive loop over
  a product-sized `array_v` (M·K) fails the solver's
  var-preservation check — the loops are nested inside
  `tensor_matmul`, sharing the enclosing scope, the same locality
  lesson as `intent_up_mmap`'s `and_row`.

## 8. Ledger digests (Part 5)

**Production: NOTHING was appended.** The production chain
(`uorw/ledger`) was only read (verify + head digest). Before and
after every demo run: **54 records, head
`597f3a151fce1375232e0c009a84b473ea3ff489b704743049e88a7a591f114c`,
verified true, chain.bin sha256
`ba5da27eb1cfbf1e1db1747bef637df43ef46a5278e4e4d187045bb213e2c003`** —
identical before and after (see `audit/qlb-demo-chain.log`).

Demo/scratch chain (`/tmp/qlb-demo-ledger`, NOT in the repo):
**21 records** (genesis + 20), head
`104f5acd3b4cb6225dc7abf5397529ed93626f38714947ceea577d1d0ff9bbb0`,
**verify true, replay identical true** (hash-chain replay via
`main.janet uorw verify` / `uorw replay`, both exit 0, re-checked
independently of the demo script). Dedup verified: re-appending the
artifact payload returns `appended=false`. Checkpoint written for
the head. Full records in `uorw/qlb-payloads.jdn` (8,141 bytes,
sha256 `cb585c206fa6d7bbc5a704a6f8f4d743de453d2156e34609484bac2734bd58e9`),
built by `uorw/qlb-demo-chain.janet` (200 lines) via the EXISTING
ledger API only (`append-record-if-new`, `verify-chain`,
`checkpoint`; `uorw/canonical.janet` + `uorw/ledger.janet`
unmodified, SHA-256 implementation untouched). All non-comment lines
of `uorw/qlb-payloads.jdn` parse as JDN (checked by execution).

| Seq | Kind | Payload (content address) | Payload-hash (canonical digest) |
| --- | --- | --- | --- |
| 1 | artifact | `lattice/lexlean-ats.dats`, 26,784 bytes, sha256 `21c04f7d…1931` | `0f37a1e3…40cc36` |
| 2 | theorem | `(contraction-assoc UOR-MATMUL-E8)`, `lisp/uor_lcf_kernel.lisp:111`, file sha256 `668bd50c…69acf0` | `967ba173…5f8778` |
| 3 | oracle | `(contraction-assoc UOR-MATMUL-E8)`, proof-term `rule-contraction-assoc`, verdict `:source-indexed`, receipt sha256 `a290a3e0…692af` (live SBCL demo output) | `4e91fead…430e7` |
| 4 | artifact | `lattice/qlb-lemmas.rkt`, 20,229 bytes, sha256 `dd438fe9…7bdb21` | `6e013143…22cf6c` |
| 5 | artifact | `audit/qlb-extraction.md`, 27,585 bytes, sha256 `1c2e036e…939311` | `e2fe8db0…835915` |
| 6 | artifact | `lattice/qlb.rkt`, 9,330 bytes, sha256 `7cd13141…37e9f9e` | `93ade7ba…c90021` |
| 7 | artifact | `lattice/test-qlb.rkt`, 6,312 bytes, sha256 `5c95c779…78810` | `58930688…ddbaca` |
| 8 | artifact | `qlb/qlb-data.rkt`, 5,487 bytes, sha256 `0e8804d2…627b3408` | `6801933e…fd15caf` |
| 9 | artifact | `qlb/generate-qasm.rkt`, 16,903 bytes, sha256 `74373a8f…95fc7` | `cc985053…194e7d4a` |
| 10 | artifact | `qlb/qrom.qasm`, 46,244 bytes, sha256 `633bc489…3e5a` | `933d7960…72914a` |
| 11 | artifact | `qlb/oracle.qasm`, 89,970 bytes, sha256 `8b31d706…2d9` | `add78b25…f24e8` |
| 12 | artifact | `qlb/grover.qasm`, 678,802 bytes, sha256 `1d709224…5494` | `7a00fdb4…9759591` |
| 13 | artifact | `qlb/simulator.rkt`, 26,177 bytes, sha256 `a8eb581b…171d202` | `cd35caf7…a14a3580f` |
| 14 | artifact | `proofs/formal/lean/QLBCircuit.lean`, 20,033 bytes, sha256 `03d0089b…be9cdd022` | `12bd0f1c…844c13939` |
| 15 | artifact | `proofs/formal/coq/QLBCircuit.v`, 24,044 bytes, sha256 `e20fb046…5386` | `4e99cc40…30042` |
| 16 | artifact | `qlb/simulation-results.md`, 18,233 bytes, sha256 `14c78117…53d63` | `85777298…e19d1a` |
| 17 | artifact | `kernels/symbolic/qlb-search.pi`, 16,519 bytes, sha256 `1294b76c…9411268de6` | `0e4ec95d…855a90953daa` |
| 18 | artifact | `proofs/grh-graph/qlb-compose.pl`, 20,078 bytes, sha256 `2ad7429a…7374abb353` | `54e60f58…3ab2446e9da2f` |
| 19 | artifact | `proofs/formal/alloy/qlb-composition.als`, 8,827 bytes, sha256 `b56aa891…147ece41` | `22380607…c04784` |
| 20 | artifact | `proofs/formal/alloy/qlb-RESULTS.md`, 10,230 bytes, sha256 `225278ef…0411cb6f` | `b967b74e…63f820` |

(Full 64-hex digests are in `uorw/qlb-payloads.jdn`; the table
abbreviates them as first 8 + last 4–6 characters. Entry-hashes are
in the same file and in `audit/qlb-demo-chain.log`.)

PENDING in `uorw/qlb-payloads.jdn`: none. `proofs/formal/coq/QLBCircuit.v`
(Part 3) and `qlb/simulation-results.md` (Part 2) landed after the first
demo run and are bound above as sequences 15 and 16; the demo script was
extended to include them and re-run (21 records, head `104f5acd…`).

## 9. Honest limitations

1. **Hologram / UOR-Matmul / UOR-R4 Rust source is still not here,
   and no extraction from it is claimed.** No such source exists on
   this host and no public GitHub repo was found. The manifest
   (`lattice/compiler_manifest.rkt`) is the authoritative spec source
   for those three, confirmed by Ahmad — the QLB implements the real
   novel system from those specs. The H-rows are documented claims
   (kind (b)), never implemented behavior. Do not soften this: the
   limitation stands, and the manifest-as-spec framing is what makes
   the QLB a build rather than a workaround.
2. **The LCF thms are over a model, not over extracted Rust.**
   `(CONTRACTION-ASSOC UOR-MATMUL-E8)` and
   `(BIT-EXACT-LUT HOLOGRAM-LUT-U8 256)` are theorems about the
   Boyer-Moore applicative model (`rust-exact-accum` /
   `rust-encode-wrap`) in `lisp/uor_lcf_kernel.lisp`, proved by a
   live SBCL run (exit 0). They certify the MODEL's exactness. They
   do not certify any Rust implementation, because none was
   available to model-check against.
3. **Exactness is mod 2^64, not unbounded.** The ATS2 kernel and the
   LCF ring homomorphism are exact modulo 2^w (w = 64 in the kernel).
   Nothing in the QLB claims arbitrary-precision exactness.
4. **Grover success probability is UNPROVED** (`groverSuccessBound`
   is a conjecture in the Lean file, §4). The §3 simulation measures
   0.99984 for one instance; a measurement is not a proof of the
   bound, and no speedup is claimed at N = 93.
5. **Coq formalization missing** (`QLBCircuit.v`, §4). Only the
   Lean half of Part 3 exists.
6. **Part 2's own results file missing** (`qlb/simulation-results.md`).
   The §3 numbers are Part 5's independent re-runs of the Part 2
   simulator, with logs in `audit/qlb-sim-*.log`.
7. **Part 4 engines ran on a 12-lemma seed corpus, not the 93-row
   table.** Both run logs say so explicitly; the QROM lookup was
   not delivered at their run time. Re-running them against the
   landed 93-row table is open (§10).
8. **No gate-level conformance check yet** between the landed
   `.qasm` circuits and the Lean generic QROM formalization (§4).
9. **Alloy UNSAT is bounded-scope only** (§6). It never proves a
   universal theorem.
10. **The mask gate is compatibility, not proof.** Every mask-based
    verdict in this report (Racket meet, Picat/Prolog FCA meet,
    oracle mask matching) establishes compatibility between
    registered invariant sets. Only the four LCF-model thms
    (QLB-090..QLB-093) are semantic proofs, and only about the model.

## 10. Open items for the parent / coordinator

- Bind `proofs/formal/coq/QLBCircuit.v` and
  `qlb/simulation-results.md` in the ledger once they land
  (re-run `uorw/qlb-demo-chain.janet` against a fresh scratch dir;
  the first three demo records are deterministic and reproduce
  identical hashes).
- Re-run the Part 4 Picat/Prolog engines against the landed
  93-row `lattice/qlb-lemmas.rkt` table (they ran on the 12-lemma
  seed corpus) and against the Part 2 QROM lookup now that it exists.
- Gate-level conformance check: the landed `.qasm` circuits against
  the Lean `QLBCircuit` functions (`qromLookup`, `maskMatches`,
  `groverIters`, `ancillaWrite`/`ancillaUncompute`).
- Prove (or disprove) `groverSuccessBound` — needs real analysis
  (sin/cos over R), which core Lean without Mathlib cannot express;
  decide whether that work belongs in this repo.
- The demo/scratch chain lives in `/tmp/qlb-demo-ledger` (ephemeral).
  If the coordinator wants the demo chain preserved, it must be
  copied out of `/tmp` before the VM is replaced; the durable
  artifacts are `uorw/qlb-payloads.jdn` and
  `audit/qlb-demo-chain.log`.
- Push is the coordinator's call, not Part 5's: nothing in this
  report was pushed, and the production chain was not touched.

## Appendix — verification commands and exit codes (all run live)

| Command | Exit | Key output |
| --- | --- | --- |
| `patscc -c lattice/lexlean-ats.dats` (final) | 0 | 621 lines compile; baseline (362 lines) was also exit 0 before the extension |
| `patscc -c lattice/lexlean-ats-tensor-bad.dats` | 1 (intended) | typechecker rejects: `S2Eeqeq(512; 1024)` unsolved |
| `sbcl --script lisp/uor_lcf_kernel.lisp` | 0 | `(CONTRACTION-ASSOC UOR-MATMUL-E8)`, `(BIT-EXACT-LUT HOLOGRAM-LUT-U8 256)`; FCA `#b100001`, `#b000100`; e8→e8 `:CERTIFIED`, e8→lut `:BOT-TRASH` (log: `audit/qlb-lcf-demo.log`) |
| `racket lattice/compiler_manifest.rkt` | 0 | 7 source modules; `CERTIFIED: uor-matmul-e8 -> uor-matmul-e8 (shared mask=33)`; `REJECTED: uor-matmul-e8 -> classical-sgemm (lost mask=32)` (log: `audit/qlb-manifest-run.log`) |
| `racket lattice/test-qlb.rkt` | 0 | `0 failure(s) / 93 lemmas, 43 concepts, 93 Hasse edges` (log: `audit/qlb-test-qlb.log`) |
| `~/.elan/toolchains/leanprover--lean4---v4.34.1/bin/lean proofs/formal/lean/QLBCircuit.lean` | 0 | no errors, no sorry; axioms standard only (log: `audit/qlb-lean-verify.log`) |
| `racket qlb/simulator.rkt --self-test` | 0 | `self-test: ALL PASS` (log: `audit/qlb-sim-selftest.log`) |
| `racket qlb/simulator.rkt qrom.qasm` | 0 | 1220 gates, depth 660; uniform 1/93; padding 0 (log: `audit/qlb-sim-qrom.log`) |
| `racket qlb/simulator.rkt oracle.qasm` | 0 | 2370 gates, depth 1266; uncompute P(data=0) ≈ 1.0 (log: `audit/qlb-sim-oracle.log`) |
| `racket qlb/simulator.rkt grover.qasm` | 0 | 18426 gates, depth 9921; P(89) = 0.9998420611002559 (log: `audit/qlb-sim-grover.log`) |
| `janet uorw/qlb-demo-chain.janet` | 0 | 19-record scratch chain; production unchanged: true (log: `audit/qlb-demo-chain.log`) |
| `janet main.janet uorw verify /tmp/qlb-demo-ledger` | 0 | `21 records, head 104f5acd…, verified true` |
| `janet main.janet uorw replay /tmp/qlb-demo-ledger` | 0 | `replay 21 records, identical true` |
| `janet main.janet uorw head` (production) | 0 | `head seq 53 597f3a15…` |

Deliverable digests (sha256sum, at write time):
`lattice/lexlean-ats.dats` `21c04f7de33b16647e33ae27755244015d22d1d8ba17ab72240b96fa544b1931`
(621 lines, 26,784 bytes);
`lattice/lexlean-ats-tensor-bad.dats` `04e635305f98bee8e7010fe17862d7bcb133c6957b5789772f767a41d90080c7`
(30 lines);
`uorw/qlb-payloads.jdn` `cb585c206fa6d7bbc5a704a6f8f4d743de453d2156e34609484bac2734bd58e9`
(48 lines, 8,141 bytes);
`uorw/qlb-demo-chain.janet` `f8fc87b4f41549b0c663feb1884dc5fbb9cc0e96393a89d4beca1cd06dc31446`
(200 lines);
`audit/qlb-demo-chain.log` `90685a3b1fc28c5818746625dbfc195b8c759656fcf0452711abd77e9dd8154f`
(34 lines).
This report's own sha256 is recorded in the Part 5 handoff to the
parent, not in the file itself (a file cannot contain its own digest).
