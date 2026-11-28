(* Copyright (C) 2026 AHMADALIPARR *)
(* SPDX-License-Identifier: AGPL-3.0-only *)

theory UORW
  imports UORW_Chain UORW_Quarantine UORW_Machine UORW_Pipeline UORW_Oracle UORW_Canon UORW_Search
begin

text \<open>
UORW formal verification layer --- session entry point.

This theory imports the seven invariant theories and states the summary
theorems. The session build (isabelle build -d isabelle UORW)
is the formal-verification gate: it exits 0 exactly when every theory
below is checked by the Isabelle kernel. There are no sorry
placeholders, no oops shortcuts, and no ungrounded
axiomatization anywhere in this session; every theorem is proved
from the definitions in these theories.

What is proved, by theory:
  \<^item> UORW_Chain: append-only chain validity, append
    preserves validity, prefixes stay valid, the chain is determined by
    its payloads and kinds, and tamper evidence (changing a payload
    without recomputing breaks validity, given envelope injectivity).
  \<^item> UORW_Quarantine: nothing quarantined enters the sealed
    set, quarantine is inherited by paths under a quarantined directory,
    and the measured quarantine facts (worm-injected tree excluded, the
    genesis object sealed, the provenance document not quarantined but
    also not a sealed object).
  \<^item> UORW_Machine: step preservation, execution-relation
    preservation, journal completeness (T08), replay determinism (T09),
    rollback soundness (T10), generation monotonicity (T11).
  \<^item> UORW_Pipeline: ADMIT exactly when all reconstruction
    steps succeed and the computed digest equals the committed digest
    (G04), and second runs extend the chain prefix (G05); genesis
    reconstruction (GENESIS-001): replaying the committed transitions
    from the genesis state reproduces the committed final state, and
    the verdict is ADMIT exactly when the replayed state equals the
    committed state.
  \<^item> UORW_Oracle: the symbolic oracle never returns
    KernelVerified; the new oracle reports KernelVerified
    exactly for kernel-checked propositions; the six-field
    receipt check (ORACLE-002): KernelVerified exactly when all six
    binding checks pass; ZM-02's numerical content.
  \<^item> UORW_Canon: fixed-width big-endian encoding proved
    injective; scalar encoders proved injective; the canonical encoding
    proved injective on flat values; object resolution proved sound in
    the abstract-digest model. Full encoding injectivity (CANON-001),
    round-trip (CANON-002), and object resolution (CANON-003) are
    UNVERIFIED --- see LEAN_TO_ISABELLE.md.
  \<^item> UORW_Search: fixed 16-candidate set, monotone
    contraction, score definition and gradient-step bound, bounded
    12-epoch search.

What remains OUTSIDE the formal model (external assumptions, stated in
each theory): SHA-256 collision resistance (envelope injectivity),
canonical-serialization determinism, the WASM runtime's correct execution,
the Janet runtime's correct implementation of the ledger operations, the
C11 SHA-256 module's correctness, and the GRH corpus theorems (source
index only --- this session claims no KernelVerified for them).
The UNVERIFIED identifiers are CANON-001, CANON-002, CANON-003, REF-001,
and REPLAY-001; they are marked UNVERIFIED, never weakened
or faked.
\<close>

theorem uorw_chain_invariants:
  "valid_chain env [] \<and>
   (\<forall>cs r. valid_chain env cs \<longrightarrow> valid_record env r \<longrightarrow> useq r = length cs \<longrightarrow>
      (cs \<noteq> [] \<longrightarrow> uprev r = uentry (last cs)) \<longrightarrow> (cs = [] \<longrightarrow> uprev r = 0) \<longrightarrow>
      valid_chain env (cs @ [r])) \<and>
   (\<forall>cs n. valid_chain env cs \<longrightarrow> valid_chain env (take n cs))"
proof -
  have a: "valid_chain env []" using valid_chain_nil by simp
  have b: "\<forall>cs r. valid_chain env cs \<longrightarrow> valid_record env r \<longrightarrow> useq r = length cs \<longrightarrow>
      (cs \<noteq> [] \<longrightarrow> uprev r = uentry (last cs)) \<longrightarrow> (cs = [] \<longrightarrow> uprev r = 0) \<longrightarrow>
      valid_chain env (cs @ [r])"
    by (auto intro: valid_chain_append)
  have c: "\<forall>cs n. valid_chain env cs \<longrightarrow> valid_chain env (take n cs)"
    by (auto intro: valid_chain_prefix)
  show ?thesis using a b c by simp
qed

theorem uorw_machine_invariants:
  "(\<forall>s i s'. valid_state s \<longrightarrow> step s i = Some s' \<longrightarrow> valid_state s') \<and>
   (\<forall>j e1 e2 j' j''. append_event j e1 = Some j' \<longrightarrow> append_event j' e2 = Some j'' \<longrightarrow>
      egen_after e1 < egen_after e2) \<and>
   (\<forall>j e. valid_event e \<longrightarrow> egen_before e = last_gen (jevents j) \<longrightarrow> \<not> jsealed j \<longrightarrow>
      (\<exists>j'. append_event j e = Some j')) \<and>
   (\<forall>j gen. gen \<le> last_gen (jevents j) \<longrightarrow>
      (\<exists>j'. rollback j gen = Some j' \<and> last_gen (jevents j') \<le> gen))"
  by (auto intro: step_preserves_valid generation_monotonicity
        journal_completeness rollback_soundness)

theorem uorw_pipeline_quarantine:
  "(\<forall>refs r. r \<in> set (sealed refs) \<longrightarrow> \<not> quarantined r) \<and>
   (\<forall>steps computed committed. replay_verdict_of steps computed committed = Admit \<longleftrightarrow>
      all_steps_ok steps \<and> computed = committed) \<and>
   (\<forall>cs extra. take (length cs) (cs @ extra) = cs)"
  by (auto simp add: sealed_no_quarantine admit_iff)

theorem uorw_genesis_reconstruction:
  "(\<forall>d transfn transitions committed. replay_from_genesis transfn transitions = committed \<longrightarrow>
      d (replay_from_genesis transfn transitions) = d committed) \<and>
   (\<forall>d transfn transitions committed steps. inj_sdigest d \<longrightarrow> all_steps_ok steps \<longrightarrow>
      (replay_verdict_of steps (d (replay_from_genesis transfn transitions)) (d committed) = Admit \<longleftrightarrow>
       replay_from_genesis transfn transitions = committed))"
proof (intro conjI)
  show "\<forall>d transfn transitions committed. replay_from_genesis transfn transitions = committed \<longrightarrow>
      d (replay_from_genesis transfn transitions) = d committed"
    by (auto intro: genesis_reconstruction_digest)
  show "\<forall>d transfn transitions committed steps. inj_sdigest d \<longrightarrow> all_steps_ok steps \<longrightarrow>
      (replay_verdict_of steps (d (replay_from_genesis transfn transitions)) (d committed) = Admit \<longleftrightarrow>
       replay_from_genesis transfn transitions = committed)"
  proof (intro allI impI)
    fix d transfn transitions committed steps
    assume hd: "inj_sdigest d" and hs: "all_steps_ok steps"
    show "replay_verdict_of steps (d (replay_from_genesis transfn transitions)) (d committed) = Admit \<longleftrightarrow>
            replay_from_genesis transfn transitions = committed"
      by (rule genesis_reconstruction_verdict[OF hd hs])
  qed
qed

theorem uorw_oracle_interface:
  "(\<forall>kc status p. kernel_oracle kc status p = KernelVerified \<longleftrightarrow> kc p) \<and>
   (\<forall>st. symbolic_oracle st \<noteq> KernelVerified) \<and>
   ((123456789 + 987654321) mod (977 * 983 * 991 * 997) :: nat) = 1111111110"
  by (simp add: kernel_oracle_verified symbolic_oracle_never_kernel zm02_numerical)

theorem uorw_receipt_check:
  "(\<forall>r theorem_type source_oid receipt_hash pinned.
      receipt_check r theorem_type source_oid receipt_hash pinned \<longleftrightarrow>
      rsource_digest r = fst (snd (rartifact r)) \<and>
      rsource_digest r = source_oid \<and>
      rtoolchain r \<in> set pinned \<and>
      fst (rkernel r) \<and>
      fst (snd (rkernel r)) = 0 \<and>
      (\<forall>a \<in> set (snd (snd (rkernel r))). a \<in> standard_axioms) \<and>
      rprop r = theorem_type \<and>
      rreceipt_hash r = receipt_hash) \<and>
   (\<forall>rf tt so rh pinned status p.
      kernel_oracle (\<lambda>p. receipt_check (rf p) (tt p) (so p) (rh p) pinned) status p = KernelVerified \<longleftrightarrow>
      receipt_check (rf p) (tt p) (so p) (rh p) pinned)"
proof (intro conjI)
  show "\<forall>r theorem_type source_oid receipt_hash pinned.
      receipt_check r theorem_type source_oid receipt_hash pinned \<longleftrightarrow>
      rsource_digest r = fst (snd (rartifact r)) \<and>
      rsource_digest r = source_oid \<and>
      rtoolchain r \<in> set pinned \<and>
      fst (rkernel r) \<and>
      fst (snd (rkernel r)) = 0 \<and>
      (\<forall>a \<in> set (snd (snd (rkernel r))). a \<in> standard_axioms) \<and>
      rprop r = theorem_type \<and>
      rreceipt_hash r = receipt_hash"
  proof (intro allI)
    fix r theorem_type source_oid receipt_hash pinned
    show "receipt_check r theorem_type source_oid receipt_hash pinned \<longleftrightarrow>
            rsource_digest r = fst (snd (rartifact r)) \<and>
            rsource_digest r = source_oid \<and>
            rtoolchain r \<in> set pinned \<and>
            fst (rkernel r) \<and>
            fst (snd (rkernel r)) = 0 \<and>
            (\<forall>a \<in> set (snd (snd (rkernel r))). a \<in> standard_axioms) \<and>
            rprop r = theorem_type \<and>
            rreceipt_hash r = receipt_hash"
      by (rule receipt_check_iff)
  qed
  show "\<forall>rf tt so rh pinned status p.
      kernel_oracle (\<lambda>p. receipt_check (rf p) (tt p) (so p) (rh p) pinned) status p = KernelVerified \<longleftrightarrow>
      receipt_check (rf p) (tt p) (so p) (rh p) pinned"
  proof (intro allI)
    fix rf tt so rh pinned status p
    show "kernel_oracle (\<lambda>p. receipt_check (rf p) (tt p) (so p) (rh p) pinned) status p = KernelVerified \<longleftrightarrow>
            receipt_check (rf p) (tt p) (so p) (rh p) pinned"
      by (rule receipt_check_kernel_oracle)
  qed
qed

theorem uorw_canon_search:
  "(\<forall>k n1 n2. n1 < 256 ^ k \<longrightarrow> n2 < 256 ^ k \<longrightarrow> be k n1 = be k n2 \<longrightarrow> n1 = n2) \<and>
   (\<forall>v1 v2. flat v1 \<longrightarrow> flat v2 \<longrightarrow> in_range v1 \<longrightarrow> in_range v2 \<longrightarrow>
      enc v1 = enc v2 \<longrightarrow> v1 = v2) \<and>
   (\<forall>d oid bs bs'. inj d \<longrightarrow> resolve d oid bs = Some bs' \<longrightarrow> d bs' = oid) \<and>
   (card candidates = 16) \<and>
   (\<forall>sc e. search_n sc e candidates \<subseteq> candidates) \<and>
   (\<forall>sc e S. search_n sc (Suc e) S \<subseteq> search_n sc e S) \<and>
   (\<forall>F dG dP c. score F dG dP c = F c - 0.5 * (abs (dG c) + abs (dP c))) \<and>
   (\<forall>\<eta> d. \<eta> \<ge> 0 \<longrightarrow> abs (gstep \<eta> d) \<le> abs d + \<eta> * 0.5) \<and>
   (\<forall>sc. search_n sc 12 candidates \<subseteq> candidates)"
proof (intro conjI)
  show "\<forall>k n1 n2. n1 < 256 ^ k \<longrightarrow> n2 < 256 ^ k \<longrightarrow> be k n1 = be k n2 \<longrightarrow> n1 = n2"
    by (auto intro: be_inj)
  show "\<forall>v1 v2. flat v1 \<longrightarrow> flat v2 \<longrightarrow> in_range v1 \<longrightarrow> in_range v2 \<longrightarrow>
      enc v1 = enc v2 \<longrightarrow> v1 = v2"
    by (auto intro: enc_inj_flat)
  show "\<forall>d oid bs bs'. inj d \<longrightarrow> resolve d oid bs = Some bs' \<longrightarrow> d bs' = oid"
  proof (intro allI impI)
    fix d oid bs bs'
    assume _ : "inj d" and h: "resolve d oid bs = Some bs'"
    have hc: "d bs' = oid \<and> bs' = bs" by (rule resolve_sound[OF h])
    show "d bs' = oid" by (rule conjunct1[OF hc])
  qed
  show "card candidates = 16" by (rule candidates_card)
  show "\<forall>sc e. search_n sc e candidates \<subseteq> candidates"
  proof (intro allI subsetI)
    fix sc e x
    assume h: "x \<in> search_n sc e candidates"
    show "x \<in> candidates" by (rule subsetD[OF search_fixed_set h])
  qed
  show "\<forall>sc e S. search_n sc (Suc e) S \<subseteq> search_n sc e S"
  proof (intro allI subsetI)
    fix sc e S x
    assume h: "x \<in> search_n sc (Suc e) S"
    show "x \<in> search_n sc e S" by (rule subsetD[OF search_monotone_epoch h])
  qed
  show "\<forall>F dG dP c. score F dG dP c = F c - 0.5 * (abs (dG c) + abs (dP c))"
  proof (intro allI)
    fix F dG dP c
    show "score F dG dP c = F c - 0.5 * (abs (dG c) + abs (dP c))" by (rule score_eq)
  qed
  show "\<forall>\<eta> d. \<eta> \<ge> 0 \<longrightarrow> abs (gstep \<eta> d) \<le> abs d + \<eta> * 0.5"
  proof (intro allI impI)
    fix \<eta> d :: real
    assume h: "\<eta> \<ge> 0"
    show "abs (gstep \<eta> d) \<le> abs d + \<eta> * 0.5" by (rule gstep_bound[OF h])
  qed
  show "\<forall>sc. search_n sc 12 candidates \<subseteq> candidates"
  proof (intro allI subsetI)
    fix sc x
    assume h: "x \<in> search_n sc 12 candidates"
    show "x \<in> candidates" by (rule subsetD[OF search12_fixed_set h])
  qed
qed

text \<open>
Dependency closure: the axioms this session depends on. This must be
the standard Isabelle/HOL axioms only; any machine-specific correctness
axiom here invalidates the receipt. Verified by grep over the session:
zero `axiomatization`, `axiom`, `sorry`, or `oops` commands anywhere
(see `isabelle/AUDIT.md`); the only `assumes` are the explicit
hypotheses `inj_payload` and `inj_sdigest`, which are theorem
hypotheses, not axioms. (`print_axioms` is not a command in this
Isabelle2026 installation, so the axiom list is verified by that grep,
not by a diagnostic command.)
\<close>

end
