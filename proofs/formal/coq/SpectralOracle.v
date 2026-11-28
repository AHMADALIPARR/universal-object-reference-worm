(* Copyright (C) 2026 AHMADALIPARR *)
(* SPDX-License-Identifier: AGPL-3.0-only *)

(* ============================================================================
   SpectralOracle.v -- formalization of the spectral search
   (kernels/runtime/graph.janet `search`, kernels/runtime/search-baselines.janet)
   ============================================================================
   PROVENANCE. Search procedure, constants, and seed values are read from
   kernels/runtime/graph.janet and kernels/runtime/search-baselines.janet
   (NOT edited). Seed table: kernels/runtime/graph.janet `seed-table`
   (10 zeta zeros, stored as f64 decimals). Fitness F: `fitness` column 7
   in the same file. Score, gradient step, median contraction, and epoch
   loop are replicated exactly as documented in search-baselines.janet
   (header, lines 1-60): step = 0.25/(1+e), eta = 0.1/(1+e),
   score = F - 0.5*(|dG| + |dP|), contract drops survivors strictly
   below the median score, stop when alive-count <= 1.

   COMPILE STATUS: UNVERIFIED-BY-KERNEL. Coq/Rocq is NOT installed on this
   host -- no coqc/rocq/coqtop binary, no opam, apt has no package lists.
   No file here has been kernel-checked. No Admitted. No Axiom.
   The only assumption is the Section Hypothesis
   `true_zero_1_in_interval` (see below); after the Section closes it
   becomes an explicit premise of `stored_gamma_1_error`, so that
   theorem is closed under the global context.

   HONEST SCOPE -- what is NOT claimed here:
   - The stored f64 decimals (14.1347251417, ...) are APPROXIMATIONS.
     Decimal-string matching does NOT establish a zeta zero
     (audit/formal-spec.md, WASM memory layout). The true first zero is
     therefore a Section Variable with the explicit proof obligation
     `14134725 <= true_zero_1 <= 14134726` (micro units, i.e. the true
     zero lies in [14.134725, 14.134726]). That obligation is UNPROVED
     here; it must be discharged by an external verified computation
     of the zero. The file proves only that IF the zero lies in that
     interval, the stored constant is within 1 micro unit of it.
   - The search is a RE-RANKING of a fixed candidate set, not
     discovery (search-baselines.janet header). No convergence to a
     global optimum is claimed (audit/formal-spec.md UORW-SPECTRAL-003
     note): only the properties justified by the actual objective and
     algorithm are proved.
   - The perturbation bound is proved for epoch 0 by computation; the
     general-epoch bound (step decays as 0.25/(1+e)) is a remaining
     obligation, listed in KERNEL_CHECKS.md.

   SPEC IDENTIFIERS (audit/formal-spec.md):
   - UORW-SPECTRAL-001 (UORW_SPECTRAL_001): survivors subset of the 16.
   - UORW-SPECTRAL-002 (UORW_SPECTRAL_002 + UORW_SPECTRAL_002_iterated):
     contraction drops exactly below-median; monotone across epochs.
   - UORW-SPECTRAL-003 (UORW_SPECTRAL_003): score definition and the
     gradient step does not increase total drift (hence does not
     decrease the score). The score is carried DOUBLED (score2 =
     2*F - (|dG|+|dP|)) so that lambda = 0.5 is exact in Z.
   - UORW-SPECTRAL-004 (UORW_SPECTRAL_004 + search_run_bounded):
     termination by bounded recursion on the epoch count.

   Units: all gamma/phase/F values are Z in MICRO units (1 unit = 1e-6),
   so 0.96896 is 968960 and lambda = 0.5 is handled by doubling.

   PROOF-SCRIPT RISK (no kernel available): `grad_step_nonexpan` and
   `score2_antitone` use `auto with zarith` for linear side conditions.
   If `coqc` rejects a step, fix the script; do NOT weaken a statement
   (audit/formal-spec.md rule 3). Imports are Coq stdlib only.
   ============================================================================ *)

Require Import Coq.Init.Prelude.
Require Import Coq.Lists.List.
Require Import Coq.Arith.Arith.
Require Import Coq.ZArith.ZArith.
Require Import Coq.Strings.String.

Import ListNotations.

(* ============================================================================
   1. Seeds: the 10 stored zeta-zero approximations (graph.janet seed-table)
   gamma and phase in micro units (truncated, NOT rounded).
   ============================================================================ *)

Definition seed_table : list (Z * Z) :=
  [(14134725, 134725); (21022039, 22039); (25010857, 10857);
   (30424876, 424876); (32935061, 935061); (37586178, 586178);
   (40918719, 918719); (43327073, 327073); (48005150, 5150);
   (49773832, 773832)].

Definition seed_gamma (k : nat) : Z := fst (nth k seed_table (0, 0)).
Definition seed_phase (k : nat) : Z := snd (nth k seed_table (0, 0)).

Lemma seed_table_length : length seed_table = 10.
Proof. reflexivity. Qed.

(* Phase is the fractional part of gamma, in micro units. Holds for all
   k (out of range, both sides are the 0 default). *)
Lemma seed_phase_is_frac : forall k,
  seed_phase k = seed_gamma k mod 1000000.
Proof.
  intros k.
  destruct k as [| k]; [reflexivity|].
  destruct k as [| k]; [reflexivity|].
  destruct k as [| k]; [reflexivity|].
  destruct k as [| k]; [reflexivity|].
  destruct k as [| k]; [reflexivity|].
  destruct k as [| k]; [reflexivity|].
  destruct k as [| k]; [reflexivity|].
  destruct k as [| k]; [reflexivity|].
  destruct k as [| k]; [reflexivity|].
  destruct k as [| k]; [reflexivity|].
  reflexivity.
Qed.

(* Fitness F (column 7 of graph.janet `fitness`), in micro units.
   Recorded table; only two instances are checked here by computation. *)
Definition candidate_F_micro (i : nat) : Z :=
  nth i [968960; 955491; 946635; 949011; 951783; 961564; 947888; 953263;
         950674; 950776; 230000; 220500; 230000; 707735; 716079; 710526] 0.

Lemma candidate_F_ZM01 : candidate_F_micro 0 = 968960.
Proof. reflexivity. Qed.

Lemma candidate_F_ZM06 : candidate_F_micro 5 = 961564.
Proof. reflexivity. Qed.

(* ============================================================================
   2. Seed interval: the proof obligation for the true first zero.
   The stored constant 14134725 (14.134725) is within 1 micro unit of
   the true zero IF the true zero lies in [14134725, 14134726].
   The interval membership itself is a HYPOTHESIS (proof obligation),
   not a proved fact, and not a claim that decimal matching is a proof.
   ============================================================================ *)

Section ZetaZeroInterval.
Variable true_zero_1 : Z.
Hypothesis true_zero_1_in_interval :
  14134725 <= true_zero_1 <= 14134726.

Definition stored_gamma_1 : Z := 14134725.

Theorem stored_gamma_1_error :
  Z.abs (stored_gamma_1 - true_zero_1) <= 1.
Proof.
  unfold stored_gamma_1.
  destruct true_zero_1_in_interval as [Hlo Hhi].
  destruct (Z_le_gt_dec 0 (14134725 - true_zero_1)) as [Hnn | Hneg].
  - rewrite Z.abs_eq by exact Hnn. auto with zarith.
  - rewrite Z.abs_neq by (apply Z.lt_le_incl; exact Hneg).
    auto with zarith.
Qed.
End ZetaZeroInterval.

(* ============================================================================
   3. Score and gradient step (graph.janet search / search-baselines.janet)
   score = F - 0.5*(|dG| + |dP|); carried doubled as score2 so that
   lambda = 0.5 is exact in Z. Gradient step: coordinate -= eta*lambda*
   sign(d); modelled as movement toward the seed by at most k, never
   overshooting (k stands for eta*lambda in micro units).
   ============================================================================ *)

Definition score2 (F dG dP : Z) : Z := 2 * F - (Z.abs dG + Z.abs dP).

Definition grad_step (x x0 k : Z) : Z :=
  if Z.leb x x0 then x + Z.min k (x0 - x) else x - Z.min k (x - x0).

Lemma grad_step_nonexpan : forall x x0 k,
  0 <= k -> Z.abs (grad_step x x0 k - x0) <= Z.abs (x - x0).
Proof.
  intros x x0 k Hk. unfold grad_step.
  destruct (Z_le_gt_dec x x0) as [Hle | Hgt].
  - rewrite (proj2 (Z.leb_le x x0) Hle).
    assert (Hm0 : 0 <= Z.min k (x0 - x)).
    { apply Z.min_glb; [exact Hk | apply Z.le_0_sub; exact Hle]. }
    assert (Hm1 : Z.min k (x0 - x) <= x0 - x) by apply Z.le_min_r.
    assert (Hle2 : x + Z.min k (x0 - x) - x0 <= 0) by auto with zarith.
    assert (Hle3 : x - x0 <= 0) by auto with zarith.
    rewrite Z.abs_neq by exact Hle2.
    rewrite Z.abs_neq by exact Hle3.
    auto with zarith.
  - assert (Hgt' : (x <=? x0) = false) by (apply Z.leb_gt; exact Hgt).
    rewrite Hgt'.
    assert (Hm0 : 0 <= Z.min k (x - x0)).
    { apply Z.min_glb; [exact Hk | apply Z.le_0_sub;
                         apply Z.lt_le_incl; exact Hgt]. }
    assert (Hm1 : Z.min k (x - x0) <= x - x0) by apply Z.le_min_r.
    assert (Hnn : 0 <= x - Z.min k (x - x0) - x0) by auto with zarith.
    assert (Hnn2 : 0 <= x - x0) by auto with zarith.
    rewrite Z.abs_eq by exact Hnn.
    rewrite Z.abs_eq by exact Hnn2.
    auto with zarith.
Qed.

Lemma score2_antitone : forall F D D',
  D' <= D -> 2 * F - D <= 2 * F - D'.
Proof.
  intros F D D' H. unfold Z.sub.
  apply Z.add_le_mono_l. apply Z.opp_le_mono. exact H.
Qed.

(* SPEC UORW-SPECTRAL-003 -- one gradient-ascent step on each coordinate
   does not increase total drift, hence does not decrease the (doubled)
   score. The perturbation offsets themselves are deterministic
   functions of (epoch, seed); the epoch-0 bound is proved below by
   computation. No global-optimum convergence is claimed. *)
Theorem UORW_SPECTRAL_003 : forall F xG x0G xP x0P kG kP,
  0 <= kG -> 0 <= kP ->
  score2 F (xG - x0G) (xP - x0P) <=
  score2 F (grad_step xG x0G kG - x0G) (grad_step xP x0P kP - x0P).
Proof.
  intros F xG x0G xP x0P kG kP HkG HkP.
  unfold score2. apply score2_antitone. apply Z.add_le_mono.
  - apply grad_step_nonexpan. exact HkG.
  - apply grad_step_nonexpan. exact HkP.
Qed.

(* Epoch-0 zeta perturbation, by computation. In graph.janet the zeta
   branch is og = (gamma_k - 14.1347251417)*0.01*step with
   step = 0.25/(1+0) = 0.25 at epoch 0, i.e. a factor 0.0025 = 25/10000
   on micro-unit differences. Max |gamma_k - gamma_1| over the table is
   35639107 micro, so |og| <= 89097 micro < 90000 micro. *)
Definition zeta_og_epoch0 (k : nat) : Z :=
  (seed_gamma k - 14134725) * 25 / 10000.

Lemma zeta_perturb_bound_epoch0 : forall k,
  Z.abs (zeta_og_epoch0 k) <= 90000.
Proof.
  intros k.
  destruct k as [| k]; [vm_compute; apply (proj1 (Z.leb_le _ _)); reflexivity|].
  destruct k as [| k]; [vm_compute; apply (proj1 (Z.leb_le _ _)); reflexivity|].
  destruct k as [| k]; [vm_compute; apply (proj1 (Z.leb_le _ _)); reflexivity|].
  destruct k as [| k]; [vm_compute; apply (proj1 (Z.leb_le _ _)); reflexivity|].
  destruct k as [| k]; [vm_compute; apply (proj1 (Z.leb_le _ _)); reflexivity|].
  destruct k as [| k]; [vm_compute; apply (proj1 (Z.leb_le _ _)); reflexivity|].
  destruct k as [| k]; [vm_compute; apply (proj1 (Z.leb_le _ _)); reflexivity|].
  destruct k as [| k]; [vm_compute; apply (proj1 (Z.leb_le _ _)); reflexivity|].
  destruct k as [| k]; [vm_compute; apply (proj1 (Z.leb_le _ _)); reflexivity|].
  destruct k as [| k]; [vm_compute; apply (proj1 (Z.leb_le _ _)); reflexivity|].
  vm_compute. apply (proj1 (Z.leb_le _ _)). reflexivity.
Qed.

(* ============================================================================
   4. Contraction and the bounded search (graph.janet search)
   contract drops survivors strictly below the median score; the median
   is supplied per epoch (med) and the per-epoch scores by (score).
   ============================================================================ *)

Definition n_cand : nat := 16.
Definition initial_candidates : list nat := seq 0 16.

Definition contract (alive : list nat) (score : nat -> Z) (median : Z)
  : list nat :=
  filter (fun i => Z.leb median (score i)) alive.

Definition epoch_median_attained (alive : list nat) (score : nat -> Z)
           (median : Z) : Prop :=
  exists i, In i alive /\ score i = median.

Lemma contract_subset : forall alive score median,
  incl (contract alive score median) alive.
Proof.
  intros alive score median x Hx. unfold contract in Hx.
  apply (proj1 (filter_In (fun i => Z.leb median (score i)) alive x)) in Hx.
  destruct Hx as [Hin _]. exact Hin.
Qed.

(* SPEC UORW-SPECTRAL-002 -- single-epoch contraction: keeps exactly the
   survivors at or above the median; monotone; never empties a nonempty
   alive set when the median is attained by a live candidate. *)
Theorem UORW_SPECTRAL_002 : forall alive score median,
  epoch_median_attained alive score median ->
  (forall i, In i (contract alive score median) <->
             In i alive /\ median <= score i)
  /\ incl (contract alive score median) alive
  /\ (alive <> [] -> contract alive score median <> []).
Proof.
  intros alive score median [w [HwIn HwEq]].
  split; [| split].
  - intros i.
    split.
    + intros Hin. apply (proj1 (filter_In _ alive i)) in Hin.
      destruct Hin as [Hin Hle].
      split; [exact Hin |].
      apply (proj1 (Z.leb_le median (score i))). exact Hle.
    + intros [Hin Hle].
      apply (proj2 (filter_In _ alive i)).
      split; [exact Hin |].
      apply (proj1 (Z.leb_le median (score i))). exact Hle.
  - apply contract_subset.
  - intros Hne.
    destruct (contract alive score median) as [| y rest] eqn:Ec.
    + exfalso.
      assert (Hin : In w (contract alive score median)).
      { unfold contract.
        apply (proj2 (filter_In _ alive w)).
        split; [exact HwIn |].
        apply (proj1 (Z.leb_le median (score w))).
        rewrite HwEq. apply Z.le_refl. }
      rewrite Ec in Hin. simpl in Hin. exact Hin.
    + discriminate.
Qed.

Fixpoint search_run (epochs : nat) (med : nat -> Z)
           (score : nat -> nat -> Z) (alive : list nat) : list nat :=
  match epochs with
  | 0 => alive
  | S e' => search_run e' med score
              (contract alive (fun i => score e' i) (med e'))
  end.

Lemma search_run_subset : forall epochs med score alive,
  incl (search_run epochs med score alive) alive.
Proof.
  induction epochs as [| e IH]; intros med score alive; simpl.
  - apply incl_refl.
  - intros x Hx.
    apply (IH med score
              (contract alive (fun i => score e i) (med e))) in Hx.
    apply (proj1 (filter_In _ alive x)) in Hx.
    destruct Hx as [Hin _]. exact Hin.
Qed.

(* SPEC UORW-SPECTRAL-001 -- fixed candidate set, no discovery: every
   survivor after any number of epochs is one of the original 16. *)
Theorem UORW_SPECTRAL_001 : forall epochs med score,
  incl (search_run epochs med score initial_candidates)
       initial_candidates.
Proof.
  intros epochs med score. apply search_run_subset.
Qed.

Lemma search_run_mono_input : forall e med score a b,
  incl a b -> incl (search_run e med score a) (search_run e med score b).
Proof.
  induction e as [| e IH]; intros med score a b Hab; simpl.
  - exact Hab.
  - apply IH. intros x Hx.
    apply (proj1 (filter_In _ a x)) in Hx. destruct Hx as [Hin Hle].
    apply (proj2 (filter_In _ b x)).
    split; [apply Hab; exact Hin | exact Hle].
Qed.

(* SPEC UORW-SPECTRAL-002, iterated -- survivor set after epoch e+1 is
   a subset of the survivor set after epoch e (monotone contraction). *)
Theorem UORW_SPECTRAL_002_iterated : forall e med score alive,
  incl (search_run (S e) med score alive) (search_run e med score alive).
Proof.
  intros e med score alive. simpl.
  apply search_run_mono_input. apply contract_subset.
Qed.

(* SPEC UORW-SPECTRAL-004 -- search termination: the epoch loop is a
   bounded recursion on the epoch count (12 by default in the runtime);
   every run returns a result within the bound, and the survivor count
   never exceeds the initial 16. *)
Theorem UORW_SPECTRAL_004 : forall epochs med score alive,
  exists survivors, search_run epochs med score alive = survivors.
Proof.
  intros epochs med score alive.
  exists (search_run epochs med score alive). reflexivity.
Qed.

Lemma search_run_bounded : forall e med score,
  length (search_run e med score initial_candidates) <= 16.
Proof.
  intros e med score.
  apply NoDup_incl_length with (l := initial_candidates).
  - unfold initial_candidates. apply seq_NoDup.
  - apply UORW_SPECTRAL_001.
Qed.

(* ============================================================================
   SUMMARY -- spec identifiers established in this file (as written;
   all UNVERIFIED-BY-KERNEL until coqc runs, see KERNEL_CHECKS.md):
   - UORW-SPECTRAL-001, UORW-SPECTRAL-002 (+ iterated version),
     UORW-SPECTRAL-003, UORW-SPECTRAL-004.
   Supporting: stored_gamma_1_error (conditional on the interval
   hypothesis, which is an explicit proof obligation, NOT a proved
   fact); seed_phase_is_frac; zeta_perturb_bound_epoch0.
   NOT proved here: the general-epoch perturbation bound; any claim
   that a stored decimal IS a zeta zero; convergence to a global
   optimum; anything about the Sobol/random/unperturbed baselines
   beyond the shared loop structure formalized above.
   ============================================================================ *)
