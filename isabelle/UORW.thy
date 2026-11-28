(* Copyright (C) 2026 AHMADALIPARR *)
(* SPDX-License-Identifier: AGPL-3.0-only *)

theory UORW
  imports UORW_Chain UORW_Quarantine UORW_Machine UORW_Pipeline UORW_Oracle UORW_Canon UORW_Search
begin

text \<open>
UORW formal verification layer --- session entry point.

This theory imports the seven invariant theories and states the summary
theorems. The session build (@{text "isabelle build -d isabelle UORW"})
is the formal-verification gate: it exits 0 exactly when every theory
below is checked by the Isabelle kernel. There are no @{text sorry}
placeholders, no @{text oops} shortcuts, and no ungrounded
@{text axiomatization} anywhere in this session; every theorem is proved
from the definitions in these theories.

What is proved, by theory:
  \<^item> @{theory UORW_Chain}: append-only chain validity, append
    preserves validity, prefixes stay valid, the chain is determined by
    its payloads and kinds, and tamper evidence (changing a payload
    without recomputing breaks validity, given envelope injectivity).
  \<^item> @{theory UORW_Quarantine}: nothing quarantined enters the sealed
    set, quarantine is inherited by paths under a quarantined directory,
    and the measured quarantine facts (worm-injected tree excluded, the
    genesis object sealed, the provenance document not quarantined but
    also not a sealed object).
  \<^item> @{theory UORW_Machine}: step preservation, execution-relation
    preservation, journal completeness (T08), replay determinism (T09),
    rollback soundness (T10), generation monotonicity (T11).
  \<^item> @{theory UORW_Pipeline}: ADMIT exactly when all reconstruction
    steps succeed and the computed digest equals the committed digest
    (G04), and second runs extend the chain prefix (G05).
  \<^item> @{theory UORW_Oracle}: the symbolic oracle never returns
    @{term KernelVerified}; the new oracle reports @{term KernelVerified}
    exactly for kernel-checked propositions; ZM-02's numerical content.
  \<^item> @{theory UORW_Canon}: fixed-width big-endian encoding proved
    injective; scalar encoders proved injective; the canonical encoding
    proved injective on flat values; object resolution proved sound in
    the abstract-digest model. Full encoding injectivity (CANON-001),
    round-trip (CANON-002), and object resolution (CANON-003) are
    UNVERIFIED --- see @{file "LEAN_TO_ISABELLE.md"}.
  \<^item> @{theory UORW_Search}: fixed 16-candidate set, monotone
    contraction, score definition and gradient-step bound, bounded
    12-epoch search.

What remains OUTSIDE the formal model (external assumptions, stated in
each theory): SHA-256 collision resistance (envelope injectivity),
canonical-serialization determinism, the WASM runtime's correct execution,
the Janet runtime's correct implementation of the ledger operations, the
C11 SHA-256 module's correctness, and the GRH corpus theorems (source
index only --- this session claims no @{term KernelVerified} for them).
The UNVERIFIED identifiers are CANON-001, CANON-002, CANON-003, REF-001,
GENESIS-001, and REPLAY-001; they are marked UNVERIFIED, never weakened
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

theorem uorw_oracle_interface:
  "(\<forall>kc status p. kernel_oracle kc status p = KernelVerified \<longleftrightarrow> kc p) \<and>
   (\<forall>st. symbolic_oracle st \<noteq> KernelVerified) \<and>
   (123456789 + 987654321) mod (977 * 983 * 991 * 997) = 1111111110"
  by (simp add: kernel_oracle_verified symbolic_oracle_never_kernel zm02_numerical)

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
    by (auto intro: resolve_sound)
  show "card candidates = 16" by (rule candidates_card)
  show "\<forall>sc e. search_n sc e candidates \<subseteq> candidates"
    by (auto intro: search_fixed_set)
  show "\<forall>sc e S. search_n sc (Suc e) S \<subseteq> search_n sc e S"
    by (auto intro: search_monotone_epoch)
  show "\<forall>F dG dP c. score F dG dP c = F c - 0.5 * (abs (dG c) + abs (dP c))"
    by (auto intro: score_eq)
  show "\<forall>\<eta> d. \<eta> \<ge> 0 \<longrightarrow> abs (gstep \<eta> d) \<le> abs d + \<eta> * 0.5"
    by (auto intro: gstep_bound)
  show "\<forall>sc. search_n sc 12 candidates \<subseteq> candidates"
    by (auto intro: search12_fixed_set)
qed

text \<open>
Dependency closure: the axioms this session depends on. This must be
the standard Isabelle/HOL axioms only; any machine-specific correctness
axiom here invalidates the receipt.
\<close>

print_axioms

end
