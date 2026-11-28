# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# RECEIPTS.md -- formal receipts for the Coq/Rocq track (proofs/formal/coq/)
#
# STATUS: EVERY RECEIPT BELOW IS UNVERIFIED. CORRECTION 2026-11-27 ~23:00
# PST (2026-11-28 07:00 UTC): Coq 8.18.0 IS installed on this host
# (/usr/bin/coqc); the 2026-11-27 "no coqc exists" claim was stale. A
# kernel run HAS now taken place (on copies in /tmp/coq-kernel-check/):
# TheoremsFixed.v exit 1, SpectralOracle.v exit 1, ZMCandidates.v exit 137
# (OOM-killed twice), UORWMachine.v exit 1 -- so the records below stay
# UNVERIFIED, now because the kernel ran and the files failed, not because
# no prover exists. Prover version: Coq 8.18.0. A failed prover run must
# NEVER produce a successful receipt. These records are UNVERIFIED records
# only, per the coordination constraint (rule 3). Seven verified .jdn
# receipts DO now exist from this track, but for the NEW file
# proofs/formal/coq/KernelCheckNew.v (7 Z-arithmetic theorems, coqc exit 0,
# all closed under the global context) -- not for any theorem below.
#
# Each record has: theorem identifier, proposition identity (exact
# statement text), source digest (SHA-256 of the proof source file,
# computed 2026-11-27 after the files were final), prover version,
# dependency closure (expected `Print Assumptions` output -- NOT yet
# run, stated as expected, never fabricated), and the ACTUAL kernel
# result (no run: coqc not found).
#
# Source digests (sha256sum, 2026-11-27):
# - TheoremsFixed.v (1032 lines):
#   550c838bcad7e72ad445533fb3de1fc7f8215a4e0c9c9e2a7bd34dcb7edb58e5
# - SpectralOracle.v (378 lines):
#   dfbd3ec65af3d9f5a6330814707e0c724a42e3e30ef4edf76c4008c7fbbe2ba0
# - ZMCandidates.v (464 lines):
#   3a7e7a045247b29464b24cf7ee894a0379a529cc654e9e8e5bd57f38bf328e68
# - UORWMachine.v (914 lines):
#   7130d8ea126a0a767c1af1cbbcde65ad14a3ba9d420881c0b146bec1927b40aa
#
# Prover version: NOT INSTALLED (measured evidence above).
# Dependency closure: NOT RUN. Expected closures are listed in
# KERNEL_CHECKS.md; they are expectations, not results.
# Actual kernel result: NO RUN -- coqc not found on this host.
#
# Isabelle2026 is NOT this track's (main chat's Muse builds it).
# No Isabelle results are claimed here.

## Spec-ID receipts (audit/formal-spec.md)

### UORW-CANON-001 -- canonical encoding injectivity
- Theorem identifier: UORW_CANON_001 (spec string definition in
  UORWMachine.v; supporting lemmas: encode_table_injective,
  decode_entry_encode_entry, decode_table_encode_table_aux)
- Proposition identity (exact statement text):
  "Canonical encoding injectivity: for any two payloads p1, p2 of the
  same record kind, canonical-bytes(p1) = canonical-bytes(p2) -> p1 = p2
  (uorw/canonical.janet, every record kind's schema). UNVERIFIED-AS-STATED
  in Coq: supporting lemmas below are conditional on u32_rt and cover the
  modelled codec only (f64 bit-pattern semantics and keyword normalization
  are not modelled)."
- Source digest: 7130d8ea126a0a767c1af1cbbcde65ad14a3ba9d420881c0b146bec1927b40aa
  (UORWMachine.v)
- Prover version: NOT INSTALLED
- Dependency closure: NOT RUN. Expected: supporting lemmas list the
  Section Hypothesis u32_rt (general u32 frame round-trip) as premise.
- Actual kernel result: NO RUN (coqc not found). Status: UNVERIFIED.

### UORW-CANON-002 -- serialization/deserialization round-trip
- Theorem identifier: UORW_CANON_002 (spec string definition in
  UORWMachine.v; supporting lemma: encode_table_roundtrip)
- Proposition identity (exact statement text):
  "Serialization/deserialization round-trip: deserialize(serialize(p)) = p
  for every valid record payload p; serialize(deserialize(b)) = b or
  deserialization rejects b (canonical codec + 157-byte proof-certificate
  codec). UNVERIFIED-AS-STATED in Coq: supporting lemmas below cover the
  canonical codec only, conditional on u32_rt; the certificate codec is
  not modelled here."
- Source digest: 7130d8ea126a0a767c1af1cbbcde65ad14a3ba9d420881c0b146bec1927b40aa
  (UORWMachine.v)
- Prover version: NOT INSTALLED
- Dependency closure: NOT RUN. Expected: encode_table_roundtrip lists
  the Section Hypothesis u32_rt as premise.
- Actual kernel result: NO RUN (coqc not found). Status: UNVERIFIED.

### UORW-CANON-003 -- object resolution correctness
- Theorem identifier: UORW_CANON_003 (spec string definition in
  UORWMachine.v; supporting lemmas: resolve_in, resolve_unique)
- Proposition identity (exact statement text):
  "Object resolution correctness: every sealed object's :oid equals
  SHA-256 of its actual bytes, :bytes equals the actual byte length, and
  resolving :ref yields exactly those bytes. UNVERIFIED-AS-STATED in Coq:
  SHA-256 is not implemented here; supporting lemmas below prove resolution
  correctness over the modelled store with the toy hash standing in for
  SHA-256 structurally."
- Source digest: 7130d8ea126a0a767c1af1cbbcde65ad14a3ba9d420881c0b146bec1927b40aa
  (UORWMachine.v)
- Prover version: NOT INSTALLED
- Dependency closure: NOT RUN. Expected: resolve_in, resolve_unique
  closed under the global context.
- Actual kernel result: NO RUN (coqc not found). Status: UNVERIFIED.

### UORW-APPEND-001 -- append-prefix preservation
- Theorem identifier: UORW_APPEND_001 (UORWMachine.v)
- Proposition identity (exact statement text):
  `forall c r, firstn (length c) (append_record c r) = c.`
- Source digest: 7130d8ea126a0a767c1af1cbbcde65ad14a3ba9d420881c0b146bec1927b40aa
  (UORWMachine.v)
- Prover version: NOT INSTALLED
- Dependency closure: NOT RUN. Expected: closed under the global context.
- Actual kernel result: NO RUN (coqc not found). Status: UNVERIFIED.

### UORW-APPEND-002 -- continuity-checked append
- Theorem identifier: UORW_APPEND_002 (UORWMachine.v)
- Proposition identity (exact statement text):
  `forall c r c', append_checked c r = Some c' -> rec_seq r = length c /\ rec_prev r = chain_head c.`
- Source digest: 7130d8ea126a0a767c1af1cbbcde65ad14a3ba9d420881c0b146bec1927b40aa
  (UORWMachine.v)
- Prover version: NOT INSTALLED
- Dependency closure: NOT RUN. Expected: closed under the global context.
- Actual kernel result: NO RUN (coqc not found). Status: UNVERIFIED.

### UORW-PREV-001 -- predecessor digest continuity
- Theorem identifier: UORW_PREV_001 (UORWMachine.v)
- Proposition identity (exact statement text):
  `forall c, chain_ok c = true -> prev_ok zero_digest c /\ entry_ok c.`
- Source digest: 7130d8ea126a0a767c1af1cbbcde65ad14a3ba9d420881c0b146bec1927b40aa
  (UORWMachine.v)
- Prover version: NOT INSTALLED
- Dependency closure: NOT RUN. Expected: closed under the global context.
- Actual kernel result: NO RUN (coqc not found). Status: UNVERIFIED.

### UORW-QUAR-001 -- quarantine exclusion
- Theorem identifier: UORW_QUAR_001 (UORWMachine.v)
- Proposition identity (exact statement text):
  `forall paths p, In p (collect_sealable paths) -> ~ quarantined p /\ sealable p.`
- Source digest: 7130d8ea126a0a767c1af1cbbcde65ad14a3ba9d420881c0b146bec1927b40aa
  (UORWMachine.v)
- Prover version: NOT INSTALLED
- Dependency closure: NOT RUN. Expected: closed under the global context.
- Actual kernel result: NO RUN (coqc not found). Status: UNVERIFIED.

### UORW-REF-001 -- no dangling references
- Theorem identifier: UORW_REF_001 (TheoremsFixed.v)
- Proposition identity (exact statement text):
  `forall s next, wf_state s -> step_rel s (Stepped next) -> no_dangling_refs next.`
- Source digest: 550c838bcad7e72ad445533fb3de1fc7f8215a4e0c9c9e2a7bd34dcb7edb58e5
  (TheoremsFixed.v)
- Prover version: NOT INSTALLED
- Dependency closure: NOT RUN. Expected: closed under the global context.
- Actual kernel result: NO RUN (coqc not found). Status: UNVERIFIED.

### UORW-LINEAGE-001 -- stage-to-stage artifact lineage
- Theorem identifier: UORW_LINEAGE_001 (UORWMachine.v)
- Proposition identity (exact statement text):
  `forall s1 s2, compose_stages s1 s2 = None -> stage_outputs s1 <> stage_inputs s2.`
- Source digest: 7130d8ea126a0a767c1af1cbbcde65ad14a3ba9d420881c0b146bec1927b40aa
  (UORWMachine.v)
- Prover version: NOT INSTALLED
- Dependency closure: NOT RUN. Expected: closed under the global context.
- Actual kernel result: NO RUN (coqc not found). Status: UNVERIFIED.

### UORW-DET-001 -- transition determinism
- Theorem identifier: UORW_DET_001 (TheoremsFixed.v)
- Proposition identity (exact statement text):
  `forall s r1 r2, step_rel s r1 -> step_rel s r2 -> r1 = r2.`
- Source digest: 550c838bcad7e72ad445533fb3de1fc7f8215a4e0c9c9e2a7bd34dcb7edb58e5
  (TheoremsFixed.v)
- Prover version: NOT INSTALLED
- Dependency closure: NOT RUN. Expected: closed under the global context.
- Actual kernel result: NO RUN (coqc not found). Status: UNVERIFIED.

### UORW-GENESIS-001 -- genesis reconstruction correctness
- Theorem identifier: UORW_GENESIS_001 (spec string definition in
  UORWMachine.v; supporting lemmas: replay_app, replay_ext)
- Proposition identity (exact statement text):
  "Genesis reconstruction correctness: from an EMPTY workspace with only
  the genesis objects and recorded transition records, replaying the
  transitions in order reproduces the committed final state, and the
  recomputed final state digest equals the committed state digest.
  UNVERIFIED-AS-STATED in Coq: supporting lemmas below are about the
  abstract transition fold only, not the actual Lisp/WASM/tensor/oracle
  state."
- Source digest: 7130d8ea126a0a767c1af1cbbcde65ad14a3ba9d420881c0b146bec1927b40aa
  (UORWMachine.v)
- Prover version: NOT INSTALLED
- Dependency closure: NOT RUN. Expected: replay_app, replay_ext closed
  under the global context.
- Actual kernel result: NO RUN (coqc not found). Status: UNVERIFIED.

### UORW-REPLAY-001 -- computational replay equivalence
- Theorem identifier: UORW_REPLAY_001 (spec string definition in
  UORWMachine.v; supporting lemmas: replay_app, replay_ext)
- Proposition identity (exact statement text):
  "Computational replay equivalence: replaying the recorded transitions
  from the genesis state yields a state equal (by the defined state
  equality) to the committed state. UNVERIFIED-AS-STATED in Coq:
  supporting lemmas below are about the abstract transition fold only."
- Source digest: 7130d8ea126a0a767c1af1cbbcde65ad14a3ba9d420881c0b146bec1927b40aa
  (UORWMachine.v)
- Prover version: NOT INSTALLED
- Dependency closure: NOT RUN. Expected: replay_app, replay_ext closed
  under the global context.
- Actual kernel result: NO RUN (coqc not found). Status: UNVERIFIED.

### UORW-REPLAY-002 -- hash-chain replay is not computational replay
- Theorem identifier: UORW_REPLAY_002 (UORWMachine.v)
- Proposition identity (exact statement text):
  `exists c committed, hash_replay_ok c = true /\ computational_replay_ok c committed = false.`
- Source digest: 7130d8ea126a0a767c1af1cbbcde65ad14a3ba9d420881c0b146bec1927b40aa
  (UORWMachine.v)
- Prover version: NOT INSTALLED
- Dependency closure: NOT RUN. Expected: closed under the global context.
- Actual kernel result: NO RUN (coqc not found). Status: UNVERIFIED.

### UORW-SPECTRAL-001 -- survivor set fixed under search
- Theorem identifier: UORW_SPECTRAL_001 (SpectralOracle.v)
- Proposition identity (exact statement text):
  `forall epochs med score, incl (search_run epochs med score initial_candidates) initial_candidates.`
- Source digest: dfbd3ec65af3d9f5a6330814707e0c724a42e3e30ef4edf76c4008c7fbbe2ba0
  (SpectralOracle.v)
- Prover version: NOT INSTALLED
- Dependency closure: NOT RUN. Expected: closed under the global context.
- Actual kernel result: NO RUN (coqc not found). Status: UNVERIFIED.

### UORW-SPECTRAL-002 -- monotone contraction of the candidate set
- Theorem identifier: UORW_SPECTRAL_002 (SpectralOracle.v)
- Proposition identity (exact statement text):
  `forall alive score median, epoch_median_attained alive score median -> (forall i, In i (contract alive score median) <-> In i alive /\ median <= score i) /\ incl (contract alive score median) alive /\ (alive <> [] -> contract alive score median <> []).`
- Source digest: dfbd3ec65af3d9f5a6330814707e0c724a42e3e30ef4edf76c4008c7fbbe2ba0
  (SpectralOracle.v)
- Prover version: NOT INSTALLED
- Dependency closure: NOT RUN. Expected: closed under the global context.
- Actual kernel result: NO RUN (coqc not found). Status: UNVERIFIED.

### UORW-SPECTRAL-003 -- objective improvement under gradient step
- Theorem identifier: UORW_SPECTRAL_003 (SpectralOracle.v)
- Proposition identity (exact statement text):
  `forall F xG x0G xP x0P kG kP, 0 <= kG -> 0 <= kP -> score2 F (xG - x0G) (xP - x0P) <= score2 F (grad_step xG x0G kG - x0G) (grad_step xP x0P kP - x0P).`
- Source digest: dfbd3ec65af3d9f5a6330814707e0c724a42e3e30ef4edf76c4008c7fbbe2ba0
  (SpectralOracle.v)
- Prover version: NOT INSTALLED
- Dependency closure: NOT RUN. Expected: closed under the global context.
- Actual kernel result: NO RUN (coqc not found). Status: UNVERIFIED.

### UORW-SPECTRAL-004 -- search termination (bounded iteration)
- Theorem identifier: UORW_SPECTRAL_004 (SpectralOracle.v)
- Proposition identity (exact statement text):
  `forall epochs med score alive, exists survivors, search_run epochs med score alive = survivors.`
- Source digest: dfbd3ec65af3d9f5a6330814707e0c724a42e3e30ef4edf76c4008c7fbbe2ba0
  (SpectralOracle.v)
- Prover version: NOT INSTALLED
- Dependency closure: NOT RUN. Expected: closed under the global context.
- Actual kernel result: NO RUN (coqc not found). Status: UNVERIFIED.

### UORW-ORACLE-001 -- admission soundness
- Theorem identifier: UORW_ORACLE_001 (ZMCandidates.v)
- Proposition identity (exact statement text):
  `forall c, verdict_admission_sound_b c = true.`
- Source digest: 3a7e7a045247b29464b24cf7ee894a0379a529cc654e9e8e5bd57f38bf328e68
  (ZMCandidates.v)
- Prover version: NOT INSTALLED
- Dependency closure: NOT RUN. Expected: closed under the global context.
- Actual kernel result: NO RUN (coqc not found). Status: UNVERIFIED.

### UORW-ORACLE-002 -- kernel-verified verdict requires a receipt
- Theorem identifier: UORW_ORACLE_002 (UORWMachine.v)
- Proposition identity (exact statement text):
  `forall rp ch, kernel_verified_assignable rp ch = true -> rp = true /\ rc_exit0 ch = true /\ rc_axioms ch = true.`
- Source digest: 7130d8ea126a0a767c1af1cbbcde65ad14a3ba9d420881c0b146bec1927b40aa
  (UORWMachine.v)
- Prover version: NOT INSTALLED
- Dependency closure: NOT RUN. Expected: closed under the global context.
- Actual kernel result: NO RUN (coqc not found). Status: UNVERIFIED.

## Supporting-theorem receipts (same UNVERIFIED status)

All other 141 Theorem/Lemma statements across the four files share the
same status: source digests above, prover version NOT INSTALLED,
dependency closure NOT RUN (expected closures in KERNEL_CHECKS.md),
actual kernel result NO RUN (coqc not found). Notable conditional
results (expected closures list a premise, NOT a closed context):
- TheoremsFixed.v `digest_binds_relevant`: expected premise
  `digest_inj_on_relevant` (Section Hypothesis, finite relevant set).
- SpectralOracle.v `stored_gamma_1_error`: expected premise, the
  interval Hypothesis on `true_zero_1`.
- UORWMachine.v `decode_entry_encode_entry`,
  `decode_table_encode_table_aux`, `encode_table_roundtrip`,
  `encode_table_injective`: expected premise `u32_rt`.
All other theorems are expected closed under the global context.
