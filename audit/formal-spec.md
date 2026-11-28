<!-- Copyright (C) 2026 AHMADALIPARR -->
<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# Shared formal specification — universal-object-reference-worm

## Purpose and authority

This is the SHARED specification the three proof kernels (Lean 4, Coq/Rocq,
Isabelle/HOL) must independently establish. Each kernel proves the SAME
mathematical properties, against the SAME definitions, under STABLE theorem
identifiers. The kernels agree on the meaning of every property below; they
do not agree by copying each other's conclusions.

- **Lean 4** — this track (coordinator: this chat).
- **Coq/Rocq** — this track (coordinator: this chat).
- **Isabelle/HOL (Isabelle2026)** — main chat. Ownership: main chat. The
  `.thy` layer extends the Lean modules; its session builds are a SEPARATE
  gate, not this track's. No Isabelle installation exists on this host
  (probed 2026-11-27: no binary, no `~/.isabelle`, no `/usr/local` or
  `/opt` install, no `.thy` files in the tree yet) — recorded as a fact
  for the main track.

## Binding rules (all three kernels)

1. **One proposition, one identifier.** Every property below has stable
   identifiers (e.g. `UORW-APPEND-001`). All three systems use the SAME
   identifier for the SAME proposition, with the SAME statement content
   modulo prover syntax. Agreement is checked by comparing proposition
   identity, never by importing a conclusion.
2. **No importing conclusions as axioms.** A kernel proves from its own
   definitions and its own kernel's standard axioms only. It may cite
   another kernel's result ONLY as an explicitly listed hypothesis in its
   dependency closure — and then the receipt for that identifier is
   CONDITIONAL, not standalone kernel-verified.
3. **No weakening to obtain a build.** The proposition in this spec IS the
   proposition. If a kernel can prove only a weaker version, it records
   the weaker version as a supporting lemma under a different name and
   marks the spec identifier UNVERIFIED. It never silently substitutes the
   weaker statement for the spec statement.
4. **Receipts carry the actual kernel result.** Each formal receipt must
   contain: theorem identifier, proposition identity, source digest,
   prover version, dependency closure, and the ACTUAL kernel result (see
   `proofs/formal/RECEIPT.md`). A missing prover or an unsuccessful build
   must NEVER produce a successful formal receipt — it is reported as
   UNVERIFIED.
5. **No `sorry`, no `Admitted`, no hidden machine-specific correctness
   axioms, no placeholder proof certificates.** Standard kernel axioms
   (Lean `propext`, `Classical.choice`, `Quot.sound`; Coq's standard
   axioms; Isabelle/HOL's standard axioms) are permitted ONLY if listed
   explicitly via `#print axioms` / `Print Assumptions` / `print_axioms`
   and recorded in the receipt's dependency closure.

## Shared computational model (prover-neutral)

All definitions below refer to the ACTUAL implementation. A property is
about these objects, not about an idealized model of them.

- **Record.** A UORW v1 record is
  `{:version 1 :sequence N :kind K :prev-hash Hprev :payload-hash P
  :entry-hash H}` where `N` is a natural number, `K` is an opcode
  `0x00–0x0A`, and the hashes are 64-character lowercase hex strings.
  Opcodes: `0x00` GENESIS, `0x01` ARTIFACT, `0x02` THEOREM, `0x03` LEMMA,
  `0x04` EMBEDDING, `0x05` SEARCH, `0x06` ORACLE, `0x07` GRAPH,
  `0x08` WASM, `0x09` CHECKPOINT, `0x0A` REJECTION.
- **Chain identifier.** `C = SHA-256("universal-object-reference-worm:uorw-v1")`
  = `ceb3619f7cf1e44a5426ab8dd6d550b38ed39099191217561794179508753d4c`
  (32 bytes).
- **Canonical payload bytes.** Keys sorted alphabetically; u32
  big-endian length-prefixed key/value frames; integers i64 big-endian;
  doubles IEEE-754 f64 big-endian; keywords as name strings; booleans
  1 byte; buffers raw; tables recursive; tuples/arrays as counted
  frames. Payload digest `P_i = SHA-256(canonical-bytes(payload))`.
  (Implementation: `uorw/canonical.janet`.)
- **Entry hash.** `H_i = SHA-256(D ∥ C ∥ I_i ∥ K_i ∥ H_{i-1} ∥ P_i)` over
  a 113-byte envelope: `D = "UORWv001"` (8 bytes), `C` the chain id
  (32 bytes), `I_i` the sequence as 8-byte big-endian, `K_i` the opcode
  (1 byte), `H_{i-1}` the previous entry digest (32 bytes), `P_i` the
  payload digest (32 bytes). Genesis has `H_{-1}` = 32 zero bytes.
  (Implementations: `uorw/uorw.janet`, `uorw/c11/chain.c`.)
- **Chain.** A finite sequence of records `R_0 … R_{n-1}` with
  `sequence(R_i) = i`. The chain head is `H_{n-1}`; the empty chain has
  head zero-hash. The production ledger is `uorw/ledger/chain.bin`
  (19 records, head `5acc416a20072dc0c47a41bf821497fdde655ccdd9b488c5ca7ec1680ed8133f`
  at the last verified run; measured 42 records, head
  `19479a3945de3068a5fdbaf0211327f3a3e000c4f39165b7c1a7dd851a445e3a`,
  at 2026-11-27 ~21:35 PST — the ledger grows as runs append; the
  19-record prefix was byte-identical). The historical provenance chain is
  `worm/uorw.jdn` (123 objects, different record format, preserved).
- **Object.** A computational object is identified by its content address
  `oid = "sha256:<hex>"` over its raw bytes, plus a repository-relative
  `:ref` path and a byte length. (Implementation: `worm/worm.janet`.)
- **Quarantine.** The paths under these prefixes are never sealed as
  objects: `orchestrator/shadow/worm/`, `backend/bob/`, `docs/`,
  `.github/`, `target/`, `build/`, `dist/`, `.git/`. The sealable
  extensions are `.cljs .coq .v .lean .lisp .forth .fth .pl .hs .rb`.
  (Implementation: `worm/worm.janet`.)
- **State.** A computational state is the tuple of: the Lisp machine
  environment, the graph state (adjacency, fitness tensors, spectral
  coordinates), the WASM linear memory, and the oracle verdict table.
  A **transition** is a function from a state and an input to a next
  state. A **state digest** is the SHA-256 of the canonical serialization
  of the state (the checkpoint record's `:state-digest`).
- **WASM memory layout.** One 64 KiB page; f64 little-endian throughout.
  Zeros at base 0, count 10, 80 bytes; scratch base 4096; result base
  8192. The ten stored f64 constants are the zeta zeros from
  `olsl/zeta-zeros.lisp` (`(defparameter *zeta-zeros* #(14.1347251417d0
  21.0220396388d0 25.0108575801d0 30.4248761259d0 32.9350615877d0
  37.5861781588d0 40.9187190121d0 43.3270732809d0 48.0051508812d0
  49.7738324777d0))`); the compiled module is
  `kernels/data/zeta-zeros.wasm` (215 bytes, sha256
  `79387f5eda6f501eaf3a720f5f2a479106881d8951f82836dd8b0d1edb2d93e2`).
  The stored constants are APPROXIMATIONS. A certified zeta-zero
  interval is a rational interval `[lo, hi]` with a proof obligation
  that the true zero lies in it; decimal-string matching does NOT
  establish a zeta zero.
- **Candidate set.** The fixed 16 candidates ZM-01..ZM-16 from
  `zeta-mirror.owl` (1,494 triples, all epoch 12). Each candidate has a
  fitness vector `(N, C, E, R, U, K, F)`, a spectral seed
  `(gamma, phase)`, and a reported verdict (ADMIT 10, REJECT 3,
  UNRESOLVED 3).
- **Score.** `score(c) = F_c − λ·(|dGamma| + |dPhase|)` with `λ = 0.5`.
  One epoch: perturb survivors by a deterministic offset, take one
  gradient-ascent step (`η = 0.1/(1+e)`, step `0.25/(1+e)`), then
  contract by dropping survivors below the median score. 12 epochs
  default. Deterministic: same input, same output.
  (Implementation: `kernels/runtime/graph.janet`.)
- **Oracle verdicts (7 states).** `:source-indexed` (indexed from source
  with its recorded proof term), `:symbolic-match` (a symbolic name/type
  match — never equivalence), `:numerically-verified` (the numerical
  content was actually computed), `:kernel-verified` (a proof kernel
  verified it on a receipt — defined but unreachable until a receipt
  exists), `:rejected` (refuted by a recorded counterexample),
  `:unresolved` (no matching recorded proof), `:backend-unavailable`
  (the operation requires an unavailable backend).
  (Implementation: `kernels/symbolic/oracle.janet`.)
- **Pipeline stages (8).** `CORPUS → INDEX → OWL → SYMBOLIC IR →
  COMPUTATION → ORACLE → UORW → REPLAY`. Each stage takes the previous
  stage's output record as an explicit argument and returns a typed
  record `{:stage :inputs :outputs :digest :invariants}`; each stage
  asserts the previous stage's digest before consuming it.
  (Implementation: `pipeline.janet`.)
- **CRT fact (ZM-02).** Moduli `[977, 983, 991, 997]`,
  `M = 977·983·991·997 = 948892238557`, `a = 123456789`,
  `b = 987654321`, `(a+b) mod M = 1111111110`, and the CRT reconstruction
  of the residues equals `1111111110`.

## The 11 properties

### 1. Canonical object identity

- **UORW-CANON-001 — Canonical encoding injectivity.** For any two
  payloads `p₁, p₂` of the same record kind, if
  `canonical-bytes(p₁) = canonical-bytes(p₂)` then `p₁ = p₂`. The
  encoding function (sorted keys, u32be frames, i64be, f64be) is
  injective on each payload schema in `uorw/canonical.janet`.
  *Established by:* a kernel-checked proof over the actual encoding
  function, for every record kind's schema.
- **UORW-CANON-002 — Serialization/deserialization round-trip.** For
  every valid record payload `p`, `deserialize(serialize(p)) = p`, and
  for every byte string `b` that parses, `serialize(deserialize(b)) = b`
  or deserialization rejects `b`. (Covers the proof-certificate codec:
  the 157-byte layout in
  `lean-formalization/skclisp/Skclisp/ProofCertificate.lean` must
  round-trip; the current `serialize` returns zeros and `deserialize`
  returns `none` always — those are defects, not the property.)
  *Established by:* kernel-checked round-trip proofs for the canonical
  codec and the certificate codec.
- **UORW-CANON-003 — Object resolution correctness.** For every sealed
  object, its `:oid` equals `SHA-256` of its actual bytes, its `:bytes`
  equals the actual byte length, and resolving `:ref` yields exactly
  those bytes. No sealed object resolves to different bytes than its
  digest names.
  *Established by:* a kernel-checked proof that the resolution function
  returns the bytes whose digest equals the recorded `:oid`, plus the
  runtime check (the UORW verify step re-hashes every tracked object).

### 2. Append-only chain preservation

- **UORW-APPEND-001 — Append-prefix preservation.** For any two verified
  chain states `C` and `C'` where `C'` extends `C`, the first `|C|`
  records of `C'` are byte-identical to `C`. No append modifies, removes,
  or reorders a prior record. (A second production run extends the chain
  without modifying the previous ledger prefix.)
  *Established by:* a kernel-checked proof over the append operation
  (`uorw/ledger.janet` `append-record` / `append-record-if-new`) that
  append only conses a record and never touches the prefix, plus the
  runtime demonstration (two production runs, prefix byte-identical).
- **UORW-APPEND-002 — Append admits only continuity-checked records.**
  A record is appended only if its `:sequence` is exactly `tip+1` and
  its `:prev-hash` equals the current tip's `:entry-hash`; otherwise the
  append fails loudly (nonzero exit). A rewrite, truncation, or overwrite
  attempt on `chain.bin` fails.
  *Established by:* a kernel-checked proof that the append function
  returns an error unless the continuity condition holds, plus the
  negative tests (wrong-prev append fails; truncation fails).

### 3. Predecessor digest continuity

- **UORW-PREV-001 — Predecessor digest continuity.** For every record
  `R_i` with `i > 0`, `:prev-hash(R_i) = :entry-hash(R_{i-1})`. For the
  genesis record `R_0`, `:prev-hash(R_0)` is 32 zero bytes. The entry
  hash of every record equals the 113-byte envelope hash of its own
  fields. Any break (missing record, reordered record, altered digest)
  is detectable by recomputation.
  *Established by:* a kernel-checked proof over the envelope hash
  function and the chain predicate, plus the runtime verify step
  (`verify-chain` recomputes every entry hash in order).

### 4. Quarantine exclusion

- **UORW-QUAR-001 — Quarantine exclusion.** No sealed object has a
  `:ref` with a quarantined prefix
  (`orchestrator/shadow/worm/`, `backend/bob/`, `docs/`, `.github/`,
  `target/`, `build/`, `dist/`, `.git/`), and no sealed object has an
  extension outside the sealable set
  (`.cljs .coq .v .lean .lisp .forth .fth .pl .hs .rb`). In particular
  the 42 worm-injected files under `backend/bob/worm/meta-repos/` and
  `orchestrator/shadow/worm/meta-repos/` are never sealed.
  *Established by:* a kernel-checked proof that the collect-and-seal
  function only emits records for paths passing the
  `quarantined?`/`object-kind` predicates, plus the measured seal
  (123 objects, zero leaks).

### 5. Object reference integrity

- **UORW-REF-001 — Object reference integrity (no dangling refs).** Every
  reference in a state (every `:ref` in a record, every object id in a
  value stack or frame stack, every dependency edge in the DAG) resolves
  to an object that exists with the digest the reference names. A step
  never introduces a reference to a nonexistent object, and a state
  reachable from genesis has no dangling references.
  *Established by:* a kernel-checked proof of preservation over the
  concrete step function (the machine-specific axiom in
  `coq/Proofs/Theorems.v` asserting this is a defect, not a proof).

### 6. Stage-to-stage artifact lineage

- **UORW-LINEAGE-001 — Stage-to-stage artifact lineage.** For each
  consecutive pair of pipeline stages `(S_i, S_{i+1})`, the inputs of
  `S_{i+1}` are exactly the outputs of `S_i` (by digest, not by
  re-reading source files), and `S_{i+1}` asserts the digest of `S_i`'s
  output record before consuming it. If any stage's input digest differs
  from the previous stage's output digest, the pipeline fails. No stage
  may independently re-read a file an earlier stage already loaded.
  *Established by:* a kernel-checked proof over the stage-composition
  function (typed stage records with `:digest`) that digest mismatch
  implies failure, plus the runtime pipeline run (per-stage digests
  printed and chained).

### 7. State transition determinism

- **UORW-DET-001 — State transition determinism.** For the concrete
  step function (not a parameterized relation), the same state and the
  same input yield the same next state: `step(s, i) = step(s, i)`.
  Equivalently, the step relation derived from the step function is
  functional. (The `T01` axiom in `coq/Proofs/Theorems.v` asserting this
  for an abstract `Parameter step` is a defect, not a proof: determinism
  must be derived from the concrete instruction semantics in
  `coq/Machine/Instruction.v` / `StepFunction.v`.)
  *Established by:* a kernel-checked proof by computation/inversion on
  the concrete step function.

### 8. Genesis reconstruction

- **UORW-GENESIS-001 — Genesis reconstruction correctness.** Starting
  from an EMPTY workspace containing only the genesis objects and the
  recorded transition records (no final state copied in), replaying the
  transitions in order reproduces the committed final state, and the
  recomputed final state digest equals the committed state digest
  (the checkpoint record's `:state-digest`). If any transition input,
  operand, or referenced object differs, reconstruction yields a
  different digest and the verdict is REJECT.
  *Established by:* a kernel-checked proof that the reconstruction
  function is the inverse of the transition sequence (fold over the
  recorded transitions from genesis), plus the runtime cold
  reconstruction in an empty workspace (ADMIT iff digests match).

### 9. Computational replay equivalence

- **UORW-REPLAY-001 — Computational replay equivalence.** Replaying the
  recorded transitions from the genesis state yields a state equal (by
  the defined state equality) to the committed state: the Lisp machine
  re-evaluates to the same outputs, the WASM memory is restored to the
  same ten zeros, the tensors recompute to the same values, and the
  oracle re-derives the same verdicts. Replay equivalence is about the
  COMPUTED state, not the digests.
  *Established by:* a kernel-checked proof that replay (the fold of the
  transition function) equals the original computation, plus the runtime
  replay (recomputed values compared field-by-field to the ledger).
- **UORW-REPLAY-002 — Hash-chain replay is not computational replay.**
  Recomputing stored record hashes and comparing them establishes record
  integrity only. It does not reconstruct the Lisp machine, restore WASM
  memory, reproduce tensor transformations, or rerun the oracle. Any
  report that labels a hash-only replay as full re-execution is false.
  *Established by:* the separation is definitional (two distinct check
  functions with distinct labels: "hash-chain replay" vs "computational
  replay"); the runtime must run and report both separately.

### 10. Spectral search invariants

- **UORW-SPECTRAL-001 — Fixed candidate set (no discovery).** The search
  operates on the fixed 16-candidate set from the OWL. It generates no
  new candidates and discovers none; it only re-ranks. Every survivor at
  every epoch is a member of the original 16.
  *Established by:* a kernel-checked proof that the survivor set after
  any epoch is a subset of the initial candidate set.
- **UORW-SPECTRAL-002 — Survivor subset and monotone contraction.** The
  survivor set after epoch `e+1` is a subset of the survivor set after
  epoch `e` (monotone decreasing), and contraction drops exactly the
  candidates below the median score of the current epoch.
  *Established by:* a kernel-checked proof over the contraction rule.
- **UORW-SPECTRAL-003 — Score definition and gradient-step correctness.**
  The score is `F_c − 0.5·(|dGamma| + |dPhase|)`; one gradient-ascent
  step moves each coordinate toward its seed by `η·λ·sign(d)` with
  `η = 0.1/(1+e)` and does not increase `|dGamma| + |dPhase|` beyond the
  perturbation bound. The perturbation offsets are deterministic
  functions of the epoch and seed.
  *Established by:* a kernel-checked proof of the score definition and
  the step's distance property. (Convergence of the search to a global
  optimum is NOT claimed: only the properties justified by the actual
  objective and algorithm are proved.)
- **UORW-SPECTRAL-004 — Search termination.** The search terminates after
  the bounded epoch count (12 by default): the epoch loop is a bounded
  iteration, not an unbounded fixpoint, and every run returns a result
  (possibly an empty survivor set) within the bound.
  *Established by:* a kernel-checked termination proof (bounded
  recursion / well-founded descent on the remaining epoch count).

### 11. Oracle admission soundness

- **UORW-ORACLE-001 — Oracle admission soundness (no verdict without
  evidence).** A verdict is assigned only with the evidence its
  definition requires: `:numerically-verified` requires the numerical
  content to have been actually computed (for ZM-02: the CRT
  reconstruction of `(123456789+987654321) mod 948892238557` computed
  from the moduli, equal to `1111111110`); `:symbolic-match` requires a
  name/type match and asserts no equivalence; `:rejected` requires a
  recorded counterexample; `:unresolved` is the verdict when no proof is
  available (in particular ZM-14 stays `:unresolved` — no Hilbert–Pólya
  operator is manufactured, and the imported RH theorem does not prove
  its existence). No runtime may assign a verdict its evidence does not
  support.
  *Established by:* a kernel-checked proof that each verdict constructor
  is reachable only with its evidence present, plus the runtime oracle
  (each verdict path checked against its evidence).
- **UORW-ORACLE-002 — Kernel-verified requires a proof-kernel receipt.**
  `:kernel-verified` is assigned only when a receipt exists and verifies
  per `proofs/formal/RECEIPT.md`: proposition identity matches the
  THEOREM record, source digest matches the ARTIFACT record, toolchain
  is pinned, kernel exit code is 0, and the axiom list contains no
  machine-specific correctness axiom. Until such a receipt exists, the
  verdict is unreachable by design.
  *Established by:* a kernel-checked proof of the receipt-binding check
  (the check function returns true only when all six receipt fields
  verify), plus the runtime state (no receipt exists yet, so the verdict
  is unreachable).

## Stable identifier table

| ID | Property | Governs (implementation) |
|---|---|---|
| UORW-CANON-001 | Canonical encoding injectivity | `uorw/canonical.janet` `canonical-bytes` |
| UORW-CANON-002 | Serialization round-trip | `uorw/canonical.janet`, certificate codec |
| UORW-CANON-003 | Object resolution correctness | `worm/worm.janet` verify, `uorw/ledger.janet` |
| UORW-APPEND-001 | Append-prefix preservation | `uorw/ledger.janet` `append-record` |
| UORW-APPEND-002 | Append admits only continuity-checked records | `uorw/ledger.janet` `append-record` |
| UORW-PREV-001 | Predecessor digest continuity | `uorw/uorw.janet` `entry-hash`, `uorw/ledger.janet` `verify-chain` |
| UORW-QUAR-001 | Quarantine exclusion | `worm/worm.janet` `quarantined?` |
| UORW-REF-001 | Object reference integrity | machine step function |
| UORW-LINEAGE-001 | Stage-to-stage artifact lineage | `pipeline.janet` stage records |
| UORW-DET-001 | State transition determinism | machine step function |
| UORW-GENESIS-001 | Genesis reconstruction correctness | `uorw/replay.janet` reconstruction mode |
| UORW-REPLAY-001 | Computational replay equivalence | `uorw/replay.janet` computational replay |
| UORW-REPLAY-002 | Hash-chain replay ≠ computational replay | `uorw/replay.janet` (two labeled checks) |
| UORW-SPECTRAL-001 | Fixed candidate set, no discovery | `kernels/runtime/graph.janet` `search` |
| UORW-SPECTRAL-002 | Survivor subset, monotone contraction | `kernels/runtime/graph.janet` `search` |
| UORW-SPECTRAL-003 | Score definition, gradient-step correctness | `kernels/runtime/graph.janet` `search` |
| UORW-SPECTRAL-004 | Search termination | `kernels/runtime/graph.janet` `search` |
| UORW-ORACLE-001 | Oracle admission soundness | `kernels/symbolic/oracle.janet` |
| UORW-ORACLE-002 | Kernel-verified requires a receipt | `proofs/formal/RECEIPT.md`, `kernels/symbolic/oracle.janet` |

## Receipt requirements (all three kernels)

Every formal receipt must contain: theorem identifier (one of the IDs
above), proposition identity (the exact statement text), source digest
(SHA-256 of the proof source file), prover version (e.g. Lean 4.34.1,
Coq/Rocq version, Isabelle2026 version), dependency closure (axioms from
`#print axioms` / `Print Assumptions` / `print_axioms`, plus any explicitly
listed cross-kernel hypotheses), and the ACTUAL kernel result (exit code
and output). A missing prover or an unsuccessful build must NEVER produce
a successful formal receipt — it is reported as UNVERIFIED with the
measured evidence (missing binary, missing library, RAM, exit code).

## What this spec does not do

- It does not weaken any proposition to obtain a build. If a kernel
  cannot prove an ID as stated, the ID is UNVERIFIED in that kernel.
- It does not import conclusions across kernels. Cross-kernel agreement
  is established by independent proofs of the same proposition identity.
- It does not claim the GRH corpus (Lean 4.35.0, Mathlib) is verified on
  this host. That corpus is indexed at source level only; its kernel
  verification is a separate obligation on a provisioned environment.
- It does not assign `:kernel-verified` to anything. Only a receipt
  (per `proofs/formal/RECEIPT.md`) does that, and none exists yet.
