<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# Binding table — computational functions to formal proof obligations

## Purpose

Every existing computational function is bound to its corresponding proof
obligation in Lean 4, Coq/Rocq, and Isabelle2026, against the shared
specification in `audit/formal-spec.md`. For every formal theorem this
table identifies: the exact computational function, its input domain,
preconditions, postconditions, mathematical invariant, and runtime
refinement relationship (how the Janet/C11/WASM runtime refines the formal
statement).

## Freeze

The K1–K124 computational substrate is FROZEN: no additional computational
kernels, no duplicate implementations, no new kernels proposed here. The
frozen substrate is measured by the full gate run, independently confirmed:
**126 test files, 5,762 checks, 0 failures.** Exclusions, with evidence:

- **K100** — a stub in the original (no real implementation to translate).
  Fail-closed: nothing is claimed for it.
- **K68–K70** — injected worm runtime. Inventoried, never translated.
- **K116/117/123** — Lean/Coq formal artifacts. Kept intact. These are
  the formal track's to formalize, not to translate.

The freeze seal into the UORW chain is done by the reconciliation agent.
This track does not touch the ledger.

## The three statuses — never collapsed

- **Computationally tested (TESTED).** The function ran under the frozen
  gate (126 test files, 5,762 checks, 0 failures) and the named test
  counts below. Testing establishes finite behavior, never a general
  property.
- **Formally proved (PROVED).** A theorem with the spec identifier exists
  as a proof script and is closed by `Qed` (Coq) or by the kernel's
  closing command (Lean) in its source file. A proof script that has not
  been kernel-checked is PROVED, not KERNEL-VERIFIED.
- **Kernel verified (KERNEL-VERIFIED).** A proof kernel actually ran on
  the proof source, returned exit 0, and produced an axiom list recorded
  in a receipt per `proofs/formal/RECEIPT.md`. A missing prover or a
  failed build never produces this status.

Current status of the whole track: **zero theorems are KERNEL-VERIFIED.**
Coq has no kernel on this host; the Lean agent is still running; Isabelle
is main chat's and has no `.thy` files in the tree. Every KERNEL-VERIFIED
cell below reads UNVERIFIED, honestly.

## Genesis reconstruction evidence (recorded)

Verified by the reconciliation agent, `janet main.janet reconstruct`:

- Computed digest **==** committed digest
  `6dc6c486f42c11aaa375dc1293a0a6a39b2c44e0f3e28172e394e0fb674adb77`
- **43 objects, 0 unresolved, 5 transitions**
- Verdict: **ADMIT**

The replay theorems bound to this evidence are UORW-APPEND-001
(append-prefix preservation — the 19-record prefix was byte-identical
across the 19 → 42 → 43 growth), UORW-DET-001 (transition determinism —
the same transitions recompute the same state), UORW-GENESIS-001 (genesis
reconstruction correctness — the reconstruction itself), and
UORW-REPLAY-001 (mutation replay equivalence — the replayed state equals
the committed state field-by-field). The reconstruction ran in an empty
workspace from genesis objects + transition records alone; no final state
was copied in. Three negative reconstruction tests all REJECT, each naming
the failing step (`uorw/tests/test-pipeline-replay.janet`, 39/39).

## The formal oracle and the receipt (UORW-ORACLE-002)

The oracle's `:kernel-verified` verdict becomes reachable ONLY through a
real proof-kernel receipt. The receipt format is defined in
`proofs/formal/RECEIPT.md` and restated here in gate-checkable form. The
format is a JDN record at
`proofs/formal/receipts/<theorem-name>.jdn` with exactly these fields:

1. `:theorem-id` — one of the stable identifiers in
   `audit/formal-spec.md` (e.g. `UORW-DET-001`).
2. `:proposition` — the exact statement text, verbatim from the proof
   source. This is the identity of the claim.
3. `:source-digest` — `sha256:<hex>` of the proof source bytes. Must
   equal the proof artifact's `:oid`.
4. `:prover-version` — the pinned toolchain, e.g. `lean-4.34.1` or
   `rocq-<version>`. An unpinned toolchain fails.
5. `:dependency-closure` — the axiom list from the kernel run (Lean
   `#print axioms`, Coq `Print Assumptions`, Isabelle `print_axioms`),
   in order. Must contain no machine-specific correctness axiom.
   Permitted: the kernel's standard axioms, listed explicitly.
6. `:kernel-result` — the ACTUAL kernel result: `:status :verified`,
   `:exit-code 0`, plus the kernel output. A non-zero exit, a timeout,
   or any `sorry` / `Admitted` in the source invalidates the receipt
   outright.

**UORW binding (three records, in order):** ARTIFACT (opcode 0x01) — the
proof source file (`:ref :oid :bytes`); THEOREM (opcode 0x02) — the
declaration (`:name :type :file :line :file-sha256 :dependencies
:proof-reference`), where `:type` must equal the receipt's
`:proposition`; ORACLE (opcode 0x06) — the verdict (`:proposition
:proof-term :verdict :receipt-hash :method :scope`), extended for kernel
verdicts with `:kernel-receipt`, `:toolchain`, `:axioms`,
`:source-digest`. The four kernel fields are an extension required exactly
when `:verdict` is `:kernel-verified`; the schema extension belongs to the
owner of `uorw/canonical.janet`, not to this track.

**Gate check (what the oracle must do before assigning
`:kernel-verified`):** (1) load the receipt; recompute SHA-256 of the
proof source; compare to `:oid`, `:source-digest`, and the ARTIFACT
record's `:oid`; (2) check `:toolchain` against the pinned list;
(3) check `:kernel-result :status` is `:verified` and `:exit-code` is 0;
(4) check the `:axioms` list contains no forbidden axiom; (5) check
`:proposition` equals the THEOREM record's `:type`; (6) only then may the
oracle return `:kernel-verified` for that proposition. If any step fails,
the verdict is not `:kernel-verified` — `:unresolved` (no proof
available) or `:backend-unavailable` (the kernel cannot run here).

**Runtime enforcement, as implemented:** `kernels/symbolic/oracle.janet`
`require-kernel-proof!` (line 689) ALWAYS errors on this host — "kernel
proof required but unavailable … no :kernel-verified artifact exists;
source-level index results are not proof." There is no soft fallback and
no path that returns a proof claim. `oracle-seal` (line 659) seals a
receipt but does NOT upgrade a verdict: a `:source-indexed` receipt
sealed stays `:source-indexed`. The seal does not prove the proposition.

**Current fact: no receipt exists. `:kernel-verified` is unreachable,
by design, and is reported as such.**

## The binding table

Status vocabulary per kernel column: TESTED (computationally tested under
the frozen gate) / PROVED (theorem script closed, not kernel-checked) /
KERNEL-VERIFIED (kernel ran, exit 0, receipt exists) / UNVERIFIED
(as-stated, or no result). Lean column is PENDING where the Lean agent
has not yet delivered; its originals are noted.

### UORW-CANON-001 — Canonical encoding injectivity

- **Computational function:** `uorw/canonical.janet` `value-bytes`
  (line 136), `payload-digest` (183); encoders `push-u32be` (60),
  `push-i64be` (67), `push-f64be` (95).
- **Input domain:** payload tables of the 11 record kinds per
  `payload-schemas` (genesis, artifact, theorem, lemma, embedding,
  search, oracle, graph, wasm, checkpoint, rejection).
- **Preconditions:** the payload is a table whose keys/values are
  encodable types (string, keyword, number, boolean, buffer, table,
  tuple, array); the kind is one of the 11.
- **Postconditions:** `canonical-bytes(p1) = canonical-bytes(p2)`
  implies `p1 = p2`, for payloads of the same kind.
- **Mathematical invariant:** the encoding is a function of the payload
  value alone — no timestamps, no iteration order (keys sorted).
- **Runtime refinement:** the Janet encoder IS the reference
  implementation; the formal statement is about this exact function
  (sorted keys, u32be frames, i64be, f64be). C11 has no canonical
  encoder (it only hashes the envelope); the Janet encoder is the
  authority.
- **Lean:** PENDING (agent in flight). **Coq:** supporting
  `encode_table_injective` (TheoremsFixed.v), conditional on explicit
  Section Hypothesis `u32_rt` (general u32 frame round-trip, unproved);
  as-stated UNVERIFIED; kernel UNVERIFIED (no coqc). **Isabelle:**
  UNVERIFIED (main chat, no `.thy` in tree).

### UORW-CANON-002 — Serialization/deserialization round-trip

- **Computational function:** `uorw/ledger.janet` `value->jdn` (35),
  `write-record-line` (62), `read-chain` (92); certificate codec:
  `lean-formalization/skclisp/Skclisp/ProofCertificate.lean`
  `serialize` / `deserialize` (157-byte layout).
- **Input domain:** record tables (JDN) / 157-byte certificate buffers.
- **Preconditions:** the record is a valid table per schema; the buffer
  is 157 bytes with the defined layout.
- **Postconditions:** `deserialize(serialize(p)) = p`; for every byte
  string `b` that parses, `serialize(deserialize(b)) = b` or
  deserialization rejects `b`.
- **Mathematical invariant:** the wire format is a bijection between
  valid records and byte strings.
- **Runtime refinement:** Janet JDN read/write is the runtime codec; the
  Lean certificate codec is the formal artifact to be repaired — the
  current `serialize` returns zeros and `deserialize` returns `none`
  always. Those are defects, not the property.
- **Lean:** PENDING (agent in flight; original ProofCertificate.lean has
  the defects above). **Coq:** supporting `encode_table_roundtrip`
  (TheoremsFixed.v), conditional on `u32_rt`; the 157-byte certificate
  codec is not modelled; as-stated UNVERIFIED; kernel UNVERIFIED.
  **Isabelle:** UNVERIFIED.

### UORW-CANON-003 — Object resolution correctness

- **Computational function:** `worm/worm.janet` `seal-uorw` (115),
  `collect-refs` (100); `uorw/ledger.janet` `verify-chain` (98) re-hashes
  every tracked object.
- **Input domain:** repository-relative paths with sealable extensions;
  sealed object records `{:ref :oid :bytes}`.
- **Preconditions:** the file exists and is readable; its bytes are the
  bytes hashed.
- **Postconditions:** `:oid = "sha256:<hex>"` of the actual bytes;
  `:bytes` = the actual byte length; resolving `:ref` yields exactly
  those bytes.
- **Mathematical invariant:** content address = content — the oid is a
  function of bytes alone.
- **Runtime refinement:** the runtime computes the oid by hashing the
  file bytes at seal time and re-hashes at verify time; the formal
  statement is that resolution returns the bytes whose digest equals
  the recorded oid. SHA-256 is assumed collision-resistant, never
  injective.
- **Lean:** PENDING. **Coq:** supporting `resolve_in` /
  `resolve_unique` over the modelled store; SHA-256 is not implemented
  (a toy polynomial hash stands in for structural reasoning only, and
  no theorem claims anything about SHA-256); as-stated UNVERIFIED;
  kernel UNVERIFIED. **Isabelle:** UNVERIFIED.

### UORW-APPEND-001 — Append-prefix preservation

- **Computational function:** `uorw/ledger.janet` `append-record`
  (127), `append-record-if-new` (181); `init-ledger` (65) refuses
  overwrite.
- **Input domain:** a verified chain directory plus a new (kind,
  payload) pair.
- **Preconditions:** the existing chain verifies (`verify-chain`
  passes); the new record passes `validate-payload`.
- **Postconditions:** the new chain = old chain ++ [record]; every old
  record byte-identical.
- **Mathematical invariant:** append only conses; the prefix is never
  rewritten.
- **Runtime refinement:** the runtime appends one line to `chain.bin`
  and never deletes, truncates, or rewrites it (the only `os/rm` calls
  in the pipeline are a temp `.wasm` in `/tmp` and the temp
  reconstruction workspace); the formal statement is over the append
  function. Bound to the reconstruction evidence: the 19-record prefix
  was byte-identical across the 19 → 42 → 43 growth.
- **Lean:** PENDING. **Coq:** PROVED as `UORW-APPEND-001`
  (UORWMachine.v, closed by `Qed`); kernel UNVERIFIED. **Isabelle:**
  UNVERIFIED.
- **Computationally tested:** TESTED — gate; `uorw/tests/test-uorw.janet`
  102/102 including append-only negatives; G05 two-run prefix proof in
  `uorw/tests/test-pipeline-replay.janet` 39/39.

### UORW-APPEND-002 — Append admits only continuity-checked records

- **Computational function:** `uorw/ledger.janet` `append-record`
  (127) — the continuity check inside it.
- **Input domain:** a verified chain directory plus a claimed
  (sequence, prev-hash) for the new record.
- **Preconditions:** the caller supplies the sequence and prev-hash.
- **Postconditions:** append succeeds only if sequence = tip+1 AND
  prev-hash = tip entry-hash; otherwise a hard error
  ("continuity failure: prev does not equal the verified chain tip")
  and the chain is unchanged.
- **Mathematical invariant:** every record in a verified chain
  satisfies the continuity condition — the same condition `verify-chain`
  re-derives.
- **Runtime refinement:** the runtime check is the executable form of
  the formal precondition; the formal statement proves the append
  function returns an error unless the condition holds.
- **Lean:** PENDING. **Coq:** PROVED (UORWMachine.v, `Qed`); kernel
  UNVERIFIED. **Isabelle:** UNVERIFIED.
- **Computationally tested:** TESTED — gate; append-only negatives in
  test-uorw.janet 102/102.

### UORW-PREV-001 — Predecessor digest continuity

- **Computational function:** `uorw/uorw.janet` `entry-hash` (109),
  `chain-id` (48); C11 `uorw_entry_hash` (`uorw/c11/chain.c:12`,
  `uorw/c11/chain.h:45`); `uorw/ledger.janet` `verify-chain` (98).
- **Input domain:** (chain-id bytes, sequence, kind opcode, prev-hash
  bytes, payload-digest bytes).
- **Preconditions:** chain-id is 32 bytes; sequence is a natural;
  prev-hash is 32 bytes (genesis: 32 zero bytes).
- **Postconditions:** the entry hash is SHA-256 over the exact 113-byte
  envelope `D ∥ C ∥ I ∥ K ∥ H_prev ∥ P` (`D = "UORWv001"`, `C` the chain
  id, `I` the sequence as 8-byte big-endian, `K` the 1-byte opcode);
  every record's prev-hash equals the previous record's entry-hash.
- **Mathematical invariant:** the chain is a hash-linked list from
  genesis; any break (missing, reordered, or altered record) is
  detectable by recomputation.
- **Runtime refinement:** the Janet `entry-hash` is the pure reference
  implementation; the C11 `uorw_entry_hash` is a second implementation
  of the same envelope (17/17 C tests + 10/10 Janet smoke; Janet, C11,
  and Python hashlib agree on genesis `8ac0abde…`). The formal
  statement is about the envelope function; the two implementations
  must agree — they do, by test.
- **Lean:** PENDING. **Coq:** PROVED (UORWMachine.v, `Qed`); kernel
  UNVERIFIED. **Isabelle:** UNVERIFIED.
- **Computationally tested:** TESTED — gate; `verify-chain` recomputes
  every entry hash in order.

### UORW-QUAR-001 — Quarantine exclusion

- **Computational function:** `worm/worm.janet` `quarantined?` (67),
  `object-kind` (72), `collect-refs` (100), `seal-uorw` (115).
- **Input domain:** repository-relative paths.
- **Preconditions:** the path is a string; the prefix list
  (`orchestrator/shadow/worm/`, `backend/bob/`, `docs/`, `.github/`,
  `target/`, `build/`, `dist/`, `.git/`) and the sealable extension set
  (`.cljs .coq .v .lean .lisp .forth .fth .pl .hs .rb`) are as specified.
- **Postconditions:** no sealed object has a quarantined prefix; no
  sealed object has a non-sealable extension.
- **Mathematical invariant:** the sealed set is a subset of
  (non-quarantined ∩ sealable-extension) paths.
- **Runtime refinement:** the runtime predicates are the executable
  form; the formal statement proves the collect-and-seal function only
  emits records for paths passing both predicates.
- **Lean:** PENDING. **Coq:** PROVED (UORWMachine.v, `Qed`); kernel
  UNVERIFIED. **Isabelle:** UNVERIFIED.
- **Computationally tested:** TESTED — gate; 123 objects sealed, zero
  leaks; the 42 worm-injected files under
  `backend/bob/worm/meta-repos/` and
  `orchestrator/shadow/worm/meta-repos/` were never sealed.

### UORW-REF-001 — Object reference integrity

- **Computational function:** `kernels/symbolic/lisp-step-dispatch.janet`
  `step-machine` (621), `stepped` (131); evaluation
  `kernels/symbolic/lisp-bridge-js.janet` `eval-src` (310),
  `eval-sexp` (316).
- **Input domain:** machine states (value stack, frame stack,
  environment, store) plus instructions.
- **Preconditions:** the state is well-formed — pc in bounds while
  Running; value stack ≤ 1024; frame stack ≤ 64; env < store; all
  value/frame refs < store.
- **Postconditions:** every reference introduced by a step resolves to
  an existing object with the digest it names; no step introduces a
  dangling reference.
- **Mathematical invariant:** states reachable from genesis have no
  dangling references.
- **Runtime refinement:** the formal statement is over the concrete
  step function, not a parameterized relation. The Coq repair found the
  original T05 axiom was hiding a missing hypothesis: the fixed
  statement also requires `wf_state s`, because `IPushFrame` pushes
  `st_env`, in bounds only for a well-formed state.
- **Lean:** PENDING (original `Skclisp/Machine.lean` fails to compile:
  line 66 `seal` token error, line 77 missing `Decidable` instance).
  **Coq:** PROVED as `UORW_REF_001` (TheoremsFixed.v, `Qed`, with the
  corrected hypothesis); kernel UNVERIFIED. **Isabelle:** UNVERIFIED.
- **Computationally tested:** TESTED — gate; the machine runs under the
  frozen substrate.

### UORW-LINEAGE-001 — Stage-to-stage artifact lineage

- **Computational function:** `pipeline.janet` `stage-corpus` (143),
  `stage-index` (163), `stage-owl` (207), `stage-symbolic-ir` (260),
  `stage-computation` (303), `stage-oracle` (373), `stage-uorw`,
  `stage-replay`; typed stage records `{:stage :inputs :outputs :digest
  :invariants}` and `stage-digest`.
- **Input domain:** the previous stage's output record.
- **Preconditions:** the previous stage's digest matches the digest
  recomputed from its outputs.
- **Postconditions:** the next stage's inputs are exactly the previous
  stage's outputs (by digest, not by re-reading source files); a digest
  mismatch fails the pipeline.
- **Mathematical invariant:** the pipeline is a digest-chained
  composition; no stage re-reads a file an earlier stage already loaded.
- **Runtime refinement:** the runtime asserts the previous digest before
  consuming it (`pipeline.janet:127`); the formal statement proves
  digest mismatch implies failure over the stage-composition function.
- **Lean:** PENDING. **Coq:** PROVED (UORWMachine.v, `Qed`); kernel
  UNVERIFIED. **Isabelle:** UNVERIFIED.
- **Computationally tested:** TESTED — gate; full pipeline green,
  per-stage digests chained; test-pipeline-replay.janet 39/39.

### UORW-DET-001 — State transition determinism

- **Computational function:** `kernels/symbolic/lisp-step-dispatch.janet`
  `step-machine` (621).
- **Input domain:** (machine state, input).
- **Preconditions:** the step function is the concrete instruction
  semantics (in the Coq model, 10 of 30 instructions are modelled; the
  other 20 are explicitly unmodelled and no theorem claims anything
  about them).
- **Postconditions:** `step(s, i) = step(s, i)` — the step relation
  derived from the step function is functional.
- **Mathematical invariant:** determinism is a property of the concrete
  function, not an assumed axiom.
- **Runtime refinement:** the runtime step is a total function on
  (state, input); the formal statement is proved by destruct/inversion
  on the concrete step function. The original T01 axiom asserting this
  for an abstract `Parameter step` is a defect, not a proof. Bound to
  the reconstruction evidence: the same transitions recompute the same
  state digest (`6dc6c486…`).
- **Lean:** PENDING. **Coq:** PROVED as `UORW_DET_001`
  (TheoremsFixed.v, `Qed`); kernel UNVERIFIED. **Isabelle:** UNVERIFIED.
- **Computationally tested:** TESTED — gate; the machine is
  deterministic by construction and by test.

### UORW-GENESIS-001 — Genesis reconstruction correctness

- **Computational function:** `uorw/replay.janet`
  `computational-replay` (658); reconstruction steps `step-resolve`
  (282), `step-lisp` (380), `step-tensors` (421), `step-transitions`
  (484), `step-oracle` (579), `step-digest` (623); `make-state` (181),
  `state-digest` (190); entry point `janet main.janet reconstruct`.
- **Input domain:** an empty workspace plus genesis objects plus the
  recorded transition records.
- **Preconditions:** the transition records are the committed ones
  (their digests verify); no final state is copied in.
- **Postconditions:** replaying the transitions in order reproduces
  the committed final state; the recomputed state digest equals the
  committed `:state-digest`.
- **Mathematical invariant:** reconstruction is the fold of the
  transition function from genesis; if any input, operand, or
  referenced object differs, the digest differs and the verdict is
  REJECT.
- **Runtime refinement:** the runtime reconstruction is the executable
  form; the formal statement proves the reconstruction function
  inverts the transition sequence. This is the reconstruction evidence
  recorded above (43 objects, 0 unresolved, 5 transitions, digest
  `6dc6c486…`, ADMIT).
- **Lean:** PENDING. **Coq:** supporting `replay_app` / `replay_ext`
  over the abstract transition fold only; the actual Lisp/WASM/tensor/
  oracle state is out of model; as-stated UNVERIFIED; kernel
  UNVERIFIED. **Isabelle:** UNVERIFIED.
- **Computationally tested:** TESTED — the reconstruction evidence
  itself, plus 3 negative reconstruction tests all REJECT
  (test-pipeline-replay.janet 39/39).

### UORW-REPLAY-001 — Computational replay equivalence

- **Computational function:** `uorw/replay.janet`
  `computational-replay` (658), `deep-equal?` (94),
  `machine-env-summary` (162), `count-triples` (118), `crt-state`
  (215), `graph-state` (194).
- **Input domain:** the committed chain (genesis + transitions) plus
  the committed state.
- **Preconditions:** the chain verifies; the reconstruction inputs are
  the committed records.
- **Postconditions:** the replayed state equals the committed state
  field-by-field — the Lisp machine re-evaluates to the same outputs,
  the WASM memory restores the same ten zeros, the tensors recompute to
  the same values, the oracle re-derives the same verdicts.
- **Mathematical invariant:** replay equivalence is about the COMPUTED
  state, not the digests.
- **Runtime refinement:** the runtime compares recomputed values
  field-by-field to the ledger (`deep-equal?`); the formal statement is
  that the replay fold equals the original computation. Bound to the
  reconstruction evidence (43 objects, 0 unresolved, 5 transitions).
- **Lean:** PENDING. **Coq:** supporting lemmas over the abstract fold
  only; as-stated UNVERIFIED; kernel UNVERIFIED. **Isabelle:**
  UNVERIFIED.
- **Computationally tested:** TESTED — gate; test-pipeline-replay.janet
  39/39 (WASM invocation 23 exact + traps, triples 1494 both ways).

### UORW-REPLAY-002 — Hash-chain replay is not computational replay

- **Computational function:** `uorw/replay.janet` `replay` (51,
  hash-chain replay) versus `computational-replay` (658).
- **Input domain:** the committed chain.
- **Preconditions:** none beyond a verified chain.
- **Postconditions:** the two checks are distinct functions with
  distinct labels; a hash-only replay establishes record integrity
  only.
- **Mathematical invariant:** the separation is definitional — two
  distinct check functions, two distinct labels.
- **Runtime refinement:** the runtime runs and reports both separately
  (pipeline REPLAY stage); the formal statement is proved by explicit
  witness (genesis chain; recomputed state-digest byte 152 ≠ 0;
  envelope length 113 confirmed).
- **Lean:** PENDING. **Coq:** PROVED by witness (UORWMachine.v, `Qed`);
  kernel UNVERIFIED. **Isabelle:** UNVERIFIED.
- **Computationally tested:** TESTED — gate; replay separation test in
  test-pipeline-replay.janet 39/39.

### UORW-SPECTRAL-001 — Fixed candidate set (no discovery)

- **Computational function:** `kernels/runtime/graph.janet` `search`
  (343).
- **Input domain:** (seed, epochs); the fixed 16-candidate set from
  `zeta-mirror.owl`.
- **Preconditions:** the candidate set is the 16 from the OWL.
- **Postconditions:** every survivor at every epoch is a member of the
  original 16; no new candidates are generated or discovered.
- **Mathematical invariant:** survivor set ⊆ initial candidate set at
  every epoch.
- **Runtime refinement:** the runtime search only re-ranks (it generates
  no new candidates); the formal statement is that the survivor set
  after any epoch is a subset of the initial set.
- **Lean:** PENDING. **Coq:** PROVED (SpectralOracle.v, `Qed`); kernel
  UNVERIFIED. **Isabelle:** UNVERIFIED.
- **Computationally tested:** TESTED — gate; test-graph 93/93,
  test-search-baselines 43/43.

### UORW-SPECTRAL-002 — Survivor subset and monotone contraction

- **Computational function:** `kernels/runtime/graph.janet` `search`
  (343) — the contraction step.
- **Input domain:** (seed, epochs).
- **Preconditions:** the score function is defined per SPECTRAL-003.
- **Postconditions:** survivors(e+1) ⊆ survivors(e); contraction drops
  exactly the candidates below the median score of the current epoch.
- **Mathematical invariant:** the survivor sequence is monotone
  decreasing.
- **Runtime refinement:** the runtime contraction is the executable
  form of the formal rule.
- **Lean:** PENDING. **Coq:** PROVED (SpectralOracle.v, `Qed`); kernel
  UNVERIFIED. **Isabelle:** UNVERIFIED.
- **Computationally tested:** TESTED — gate; 93/93 + 43/43.

### UORW-SPECTRAL-003 — Score definition and gradient-step correctness

- **Computational function:** `kernels/runtime/graph.janet` `search`
  (343), `sign` (329).
- **Input domain:** (seed, epochs); candidate fitness vectors plus
  spectral seeds.
- **Preconditions:** score = `F_c − 0.5·(|dGamma| + |dPhase|)`; step
  `η = 0.1/(1+e)`, step `0.25/(1+e)`.
- **Postconditions:** one gradient-ascent step moves each coordinate
  toward its seed by `η·λ·sign(d)` and does not increase
  `|dGamma| + |dPhase|` beyond the perturbation bound.
- **Mathematical invariant:** the score is the defined function of (F,
  dGamma, dPhase); the perturbation offsets are deterministic functions
  of (epoch, seed).
- **Runtime refinement:** the runtime score/step is the executable
  form; the Coq model carries the score doubled so λ=0.5 is exact in Z.
  No global-optimum convergence is claimed — only the properties
  justified by the actual objective and algorithm.
- **Lean:** PENDING. **Coq:** PROVED (SpectralOracle.v, `Qed`;
  epoch-0 perturbation bound 90,000 micro units by computation;
  general-epoch bound still open); kernel UNVERIFIED. **Isabelle:**
  UNVERIFIED.
- **Computationally tested:** TESTED — gate.

### UORW-SPECTRAL-004 — Search termination

- **Computational function:** `kernels/runtime/graph.janet` `search`
  (343) — the epoch loop.
- **Input domain:** (seed, epochs), epochs a natural (12 by default).
- **Preconditions:** the epoch count is bounded.
- **Postconditions:** the search returns a result (possibly an empty
  survivor set) within the bound.
- **Mathematical invariant:** the epoch loop is a bounded iteration,
  not an unbounded fixpoint.
- **Runtime refinement:** the runtime loop is a bounded `for` over
  epochs; the formal statement is a termination proof by bounded
  recursion / well-founded descent on the remaining epoch count.
- **Lean:** PENDING. **Coq:** PROVED (SpectralOracle.v, `Qed`); kernel
  UNVERIFIED. **Isabelle:** UNVERIFIED.
- **Computationally tested:** TESTED — gate.

### UORW-ORACLE-001 — Oracle admission soundness

- **Computational function:** `kernels/symbolic/oracle.janet`
  `oracle-verify` (564), `verify-numerical` (543),
  `oracle-typecheck` (493), `oracle-retrieve` (371),
  `oracle-dependencies` (434).
- **Input domain:** (proposition, proof-term) pairs.
- **Preconditions:** the evidence required by the verdict's definition
  is present.
- **Postconditions:** `:numerically-verified` only when the numerical
  content was actually computed (ZM-02: the CRT reconstruction of
  `(123456789+987654321) mod 948892238557` computed from the moduli,
  equal to `1111111110`); `:symbolic-match` only on a name/type match
  (never equivalence); `:rejected` only with a recorded counterexample;
  `:unresolved` when no proof is available (ZM-14 stays unresolved —
  no Hilbert–Pólya operator is manufactured, and the imported RH
  theorem does not prove its existence).
- **Mathematical invariant:** no verdict is assigned without its
  evidence.
- **Runtime refinement:** the runtime verdict constructors are the
  executable form; each verdict path is checked against its evidence.
- **Lean:** PENDING. **Coq:** PROVED (ZMCandidates.v, `Qed`); kernel
  UNVERIFIED. **Isabelle:** UNVERIFIED.
- **Computationally tested:** TESTED — gate; test-oracle 67/67.

### UORW-ORACLE-002 — Kernel-verified requires a receipt

- **Computational function:** `kernels/symbolic/oracle.janet`
  `require-kernel-proof!` (689), `oracle-seal` (659),
  `oracle-axioms` (635); receipt spec `proofs/formal/RECEIPT.md`.
- **Input domain:** a proposition plus a receipt file path.
- **Preconditions:** a receipt exists at
  `proofs/formal/receipts/<theorem-name>.jdn` with the six fields; the
  proof source exists; the toolchain is pinned.
- **Postconditions:** `:kernel-verified` is returned only when all six
  binding-check steps pass; otherwise the verdict is not
  `:kernel-verified` (`require-kernel-proof!` hard-errors).
- **Mathematical invariant:** a receipt binds (proposition, proof
  artifact, toolchain, source digest) and the kernel result is the
  actual exit code plus axiom list.
- **Runtime refinement:** the runtime guard is the executable form of
  the formal receipt-binding check; `oracle-seal` does NOT upgrade a
  verdict (sealing does not prove). Until a kernel produces a receipt,
  the verdict is unreachable by design. **Current fact: no receipt
  exists; `:kernel-verified` is unreachable.**
- **Lean:** PENDING. **Coq:** PROVED (UORWMachine.v, `Qed`); kernel
  UNVERIFIED. **Isabelle:** UNVERIFIED.
- **Computationally tested:** TESTED — gate; the guard's always-error
  behavior is the tested property (no path returns a proof claim).

## Status summary (19 identifiers)

| ID | Computationally tested | Formally proved (Coq) | Kernel verified |
|---|---|---|---|
| UORW-CANON-001 | TESTED | supporting lemmas only, conditional on `u32_rt` | UNVERIFIED |
| UORW-CANON-002 | TESTED | supporting lemmas only, conditional on `u32_rt` | UNVERIFIED |
| UORW-CANON-003 | TESTED | supporting lemmas only, SHA-256 not modelled | UNVERIFIED |
| UORW-APPEND-001 | TESTED | PROVED | UNVERIFIED |
| UORW-APPEND-002 | TESTED | PROVED | UNVERIFIED |
| UORW-PREV-001 | TESTED | PROVED | UNVERIFIED |
| UORW-QUAR-001 | TESTED | PROVED | UNVERIFIED |
| UORW-REF-001 | TESTED | PROVED (corrected hypothesis) | UNVERIFIED |
| UORW-LINEAGE-001 | TESTED | PROVED | UNVERIFIED |
| UORW-DET-001 | TESTED | PROVED | UNVERIFIED |
| UORW-GENESIS-001 | TESTED (reconstruction ADMIT) | supporting lemmas only, abstract fold | UNVERIFIED |
| UORW-REPLAY-001 | TESTED | supporting lemmas only, abstract fold | UNVERIFIED |
| UORW-REPLAY-002 | TESTED | PROVED (by witness) | UNVERIFIED |
| UORW-SPECTRAL-001 | TESTED | PROVED | UNVERIFIED |
| UORW-SPECTRAL-002 | TESTED | PROVED | UNVERIFIED |
| UORW-SPECTRAL-003 | TESTED | PROVED (epoch-0 bound only) | UNVERIFIED |
| UORW-SPECTRAL-004 | TESTED | PROVED | UNVERIFIED |
| UORW-ORACLE-001 | TESTED | PROVED | UNVERIFIED |
| UORW-ORACLE-002 | TESTED | PROVED | UNVERIFIED |

Lean column: PENDING for all 19 (agent in flight). Isabelle column:
UNVERIFIED for all 19 (main chat, no `.thy` in tree, no Isabelle on
host). "PROVED" above means the Coq proof script is closed by `Qed` in
its source file; no kernel has run on any of them.

## Remaining obligations

- **Lean agent in flight.** When it lands, the Lean column fills in and
  `audit/formal-catalog.md` is assembled. No Lean theorem is claimed
  here.
- **Kernel verification of the 14 Coq PROVED theorems.** Requires a
  provisioned Coq/Rocq environment (none on this host). Until a kernel
  runs, they stay PROVED, never KERNEL-VERIFIED — and no receipt exists.
- **The 5 UNVERIFIED-as-stated IDs** (CANON-001/002/003, GENESIS-001,
  REPLAY-001): general u32 round-trip proof (`u32_rt`); real SHA-256;
  157-byte certificate codec; full-state (Lisp/WASM/tensor/oracle)
  reconstruction model; general-epoch perturbation bound.
- **The `:oracle` payload schema extension** (four kernel fields) belongs
  to the owner of `uorw/canonical.janet`. This track does not touch it.
- **Receipt wiring into the gate** belongs to the reconciliation agent
  (it owns verification integration). This track delivers the receipt
  format and the exact check commands; the gate wiring is not done here.
- **ZM-14/15/16** stay UNRESOLVED. No Hilbert–Pólya operator is
  manufactured; no imported RH theorem is asserted to prove its
  existence.
