# Copyright (C) 2026 AHMADALIPARR
# SPDX-License-Identifier: AGPL-3.0-only

# KERNEL_CHECKS.md -- how to kernel-check the Coq formalizations in
# proofs/formal/coq/, and what is still open.
#
# STATUS: KERNEL RUN 2026-11-27 ~23:00 PST (2026-11-28 07:00 UTC).
# CORRECTION: Coq 8.18.0 IS installed on this host (/usr/bin/coqc,
# "The Coq Proof Assistant, version 8.18.0", compiled with OCaml 4.14.1).
# The 2026-11-27 "no coqc exists" claim was stale. All four commands below
# were run on copies in /tmp/coq-kernel-check/ (no .vo artifacts in the
# repo): TheoremsFixed.v exit 1 (line 195: `st_code s` has type
# `list Instr`, expected `string`); SpectralOracle.v exit 1 (line 79:
# seed table has type `list (nat * nat)`, expected `list (Z * Z)`);
# ZMCandidates.v exit 137, OOM-killed twice (unary-nat computation of
# 948892238557; peak RSS 2.89 GB); UORWMachine.v exit 1 (line 119:
# `u32be n` has type `list nat`, expected `string`). ZERO of the 141
# theorems below are kernel-verified from these four files; they stay
# PROVED-as-script (or FAILED, for the OOM case). Seven NEW Z-arithmetic
# theorems in KernelCheckNew.v DID kernel-verify (coqc exit 0, all
# `Closed under the global context`); receipts are in
# proofs/formal/receipts/*.jdn. A failed prover run must NEVER produce a
# successful receipt -- see RECEIPTS.md.
#
# Isabelle2026 is NOT this track's: the main chat's Muse builds the
# .thy layer as a third kernel. No Isabelle installation exists on this
# host either (no binary, no ~/.isabelle, no /opt or /usr/local Isabelle
# dirs, no .thy files in the tree). No Isabelle results are claimed here.

## Files under check (all stdlib-only, no Admitted, no Axiom)

| File | Lines | SHA-256 | Theorems+Lemmas |
|------|-------|---------|-----------------|
| TheoremsFixed.v | 1032 | 550c838bcad7e72ad445533fb3de1fc7f8215a4e0c9c9e2a7bd34dcb7edb58e5 | 50 |
| SpectralOracle.v | 378 | dfbd3ec65af3d9f5a6330814707e0c724a42e3e30ef4edf76c4008c7fbbe2ba0 | 17 |
| ZMCandidates.v | 464 | 3a7e7a045247b29464b24cf7ee894a0379a529cc654e9e8e5bd57f38bf328e68 | 26 |
| UORWMachine.v | 914 | 7130d8ea126a0a767c1af1cbbcde65ad14a3ba9d420881c0b146bec1927b40aa | 48 |
| Total | 2788 | -- | 141 |

Every Theorem/Lemma statement is closed by `Qed` (141 Qed, 0 Defined).
Verified by grep 2026-11-27: no `Axiom`, `Admitted`, `admit.`, `Abort`,
`omega`, `lia`, `simp`, `cases`, or `contrapose` appears as code (the
only `contrapose` hits are comments describing the T16 fix; `simpl`
is the legitimate Coq tactic). Imports are Coq stdlib only:
Coq.Init.Prelude, Coq.Lists.List, Coq.Arith.Arith, Coq.ZArith.ZArith,
Coq.Strings.String.

## Kernel commands (run from proofs/formal/coq/)

```sh
cd proofs/formal/coq
coqc TheoremsFixed.v
coqc SpectralOracle.v
coqc ZMCandidates.v
coqc UORWMachine.v
```

The four files are independent and self-contained, so any order works;
the order above is the dependency-free listing order. Expected result
on success: each command exits 0 with no output (warnings from the
`-w` flags do not apply here; this directory has no _CoqProject
warnings configured). Record the exact `coqc --version` output and the
exit code of each command in the receipt. If any command fails, fix
the PROOF SCRIPT, never weaken a statement (rule 2 of the coordination
constraint: a weaker proved statement is a supporting lemma under a
different name, and the spec ID stays UNVERIFIED).

## Print Assumptions checklist

After a successful compile, run `Print Assumptions <name>.` for every
theorem/lemma below (e.g. via `coqtop` or a small driver file that
`Require Import`s the compiled module and prints). Record the output
verbatim in the receipt. EXPECTED results (to be confirmed by the run,
NOT yet established):

- TheoremsFixed.v: every theorem `Closed under the global context`
  EXCEPT `digest_binds_relevant`, which must list the Section
  Hypothesis `digest_inj_on_relevant` (restricted to the finite
  relevant set) as its only assumption. `T17_digest_verification`
  must be closed (collision resistance is a premise of
  `digest_binds_relevant` only, not of the verification lemmas).
- SpectralOracle.v: every theorem `Closed under the global context`
  EXCEPT `stored_gamma_1_error`, which must list the Section
  Hypothesis interval on `true_zero_1` as its only assumption.
- ZMCandidates.v: every theorem `Closed under the global context`.
- UORWMachine.v: every theorem `Closed under the global context`
  EXCEPT `decode_entry_encode_entry`, `decode_table_encode_table_aux`,
  `encode_table_roundtrip`, and `encode_table_injective`, which must
  list the Section Hypothesis `u32_rt` (the general u32 frame
  round-trip) as their only assumption.

### TheoremsFixed.v (50)

ref_ok_b_true, wf_set_pc, wf_advance, wf_push, wf_pop_stack,
wf_set_pc_pop_stack, wf_push_frame, wf_pop_frame, wf_with_gen_advance,
wf_trap, wf_halted, UORW_DET_001, T01_step_determinism,
T02_step_soundness, T03_step_completeness, step_fn_preserves_wf,
step_rel_inv, T04_well_formed_preservation, UORW_REF_001,
T05_reference_integrity, T06_frame_discipline, T07_no_host_stack,
gate_passed_before_after, gate_passed_digest_neq,
T08_journal_completeness, T08_generation_increases, apply_events_app,
T09_failed_mutation_atomicity, T11_generation_monotonicity,
decode_bytes_wf, T13_restore_soundness, T14_round_trip_fields,
T15_generation_preserved, T12_dump_determinism, digest_verify_sound,
digest_verify_complete, T17_digest_verification, digest_binds_relevant
(EXPECTED: hypothesis digest_inj_on_relevant), T16_serialization_injectivity,
jump_targets_app, T10_patch_preservation, T18_rollback_correctness,
rollback_preserves_wf, fold_left_add_eq, replay_gen, apply_gen,
T19_trace_replay, run_fuel_preserves_wf, run_fuel_multi,
T20_bounded_execution_agreement.

### SpectralOracle.v (17)

seed_table_length, seed_phase_is_frac, candidate_F_ZM01,
candidate_F_ZM06, stored_gamma_1_error (EXPECTED: hypothesis
interval on true_zero_1), grad_step_nonexpan, score2_antitone,
UORW_SPECTRAL_003, zeta_perturb_bound_epoch0, contract_subset,
UORW_SPECTRAL_002, search_run_subset, UORW_SPECTRAL_001,
search_run_mono_input, UORW_SPECTRAL_002_iterated, UORW_SPECTRAL_004,
search_run_bounded.

### ZMCandidates.v (26)

UORW_ORACLE_001, kernel_verified_unassigned, admit_deps_admit,
zm01_zm06_cycle, zm03_zm08_cycle, zm05_zm09_cycle, zm02_M_value,
zm02_moduli_coprime, zm02_sum_mod, zm02_residues, zm02_inverses,
zm02_crt_reconstruction, zm02_numerically_verified,
zm02_non_coprime_counterexample, quorum_count, quorum_instances,
zm08_k5_instance, zm09_instance, zm13_counterexample_numbers,
zm12_sqrt_instance, zm14_unresolved, zm14_depends_on_zm03,
zm14_no_operator_constructed, zm15_unresolved, zm15_depends_on_zm10,
zm16_unresolved.

### UORWMachine.v (48)

u32be_length, u64be_length, i64be_length, f64be_length, u32be_bytes_ok,
u32_roundtrip_0, u32_roundtrip_1, u32_roundtrip_255, u32_roundtrip_256,
u32_roundtrip_max, u64_roundtrip_0, u64_roundtrip_max, firstn_prefix,
skipn_prefix, encode_entry_length, decode_entry_example,
decode_entry_encode_entry (EXPECTED: hypothesis u32_rt),
decode_table_encode_table_aux (EXPECTED: hypothesis u32_rt),
encode_table_roundtrip (EXPECTED: hypothesis u32_rt),
encode_table_injective (EXPECTED: hypothesis u32_rt), encode_table_app,
resolve_in, store_lookup_unique, resolve_unique, toy_hash_length,
digest_eqb_eq, chain_id_length, envelope_length, firstn_app_self,
UORW_APPEND_001, UORW_APPEND_002, append_checked_fails,
chain_ok_aux_prev_ok, chain_ok_aux_entry_ok, UORW_PREV_001,
chain_ok_aux_snoc, append_preserves_validity, UORW_QUAR_001,
worm_backend_quarantined, worm_shadow_quarantined, UORW_LINEAGE_001,
lineage_compose_ok, lineage_pipeline_ok, replay_app, replay_ext,
UORW_REPLAY_002, UORW_ORACLE_002, no_receipt_no_kernel_verified.

## Proof-script risk list (highest first)

1. TheoremsFixed.v `step_fn_preserves_wf` -- long case analysis over
   the 10 modelled instructions; bullet nesting down to `---`.
2. TheoremsFixed.v `T07_no_host_stack` -- same shape; relies on
   `try discriminate` closing exactly the non-trap branches.
3. SpectralOracle.v `grad_step_nonexpan` -- uses `auto with zarith`
   for linear side conditions plus Z.abs lemmas.
4. SpectralOracle.v `score2_antitone` -- Z.abs manipulation.
5. UORWMachine.v `decode_entry_encode_entry` -- `cbn [decode_entry app]`
   must not unfold `u32decode`; shape asserts must fire before rewrite.
6. UORWMachine.v `decode_table_encode_table_aux` -- fuel arithmetic
   (`Nat.succ_le_mono`, `Nat.le_add_r`, `Nat.le_0_r`).
7. UORWMachine.v `chain_ok_aux_snoc` -- `Nat.add_succ_r`/`Nat.add_succ_l`
   arithmetic in the induction step.
8. TheoremsFixed.v `T16_serialization_injectivity` -- pair
   injectivity via `Nat.add` injectivity chain.

If `coqc` rejects a step, fix the script; do NOT weaken the statement,
do NOT introduce an axiom, do NOT use `Admitted`.

## Remaining obligations (not proved anywhere in this track)

- General u32 frame round-trip (`u32_rt`): concrete vectors proved by
  computation; the general proof needs a div/mod chain over
  Nat.div_mod_eq / Nat.div_div.
- General-epoch perturbation bound (SpectralOracle.v: only epoch 0
  is bounded, 90,000 micro units).
- f64 bit-pattern semantics (f64be takes the bit pattern as input;
  the Janet f64-bits computation is not modelled).
- The 157-byte proof-certificate codec (UORW-CANON-002): not modelled.
- Real SHA-256 (UORW-CANON-003): the toy hash is structural only;
  no theorem here claims anything about SHA-256.
- Full-state dump round-trip (TheoremsFixed.v T13/T14/T15 carry
  exactly generation + pc; the full machine state is not dumped).
- The 20 unmodelled instructions of the 30-instruction set
  (TheoremsFixed.v models 10; no theorem claims anything about the
  other 20).
- General quorum theorem (ZM-10), general ZM-01/03-07/09 theorems:
  recorded as definitions/instances, not proved generally.
- ZM-14/15/16: UNRESOLVED (Hilbert-Polya operator, ZM-10 dependency,
  ZM-06 dependency respectively). Do NOT manufacture an operator.
- Zeta-zero interval obligation (SpectralOracle.v): the true zero
  lying in [14134725, 14134726] micro units is an unproved hypothesis.
- Digest collision resistance (TheoremsFixed.v): explicit Section
  Hypothesis restricted to the relevant finite set; no global
  injectivity is claimed.
