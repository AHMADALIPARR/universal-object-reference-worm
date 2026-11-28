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
| UORW-GENESIS-001 | Genesis reconstruction correctness | UNVERIFIED. Needs the full 7-component transition/state model; the supporting lemmas are `replay_chained_success` (Machine) and `admit_iff` (Pipeline). |
| UORW-REPLAY-001 | Computational replay equivalence | UNVERIFIED. Same reason as GENESIS-001; the supporting lemmas are `replay_preserves_rest` and `state_digest_differs`. |
| UORW-REPLAY-002 | Hash-chain replay ≠ computational replay | PROVED (`hash_replay_not_computational` in `UORW_Pipeline.thy`: a concrete separation). |
| UORW-SPECTRAL-001 | Fixed candidate set (no discovery) | PROVED (`search_fixed_set` in `UORW_Search.thy`). |
| UORW-SPECTRAL-002 | Survivor subset, monotone contraction | PROVED (`search_monotone_epoch` in `UORW_Search.thy`). The median's order statistics are not proved; the contraction rule that uses the median is. |
| UORW-SPECTRAL-003 | Score definition, gradient-step correctness | PROVED (`score_eq`, `gstep_bound`, `eta_bound` in `UORW_Search.thy`). Convergence to a global optimum is NOT claimed. |
| UORW-SPECTRAL-004 | Search termination | PROVED (`search_n` is a primitive recursion on the epoch count; `search12_fixed_set` / `search12_subset` for the 12-epoch run). |
| UORW-ORACLE-001 | Oracle admission soundness (no verdict without evidence) | PROVED (`zm02_numerical` in `UORW_Oracle.thy`: the numerical content actually computed by the kernel). |
| UORW-ORACLE-002 | Kernel-verified requires a receipt | PROVED (`symbolic_oracle_never_kernel`, `kernel_oracle_verified` in `UORW_Oracle.thy`: `KernelVerified` exactly when the kernel-checked predicate holds). |

Per the spec's no-weakening rule, an identifier is UNVERIFIED when the
Isabelle layer proves only a weaker version; the weaker version is
recorded under its own name (e.g. `enc_inj_flat`) and never substituted
for the identifier. No kernel imports another kernel's conclusions as
unchecked axioms.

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
| `uorw/replay.janet` | Hash-chain replay (integrity only); computational replay G03 (empty workspace → resolve → Lisp → tensors → transitions → oracle → digest → ADMIT/REJECT); 7-component state; G04 digest comparison; G05 append-only | `UORW_Pipeline.thy` | `cstate` (7 components); `inj_sdigest`, `state_digest_differs`; `rstep`, `recon_steps` (the six step names), `all_steps_ok`, `failing_step`, `replay_verdict_of`; `admit_iff` (ADMIT ⟺ all steps ok ∧ digests equal — G04); `run_extends_valid_prefix` (G05, UORW-APPEND-001); `stage_rec` / `lineage_ok` / `stage_steps` with `lineage_failure_blocks_admit` (UORW-LINEAGE-001); `hash_replay_ok` with `hash_replay_not_computational` (UORW-REPLAY-002: hash-chain replay is not computational replay). Genesis reconstruction (UORW-GENESIS-001) and replay equivalence (UORW-REPLAY-001) are UNVERIFIED — they need the full transition/state model. |
| `worm/worm.janet` | Old object chain (block-hash = SHA-256 over u64le(seq) \|\| prev \|\| oid \|\| u32le(len(ref)) \|\| ref \|\| kind \|\| u64le(bytes)); `quarantined-prefixes` (measured correction: 42 worm-injected files excluded); `collect-refs`; 123 sealed objects | `UORW_Quarantine.thy` | `quarantined_prefixes` (verbatim from the code), `has_prefix`, `quarantined`, `allowed_exts` / `has_allowed_ext` (the sealable extensions from `object-kind`), `sealed` (both filters, exactly as `collect-refs`); `sealed_no_quarantine`, `sealed_allowed_ext`, `quarantine_mono`, `quarantined_extend`, and the measured facts as computed lemmas (worm-injected paths quarantined and not sealed; the genesis object sealed; the provenance document not quarantined but also not a sealed object, because it is documentation). The old block-hash formula is documented in the theory text; the v1 envelope is the one formalized in `UORW_Chain.thy`. |
| `kernels/symbolic/oracle.janet` | Seven verdict states; `:kernel-verified` defined but unreachable ("Nothing here is `:kernel-verified`"); 5 theorems → `:source-indexed`, ZM-02 → `:numerically-verified`, ZM-14 → `:unresolved` | `UORW_Oracle.thy` | `verdict` datatype (7 states); `symbolic_oracle` with `symbolic_oracle_never_kernel` PROVED (the formal statement of "nothing here is `:kernel-verified`"); `kernel_oracle` with `kernel_oracle_verified` PROVED (`KernelVerified ⟷ kc`); `zm02_numerical` PROVED by kernel evaluation. This is the replacement of the symbolic index: a `KernelVerified` verdict is now backed by the kernel. |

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
