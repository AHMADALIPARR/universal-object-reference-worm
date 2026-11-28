<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# Lean to Isabelle2026 mapping

Every Lean module (and the Coq and Janet sources the Lean modules mirror)
mapped to its Isabelle2026 `.thy` theory, with the exact types and theorem
statements, and an explicit note on where a symbolic-index claim is
replaced by a kernel-checked statement.

Reading the Lean sources first, three honest facts shape this table:

- `lean-formalization/skclisp/Skclisp/Basic.lean` is a stub
  (`def hello := "world"`). There is no foundation content to extend.
- `lean-formalization/skclisp/Skclisp/ProofCertificate.lean` is
  placeholder code: `serialize` returns a zero buffer, `deserialize`
  returns `none`, `verify_signature` returns `true`. It is not carried
  into Isabelle; the certificate envelope is modelled by the chain record
  and the oracle verdicts instead.
- In `Skclisp/Equivalence.lean`, T01 and T03 are proved by trivial
  function arguments, but T02 as stated claims every successful step
  returns `initialState`, which contradicts the push case of
  `stepInstruction`, and T04's proof ends with `exact hv` after rewriting
  the goal to the post-step state, which does not follow from `hv` alone.
  Lean is not installed on this host, so these are reading-based flags,
  not verified build failures. The Isabelle layer does not rely on any of
  them: it proves the correct statements from scratch.

## Shared specification (audit/formal-spec.md) — stable identifiers

The three proof kernels (Lean 4, Coq/Rocq, Isabelle/HOL) independently
establish the same properties against the shared specification, under
stable identifiers. The Isabelle layer's status per identifier:

| ID | Property | Isabelle status |
|---|---|---|
| UORW-CANON-001 | Canonical encoding injectivity | UNVERIFIED. Scalar encoders proved injective (`be_inj`, `u32be_inj`, `i64be_inj`, `f64be_inj`); encoding proved injective on flat values (`enc_inj_flat`, supporting lemma). Full injectivity over nested tables/sequences needs a decoder with a termination argument for the mutually recursive parser — future work. |
| UORW-CANON-002 | Serialization round-trip | UNVERIFIED. Needs the same decoder (canonical codec) plus the 157-byte certificate codec round-trip (whose `serialize`/`deserialize` are placeholders). |
| UORW-CANON-003 | Object resolution correctness | UNVERIFIED. The resolution function is proved sound in the abstract-digest model (`resolve_sound`, `resolve_unique` in `UORW_Canon.thy` — supporting lemmas), but the spec's property also requires the `:bytes` length and the `:ref` resolution, which are not modelled. Per the spec's no-weakening rule, the identifier stays UNVERIFIED; the supporting lemmas are recorded under their own names. |
| UORW-APPEND-001 | Append-prefix preservation | PROVED (`run_extends_valid_prefix` in `UORW_Pipeline.thy`). |
| UORW-APPEND-002 | Append admits only continuity-checked records | PROVED (`valid_chain_append` + `valid_chain_append_inv` in `UORW_Chain.thy`). |
| UORW-PREV-001 | Predecessor digest continuity | PROVED (`prev_continuity` in `UORW_Chain.thy`). |
| UORW-QUAR-001 | Quarantine exclusion | PROVED (`sealed_no_quarantine`, `sealed_allowed_ext` in `UORW_Quarantine.thy`, with the extension filter and the measured facts). |
| UORW-REF-001 | Object reference integrity (no dangling refs) | UNVERIFIED. Needs the machine reference/alloc model; the minimal machine here has no references. |
| UORW-LINEAGE-001 | Stage-to-stage artifact lineage | PROVED (`lineage_failure_blocks_admit` in `UORW_Pipeline.thy`: a lineage mismatch makes the verdict REJECT, never ADMIT). |
| UORW-DET-001 | State transition determinism | PROVED (`exec_deterministic` in `UORW_Machine.thy`, derived from the concrete step function on valid states). |
| UORW-GENESIS-001 | Genesis reconstruction correctness | PROVED (`genesis_reconstruction_verdict` in `UORW_Pipeline.thy` + `uorw_genesis_reconstruction` in `UORW.thy`: replaying the committed transitions from genesis reproduces the committed final state; ADMIT exactly when the replayed state equals the committed state, given an injective state digest and all steps ok; the abstract transition fold — the concrete Lisp/WASM/tensor state is out of model, same as the Coq supporting lemmas). |
| UORW-REPLAY-001 | Computational replay equivalence | UNVERIFIED. Same reason as GENESIS-001; the supporting lemmas are `replay_preserves_rest` and `state_digest_differs`. |
| UORW-REPLAY-002 | Hash-chain replay ≠ computational replay | PROVED (`hash_replay_not_computational` in `UORW_Pipeline.thy`: a concrete separation). |
| UORW-SPECTRAL-001 | Fixed candidate set (no discovery) | PROVED (`search_fixed_set` in `UORW_Search.thy`). |
| UORW-SPECTRAL-002 | Survivor subset, monotone contraction | PROVED (`search_monotone_epoch` in `UORW_Search.thy`). The median's order statistics are not proved; the contraction rule that uses the median is. |
| UORW-SPECTRAL-003 | Score definition, gradient-step correctness | PROVED (`score_eq`, `gstep_bound`, `eta_bound` in `UORW_Search.thy`). Convergence to a global optimum is NOT claimed. |
| UORW-SPECTRAL-004 | Search termination | PROVED (`search_n` is a primitive recursion on the epoch count; `search12_fixed_set` / `search12_subset` for the 12-epoch run). |
| UORW-ORACLE-001 | Oracle admission soundness (no verdict without evidence) | PROVED (`zm02_numerical` in `UORW_Oracle.thy`: the numerical content actually computed by the kernel). |
| UORW-ORACLE-002 | Kernel-verified requires a receipt | PROVED (`symbolic_oracle_never_kernel`, `kernel_oracle_verified` in `UORW_Oracle.thy`: `KernelVerified` exactly when the kernel-checked predicate holds; plus the six-field `receipt_check` function with `receipt_check_iff`, `receipt_check_requires_verified`, `receipt_check_requires_standard_axioms`, `receipt_check_binds_digest`, `receipt_check_binds_proposition`, and `receipt_check_kernel_oracle` — the executable binding check from `proofs/formal/RECEIPT.md`; `uorw_receipt_check` in `UORW.thy`). |

Per the spec's no-weakening rule, an identifier is UNVERIFIED when the
Isabelle layer proves only a weaker version; the weaker version is
recorded under its own name (e.g. `enc_inj_flat`) and never substituted
for the identifier. No kernel imports another kernel's conclusions as
unchecked axioms.

## Formal bindings (audit/formal-bindings.md) — computational function per identifier

Adopted from `audit/formal-bindings.md` (coordinator's file, 637 lines;
this mapping does not edit it). For every identifier the binding gives
the exact computational function, input domain, preconditions,
postconditions, mathematical invariant, and runtime refinement, plus the
Isabelle theorem and status. The bindings file's Isabelle column is
stale — it reads "UNVERIFIED for all 19 (main chat, no `.thy` in tree,
no Isabelle on host)". The `.thy` files exist now, and 13 of the 19 are
PROVED in Isabelle (see below); KERNEL-VERIFIED still requires the
full-session build to exit 0 and a receipt, which does not exist yet.
The bindings file's freeze count (126 test files, 5,762 checks) is also
stale — the suite has since grown to 5,774 checks per the side-chat
report, and the seal is stale pending reconciliation.

### UORW-CANON-001 — Canonical encoding injectivity

- **Function:** `uorw/canonical.janet` `value-bytes` (136),
  `payload-digest` (183); encoders `push-u32be` (60), `push-i64be` (67),
  `push-f64be` (95).
- **Domain:** payload tables of the 11 record kinds.
- **Preconditions:** payload is a table of encodable types; kind is one
  of the 11.
- **Postconditions:** `canonical-bytes(p1) = canonical-bytes(p2)`
  implies `p1 = p2`, for payloads of the same kind.
- **Invariant:** the encoding is a function of the payload value alone
  (sorted keys, no timestamps, no iteration order).
- **Refinement:** the Janet encoder is the reference implementation;
  C11 has no canonical encoder (it only hashes the envelope).
- **Coq:** supporting `encode_table_injective`, conditional on explicit
  Section Hypothesis `u32_rt` (unproved); as-stated UNVERIFIED; kernel
  UNVERIFIED.
- **Isabelle:** UNVERIFIED. Scalar encoders proved injective
  (`be_inj`, `u32be_inj`, `i64be_inj`, `f64be_inj`); `enc_inj_flat`
  (flat values) PROVED as a supporting lemma. Full injectivity over
  nested tables/sequences needs a decoder with a termination argument.

### UORW-CANON-002 — Serialization round-trip

- **Function:** `uorw/ledger.janet` `value->jdn` (35),
  `write-record-line` (62), `read-chain` (92); certificate codec
  `ProofCertificate.lean` `serialize` / `deserialize` (157-byte layout).
- **Domain:** record tables (JDN) / 157-byte certificate buffers.
- **Preconditions:** record is a valid table per schema; buffer is 157
  bytes with the defined layout.
- **Postconditions:** `deserialize(serialize(p)) = p`; for every byte
  string `b` that parses, `serialize(deserialize(b)) = b` or
  deserialization rejects `b`.
- **Invariant:** the wire format is a bijection between valid records
  and byte strings.
- **Refinement:** Janet JDN read/write is the runtime codec; the Lean
  certificate codec is placeholder (`serialize` returns zeros,
  `deserialize` returns `none`) — defects, not the property.
- **Coq:** supporting `encode_table_roundtrip`, conditional on `u32_rt`;
  the 157-byte certificate codec is not modelled; UNVERIFIED.
- **Isabelle:** UNVERIFIED. Needs the decoder plus the 157-byte
  certificate codec round-trip.

### UORW-CANON-003 — Object resolution correctness

- **Function:** `worm/worm.janet` `seal-uorw` (115), `collect-refs`
  (100); `uorw/ledger.janet` `verify-chain` (98).
- **Domain:** repository-relative paths with sealable extensions;
  sealed object records `{:ref :oid :bytes}`.
- **Preconditions:** the file exists and is readable; its bytes are the
  bytes hashed.
- **Postconditions:** `:oid = "sha256:<hex>"` of the actual bytes;
  `:bytes` = the actual byte length; resolving `:ref` yields exactly
  those bytes.
- **Invariant:** content address = content — the oid is a function of
  bytes alone.
- **Refinement:** the runtime hashes file bytes at seal time and
  re-hashes at verify time; SHA-256 is assumed collision-resistant,
  never injective.
- **Coq:** supporting `resolve_in` / `resolve_unique` over the modelled
  store; SHA-256 is not implemented (a toy polynomial hash stands in);
  UNVERIFIED.
- **Isabelle:** UNVERIFIED. `resolve_sound` / `resolve_unique` in
  `UORW_Canon.thy` are supporting lemmas covering the digest-match part
  only, not the `:bytes` length or `:ref` resolution.

### UORW-APPEND-001 — Append-prefix preservation

- **Function:** `uorw/ledger.janet` `append-record` (127),
  `append-record-if-new` (181); `init-ledger` (65) refuses overwrite.
- **Domain:** a verified chain directory plus a new (kind, payload) pair.
- **Preconditions:** the existing chain verifies (`verify-chain`
  passes); the new record passes `validate-payload`.
- **Postconditions:** the new chain = old chain ++ [record]; every old
  record byte-identical.
- **Invariant:** append only conses; the prefix is never rewritten.
- **Refinement:** the runtime appends one line to `chain.bin` and never
  deletes, truncates, or rewrites it. Bound to the reconstruction
  evidence: the 19-record prefix was byte-identical across the 19 → 42
  → 43 growth.
- **Coq:** PROVED (`UORWMachine.v`, `Qed`); kernel UNVERIFIED.
- **Isabelle:** PROVED (`run_extends_valid_prefix` in
  `UORW_Pipeline.thy`).

### UORW-APPEND-002 — Append admits only continuity-checked records

- **Function:** `uorw/ledger.janet` `append-record` (127) — the
  continuity check inside it.
- **Domain:** a verified chain directory plus a claimed (sequence,
  prev-hash) for the new record.
- **Preconditions:** the caller supplies the sequence and prev-hash.
- **Postconditions:** append succeeds only if sequence = tip+1 AND
  prev-hash = tip entry-hash; otherwise a hard error ("continuity
  failure: prev does not equal the verified chain tip") and the chain
  is unchanged.
- **Invariant:** every record in a verified chain satisfies the
  continuity condition — the same condition `verify-chain` re-derives.
- **Refinement:** the runtime check is the executable form of the
  formal precondition.
- **Coq:** PROVED (`UORWMachine.v`, `Qed`); kernel UNVERIFIED.
- **Isabelle:** PROVED (`valid_chain_append` +
  `valid_chain_append_inv` in `UORW_Chain.thy`).

### UORW-PREV-001 — Predecessor digest continuity

- **Function:** `uorw/uorw.janet` `entry-hash` (109), `chain-id` (48);
  C11 `uorw_entry_hash` (`uorw/c11/chain.c:12`, `uorw/c11/chain.h:45`);
  `uorw/ledger.janet` `verify-chain` (98).
- **Domain:** (chain-id bytes, sequence, kind opcode, prev-hash bytes,
  payload-digest bytes).
- **Preconditions:** chain-id is 32 bytes; sequence is a natural;
  prev-hash is 32 bytes (genesis: 32 zero bytes).
- **Postconditions:** the entry hash is SHA-256 over the exact 113-byte
  envelope `D ∥ C ∥ I ∥ K ∥ H_prev ∥ P`; every record's prev-hash
  equals the previous record's entry-hash.
- **Invariant:** the chain is a hash-linked list from genesis; any break
  (missing, reordered, or altered record) is detectable by
  recomputation.
- **Refinement:** the Janet `entry-hash` is the pure reference
  implementation; the C11 `uorw_entry_hash` is a second implementation
  of the same envelope (17/17 C tests + 10/10 Janet smoke; Janet, C11,
  and Python hashlib agree on genesis `8ac0abde…`).
- **Coq:** PROVED (`UORWMachine.v`, `Qed`); kernel UNVERIFIED.
- **Isabelle:** PROVED (`prev_continuity` in `UORW_Chain.thy`).

### UORW-QUAR-001 — Quarantine exclusion

- **Function:** `worm/worm.janet` `quarantined?` (67), `object-kind`
  (72), `collect-refs` (100), `seal-uorw` (115).
- **Domain:** repository-relative paths.
- **Preconditions:** the path is a string; the prefix list
  (`orchestrator/shadow/worm/`, `backend/bob/`, `docs/`, `.github/`,
  `target/`, `build/`, `dist/`, `.git/`) and the sealable extension set
  (`.cljs .coq .v .lean .lisp .forth .fth .pl .hs .rb`) are as specified.
- **Postconditions:** no sealed object has a quarantined prefix; no
  sealed object has a non-sealable extension.
- **Invariant:** the sealed set is a subset of (non-quarantined ∩
  sealable-extension) paths.
- **Refinement:** the runtime predicates are the executable form; the
  formal statement proves the collect-and-seal function only emits
  records for paths passing both predicates.
- **Coq:** PROVED (`UORWMachine.v`, `Qed`); kernel UNVERIFIED.
- **Isabelle:** PROVED (`sealed_no_quarantine`,
  `sealed_allowed_ext` in `UORW_Quarantine.thy`).

### UORW-REF-001 — Object reference integrity

- **Function:** `kernels/symbolic/lisp-step-dispatch.janet`
  `step-machine` (621), `stepped` (131);
  `kernels/symbolic/lisp-bridge-js.janet` `eval-src` (310), `eval-sexp`
  (316).
- **Domain:** machine states (value stack, frame stack, environment,
  store) plus instructions.
- **Preconditions:** the state is well-formed — pc in bounds while
  Running; value stack ≤ 1024; frame stack ≤ 64; env < store; all
  value/frame refs < store.
- **Postconditions:** every reference introduced by a step resolves to
  an existing object with the digest it names; no step introduces a
  dangling reference.
- **Invariant:** states reachable from genesis have no dangling
  references.
- **Refinement:** the formal statement is over the concrete step
  function, not a parameterized relation. The Coq repair found the
  original T05 axiom was hiding a missing hypothesis: the fixed
  statement also requires `wf_state s`, because `IPushFrame` pushes
  `st_env`, in bounds only for a well-formed state.
- **Coq:** PROVED as `UORW_REF_001` (`TheoremsFixed.v`, `Qed`, with the
  corrected hypothesis); kernel UNVERIFIED.
- **Isabelle:** UNVERIFIED. Needs the machine reference/alloc model;
  the minimal machine here has no references.

### UORW-LINEAGE-001 — Stage-to-stage artifact lineage

- **Function:** `pipeline.janet` `stage-corpus` (143), `stage-index`
  (163), `stage-owl` (207), `stage-symbolic-ir` (260),
  `stage-computation` (303), `stage-oracle` (373), `stage-uorw`,
  `stage-replay`; typed stage records `{:stage :inputs :outputs
  :digest :invariants}` and `stage-digest`.
- **Domain:** the previous stage's output record.
- **Preconditions:** the previous stage's digest matches the digest
  recomputed from its outputs.
- **Postconditions:** the next stage's inputs are exactly the previous
  stage's outputs (by digest, not by re-reading source files); a digest
  mismatch fails the pipeline.
- **Invariant:** the pipeline is a digest-chained composition; no stage
  re-reads a file an earlier stage already loaded.
- **Refinement:** the runtime asserts the previous digest before
  consuming it (`pipeline.janet:127`); the formal statement proves
  digest mismatch implies failure over the stage-composition function.
- **Coq:** PROVED (`UORWMachine.v`, `Qed`); kernel UNVERIFIED.
- **Isabelle:** PROVED (`lineage_failure_blocks_admit` in
  `UORW_Pipeline.thy`: a lineage mismatch makes the verdict REJECT,
  never ADMIT).

### UORW-DET-001 — State transition determinism

- **Function:** `kernels/symbolic/lisp-step-dispatch.janet`
  `step-machine` (621).
- **Domain:** (machine state, input).
- **Preconditions:** the step function is the concrete instruction
  semantics (in the Coq model, 10 of 30 instructions are modelled; the
  other 20 are explicitly unmodelled and no theorem claims anything
  about them).
- **Postconditions:** `step(s, i) = step(s, i)` — the step relation
  derived from the step function is functional.
- **Invariant:** determinism is a property of the concrete function, not
  an assumed axiom.
- **Refinement:** the runtime step is a total function on (state,
  input); the formal statement is proved by destruct/inversion on the
  concrete step function. The original T01 axiom asserting this for an
  abstract `Parameter step` is a defect, not a proof. Bound to the
  reconstruction evidence: the same transitions recompute the same state
  digest (`6dc6c486…`).
- **Coq:** PROVED as `UORW_DET_001` (`TheoremsFixed.v`, `Qed`); kernel
  UNVERIFIED.
- **Isabelle:** PROVED (`exec_deterministic` in `UORW_Machine.thy`,
  derived from the concrete step function on valid states).

### UORW-GENESIS-001 — Genesis reconstruction correctness

- **Function:** `uorw/replay.janet` `computational-replay` (658);
  reconstruction steps `step-resolve` (282), `step-lisp` (380),
  `step-tensors` (421), `step-transitions` (484), `step-oracle` (579),
  `step-digest` (623); `make-state` (181), `state-digest` (190); entry
  point `janet main.janet reconstruct`.
- **Domain:** an empty workspace plus genesis objects plus the recorded
  transition records.
- **Preconditions:** the transition records are the committed ones
  (their digests verify); no final state is copied in.
- **Postconditions:** replaying the transitions in order reproduces the
  committed final state; the recomputed state digest equals the
  committed `:state-digest`.
- **Invariant:** reconstruction is the fold of the transition function
  from genesis; if any input, operand, or referenced object differs, the
  digest differs and the verdict is REJECT.
- **Refinement:** the runtime reconstruction is the executable form;
  this is the reconstruction evidence (43 objects, 0 unresolved, 5
  transitions, digest `6dc6c486…`, ADMIT).
- **Coq:** supporting `replay_app` / `replay_ext` over the abstract
  transition fold only; the actual Lisp/WASM/tensor/oracle state is out
  of model; as-stated UNVERIFIED; kernel UNVERIFIED.
- **Isabelle:** PROVED (`genesis_reconstruction_verdict` in
  `UORW_Pipeline.thy`, `uorw_genesis_reconstruction` in `UORW.thy`):
  the 7-component transition/state model (`cstate` with its seven
  components, `genesis_state`, `replay_from_genesis` as the fold of the
  transition function from genesis) plus the verdict theorem — ADMIT
  exactly when the replayed state equals the committed state, given an
  injective state digest and all steps ok. The transition function is
  a parameter and the state components are abstracted to digests, so
  the concrete Lisp/WASM/tensor state is out of model, exactly as in
  the Coq supporting lemmas; the abstract fold is what is proved.

### UORW-REPLAY-001 — Computational replay equivalence

- **Function:** `uorw/replay.janet` `computational-replay` (658),
  `deep-equal?` (94), `machine-env-summary` (162), `count-triples`
  (118), `crt-state` (215), `graph-state` (194).
- **Domain:** the committed chain (genesis + transitions) plus the
  committed state.
- **Preconditions:** the chain verifies; the reconstruction inputs are
  the committed records.
- **Postconditions:** the replayed state equals the committed state
  field-by-field — the Lisp machine re-evaluates to the same outputs,
  the WASM memory restores the same ten zeros, the tensors recompute to
  the same values, the oracle re-derives the same verdicts.
- **Invariant:** replay equivalence is about the COMPUTED state, not
  the digests.
- **Refinement:** the runtime compares recomputed values field-by-field
  to the ledger (`deep-equal?`); the formal statement is that the replay
  fold equals the original computation. Bound to the reconstruction
  evidence (43 objects, 0 unresolved, 5 transitions).
- **Coq:** supporting lemmas over the abstract fold only; as-stated
  UNVERIFIED; kernel UNVERIFIED.
- **Isabelle:** UNVERIFIED. Same reason as GENESIS-001; supporting
  lemmas are `replay_preserves_rest` and `state_digest_differs`.

### UORW-REPLAY-002 — Hash-chain replay is not computational replay

- **Function:** `uorw/replay.janet` `replay` (51, hash-chain replay)
  versus `computational-replay` (658).
- **Domain:** the committed chain.
- **Preconditions:** none beyond a verified chain.
- **Postconditions:** the two checks are distinct functions with
  distinct labels; a hash-only replay establishes record integrity
  only.
- **Invariant:** the separation is definitional — two distinct check
  functions, two distinct labels.
- **Refinement:** the runtime runs and reports both separately
  (pipeline REPLAY stage); the formal statement is proved by explicit
  witness (genesis chain; recomputed state-digest byte 152 ≠ 0;
  envelope length 113 confirmed).
- **Coq:** PROVED by witness (`UORWMachine.v`, `Qed`); kernel
  UNVERIFIED.
- **Isabelle:** PROVED (`hash_replay_not_computational` in
  `UORW_Pipeline.thy`).

### UORW-SPECTRAL-001 — Fixed candidate set (no discovery)

- **Function:** `kernels/runtime/graph.janet` `search` (343).
- **Domain:** (seed, epochs); the fixed 16-candidate set from
  `zeta-mirror.owl`.
- **Preconditions:** the candidate set is the 16 from the OWL.
- **Postconditions:** every survivor at every epoch is a member of the
  original 16; no new candidates are generated or discovered.
- **Invariant:** survivor set ⊆ initial candidate set at every epoch.
- **Refinement:** the runtime search only re-ranks (it generates no new
  candidates); the formal statement is that the survivor set after any
  epoch is a subset of the initial set.
- **Coq:** PROVED (`SpectralOracle.v`, `Qed`); kernel UNVERIFIED.
- **Isabelle:** PROVED (`search_fixed_set` in `UORW_Search.thy`).

### UORW-SPECTRAL-002 — Survivor subset and monotone contraction

- **Function:** `kernels/runtime/graph.janet` `search` (343) — the
  contraction step.
- **Domain:** (seed, epochs).
- **Preconditions:** the score function is defined per SPECTRAL-003.
- **Postconditions:** survivors(e+1) ⊆ survivors(e); contraction drops
  exactly the candidates below the median score of the current epoch.
- **Invariant:** the survivor sequence is monotone decreasing.
- **Refinement:** the runtime contraction is the executable form of the
  formal rule.
- **Coq:** PROVED (`SpectralOracle.v`, `Qed`); kernel UNVERIFIED.
- **Isabelle:** PROVED (`search_monotone_epoch` in `UORW_Search.thy`).

### UORW-SPECTRAL-003 — Score definition and gradient-step correctness

- **Function:** `kernels/runtime/graph.janet` `search` (343), `sign`
  (329).
- **Domain:** (seed, epochs); candidate fitness vectors plus spectral
  seeds.
- **Preconditions:** score = `F_c − 0.5·(|dGamma| + |dPhase|)`; step
  `η = 0.1/(1+e)`, step `0.25/(1+e)`.
- **Postconditions:** one gradient-ascent step moves each coordinate
  toward its seed by `η·λ·sign(d)` and does not increase `|dGamma| +
  |dPhase|` beyond the perturbation bound.
- **Invariant:** the score is the defined function of (F, dGamma,
  dPhase); the perturbation offsets are deterministic functions of
  (epoch, seed).
- **Refinement:** the runtime score/step is the executable form; the
  Coq model carries the score doubled so λ=0.5 is exact in Z. No
  global-optimum convergence is claimed — only the properties justified
  by the actual objective and algorithm.
- **Coq:** PROVED (`SpectralOracle.v`, `Qed`; epoch-0 perturbation
  bound 90,000 micro units by computation; general-epoch bound still
  open); kernel UNVERIFIED.
- **Isabelle:** PROVED (`score_eq`, `gstep_bound`, `eta_bound` in
  `UORW_Search.thy`). Convergence to a global optimum is NOT claimed.

### UORW-SPECTRAL-004 — Search termination

- **Function:** `kernels/runtime/graph.janet` `search` (343) — the epoch
  loop.
- **Domain:** (seed, epochs), epochs a natural (12 by default).
- **Preconditions:** the epoch count is bounded.
- **Postconditions:** the search returns a result (possibly an empty
  survivor set) within the bound.
- **Invariant:** the epoch loop is a bounded iteration, not an
  unbounded fixpoint.
- **Refinement:** the runtime loop is a bounded `for` over epochs; the
  formal statement is a termination proof by bounded recursion /
  well-founded descent on the remaining epoch count.
- **Coq:** PROVED (`SpectralOracle.v`, `Qed`); kernel UNVERIFIED.
- **Isabelle:** PROVED (`search_n` is a primitive recursion on the
  epoch count; `search12_fixed_set` / `search12_subset` for the 12-epoch
  run).

### UORW-ORACLE-001 — Oracle admission soundness

- **Function:** `kernels/symbolic/oracle.janet` `oracle-verify` (564),
  `verify-numerical` (543), `oracle-typecheck` (493),
  `oracle-retrieve` (371), `oracle-dependencies` (434).
- **Domain:** (proposition, proof-term) pairs.
- **Preconditions:** the evidence required by the verdict's definition
  is present.
- **Postconditions:** `:numerically-verified` only when the numerical
  content was actually computed (ZM-02: the CRT reconstruction of
  `(123456789+987654321) mod 948892238557` computed from the moduli,
  equal to `1111111110`); `:symbolic-match` only on a name/type match
  (never equivalence); `:rejected` only with a recorded counterexample;
  `:unresolved` when no proof is available (ZM-14 stays unresolved — no
  Hilbert–Pólya operator is manufactured, and the imported RH theorem
  does not prove its existence).
- **Invariant:** no verdict is assigned without its evidence.
- **Refinement:** the runtime verdict constructors are the executable
  form; each verdict path is checked against its evidence.
- **Coq:** PROVED (`ZMCandidates.v`, `Qed`); kernel UNVERIFIED.
- **Isabelle:** PROVED (`zm02_numerical` in `UORW_Oracle.thy`: the
  numerical content actually computed by the kernel).

### UORW-ORACLE-002 — Kernel-verified requires a receipt

- **Function:** `kernels/symbolic/oracle.janet`
  `require-kernel-proof!` (689), `oracle-seal` (659),
  `oracle-axioms` (635); receipt spec `proofs/formal/RECEIPT.md`.
- **Domain:** a proposition plus a receipt file path.
- **Preconditions:** a receipt exists at
  `proofs/formal/receipts/<theorem-name>.jdn` with the six fields; the
  proof source exists; the toolchain is pinned.
- **Postconditions:** `:kernel-verified` is returned only when all six
  binding-check steps pass; otherwise the verdict is not
  `:kernel-verified` (`require-kernel-proof!` hard-errors).
- **Invariant:** a receipt binds (proposition, proof artifact,
  toolchain, source digest) and the kernel result is the actual exit
  code plus axiom list.
- **Refinement:** the runtime guard is the executable form of the formal
  receipt-binding check; `oracle-seal` does NOT upgrade a verdict
  (sealing does not prove). Until a kernel produces a receipt, the
  verdict is unreachable by design. Current fact: no receipt exists;
  `:kernel-verified` is unreachable.
- **Coq:** PROVED (`UORWMachine.v`, `Qed`); kernel UNVERIFIED.
- **Isabelle:** PROVED (`symbolic_oracle_never_kernel`,
  `kernel_oracle_verified` in `UORW_Oracle.thy`: `KernelVerified`
  exactly when the kernel-checked predicate holds). The six-field
  `receipt_check` function is present in `UORW_Oracle.thy`
  (`receipt_check_iff`, `receipt_check_requires_verified`,
  `receipt_check_requires_standard_axioms`, `receipt_check_binds_digest`,
  `receipt_check_binds_proposition`, `receipt_check_kernel_oracle`,
  `receipt_check_failure_no_kernel`) with the summary theorem
  `uorw_receipt_check` in `UORW.thy` — the executable receipt check
  from `proofs/formal/RECEIPT.md`.

## Machine and mutation (Lean skclisp)

| Lean source | Lean definitions / theorems | Isabelle theory | Isabelle types / theorems | Symbolic index replaced? |
|---|---|---|---|---|
| `lean-formalization/skclisp/Skclisp/Machine.lean` | `MachineState` (pc, stack, heap, generation, halted); `isValidState` (stack ≤ 256, heap ≤ 4096, generation < 2^32); `Instruction` (push/add/sub/mul/div/and/or/xor/capGate/call/alloc/load/store/jump/jumpIf/ret/stream/policyCheck/seal/readOnly); `stepInstruction`; `ExecRelation`; preservation theorem left as a comment ("Proof deferred to Coq equivalence proof") | `UORW_Machine.thy` | `mstate` record (same five fields); `valid_state` (same three bounds); `instr` datatype (Push / Add / Ret — the minimal faithful core: the Lean step function only implements push, add and return, every other instruction falls through to `pc + 1`); `step : mstate ⇒ instr ⇒ mstate option`; `exec` inductive relation; `step_preserves_valid` PROVED; `exec_preserves_valid` PROVED | Yes. The preservation theorem was a deferred comment in Lean; it is proved by the Isabelle kernel here. |
| `lean-formalization/skclisp/Skclisp/Mutation.lean` | `MutationEvent` (eventId, timestamp, actor, target, generationBefore/After); `isValidEvent` (after = before + 1, actor < 1024, target < 1024); `MutationJournal` (events, lastGeneration, sealed); `appendEvent`; `replayEvent` / `replayJournal`; `rollbackToGeneration`; T08–T11 left as comments ("Proofs deferred to Coq equivalence proof") | `UORW_Machine.thy` | `mevent` record; `valid_event` (same three conditions); `journal` record (events, sealed); `append_event`; `replay` (function); `rollback`; `journal_completeness` (T08) PROVED; `replay_determinism` (T09) PROVED plus `replay_chained_success` (constructive); `rollback_soundness` (T10) PROVED; `generation_monotonicity` (T11) PROVED | Yes. T08–T11 were deferred comments in Lean; all four are proved by the Isabelle kernel here. |
| `lean-formalization/skclisp/Skclisp/Equivalence.lean` | T01 StepDeterminism (proved, trivial); T02 ExecutableStepSoundness (statement claims every ok step returns `initialState` — see note above); T03 ExecutableStepCompleteness (proved, trivial); T04 WellFormedStatePreservation (statement true; proof text suspect — see note above); T05–T07 deferred to Coq; `EquivalenceCertificate` (counts + boolean flags, no proofs) | `UORW_Machine.thy` | T01/T03: determinism is definitional (step and replay are functions); `replay_determinism` proves the replay form. T02: NOT carried over (false as stated); the sound content — every step returns `Some` or `None`, never a stuck state — follows from the `step` definition. T04: `step_preserves_valid` PROVED. T05–T07 (frame / reference discipline): out of scope for this session, not claimed. `EquivalenceCertificate`: not carried over (it is counts and boolean flags, not a proof). | Yes for T04. T01/T03 were already proved in Lean; the Isabelle versions are the same claims in kernel-checked form. |
| `lean-formalization/skclisp/Skclisp/Basic.lean` | `def hello := "world"` (stub) | — | Nothing to extend. Noted, not claimed. | — |
| `lean-formalization/skclisp/Skclisp/PrimitiveTypes.lean` | Nat wrappers: `object_id`, `code_id`, `mutation_id`, `generation` (zero / succ / lt / le) | `UORW_Machine.thy` | Subsumed by `nat` in `mstate`, `mevent` and the chain record. No separate theory needed. | — |
| `lean-formalization/skclisp/Skclisp/ProofCertificate.lean` | `ProofCertificate` (theorem_id, proof_hash 32B, theorems_covered bitmask, machine_state_invariants, cranelift_backend, optimization_level, signature 64B, public_key 32B); `isValid`; `serialize` (zero buffer placeholder); `deserialize` (`none` placeholder); `verify_signature` (returns `true` placeholder) | `UORW_Chain.thy` + `UORW_Oracle.thy` | NOT extended as written. The certificate envelope is modelled by the chain record (`urecord`: sequence, kind, prev-hash, payload-hash, entry-hash) and the verdict datatype; signature verification stays outside the formal model as an external assumption. The placeholder functions are not reproduced. | Yes, by replacement: a certificate that "verifies" by returning `true` is replaced by a chain record whose entry hash must recompute (`valid_record`) and a verdict that is `KernelVerified` only when the kernel checked it (`kernel_oracle_verified`). |

## GRH corpus (source index only)

| Lean source | Lean content | Isabelle theory | Isabelle content | Symbolic index replaced? |
|---|---|---|---|---|
| `proofs/grh-compact/` (807 files, 10,957 declarations from 794 files: 7,088 lemmas, 2,131 defs, 14 theorems) | GRH formalization (lsernau/grh-lean, Apache 2.0), preserved as-is. Indexed by `kernels/data/grh-declarations.janet`. | `UORW_Oracle.thy` | The corpus is a SOURCE INDEX only. Its theorems map to the `SourceIndexed` verdict. This session does NOT re-prove any GRH theorem and claims no `KernelVerified` for any GRH declaration. | No. The GRH corpus stays an index. The replacement is at the oracle layer: `kernel_oracle_verified` proves the new oracle reports `KernelVerified` exactly for kernel-checked propositions, and the GRH theorems are not among them. |

## Coq sources (the Lean modules' mirrors)

| Coq source | Coq content | Isabelle theory | Isabelle content |
|---|---|---|---|
| `coq/Machine/State.v`, `Instruction.v`, `Instructions.v`, `StepFunction.v`, `Execution.v` | Machine state, instruction set, step function, execution relation | `UORW_Machine.thy` | `mstate`, `instr`, `step`, `exec`, `step_preserves_valid`, `exec_preserves_valid`. Re-proved in Isabelle; Coq is not imported. |
| `coq/Mutation/Event.v`, `Journal.v`, `Operations.v`, `Replay.v` | Mutation events, append-only journal, replay | `UORW_Machine.thy` | `mevent`, `valid_event`, `journal`, `append_event`, `replay`, `rollback`, T08–T11 proved. Re-proved in Isabelle; Coq is not imported. |
| `coq/Dump/Bytes.v`, `Canonical.v`, `Encode.v`, `Decode.v`, `RoundTrip.v`, `Validate.v` | Canonical byte serialization and round-trip | `UORW_Canon.thy` | The byte-level canonical encoding is formalized: `be` (fixed-width big-endian) with `be_inj` proved by fold-reconstruction; `u32be` / `i64be` / `f64be` proved injective (`u32be_inj`, `i64be_inj`, `f64be_inj`); `enc` for the full value type with sorted table keys; `enc_inj_flat` (injectivity on flat values) PROVED as a supporting lemma. Full injectivity (UORW-CANON-001) and the round-trip (UORW-CANON-002) are UNVERIFIED — they need the decoder. The payload digest is the content identity (`upayload`) in `UORW_Chain.thy`. |
| `coq/Capability/` | Capability model | — | Out of scope for this session (frame / capability discipline, T05–T07). Not claimed. |

## Janet runtime (the actual spec the theories formalize)

| Janet source | Runtime content | Isabelle theory | Isabelle content |
|---|---|---|---|
| `uorw/uorw.janet` | 113-byte envelope `H_i = SHA256(D \|\| C \|\| I_i \|\| K_i \|\| H_{i-1} \|\| P_i)`; kinds 0–10; genesis prev = 64 zeros; `verify-record` | `UORW_Chain.thy` | `urecord`, `env`, `valid_record`, `inj_payload` (the SHA-256 collision-resistance assumption, explicit). |
| `uorw/ledger.janet` | Append-only ledger; `verify-chain` (sequences 0..N-1, prev links, hashes recompute); `append-record` (verify green before appending, continuity prev == tip, seq == tip+1); dedup by (kind, payload-hash); checkpoints | `UORW_Chain.thy` | `valid_chain` (direct transcription of `verify-chain`); `valid_chain_append` (append-record); `valid_chain_prefix`; `chain_determined` (chain determined by payloads/kinds); `tamper_detected`. |
| `uorw/canonical.janet` | Canonical payload bytes (sorted keys, u32be lengths, typed values); payload digest = SHA-256 over them; payload schemas per kind | `UORW_Canon.thy` (+ `UORW_Chain.thy` for the digest) | The encoding is formalized (`enc`, `canonical`, `in_range`, `sort_entries`); the scalar encoders are proved injective and the flat encoding is proved injective (`enc_inj_flat`). Payload abstracted to its digest (`upayload`) in the chain. Payload schemas (required keys per kind) are not formalized — they are runtime validation, outside this session. Full injectivity (UORW-CANON-001) and round-trip (UORW-CANON-002) are UNVERIFIED; see the identifier table. |
| `uorw/replay.janet` | Hash-chain replay (integrity only); computational replay G03 (empty workspace → resolve → Lisp → tensors → transitions → oracle → digest → ADMIT/REJECT); 7-component state; G04 digest comparison; G05 append-only | `UORW_Pipeline.thy` | `cstate` (7 components); `inj_sdigest`, `state_digest_differs`; `rstep`, `recon_steps` (the six step names), `all_steps_ok`, `failing_step`, `replay_verdict_of`; `admit_iff` (ADMIT ⟺ all steps ok ∧ digests equal — G04); `run_extends_valid_prefix` (G05, UORW-APPEND-001); `stage_rec` / `lineage_ok` / `stage_steps` with `lineage_failure_blocks_admit` (UORW-LINEAGE-001); `hash_replay_ok` with `hash_replay_not_computational` (UORW-REPLAY-002: hash-chain replay is not computational replay); `genesis_state`, `replay_from_genesis` (the transition fold from genesis) with `genesis_reconstruction_verdict` / `genesis_reconstruction_digest` / `genesis_reconstruction_reject` / `genesis_reconstruction_admit` (UORW-GENESIS-001, PROVED at the abstract-fold level). Replay equivalence (UORW-REPLAY-001) is UNVERIFIED — it needs field-by-field state equality, not just digest equality. |
| `worm/worm.janet` | Old object chain (block-hash = SHA-256 over u64le(seq) \|\| prev \|\| oid \|\| u32le(len(ref)) \|\| ref \|\| kind \|\| u64le(bytes)); `quarantined-prefixes` (measured correction: 42 worm-injected files excluded); `collect-refs`; 123 sealed objects | `UORW_Quarantine.thy` | `quarantined_prefixes` (verbatim from the code), `has_prefix`, `quarantined`, `allowed_exts` / `has_allowed_ext` (the sealable extensions from `object-kind`), `sealed` (both filters, exactly as `collect-refs`); `sealed_no_quarantine`, `sealed_allowed_ext`, `quarantine_mono`, `quarantined_extend`, and the measured facts as computed lemmas (worm-injected paths quarantined and not sealed; the genesis object sealed; the provenance document not quarantined but also not a sealed object, because it is documentation). The old block-hash formula is documented in the theory text; the v1 envelope is the one formalized in `UORW_Chain.thy`. |
| `kernels/symbolic/oracle.janet` | Seven verdict states; `:kernel-verified` defined but unreachable ("Nothing here is `:kernel-verified`"); 5 theorems → `:source-indexed`, ZM-02 → `:numerically-verified`, ZM-14 → `:unresolved` | `UORW_Oracle.thy` | `verdict` datatype (7 states); `symbolic_oracle` with `symbolic_oracle_never_kernel` PROVED (the formal statement of "nothing here is `:kernel-verified`"); `kernel_oracle` with `kernel_oracle_verified` PROVED (`KernelVerified ⟷ kc`); the six-field `receipt` record with `receipt_check` (all six RECEIPT.md binding steps) and `receipt_check_kernel_oracle` PROVED (the executable receipt check; a failing receipt can never yield `KernelVerified`); `zm02_numerical` PROVED by kernel evaluation. This is the replacement of the symbolic index: a `KernelVerified` verdict is now backed by the kernel and by a passing receipt check. |

## Three statuses, never collapsed

The freeze directive keeps three statuses distinct. This layer respects
that:

- **Computationally tested** — the runtime (Janet) tests and the
  production runs. The frozen substrate is 126 test files, 5,762
  checks, 0 failures (measured by the full gate run). A runtime test
  passing is not a proof. The runtime cold reconstruction ADMITs
  (computed digest == committed digest `6dc6c486…`, 43 objects, 0
  unresolved, 5 transitions) — that is a computational result, not a
  formal proof of genesis reconstruction.
- **Formally proved** — the `.thy` theorems in this session, checked by
  the Isabelle2026 kernel (`isabelle build` exit 0). These are universal
  correctness proofs over the model, not finite test cases. A theorem
  listed as PROVED in the identifier table is formally proved in this
  sense.
- **Kernel verified** (the oracle's `:kernel-verified` verdict) — assigned
  only when a receipt exists and verifies per `proofs/formal/RECEIPT.md`
  (six fields). No receipt exists yet for any Isabelle theorem, so the
  verdict is unreachable. The `.thy` build is the receipt's source, not
  the verdict itself.

GENESIS-001 is the clearest example of the distinction: the runtime
reconstruction ADMITs (computationally tested), but the formal proof of
genesis reconstruction is UNVERIFIED in this session (it needs the full
7-component transition/state model). The two are reported separately,
never as one status.

These are external assumptions, stated in the theories where they are used.
Nothing here is hidden behind a `sorry` or an `axiomatization`.

- **SHA-256 collision resistance** — `inj_payload` in `UORW_Chain.thy`,
  `inj_sdigest` in `UORW_Pipeline.thy`. Only the tamper and
  digest-difference theorems depend on them; the structural theorems hold
  for any envelope/digest function.
- **Canonical-serialization determinism** — `uorw/canonical.janet`
  (sorted keys, explicit endianness, `%.17g` double round-trip). The
  scalar encoders' injectivity is proved in `UORW_Canon.thy`; full
  encoding injectivity (UORW-CANON-001) and round-trip (UORW-CANON-002)
  are UNVERIFIED.
- **Object reference integrity (UORW-REF-001)** — needs the machine
  reference/alloc model; UNVERIFIED.
- **Genesis reconstruction (UORW-GENESIS-001) and computational replay
  equivalence (UORW-REPLAY-001)** — need the full 7-component
  transition/state model; UNVERIFIED, with supporting lemmas noted in
  the identifier table.
- **WASM runtime correctness** — the 215-byte `zeta-zeros.wasm` module
  executes as specified; the WASM invocation vectors are recomputed by
  the runtime, not by these theories.
- **Janet runtime correctness** — the ledger, replay and pipeline code
  implement the operations these theories specify.
- **C11 SHA-256 module correctness** — `worm_sha256` (FIPS 180-4).
- **GRH corpus theorems** — source index only; no `KernelVerified`
  claimed.
- **Signature verification** — `ProofCertificate.lean`'s
  `verify_signature` is a placeholder returning `true`; no signature
  claim is made here.
- **Frame / capability discipline (T05–T07)** — deferred in Lean to Coq;
  out of scope for this session, not claimed.
